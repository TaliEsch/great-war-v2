"""Synthetic south-first claims and column-major obstruction tests, without stock files."""

import json
import struct
import unittest
import xml.etree.ElementTree as ET
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import patch

import numpy as np

from tools.maps import grid, mapio, skirmish
from tools.maps.fields import deploy
from tools.maps.mapformat import ch, cpd, defence, finish, production, scene, scenery, sob, ted, zones
from tools.twwf import package
from tools.twwf.tests import registered

from .test_gpd import fixture as _gpd_mesh
from .test_hamlet import _house
from .test_scene import _prop
from .test_ted import _groups, _micro

SIZE = 960
FLAG_Y = 5900
LEAF = "V2_TEST_FIELD_1916"
SHAPE = (600, 425)
IN_PLAY_MESHES = (0, 3, 13, 14, 16, 18, 19, 21)
COVER_ALL = (-40000, 0, -40000, -40000, 0, 80000, 80000, 0, -40000)


def _split_mesh(mesh):
    meta = struct.pack("<HIH3fH3fHfHfHB", 1045, mesh, 3095, 0, 0, 0, 3096, 8, 0, 4, 1049, 4, 1050, 4, 283, 1)
    tiles = []
    for tx, points in (
        (0, (-20000, 0, -20000, -20000, 0, -1000, 40000, 0, -20000)),
        (1, (-20000, 0, 1000, -20000, 0, 20000, 40000, 0, 1000)),
    ):
        header = struct.pack(
            "<15I10f", 0x444E4156, 7, tx, 0, 0, 0, 1, 3, 1, 1, 0, 1, 2, 0, 1, 2, 3, 2, 4, 0, 0, 8, 0, 4, 0.025
        )
        vertices = struct.pack("<9f", *points)
        polygon = struct.pack("<I7HBBII", 0, 0, 1, 2, 0, 0, 0, 1, 3, 63, 5, 12)
        tile = header + vertices + polygon + bytes(12) + bytes(range(48))
        tiles.append(struct.pack("<HI", 0x41D, len(tile)) + tile)
    body = b"".join(tiles)
    return struct.pack("<II", 22, len(meta)) + meta + struct.pack("<II", 28, len(body)) + body


def _nav_bytes(*, split=None, omit=None, points=COVER_ALL):
    parts = []
    for mesh in IN_PLAY_MESHES:
        if mesh == omit:
            continue
        parts.append(_split_mesh(mesh) if mesh == split else _gpd_mesh(mesh=mesh, points=points))
    return ch.encode(b"".join(parts), ch.STORED)


def _spawn(objects, kind, xy):
    ident = len(objects)
    objects.extend([dict(type="SPAWNER", id=ident, parent=None), dict(type=kind, parent=ident, xyz=xy)])


def _layer():
    doc = dict(bounds=[[-8400, -11600], [8400, 11600]], region_grid=dict(cell=40), objects=[])
    return SimpleNamespace(doc=doc, slots={}, cells=np.zeros(SHAPE, dtype="<u8"))


def _field(count, south):
    control, shared = _layer(), _layer()
    data = np.zeros((*SHAPE[::-1], 9), dtype="u1")
    plane = SimpleNamespace(primary=data, movement=data[:, :, 1], elevations=np.zeros(SHAPE))
    terrain = SimpleNamespace(
        shape=SHAPE,
        heights={ted.BASE: np.zeros(SHAPE)},
        layers={(k, ted.SURFACE): np.full(SHAPE, production.SURFACE) for k in (36, 37)},
    )
    north = "German" if south == "Allied" else "Allied"
    for army, name, hq in ((south, "000", (20, -9980)), (north, "001", (20, 9220))):
        sign = 1 if hq[1] > 0 else -1
        control.doc["objects"].append(
            dict(type=skirmish.MARKER, parent=None, name=skirmish.MARKER + "_" + name, xyz=hq)
        )
        for suffix in ("Home", "03", "02", "01"):
            shared.slots[f"Capturable_Region_{army}_{suffix}"] = len(shared.slots)
        # Number from right to left; write spawners in reverse numeric order.
        rear = shared.cells if sign < 0 else shared.cells[::-1]
        rear[:100] = 1 << shared.slots[f"Capturable_Region_{army}_Home"]
        strips = np.array_split(rear[100:250], count, axis=1)
        for n, strip in zip(range(count, 0, -1), strips, strict=True):
            strip[:] = 1 << shared.slots[f"Capturable_Region_{army}_{n:02}"]
            x = (count + 1 - 2 * n) * 8400 // count
            _spawn(control.doc["objects"], f"CAPTURE_POINT_{army.upper()}_{n:02}", (x, sign * FLAG_Y))
        for x in (-7200, -3100, 3100, 7200):
            point = (x, sign * 11000)
            _spawn(shared.doc["objects"], skirmish.MAGNET, point)
            i, j = zones.cell(SHAPE[::-1], point)
            data[i, j, 2] = cpd.RESERVE
    return control, shared, plane, terrain


