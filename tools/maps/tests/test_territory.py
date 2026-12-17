"""Synthetic SHARED XML and independent little-endian registration controls."""

import unittest
from copy import deepcopy
from math import inf, nan, nextafter
from xml.etree import ElementTree as ET

import numpy as np

from tools.maps.thionville.territory import at, paint
from tools.twwf.tests import registered

LABELS = tuple(
    "Capturable_Region_" + name
    for name in ("Allied_01", "Allied_02", "German_01", "German_02", "Allied_Home", "German_Home")
)
A, B, X, Y, SOUTH, NORTH = LABELS
# Force centres exactly on both split lines, a neutral waist and two extreme corners.
ZONES = {
    SOUTH: (-13660, -16760, 13660, -60),
    A: (-120, -60, 0, 0),
    B: (0, -60, 120, 0),
    X: (-120, 60, 0, 140),
    Y: (0, 60, 120, 140),
    NORTH: (-13660, 140, 13660, 16760),
}
BLANK = "0" * (838 * 683 * 16)


def chunk(node, name, code):
    return ET.SubElement(node, "Chunk", Name=name, Id=str(code))


def field(node, name, code, tag, value):
    item = ET.SubElement(node, "MicroChunk", Name=name, Id=str(code))
    ET.SubElement(item, tag).text = str(value)


def fixture():
    root = ET.Element("ChunkFile")
    header = chunk(root, "0", 0)
    field(header, "GameModeClass::MAP_WIDTH_CHUNK", 13, "Float", "27320.000000")
    field(header, "GameModeClass::MAP_HEIGHT_CHUNK", 14, "Float", "33520.000000")
    field(root, "SOB_INSTANCE_DATA_SOB_NAME_MICROCHUNK", 105, "String", "EXAMPLE_SHARED.sob")
    field(root, "GameModeClass::MAP_AI_PLAYER_LIST_ENTRY_MICROCHUNK", 33, "String", "ENVIRONMENTPLAYER")
    other = ET.SubElement(root, "Raw")
    other.text = "EF"
    main = chunk(chunk(root, "6000", 6000), "TERRAIN_REGION_MAIN_CHUNK", 8032011)
    grid = chunk(main, "TERRAIN_REGION_VARS_CHUNK", 8032012)
    field(grid, "TERRAIN_REGION_WIDTH_MC", 0, "Int32", 683)
    field(grid, "TERRAIN_REGION_HEIGHT_MC", 1, "Int32", 838)
    field(grid, "TERRAIN_REGION_CELLSIZE_MC", 2, "Float", "40.000000")
    raw = ET.SubElement(chunk(main, "TERRAIN_REGION_BITS_DATA_64_CHUNK", 8032016), "Raw")
    raw.text = BLANK
    rows = chunk(main, "TERRAIN_REGION_INSTANCE_LIST_CHUNK", 8032014)
    for bit, label in enumerate(LABELS, 20):
        row = chunk(rows, "TERRAIN_REGION_INSTANCE_CHUNK", 8032015)
        variables = chunk(row, "TERRAIN_REGION_INSTANCE_VARIABLES_CHUNK", 8032111)
        field(variables, "TERRAIN_REGION_INSTANCE_BITINDEX_MC", 0, "Int32", bit)
        ET.SubElement(chunk(row, "TERRAIN_REGION_INSTANCE_NAME", 8032112), "String").text = label
    return root, raw


