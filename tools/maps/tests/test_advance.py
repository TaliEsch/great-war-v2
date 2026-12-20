"""A new campaign field may not shift the old command post or close its side arrivals."""

import json
import unittest
from types import SimpleNamespace
from unittest.mock import patch
from xml.etree import ElementTree as ET

import numpy as np

from tools.maps import mapio
from tools.maps.mapformat import advance, identity, route
from tools.maps.mapformat.cpd import RESERVE, RESERVE_LANE
from tools.twwf.tests import registered


def _channel():
    # One row of skirt, then two rows of inherited terrain and the approach.
    slots = {key: i for i, key in enumerate(advance.SECTORS.values())}
    layer = SimpleNamespace(slots=slots, cells=np.zeros((8, 6), "<u8"), doc={"bounds": [[-80, -120], [80, 120]]})
    plane = SimpleNamespace(primary=np.zeros((6, 8, 9), "u1"))
    plane.movement = plane.primary[:, :, 1]
    return layer, plane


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
        with patch.object(route, "_clear"):
            offers = route.templates(self.spec["north"], leaf, 960, (None, None, []))
        self.assertEqual(len(offers), 4)
        for name, data in offers.items():
            self.assertIn("/" + leaf + "_TMP_", name)
            if "SOUTH" in name:
                self.assertEqual(data, b"return {\n\n}\n")
            else:
                self.assertEqual(data.count(b"ObjectType"), 4)

    def test_claims(self):
        layer, _ = _channel()
        a, s, x = (1 << layer.slots[advance.SECTORS[r]] for r in "ASX")
        feature = 1 << 41
        layer.cells[1:4, 1:5] = feature | a
        expected = layer.cells.copy()
        expected[1:3, 1:5] = feature | s
        np.testing.assert_array_equal(advance._claims(layer, -40), expected)
        self.assertEqual(layer.cells[1, 1], feature | a)
        for bad in (a | s, x):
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
