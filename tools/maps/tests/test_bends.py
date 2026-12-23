"""Regressions for the captured road mouths, true kinks and line-end shortcuts."""

import json
import unittest
from io import BytesIO

import numpy as np
from PIL import Image

from tools.maps.mapformat import bends, scene, transition
from tools.twwf.tests import registered

from .test_scene import RECIPE, _field, _road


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

        with self.assertRaisesRegex(ValueError, "short track"):
            scene._extend(marks, [(240, -100, 0, 400), (240, -50, 0, 400)], join, _flat)

    def test_finish(self):
        raw = json.dumps(
            {
                "features": [
                    dict(category="road", geom="line", osm_id=7, world_xy=[[1, 1], [101, 1], [101, 101], [101, 201]])
                ]
            }
        )
        spec = dict(
            offset=0,
            trace=[[1, 0, 2, 7, 0, 2]],
            extend=[[1, 1, 7, 3, 3, False]],
            ease=[],
            real=[1],
            omit=[0],
            redraw=[],
        )

        def lines():
            return [[], [(1, 1, 0, 20), (60, 60, 0, 20), (101, 101, 0, 20)], [(200, 250, 0, 20), (300, 350, 0, 20)]]

        with self.assertRaisesRegex(ValueError, "lost or ambiguous"):
            bends.finish(lines(), spec, raw, _flat, mouths=[(60, 60)])
        paths = lines()
        self.assertEqual(bends.finish(paths, spec, raw, _flat, mouths=[(1, 1)]), [1, 2])
        self.assertEqual([p[:2] for p in paths[1]], [(1, 1), (101, 1), (101, 101), (101, 201)])
        changed = lines()
        tip = [200, 250, 1]
        recipe = dict(spec, redraw=[[2, 0, 0, [tip]]])
        bends.finish(changed, recipe, raw, _flat)
        self.assertEqual([p[3] for p in changed[2]], [1, 20])
        for tip[2] in (0, 21):
            with self.assertRaisesRegex(ValueError, "expected number"):
                bends.finish(lines(), recipe, raw, _flat)
        for ids, label in (([2], "unreviewed"), ([0], "unknown")):
            with self.assertRaisesRegex(ValueError, label):
                bends.finish(lines(), spec | {"real": ids}, raw, _flat)

    def test_free_and_joined(self):
        lines = [[(0, 0), (2, 3)], [(8, 0), (6, 4)]]
        with self.assertRaisesRegex(ValueError, "common road cut"):
            bends.audit(lines, [])
        mouth = (0, 0, 0, 320)
        self.assertFalse(bends.audit(lines, [], mouths=[mouth]))
        with self.assertRaisesRegex(ValueError, "ambiguous continuation"):
            bends.audit(lines, [], mouths=[mouth, mouth])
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

    def test_survey(self):
        old = _field([_road("lane", 0, 240)], [], 0)
        base = _field([_road("lane", -40, 120, 10)], [], 24)
        source = BytesIO()
        Image.fromarray(np.full((19, 19), 5, dtype="f4")).save(source, format="TIFF")
        profile = dict(extent=[0, 0, 18, 18], centre=[9, 9], metres=1, bearing=0, datum=4, units=1, floor=0)
        survey = profile, source.getvalue(), b'{"features":[]}'
        routes = dict(offset=0, trace=[], extend=[], ease=[], real=[], omit=[], redraw=[])
        spec = RECIPE | {"tracks": [], "roads": [[0, 0]]}
        with self.assertRaisesRegex(ValueError, "survey road plan"):
            scene.advance(old, base, spec, survey)
        out = scene.Terrain(scene.advance(old, base, spec | {"routes": routes}, survey))
        self.assertEqual(out.names["paths"], ["lane", "lane"])
        np.testing.assert_array_equal(out.heights[36][1:4], old.heights[36][8:11])
        np.testing.assert_array_equal(out.heights[36][9:], base.heights[36][9:])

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


load_tests = registered(RoadTest)
