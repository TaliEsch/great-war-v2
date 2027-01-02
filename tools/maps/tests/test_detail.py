"""Offline unit tests for tools.maps.mapformat.detail (synthetic fixtures only)."""

from __future__ import annotations

import json
import struct
import tempfile
import unittest
from hashlib import sha256
from pathlib import Path

import numpy as np
from PIL import Image

from tools.maps import editor
from tools.maps.mapformat import cpd, detail, road_strip, scene, scenery, sob, ted, ted_container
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


def _en_to_lonlat(east: float, north: float) -> tuple[float, float]:
    """Invert Lambert-93 approximately via 4 Newton steps for synthetic OSM fixtures."""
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


def _local_to_lonlat(x: float, y: float, cy: float = 0.0) -> tuple[float, float]:
    # bearing = 0 deg -> +x is east, +y is north
    return _en_to_lonlat(ORIGIN_E + x / 10.0, ORIGIN_N + (y + cy) / 10.0)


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


def _make_synthetic_ted(h: int, w: int, existing_tree_xy: tuple[float, float]) -> bytes:
    tx, ty = existing_tree_xy
    cfg = detail.load_config()
    seed_tree = detail._build_ted_prop(
        detail.PlacedProp("TED", "tree_live", "P_TREE_HAZEL_01_01", tx, ty, 0.0, 0.0, (70.0, 70.0), "rear"),
        uid=1001,
        seq=1,
        cfg=cfg,
    )
    roads = [
        _textured_road(road_strip.GRAVEL, -2800.0, 2800.0, -400.0, 1),
        _textured_road(road_strip.GRAVEL, -2800.0, 2800.0, 400.0, 2),
    ]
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


