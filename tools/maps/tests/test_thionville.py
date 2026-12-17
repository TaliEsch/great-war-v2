"""Offline controls on the actual bytes intended for import, without the placement module."""

import hashlib
import unittest

import numpy as np

from tools.maps.thionville import relief
from tools.twwf.tests import registered

# Independent pilot survey: sample spacing and world origin after import.
STEP = 40


def at(x, y):
    return round(419 - y / STEP), round(341 + x / STEP)


def worst_grade(z, samples):
    """Bound all corner gradients, including opposing edges of each square."""
    dx = np.abs(z[:, samples:] - z[:, :-samples])
    dy = np.abs(z[samples:] - z[:-samples])
    run = samples * STEP
    return np.hypot(np.maximum(dx[:-samples], dx[samples:]), np.maximum(dy[:, :-samples], dy[:, samples:])).max() / run


class Thionville(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.raw = relief.height()
        cls.z = relief.LOW + cls.raw.astype(float) * ((relief.HIGH - relief.LOW) / 255)

    def test_import(self):
        self.assertEqual((relief.LOW, relief.HIGH), (-570, 540))
        self.assertEqual(self.raw.shape, (838, 683))
        self.assertEqual(self.raw.dtype, np.uint8)
        self.assertEqual(
            hashlib.sha256(self.raw.tobytes()).hexdigest(),
            "0850ee6f90b96a9f9a8f489b75cc4520aac7fa2c6531b55b8d3f59309c193a50",
        )
        self.assertGreater(self.z.min(), 0)
        self.assertLess(self.z.max(), relief.HIGH)

    def test_all_approaches_and_placement_scales(self):
        # Check every possible site, not just the centres of the proposed pads.
        self.assertAlmostEqual(worst_grade(np.array([[0, 0], [0, 40]]), 1), np.sqrt(2))
        self.assertLess(worst_grade(self.z, 1), 0.18)
        for span in (400, 800, 1600, 3200):
            with self.subTest(span=span):
                self.assertLess(worst_grade(self.z, span // STEP), 0.085)

    def test_repeat_landmarks(self):
        def elevation(x, y):
            return self.z[at(x, y)]

        # A high western crown, a lower eastern tongue and a dip south of the gap.
        west, centre, east = (elevation(x, 0) for x in (-6000, 0, 6000))
        self.assertGreater(west - east, 80)
        self.assertGreater(east - centre, 120)
        self.assertGreater(west - elevation(-10000, 0), 90)
        self.assertGreater(east - elevation(10000, 0), 60)
        self.assertLess(elevation(0, -1000), centre)
        # Follow the hollow diagonally from the north rim to the south rim of the overlap.
        self.assertGreater(elevation(2000, 3200) - elevation(2000, -3200), 80)
        self.assertGreater(elevation(-2000, -3200) - elevation(-2000, 3200), 60)
        # The shared trench on the eastern slope rises towards the spur.
        self.assertGreater(elevation(3380, -1180) - elevation(1460, -1180), 40)

    def test_new_ground(self):
        # The opening's low centre becomes a high back on the new southern ground.
        for y, direction in ((10000, -1), (-10000, 1)):
            mid = self.z[at(0, y)]
            for flank in (-6000, 6000):
                side = self.z[at(flank, y)]
                self.assertGreater(direction * (mid - side), 80)

    def test_two_way_flanks(self):
        # Total uphill travel along every parallel in each 800-wide strip.
        for top, bottom in ((14400, -3200), (3200, -14400)):
            for x in (-8600, 8600):
                with self.subTest(top=top, x=x):
                    first, left = at(x - 400, top)
                    last, right = at(x + 400, bottom)
                    change = np.diff(self.z[first : last + 1, left : right + 1], axis=0)
                    self.assertEqual(change.shape, (440, 21))
                    for rise in (change, -change):
                        self.assertLess(np.maximum(rise, 0).sum(axis=0).max(), 130)


load_tests = registered(Thionville)
