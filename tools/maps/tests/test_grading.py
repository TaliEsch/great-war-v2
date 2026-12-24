"""Pre-painting corrections belong only to fresh dry ground."""

import unittest

import numpy as np

from tools.maps.mapformat.grading import fringe, grade, shelter, skirts
from tools.twwf.tests import registered


class GradeTest(unittest.TestCase):
    def test_both_ends(self):
        z = np.random.default_rng(41).normal(70, 12, (281, 120))
        z[:, 40:45] = [-4, 0, 1, 2, -10]
        original = z.copy()
        field = grade(z, 10, 80, 0, copied_is_south=True)
        np.testing.assert_array_equal(z, original)
        np.testing.assert_array_equal(field, grade(z[::-1], 10, 80, 0, copied_is_south=False)[::-1])
        np.testing.assert_array_equal(field[:83], z[:83])
        np.testing.assert_array_equal(field[-10:], z[-10:])
        np.testing.assert_array_equal(field[:, :10], z[:, :10])
        np.testing.assert_array_equal(field[:, -10:], z[:, -10:])
        shore = 2
        np.testing.assert_array_equal(field[z <= shore], z[z <= shore])
        self.assertFalse(np.array_equal(z, field))
        np.testing.assert_array_equal(z, grade(z, 10, 0, 0, copied_is_south=False))

    def test_steep_flag(self):
        z = np.broadcast_to(100.0 + 6.0 * np.arange(128), (260, 128)).copy()
        for side, row in ((True, 180), (False, 79)):
            z2 = shelter(z, [(180, 60), (79, 60)], (10, 90), 0, copied_is_south=side)
            self.assertEqual(z2[row, 60], z[row, 60])
            self.assertLess(z2[row, 63] - z2[row, 60], 9)
            np.testing.assert_array_equal(z2[259 - row], z[259 - row])
            np.testing.assert_array_equal(z2[:, :48], z[:, :48])
        with self.assertRaisesRegex(ValueError, "site outside"):
            shelter(z, [(1, 3)], (10, 90), 0, copied_is_south=True)

    def test_shelf(self):
        z = np.full((194, 120), 44.0)
        z[:, 20:100] += 80
        z[:, 103:] = -5
        fixed = skirts(z, 20, 74, 0, copied_is_south=True)
        np.testing.assert_array_equal(fixed[:75], z[:75])
        np.testing.assert_array_equal(fixed[:, 103:], z[:, 103:])
        np.testing.assert_array_equal(fixed[:, :6], z[:, :6])
        self.assertLess(fixed[100, 20] - fixed[100, 19], 40)
        np.testing.assert_array_equal(fixed, skirts(z[::-1], 20, 74, 0, copied_is_south=False)[::-1])

    def test_paint_follows_free_ground(self):
        tiles = np.zeros((64, 75), dtype=np.uint8)
        turf = 5
        tiles[17:] = turf
        fence = np.zeros_like(tiles, dtype=bool)
        fence[16:18, 5:24] = True
        fence[16, 32:55] = True
        south, north = tiles.copy(), tiles[::-1].copy()
        fringe(south, fence, 16, copied_is_south=True)
        fringe(north, fence[::-1], 16, copied_is_south=False)
        np.testing.assert_array_equal(south, north[::-1])
        np.testing.assert_array_equal(south[:, 5:24], tiles[:, 5:24])
        np.testing.assert_array_equal(south[:, 32:55], tiles[:, 32:55])
        np.testing.assert_array_equal(south[20:], tiles[20:])
        np.testing.assert_array_equal(south[:17], tiles[:17])
        self.assertTrue((south[17] == 0).any())
        self.assertTrue((south[17, 55:] == turf).any())

    def test_long_cut(self):
        heights = np.full((320, 150), 100.0)
        heights[:, 70:78] -= 36
        softened = grade(heights, 12, 95, 0, copied_is_south=True)
        self.assertGreater(softened[240, 74], heights[240, 74] + 10)
        self.assertLess(softened[240, 74], softened[240, 60])
        with self.assertRaisesRegex(ValueError, "short advance"):
            grade(heights, 12, 295, 0, copied_is_south=True)
        heights[95, 36] = np.nan
        with self.assertRaisesRegex(ValueError, "invalid relief"):
            grade(heights, 12, 95, 0, copied_is_south=True)


load_tests = registered(GradeTest)
