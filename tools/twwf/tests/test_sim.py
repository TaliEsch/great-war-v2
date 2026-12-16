"""Exercise the scoring API without a particular field, compiler or private files."""

import unittest
from typing import ClassVar

from tools.twwf.sim import Scenario, probe, sweep
from tools.twwf.tests import registered


class Routes:
    blocked: ClassVar[list] = []
    xy: ClassVar[dict] = {"oak": (0, 0), "ash": (2, 0), "fir": (1, 2), "pine": (3, 2)}

    def solve(self, goal, radius, ids, closed=None):
        if closed is not None:
            return {}
        return {key: (1000 + x * 500, [(x, y), (4, 1)]) for key in ids for x, y in [self.xy[key]]}


class Comparison(unittest.TestCase):
    def test_other_seats(self):
        case = Scenario(
            {"red": "LM", "blue": "PQ"},
            {"oak": "red", "ash": "red", "fir": "blue"},
            {"oak": "M"},
            {"pine": "blue"},
            lambda path, goal: goal,
        )
        score = probe(Routes(), case, 2200)
        self.assertEqual(score["opening"]["M"], [1000, 1500])
        self.assertEqual(score["lost"]["M"]["race"], [2000, 1000])
        self.assertEqual(score["response"]["blue"][7000], {"pine-P": "both", "pine-Q": "both"})
        self.assertEqual(set(score["shared"]), {"PL", "PM", "QL", "QM"})
        with self.assertRaises(ValueError):
            Scenario(case.seats, case.exits, {"oak": "Q"}, case.reserves, case.closure)

    def test_terminal_origin(self):
        case = Scenario({"red": "LM", "blue": "PQ"}, {"oak": "red", "ash": "blue"}, {}, {}, lambda path, goal: goal)

        class Terminal(Routes):
            def solve(self, goal, radius, ids, closed=None):
                return {key: (int(closed is not None and self.detour), [self.xy[key]]) for key in ids}

        model = Terminal()
        model.detour = False
        result = probe(model, case, 2200)
        self.assertEqual(result["role"]["L"], [1.0, 1.0])
        self.assertEqual(result["attacks"]["Q"]["bypass"]["multiple"], 1.0)
        model.detour = True
        with self.assertRaisesRegex(ValueError, "undefined bypass"):
            probe(model, case, 2200)

    def test_crossing(self):
        path = [(0, 0), (0, 4)]
        options = dict(size=(7, 5), pixel=lambda p: p, band=(1, 2), radius=1, clear=1)
        with self.assertRaises(TypeError):
            sweep(path, (0, 0), False, *options.values())
        with self.assertRaises(TypeError):
            sweep(path, (0, 0), **options, unexpected=1)
        mask = sweep(path, (0, 0), **options)
        self.assertEqual(mask.shape, (5, 7))
        self.assertEqual(mask.sum(), 5)
        self.assertFalse(mask[:, -1].any())
        self.assertEqual(sweep(path, (0, 0), full=True, **options).sum(), 10)


load_tests = registered(Comparison)
