"""Ground before orders: direction, elbow room, unbroken reserves and labelled woods."""

import json
import struct
import unittest
from pathlib import Path
from types import SimpleNamespace

import numpy as np

from tools.maps.mapformat import advance, approach, cpd, front, woods

from .test_cpd import packed, raster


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
        with self.assertRaisesRegex(ValueError, "context mismatch"):
            plane.ground(movement, brush * 0, ring)
        with self.assertRaisesRegex(ValueError, "invalid ground"):
            plane.ground(movement, brush, ~ring)


class PositionTests(unittest.TestCase):
    def setUp(self):
        self.spec = json.loads(Path("maps/bezonvaux/salient.json").read_bytes())
        self.shape = (838, 745)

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
