"""Offline unit tests for tools.maps.mapformat.detail and shared scenery/sob/street helpers."""

from __future__ import annotations

import json
import math
import stat
import struct
import tempfile
import unittest
from collections import Counter
from hashlib import sha256
from pathlib import Path

import numpy as np
from PIL import Image

from tools.maps import editor
from tools.maps.mapformat import cpd, defence, detail, road_strip, scene, scenery, sob, street, ted, ted_container
from tools.twwf.tests import registered

from .test_cpd import packed
from .test_scene import _road
from .test_ted import _groups, _micro, _tree

SYNTH_H = 160
SYNTH_W = 140
RIM = 6
CELL = 40.0
ORIGIN_E = 617277.802
ORIGIN_N = 6951253.091
WOOD_ROW_BOUNDS = (74, 78)
WOOD_COL_BOUNDS = (18, 22)
DIR_PERM = 0o700
FILE_PERM = 0o600


def _en_to_lonlat(east: float, north: float) -> tuple[float, float]:
    """Invert Lambert-93 via Newton steps for synthetic OSM fixtures."""
    lon, lat = 2.0, 49.5
    eps = 1e-5
    for _ in range(6):
        e0, n0 = detail.wgs84_to_lambert93(np.array([lon]), np.array([lat]))
        ee, ne = detail.wgs84_to_lambert93(np.array([lon + eps]), np.array([lat]))
        en, nn = detail.wgs84_to_lambert93(np.array([lon]), np.array([lat + eps]))
        de_dlon, dn_dlon = (float(ee[0] - e0[0]) / eps), (float(ne[0] - n0[0]) / eps)
        de_dlat, dn_dlat = (float(en[0] - e0[0]) / eps), (float(nn[0] - n0[0]) / eps)
        det = de_dlon * dn_dlat - de_dlat * dn_dlon
        rx, ry = east - float(e0[0]), north - float(n0[0])
        lon += (rx * dn_dlat - ry * de_dlat) / det
        lat += (de_dlon * ry - dn_dlon * rx) / det
    return lon, lat


def _local_to_lonlat(x: float, y: float, cy: float = 0.0, bearing_deg: float = 0.0) -> tuple[float, float]:
    th = math.radians(bearing_deg)
    ct, st = math.cos(th), math.sin(th)
    xm, ym = x / 10.0, (y + cy) / 10.0
    return _en_to_lonlat(ORIGIN_E + xm * ct + ym * st, ORIGIN_N - xm * st + ym * ct)


def _make_synthetic_cpd(h: int, w: int) -> bytes:
    records = bytearray()
    for col in range(w):
        for row in range(h):
            out = row < RIM or row >= h - RIM or col < RIM or col >= w - RIM
            res = not out and (row < RIM + 3 or row >= h - RIM - 3 or col < RIM + 3 or col >= w - RIM - 3)
            in_wood = (
                WOOD_ROW_BOUNDS[0] <= row <= WOOD_ROW_BOUNDS[1] and WOOD_COL_BOUNDS[0] <= col <= WOOD_COL_BOUNDS[1]
            )
            mov = cpd.OUTSIDE if out else (cpd.MOVEMENT if in_wood else 0)
            records.extend(bytes([0, mov, cpd.RESERVE if res else 0, 0, 0, 0, 0, 0, 0]))
    primary = struct.pack("<II", 4, len(records)) + bytes(records)
    secondary = struct.pack("<II", 3, h * w * 5) + bytes(h * w * 5)
    return packed(cpd._metadata(w, h) + primary + secondary)


def _textured_road(tex: str, start: float, end: float, x: float, mat_id: int) -> tuple:
    tag, children = _road(tex, start, end, x)
    mat = (267, [(0, [(11, [(12, _micro(17, mat_id)), (13, [(14, _micro(22, 0) + _micro(23, tex))])])])])
    return tag, [*children, mat]


def _make_synthetic_ted(h: int, w: int, existing_tree_xy: tuple[float, float], include_rut: bool = True) -> bytes:
    tx, ty = existing_tree_xy
    cfg = detail.load_config()
    seed_tree = scenery.build("P_TREE_HAZEL_01_01", (tx, ty, 0.0, 0.0), 1001, defaults=cfg["ted_defaults"])
    roads = [
        _textured_road(road_strip.GRAVEL, -2800.0, 2800.0, -400.0, 1),
        _textured_road(road_strip.GRAVEL, -2800.0, 2800.0, 400.0, 2),
    ]
    if include_rut:
        roads.append(_textured_road(road_strip.RUT, -2800.0, 2800.0, 400.0, 3))
    groups = _groups(
        shape=(w, h),
        heights=[0] * (h * w),
        colour=bytes([120, 145, 130, 255] * (h * w)),
        material=bytes(h * w),
        extras=[(9, roads)],
    )
    groups[2] = _tree(140, [seed_tree])
    return ted_container.encode(groups)


def _make_synthetic_sob(h: int, w: int, leaf: str) -> bytes:
    width_u = w * CELL
    height_u = h * CELL
    pw = (w - 2 * RIM) * CELL / 2.0
    ph = (h - 2 * RIM) * CELL / 2.0
    raw_hex = bytes(h * w * 8).hex()
    xml = f"""<?xml version="1.0" encoding="UTF-8" ?>
<ChunkFile>
\t<Header>
\t\t<UserData>0, 0</UserData>
\t</Header>
\t<Chunk Name="0" Id="0">
\t\t<MicroChunk Name="GameModeClass::MAP_WIDTH_CHUNK" Id="13">
\t\t\t<Float>{width_u:.6f}</Float>
\t\t</MicroChunk>
\t\t<MicroChunk Name="GameModeClass::MAP_HEIGHT_CHUNK" Id="14">
\t\t\t<Float>{height_u:.6f}</Float>
\t\t</MicroChunk>
\t</Chunk>
\t<Chunk Name="2" Id="2">
\t\t<MicroChunk Name="GameModeClass::MAP_MIN_BOUNDS_CHUNK" Id="145">
\t\t\t<Vector3>{-pw:.6f} {-ph:.6f} 0.000000</Vector3>
\t\t</MicroChunk>
\t\t<MicroChunk Name="GameModeClass::MAP_MAX_BOUNDS_CHUNK" Id="146">
\t\t\t<Vector3>{pw:.6f} {ph:.6f} 0.000000</Vector3>
\t\t</MicroChunk>
\t</Chunk>
\t<Chunk Name="140" Id="140">
\t\t<Chunk Name="125" Id="125">
\t\t\t<Chunk Name="126" Id="126">
\t\t\t\t<MicroChunk Name="GameModeClass::MAP_OBJECT_TYPE_NAME_MICROCHUNK" Id="3">
\t\t\t\t\t<String>MARKER_GENERIC_GREEN</String>
\t\t\t\t</MicroChunk>
\t\t\t\t<MicroChunk Name="GameModeClass::MAP_OBJECT_EDITOR_ID_MICROCHUNK" Id="30">
\t\t\t\t\t<Int32>5</Int32>
\t\t\t\t</MicroChunk>
\t\t\t\t<MicroChunk Name="GameModeClass::MAP_OBJECT_FACTION_NAME_MICROCHUNK" Id="32">
\t\t\t\t\t<String>ENVIRONMENTPLAYER</String>
\t\t\t\t</MicroChunk>
\t\t\t</Chunk>
\t\t\t<Chunk Name="141" Id="141">
\t\t\t\t<Chunk Name="142" Id="142"><String>PositionComponent</String></Chunk>
\t\t\t\t<Chunk Name="-280295719" Id="-280295719">
\t\t\t\t\t<MicroChunk Name="POSITION_DATAPACK_CHUNK" Id="0">
\t\t\t\t\t\t<Vector3>0.000000 0.000000 0.000000</Vector3>
\t\t\t\t\t</MicroChunk>
\t\t\t\t</Chunk>
\t\t\t</Chunk>
\t\t</Chunk>
\t</Chunk>
\t<Chunk Name="7000" Id="7000">
\t\t<Chunk Name="TERRAIN_REGION_VARS_CHUNK" Id="1">
\t\t\t<MicroChunk Name="TERRAIN_REGION_WIDTH_MC" Id="0"><Float>{w:.6f}</Float></MicroChunk>
\t\t\t<MicroChunk Name="TERRAIN_REGION_HEIGHT_MC" Id="1"><Float>{h:.6f}</Float></MicroChunk>
\t\t\t<MicroChunk Name="TERRAIN_REGION_CELLSIZE_MC" Id="2"><Float>{CELL:.6f}</Float></MicroChunk>
\t\t</Chunk>
\t\t<Chunk Name="TERRAIN_REGION_INSTANCE_CHUNK" Id="2">
\t\t\t<Chunk Name="TERRAIN_REGION_INSTANCE_NAME" Id="0"><String>Allied</String></Chunk>
\t\t\t<MicroChunk Name="TERRAIN_REGION_INSTANCE_BITINDEX_MC" Id="1"><Int32>0</Int32></MicroChunk>
\t\t</Chunk>
\t\t<Chunk Name="TERRAIN_REGION_BITS_DATA_64_CHUNK" Id="3">
\t\t\t<Raw>{raw_hex}</Raw>
\t\t</Chunk>
\t</Chunk>
\t<Chunk Name="7008" Id="7008">
\t\t<Chunk Name="0" Id="0">
\t\t\t<Chunk Name="1" Id="1">
\t\t\t\t<MicroChunk Name="SOB_INSTANCE_DATA_NAME_MICROCHUNK" Id="100"><String>{leaf}_SHARED</String></MicroChunk>
\t\t\t</Chunk>
\t\t</Chunk>
\t</Chunk>
</ChunkFile>
"""
    return xml.encode("utf-8")


