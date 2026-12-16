import unittest

from tools.sim.battle import tape
from tools.sim.data import SEATS, synthetic
from tools.sim.foothold import CHECKS, observe, run, stable
from tools.sim.paired import AFTER, END, play, respond, screen
from tools.twwf.tests import registered


class Response(unittest.TestCase):
    units = synthetic().units
    budget = dict.fromkeys(SEATS, 80)

    def test_tie_and_home(self):
        for state, goals in [((1, 0, 1, 1), [2, 3, 1]), ((1, 1, 0, 1), [3, 2, 0]), ((0, 0, 1, 0), [2, 3, 0])]:
            self.assertEqual([respond(p, state) for p in AFTER], goals)
        with self.assertRaises(ValueError):
            respond("back", (1, 1, 0, 0))

    def test_prefix_and_fallback(self):
        def play_all(draws):
            return [
                play(self.units, "allied", "spread", "even", p, "H", draws, self.budget, 0, False, "timer")
                for p in AFTER
            ]

        draws = [(1, 1, -1)] * (END // 5 * 4)
        self.assertEqual(observe(play_all(draws), True), "absent")
        draws[:8] = [(1, 1, 1)] * 8
        rows = play_all(draws)
        self.assertEqual(observe(rows, True), "intact_both")
        for a, b in zip(rows, play_all(draws[:8] + tape(3, (END - 10) * 4)), strict=True):
            self.assertEqual(a["us"]["ordered"], 10)
            self.assertEqual(a["us"]["point"], b["us"]["point"])
            u = self.units["allied"]
            self.assertEqual(a["us"]["supply"], 8 * u.setup + 2 * u.price)
        rows[1]["us"]["ordered"] += 5
        with self.assertRaises(ValueError):
            observe(rows, True)

    def test_same_opening_and_abstention(self):
        old = screen(self.units, 271828, 3, self.budget)
        result = run(self.units, trials=3)
        for j, counts in old["winner_counts"].items():
            self.assertEqual(counts, result["opening"]["winners"][j])
        for c, baseline in zip(result["opening"]["cases"].values(), old["cases"], strict=True):
            for p, stats in c["stats"].items():
                self.assertEqual(stats["scores"]["d1"], baseline["policies"][p]["d1"])
        self.assertEqual(stable(dict.fromkeys(CHECKS, result)), {})
        for c in result["response"]["cases"].values():
            self.assertEqual(c["n"] + c["triggers"]["absent"], 3)
            for s in c["stats"].values():
                self.assertEqual(s["scores"]["gain"]["rate"], 1)


load_tests = registered(Response)
