"""Regressions for the captured road mouths, true kinks and line-end shortcuts."""

import unittest
from io import BytesIO

import numpy as np
from PIL import Image

from tools.maps.mapformat import bends, scene, transition

from .test_scene import _road


def _flat(x, y):
    return 0.0


class RoadTest(unittest.TestCase):
    def test_match(self):
        road = _road("Gravel", 0, 900)
        join = scene.Join(-100, -40, 100, 900, 40)
        tip = (0, -40, 0, 32)
        self.assertEqual(scene._continuation(road, join, tip, _flat, road)[0], tip)
        with self.assertRaisesRegex(ValueError, "texture"):
            scene._continuation(road, join, tip, _flat, _road("Mud", -30, 0))
        with self.assertRaisesRegex(ValueError, "width step"):
            scene._continuation(road, join, (0, -40, 0, 40), _flat, road)

    def test_track(self):
        join = scene.Join(-200, 0, 100, 2100, 40)
        marks = [(135, 0, 0, 150), (115, -50, 0, 150)]
        road = [(240, -100, 0, 400), (40, 100, 0, 400), (40, 2100, 0, 360)]
        extended = scene._extend(marks, road, join, _flat)
        self.assertEqual(extended, [(35, 1600, 0, 150), (35, 100, 0, 150), *marks])
        with self.assertRaisesRegex(ValueError, "short track"):
            scene._extend(marks, road[:-1], join, _flat)

    def test_free_and_joined(self):
        lines = [[(0, 0), (2, 3)], [(8, 0), (6, 4)]]
        with self.assertRaisesRegex(ValueError, "common road cut"):
            bends.audit(lines, [])
        lines[0].insert(1, (8, 0))
        with self.assertRaisesRegex(ValueError, "unreviewed bend"):
            bends.audit(lines, [])
        self.assertEqual(bends.audit(lines, [0]), [(0, 8, 0, 153, "real")])
        lines = [[(0, 0, 0, 360), (0, 600, 0, 360)], [(600, 600, 0, 120), (0, 600, 0, 120)]]
        bends._ease(lines, [[0, 1]], _flat)
        self.assertEqual(lines[0][-1][:3], lines[1][-1][:3])
        self.assertFalse(bends.audit(lines, []))

    def test_fade(self):
        run = bends._tail([(0, -990)], (0, 10, 0, 120), 1, _flat)
        self.assertEqual([k[-1] for k in run], [120, 90, 60, 30, 6])
        self.assertEqual(run[-1][:2], (0, -990))
        with self.assertRaisesRegex(ValueError, "short road fade"):
            bends._tail([(0, 12)], (0, 10, 0, 120), 0, _flat)

    def test_before_war(self):
        points = [[(u, 0, 0, 120) for u in range(7)] for _ in range(3)]
        entry = [2, 1, -1, [[12, 34], [56, 78]]]
        self.assertEqual(bends._redraw(points, {"omit": [1], "redraw": [entry]}, _flat), [0, 2])
        self.assertEqual(points[2], [(0, 0, 0, 120), (12, 34, 0, 120), (56, 78, 0, 120)])
        with self.assertRaisesRegex(ValueError, "exclusions"):
            bends._redraw(points, {"omit": [1, 1], "redraw": []}, _flat)

    def test_projection(self):
        profile = {
            "extent": [0, 0, 6, 6],
            "centre": [3, 3],
            "metres": 1,
            "bearing": 0,
            "datum": 1,
            "units": 1,
            "floor": 0,
        }
        f = BytesIO()
        Image.fromarray(np.arange(1, 50, dtype="f4").reshape(7, 7)).save(f, format="TIFF")
        self.assertEqual(
            transition._sample(f.getvalue(), profile, (3, 3)).tolist(), [[30, 31, 32], [23, 24, 25], [16, 17, 18]]
        )
        edge = np.array([5, 3, 4, 1, 7])
        centre = transition._offset(edge, 6)
        self.assertEqual(centre.shape, (5, 5))
        z = np.pad(np.vstack([edge, centre, 0 * edge]), [(0, 0), (1, 1)], mode="edge")
        np.testing.assert_allclose(4 * centre, z[1:-1, :-2] + z[1:-1, 2:] + z[:-2, 1:-1] + z[2:, 1:-1])