def _make_synthetic_layout(
    leaf: str, depth: int = 0, cy: float = 0.0, *, attack_direction: str = "north", bearing_deg: float = 0.0
) -> dict:
    pw = (SYNTH_W - 2 * RIM) * CELL / 2.0
    ph = (SYNTH_H - 2 * RIM) * CELL / 2.0
    lay = {
        "map_id": f"synth-d{depth}",
        "leaf": leaf,
        "depth": depth,
        "attack_direction": attack_direction,
        "region": {"name": "Synth", "region_id": 7, "attack_bearing_deg": bearing_deg},
        "grid": {
            "playable_bounds_xy": [[-pw, -ph], [pw, ph]],
            "origin_en_epsg2154": [ORIGIN_E, ORIGIN_N],
            "corridor_y_center": cy,
        },
        "hqs": {"S": {"xy": [0.0, -2100.0]}, "N": {"xy": [0.0, 2100.0]}},
        "flags": {
            "attacker": {"A": {"xy": [-500.0, -1000.0]}},
            "defender": {"X": {"xy": [500.0, 1000.0]}},
        },
        "entrances": {
            "attacker": [{"id": "S1", "edge": "south", "xy": [-800.0, -2840.0]}],
            "defender": [{"id": "N1", "edge": "north", "xy": [800.0, 2840.0]}],
        },
        "front_lines": [[-pw, -200.0, 200.0], [pw, -200.0, 200.0]],
        "firing_banks": {"FB0": [-900.0, -240.0]},
    }
    if depth > 0:
        seam = 1100.0 if attack_direction == "south" else -1100.0
        lay["previous_map"] = f"synth-d{depth - 1}"
        lay["shift"] = {"rows": 20, "units": 800.0, "captured_seam_y": seam}
    return lay


def _add_osm_building(
    elements: list,
    ids: tuple[int, int],
    xy: tuple[float, float] | tuple[float, float, float],
    btag: str,
    frame: tuple[float, float] = (0.0, 0.0),
) -> tuple[int, int]:
    nid, wid = ids
    cx, cy_pt = xy[0], xy[1]
    rot_deg = xy[2] if len(xy) > detail.COORD_AXES else 0.0
    cy, bearing_deg = frame
    th = math.radians(rot_deg)
    ct, st = math.cos(th), math.sin(th)
    corners = [
        (cx + dx * ct - dy * st, cy_pt + dx * st + dy * ct) for dx, dy in ((-80, -60), (80, -60), (80, 60), (-80, 60))
    ]
    node_ids = []
    for x, y in corners:
        lon, lat = _local_to_lonlat(x, y, cy, bearing_deg)
        elements.append({"type": "node", "id": nid, "lon": lon, "lat": lat})
        node_ids.append(nid)
        nid += 1
    node_ids.append(node_ids[0])
    elements.append({"type": "way", "id": wid, "nodes": node_ids, "tags": {"building": btag}})
    return nid, wid + 1


def _make_synthetic_osm(cy: float = 0.0, bearing_deg: float = 0.0) -> dict:
    elements: list[dict] = []
    nid, wid = 1, 1000
    spots = [
        (680.0, 750.0, "house"),
        (680.0, 1350.0, "house"),
        (-680.0, 750.0, "house"),
        (-680.0, 1350.0, "church"),
        (680.0, -750.0, "house"),
        (-680.0, -750.0, "house"),
        (700.0, 1000.0, "warehouse"),
        (700.0, -1000.0, "supermarket"),
    ]
    for x, y, btag in spots:
        nid, wid = _add_osm_building(elements, (nid, wid), (x, y), btag, (cy, bearing_deg))
    return {"elements": elements}


def _make_synthetic_config(tmp: Path) -> Path:
    cfg = detail.load_config()
    cfg["guards"]["hq_building_pad_u"] = 600.0
    cfg["guards"]["hq_camp_min_radius_u"] = 480.0
    cfg["guards"]["hq_camp_max_radius_u"] = 700.0
    cfg["guards"]["flag_inner_pad_u"] = 300.0
    cfg["guards"]["flag_capture_ring_u"] = 900.0
    cfg["guards"]["entrance_pad_u"] = 360.0
    cfg["guards"]["wreck_edge_margin_u"] = 280.0
    for tier in cfg["tiers"].values():
        tier["min_spacing_u"] = 320.0
        tier["roadside_trees_target"] = 12
        tier["camp_props_target"] = 12
        tier["farm_props_target"] = 6
        tier["wrecks_target"] = min(tier["wrecks_target"], 6)
    out = tmp / "detail_test.json"
    out.write_text(json.dumps(cfg), encoding="utf-8")
    return out


def _write_synthetic_pins(pins_root: Path, leaf: str, src: Path, field_dir: str | None = None) -> Path:
    dest_dir = pins_root / (field_dir or leaf.lower())
    dest_dir.mkdir(parents=True, exist_ok=True)
    pins = {
        f"{leaf}{suffix}": sha256((src / f"{leaf}{suffix}").read_bytes()).hexdigest()
        for suffix in detail.SOURCE_PIN_SUFFIXES
    }
    pin_path = dest_dir / "land.json"
    pin_path.write_text(json.dumps(pins, indent=2), encoding="utf-8")
    return pin_path


def _write_synthetic_source(
    src: Path, leaf: str, tree_xy: tuple[float, float], pins_root: Path | None = None
) -> dict[str, bytes]:
    src.mkdir(parents=True, exist_ok=True)
    files = {
        ".ted": _make_synthetic_ted(SYNTH_H, SYNTH_W, tree_xy),
        "_SHARED.cpd": _make_synthetic_cpd(SYNTH_H, SYNTH_W),
        "_SHARED.sob": _make_synthetic_sob(SYNTH_H, SYNTH_W, leaf),
        "_CTRL.sob": _make_synthetic_sob(SYNTH_H, SYNTH_W, leaf + "_CTRL"),
    }
    for suffix, data in files.items():
        (src / f"{leaf}{suffix}").write_bytes(data)
    if pins_root is not None:
        _write_synthetic_pins(pins_root, leaf, src)
    return files


def _ted_with(roads: list, props: list) -> bytes:
    groups = _groups(
        shape=(SYNTH_W, SYNTH_H),
        heights=[0] * (SYNTH_H * SYNTH_W),
        colour=bytes([120, 145, 130, 255] * (SYNTH_H * SYNTH_W)),
        material=bytes(SYNTH_H * SYNTH_W),
        extras=[(9, roads)],
    )
    groups[2] = _tree(140, props)
    return ted_container.encode(groups)


def _setup_guard_fixture(tmp: Path, leaf: str) -> tuple[Path, Path, Path, Path]:
    src = tmp / "src"
    pins = tmp / "maps"
    _write_synthetic_source(src, leaf, (-900.0, -1200.0), pins_root=pins)
    osm = tmp / "osm.json"
    osm.write_text(json.dumps(_make_synthetic_osm()), encoding="utf-8")
    return src, osm, _make_synthetic_config(tmp), pins


