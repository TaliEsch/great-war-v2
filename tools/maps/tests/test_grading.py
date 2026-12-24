"""Pre-painting corrections belong only to fresh dry ground."""

import unittest

import numpy as np

from tools.maps.mapformat.grading import grade, shelter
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
            z2 = shelter(z, [(180, 60), (79, 60)], 10, 90, 0, copied_is_south=side)
            self.assertEqual(z2[row, 60], z[row, 60])
            self.assertLess(z2[row, 63] - z2[row, 60], 9)
            np.testing.assert_array_equal(z2[259 - row], z[259 - row])
            np.testing.assert_array_equal(z2[:, :48], z[:, :48])
        with self.assertRaisesRegex(ValueError, "site outside"):
            shelter(z, [(1, 3)], 10, 90, 0, copied_is_south=True)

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
