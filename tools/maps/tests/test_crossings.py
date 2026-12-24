"""Synthetic strip joins, including the mask-to-serialization handoff."""

import json
import unittest
from types import SimpleNamespace

import numpy as np

from tools.maps.mapformat import crossings, road_strip, scene, ted_container
from tools.maps.tests.test_ted import _micro
from tools.twwf.tests import registered


def _node(index, texture, points):
    mat = [(12, _micro(17, index)), (13, [(14, _micro(22, 0) + _micro(23, texture))])]
    head = _micro(6, len(points)) + _micro(19, "custom preset")
    node = (256, [(257, head), (258, b""), (260, b""), (267, [(0, [(11, mat)])]), (280, b"opaque")])
    return scene._spline(node, points)


def _parent(nodes, rows=100):
    data = ted_container.streams((1, [(257, [(9, nodes)])]))
    return SimpleNamespace(groups=(None, data), shape=(rows, 100))


def _layout(points, name="lane", kind="gravel"):
    return dict(id=name, kind=kind, width_u=240, knots_xy=np.array(points), curve_xy="stale")


def _generated(plan):
    nodes = []
    for road in plan.roads:
        layers = (
            [(road_strip.GRAVEL, 240), (road_strip.RUT, 150)] if road["kind"] == "gravel" else [(road_strip.RUT, 120)]
        )
        for texture, width in layers:
            nodes.append(_node(len(nodes) + 1, texture, [(*p, 0, width) for p in road["knots_xy"]]))
    return nodes


def _flat(x, y):
    return 19


def _plan(nodes, roads, fades=()):
    return crossings.plan(_parent(nodes), roads, shift_rows=50, seam_row=30, copied_is_south=True, fades=fades)


