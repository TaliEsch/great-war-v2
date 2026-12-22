"""A new campaign field may not shift the old command post or close its side arrivals."""

import json
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
from xml.etree import ElementTree as ET

import numpy as np

from tools.maps import mapio, skirmish
from tools.maps.mapformat import advance, ch, cpd, identity, woods, zones
from tools.maps.mapformat.cpd import RESERVE, RESERVE_LANE
from tools.maps.mapformat.sob import Objects
from tools.maps.mapformat.ted import BASE, STEP
from tools.twwf.tests import registered

from .test_mapformat import field
from .test_territory import chunk


def _channel():
    # One row of skirt, then two rows of inherited terrain and the approach.
    slots = {key: i for i, key in enumerate(advance.SECTORS.values())}
    layer = SimpleNamespace(slots=slots, cells=np.zeros((8, 6), "<u8"), doc={"bounds": [[-80, -120], [80, 120]]})
    plane = SimpleNamespace(primary=np.zeros((6, 8, 9), "u1"))
    plane.movement = plane.primary[:, :, 1]
    return layer, plane


def _entry(i, name, y, wrapped, tag="object"):
    # A minimal spawner with both position slots, or a direct prop with only one.
    position = field("POSITION_DATAPACK_CHUNK", f"0 {y} 0", "Vector3")
    body = field("NAME_DATAPACK_MICROCHUNK", name, "String") + position + field("Z_OFFSET_DATAPACK_CHUNK", 0)
    kind = "GameModeClass::MAP_OBJECT_"
    meta = field(kind + "EDITOR_ID_MICROCHUNK", i) + field(kind + "TYPE_NAME_MICROCHUNK", tag, "String")
    parent = position if wrapped else ""
    return ET.fromstring(
        f'<Chunk Name="125"><Chunk Name="126">{meta}</Chunk>'
        f'<Chunk Name="141"><Chunk>{body}</Chunk></Chunk>{parent}</Chunk>'
    )


def _layer(entries, width=8, height=100, bounds=((-80, -1920), (80, 1920)), water=None):
    root = ET.Element("ChunkFile")
    header = chunk(root, "0", 0)
    for label, value in [
        ("WIDTH", width * 40),
        ("HEIGHT", height * 40),
        ("MIN_BOUNDS", f"{bounds[0][0]} {bounds[0][1]} 0"),
        ("MAX_BOUNDS", f"{bounds[1][0]} {bounds[1][1]} 0"),
    ]:
        header.append(ET.fromstring(field("GameModeClass::MAP_" + label + "_CHUNK", value)))
    for key in ("NAME", "DESC", "SOB_NAME", "TED_NAME"):
        header.append(ET.fromstring(field(f"SOB_INSTANCE_DATA_{key}_MICROCHUNK", "old", "String")))
    grid = chunk(root, "TERRAIN_REGION_VARS_CHUNK", 1)
    for label, value in [("WIDTH", width), ("HEIGHT", height), ("CELLSIZE", 40)]:
        grid.append(ET.fromstring(field("TERRAIN_REGION_" + label + "_MC", value)))
    regions = advance.SECTORS if water is None else advance.SECTORS | {"water": woods.WATER}
    for bit, (role, name) in enumerate(regions.items()):
        row = chunk(root, "TERRAIN_REGION_INSTANCE_CHUNK", bit)
        ET.SubElement(chunk(row, "TERRAIN_REGION_INSTANCE_NAME", 1), "String").text = name
        row.append(ET.fromstring(field("TERRAIN_REGION_INSTANCE_BITINDEX_MC", bit)))
        if role == "A":
            bits = np.full((height, width), 1 << bit, "<u8")
            if water is not None:
                bits[water] |= 1 << len(advance.SECTORS)
            ET.SubElement(chunk(root, "TERRAIN_REGION_BITS_DATA_64_CHUNK", 2), "Raw").text = bits.tobytes().hex()
    chunk(root, "140", 140).extend(entries)
    return ET.tostring(root)


def _draft(wrapped=False):
    name = skirmish.MAGNET + "_"
    sizes = (9 * 800, 5 * 800)
    body = b"".join(ch.PAIR.pack(tag, n) + bytes(n) for tag, n in zip((4, 3), sizes, strict=True))
    return {
        "CTRL.sob": _layer([_entry(i, key, 1400, key not in skirmish.STARTS) for i, key in enumerate(advance.ROLES)]),
        "SHARED.sob": _layer(
            [_entry(1, name + "000", -1480, True), _entry(2, name + "006", -700, True), _entry(3, "P_HUT", 0, wrapped)]
        ),
        "CTRL.cpd": ch.encode(cpd._metadata(8, 100) + body, ch.PACKED),
        "opening.ted": b"old",
        "next.ted": b"next",
    }


