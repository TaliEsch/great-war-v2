"""A stock spike needs the complete influence region of both density samples."""

import unittest
from unittest.mock import patch

import numpy as np

from tools.maps.mapformat import crater_rows as cr
from tools.twwf.tests import registered


class WindowTest(unittest.TestCase):
    def setUp(self):
        self.stock = np.arange(240 * 100, dtype=np.int16).reshape(240, 100)
        self.heights = np.zeros_like(self.stock)
        self.heights[:110] = self.stock[100:210]
        self.steps = np.zeros(162)
        self.steps[11] = 3.85

    def review(self, steps=None):
        prior = self.steps if steps is None else steps
        with patch.object(cr, "_steps", side_effect=[self.steps, prior, self.steps / 2]):
            return cr._report(self.heights, self.stock, 100, 110, None)

    def test_clipped_edge(self):
        result = self.review()
        self.assertFalse(result["failed"])
        self.assertEqual(result["copied_over_limit"], [dict(row=42, stock_row=142, peak=3.85, stock=3.85)])
        with self.assertRaisesRegex(ValueError, "mismatch"):
            self.review(self.steps - 1)

    def test_one_changed_sample(self):
        for row in (31, 92):
            self.heights[row, 51] += 1
            self.assertTrue(self.review()["failed"])
            self.heights[row, 51] -= 1
        self.heights[93, 51] += 1
        self.assertFalse(self.review()["failed"])

    def test_new_or_mixed_strip(self):
        self.steps[29] = cr.LIMIT
        self.assertFalse(self.review()["failed"])
        self.steps[29] += 0.001
        self.assertTrue(self.review()["failed"])
        self.steps[141] = 4.1
        self.assertEqual(self.review()["other_peak"], 4.1)


load_tests = registered(WindowTest)
