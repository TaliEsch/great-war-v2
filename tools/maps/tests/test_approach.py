"""Ground before orders: direction, elbow room, unbroken reserves and labelled woods."""

import json
import struct
import unittest
from types import SimpleNamespace
from unittest.mock import patch

import numpy as np

from tools.maps import mapio, skirmish
from tools.maps.mapformat import advance, approach, ch, cpd, front, identity, plan, scene, woods
from tools.twwf.tests import registered

from .test_advance import _entry, _layer
from .test_cpd import packed, raster
from .test_scene import _road


class CrossingTests(unittest.TestCase):
    def test_sides(self):
        free = np.ones((180, 180), dtype=bool)
        points = {"A": [0, -2600], "Y": [0, 2600]}
        for armour, foot in approach.approaches(free, points).values():
            self.assertEqual((armour, foot), (-640, 640))
        # Opposite directions through a screen with one foot gap and one vehicle gap.
        free[68:71] = False
        free[68:71, 68:73] = True
        free[68:71, 105:116] = True
        self.assertEqual(approach.approaches(free, points)["A"], (640, -640))
        for col in (70, 105):
            copy = free.copy()
            copy[69, col] = False
            with self.assertRaisesRegex(ValueError, "pair of approaches: A"):
                approach.approaches(copy, points)

    def test_bank(self):
        free = np.ones((180, 180), dtype=bool)
        # Both must go directly ahead at first; a late exit still needs room
        # on *both* sides at the centre. The wall can never be crossed.
        free[18:51, 96:] = False
        sites = {"A": [0, -2600]}
        self.assertEqual(approach.approaches(free, sites)["A"], (-640, 640))
        free[51:83, 96:] = False
        with self.assertRaisesRegex(ValueError, "pair of approaches"):
            approach.approaches(free, sites)

    def test_inherited(self):
        old = np.zeros((9, 14, cpd.PRIMARY), "u1")
        new = old.copy()
        old[4, 11, 1:4] = [36, 0, 6]
        new[4, 4, 1:4] = [32, 2, 1]
        new[4, 5, 1:4] = [36, 0, 2]
        movement, brush, fresh = woods._combine(old, new, 2, 7)
        self.assertEqual(movement[4:6, 4].tolist(), [36, 36])
        self.assertEqual(brush[4:6, 4].tolist(), [6, 2])
        self.assertEqual(fresh[4:6, 4].tolist(), [False, True])
        new[4, 5, 3] = 0
        with self.assertRaisesRegex(ValueError, "brush context"):
            woods._combine(old, new, 2, 7)
        water = SimpleNamespace(cells=np.zeros((14, 9), "u8"), slots={woods.WATER: 4})
        source = SimpleNamespace(cells=water.cells.copy(), slots={woods.WATER: 2})
        source.cells[11, 4] = 4
        water.cells[4:6, 3] = 16
        copied = advance._water(water, source, {"rim": 2, "shift": 7})
        self.assertEqual(np.argwhere(copied).tolist(), [[4, 4], [5, 3]])
        self.assertEqual(water.cells[4, 3], 16)

    def test_ponds(self):
        water = {"world_xy": [[-40, 160], [40, 160], [40, 240], [-40, 240]], "tags": {}, "category": "water"}

        def mask(geom):
            data = json.dumps({"features": [water | {"geom": geom}]})
            return woods._pools(data, 200, (16, 12))

        self.assertFalse(mask("line").any())
        deep = mask("polygon")
        self.assertEqual(deep.sum(), 9)
        self.assertTrue(deep[7:10, 5:8].all())

    def test_contexts(self):
        prior = np.array([[0, 8, 2]], dtype="u1")
        mask = np.zeros((42, 54), dtype=bool)
        mask[1:15, 1:15] = True
        mask[20:41, 20:53] = True
        mask[3:9, 37:43] = True
        movement, brush = woods.paint(mask, prior, 10, 1)
        self.assertEqual(set(brush.ravel()), {0, 9, 10})
        self.assertFalse(movement[:15, 37:].any())
        self.assertFalse(movement[~mask].any())
        self.assertEqual(movement[9, 1:5].tolist(), [0, 4, 4, 36])
        prior[0, 2] = 254
        with self.assertRaisesRegex(ValueError, "exhausted"):
            woods.paint(mask, prior, 10, 1)

    def test_ground(self):
        raw = raster()
        header = raw[: cpd.META.size]
        stock = header + struct.pack("<II", 2, 30) + bytes(range(30)) + raw[-38:]
        primary = cpd.inherited(packed(stock), (3, 2))
        self.assertEqual(primary[2, 1].tolist(), list(range(25, 30)))
        for bad in (stock + b"x", raw):
            with self.assertRaises(ValueError):
                cpd.inherited(packed(bad), (3, 2))
        plane = cpd.Passability(packed(raw[:56] + bytes(54) + raw[-38:]))
        movement = np.array([[0, 4, 0], [36, 0, 32]], dtype="u1")
        brush = np.array([[0, 0, 0], [4, 0, 7]], dtype="u1")
        ring = movement == cpd.BRUSH
        obj = cpd.Passability(plane.ground(movement, brush, ring))
        self.assertTrue(np.array_equal(obj.secondary, plane.secondary))
        self.assertEqual(obj.primary[2, 1, 1:4].tolist(), [32, 2, 7])
        self.assertEqual(obj.primary[0, 1, 1:4].tolist(), [36, 0, 4])
        movement[0, 0] = cpd.PIT
        self.assertEqual(cpd.Passability(plane.ground(movement, brush, ring)).movement[0, 0], cpd.PIT)
        with self.assertRaisesRegex(ValueError, "invalid ground"):
            plane.ground(movement, brush, ring | (movement == cpd.PIT))
        movement[0, 0] |= cpd.MOVEMENT
        with self.assertRaisesRegex(ValueError, "invalid ground"):
            plane.ground(movement, brush, ring)
        movement[0, 0] = 0
        with self.assertRaisesRegex(ValueError, "context mismatch"):
            plane.ground(movement, brush * 0, ring)
        with self.assertRaisesRegex(ValueError, "invalid ground"):
            plane.ground(movement, brush, ~ring)


