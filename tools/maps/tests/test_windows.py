"""Offline geometry only: no claim of an in-game dig or a surviving work."""

import unittest
from itertools import combinations
from math import dist

from tools.maps import skirmish
from tools.maps.fields import deploy
from tools.maps.thionville import plan
from tools.maps.topology import LIMITS
from tools.maps.woodland.terrain import MIN_SPACING
from tools.twwf.tests import registered


def area(box):
    left, bottom, right, top = box
    return (right - left) * (top - bottom)


class Front(unittest.TestCase):
    def test_equal_visits(self):
        first, second = plan.windows()
        self.assertEqual(first["bounds"], ((-12440, -3200), (12440, 14400)))
        self.assertEqual(second["bounds"], ((-12440, -14400), (12440, 3200)))
        keys = (
            set(skirmish.STARTS)
            | {name + "_000" for name in skirmish.CLAIMS}
            | {f"{skirmish.MAGNET}_{i:03}" for i in range(10)}
        )
        self.assertEqual(first["anchors"].keys(), keys)
        self.assertEqual({name: (x, y - 11200) for name, (x, y) in first["anchors"].items()}, second["anchors"])
        self.assertEqual(first["witness"], (2420, -1180))
        self.assertEqual(first["witness"], second["witness"])
        self.assertLess(abs(first["witness"][1]), 2160)
        first["anchors"].clear()
        self.assertEqual(plan.windows()[0]["anchors"].keys(), keys)

    def test_entire_end_changes_hands(self):
        for window, south in zip(plan.windows(), (-3200, -14400), strict=True):
            boxes = window["zones"]
            self.assertEqual(set(boxes), skirmish.REGIONS)
            for a, b in combinations(boxes.values(), 2):
                self.assertTrue(a[0] >= b[2] or b[0] >= a[2] or a[1] >= b[3] or b[1] >= a[3])
            for side, bottom in [("Allied", south), ("German", south + 11200)]:
                end = [box for name, box in boxes.items() if side in name]
                self.assertEqual(sum(map(area, end)), 24880 * 6400)
                for left, b, right, t in end:
                    self.assertTrue(-plan.X <= left < right <= plan.X and bottom <= b < t <= bottom + 6400)

    def test_witness_changes_hands(self):
        for window, sector in zip(plan.windows(), ("Allied_Home", "German_02"), strict=True):
            box = window["zones"]["Capturable_Region_" + sector]
            for point in (window["witness"], *plan._span(window["witness"])):
                self.assertGreater(plan._margin(box, point), 0)

    def test_survey_buffers(self):
        self.assertEqual(
            (plan.EDGE, plan.COMMAND, plan.FLAG, plan.ARRIVAL, plan.SPACING),
            (deploy.EDGE_MARGIN, deploy.COMMAND_MARGIN, deploy.FLAG_MARGIN, deploy.EXIT_MARGIN, MIN_SPACING),
        )
        for window in plan.windows():
            points = window["anchors"]
            for index, role in enumerate("SSSNNNABXY"):
                x, y = points[f"{skirmish.MAGNET}_{index:03}"]
                box = window["zones"][plan.REGION[role]]
                self.assertEqual(plan._margin(box, (x, y)), 520)
                self.assertGreaterEqual(plan._margin(box, (x + 75, y + 75)), 445)

    def test_lateral_and_rear_choice(self):
        for window in plan.windows():
            exits = plan._survey(window)
            for i, (name, role) in enumerate(skirmish.CLAIMS.items()):
                claim = window["anchors"][name + "_000"]
                side = dist(exits[6 + i], claim)
                rear = dist(exits[(0, 2, 3, 5)[i]], claim)
                with self.subTest(role=role):
                    # Bound both straight approaches by one box; unrelated
                    # controls and the whole witness must stay outside it.
                    approach = (exits[6 + i], exits[(0, 2, 3, 5)[i]], claim)
                    self.assertGreater(plan._gap(approach, plan._span(window["witness"])), plan.ARRIVAL)
                    for other, kind in plan.NAMES.items():
                        if role != kind:
                            point = window["anchors"][other]
                            obstacle = plan._span(point) if kind in "SN" else (point,)
                            self.assertGreater(plan._gap(approach, obstacle), plan.ARRIVAL)
                    self.assertLess(side, rear)
                    self.assertLess(rear / side, LIMITS["bypass_multiple"])

    def test_shared_work_options(self):
        # Independent geometry fixtures only. (-1900, 1220) matches a template,
        # so it cannot serve as evidence of a surviving work.
        for window in plan.windows():
            for point in [(1460, -1180), (-1900, 1220)]:
                plan._survey({**window, "witness": point})
        # Shift only the central return magnet onto the western fixture.
        first, second = plan.windows()
        first["witness"] = second["witness"] = (-1900, 1220)
        second["anchors"][skirmish.MAGNET + "_004"] = (-1900, 2680)
        plan._survey(first)
        with self.assertRaisesRegex(ValueError, "work blocks exit"):
            plan._survey(second)

    def test_refuse_conflicts(self):
        window = plan.windows()[0]
        for point, reason in [
            ((-1901, 1220), "off lattice"),
            ((2420, 10020), "wrong witness owner"),
            ((2420, -2780), "reserve conflict"),
            ((-3820, 1220), "work near S"),
            ((-7660, 1220), "work near A"),
            ((-940, 1220), "sector edge"),
        ]:
            with self.subTest(point=point), self.assertRaisesRegex(ValueError, reason):
                plan._survey({**window, "witness": point})
        for name, point, reason in [
            (skirmish.MAGNET + "_000", (-10240, -2180), "reserve band"),
            (skirmish.MAGNET + "_001", (-9000, -2680), "crowded exits"),
            (skirmish.MARKER + "_000", (-5260, -1180), "control spacing"),
        ]:
            anchors = {**window["anchors"], name: point}
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, reason):
                plan._survey({**window, "anchors": anchors})

    def test_refuse_other_visits(self):
        with self.assertRaisesRegex(ValueError, "unknown visit offset"):
            plan._survey(plan._window(plan.STEP))
        with self.assertRaisesRegex(ValueError, "wrong visit size"):
            plan._survey({**plan.windows()[0], "bounds": ((-12440, -3200), (12440, 14440))})


load_tests = registered(Front)