def _objects(layer, faction):
    layer.root = ET.Element("ChunkFile")
    parents = {}
    for obj in layer.doc["objects"]:
        marker = obj["type"] == skirmish.MARKER
        if obj["parent"] is None:
            node = ET.SubElement(layer.root, "Chunk", Name="125")
            component = "141"
            obj["faction"] = "HUMANPLAYER" if marker else faction
            if not marker:
                parents[obj["id"]] = obj, node
        else:
            parent, root = parents[obj["parent"]]
            node = ET.SubElement(root, "Chunk", Name="SPAWNER_OBJECT_CHUNK")
            component = "SPAWNER_OBJECT_COMPONENT_CHUNK"
            obj["faction"] = None
            parent["xyz"] = [v + 75 for v in obj["xyz"]]
        chunk = ET.SubElement(ET.SubElement(node, "Chunk", Name=component), "Chunk")
        facing = ET.SubElement(chunk, "MicroChunk", Name="FACING_DATAPACK_CHUNK")
        ET.SubElement(facing, "Facing").text = "0 0 45.010986" if marker else "0 0 0"


def _saved(count, south):
    control, shared, plane, terrain = _field(count, south)
    terrain.groups = _groups(extras=[(40, [(41, _micro(54, -10.0))])])
    # Stock edge entrances are in Home at the rear and the outer claims on the flanks.
    shared.cells = shared.cells[:, ::-1].copy()
    for obj in control.doc["objects"]:
        if obj["parent"] is not None:
            x, y = obj["xyz"]
            obj.update(xyz=(-x, y), name=obj["type"] + "_000")
    shared.doc["objects"].clear()
    plane.primary[:, :, 2] = 0
    for sign, codes in ((-1, ("000", "002", "006", "007")), (1, ("003", "005", "008", "009"))):
        for code, (x, y) in zip(codes, ((-3100, 11000), (3100, 11000), (-7900, 5100), (7900, 5100)), strict=True):
            point = x, sign * y
            _spawn(shared.doc["objects"], skirmish.MAGNET, point)
            shared.doc["objects"][-1]["name"] = skirmish.MAGNET + "_" + code
            i, j = zones.cell(SHAPE[::-1], point)
            if code in {"000", "002", "003", "005"}:
                plane.primary[i, j - sign * 5 :: sign, 2] = cpd.RESERVE
            else:
                direction = 1 if x > 0 else -1
                plane.primary[i - direction * 5 :: direction, j, 2] = cpd.RESERVE
    _objects(control, "ENEMYPLAYER")
    _objects(shared, "ENVIRONMENTPLAYER")
    return control, shared, plane, terrain


def _model(kind, scale, duplicate=None):
    obj, nodes = _house(1, 0)
    nodes[0] = (126, _micro(3, kind) + _micro(30, 1) + _micro(32, "HUMANPLAYER"))
    for index, tag, key, values in ((1, scenery.ACTOR, 6, duplicate or scale), (2, scenery.NAME, 4, scale)):
        block = scene._field(scene._child(nodes[index], tag), key, scene.XYZ.pack(*values))
        nodes[index] = scene._replace(nodes[index], tag, block)
    return obj, nodes


