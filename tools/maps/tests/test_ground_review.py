"""Visual exceptions survive the stock-calibrated numerical gate."""

import unittest
from types import SimpleNamespace
from unittest.mock import Mock, patch

import numpy as np

from tools.maps.mapformat import ground_review as gate
from tools.twwf.tests import registered


def _path(x, y, end, width=320):
    return [(x, y, 0, width), (x, end, 0, width)]


class ReviewTest(unittest.TestCase):
    def test_road_exit(self):
        paths = [_path(-13640, 3150, 19000), _path(-13640, 4700, 19000)]
        result = gate.roads(paths, (838, 683), 31, -6880)
        self.assertEqual(result["ends"], [(0, -13640, 3150), (1, -13640, 4700)])
        self.assertFalse(result["cuts"])
        paths = [_path(0, 3150, 19000), _path(5, 4700, 19000)]
        self.assertTrue(gate.roads(paths, (838, 683), 31, -6880)["cuts"])

    def test_mouth(self):
        paths = [_path(10, -20000, -5360), _path(30, -5280, 20000, 360), _path(1300, -5280, 20000)]
        result = gate.roads(paths, (745, 683), 26, -5340)
        self.assertEqual(result["widths"], [((0, 10, 320), (1, 30, 360))])
        self.assertEqual(result["unpaired"], [(2, 1300, 320)])
        paths.append([(-600, 3000, 0, 200), (-600, 3500, 0, 200), (0, 3500, 0, 200)])
        self.assertEqual(gate.roads(paths, (745, 683), 26, None)["turns"], [(3, 90, -600, 3500)])

    def test_ridge(self):
        flat = np.zeros((838, 180))
        self.assertFalse(any(r["failed"] for r in gate._ridges(flat, 31, -6880)))
        flat[264:310, 80:100] = 30
        ridges = list(gate._ridges(flat, 31, -6880))
        self.assertEqual([r["start"] for r in ridges if r["failed"]], [-6000])

    def test_south(self):
        z = np.zeros((745, 180))
        field = SimpleNamespace(shape=z.shape, heights={gate.ted.BASE: z})
        paths = [_path(0, -2550, -19000), _path(5, -3950, -19000)]
        with (
            patch.object(gate.scene, "_paths", return_value=(None, paths)),
            patch.object(gate.scene, "knots", side_effect=lambda path: path),
        ):
            result = gate.review(field, 26, 239, "south")
        self.assertTrue(result["failed"])
        self.assertTrue(result["look"])
        self.assertEqual(result["cuts"], [[(0, 0, -2550), (1, 5, -3950)]])

    def test_playable(self):
        def probe(z, row):
            self.assertEqual(join.RIM, 26)
            return row

        z = np.zeros((745, 683))
        join = SimpleNamespace(RIM=31, evaluate_metrics=lambda n: n, measure_join_and_rims=Mock(side_effect=probe))
        terrain = SimpleNamespace(measure_window=lambda a: a.shape, evaluate_metrics=tuple)
        self.assertEqual(
            gate._windows(z, 26, 239, (terrain, join)), {"whole": (693, 631), "new": (480, 631), "join": 239}
        )
        self.assertEqual(join.RIM, 31)
        join.measure_join_and_rims.side_effect = ValueError("join")
        with self.assertRaisesRegex(ValueError, "join"):
            gate._windows(z, 26, 239, (terrain, join))
        self.assertEqual(join.RIM, 31)
        self.assertEqual(gate._windows(z, 26, 0, (terrain, join)), {"whole": (693, 631)})


load_tests = registered(ReviewTest)
