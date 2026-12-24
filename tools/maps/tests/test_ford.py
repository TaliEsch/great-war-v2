"""Cells on a surveyed bank, not a general exemption for every road."""

import unittest

import numpy as np

from tools.maps.mapformat import cpd, ford

from .test_finish import _surface


class FordTest(unittest.TestCase):
    """A real opening on the named curve and nowhere else."""

    def setUp(self):
        self.fresh = np.ones((41, 51), bool)
        self.fresh[:6] = False
        self.fresh[:, 0] = False
        self.road = dict(id="R03", width_u=120, curve_xy=[[0, -240], [0, 0], [0, 240]])
        self.crossing = dict(road="R03", xy=[0, 0], width_u=400)
        self.stream = dict(movement="Pit", width_u=160, pts_xy=[[-1200, 0], [1200, 0]], crossings=[self.crossing])

    def water(self):
        """Run with the declared new field and just one finished crossing road."""
        return ford.channels([self.stream], [self.road], self.fresh)

    def test_four_cells_and_gap(self):
        """A four-cell band has the right width even on an odd-sized field."""
        pit, gap = self.water()
        self.assertEqual(int(pit[:, 10].sum()), 4)
        self.assertFalse(pit[:, 0].any())
        self.assertFalse(pit[:, 25].any())
        self.assertTrue(gap[20, 25])
        self.assertTrue(pit[20, 31])
        self.assertFalse((pit & gap).any())
        self.stream["movement"] = "open"
        self.assertFalse(any(layer.any() for layer in self.water()))

    def test_retained_end(self):
        """A winding channel must never erase an older slot or reserve ring."""
        self.stream.update(pts_xy=[[0, -850], [0, 0], [0, 850]])
        pit, _ = self.water()
        self.assertFalse(pit[:6].any())
        self.assertTrue(pit[6, 25])

    def test_stray_crossing(self):
        """Both the declared river and the actual road must reach the gap."""
        cases = [
            ("xy", [120, 0], "missed finished road"),
            ("xy", [0, 240], "missed water"),
            ("road", "other", "missing bridge road"),
            ("width_u", 120, "narrower"),
        ]
        for key, value, error in cases:
            with self.subTest(error=error):
                self.stream["crossings"] = [{**self.crossing, key: value}]
                with self.assertRaisesRegex(ValueError, error):
                    self.water()

    def test_readback(self):
        """Movement is column-first, with retained bits and bridge checks separate."""
        base = cpd.Passability(cpd.Passability(_surface(9)).blank())
        mask = np.zeros_like(base.movement.T, dtype=bool)
        mask[2, 1] = True
        places = mask.astype(np.uint8) * cpd.PIT
        gap = np.zeros_like(mask)
        gap[3, 1] = True
        raw = base.ground(places, np.zeros_like(places), np.zeros_like(mask))
        ford.verify(raw, mask, gap)
        with self.assertRaisesRegex(ValueError, "missing"):
            ford.verify(raw, gap, mask)
        with self.assertRaisesRegex(ValueError, "blocked"):
            ford.verify(raw, mask, mask)