class Territory(unittest.TestCase):
    def setUp(self):
        self.root, self.raw = fixture()

    def test_full_raster_and_unrelated_bits(self):
        # Vary bits above and below the mask. Seed every cell with an obsolete claim.
        extras = np.arange(683 * 838, dtype="<u8").reshape(838, 683) | 0x8000000004080000
        self.raw.text = (extras | (1 << 21)).tobytes().hex()
        before = ET.tostring(self.root)
        original = self.raw.text
        self.assertIsNone(paint(self.root, ZONES))
        painted = self.raw.text
        self.raw.text = original
        self.assertEqual(ET.tostring(self.root), before)
        self.raw.text = painted
        # Row 419 has centre y=20. Column 341 has centre x=0.
        expected = extras.copy()
        expected[:417] |= 1 << 24
        expected[417:419, 338:341] |= 1 << 20
        expected[417:419, 341:344] |= 1 << 21
        expected[420:422, 338:341] |= 1 << 22
        expected[420:422, 341:344] |= 1 << 23
        expected[422:] |= 1 << 25
        self.assertTrue(painted == expected.tobytes().hex().upper())
        paint(self.root, dict(reversed(ZONES.items())))
        self.assertTrue(self.raw.text == painted)

    def test_edges_and_repaint(self):
        paint(self.root, ZONES)
        for x, y, owner in [
            (-13660, -16760, SOUTH),
            (13659.999, 16759.999, NORTH),
            (-20, -80, B),
            (nextafter(-20, -inf), -80, A),
            (0, nextafter(0, -inf), B),
            (0, 0, None),
            (-80, 40, X),
            (80, 40, Y),
            (100, 40, None),
            (0, 120, NORTH),
        ]:
            self.assertEqual(at(self.root, x, y), owner, (x, y))
        paint(self.root, ZONES | {A: ZONES[NORTH], NORTH: ZONES[A]})
        self.assertEqual(at(self.root, -40, -20), NORTH)
        self.raw.text = BLANK
        self.assertIsNone(at(self.root, -40, -20))
        self.root.find('.//Chunk[@Name="TERRAIN_REGION_INSTANCE_NAME"]/String').text = B
        with self.assertRaises(ValueError):
            at(self.root, -40, -20)

    def test_coordinates(self):
        for x, y in ((-13661, 0), (13660, 0), (0, -16761), (0, 16760), (True, 0), (0, nan), (inf, 1), (0, "0")):
            with self.subTest(x=x, y=y), self.assertRaises(ValueError):
                at(self.root, x, y)

    def test_invalid_rectangles(self):
        for box in (
            None,
            (-120, -60, 0),
            (-120, -60, 0, 0, 0),
            (-120, -60, True, 0),
            (-120, -60, 0, nan),
            (-13661, -60, 0, 0),
            (-120, -16761, 0, 0),
            (-120, -60, 0, 16761),
            (-120, -60, inf, 0),
            (-120, -60, -120, 0),
            (-120, 0, 0, -60),
            (-119, -60, -118, 0),
            (-120, -60, 1, 0),
            (-120, -60, 0, 60.5),
        ):
            with self.subTest(box=box), self.assertRaises(ValueError):
                paint(self.root, ZONES | {A: box})
        for zones in [[], {}, ZONES | {"unknown": ZONES[A]}, {k: v for k, v in ZONES.items() if k != B}]:
            with self.assertRaises(ValueError):
                paint(self.root, zones)
        # World overlap [-10,-9) is wholly between centres. Raster tests alone miss it.
        with self.assertRaises(ValueError):
            paint(self.root, ZONES | {A: (-120, -60, -9, 0), B: (-10, -60, 120, 0)})
        self.assertTrue(self.raw.text is BLANK)

    def rejected(self, root, raw):
        before = raw.text
        with self.assertRaises(ValueError):
            paint(root, ZONES)
        with self.assertRaises(ValueError):
            at(root, 0, 0)
        self.assertTrue(raw.text is before)

    def test_bad_payload_or_stacked_claim_away_from_lookup(self):
        for text in (
            None,
            "",
            BLANK[1:],
            BLANK + "00",
            "  " + BLANK[2:],
            "GG" + BLANK[2:],
            BLANK[:-16] + "0000100200000000",
        ):
            self.raw.text = text
            self.rejected(self.root, self.raw)

    def test_header_changes(self):
        for key, value in [
            ("SOB_INSTANCE_DATA_SOB_NAME_MICROCHUNK", "MAP_ALLIED_CTRL.sob"),
            ("GameModeClass::MAP_AI_PLAYER_LIST_ENTRY_MICROCHUNK", "ENEMYPLAYER"),
            ("GameModeClass::MAP_WIDTH_CHUNK", "27000.000000"),
            ("GameModeClass::MAP_HEIGHT_CHUNK", "33500.000000"),
            ("TERRAIN_REGION_WIDTH_MC", "838"),
            ("TERRAIN_REGION_HEIGHT_MC", "683"),
            ("TERRAIN_REGION_CELLSIZE_MC", "20.000000"),
            ("TERRAIN_REGION_INSTANCE_BITINDEX_MC", "21"),
            ("TERRAIN_REGION_INSTANCE_NAME", B),
        ]:
            with self.subTest(key=key):
                root, raw = fixture()
                root.find(f'.//*[@Name="{key}"]/*').text = value
                self.rejected(root, raw)

    def test_ambiguous_xml(self):
        for key in (
            "TERRAIN_REGION_VARS_CHUNK",
            "TERRAIN_REGION_BITS_DATA_64_CHUNK",
            "TERRAIN_REGION_INSTANCE_CHUNK",
            "TERRAIN_REGION_INSTANCE_BITINDEX_MC",
            "TERRAIN_REGION_INSTANCE_NAME",
            "TERRAIN_REGION_HEIGHT_MC",
        ):
            with self.subTest(key=key):
                root, raw = fixture()
                node = root.find(f'.//*[@Name="{key}"]')
                root.append(deepcopy(node))
                self.rejected(root, raw)
        data = self.root.find('.//Chunk[@Name="TERRAIN_REGION_BITS_DATA_64_CHUNK"]')
        data.set("Id", "1")
        self.rejected(self.root, self.raw)
        data.set("Id", "8032016")
        data.append(deepcopy(self.raw))
        self.rejected(self.root, self.raw)
        data.remove(self.raw)
        ET.SubElement(data[0], "String")
        self.rejected(self.root, data[0])


load_tests = registered(Territory)
