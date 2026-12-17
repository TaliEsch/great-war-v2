import unittest

import numpy as np

from tools.maps.studio.forest import region_change
from tools.maps.studio.pockets import AXES, distance, fits, turns
from tools.maps.studio.seam import HOME, extension
from tools.twwf.tests import registered


class Pocket(unittest.TestCase):
    def setUp(self):
        self.home = np.ones((377, 306), dtype=bool)
        self.clear = np.ones((385, 312), dtype=bool)

    def test_end_choices(self):
        for axis in AXES:
            choices = turns(self.home, self.clear, (8180, 420), axis)
            self.assertEqual(len(choices), 5)
            self.assertIn(axis, choices)
            self.assertTrue(np.all(list(choices.values())))

    def test_seam_and_midpoint(self):
        def test():
            return fits(self.home, self.clear, (-940, 1220), (980, 1220))

        self.home[174, 159] = False
        self.assertEqual(test(), (True, True, False))
        self.clear[178, 156] = False
        self.assertEqual(test(), (False, False, False))

    def test_clamped_path(self):
        self.assertEqual(distance((1, 2), (0, 0), (2, 0)), 2)
        self.assertEqual(distance((5, 4), (0, 0), (2, 0)), 5)


class Seam(unittest.TestCase):
    def test_strip(self):
        old = np.zeros((377, 306, 3), dtype=np.uint8)
        old[176:196] = HOME
        old[170] = (136, 0, 21)
        new = old.copy()
        new[173:176, 223:266] = HOME
        self.assertEqual(extension(old, new), (129, (223, 173, 265, 175)))
        for y, x, v in [
            (173, 223, 0),
            (174, 250, 0),
            (176, 250, 0),
            (171, 255, HOME),
            (170, 240, HOME),
            (166, 235, HOME),
            (174, 5, HOME),
            (174, 240, (0, 255, 0)),
        ]:
            other = new.copy()
            other[y, x] = v
            with self.assertRaises(ValueError):
                extension(old, other)
        old[171] = new[171] = (136, 0, 21)
        with self.assertRaisesRegex(ValueError, "gap"):
            extension(old, new)

    def test_only_region_payload(self):
        a = b'<Chunk Name="TERRAIN_REGION_BITS_DATA_64_CHUNK" Id="8032016">\n<Raw>0123</Raw></Chunk><flag/>'
        b = a.replace(b"0123", b"4567")
        region_change(a, b)
        for bad in [a, b + b, b[:-2], b.replace(b"4567", b"123"), b.replace(b"flag", b"spawn")]:
            with self.assertRaises(ValueError):
                region_change(a, bad)


load_tests = registered(Pocket, Seam)