class DetailModuleTest(unittest.TestCase):
    def test_config_and_rotated_lambert93_projection(self):
        cfg = detail.load_config()
        self.assertEqual(set(cfg["tiers"]), {"intact", "damaged", "front"})
        self.assertGreaterEqual(len(cfg["destructible_extents"]), 20)
        east, north = detail.wgs84_to_lambert93(np.array([1.855]), np.array([49.655]))
        self.assertAlmostEqual(float(east[0]), 617277.802, delta=0.05)
        self.assertAlmostEqual(float(north[0]), 6951253.091, delta=0.05)
        # Non-zero attack bearing round-trip (270 deg and 245 deg)
        for bearing in (270.0, 245.0):
            lay = _make_synthetic_layout("V2_ROT_D0_1916", cy=16000.0, bearing_deg=bearing)
            lon, lat = _local_to_lonlat(650.0, -420.0, cy=16000.0, bearing_deg=bearing)
            xs, ys = detail._project_osm_way([(lon, lat)], lay, 10.0)
            self.assertAlmostEqual(float(xs[0]), 650.0, delta=0.5)
            self.assertAlmostEqual(float(ys[0]), -420.0, delta=0.5)

    def test_street_helpers_and_rut_handling(self):
        mask = np.zeros((15, 15), dtype=bool)
        mask[2:13, 2:13] = True
        eroded = street.erode(mask, 2)
        self.assertTrue(eroded[4:11, 4:11].all())
        self.assertFalse(eroded[3, 5])
        diag = np.zeros((6, 6), dtype=bool)
        diag[1, 1] = diag[2, 2] = True
        self.assertFalse(street.connected(diag, [(1, 1), (2, 2)]))
        diag[1, 2] = True
        self.assertTrue(street.connected(diag, [(1, 1), (2, 2)]))
        # Paired RUT overlays (forward or reversed) are ignored; standalone RUT tracks are kept as real tracks.
        paired_rev_rut = _textured_road(road_strip.RUT, 2800.0, -2800.0, -400.0, 4)
        standalone_rut = _textured_road(road_strip.RUT, -2800.0, 2800.0, 1200.0, 5)
        mixed_ted = ted.Terrain(
            _ted_with(
                [
                    _textured_road(road_strip.GRAVEL, -2800.0, 2800.0, -400.0, 1),
                    _textured_road(road_strip.GRAVEL, -2800.0, 2800.0, 400.0, 2),
                    _textured_road(road_strip.RUT, -2800.0, 2800.0, 400.0, 3),
                    paired_rev_rut,
                    standalone_rut,
                ],
                [],
            )
        )
        roads, roadside, _ = street.ted_roads(mixed_ted, 35.0, 40.0)
        self.assertEqual(len(roads), 3)
        self.assertEqual([r["kind"] for r in roads], ["gravel", "gravel", "track"])
        self.assertIsNotNone(roadside)
        # Rotated OBB road check catches corners poking into a standalone track even when centre is outside strip.
        segs = street.road_segments(roads)
        self.assertTrue(street.obb_hits_roads(segs, (1200.0, 0.0, 0.0), (140.0, 200.0), 0.0))
        self.assertFalse(street.obb_hits_roads(segs, (1380.0, 0.0, 0.0), (140.0, 340.0), 0.0))
        self.assertTrue(street.obb_hits_roads(segs, (1380.0, 0.0, 90.0), (140.0, 340.0), 0.0))
        self.assertTrue(street.obb_hits_roads(segs, (1380.0, 0.0, 45.0), (140.0, 340.0), 0.0))

        short_ted = ted.Terrain(_ted_with([_textured_road(road_strip.GRAVEL, 0.0, 20.0, 0.0, 1)], []))
        short_roads, short_side, _ = street.ted_roads(short_ted, 35.0, 40.0)
        self.assertEqual(len(short_roads), 1)
        self.assertEqual(len(short_roads[0]["pts"]), 2)
        self.assertIsNotNone(short_side)

        # Direct check_routes failure when a wall bisects the corridor
        free = np.ones((80, 80), dtype=bool)
        res = np.zeros((80, 80), dtype=bool)
        occ = np.zeros((80, 80), dtype=bool)
        self.assertTrue(street.check_routes(free, res, occ, [(15, 40), (65, 40)], [(10, 40)])["all_pass"])
        occ[40, :] = True
        blocked = street.check_routes(free, res, occ, [(15, 40), (65, 40)], [(10, 40)])
        self.assertFalse(blocked["foot_5cell_connected"])
        self.assertFalse(blocked["tank_11cell_connected"])
        self.assertFalse(blocked["all_pass"])

    def test_period_sheet_rejects_post_1914_village_and_keeps_historic(self):
        cfg = detail.load_config()
        layout = _make_synthetic_layout("V2_SYNTH_D0_1916")
        rgb = np.full((120, 120, 3), [200, 174, 142], dtype=np.uint8)
        bbox = (ORIGIN_E - 250.0, ORIGIN_N - 250.0, ORIGIN_E + 250.0, ORIGIN_N + 250.0)
        rgb[32:44, 70:82] = [156, 62, 68]
        sheet = detail.PeriodSheet(rgb=rgb, en_bbox=bbox, kind="etatmajor")

        bldgs = [
            *[{"x": 700.0 + i * 20.0, "y": 900.0, "historic_core": False} for i in range(6)],
            *[{"x": -1200.0 + i * 20.0, "y": -1100.0, "historic_core": False} for i in range(6)],
        ]
        kept, stats = detail._filter_by_period_sheet(bldgs, sheet, layout, cfg)
        self.assertEqual(stats["period_sheet_rejected_villages"], 1)
        self.assertEqual(stats["period_sheet_rejected_buildings"], 6)
        self.assertEqual(len(kept), 6)
        self.assertTrue(all(b["x"] > 0 and b["historic_core"] for b in kept))

    def test_detail_map_read_only_permissions_and_all_checks(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            src, pins = tmp / "source", tmp / "maps"
            leaf = "V2_SYNTH_D0_1916"
            raws = _write_synthetic_source(src, leaf, (-900.0, -1200.0), pins_root=pins)
            layout_path = tmp / "layout.json"
            layout_path.write_text(json.dumps(_make_synthetic_layout(leaf)), encoding="utf-8")
            osm_path = tmp / "osm.json"
            osm_path.write_text(json.dumps(_make_synthetic_osm()), encoding="utf-8")
            cfg_path = _make_synthetic_config(tmp)

            with self.assertRaises(ValueError):
                detail.detail_map(
                    detail.DetailInputs(src, layout_path, osm_path, "intact", config_path=cfg_path, pins_root=pins),
                    src,
                )

            reports = {}
            for tier in ("intact", "damaged", "front"):
                out = tmp / f"out_{tier}"
                rep = detail.detail_map(
                    detail.DetailInputs(src, layout_path, osm_path, tier, config_path=cfg_path, pins_root=pins), out
                )
                reports[tier] = rep
                self.assertTrue(rep["checks"]["all_passed"], f"{tier}: {rep['checks']}")
                self.assertEqual(stat.S_IMODE(out.stat().st_mode), DIR_PERM)
                self.assertEqual(stat.S_IMODE((out / f"{leaf}.ted").stat().st_mode), FILE_PERM)
                self.assertEqual((out / f"{leaf}_SHARED.cpd").read_bytes(), raws["_SHARED.cpd"])
                self.assertEqual((out / f"{leaf}_CTRL.sob").read_bytes(), raws["_CTRL.sob"])
                self.assertEqual((src / f"{leaf}.ted").read_bytes(), raws[".ted"])
                self.assertEqual((src / f"{leaf}_SHARED.sob").read_bytes(), raws["_SHARED.sob"])
                out_ted = ted.Terrain((out / f"{leaf}.ted").read_bytes())
                ted_uids = [scenery.uid(item) for _, _, item, _ in scene._props(out_ted)]
                self.assertEqual(len(ted_uids), len(set(ted_uids)))
                self.assertEqual(len(ted_uids), rep["total_ted_props"])
                out_sob = sob.Objects(out / f"{leaf}_SHARED.sob", (out / f"{leaf}_SHARED.sob").read_bytes())
                self.assertEqual(len(out_sob.doc["objects"]), 1 + rep["added_sob_props"])
                self.assertEqual(
                    len(out_sob.destructibles(detail.load_config()["destructible_extents"])), rep["added_sob_props"]
                )
                with Image.open(out / f"{leaf}_natural.png") as img:
                    self.assertEqual(img.mode, "RGB")

            self.assertEqual(reports["intact"]["counts_by_category"].get("wreck", 0), 0)
            self.assertGreater(reports["front"]["counts_by_category"].get("wreck", 0), 0)
            self.assertGreaterEqual(reports["damaged"]["filtering_counts"]["modern_tag_skipped"], 2)

    def test_depth_without_prior_never_marks_fresh_props_inherited(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            src, out, pins = tmp / "src", tmp / "out", tmp / "maps"
            leaf = "V2_SYNTH_D1_1916"
            _write_synthetic_source(src, leaf, (-900.0, -1200.0), pins_root=pins)
            lay = tmp / "lay.json"
            lay.write_text(json.dumps(_make_synthetic_layout(leaf, depth=1, cy=800.0)), encoding="utf-8")
            osm = tmp / "osm.json"
            osm.write_text(json.dumps(_make_synthetic_osm(cy=800.0)), encoding="utf-8")
            rep = detail.detail_map(
                detail.DetailInputs(src, lay, osm, "damaged", config_path=_make_synthetic_config(tmp), pins_root=pins),
                out,
            )
            self.assertTrue(rep["checks"]["all_passed"], rep["checks"])
            self.assertFalse(rep["inherited_from_prior"])
            self.assertTrue(all(not p["inherited"] for p in rep["props"]))

    def test_northward_and_southward_strip_inheritance(self):
        for direction in ("north", "south"):
            with self.subTest(direction=direction), tempfile.TemporaryDirectory() as tmp_str:
                tmp = Path(tmp_str)
                cfg_path = _make_synthetic_config(tmp)
                pins = tmp / "maps"
                src0, out0 = tmp / "src0", tmp / "out0"
                leaf0 = "V2_SYNTH_D0_1916"
                tree_y0 = -200.0 if direction == "north" else 200.0
                _write_synthetic_source(src0, leaf0, (-900.0, tree_y0), pins_root=pins)
                lay0 = tmp / "lay0.json"
                lay0.write_text(
                    json.dumps(_make_synthetic_layout(leaf0, depth=0, cy=0.0, attack_direction=direction)),
                    encoding="utf-8",
                )
                osm0 = tmp / "osm0.json"
                osm0.write_text(json.dumps(_make_synthetic_osm(cy=0.0)), encoding="utf-8")
                rep0 = detail.detail_map(
                    detail.DetailInputs(src0, lay0, osm0, "damaged", config_path=cfg_path, pins_root=pins), out0
                )
                self.assertTrue(rep0["checks"]["all_passed"])

                src1, out1 = tmp / "src1", tmp / "out1"
                leaf1 = "V2_SYNTH_D1_1916"
                cy1 = 800.0 if direction == "north" else -800.0
                _write_synthetic_source(src1, leaf1, (-900.0, -600.0), pins_root=pins)
                lay1 = tmp / "lay1.json"
                lay1.write_text(
                    json.dumps(_make_synthetic_layout(leaf1, depth=1, cy=cy1, attack_direction=direction)),
                    encoding="utf-8",
                )
                osm1 = tmp / "osm1.json"
                osm1.write_text(json.dumps(_make_synthetic_osm(cy=cy1)), encoding="utf-8")
                places1 = tmp / "places1.json"
                inh_y = -1100.0 if direction == "north" else 1100.0
                places1.write_text(json.dumps([{"name": "Carryham", "xy": [-700.0, inh_y]}]), encoding="utf-8")
                rep1 = detail.detail_map(
                    detail.DetailInputs(
                        src1,
                        lay1,
                        osm1,
                        "damaged",
                        places_path=places1,
                        prior_dir=out0,
                        config_path=cfg_path,
                        pins_root=pins,
                    ),
                    out1,
                )
                self.assertTrue(rep1["checks"]["all_passed"], rep1["checks"])
                self.assertEqual(rep1["attack_direction"], direction)
                self.assertTrue(rep1["inherited_from_prior"])
                self.assertGreater(rep1["inherited_named_buildings"], 0)
                self.assertEqual(
                    rep1["named_buildings_placed"],
                    rep1["fresh_named_buildings_placed"] + rep1["inherited_named_buildings"],
                )
                self.assertGreater(
                    rep1["inheritance_counts"]["inherited_sob"] + rep1["inheritance_counts"]["inherited_ted"], 0
                )
                self.assertTrue(rep1["inherited_counts_by_category"])
                self.assertEqual(
                    Counter(rep1["fresh_counts_by_category"]) + Counter(rep1["inherited_counts_by_category"]),
                    Counter(rep1["counts_by_category"]),
                )
                seam = rep1["seam_y"]
                for prop in rep1["props"]:
                    if direction == "north":
                        self.assertEqual(prop["inherited"], prop["y"] < seam)
                    else:
                        self.assertEqual(prop["inherited"], prop["y"] > seam)

    def test_negative_guards_and_validation(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            leaf = "V2_SYNTH_D1_1916"
            src, osm, cfg_path, pins = _setup_guard_fixture(tmp, leaf)

            # Missing shift.captured_seam_y on Depth >= 1 must fail
            bad_lay = _make_synthetic_layout(leaf, depth=1)
            del bad_lay["shift"]["captured_seam_y"]
            bad_lay_path = tmp / "bad_lay.json"
            bad_lay_path.write_text(json.dumps(bad_lay), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "captured_seam_y"):
                detail.detail_map(
                    detail.DetailInputs(src, bad_lay_path, osm, "intact", config_path=cfg_path, pins_root=pins),
                    tmp / "o1",
                )

            # prior_dir with out_dir == prior_dir must fail
            good_lay_path = tmp / "good_lay.json"
            good_lay_path.write_text(json.dumps(_make_synthetic_layout(leaf, depth=1)), encoding="utf-8")
            prior = tmp / "prior"
            prior.mkdir()
            with self.assertRaisesRegex(ValueError, "prior_dir"):
                detail.detail_map(
                    detail.DetailInputs(
                        src, good_lay_path, osm, "intact", prior_dir=prior, config_path=cfg_path, pins_root=pins
                    ),
                    prior,
                )

            # CPD/TED shape mismatch must fail
            bad_src, bad_pins = tmp / "bad_src", tmp / "bad_maps"
            _write_synthetic_source(bad_src, leaf, (-900.0, -1200.0))
            (bad_src / f"{leaf}_SHARED.cpd").write_bytes(_make_synthetic_cpd(SYNTH_H - 4, SYNTH_W))
            _write_synthetic_pins(bad_pins, leaf, bad_src)
            with self.assertRaisesRegex(ValueError, "shape mismatch"):
                detail.detail_map(
                    detail.DetailInputs(
                        bad_src, good_lay_path, osm, "intact", config_path=cfg_path, pins_root=bad_pins
                    ),
                    tmp / "o2",
                )

            # Tight prop caps must be respected even with churches/buildings/camps
            tight_cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
            tight_cfg["tiers"]["damaged"]["max_sob_props"] = 2
            tight_cfg["tiers"]["damaged"]["max_ted_props"] = 3
            tight_path = tmp / "tight.json"
            tight_path.write_text(json.dumps(tight_cfg), encoding="utf-8")
            d0_lay = tmp / "d0_lay.json"
            d0_lay.write_text(json.dumps(_make_synthetic_layout(leaf, depth=0)), encoding="utf-8")
            rep = detail.detail_map(
                detail.DetailInputs(src, d0_lay, osm, "damaged", config_path=tight_path, pins_root=pins), tmp / "o3"
            )
            self.assertLessEqual(rep["total_sob_props"], 2)
            self.assertLessEqual(rep["total_ted_props"], 3)
            self.assertTrue(rep["checks"]["all_passed"], rep["checks"])

    def test_inherited_ted_guard_and_incomplete_cli(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            leaf = "V2_SYNTH_D1_1916"
            src, osm, cfg_path, pins = _setup_guard_fixture(tmp, leaf)
            cfg = detail.load_config(cfg_path)
            lay = _make_synthetic_layout(leaf, depth=0)
            d0_lay = tmp / "d0_lay.json"
            d0_lay.write_text(json.dumps(lay), encoding="utf-8")
            good_lay_path = tmp / "good_lay.json"
            good_lay_path.write_text(json.dumps(_make_synthetic_layout(leaf, depth=1)), encoding="utf-8")

            # Guard masks must exclude firing banks, HQ cores, and HQ horizontal sockets from dressing
            zeros = np.zeros((SYNTH_H, SYNTH_W), dtype=bool)
            masks = detail._build_guard_masks(lay, (SYNTH_H, SYNTH_W), (zeros, zeros, zeros, zeros), cfg)
            for xy in ((-900.0, -240.0), (0.0, -2100.0), (500.0, -2100.0)):
                r, c = detail._clamped_rc((SYNTH_H, SYNTH_W), *xy)
                self.assertTrue(masks["dress_blocked"][r, c], f"expected dress_blocked at {xy}")
                self.assertTrue(masks["bldg_blocked"][r, c], f"expected bldg_blocked at {xy}")

            # Inherited TED ruin landing on a new HQ pad must be skipped rather than breaking hq_pad_ok
            prior_ted_dir = tmp / "prior_ted_clash"
            prior_ted_dir.mkdir()
            clash_ruin = scenery.build(
                "p_farms_House_01_RuinA", (0.0, -1300.0, 0.0, 0.0), 2002, defaults=cfg["ted_defaults"]
            )
            prior_ted_bytes = _ted_with([_textured_road(road_strip.GRAVEL, -2800.0, 2800.0, -400.0, 1)], [clash_ruin])
            prior_sob_bytes = _make_synthetic_sob(SYNTH_H, SYNTH_W, leaf)
            (prior_ted_dir / f"{leaf}.ted").write_bytes(prior_ted_bytes)
            (prior_ted_dir / f"{leaf}_SHARED.sob").write_bytes(prior_sob_bytes)
            (prior_ted_dir / f"{leaf}_detail_report.json").write_text(
                json.dumps(
                    {
                        "leaf": leaf,
                        "map_id": "synth-d0",
                        "source_sha256": {
                            f"{leaf}{s}": sha256((src / f"{leaf}{s}").read_bytes()).hexdigest()
                            for s in detail.SOURCE_PIN_SUFFIXES
                        },
                        "output_sha256": {
                            f"{leaf}.ted": sha256(prior_ted_bytes).hexdigest(),
                            f"{leaf}_SHARED.sob": sha256(prior_sob_bytes).hexdigest(),
                        },
                    }
                ),
                encoding="utf-8",
            )
            rep_clash = detail.detail_map(
                detail.DetailInputs(
                    src, good_lay_path, osm, "damaged", prior_dir=prior_ted_dir, config_path=cfg_path, pins_root=pins
                ),
                tmp / "o4",
            )
            self.assertGreaterEqual(rep_clash["inheritance_counts"]["inherited_ted_skipped"], 1)
            self.assertTrue(rep_clash["checks"]["hq_pad_ok"])
            self.assertTrue(rep_clash["checks"]["all_passed"], rep_clash["checks"])

            # Incomplete --period-sheet / --period-bbox CLI flags must fail
            with self.assertRaisesRegex(ValueError, "--period-sheet"):
                detail.main(
                    [
                        "--source-dir",
                        str(src),
                        "--layout",
                        str(d0_lay),
                        "--osm",
                        str(osm),
                        "--tier",
                        "intact",
                        "--out-dir",
                        str(tmp / "o5"),
                        "--period-sheet",
                        str(tmp / "missing.png"),
                    ]
                )

    def test_cli_entrypoint(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            src, out, pins = tmp / "src", tmp / "out", tmp / "maps"
            leaf = "V2_SYNTH_D0_1916"
            _write_synthetic_source(src, leaf, (-900.0, -1200.0), pins_root=pins)
            lay = tmp / "lay.json"
            lay.write_text(json.dumps(_make_synthetic_layout(leaf)), encoding="utf-8")
            osm = tmp / "osm.json"
            osm.write_text(json.dumps(_make_synthetic_osm()), encoding="utf-8")
            sheet_path = tmp / "sheet.png"
            Image.fromarray(np.full((40, 40, 3), [200, 174, 142], dtype=np.uint8)).save(sheet_path)
            rc = detail.main(
                [
                    "--source-dir",
                    str(src),
                    "--layout",
                    str(lay),
                    "--osm",
                    str(osm),
                    "--tier",
                    "intact",
                    "--out-dir",
                    str(out),
                    "--pins-root",
                    str(pins),
                    "--period-sheet",
                    str(sheet_path),
                    "--period-bbox",
                    str(ORIGIN_E - 250.0),
                    str(ORIGIN_N - 250.0),
                    str(ORIGIN_E + 250.0),
                    str(ORIGIN_N + 250.0),
                ]
            )
            self.assertEqual(rc, 0)
            self.assertEqual(
                sha256((out / f"{leaf}_SHARED.cpd").read_bytes()).hexdigest(),
                sha256((src / f"{leaf}_SHARED.cpd").read_bytes()).hexdigest(),
            )
            parsed = editor.parse_sob(out / f"{leaf}_SHARED.sob", (out / f"{leaf}_SHARED.sob").read_bytes())[1]
            self.assertGreaterEqual(len(parsed["objects"]), 1)

    def test_village_runs_church_setting_axis_and_rear_gardens(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            src, out, pins = tmp / "src", tmp / "out", tmp / "maps"
            leaf = "V2_VILL_D0_1916"
            _write_synthetic_source(src, leaf, (-1100.0, -1400.0), pins_root=pins)
            lay = _make_synthetic_layout(leaf)
            # Move flags slightly off-road so we can test a >=4-house run + opposite return + pair + lone rollback.
            lay["flags"]["attacker"]["A"]["xy"] = [-1150.0, -700.0]
            lay["flags"]["defender"]["X"]["xy"] = [1150.0, 700.0]
            lay_path = tmp / "lay.json"
            lay_path.write_text(json.dumps(lay), encoding="utf-8")
            survey_path = tmp / "survey.json"
            survey_path.write_text(
                json.dumps(
                    {
                        "terrain_features": {
                            "villages_and_historic_sites": {
                                "villages_and_hamlets": [
                                    {"name": "Runville", "world_xy_local": [-700.0, 1100.0]},
                                    {"name": "Pairham", "world_xy_local": [700.0, -1000.0]},
                                    {"name": "Loneham", "world_xy_local": [-700.0, -1400.0]},
                                    {"name": "NoChurchHam", "world_xy_local": [700.0, 1500.0]},
                                ]
                            }
                        }
                    }
                ),
                encoding="utf-8",
            )
            cfg_path = _make_synthetic_config(tmp)
            cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
            cfg["guards"]["village_match_radius_u"] = 850.0
            cfg["guards"]["church_setting_radius_u"] = 650.0
            cfg_path.write_text(json.dumps(cfg), encoding="utf-8")

            elements: list[dict] = []
            nid, wid = 1, 2000
            spots = [
                # Runville: 4-house skewed run on west side + church at y=740 + far east opposite return at y=1410.
                (-700.0, 580.0, "house", 38.0),
                (-700.0, 960.0, "house", 36.0),
                (-700.0, 1340.0, "house", 40.0),
                (-700.0, 1620.0, "house", 35.0),
                (-100.0, 740.0, "church", 42.0),
                (-100.0, 1410.0, "house", 39.0),
                # Pairham: 2-house hamlet (tests _attach_village_pair).
                (700.0, -760.0, "house", 33.0),
                (700.0, -1180.0, "house", 31.0),
                # Loneham: 1 isolated house on west road (must be rolled back; no lone named singleton).
                (-700.0, -1400.0, "house", 25.0),
                # NoChurchHam: road-adjacent church (300u <= 750u) with 0 nearby houses (tests church-setting rollback).
                (700.0, 1500.0, "church", 0.0),
            ]
            for cx, cy_pt, btag, rot_deg in spots:
                nid, wid = _add_osm_building(elements, (nid, wid), (cx, cy_pt, rot_deg), btag)
            osm_path = tmp / "osm.json"
            osm_path.write_text(json.dumps({"elements": elements}), encoding="utf-8")
            rep = detail.detail_map(
                detail.DetailInputs(
                    src, lay_path, osm_path, "intact", survey_path=survey_path, config_path=cfg_path, pins_root=pins
                ),
                out,
            )
            self.assertTrue(rep["checks"]["all_passed"], rep["checks"])
            bldgs = [p for p in rep["props"] if p["category"] in detail.BUILDING_CATEGORIES]
            churches = [p for p in bldgs if p["category"] in detail.CHURCH_CATEGORIES]
            # Village church in Runville placed; road-adjacent NoChurchHam church with 0 neighbours rolled back.
            self.assertEqual(len(churches), 1)
            self.assertEqual(churches[0]["village"], "Runville")
            # Runville builds a >=3-house run on the west side plus an opposite return outside church_setting_radius_u.
            run_bldgs = [p for p in bldgs if p["village"] == "Runville"]
            west_road_x = -400.0
            opp_return_min_y = 1350.0
            self.assertGreaterEqual(sum(1 for p in run_bldgs if p["x"] < west_road_x), 3)
            self.assertTrue(any(p["x"] > west_road_x and p["y"] > opp_return_min_y for p in run_bldgs))
            # Pairham places both paired cottages; Loneham lone singleton is omitted.
            self.assertEqual(sum(1 for p in bldgs if p["village"] == "Pairham"), 2)
            self.assertEqual(sum(1 for p in bldgs if p["village"] == "Loneham"), 0)
            # Every village building aligned within 15 deg of the north-south street axis (90 deg or 0 deg).
            for bp in bldgs:
                self.assertLessEqual(detail._axis_dev_90(bp["yaw_deg"], 90.0), 15.0)
            # Intact SOB houses (including large footprints) receive rear gardens strictly behind their nearest house.
            gardens = [p for p in rep["props"] if p["category"] == "garden"]
            self.assertGreaterEqual(len(gardens), len(bldgs))
            for gp in gardens:
                nb = min(bldgs, key=lambda b: math.hypot(gp["x"] - b["x"], gp["y"] - b["y"]))
                road_x = west_road_x if nb["x"] < 0.0 else 400.0
                if nb["x"] < road_x:
                    self.assertLess(gp["x"], nb["x"])
                else:
                    self.assertGreater(gp["x"], nb["x"])

    def test_church_fallback_pose_selection(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            src, leaf, pins = tmp / "src", "V2_CHFB_D0_1916", tmp / "maps"
            _write_synthetic_source(src, leaf, (-1100.0, -1400.0), pins_root=pins)
            lay_path = tmp / "lay.json"
            lay_path.write_text(json.dumps(_make_synthetic_layout(leaf)), encoding="utf-8")
            osm_path = tmp / "osm.json"
            osm_path.write_text(json.dumps({"elements": []}), encoding="utf-8")
            cfg_path = _make_synthetic_config(tmp)
            cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
            cfg["guards"]["church_setting_radius_u"] = 650.0
            cfg_path.write_text(json.dumps(cfg), encoding="utf-8")
            ctx_fb, *_ = detail._build_context(
                detail.DetailInputs(src, lay_path, osm_path, "intact", config_path=cfg_path, pins_root=pins), cfg
            )
            detail._add_prop(
                ctx_fb,
                ("SOB", "building_intact", "p_farm_House_03A_Destroyable"),
                (-700.0, 580.0, 90.0),
                (210.0, 210.0),
            )
            detail._add_prop(
                ctx_fb,
                ("SOB", "building_intact", "p_farm_House_03A_Destroyable"),
                (-700.0, 960.0, 90.0),
                (210.0, 210.0),
            )
            ok_fb = detail._try_admit_church_with_setting(
                ctx_fb,
                ("church_intact", "p_town_church_00_Destroyable", (350.0, 380.0), "Runville"),
                [(0.0, 700.0, 1500.0, 90.0), (120.0, -100.0, 740.0, 90.0)],
                [],
                float(cfg["guards"]["max_foundation_dev_u"]),
            )
            self.assertTrue(ok_fb)
            self.assertEqual(ctx_fb.placed[-1].x, -100.0)

    def test_church_cap_spacing_and_round3_guards(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            src, out, pins = tmp / "src", tmp / "out", tmp / "maps"
            leaf = "V2_R3_D0_1916"
            _write_synthetic_source(src, leaf, (-1100.0, -1400.0))
            sh_path = src / f"{leaf}_SHARED.sob"
            sh_obj = sob.Objects(sh_path, sh_path.read_bytes())
            # Add a rotated pre-existing wire prop to verify FACING yaw parsing and existing-SOB accounting.
            sh_with_wire = sh_obj.append_destructibles(
                [{"prop_type": "P_BARBED_WIRE_00_DESTROYABLE", "x": 100.0, "y": 500.0, "z": 10.0, "yaw_deg": 90.0}]
            )
            sh_path.write_bytes(sh_with_wire)
            _write_synthetic_pins(pins, leaf, src)
            lay = _make_synthetic_layout(leaf)
            lay["grid"]["origin_en_epsg2154"] = [ORIGIN_E + 2000.0, ORIGIN_N + 2000.0]
            lay_path = tmp / "lay.json"
            lay_path.write_text(json.dumps(lay), encoding="utf-8")
            # No survey villages -> all churches are Outlying Farm so spacing + per-map cap are directly exercised.
            survey_path = tmp / "survey.json"
            survey_path.write_text(
                json.dumps({"calibration_and_footprint": {"crs": "EPSG:2154", "origin_en": [ORIGIN_E, ORIGIN_N]}}),
                encoding="utf-8",
            )
            places_path = tmp / "places.json"
            places_path.write_text(json.dumps([{"name": "Placeham", "xy": [-800.0, 900.0]}]), encoding="utf-8")
            elements: list[dict] = []
            nid, wid = 1, 1
            # OSM place node outside Placeham osm_place_dedup_u (800u) tests _osm_place_centers.
            lon_p, lat_p = _local_to_lonlat(-800.0, 1750.0)
            elements.append(
                {"type": "node", "id": nid, "lon": lon_p, "lat": lat_p, "tags": {"place": "hamlet", "name": "Osmham"}}
            )
            nid += 1
            for cx, cy_pt, btag in (
                # Two distinct named hamlets (Placeham & Osmham) whose churches are 400u apart in NW:
                # church_min_spacing_u (1200u) must reject the second even across shifted candidate poses.
                (-760.0, 680.0, "house"),
                (-100.0, 1180.0, "house"),
                (-800.0, 1100.0, "church"),
                (-800.0, 1500.0, "church"),
                # Well-spaced Outlying Farm cluster at SE (~2840u from NW -> admitted as church #2).
                (760.0, -700.0, "house"),
                (100.0, -1250.0, "house"),
                (800.0, -1250.0, "church"),
                # Third well-spaced Outlying Farm cluster at NE (~1650u from NW, ~2750u from SE)
                # -> rejected by max_churches_per_map=2.
                (780.0, 640.0, "house"),
                (120.0, 1500.0, "house"),
                (800.0, 1500.0, "church"),
            ):
                nid, wid = _add_osm_building(elements, (nid, wid), (cx, cy_pt, 0.0), btag)
            osm_path = tmp / "osm.json"
            osm_path.write_text(json.dumps({"elements": elements}), encoding="utf-8")
            cfg_path = _make_synthetic_config(tmp)
            cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
            cfg["guards"]["village_match_radius_u"] = 900.0
            cfg["guards"]["church_min_spacing_u"] = 1200.0
            cfg["guards"]["max_churches_per_map"] = 2
            cfg_path.write_text(json.dumps(cfg), encoding="utf-8")
            rep = detail.detail_map(
                detail.DetailInputs(
                    src,
                    lay_path,
                    osm_path,
                    "intact",
                    survey_path=survey_path,
                    places_path=places_path,
                    config_path=cfg_path,
                    copy_untouched=False,
                    pins_root=pins,
                ),
                out,
            )
            self.assertTrue(rep["checks"]["all_passed"], rep["checks"])
            self.assertTrue(rep["checks"]["roads_clear_ok"])
            self.assertTrue(rep["checks"]["tracks_clear_ok"])
            self.assertTrue(rep["checks"]["river_crossings_ok"])
            self.assertTrue(rep["checks"]["wire_ok"])
            self.assertTrue(rep["checks"]["tanks_can_pass_ok"])
            self.assertEqual(rep["existing_sob_props"], 1)
            self.assertEqual(rep["total_sob_props"], rep["added_sob_props"] + 1)
            self.assertIn("Placeham", rep["named_villages_known"])
            self.assertIn("Osmham", rep["named_villages_known"])
            self.assertFalse((out / f"{leaf}_SHARED.cpd").exists())
            churches = [p for p in rep["props"] if p["category"] in detail.CHURCH_CATEGORIES]
            self.assertEqual(len(churches), 2)
            self.assertGreaterEqual(
                math.hypot(churches[0]["x"] - churches[1]["x"], churches[0]["y"] - churches[1]["y"]),
                cfg["guards"]["church_min_spacing_u"],
            )
            # Pre-existing wire yaw=90 parsed accurately and never overlapped.
            wire_clear = float(cfg["guards"]["wire_clear_pad_u"])
            self.assertTrue(all(math.hypot(p["x"] - 100.0, p["y"] - 500.0) >= wire_clear for p in rep["props"]))

    def test_river_crossings_wire_apron_and_pairwise_route_preservation(self):
        # 1. Pairwise connected-component preservation still catches splits on pre-pinched maps.
        free = np.ones((80, 80), dtype=bool)
        res = np.zeros((80, 80), dtype=bool)
        occ = np.zeros((80, 80), dtype=bool)
        # Pinch objective 2 inside an isolated pocket; objectives 0 & 1 remain connected.
        free[68:76, 68:76] = False
        free[71:73, 71:73] = True
        objs = [(15, 40), (50, 40), (72, 72)]
        gates = [(10, 40)]
        base = street.check_routes(free, res, occ, objs, gates)
        self.assertFalse(base["tank_11cell_connected"])
        self.assertIn((0, 1), base["tank_connected_pairs"])
        # Now sever the link between 0 and 1: pairwise check must reject it even though baseline tank_ok was False.
        occ[32, :] = True
        severed = street.check_routes(free, res, occ, objs, gates)
        self.assertFalse(base["tank_connected_pairs"].issubset(severed["tank_connected_pairs"]))

        # 2. Full-width river with 3 dry crossings detected and narrowing one crossing is caught.
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            src, leaf, pins = tmp / "src", "V2_RIV_D0_1916", tmp / "maps"
            _write_synthetic_source(src, leaf, (-1100.0, -1400.0), pins_root=pins)
            cpd_p = src / f"{leaf}_SHARED.cpd"
            pl = cpd.Passability(cpd_p.read_bytes())
            ring_sf = (pl.primary[:, :, cpd.RESERVE_LANE].T != 0).copy()
            mv_sf = np.zeros(pl.movement.T.shape, dtype=np.uint8)
            in_play = ((pl.movement.T & cpd.OUTSIDE) == 0) & ~ring_sf
            # Carve a 5-cell full-width PIT river across rows 78..82 with 3 dry bridges.
            mv_sf[78:83, :] = np.where(in_play[78:83, :], cpd.PIT, 0)
            for c0, c1 in ((20, 34), (58, 72), (96, 110)):
                mv_sf[78:83, c0:c1] = 0
            lay = _make_synthetic_layout(leaf)
            t_obj = ted.Terrain((src / f"{leaf}.ted").read_bytes())
            pl2 = cpd.Passability(cpd.Passability(pl.blank()).ground(mv_sf, np.zeros_like(mv_sf), ring_sf))
            sites_xy = [tuple(v["xy"]) for v in lay["hqs"].values()] + [
                tuple(v["xy"]) for side in ("attacker", "defender") for v in lay["flags"][side].values()
            ]
            riv0 = defence.river_crossings(t_obj, pl2, sites_xy)
            self.assertTrue(riv0["has_full_width_river"])
            self.assertEqual(riv0["crossings"], 3)
            self.assertEqual(riv0["tank_crossings"], 3)
            # Blocking the middle bridge drops crossing count from 3 to 2.
            block = np.zeros(mv_sf.shape, dtype=bool)
            block[76:85, 58:72] = True
            riv1 = defence.river_crossings(t_obj, pl2, sites_xy, block)
            self.assertEqual(riv1["crossings"], 2)
            self.assertEqual(riv1["tank_crossings"], 2)

            # 3. Wire check catches both pre-existing wire overlap and blocked opening wire apron.
            cfg = detail.load_config()
            lay_p = tmp / "lay.json"
            lay_p.write_text(json.dumps(lay), encoding="utf-8")
            osm_p = tmp / "osm.json"
            osm_p.write_text(json.dumps({"elements": []}), encoding="utf-8")
            ctx, *_ = detail._build_context(detail.DetailInputs(src, lay_p, osm_p, "intact", pins_root=pins), cfg)
            ctx.existing_wire = [(100.0, 500.0, 90.0, (160.0, 120.0))]
            self.assertTrue(detail._wire_check(ctx, np.zeros(ctx.z.shape, dtype=bool)))
            # Blocking the entire apron fails _wire_check.
            self.assertFalse(detail._wire_check(ctx, np.ones(ctx.z.shape, dtype=bool)))
            # Placing a prop on top of existing wire fails _wire_check.
            detail._add_prop(
                ctx, ("SOB", "wall", "p_farms_RockFenceA_00_Destroyable"), (100.0, 500.0, 0.0), (130.0, 40.0)
            )
            self.assertFalse(detail._wire_check(ctx, np.zeros(ctx.z.shape, dtype=bool)))

    def test_round4_dead_trees_meadow_camps_and_bush_wall_gap(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            leaf = "V2_R4_D0_1916"
            src, osm_path, cfg_path, pins = _setup_guard_fixture(tmp, leaf)
            lay = _make_synthetic_layout(leaf)
            lay_path = tmp / "lay.json"
            lay_path.write_text(json.dumps(lay), encoding="utf-8")
            rep = detail.detail_map(
                detail.DetailInputs(src, lay_path, osm_path, "damaged", config_path=cfg_path, pins_root=pins),
                tmp / "out",
            )
            self.assertTrue(rep["checks"]["all_passed"], rep["checks"])
            self.assertTrue(rep["checks"]["dead_trees_in_woods_or_shelled_ok"])
            self.assertTrue(rep["checks"]["no_open_meadow_camp_ok"])
            self.assertTrue(rep["checks"]["bush_wall_gap_ok"])
            # Zero dead trees inside village gardens/orchards; zero camps outside HQ depot radius.
            cfg = detail.load_config(cfg_path)
            hqs = [tuple(v["xy"]) for v in lay["hqs"].values()]
            camp_max = float(cfg["guards"]["hq_camp_max_radius_u"]) + 1.0
            for prop in rep["props"]:
                if prop["category"] == "tree_dead":
                    self.assertEqual(prop["village"], "")
                if prop["category"] == "camp":
                    self.assertTrue(any(math.hypot(prop["x"] - hx, prop["y"] - hy) <= camp_max for hx, hy in hqs))
            # Direct negative checks: bush next to wall, dead tree in open meadow, and open-meadow sandbag must fail.
            ctx, *_ = detail._build_context(
                detail.DetailInputs(src, lay_path, osm_path, "damaged", config_path=cfg_path, pins_root=pins), cfg
            )
            base_routes = street.check_routes(
                ctx.play_free, ctx.reserve, ctx.sob_occ, ctx.hqs_rc + ctx.flags_rc, ctx.gates_rc
            )
            detail._add_prop(
                ctx, ("SOB", "wall", "p_farms_RockFenceA_00_Destroyable"), (500.0, 600.0, 0.0), (130.0, 40.0)
            )
            detail._add_prop(ctx, ("TED", "garden", "p_tree_Bush_Cluster_00"), (500.0, 630.0, 0.0), (60.0, 60.0))
            detail._add_prop(ctx, ("TED", "tree_dead", "P_TREE_DEAD_03"), (900.0, 1400.0, 0.0), (70.0, 70.0))
            detail._add_prop(ctx, ("SOB", "camp", "p_sandbags_Short_00_Destroyable"), (900.0, 0.0, 0.0), (170.0, 80.0))
            bad_checks, _ = detail._evaluate_checks(ctx, base_routes, True)
            self.assertFalse(bad_checks["bush_wall_gap_ok"])
            self.assertFalse(bad_checks["dead_trees_in_woods_or_shelled_ok"])
            self.assertFalse(bad_checks["no_open_meadow_camp_ok"])
            self.assertFalse(bad_checks["all_passed"])
            self.assertIn("fresh_counts_by_category", rep)
            self.assertIn("inherited_counts_by_category", rep)

    def test_round4_dead_tree_mask_and_wall_rollback(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            leaf = "V2_R4B_D0_1916"
            src, osm_path, cfg_path, pins = _setup_guard_fixture(tmp, leaf)
            lay = _make_synthetic_layout(leaf)
            lay_path = tmp / "lay_rb.json"
            lay_path.write_text(json.dumps(lay), encoding="utf-8")
            cfg = detail.load_config(cfg_path)

            # Verify _snapshot_ctx/_restore_ctx rolls back wall_bush_blocked cleanly.
            ctx_rb, *_ = detail._build_context(
                detail.DetailInputs(src, lay_path, osm_path, "damaged", config_path=cfg_path, pins_root=pins), cfg
            )
            snap = detail._snapshot_ctx(ctx_rb)
            detail._add_prop(
                ctx_rb, ("SOB", "building_intact", "p_farm_House_03A_Destroyable"), (500.0, 600.0, 0.0), (210.0, 210.0)
            )
            self.assertTrue(ctx_rb.wall_bush_blocked.any())
            detail._restore_ctx(ctx_rb, snap)
            self.assertFalse(ctx_rb.wall_bush_blocked.any())

            # Verify _build_dead_tree_mask positive and negative paths and dead_tree_bldg_clear_u.
            class _FakeMat:
                def __init__(self, diffuse: str) -> None:
                    self.diffuse = diffuse

            class _FakeTerrain:
                def __init__(self, shape: tuple[int, int]) -> None:
                    self.shape = shape
                    self.palette = [
                        _FakeMat("wt_grass_05_d"),
                        _FakeMat("wt_rdt_forestfloor_07_d"),
                        _FakeMat("wt_craters_01_01"),
                    ]
                    self.material = np.zeros(shape, dtype=np.uint8)

            ft = _FakeTerrain((SYNTH_H, SYNTH_W))
            mov_dt = np.zeros((SYNTH_H, SYNTH_W), dtype=np.uint8)
            cfg_dt = json.loads(cfg_path.read_text(encoding="utf-8"))
            cfg_dt["guards"]["zone_front_max_u"] = 600.0
            mov_dt[60, 40] = cpd.MOVEMENT
            mov_dt[60, 41] = cpd.PIT
            ft.material[70, 90] = 1
            ft.material[80, 70] = 2
            ft.material[145, 70] = 2
            fl = np.asarray(lay["front_lines"], dtype=float)
            dt_mask = detail._build_dead_tree_mask(ft, mov_dt, fl, cfg_dt)
            self.assertTrue(bool(dt_mask[60, 42]))
            self.assertFalse(bool(dt_mask[60, 41]))
            self.assertTrue(bool(dt_mask[70, 90]))
            self.assertTrue(bool(dt_mask[80, 70]))
            self.assertFalse(bool(dt_mask[145, 70]))
            self.assertFalse(bool(dt_mask[30, 70]))

            # _can_place_dead_tree allows dead tree on allowed ground away from buildings, rejects near building.
            ctx_rb.dead_tree_allowed[:] = False
            tr, tc = detail._clamped_rc((SYNTH_H, SYNTH_W), 600.0, 600.0)
            ctx_rb.dead_tree_allowed[tr, tc] = True
            self.assertTrue(detail._can_place_dead_tree(ctx_rb, 600.0, 600.0))
            detail._add_prop(
                ctx_rb, ("SOB", "building_intact", "p_farm_House_03A_Destroyable"), (700.0, 600.0, 0.0), (210.0, 210.0)
            )
            self.assertFalse(detail._can_place_dead_tree(ctx_rb, 600.0, 600.0))

    def test_source_pin_guard_stale_missing_and_duplicate(self):
        # Real repository maps/ signed pins must load cleanly with all 248 unique campaign leaves.
        master_pins = detail.load_signed_source_pins()
        self.assertGreaterEqual(len(master_pins), 248)
        self.assertEqual(master_pins["V2_THIONVILLE_EXT_SLICE2_ALLIED_1916"][0].name, "revised.json")

        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            leaf0 = "V2_PIN_D0_1916"
            src0, osm0, cfg_path, _ = _setup_guard_fixture(tmp, leaf0)
            lay0 = tmp / "lay0.json"
            lay0.write_text(json.dumps(_make_synthetic_layout(leaf0, depth=0)), encoding="utf-8")

            # 1. Each of the three inputs stale in isolation must be refused BEFORE creating out_dir.
            stale_hex = "0" * detail.SHA256_HEX_LEN
            for suffix in detail.SOURCE_PIN_SUFFIXES:
                with self.subTest(stale_input=suffix):
                    stale_pins = tmp / f"pins_stale_{suffix.replace('.', '_')}"
                    pin_file = _write_synthetic_pins(stale_pins, leaf0, src0)
                    rec = json.loads(pin_file.read_text(encoding="utf-8"))
                    rec[f"{leaf0}{suffix}"] = stale_hex if rec[f"{leaf0}{suffix}"] != stale_hex else "f" * 64
                    pin_file.write_text(json.dumps(rec), encoding="utf-8")
                    out_stale = tmp / f"out_stale_{suffix.replace('.', '_')}"
                    with self.assertRaisesRegex(ValueError, f"stale source .*{suffix.replace('.', r'[.]')}"):
                        detail.detail_map(
                            detail.DetailInputs(src0, lay0, osm0, "intact", config_path=cfg_path, pins_root=stale_pins),
                            out_stale,
                        )
                    self.assertFalse(out_stale.exists())

            # 2. Missing field record and missing key inside land.json must fail closed before any output.
            empty_other = tmp / "pins_missing_field"
            _write_synthetic_source(tmp / "other_src", "V2_OTHER_1916", (-900.0, -1200.0), pins_root=empty_other)
            out_miss = tmp / "out_missing_field"
            with self.assertRaisesRegex(ValueError, "missing signed pin record"):
                detail.detail_map(
                    detail.DetailInputs(src0, lay0, osm0, "intact", config_path=cfg_path, pins_root=empty_other),
                    out_miss,
                )
            self.assertFalse(out_miss.exists())

            pins_miss_key = tmp / "pins_missing_key"
            pk_file = _write_synthetic_pins(pins_miss_key, leaf0, src0)
            pk_rec = json.loads(pk_file.read_text(encoding="utf-8"))
            del pk_rec[f"{leaf0}_SHARED.cpd"]
            pk_file.write_text(json.dumps(pk_rec), encoding="utf-8")
            out_miss_key = tmp / "out_missing_key"
            with self.assertRaisesRegex(ValueError, "missing signed pin"):
                detail.detail_map(
                    detail.DetailInputs(src0, lay0, osm0, "intact", config_path=cfg_path, pins_root=pins_miss_key),
                    out_miss_key,
                )
            self.assertFalse(out_miss_key.exists())

            # 3. Duplicate field records (across directories AND duplicate JSON keys) must fail closed.
            pins_dup_dir = tmp / "pins_dup_dir"
            for fdir in ("field_a", "field_b"):
                _write_synthetic_pins(pins_dup_dir, leaf0, src0, field_dir=fdir)
            out_dup_dir = tmp / "out_dup_dir"
            with self.assertRaisesRegex(ValueError, "duplicate signed pin record"):
                detail.detail_map(
                    detail.DetailInputs(src0, lay0, osm0, "intact", config_path=cfg_path, pins_root=pins_dup_dir),
                    out_dup_dir,
                )
            self.assertFalse(out_dup_dir.exists())

            pins_dup_key = tmp / "pins_dup_key"
            dk_file = _write_synthetic_pins(pins_dup_key, leaf0, src0)
            dk_rec = json.loads(dk_file.read_text(encoding="utf-8"))
            dk_file.write_text(
                f'{{"{leaf0}.ted": "{dk_rec[f"{leaf0}.ted"]}", "{leaf0}.ted": "{dk_rec[f"{leaf0}.ted"]}", '
                f'"{leaf0}_SHARED.sob": "{dk_rec[f"{leaf0}_SHARED.sob"]}", '
                f'"{leaf0}_SHARED.cpd": "{dk_rec[f"{leaf0}_SHARED.cpd"]}"}}',
                encoding="utf-8",
            )
            out_dup_key = tmp / "out_dup_key"
            with self.assertRaisesRegex(ValueError, "duplicate key"):
                detail.detail_map(
                    detail.DetailInputs(src0, lay0, osm0, "intact", config_path=cfg_path, pins_root=pins_dup_key),
                    out_dup_key,
                )
            self.assertFalse(out_dup_key.exists())

    def test_source_pin_guard_revised_and_stale_prior(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            leaf0, leaf1 = "V2_PIN_D0_1916", "V2_PIN_D1_1916"
            src0, osm0, cfg_path, _ = _setup_guard_fixture(tmp, leaf0)
            lay0 = tmp / "lay0.json"
            lay0.write_text(json.dumps(_make_synthetic_layout(leaf0, depth=0)), encoding="utf-8")
            stale_hex = "0" * detail.SHA256_HEX_LEN
            k_ted, k_sob, k_cpd = f"{leaf0}.ted", f"{leaf0}_SHARED.sob", f"{leaf0}_SHARED.cpd"

            # revised.json supersedes stale land.json in the same field directory (matching bezonvaux/ornes).
            pins_rev = tmp / "pins_revised"
            rev_land = _write_synthetic_pins(pins_rev, leaf0, src0)
            rev_land.with_name("revised.json").write_text(rev_land.read_text(encoding="utf-8"), encoding="utf-8")
            rev_land.write_text(json.dumps({k_ted: stale_hex, k_sob: stale_hex, k_cpd: stale_hex}), encoding="utf-8")
            out0 = tmp / "out0"
            rep0 = detail.detail_map(
                detail.DetailInputs(src0, lay0, osm0, "intact", config_path=cfg_path, pins_root=pins_rev), out0
            )
            self.assertTrue(rep0["checks"]["all_passed"])
            self.assertEqual(rep0["expected_source_sha256"], rep0["source_sha256"])
            self.assertTrue(rep0["source_pins_path"].endswith("revised.json"))

            # Stale prior_dir parent (for any of the 3 source hashes) must block child inheritance before output.
            src1 = tmp / "src1"
            _write_synthetic_source(src1, leaf1, (-900.0, -600.0), pins_root=pins_rev)
            lay1 = tmp / "lay1.json"
            lay1.write_text(json.dumps(_make_synthetic_layout(leaf1, depth=1, cy=800.0)), encoding="utf-8")
            osm1 = tmp / "osm1.json"
            osm1.write_text(json.dumps(_make_synthetic_osm(cy=800.0)), encoding="utf-8")
            prior_rep_path = out0 / f"{leaf0}_detail_report.json"
            orig_prior_rep = prior_rep_path.read_text(encoding="utf-8")
            for suffix in detail.SOURCE_PIN_SUFFIXES:
                with self.subTest(stale_prior=suffix):
                    tampered = json.loads(orig_prior_rep)
                    tampered["source_sha256"][f"{leaf0}{suffix}"] = stale_hex
                    prior_rep_path.write_text(json.dumps(tampered), encoding="utf-8")
                    out_child = tmp / f"out_child_stale_{suffix.replace('.', '_')}"
                    with self.assertRaisesRegex(ValueError, f"stale prior source .*{suffix.replace('.', r'[.]')}"):
                        detail.detail_map(
                            detail.DetailInputs(
                                src1, lay1, osm1, "intact", prior_dir=out0, config_path=cfg_path, pins_root=pins_rev
                            ),
                            out_child,
                        )
                    self.assertFalse(out_child.exists())
            prior_rep_path.write_text(orig_prior_rep, encoding="utf-8")

            # Tampered prior output .sob on disk must also be refused before child output.
            prior_sob = out0 / f"{leaf0}_SHARED.sob"
            orig_sob = prior_sob.read_bytes()
            prior_sob.write_bytes(orig_sob + b"\n")
            out_tampered = tmp / "out_child_tampered"
            with self.assertRaisesRegex(ValueError, "prior output mismatch"):
                detail.detail_map(
                    detail.DetailInputs(
                        src1, lay1, osm1, "intact", prior_dir=out0, config_path=cfg_path, pins_root=pins_rev
                    ),
                    out_tampered,
                )
            self.assertFalse(out_tampered.exists())
            prior_sob.write_bytes(orig_sob)

    def test_source_pin_guard_wrong_parent_and_stale_grandparent_chain(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            leaves = ("V2_CHN_D0_1916", "V2_CHN_D1_1916", "V2_CHN_D2_1916")
            cfg_path = _make_synthetic_config(tmp)
            pins = tmp / "maps"
            srcs, lays, osms = [], [], []
            for depth, leaf in enumerate(leaves):
                src = tmp / f"src{depth}"
                _write_synthetic_source(src, leaf, (-900.0, -600.0), pins_root=pins)
                lay_p = tmp / f"lay{depth}.json"
                lay_p.write_text(
                    json.dumps(_make_synthetic_layout(leaf, depth=depth, cy=depth * 800.0)), encoding="utf-8"
                )
                osm_p = tmp / f"osm{depth}.json"
                osm_p.write_text(json.dumps(_make_synthetic_osm(cy=depth * 800.0)), encoding="utf-8")
                srcs.append(src)
                lays.append(lay_p)
                osms.append(osm_p)

            out0, out1, out2 = tmp / "out0", tmp / "out1", tmp / "out2"
            detail.detail_map(
                detail.DetailInputs(srcs[0], lays[0], osms[0], "intact", config_path=cfg_path, pins_root=pins), out0
            )
            rep1 = detail.detail_map(
                detail.DetailInputs(
                    srcs[1], lays[1], osms[1], "intact", prior_dir=out0, config_path=cfg_path, pins_root=pins
                ),
                out1,
            )
            self.assertTrue(rep1["inherited_from_prior"])
            self.assertEqual(rep1["prior_source_pins"]["leaf"], leaves[0])

            # 1. Wrong parent (D2 pointing at D0 instead of D1) must fail previous_map identity check before output.
            out_wrong = tmp / "out_wrong_parent"
            with self.assertRaisesRegex(ValueError, "prior_dir map mismatch"):
                detail.detail_map(
                    detail.DetailInputs(
                        srcs[2], lays[2], osms[2], "intact", prior_dir=out0, config_path=cfg_path, pins_root=pins
                    ),
                    out_wrong,
                )
            self.assertFalse(out_wrong.exists())

            # 2. Valid D0 -> D1 -> D2 chain passes and records recursive ancestor provenance.
            rep2 = detail.detail_map(
                detail.DetailInputs(
                    srcs[2], lays[2], osms[2], "intact", prior_dir=out1, config_path=cfg_path, pins_root=pins
                ),
                out2,
            )
            self.assertTrue(rep2["checks"]["all_passed"])
            self.assertEqual(rep2["prior_source_pins"]["leaf"], leaves[1])
            self.assertEqual(rep2["prior_source_pins"]["prior_source_pins"]["leaf"], leaves[0])

            # 3. Stale grandparent (D0 digest in D1's prior_source_pins tampered) must block D2 before output.
            rep1_path = out1 / f"{leaves[1]}_detail_report.json"
            orig_rep1 = rep1_path.read_text(encoding="utf-8")
            stale_rep1 = json.loads(orig_rep1)
            stale_rep1["prior_source_pins"]["expected_source_sha256"][f"{leaves[0]}_SHARED.sob"] = "0" * 64
            rep1_path.write_text(json.dumps(stale_rep1), encoding="utf-8")
            out_stale_gp = tmp / "out_stale_gp"
            with self.assertRaisesRegex(ValueError, "stale ancestor source .*_SHARED[.]sob"):
                detail.detail_map(
                    detail.DetailInputs(
                        srcs[2], lays[2], osms[2], "intact", prior_dir=out1, config_path=cfg_path, pins_root=pins
                    ),
                    out_stale_gp,
                )
            self.assertFalse(out_stale_gp.exists())

            # 4. Pre-guard D1 report (inherited_from_prior=True but prior_source_pins missing) must also block D2.
            missing_gp = json.loads(orig_rep1)
            missing_gp["prior_source_pins"] = None
            rep1_path.write_text(json.dumps(missing_gp), encoding="utf-8")
            out_miss_gp = tmp / "out_miss_gp"
            with self.assertRaisesRegex(ValueError, "missing prior_source_pins"):
                detail.detail_map(
                    detail.DetailInputs(
                        srcs[2], lays[2], osms[2], "intact", prior_dir=out1, config_path=cfg_path, pins_root=pins
                    ),
                    out_miss_gp,
                )
            self.assertFalse(out_miss_gp.exists())


load_tests = registered(DetailModuleTest)