class Defence(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.meta = dict(leaf=LEAF, shape=SHAPE, water_plane_u=-10, n_props_written=0, flags_per_side=[2, 2])
        self.layers = _field(2, "Allied")
        self.props = self.enterContext(patch.object(scene, "_props", return_value=[]))
        data = dict.fromkeys((LEAF + s for s in ("_CTRL.sob", "_SHARED.sob", "_SHARED.cpd", ".ted")), b"")
        self.enterContext(patch.object(finish, "members", return_value=data))
        self.enterContext(
            patch.object(sob, "Objects", side_effect=lambda path, _: self.layers[path.stem.endswith("_SHARED")])
        )
        self.enterContext(patch.object(cpd, "Passability", side_effect=lambda _: self.layers[2]))
        self.enterContext(patch.object(ted, "Terrain", side_effect=lambda _: self.layers[3]))
        self.write_meta()

    def write_meta(self):
        (self.folder / finish.META).write_text(json.dumps(self.meta))

    def export(self, count=2, south="Allied"):
        self.layers = _saved(count, south)
        self.meta["flags_per_side"] = [count, count]
        self.write_meta()
        runs = defence.starts(self.folder, SIZE)
        starts = {k: [list(p[:2]) for p in line] for k, line in runs.items()}
        home, away = [20, -9980], [20, 9220]
        if south == "German":
            home, away = away, home
        self.spec = dict(leaf=LEAF, home=home, away=away, starts=starts)
        self.stage(LEAF)

    def stage(self, leaf, *, nav=None):
        self.spec["leaf"] = leaf
        self.saved = self.folder / leaf
        self.saved.mkdir(mode=0o700, exist_ok=True)
        self.pins = {}
        nav_data = _nav_bytes() if nav is None else nav
        for suffix in (".ted", ".tga", "_CTRL.sob", "_SHARED.sob", "_SHARED.cpd", "_SHARED.gpd"):
            path = self.saved / (leaf + suffix)
            raw = nav_data if suffix == "_SHARED.gpd" else suffix.encode()
            path.write_bytes(raw)
            path.chmod(0o600)
            self.pins[path.name] = sha256(raw).hexdigest()

    def pack(self, **changes):
        return defence.baked(self.saved, json.dumps(self.pins).encode(), self.spec | changes, SIZE)

    def test_saved_matches_clean_in_either_orientation(self):
        for count, south in ((2, "German"), (3, "Allied")):
            self.export(count, south)
            for omit in (None, "NORTH", "SOUTH"):
                starts = {k: v if k != omit else [] for k, v in self.spec["starts"].items()}
                expected = defence.templates(self.folder, SIZE, set(starts) - {omit})
                actual = self.pack(starts=starts)
                self.assertEqual(len(actual), 10)
                self.assertEqual({k: actual[k] for k in expected}, expected)
                self.assertEqual(actual[mapio.asset(LEAF + ".ted")], b".ted")
                self.assertEqual(actual["Data/Art/Textures/SRGB/" + LEAF + ".tga"], b".tga")

    def test_closed_pinned_export(self):
        self.export()
        raw = json.dumps(self.pins)
        for invalid in (
            json.dumps(self.pins | {LEAF + ".ted": "0" * 64}),
            json.dumps(self.pins | {LEAF + ".ted": "bad"}),
            json.dumps(self.pins | {LEAF + ".jpg": "1" * 64}),
            raw[:-1] + "," + raw[1:],
        ):
            with self.assertRaises(ValueError):
                defence.baked(self.saved, invalid.encode(), self.spec, SIZE)
        with self.assertRaisesRegex(ValueError, "span"):
            defence.baked(self.saved, raw.encode(), self.spec, SIZE + 1)
        (self.saved / finish.META).write_text("{}")
        with self.assertRaisesRegex(ValueError, "inventory"):
            self.pack()

    def test_closed_spec_and_ownership(self):
        self.export(3)
        starts = self.spec["starts"]
        south = starts["SOUTH"]
        x, y = south[0]
        for changes in (
            dict(extra=[]),
            dict(home=(20, -9980)),
            dict(home=[True, -9980]),
            dict(home=[-9980, 20]),
            dict(home=self.spec["away"], away=self.spec["home"]),
            dict(leaf="../" + LEAF),
            dict(starts=dict(SOUTH=south)),
            dict(starts=dict(SOUTH=[], NORTH=[])),
            dict(starts=starts | dict(WEST=[])),
        ):
            with self.assertRaises(ValueError):
                self.pack(**changes)
        for bad in (
            south[:1],
            south[:2],
            south[::-1],
            tuple(south),
            starts["NORTH"],
            [*south, south[0]],
            [south[0]] * 3,
            [[y, x], *south[1:]],
            [[x + 1, y], *south[1:]],
            [[x, y, 0], *south[1:]],
        ):
            with self.assertRaises(ValueError):
                self.pack(starts=starts | dict(SOUTH=bad))
        with self.assertRaisesRegex(ValueError, "numbered"):
            self.pack(starts=dict(SOUTH=south[:2], NORTH=[]))
        self.layers = _saved(3, "German")
        with self.assertRaisesRegex(ValueError, "army"):
            self.pack()

    def test_saved_anchor_and_entry_checks(self):
        self.export()
        control, shared, plane, _ = self.layers
        flag = control.doc["objects"][-1]
        with patch.dict(flag, name="wrong"), self.assertRaisesRegex(ValueError, "flag name"):
            self.pack()
        with patch.dict(control.doc["objects"][-2], xyz=[0, 0]), self.assertRaisesRegex(ValueError, "spawner"):
            self.pack()
        with patch.dict(shared.doc["objects"][1], name="wrong"), self.assertRaisesRegex(ValueError, "entrance"):
            self.pack()
        for point in ((-3100, -10920), (-3100, -10760), (-7780, -5100), (380, -9980)):
            i, j = zones.cell(SHAPE[::-1], point)
            plane.movement[i, j] = cpd.BRUSH
            with self.assertRaisesRegex(ValueError, "blocked"):
                self.pack()
            plane.movement[i, j] = 0
        i, j = zones.cell(SHAPE[::-1], (-3100, -11080))
        plane.primary[i, j, 2] = 0
        with self.assertRaisesRegex(ValueError, "disconnected"):
            self.pack()
        plane.primary[i, j, 2] = cpd.RESERVE
        for layer in (control, shared):
            facing = next(layer.root.iter("Facing"))
            before = facing.text
            facing.text = "0 0 180"
            with self.assertRaisesRegex(ValueError, "heading"):
                self.pack()
            facing.text = before

    def test_saved_pair_safety_not_ranking(self):
        self.export()
        starts = dict(SOUTH=[[-1900, -6780], [1460, -5980]], NORTH=[])
        with self.assertRaisesRegex(ValueError, "overlapping"):
            self.pack(starts=starts)
        starts["SOUTH"][1] = [6740, -6780]
        self.assertNotEqual(starts["SOUTH"], self.spec["starts"]["SOUTH"])
        self.assertEqual(len(self.pack(starts=starts)), 10)

    def test_saved_geometry_is_not_replanned(self):
        self.export()
        _, shared, plane, terrain = self.layers
        x, y = self.spec["starts"]["NORTH"][0]
        for dx, dy in ((SIZE, 0), (-SIZE, 0), (60, 220), (SIZE + 320, 320)):
            i, j = zones.cell(SHAPE[::-1], (x + dx, y + dy))
            plane.movement[i, j] = cpd.MOVEMENT
            with self.assertRaisesRegex(ValueError, "unsafe"):
                self.pack()
            plane.movement[i, j] = 0
        i, j = zones.cell(SHAPE[::-1], (x, y))
        for target, value in ((shared.cells, 0), (terrain.layers[37, ted.SURFACE], production.WATER)):
            before = target[j, i]
            target[j, i] = value
            with self.assertRaisesRegex(ValueError, "unsafe"):
                self.pack()
            target[j, i] = before
        self.props.return_value = [(4, (x, y + 1600, 0), _prop("P_UNKNOWN", 4, y + 1600), None)]
        with self.assertRaisesRegex(ValueError, "unsafe"):
            self.pack()
        self.props.return_value = []
        for water in ([], [(40, [(41, _micro(54, float("nan")))])], [(40, [(41, _micro(54, 0.0))])]):
            terrain.groups = _groups(extras=water)
            with self.assertRaises(ValueError):
                self.pack()

    def test_saved_model_bound_includes_stock_and_instance_scale(self):
        # Outward-rounded stock radii include model offset and visual scale.
        for kind, stock in (("P_FARMS_HOUSE_04", 267), ("P_FARMS_BARM_00", 357)):
            for scale in ((0.5, 0.25, 0.25), (1, 1, 1), (1, 2, 1), (0.5, 0.25, 3)):
                radius = defence._saved_radius(kind, _model(kind, scale))
                self.assertGreaterEqual(radius, stock * max(map(abs, scale)) + cpd.CELL_SIZE)
                self.assertEqual(radius, 1960 * max(scale) + cpd.CELL_SIZE)
            for bad in (0, -1, float("inf"), float("nan")):
                with self.assertRaises(ValueError):
                    defence._saved_radius(kind, _model(kind, (bad, 1, 1)))
            for mismatch in ((0, 0, 0), (1, 1, 2)):
                with self.assertRaises(ValueError):
                    defence._saved_radius(kind, _model(kind, (1, 1, 1), mismatch))
        self.assertGreaterEqual(defence._saved_radius("P_FARMS_HOUSE_01", _house(1, 0)), 1960)

    def test_inherited_structure_keeps_full_fallback(self):
        _, _, plane, terrain = self.layers
        item = _model("P_FARMS_HOUSE_04", (0.5, 0.5, 0.5))
        self.props.return_value = [(1, (0, 0, 0), item, None)]
        i, j = zones.cell(SHAPE[::-1], (1600, 0))
        self.assertTrue(defence._blocked(terrain, plane, -10)[j, i])
        self.assertFalse(defence._blocked(terrain, plane, -10, structure_floor=defence.BANK)[j, i])

    def test_saved_new_tile_and_advance_bounds(self):
        self.export()
        x, y = self.spec["starts"]["SOUTH"][0]
        item = _model("P_FARMS_HOUSE_04", (0.5, 0.5, 0.5))
        self.props.return_value = [(1, (x, y + 1800, 0), item, None)]
        self.stage("V2_TEST_D0_FIELD_1916")
        self.assertEqual(len(self.pack()), 10)
        self.stage("V2_TEST_D1_FIELD_1916")
        with self.assertRaisesRegex(ValueError, "unsafe"):
            self.pack()

    def test_both_orientations_and_numbered_order(self):
        for count in (2, 3):
            self.meta["flags_per_side"] = [count, count]
            self.write_meta()
            for south in ("Allied", "German"):
                self.layers = _field(count, south)
                lines = defence.starts(self.folder, SIZE)
                self.assertEqual(lines, defence.starts(self.folder, SIZE))
                self.assertEqual(set(lines), {"SOUTH", "NORTH"})
                entries = defence.templates(self.folder, SIZE, {"NORTH", "SOUTH"})
                self.assertEqual(len(entries), 4)
                for side, sign, suffix, angle in (
                    ("SOUTH", -1, "_03", 90.022003173828),
                    ("NORTH", 1, "", 269.97802734375),
                ):
                    runs = lines[side]
                    self.assertEqual(len(runs), count)
                    self.assertEqual(sorted(runs, reverse=True), runs)
                    for x, y, bend in runs:
                        self.assertTrue(grid.lattice(x, y))
                        self.assertEqual(bend, 0)
                        self.assertTrue(0 < sign * y < FLAG_Y)
                    content = deploy.template([("FIRING_TRENCH_BASIC" + suffix, (x, y), angle) for x, y, _ in runs])
                    path = f"{package.LUA}TrenchTemplates/{LEAF}_TMP_{side}_000"
                    self.assertEqual(entries[path + ".lua"], content)
                    self.assertEqual(entries[path + "_PLAYER.lua"], content)

    def test_partial_request_is_explicit(self):
        _, shared, plane, _ = self.layers
        # Leave the flag itself clear but no complete rectangle around it.
        plane.movement.T[shared.cells == 1 << shared.slots["Capturable_Region_Allied_01"]] = cpd.BRUSH
        plane.movement[zones.cell(SHAPE[::-1], (4200, -FLAG_Y))] = 0
        with self.assertRaisesRegex(ValueError, "no safe defence.*Allied_01"):
            defence.starts(self.folder, SIZE)
        with self.assertRaisesRegex(ValueError, "no safe defence"):
            defence.templates(self.folder, SIZE, {"SOUTH"})
        for name, data in defence.templates(self.folder, SIZE, {"NORTH"}).items():
            self.assertEqual(data == deploy.template([]), "SOUTH" in name)
        self.assertEqual(set(defence.templates(self.folder, SIZE, set()).values()), {deploy.template([])})
        with self.assertRaisesRegex(ValueError, "unknown template side"):
            defence.templates(self.folder, SIZE, {"EAST"})

    def test_reject_missing_mixed_and_extra(self):
        control, shared, plane, _ = self.layers
        objects = control.doc["objects"]
        original = objects[-1]["type"]
        for invalid in ("CAPTURE_POINT_ALLIED_01", "CAPTURE_POINT_GERMAN_02", "CAPTURE_POINT_GERMAN_03"):
            objects[-1]["type"] = invalid
            with self.assertRaises(ValueError):
                defence.starts(self.folder, SIZE)
        objects[-1]["type"] = original
        with patch.dict(control.doc, objects=objects[:-2]), self.assertRaisesRegex(ValueError, "missing"):
            defence.templates(self.folder, SIZE, {"SOUTH"})
        with patch.dict(objects[0], name="unknown"), self.assertRaisesRegex(ValueError, "command marker"):
            defence.starts(self.folder, SIZE)
        with patch.dict(shared.doc, objects=shared.doc["objects"][:-2]), self.assertRaisesRegex(ValueError, "entrance"):
            defence.starts(self.folder, SIZE)
        for suffix in ("Allied_03", "German_01"):
            shared.cells[260, 0] = 1 << shared.slots["Capturable_Region_" + suffix]
            with self.assertRaises(ValueError):
                defence.starts(self.folder, SIZE)
        shared.cells[260, 0] = 0
        plane.primary[:, :, 2] = 0
        with self.assertRaisesRegex(ValueError, "unreserved"):
            defence.starts(self.folder, SIZE)

    def test_layer_disagreement_and_blocked_anchors(self):
        control, shared, plane, _ = self.layers
        plane.elevations[0, 0] = 1
        with self.assertRaisesRegex(ValueError, "elevations"):
            defence.starts(self.folder, SIZE)
        plane.elevations[0, 0] = 0
        with patch.dict(shared.doc, bounds=[[0, 0], [100, 100]]), self.assertRaisesRegex(ValueError, "frames"):
            defence.starts(self.folder, SIZE)
        for obj in (control.doc["objects"][0], control.doc["objects"][-1], shared.doc["objects"][-1]):
            i, j = zones.cell(SHAPE[::-1], obj["xyz"])
            plane.primary[i, j, 3] = 1
            with self.assertRaises(ValueError):
                defence.starts(self.folder, SIZE)
            plane.primary[i, j, 3] = 0

    def test_full_width_including_between_samples_and_tip(self):
        _, shared, plane, terrain = self.layers
        original = defence.starts(self.folder, SIZE)["SOUTH"][0]
        x, y, _ = original
        i, j = zones.cell(SHAPE[::-1], (x + 60, y + 220))
        for values, replacement in (
            (plane.primary[:, :, 1].T, cpd.OUTSIDE),
            (plane.primary[:, :, 1].T, cpd.BRUSH),
            (plane.primary[:, :, 2].T, cpd.RESERVE),
            (plane.primary[:, :, 3].T, 1),
            (terrain.layers[37, ted.SURFACE], production.WATER),
            (terrain.layers[36, ted.SURFACE], production.OUTSIDE),
            (plane.elevations, -10),
            (shared.cells, 0),
            (shared.cells, int(shared.cells[j, i]) | (1 << 30)),
        ):
            before = values[j, i]
            values[j, i] = replacement
            if values is plane.elevations:
                terrain.heights[ted.BASE][j, i] = replacement / ted.STEP
            self.assertNotEqual(defence.starts(self.folder, SIZE)["SOUTH"][0], original)
            values[j, i] = before
            terrain.heights[ted.BASE][j, i] = 0
        for tip in (x - SIZE, x + SIZE):
            u, v = zones.cell(SHAPE[::-1], (tip, y))
            for col in (u - 1, u):
                plane.movement[col, v] = cpd.MOVEMENT
                self.assertNotEqual(defence.starts(self.folder, SIZE)["SOUTH"][0], original)
                plane.movement[col, v] = 0

    def test_prop_clearance_and_record_mismatch(self):
        original = defence.starts(self.folder, SIZE)["NORTH"][0]
        x, y, _ = original
        self.meta["n_props_written"] = 1
        self.write_meta()
        with self.assertRaisesRegex(ValueError, "scenery inventory"):
            defence.starts(self.folder, SIZE)

        def place(name, offset):
            xyz = (x, y + offset, 11)
            self.props.return_value = [(4, xyz, _prop(name, 4, xyz[1]), None)]
            return dict(uid=4, object=name, xyz=list(xyz), radius=700)

        for offset in (0, 600):
            place("P_TREE_EXAMPLE", offset)
            self.assertNotEqual(defence.starts(self.folder, SIZE)["NORTH"][0], original)
        place("P_TREE_EXAMPLE", 960)
        self.assertEqual(defence.starts(self.folder, SIZE)["NORTH"][0], original)
        # An unknown structure at this distance shuts off all remaining sites.
        record = place("P_FARMS_EXAMPLE", 1600)
        with self.assertRaisesRegex(ValueError, "no safe defence.*German_01"):
            defence.starts(self.folder, SIZE)
        self.meta["settlements"] = [dict(placed=[record])]
        self.write_meta()
        self.assertEqual(defence.starts(self.folder, SIZE)["NORTH"][0], original)
        record.update(place(record["object"], 960))
        self.write_meta()
        self.assertNotEqual(defence.starts(self.folder, SIZE)["NORTH"][0], original)
        with patch.dict(record, uid=5), self.assertRaisesRegex(ValueError, "missing building"):
            self.write_meta()
            defence.starts(self.folder, SIZE)
        record["xyz"][0] += 10
        self.write_meta()
        with self.assertRaisesRegex(ValueError, "different building"):
            defence.starts(self.folder, SIZE)

    def test_clearance_is_continuous_and_search_can_backtrack(self):
        shared = self.layers[1]
        ground = np.ones(SHAPE, dtype="<u8")
        centre = (20, 4420)
        for margin in (deploy.FLAG_MARGIN, deploy.EXIT_MARGIN, deploy.COMMAND_MARGIN):
            # No sample touches this small intrusion halfway between two samples.
            obstacle = ((80, 4420 + margin - 0.1), margin)
            self.assertNotIn((1, centre), defence._sites(shared, ground, [obstacle], SIZE))
        blocked = (2900, 4420)
        spare = (-4780, 4420)
        self.assertIsNone(defence._assign([("one", [centre]), ("two", [blocked])], SIZE, {}))
        self.assertEqual(
            defence._assign([("one", [centre, spare]), ("two", [blocked])], SIZE, {}), {"one": spare, "two": blocked}
        )

    def test_impossible_last_pair_stops_before_recursion(self):
        choices = [(n, [(x, n * 3200) for x in (20, 980)]) for n in range(-3, 1)]
        choices.extend([("left", [(20, 4420), (980, 4420)]), ("right", [(1940, 4420), (2900, 4420)])])
        with patch.object(defence, "_assign", wraps=defence._assign) as search:
            self.assertIsNone(search(choices, SIZE, {}))
            search.assert_called_once()

    def test_invalid_counts_and_size(self):
        with self.assertRaisesRegex(ValueError, "span"):
            defence.starts(self.folder, SIZE - 1)
        for counts in ([1, 1], [3, 2], [3, 3], [4, 4]):
            self.meta["flags_per_side"] = counts
            self.write_meta()
            with self.assertRaises(ValueError):
                defence.starts(self.folder, SIZE)

    def test_reject_interior_outside_row(self):
        self.export()
        _, _, plane, _ = self.layers
        # Outer rim OUTSIDE rows are legal.
        plane.movement.T[:20, :] = cpd.OUTSIDE
        plane.movement.T[-20:, :] = cpd.OUTSIDE
        self.assertEqual(len(self.pack()), 10)
        # An interior OUTSIDE row across play (even leaving side margins clear) must fail both pre-bake and baked.
        plane.movement.T[300, 30:-30] = cpd.OUTSIDE
        with self.assertRaisesRegex(ValueError, "OUTSIDE"):
            defence.starts(self.folder, SIZE)
        with self.assertRaisesRegex(ValueError, "OUTSIDE"):
            self.pack()

    def test_in_play_mesh_joins_hqs_and_flags(self):
        self.export()
        self.assertEqual(len(self.pack()), 10)
        # Splitting any in-play mesh across the middle disconnects south and north HQs/flags.
        self.stage(LEAF, nav=_nav_bytes(split=16))
        with self.assertRaisesRegex(ValueError, "mesh 16"):
            self.pack()
        # Missing an in-play mesh fails closed.
        self.stage(LEAF, nav=_nav_bytes(omit=13))
        with self.assertRaisesRegex(ValueError, "missing in-play mesh 13"):
            self.pack()
        # A mesh that omits a flag or HQ fails.
        self.stage(LEAF, nav=_nav_bytes(points=(0, 0, 0, 0, 0, 400, 400, 0, 0)))
        with self.assertRaisesRegex(ValueError, "disconnects"):
            self.pack()

    def test_full_width_river_requires_three_separate_crossings(self):
        self.export()
        _, _, plane, terrain = self.layers
        mv = plane.movement.T
        surf = terrain.layers[37, ted.SURFACE]

        def carve_river(width, col_slice, crossings, *, liquid_crossings=()):
            mv[:, :] = 0
            surf[:, :] = production.SURFACE
            rows = slice(298, 298 + width)
            mv[rows, col_slice] = cpd.PIT
            surf[rows, col_slice] = production.WATER
            for centre in crossings:
                mv[rows, centre - 5 : centre + 5] = 0
                surf[rows, centre - 5 : centre + 5] = production.SURFACE
            for centre in liquid_crossings:
                mv[rows, centre - 5 : centre + 5] = 0

        # Full-width 4-cell river with 0, 1, or 2 crossings fails.
        for crossings in ((), (200,), (120, 300)):
            carve_river(4, slice(None), crossings)
            with self.assertRaisesRegex(ValueError, "crossings"):
                self.pack()
            with self.assertRaisesRegex(ValueError, "crossings"):
                defence.starts(self.folder, SIZE)
        # Twin crossings too close together (<32 cells) count as one crossing.
        carve_river(4, slice(None), (120, 260, 280))
        with self.assertRaisesRegex(ValueError, "crossings"):
            self.pack()
        # Missing-PIT liquid gaps do not count as dry crossings.
        carve_river(4, slice(None), (210,), liquid_crossings=(90, 330))
        with self.assertRaisesRegex(ValueError, "crossings"):
            self.pack()
        # A near-bank Pit pond within 48 cells of the river does not count as a crossing.
        carve_river(4, slice(None), (120, 300))
        mv[275:285, 200:215] = cpd.PIT
        surf[275:285, 200:215] = production.WATER
        with self.assertRaisesRegex(ValueError, "crossings"):
            self.pack()
        # A gap blocked across by forest (MOVEMENT) does not count as a passable crossing.
        carve_river(4, slice(None), (90, 210, 330))
        mv[298:302, 205:215] = cpd.MOVEMENT
        with self.assertRaisesRegex(ValueError, "crossings"):
            self.pack()
        # Two valid crossings 32-47 cells apart (with an intervening river reach) stay separate.
        carve_river(4, slice(None), (90, 210, 250))
        self.assertEqual(len(self.pack()), 10)
        # Three well-separated dry crossings pass.
        carve_river(4, slice(None), (90, 210, 330))
        self.assertEqual(len(self.pack()), 10)
        # A 3-cell narrow channel or partial-width bend (<80% width) is not a full-width >=4-cell river.
        carve_river(3, slice(None), (210,))
        self.assertEqual(len(self.pack()), 10)
        carve_river(4, slice(0, 280), (140,))
        self.assertEqual(len(self.pack()), 10)


load_tests = registered(Defence)
