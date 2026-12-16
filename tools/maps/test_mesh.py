import unittest

import numpy as np
from PIL import Image, ImageDraw

from tools.maps.mesh import BOURLON, WAIST, block, bright, project, sites, support
from tools.twwf.tests import registered


class LocalMesh(unittest.TestCase):
    def test_spokes(self):
        xy = (500, 420)
        x, y = map(round, project(*xy))
        im = Image.new("RGB", (1600, 1600), (92, 54, 15))
        draw = ImageDraw.Draw(im)
        strokes = [(40, 0), (-40, 0), (-12, -20), (12, -20), (12, 20), (-12, 20)]
        for dx, dy in strokes:
            self.assertFalse(support(bright(im), xy))
            draw.line((x, y, x + dx, y + dy), (162, 145, 129), width=2)
        mask = bright(im)
        self.assertTrue(support(mask, xy))
        self.assertFalse(support(mask, (980, 420)))
        self.assertFalse(support(np.ones_like(mask), xy))
        self.assertFalse(support(mask, (0, -30000)))

    def test_projection(self):
        for stem in (BOURLON, WAIST, "Bellicourt"):
            for points in [*sites(stem).values(), block()]:
                self.assertTrue(points)
                for x, y in points:
                    self.assertIn((x % 960, y % 1600), {(500, 420), (20, 1220)})


load_tests = registered(LocalMesh)
