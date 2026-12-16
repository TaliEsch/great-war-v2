import unittest

import numpy as np
from PIL import Image

from tools.twwf.screen import densest, extension, fit_residual, matches, rectangle_view, sealed
from tools.twwf.tests import registered


class Changes(unittest.TestCase):
    def test_limits(self):
        a = np.zeros((385, 312, 3), np.uint8)
        a[368, 14:298] = (18, 52, 86)
        a[369, 14:298] = (15, 88, 71)
        a[370, 14:298] = (0, 255, 0)
        a[368:371, 298] = [(78, 34, 122), (76, 57, 112), (66, 165, 66)]
        b = a.copy()
        b[369:371] = a[368]
        extension(a, b)
        for y, x in [(370, 14), (370, 297), (370, 298), (369, 245), (240, 155), (0, 0)]:
            bad = b.copy()
            bad[y, x] = (0, 255, 0)
            with self.assertRaises(ValueError):
                extension(a, bad)

    def test_corners(self):
        a = np.zeros((60, 80), bool)
        a[-20:, -20:] = True
        self.assertEqual(densest(a, 20), 400)
        self.assertEqual(densest(a.T[::-1], 20), 400)

    def test_residual_windows(self):
        g = np.zeros((22, 1062), bool)
        b = g.copy()
        b[10:13, 38:1021] = True
        g[7:10, 37:40] = True
        fit_residual(g, b)
        g[7, 40] = True
        with self.assertRaises(ValueError):
            fit_residual(g, b)
        g[7, 40] = False
        b[10, 50:55] = False
        with self.assertRaises(ValueError):
            fit_residual(g, b)

    def test_driver_controls(self):
        blue = (18, 52, 86)
        patch = Image.new("RGB", (5, 5))
        patch.paste(blue, (0, 0, 5, 3))
        self.assertFalse(matches(patch, blue))
        patch.putpixel((0, 3), blue)
        self.assertTrue(matches(patch, blue))
        frame = Image.new("RGB", (1600, 1600))
        for x in (668, 961, 1365):
            for y, c in [(1360, "green"), (1410, "blue"), (1439, "green"), (1460, "magenta")]:
                frame.paste(c, (x, y, x + 1, y + 1))
        rectangle_view(frame)
        frame.putpixel((1365, 1460), blue)
        with self.assertRaises(ValueError):
            rectangle_view(frame)
        frame.paste(blue, (115, 737, 399, 740))
        sealed(frame)
        frame.putpixel((398, 739), (0, 255, 0))
        with self.assertRaises(ValueError):
            sealed(frame)


load_tests = registered(Changes)
