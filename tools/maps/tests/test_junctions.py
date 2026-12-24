"""Only a named and reachable road may close a gap in the paper survey."""

import unittest
from graphlib import CycleError

import numpy as np

from tools.maps.mapformat import junctions
from tools.twwf.tests import registered


def _line(name, points):
    xy = np.asarray(points, dtype=float)
    return {"id": name, "knots_xy": xy, "curve_xy": xy.copy()}


class JunctionTest(unittest.TestCase):
    def test_trim_and_extend(self):
        layout = {"roads": [{"id": "A", "pts_xy": [[-3, 0], [-1, 0], [2, 0], [3, 0]]}]}
        arm = dict(id="B", name="Ride", kind="track", width=120, points=[[0, 4], [0, 2], [0, 1]])
        data = dict(add=[arm], trim=[["A", "end", 2, [1, 0]]], meet=[["B", "end", "A"]])
        self.assertEqual(junctions.apply(layout, data), data["meet"])
        self.assertEqual(layout["roads"][0]["pts_xy"], [[-3, 0], [-1, 0], [1, 0]])
        self.assertEqual(layout["roads"][1]["surface"], "track")
        with self.assertRaisesRegex(ValueError, "duplicate"):
            junctions.apply(layout, data)

    def test_finish_turn_before_crossing_captured_chord(self):
        for sign in (1, -1):
            old = [(30, sign * y) for y in (390, 290, 140, -25)]
            a = _line("A", old)
            b = _line("B", [(-400, sign * 425), (400, sign * 425)])
            junctions.connect([a, b], [("A", "start", "B")], (0, sign), np.copy)
            np.testing.assert_array_equal(a["knots_xy"][0], [30, sign * 425])
            np.testing.assert_array_equal(a["knots_xy"][-2:], old[-2:])
            self.assertGreater(sign * a["knots_xy"][1, 1], 290)
            same = _line("A", [old[0], old[0], old[-1]])
            with self.assertRaisesRegex(ValueError, "before captured chord"):
                junctions.connect([same, b], [("A", "start", "B")], (0, sign), np.copy)

    def test_trunk_first(self):
        a = _line("A", [(80, 0), (80, 500), (80, 1000)])
        b = _line("B", [(0, -500), (0, -250), (0, 200)])
        c = _line("C", [(-1000, 100), (0, 100), (1000, 100)])
        junctions.connect([a, b, c], [("A", "start", "B"), ("B", "end", "C")], None, np.copy)
        for line in [a, b]:
            np.testing.assert_array_equal(line["knots_xy"], line["curve_xy"])
        np.testing.assert_array_equal(a["knots_xy"][[0, -1]], [[0, 0], [80, 1000]])
        np.testing.assert_array_equal(b["knots_xy"][[0, -1]], [[0, -500], [0, 100]])

    def test_decline_bad_links(self):
        a = _line("A", [(-50, 0), (0, 200), (10, 800)])
        b = _line("B", [(-500, 100), (0, 100), (500, 100)])
        c = [("A", "start", "B")]
        with self.assertRaisesRegex(ValueError, "captured"):
            junctions.connect([a, b], c, (50, 1), np.copy)
        with self.assertRaisesRegex(ValueError, "distant"):
            junctions.connect([a, b], [("A", "end", "B")], None, np.copy)
        with self.assertRaises(CycleError):
            junctions.connect([a, b], [*c, ("B", "end", "A")], None, np.copy)


load_tests = registered(JunctionTest)