def _board(spec):
    # Paint simple sectors around the six sockets. Use real clearance, template and lane checks.
    shape = (838, 745)
    cells = np.zeros(shape, "<u8")
    slots = {v: i for i, v in enumerate(advance.SECTORS.values())}
    for role, area in zip(
        "SABXYN",
        (
            np.s_[:287],
            np.s_[287:370, :372],
            np.s_[287:370, 372:],
            np.s_[480:630, :372],
            np.s_[480:630, 372:],
            np.s_[630:],
        ),
        strict=True,
    ):
        cells[area] = 1 << slots[advance.SECTORS[role]]
    _, prior = advance.translated(spec)
    coords = prior | spec["forward"] | {"N": [4820, 10820], "X": [-6700, 6020], "Y": [6740, 6020]}
    sites = [
        dict(name=k, type=skirmish.MARKER if k in skirmish.STARTS else k[:-4], xyz=list(coords[v]))
        for k, v in advance.ROLES.items()
    ]
    magnets = [dict(name=skirmish.MAGNET + "_" + key, type=skirmish.MAGNET, xyz=prior[key]) for key in spec["exits"]]
    control = SimpleNamespace(doc={"bounds": spec["bounds"], "objects": sites})
    shared = SimpleNamespace(doc={"bounds": spec["bounds"], "objects": magnets}, cells=cells, slots=slots)
    plane = SimpleNamespace(primary=np.zeros((*cells.T.shape, 9), "u1"))
    plane.movement = plane.primary[:, :, 1]
    for x, y, u, v in spec["reserve"]:
        plane.primary[x:u, y:v, RESERVE_LANE] = RESERVE
    return control, shared, plane