class CrossingTest(unittest.TestCase):
    """Visit both edges with both knot orders; use real TED point and width fields."""

    def test_short_trail(self):
        """An inner stock dead end can reach its own lane but not jump to another."""
        node = _node(1, road_strip.RUT, [(0, 100, 4, 130), (10, 800, 6, 130), (20, 1000, 8, 130)])
        trail = dict(end_xy=[20, -1000], delta_xy=[10, 200], width_u=130, id="lane")
        lane = _layout([(30, -800), (50, -400), (70, 0)], kind="track")

        def match(**extra):
            return crossings.plan(
                _parent([node]), [lane], shift_rows=50, seam_row=30, copied_is_south=True, trails=[trail | extra]
            )

        plan = match(side="start")
        with self.assertRaisesRegex(ValueError, "own trail"):
            match(side="end")
        old, new = map(scene.knots, plan.splines(_generated(plan), _flat))
        self.assertEqual(old[-2], (20, -1000, 8, 130))
        self.assertEqual(old[-1], (30, -800, 19, 130))
        self.assertEqual(old[-1], new[0])
        for bad in (dict(id=""), dict(id="lost"), dict(end_xy=[20, -999]), dict(width_u=120), dict(delta_xy=[11, 200])):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                match(**bad)

    def test_repeated_trail(self):
        track = [(0, 1000, 7, 130), (0, 800, 8, 130), (300, 1600, 2, 130), (700, 1600, 5, 130), (700, -400, 6, 130)]
        trail = dict(end_xy=[0, -1000], delta_xy=[0, 200], width_u=130, id="lane")
        lane = _layout([(0, -800), (0, -400), (0, 0)], kind="track")
        plan = crossings.plan(
            _parent([_node(1, road_strip.RUT, track)]),
            [lane],
            shift_rows=50,
            seam_row=30,
            copied_is_south=True,
            trails=[trail],
        )
        first, second, _ = map(scene.knots, plan.splines(_generated(plan), _flat))
        self.assertEqual(first[0][2], 19)
        self.assertEqual(first[0][1], second[0][1])
        self.assertLess(second[0][2], 7)

    def test_both_directions(self):
        """Verify row edges, variable widths, reversed partners and identical endpoint bytes."""
        for rows, shift, seam in [(745, 480, 239), (838, 560, 247)]:
            for sign in (1, -1):
                with self.subTest(rows=rows, sign=sign):
                    y = sign * (seam * 40 - rows * 20)
                    front = y + sign * shift * 40
                    pts = [
                        (-300, front - sign * 11000, 5, 300),
                        (-100, front - sign * 400, 10, 380),
                        (100, front + sign * 400, 20, 340),
                    ]
                    parent = _parent(
                        [
                            _node(1, road_strip.GRAVEL, pts),
                            _node(2, road_strip.RUT, [(*p[:3], 130) for p in pts[::-1]]),
                        ],
                        rows,
                    )
                    saved = parent.groups
                    road = _layout(
                        [(1700, y + sign * 4000), (500, y + sign * 800), (240, y + sign * 400), (5, y)][::sign]
                    )
                    join = crossings.plan(parent, [road], seam_row=seam, copied_is_south=sign == 1, shift_rows=shift)
                    self.assertEqual(join.looks, [])
                    self.assertEqual(len(join.captured), 1)
                    self.assertNotIn("curve_xy", join.roads[0])
                    self.assertEqual(len(join.sources), 4)
                    self.assertEqual(json.loads(json.dumps(join.sources))[1], dict(parent=1, partner=0))
                    nodes = join.splines(_generated(join), _flat)
                    self.assertEqual(len(set(map(road_strip._identifier, nodes))), 4)
                    old, marks, new, rut = map(scene.knots, nodes)
                    self.assertEqual(old[0][1], -sign * rows * 20)
                    self.assertEqual(old[-1], (0, y, 15, 360))
                    self.assertEqual(new[::sign][-1], old[-1])
                    self.assertEqual(rut[::sign][-1], marks[0])
                    self.assertEqual(new[::sign][0], (1700, y + sign * 4000, 19, 240))
                    self.assertEqual([p[:3] for p in new], [p[:3] for p in rut])
                    self.assertEqual(parent.groups, saved)

    def test_reversed_thirds(self):
        points = [(12, 50, 1, 250), (0, 1000, 3, 300), (100, 1600, 9, 375)]
        nodes = [_node(1, road_strip.GRAVEL, points), _node(2, road_strip.RUT, [(*p[:3], 120) for p in points[::-1]])]
        join = _plan(nodes, [_layout([(34, -800), (80, -600), (90, 500)])])
        self.assertEqual(len(join.captured), 1)
        self.assertEqual(join.sources[1]["partner"], 0)
        gravel, marks, road, rut = map(scene.knots, join.splines(_generated(join), _flat))
        self.assertEqual(gravel[-1], road[0])
        self.assertEqual(marks[0], rut[0])
        self.assertEqual(marks[0][:3], gravel[-1][:3])

    def test_small_cuts_and_fades(self):
        line = [(6500, -7600), (6500, -6880.0001), (6500, -6400)]
        for seq in (line, line[::-1]):
            (run,) = road_strip.sections(seq, (-8000, -6880))
            self.assertEqual(len(run), 2)
            self.assertEqual(sorted(run), [(6500, -7600), (6500, -6880)])
        self.assertFalse(list(road_strip.sections(line[1:], (-8000, -6880))))
        join = _plan([], [_layout([(200, 300), (200, -400), (200, -780)])], {("lane", "end"): (380.000001, 6)})
        for node in join.splines(_generated(join), _flat):
            self.assertEqual([p[1] for p in scene.knots(node)], [300, -400, -780])

    def test_last_station(self):
        points = [(200, 300), (200, 200), (200, 100)]
        fade = {("lane", "end"): (200 + road_strip.MIN_CHORD, 6)}
        join = _plan([], [_layout(points)], fade)
        np.testing.assert_array_equal(join.roads[0]["knots_xy"], points)
        line = [(16760.0, 0), (16760.02, 0)]
        np.testing.assert_allclose(road_strip.supported(line), [line[0], (16760.01, 0), line[1]])

    def test_loose_end(self):
        lane = _node(1, road_strip.RUT, [(0, 500, 0, 120), (0, 900, 0, 120), (0, 1400, 0, 120)])
        cross = _node(2, road_strip.RUT, [(-2000, 500, 0, 120), (0, 500, 0, 120), (2000, 500, 0, 120)])
        exit_lane = _node(3, road_strip.RUT, [(1965, 500, 0, 120), (1800, 900, 0, 120), (1600, 1400, 0, 120)])
        self.assertTrue(any("single end" in s for s in _plan([lane], []).looks))
        for nodes in ([lane, cross], [exit_lane]):
            self.assertFalse(any("single end" in s for s in _plan(nodes, []).looks))

    def test_no_redraw(self):
        """The captured track is authoritative even when the layout moved or invented one."""
        track = [(1, 100, 2, 120), (25, 300, 4, 110), (100, 900, 6, 130)]
        node = _node(9, road_strip.RUT, track)
        roads = [
            _layout([(x, y - 2000) for x, y, *_ in track], kind="track"),
            _layout([(500, -1700), (500, -1000)], "ghost"),
        ]
        join = _plan([node], roads)
        self.assertEqual(join.roads, [])
        self.assertEqual(len(join.looks), 1)
        (kept,) = join.splines([], _flat)
        self.assertEqual(scene.knots(kept), [(x, y - 2000, z, w) for x, y, z, w in track])
        self.assertEqual(scene._child(kept, 280), b"opaque")

    def test_short_track(self):
        """Short approaches must not jump to nominal width in a single interval."""
        nodes = [_node(1, road_strip.RUT, [(100, -40, 1, 150), (100, 1800, 3, 150)])]
        road = _layout([(100, -800), (100, -530), (100, -300)], kind="track")
        join = _plan(nodes, [road])
        old, new = map(scene.knots, join.splines(_generated(join), _flat))
        self.assertEqual(old[-1], new[0])
        self.assertLessEqual(abs(new[1][3] - 150), 150 * scene.MAX_WIDTH_STEP)
        self.assertGreater(new[-1][3], 120)

    def test_surveyed_mouth(self):
        lane = _layout([(400, -800), (400, -520), (420, -250), (450, 90)], kind="track")
        plain = [(0, -100, 2, 130), (0, 1600, 4, 130)]
        twice = [*plain, (700, 1600, 5, 130), (700, -100, 6, 130)]

        def join(points, *matches):
            node = _node(1, road_strip.RUT, points)
            return crossings.plan(
                _parent([node]), [lane], shift_rows=50, seam_row=30, copied_is_south=True, matches=matches
            )

        match = ["lane", "start", 0, None]
        for visit in (match, [*match[:3], [1, [(180, -690)]]]):
            plan = join(plain, visit)
            old, road = map(scene.knots, plan.splines(_generated(plan), _flat))
            self.assertEqual(old[-1], road[0])
            self.assertEqual(road[-1][:2], (450, 90))
            if visit[-1]:
                self.assertEqual(road[1][:2], (180, -690))
            with self.assertRaisesRegex(ValueError, "wrong surveyed mouth"):
                join(twice, visit)
        with self.assertRaisesRegex(ValueError, "duplicate"):
            join(plain, match, match)
        with self.assertRaisesRegex(ValueError, "missing surveyed"):
            join(plain, ["lane", "end", 0, None])
        with self.assertRaisesRegex(ValueError, "leaves new ground"):
            join(plain, [*match[:3], [1, [(180, -900)]]])
        self.assertEqual(lane["knots_xy"][0].tolist(), [400, -800])
        lane = _layout([(400, -800), (420, -200), (530, -900), (940, -200)], kind="track")
        with self.assertRaisesRegex(ValueError, "ambiguous surveyed visit"):
            join(plain, match)

    def test_multiple_visits(self):
        """An exit and return must not draw a bridge along the cut."""
        track = [(0, -400, 2, 120), (0, 1600, 4, 120), (700, 1600, 5, 120), (700, -400, 6, 120)]
        join = _plan([_node(1, road_strip.RUT, track)], [])
        self.assertEqual(len(join.looks), 2)
        a, b = join.splines([], _flat)
        self.assertNotEqual(road_strip._identifier(a), road_strip._identifier(b))
        self.assertEqual([p[0] for p in scene.knots(a)], [0] * 3)
        self.assertEqual([p[0] for p in scene.knots(b)], [700] * 3)

    def test_explicit_fade(self):
        """Keep a missing approach visible unless both layers are explicitly narrowed."""
        road = _layout([(200, 300), (200, -400), (200, -780)])
        self.assertIn("no inherited", _plan([], [road]).looks[0])
        join = _plan([], [road], {("lane", "end"): (510, 6)})
        self.assertFalse(join.looks)
        nodes = _generated(join)
        for n, width in zip(join.splines(nodes, _flat), (240, 150), strict=True):
            pts = scene.knots(n)
            self.assertEqual(pts[-1], (200, -780, 19, 6))
            self.assertIn((200, -270, 19, width), pts)
        with self.assertRaises(ValueError):
            join.splines(nodes[::-1], _flat)
        with self.assertRaises(ValueError):
            _plan([], [road], {("other", "end"): (510, 6)})

    def test_surveyed_branch_first(self):
        road = _node(1, road_strip.GRAVEL, [(100, -40, 1, 300), (100, 1800, 3, 300)])
        main = _layout([(100, -800), (150, -500), (350, 100)])
        branch = _layout([(100, -800), (-60, -500), (-230, 100)], "branch")
        reference = _plan([road], [main]).roads[0]["knots_xy"]
        joined = crossings.plan(
            _parent([road]),
            [branch, main],
            shift_rows=50,
            seam_row=30,
            copied_is_south=True,
            matches=[["branch", "start", 0, [1, [(-10, -660)]]]],
        )
        np.testing.assert_array_equal(joined.roads[1]["knots_xy"], reference)

    def test_fork(self):
        """Both arms reach the same parent, but the fork still needs human review."""
        nodes = [_node(1, road_strip.GRAVEL, [(100, -40, 1, 300), (100, 1800, 3, 300)])]
        roads = [
            _layout([(100, -800), (100, -500), (100, 100)]),
            _layout([(100, -800), (250, -500), (600, 100)], "branch"),
        ]
        join = _plan(nodes, roads)
        self.assertIn("fork", join.looks[0])
        self.assertFalse(np.array_equal(join.roads[0]["knots_xy"][1], join.roads[1]["knots_xy"][1]))
        with self.assertRaises(ValueError):
            _plan(nodes, roads, {("lane", "start"): (510, 6)})


load_tests = registered(CrossingTest)
