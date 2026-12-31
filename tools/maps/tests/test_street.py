"""Roadside direction, access and lanes without game data or a renderer."""

import unittest
from types import SimpleNamespace
from unittest.mock import Mock

import numpy as np

from tools.maps.mapformat import cpd, defence, frontage, street
from tools.twwf.tests import registered


class StreetTest(unittest.TestCase):
    def test_only_the_capture_cell(self):
        spec = SimpleNamespace(
            entrances_south=[],
            entrances_north=[],
            flags_south=[],
            hqs={},
            flags_north=[SimpleNamespace(xy=(0, 0))],
            front_lines=[(0, -1000, 1000)],
        )
        x = np.array([-60, -20, 20, 60, 300])
        np.testing.assert_array_equal(frontage.protected(spec, x, 20), [0, 0, 1, 0, 0])
        self.assertFalse(frontage.protected(spec, x, -20).any())

    def test_nearby_arms_not_end_extrapolations(self):
        lane = np.array([[0, y] for y in range(-1200, 601, 20)])
        road = np.array([[x, 0] for x in range(-1300, 1400, 20)])
        self.assertEqual(list(street.follow([road, lane], [0, -1800], 1100)), [])
        np.testing.assert_array_equal(
            list(street.follow([road, lane], [0, 300], 1100)), [(0, 0), (1100, 0), (-1100, 0), (0, -1100)]
        )
        np.testing.assert_array_equal(list(street.follow([lane], [50, 80], 1100)), [(0, -1020)])
        self.assertEqual(list(street.follow([lane, np.add(lane, [100, 0])], [0, 0], 1100)), [])

    def test_period_roads_only(self):
        roads = street.Survey.__new__(street.Survey)
        road = np.array([[x, 0] for x in range(-1200, 1201, 20)])
        roads.lines = {"A": [np.add(road, [3000, 0]), road], "B": [road[:, ::-1]]}
        roads.spacing = [1100]
        for names in ([], ["A", "A"], ["X"], ["A", "B", "C"], "A"):
            with self.subTest(names=names), self.assertRaises(ValueError):
                roads.arms(dict(roads=names, xy=[0, 0]))
        np.testing.assert_array_equal(roads.arms(dict(roads=["A"], xy=[0, 0])), [[1100, 0], [-1100, 0]])
        roads.spacing = []
        self.assertEqual(roads.arms(dict(roads=["A"], xy=[0, 0])), [])

    def test_compare_streets(self):
        line = np.array([[0, -40], [0, 0], [0, 40]])
        before = street.Roadside([("lane", 80, line)]).nearest((260, 0))
        # Same verge and building orientation on wider paving with knots in reverse order.
        new = street.Roadside([("road", 160, line[::-1])])
        self.assertEqual(street._difference(before, new.nearest((300, 0)), 100), 0)
        self.assertGreater(street._difference(before, new.nearest((-300, 0)), 100), 400)
        self.assertGreater(street._difference(before, new.nearest((420, 0)), 100), 100)
        across = street.Roadside([("end", 160, line[:, ::-1])]).nearest((340, 0))
        self.assertGreater(street._difference(before, across, 100), 100)

    def test_access_on_both_sides(self):
        shape = (81, 81)
        engine = Mock()
        engine.compute_territory_masks.return_value = (np.ones(shape, bool), None, None)
        # This fixture tests directions on an open field. Simulate one connected component.
        engine.nd.label.side_effect = lambda a: (a.astype(int), 1)
        engine.nd.minimum_filter.side_effect = lambda a, size, mode: street.approach._clear(a, size // 2)
        spec = SimpleNamespace(
            hqs={},
            flags_south=[SimpleNamespace(xy=(0, -1200))],
            flags_north=[],
            entrances_south=[],
            entrances_north=[SimpleNamespace(xy=(0, 1200))],
        )
        render = SimpleNamespace(spec=spec, engine=engine, movement=np.zeros(shape), reserve=np.zeros(shape, bool))
        routes = street.Routes(render)
        barrier = np.zeros(shape, bool)
        self.assertTrue(routes.permits(barrier))
        for index in [(10, 42), (70, 40), (17, slice(None, 41)), (17, slice(40, None))]:
            with self.subTest(index=index):
                barrier[index] = True
                self.assertFalse(routes.permits(barrier))
                barrier[index] = False
        barrier[23:26, 60:] = True
        self.assertTrue(routes.permits(barrier))

    def test_side_lane_runs_from_edge_to_field(self):
        spec = SimpleNamespace(entrances_south=[], entrances_north=[])
        play = np.zeros((25, 27), bool)
        play[2:-2, 2:-2] = True
        ring = play.copy()
        ring[6:-6, 6:-6] = False
        for edge, dx, dy in (("north", 0, 1), ("south", 0, -1), ("east", 1, 0), ("west", -1, 0)):
            with self.subTest(edge=edge):
                gate = SimpleNamespace(xy=(dx * 9 * 40, dy * 8 * 40), edge=edge)
                spec.entrances_north = [gate]
                lane = street.arrivals(spec, play, ring)
                self.assertEqual(int(lane.sum()), 5)
                for n in range(5):
                    self.assertTrue(lane[12 + dy * (10 - n), 13 + dx * (11 - n)])
                with self.assertRaisesRegex(ValueError, "arrival does not reach"):
                    street.arrivals(spec, play, play)
                with self.assertRaisesRegex(ValueError, "unreserved gate"):
                    street.arrivals(spec, play, ~play)

    def test_signed_lane_keeps_world_phase_and_rejects_bad_layers(self):
        shape = (25, 27)
        play = np.zeros(shape, bool)
        play[2:-2, 2:-2] = True
        ring = play.copy()
        ring[6:-6, 6:-6] = False
        shared = SimpleNamespace(doc={"bounds": [(-460, -420), (460, 420)]}, cells=play.astype(int))
        for dx, dy in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            with self.subTest(direction=(dx, dy)):
                x, y = 7 - dx * 360, 3 - dy * 320
                data = np.zeros((*shape[::-1], 9), dtype="u1")
                data[:, :, cpd.RESERVE_LANE] = ring.T * cpd.RESERVE
                plane = SimpleNamespace(primary=data, movement=data[:, :, 1], elevations=play.astype(float))
                args = shared, plane, (x, y), (dx, dy, 1), 0
                expected = [((x + k * dx * 40, y + k * dy * 40), defence.BANK) for k in range(3)]
                self.assertEqual(list(defence._lane(*args)), expected)
                i, j = 13 - dx * 7, 12 - dy * 6
                for mask, key, value in (
                    (shared.cells, (j, i), 0),
                    (plane.elevations, (j, i), 0),
                    (plane.movement, (i, j), 1),
                    (data, (i, j, 3), 1),
                    (data, (i, j, cpd.RESERVE_LANE), 1),
                    (data, (13 - dx * 11, 12 - dy * 10, cpd.RESERVE_LANE), 0),
                ):
                    old = mask[key]
                    mask[key] = value
                    with self.assertRaises(ValueError):
                        list(defence._lane(*args))
                    mask[key] = old

    def test_connected_capture(self):
        nd = Mock()
        sites = [(1, 3), (4, 4), (2, 2)]
        labels = np.ones((5, 6), int)
        nd.label.return_value = labels, 1
        self.assertTrue(street.linked(nd, labels, sites))
        for other in (0, 2):
            labels[2, 2] = other
            self.assertFalse(street.linked(nd, labels, sites))
        labels[:] = 0
        self.assertFalse(street.linked(nd, labels, sites))


load_tests = registered(StreetTest)