class ReceivingField(unittest.TestCase):
    def setUp(self):
        self.parts = {k: k.encode() for k in advance.SOURCES}
        self.spec = json.loads((mapio.ROOT / "maps/bezonvaux/advance.json").read_bytes())
        self.spec["pins"] = {k: identity(v)["sha256"] for k, v in self.parts.items()}

    def test_predecessor(self):
        raw = json.dumps(self.spec)
        spec = advance.recipe(raw, self.parts)
        seam, targets = advance.translated(spec)
        self.assertEqual(seam, -5280)
        self.assertEqual(targets, {"S": (-7660, -8380), "006": (-13180, -11794), "007": (13100, -9231)})
        with self.assertRaisesRegex(ValueError, "field pins"):
            advance.recipe(raw, self.parts | {"CTRL.sob": b"changed"})
        for bad in (
            {"scene": spec["scene"] | {"shift": 519}},
            {"home": [1, 5279]},
            {"exits": {"006": spec["home"]}},
            {"forward": {"A": [0, -5300], "B": [500, -80]}},
            {"leaf": "../another"},
            {"north": {"X": [100, 200, 1], "Y": [100, 400, -1]}},
            {"north": spec["north"] | {"X": [*spec["north"]["X"][:2], 0]}},
        ):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                advance.recipe(json.dumps(spec | bad), self.parts)

    def test_binding(self):
        leaf = self.spec["leaf"]
        root = ET.parse(mapio.ROOT / "mod/Data/XML/V2_Advance.xml").getroot()
        (node,) = root
        self.assertEqual(node.attrib, {"Name": leaf, "Variant": "Base_SimpleRTS_Campaign_Region_Instance"})
        self.assertEqual(
            {c.tag: c.text for c in node},
            {
                "MapFileName": leaf + ".ted",
                "ServerObjectFileName": leaf + "_CTRL.sob",
                "ArtServerObjectFileName": leaf + "_SHARED.sob",
                "PassabilityFilePrefix": leaf + "_SHARED",
                "PreviewLoadingTextureName": leaf + ".tga",
                "LuaMapScriptName": r"lua\MapScripts\V2_FrontB.lua",
            },
        )

    def test_baked(self):
        stem = self.spec["leaf"]
        raw = (mapio.ROOT / "maps/meuse/field.json").read_bytes()
        pins = json.loads(raw)
        files = {}
        for name in pins:
            key = "Data/Art/Textures/SRGB/" + name if name.endswith(".tga") else mapio.asset(name)
            files[key] = name.encode()
        layout = json.dumps(self.spec)
        with (
            patch.object(advance.route, "art", return_value=files) as art,
            patch.object(advance.deploy, "reference", return_value=960),
            patch.object(advance, "layouts", return_value={"tables": b"four"}) as generate,
        ):
            self.assertEqual(advance.baked("room", raw, layout, "src"), files | {"tables": b"four"})
            self.assertEqual(generate.call_args.args[1]["SHARED.cpd"], (stem + "_SHARED.cpd").encode())
            for invalid in [pins | {stem + "_CTRL.cpd": "0" * 64}, pins | {stem + ".ted": "bad"}, {}]:
                with self.assertRaises(ValueError):
                    advance.baked("room", json.dumps(invalid), layout, "src")
            art.assert_called_once_with("room", pins)

    def test_layouts(self):
        spec = self.spec
        leaf = spec["leaf"]
        spec["lanes"] = {k: spec["lanes"][k] for k in spec["exits"]}
        control, shared, plane = _board(spec)

        def offer():
            with (
                patch.object(advance, "Objects", side_effect=[control, shared]),
                patch.object(advance, "Passability", return_value=plane),
            ):
                return advance.layouts(spec, self.parts | {"SHARED.cpd": b"test"}, 960)

        offers = offer()
        self.assertEqual(len(offers), 4)
        for name, data in offers.items():
            self.assertIn("/" + leaf + "_TMP_", name)
            if "SOUTH" in name:
                self.assertEqual(data, b"return {\n\n}\n")
            else:
                self.assertEqual(data.count(b"ObjectType"), 4)

        i, j = zones.cell(plane.movement.shape, (-6700, 4420))
        plane.movement[i, j] = 4
        with self.assertRaisesRegex(ValueError, "blocked"):
            offer()
        plane.movement[i, j] = 0
        shared.doc["objects"][0]["xyz"] = (-13180, -11800)
        with self.assertRaisesRegex(ValueError, "changed arrival"):
            offer()

    def test_draft(self):
        # Keep terrain resampling separate (test_scene), exercising the XML and genuine CPD writer together.
        spec = self.spec | dict(
            leaf="V2_NEXT",
            bounds=[[-80, -1920], [80, 1920]],
            home=[0, 1600],
            exits={"006": [-80, 1500]},
            forward={"A": [-40, -1000], "B": [40, -1000]},
            scene=dict(rim=2, shift=80, extra_rows=4, resume=78),
            reserve=[[2, 2, 3, 98]],
        )
        surface = SimpleNamespace(shape=(100, 8), heights={BASE: np.full((100, 8), 128, dtype="<i2")})

        def draw(parts):
            raw = json.dumps(spec | {"pins": {k: identity(v)["sha256"] for k, v in parts.items()}})
            with (
                patch.object(advance, "Terrain", return_value=surface),
                patch.object(advance.scene, "advance", return_value=b"moved"),
            ):
                return advance.draft(raw, parts)

        result = draw(_draft())
        self.assertEqual(result["next.ted"], b"moved")
        plane = cpd.Passability(result["SHARED.cpd"])
        self.assertTrue(np.all(plane.elevations == 128 * STEP))
        self.assertEqual(np.count_nonzero(plane.primary[:, :, RESERVE_LANE]), 96)
        layer = Objects(Path("next.sob"), result["SHARED.sob"])
        self.assertEqual(layer.doc["counts"], {"object": 2})
        magnet, hut = layer.doc["objects"]
        self.assertEqual(magnet["xyz"], [-80, -1700, 6.26])
        self.assertEqual(hut["xyz"], [0, -80, 6.26])
        self.assertEqual(mapio.prop(layer.root, "SOB_INSTANCE_DATA_TED_NAME_MICROCHUNK").text, "V2_NEXT.ted")
        self.assertEqual(mapio.prop(layer.root, "SOB_INSTANCE_DATA_SOB_NAME_MICROCHUNK").text, "V2_NEXT_SHARED.sob")
        control = Objects(Path("ctrl.sob"), result["CTRL.sob"])
        self.assertEqual(control.doc["objects"][0]["xyz"], [0, -1600, 6.26])
        with self.assertRaisesRegex(ValueError, "expected one"):
            draw(_draft(wrapped=True))

    def test_claims(self):
        layer, _ = _channel()
        a, s, x = (1 << layer.slots[advance.SECTORS[r]] for r in "ASX")
        feature = 1 << 41
        layer.cells[1:4, 1:5] = feature | a
        expected = layer.cells.copy()
        expected[1:3, 1:5] = feature | s
        np.testing.assert_array_equal(advance._claims(layer, -40), expected)
        self.assertEqual(layer.cells[1, 1], feature | a)
        for bad in (0, a | s, x):
            layer.cells[1, 1] = bad
            with self.assertRaises(ValueError):
                advance._claims(layer, -40)

    def test_side_lane(self):
        layer, plane = _channel()
        layer.cells[2, 1:5] = 1 << layer.slots[advance.SECTORS["S"]]
        plane.primary[1:3, 2, RESERVE_LANE] = RESERVE

        def follow(dx=1):
            return advance._lane(layer, plane, (-80, -80), ("S", dx, 0))

        self.assertEqual(follow(), (0, -80))
        with self.assertRaisesRegex(ValueError, "no inside exit"):
            follow(-1)
        with self.assertRaisesRegex(ValueError, "arrival direction"):
            follow(0)
        for i in (1, 2, 3):
            plane.movement[i, 2] = 4
            with self.assertRaisesRegex(ValueError, "blocked"):
                follow()
            plane.movement[i, 2] = 0
        layer.cells[2, 3] = 0
        with self.assertRaisesRegex(ValueError, "territory"):
            follow()


load_tests = registered(ReceivingField)
