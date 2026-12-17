"""Offline regressions; nothing from the game, an existing bundle or the network."""

import unittest
from unittest.mock import patch

import numpy as np

from tools.maps.topology import analyse, projection, validate
from tools.maps.woodland.access import decision, graph, overlap, stress, touches
from tools.maps.woodland.build import output
from tools.maps.woodland.terrain import INNER, D, decode, encode, guide, inside, pixel, surface, verify, world
from tools.twwf.tests import registered

DOUBLE_SEPARATOR_COUNT = 2


class Terrain(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.original = surface()
        cls.z = decode(encode(cls.original))

    def test_axes(self):
        self.assertEqual(pixel(0, 0), (341, 419))
        self.assertEqual(world(100, 100), (-9640, 12760))
        self.assertLess(np.abs(self.z - self.original).max(), 2.177)
        self.assertGreater(verify(self.z)["min"], 0)
        for bad in (self.z[::-1], self.z[:, ::-1], self.z.T, self.z - 100):
            with self.assertRaises(ValueError):
                verify(bad)

    def test_overflow_and_spike(self):
        with self.assertRaises(ValueError):
            encode(self.original + 800)
        bad = self.z.copy()
        bad[130, 130] += 15
        with self.assertRaises(ValueError):
            verify(bad)

    def test_margins(self):
        for flag in ([0, 0], [0, 16000], [11920, 7200]):
            with patch.dict(D, exits=[["A", flag, [-10800, -7200]]]), self.assertRaises(ValueError):
                verify(self.z)

    def test_guides(self):
        for sites in D["layouts"].values():
            img = guide(sites)
            self.assertEqual(img.size, (683, 838))
            self.assertEqual(img.getpixel((68, 57)), (36, 40, 51))
            for key, pt in sites.items():
                x, y = pixel(*pt)
                color = (19, 93, 129) if key in "AB" else (142, 61, 89)
                self.assertEqual(img.getpixel((x + 7, y)), color)

    def test_no_escape(self):
        for name in ("", "..", "../work", "/tmp", "x/y", "a.b"):
            with self.assertRaises(ValueError):
                output(name)

    def test_segment_intersection(self):
        rect = [0, 0, 20, 10]
        self.assertTrue(touches((-1, 5), (30, 5), rect))
        self.assertTrue(touches((40, 30), (20, 10), rect))
        self.assertFalse(touches((20, 20), (20, 11), rect))
        self.assertTrue(touches((20, 20), (20, 11), rect, 1))
        self.assertFalse(touches((-3, 1), (1, -3), rect))

    def test_graph(self):
        for name, sites in D["layouts"].items():
            for fine in (False, True):
                g = graph(name, self.z, fine)
                nodes, xy, starts, goals, _, _ = validate(g)
                self.assertTrue(all(inside(p, INNER) for p in xy.values()))
                self.assertEqual({k: list(xy[v]) for k, v in goals.items()}, sites)
                self.assertEqual([len(v) for v in starts.values()], [5, 5])
                self.assertTrue(all(set(n) <= {"id", "x", "y", "height", "objective", "spawn"} for n in nodes.values()))
                r = analyse(g)
                self.assertEqual(r["gate"]["status"], "incomplete")
                self.assertFalse(r["choke_node_uses"])
                self.assertGreater(r["movement_symmetry"], 0.9)
                with self.assertRaises(ValueError):
                    projection(r)
                for pair in r["objectives"].values():
                    for route in pair.values():
                        self.assertEqual(route["choice"], "viable_bypass")
                        self.assertIsNone(route["profile_preference"])
                        self.assertFalse(set(route["path"][1:-1]) & set(route["bypass"]["path"]))
                        self.assertEqual(len(route["spawn_costs"]), 5)

    def test_joint_boxes(self):
        for name in D["layouts"]:
            rows = stress(graph(name, self.z))
            self.assertEqual(len(rows), 19)
            for key, result in rows.items():
                for side, other in [("allied", "XY"), ("central", "AB")]:
                    missing = {k for k, cost in result[side].items() if cost is None}
                    self.assertEqual(missing, set(other) if key.count("+") == DOUBLE_SEPARATOR_COUNT else set())
            self.assertGreater(rows["wood/800"]["removed_edges"], rows["wood/0"]["removed_edges"])

    def test_relay(self):
        # Hold the named home and away claims fixed while changing position.
        for name, seat, h, x in [
            ("waist", "allied", "A", "X"),
            ("waist", "central", "Y", "B"),
            ("fork", "allied", "B", "X"),
            ("fork", "central", "X", "B"),
        ]:
            rows = decision(graph(name, self.z))[seat]
            self.assertEqual({r["away"][x] < r["home"][h] for r in rows}, {True, False})
            # But access to *some* home is always shorter than to either away.
            self.assertTrue(all(min(r["home"].values()) < min(r["away"].values()) for r in rows))

    def test_overlap(self):
        g = graph("fork", self.z, True)
        rows = overlap(g, analyse(g))
        b = next(r for r in rows if r["seat"] == "allied" and r["goal"] == "B")
        # Independent full-canvas evaluation, before cropping to segment bounds.
        self.assertEqual((b["common"], b["union"]), (145, 834))


load_tests = registered(Terrain)
