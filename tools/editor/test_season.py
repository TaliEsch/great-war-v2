import unittest
import numpy as np
from tools.editor.season import lateral


class SeasonalEdges(unittest.TestCase):
    def setUp(self):
        self.a = np.zeros((385, 312, 3), dtype="uint8")
        self.a[:, 14:29] = (18, 52, 86)
        self.a[:, 29:40] = (0, 255, 0)
        self.a[:, -40:] = self.a[:, 39::-1]
        self.positions = [(-11920, 0), (11920, 0)]

    def test_both_banks(self):
        west, east = lateral(self.a, self.positions)
        self.assertEqual(west[1], east[1])
        outer, inner, clear = west[1]
        self.assertTrue(outer > 11920 > inner > clear > 10000)

    def test_separate_patches(self):
        self.a[192, 22] = 0
        with self.assertRaisesRegex(ValueError, "split"):
            list(lateral(self.a, self.positions))

    def test_wrong_bank(self):
        self.a[:, -40:] = 0
        with self.assertRaisesRegex(ValueError, "missing"):
            list(lateral(self.a, self.positions))