def _make_synthetic_layout(leaf: str, depth: int = 0, cy: float = 0.0) -> dict:
    pw = (SYNTH_W - 2 * RIM) * CELL / 2.0
    ph = (SYNTH_H - 2 * RIM) * CELL / 2.0
    lay = {
        "map_id": f"synth-d{depth}",
        "leaf": leaf,
        "depth": depth,
        "region": {"name": "Synth", "region_id": 7, "attack_bearing_deg": 0.0},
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
        lay["shift"] = {"rows": 20, "units": 800.0, "captured_seam_y": -1100.0}
    return lay


def _add_osm_building(
    elements: list, ids: tuple[int, int], xy: tuple[float, float], btag: str, cy: float = 0.0
) -> tuple[int, int]:
    nid, wid = ids
    cx, cy_pt = xy
    corners = [(cx - 80, cy_pt - 60), (cx + 80, cy_pt - 60), (cx + 80, cy_pt + 60), (cx - 80, cy_pt + 60)]
    node_ids = []
    for x, y in corners:
        lon, lat = _local_to_lonlat(x, y, cy)
        elements.append({"type": "node", "id": nid, "lon": lon, "lat": lat})
        node_ids.append(nid)
        nid += 1
    node_ids.append(node_ids[0])
    elements.append({"type": "way", "id": wid, "nodes": node_ids, "tags": {"building": btag}})
    return nid, wid + 1


def _make_synthetic_osm(cy: float = 0.0) -> dict:
    elements: list[dict] = []
    nid, wid = 1, 1000
    # Historic village along east road (x~650..750, y~-1100..-600 and +600..+1200)
    spots = [
        (680.0, 750.0, "house"),
        (680.0, 1250.0, "house"),
        (-680.0, 750.0, "house"),
        (-680.0, 1250.0, "church"),
        (680.0, -750.0, "house"),
        (-680.0, -750.0, "house"),
        (700.0, 1000.0, "warehouse"),
        (700.0, -1000.0, "supermarket"),
    ]
    for x, y, btag in spots:
        nid, wid = _add_osm_building(elements, (nid, wid), (x, y), btag, cy)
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
    cfg["guards"]["forward_sandbag_edge_u"] = 280.0
    cfg["guards"]["forward_sandbag_min_u"] = 400.0
    cfg["guards"]["forward_sandbag_max_u"] = 900.0
    for tier in cfg["tiers"].values():
        tier["min_spacing_u"] = 320.0
        tier["roadside_trees_target"] = 12
        tier["camp_props_target"] = 12
        tier["farm_props_target"] = 6
        tier["wrecks_target"] = min(tier["wrecks_target"], 6)
    out = tmp / "detail_test.json"
    out.write_text(json.dumps(cfg), encoding="utf-8")
    return out


class DetailModuleTest(unittest.TestCase):
    def test_config_and_lambert93_accuracy(self):
        cfg = detail.load_config()
        self.assertEqual(set(cfg["tiers"]), {"intact", "damaged", "front"})
        self.assertGreaterEqual(len(cfg["destructible_extents"]), 20)
        east, north = detail.wgs84_to_lambert93(np.array([1.855]), np.array([49.655]))
        self.assertAlmostEqual(float(east[0]), 617277.802, delta=0.05)
        self.assertAlmostEqual(float(north[0]), 6951253.091, delta=0.05)

    def test_erode_dilate_and_4connectivity(self):
        mask = np.zeros((15, 15), dtype=bool)
        mask[2:13, 2:13] = True
        eroded = detail._erode_box(mask, 2)
        self.assertTrue(eroded[4:11, 4:11].all())
        self.assertFalse(eroded[3, 5])
        diag = np.zeros((6, 6), dtype=bool)
        diag[1, 1] = diag[2, 2] = True
        self.assertFalse(detail._connected_4(diag, [(1, 1), (2, 2)]))
        diag[1, 2] = True
        self.assertTrue(detail._connected_4(diag, [(1, 1), (2, 2)]))

    def test_period_sheet_rejects_post_1914_village_and_keeps_historic(self):
        cfg = detail.load_config()
        layout = _make_synthetic_layout("V2_SYNTH_D0_1916")
        # Beige parchment (200, 174, 142) covering [-300m, +300m] around origin
        rgb = np.full((120, 120, 3), [200, 174, 142], dtype=np.uint8)
        # Put carmine building ink ONLY at east-north quadrant (x=+700u => +70m, y=+900u => +90m)
        bbox = (ORIGIN_E - 250.0, ORIGIN_N - 250.0, ORIGIN_E + 250.0, ORIGIN_N + 250.0)
        # +70m east => col ~ (320/500)*119 = 76; +90m north => row ~ (160/500)*119 = 38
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

    def test_detail_map_copies_read_only_and_passes_all_checks(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            src = tmp / "source"
            src.mkdir()
            leaf = "V2_SYNTH_D0_1916"
            ted_raw = _make_synthetic_ted(SYNTH_H, SYNTH_W, (-900.0, -1200.0))
            cpd_raw = _make_synthetic_cpd(SYNTH_H, SYNTH_W)
            sob_raw = _make_synthetic_sob(SYNTH_H, SYNTH_W, leaf)
            ctrl_raw = _make_synthetic_sob(SYNTH_H, SYNTH_W, leaf + "_CTRL")
            (src / f"{leaf}.ted").write_bytes(ted_raw)
            (src / f"{leaf}_SHARED.cpd").write_bytes(cpd_raw)
            (src / f"{leaf}_SHARED.sob").write_bytes(sob_raw)
            (src / f"{leaf}_CTRL.sob").write_bytes(ctrl_raw)
            layout_path = tmp / "layout.json"
            layout_path.write_text(json.dumps(_make_synthetic_layout(leaf)), encoding="utf-8")
            osm_path = tmp / "osm.json"
            osm_path.write_text(json.dumps(_make_synthetic_osm()), encoding="utf-8")
            cfg_path = _make_synthetic_config(tmp)

            # Refuse writing into source_dir
            with self.assertRaises(ValueError):
                detail.detail_map(
                    detail.DetailInputs(src, layout_path, osm_path, "intact", config_path=cfg_path),
                    src,
                )

            reports = {}
            for tier in ("intact", "damaged", "front"):
                out = tmp / f"out_{tier}"
                rep = detail.detail_map(
                    detail.DetailInputs(src, layout_path, osm_path, tier, config_path=cfg_path),
                    out,
                )
                reports[tier] = rep
                self.assertTrue(rep["checks"]["all_passed"], f"{tier}: {rep['checks']}")
                self.assertEqual((out / f"{leaf}_SHARED.cpd").read_bytes(), cpd_raw)
                self.assertEqual((out / f"{leaf}_CTRL.sob").read_bytes(), ctrl_raw)
                # Source untouched
                self.assertEqual((src / f"{leaf}.ted").read_bytes(), ted_raw)
                self.assertEqual((src / f"{leaf}_SHARED.sob").read_bytes(), sob_raw)
                # Output TED and SOB round-trip cleanly
                out_ted = ted.Terrain((out / f"{leaf}.ted").read_bytes())
                ted_uids = [scenery.uid(item) for _, _, item, _ in scene._props(out_ted)]
                self.assertEqual(len(ted_uids), len(set(ted_uids)))
                self.assertGreater(len(ted_uids), 1)
                out_sob = sob.Objects(out / f"{leaf}_SHARED.sob", (out / f"{leaf}_SHARED.sob").read_bytes())
                self.assertEqual(len(out_sob.doc["objects"]), 1 + rep["added_sob_props"])
                self.assertTrue((out / f"{leaf}_editor_todo.md").is_file())
                with Image.open(out / f"{leaf}_natural.png") as img:
                    self.assertEqual(img.mode, "RGB")
                    self.assertGreater(img.size[0], 100)

            self.assertEqual(reports["intact"]["counts_by_category"].get("wreck", 0), 0)
            self.assertGreater(
                reports["front"]["counts_by_category"].get("wreck", 0),
                reports["intact"]["counts_by_category"].get("wreck", 0),
            )
            self.assertGreaterEqual(reports["damaged"]["filtering_counts"]["modern_tag_skipped"], 2)

    def test_depth_strip_inheritance_from_prior_detailed_map(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            cfg_path = _make_synthetic_config(tmp)
            # Build D0
            src0, out0 = tmp / "src0", tmp / "out0"
            src0.mkdir()
            leaf0 = "V2_SYNTH_D0_1916"
            (src0 / f"{leaf0}.ted").write_bytes(_make_synthetic_ted(SYNTH_H, SYNTH_W, (-900.0, 200.0)))
            (src0 / f"{leaf0}_SHARED.cpd").write_bytes(_make_synthetic_cpd(SYNTH_H, SYNTH_W))
            (src0 / f"{leaf0}_SHARED.sob").write_bytes(_make_synthetic_sob(SYNTH_H, SYNTH_W, leaf0))
            lay0 = tmp / "lay0.json"
            lay0.write_text(json.dumps(_make_synthetic_layout(leaf0, depth=0, cy=0.0)), encoding="utf-8")
            osm0 = tmp / "osm0.json"
            osm0.write_text(json.dumps(_make_synthetic_osm(cy=0.0)), encoding="utf-8")
            rep0 = detail.detail_map(detail.DetailInputs(src0, lay0, osm0, "damaged", config_path=cfg_path), out0)
            self.assertTrue(rep0["checks"]["all_passed"])

            # Build D1 inheriting D0's northern strip (y_d1 = y_d0 - 800 < -900 => y_d0 < -100)
            src1, out1 = tmp / "src1", tmp / "out1"
            src1.mkdir()
            leaf1 = "V2_SYNTH_D1_1916"
            (src1 / f"{leaf1}.ted").write_bytes(_make_synthetic_ted(SYNTH_H, SYNTH_W, (-900.0, -600.0)))
            (src1 / f"{leaf1}_SHARED.cpd").write_bytes(_make_synthetic_cpd(SYNTH_H, SYNTH_W))
            (src1 / f"{leaf1}_SHARED.sob").write_bytes(_make_synthetic_sob(SYNTH_H, SYNTH_W, leaf1))
            lay1 = tmp / "lay1.json"
            lay1.write_text(json.dumps(_make_synthetic_layout(leaf1, depth=1, cy=800.0)), encoding="utf-8")
            osm1 = tmp / "osm1.json"
            osm1.write_text(json.dumps(_make_synthetic_osm(cy=800.0)), encoding="utf-8")
            rep1 = detail.detail_map(
                detail.DetailInputs(src1, lay1, osm1, "damaged", prior_dir=out0, config_path=cfg_path),
                out1,
            )
            self.assertTrue(rep1["checks"]["all_passed"], rep1["checks"])
            self.assertTrue(rep1["inherited_from_prior"])
            self.assertGreater(
                rep1["inheritance_counts"]["inherited_sob"] + rep1["inheritance_counts"]["inherited_ted"], 0
            )
            # No non-inherited prop placed inside locked captured strip y < seam_y
            seam = rep1["seam_y"]
            for prop in rep1["props"]:
                if not prop["inherited"]:
                    self.assertGreaterEqual(prop["y"], seam)

    def test_cli_entrypoint(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            src, out = tmp / "src", tmp / "out"
            src.mkdir()
            leaf = "V2_SYNTH_D0_1916"
            (src / f"{leaf}.ted").write_bytes(_make_synthetic_ted(SYNTH_H, SYNTH_W, (-900.0, -1200.0)))
            (src / f"{leaf}_SHARED.cpd").write_bytes(_make_synthetic_cpd(SYNTH_H, SYNTH_W))
            (src / f"{leaf}_SHARED.sob").write_bytes(_make_synthetic_sob(SYNTH_H, SYNTH_W, leaf))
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
            self.assertTrue((out / f"{leaf}_detail_report.json").is_file())
            self.assertEqual(
                sha256((out / f"{leaf}_SHARED.cpd").read_bytes()).hexdigest(),
                sha256((src / f"{leaf}_SHARED.cpd").read_bytes()).hexdigest(),
            )
            parsed = editor.parse_sob(out / f"{leaf}_SHARED.sob", (out / f"{leaf}_SHARED.sob").read_bytes())[1]
            self.assertGreaterEqual(len(parsed["objects"]), 1)


load_tests = registered(DetailModuleTest)