class PositionTests(unittest.TestCase):
    def setUp(self):
        self.spec = json.loads((mapio.ROOT / "maps/bezonvaux/salient.json").read_bytes())
        self.shape = (838, 745)

    def _parts(self):
        rows, cols = self.shape
        args = cols, rows, self.spec["bounds"]

        def encoded(tag, stride):
            body = cpd._metadata(cols, rows)
            for key, length in [(tag, stride), (3, 5)]:
                size = cols * rows * length
                body += ch.PAIR.pack(key, size) + bytes(size)
            return ch.encode(body, ch.PACKED)

        points = [
            _entry(i, k, 0, k not in skirmish.STARTS, skirmish.MARKER if k in skirmish.STARTS else k[:-4])
            for i, k in enumerate(advance.ROLES)
        ]
        gates = [_entry(i, f"{skirmish.MAGNET}_{i:03d}", 0, True, skirmish.MAGNET) for i in range(10)]
        return {
            "opening.ted": b"old",
            "next.ted": b"new",
            "survey.tif": b"survey",
            "paths.json": b"paths",
            "CTRL.sob": _layer(points, *args),
            "SHARED.sob": _layer(gates, *args),
            "CTRL.cpd": encoded(4, 9),
            "opening.cpd": encoded(2, 5),
        }

    def test_surveyed_field(self):
        # Keep the TIFF and path codecs separate. Exercise claims, movement,
        # both XML round trips, the site check and the north-up sheet together.
        parts = self._parts()
        spec = self.spec | {
            "pins": {k: identity(v)["sha256"] for k, v in parts.items()},
            "woods": {"slots": [1], "minimum": 10, "inset": 0},
        }
        with self.assertRaisesRegex(ValueError, "survey plan"):
            advance.recipe(json.dumps(spec | {"survey": None}), parts)
        sheet = np.zeros(self.shape, dtype="u1")
        sheet[460:500, 340:400] = 1
        sheet[580:735, 80:210] = 1  # A rear stand also balances the longer northern sector.
        grid = SimpleNamespace(
            shape=self.shape, material=sheet, heights={36: sheet.astype("<i2")}, palette=["grass", "wood"]
        )
        with (
            patch.object(advance, "Terrain", return_value=grid),
            patch.object(plan, "Terrain", return_value=grid),
            patch.object(scene, "advance", return_value=b"field"),
            patch.object(scene, "splines", return_value=[_road("lane", 1300, 3300)]),
        ):
            out = advance.draft(json.dumps(spec), parts)
            plane = cpd.Passability(out["SHARED.cpd"])
            self.assertTrue(plane.movement[350, 480])
            self.assertFalse(plane.movement[372, 480])
            self.assertEqual(len(advance.layouts(spec, out, 960)), 4)
            self.assertEqual(plan.overview(spec, out, "Test").size, (1049, 910))
            out["SHARED.cpd"] = out["CTRL.cpd"]
            with self.assertRaisesRegex(ValueError, "changed ring"):
                advance.layouts(spec, out, 960)

    def test_frame(self):
        spec = self.spec
        sites = front.sites(spec)
        front.validate(spec)
        front.verify(self.shape, spec, sites)
        self.assertEqual(sites["S"], [-7660, -9980])
        strip = front.ring(self.shape, spec)
        expected = np.zeros_like(strip)
        expected[31:-31, 31:-31] = True
        expected[57:-57, 59:-59] = False
        self.assertTrue(np.array_equal(strip, expected))
        spec["exits"]["007"][1] = -3130
        with self.assertRaisesRegex(ValueError, "entrance"):
            front.verify(self.shape, spec, sites)

    def test_invalid_plan(self):
        spec = self.spec
        for width in (27, 30):
            with self.assertRaisesRegex(ValueError, "side strip"):
                front.validate(spec | {"edge": width})
        with self.assertRaisesRegex(ValueError, "field sites"):
            advance.layouts(spec | {"sites": spec["sites"] | {"S": [0, 0]}}, {}, 960)
        with self.assertRaisesRegex(ValueError, "survey plan"):
            front.validate(spec | {"survey": None})

    def test_claims(self):
        keep = np.uint64(1 << 51)
        shared = SimpleNamespace(
            cells=np.full(self.shape, keep), slots={k: i for i, k in enumerate(advance.SECTORS.values())}
        )
        spec = self.spec
        sites = front.sites(spec)
        spec["lines"] = [[u, a + 480, b + 480] for u, a, b in spec["lines"]]
        shared.cells = front.claims(shared, spec, -6880, advance.SECTORS)
        self.assertTrue(np.all(shared.cells & keep))
        self.assertTrue(np.all(shared.cells[419] == keep))
        plane = SimpleNamespace(movement=np.zeros(self.shape[::-1], dtype="u1"))
        front.measure(shared, plane, spec, sites, advance.SECTORS)
        plane.movement[180, 170] = 4
        with self.assertRaisesRegex(ValueError, "blocked near S"):
            front.measure(shared, plane, spec, sites, advance.SECTORS)
        spec["lines"][3][1] -= 1000
        with self.assertRaisesRegex(ValueError, "gap"):
            front.claims(shared, spec, -6880, advance.SECTORS)


load_tests = registered(CrossingTests, PositionTests)
