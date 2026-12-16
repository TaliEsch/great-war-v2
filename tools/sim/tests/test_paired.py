"""Offline controls with invented inputs; no actual observations."""

import json
import subprocess
import sys
import unittest
from dataclasses import replace
from pathlib import Path

from tools.sim.battle import tape
from tools.sim.data import SEATS, synthetic
from tools.sim.paired import END, JOBS, OPEN, PLANS, Pool, choose, contrast, play, screen
from tools.twwf.tests import registered

ARRIVAL_TIME = 35


UNITS = synthetic().units
BUDGET = dict.fromkeys(SEATS, 80)


class Finite(unittest.TestCase):
    def test_pool_once(self):
        unit = UNITS["allied"]
        budget = 8 * unit.setup + 2 * unit.price
        args = ("allied", True, OPEN, budget, "offset", 0)
        with self.assertRaises(ValueError):
            Pool(replace(unit, stock=9), *args)
        pool = Pool(unit, *args)
        pool.send(2, 5)
        with self.assertRaises(ValueError):
            pool.send(0, 10)
        for t in range(0, 50, 5):
            for g in pool.groups:
                g.strength(t)
            self.assertEqual([g.fresh for g in pool.groups], [0, 0, 2 * (t >= ARRIVAL_TIME), 0])
        self.assertEqual(pool.ledger()["supply"], budget)
        for g in pool.groups:
            g.apply(1e6, True)
            g.apply(1e6, True)
        self.assertEqual(pool.ledger()["lost"], 10 * pool.groups[0].break_at)
        self.assertEqual(pool.ledger()["broken"], 10)

    def test_decisions_and_orientation(self):
        self.assertEqual([choose("wait", state) for state in [(False, False), (True, False), (True, True)]], [0, 1, 2])

        def run(human, draws, plan="wait", order="timer"):
            return play(UNITS, human, "spread", "offset", plan, "X", draws, BUDGET, 0, False, order)

        draws = tape(3, END * 4)
        first = run("allied", draws)
        self.assertEqual(first["us"]["ordered"], 35)
        self.assertEqual(first["them"]["arrived"], 15)
        self.assertEqual(run("central", draws)["them"]["arrived"], 10)
        self.assertEqual(run("allied", draws, "X")["us"]["arrived"], 35)
        altered = run("allied", draws[:28] + tape(4, (END - 35) * 4))
        self.assertEqual(first["us"]["point"], altered["us"]["point"])
        self.assertEqual(first["changes"], run("allied", draws, order="event")["changes"])
        with self.assertRaises(ValueError):
            run("central", draws[:-1])

    def test_adverse_ties_remove_rank(self):
        row = dict(us={"lost": 0}, away_end=1, home_end=1, control=1, d1=0, d2=1, d1_tie=False, d2_tie=True)
        other = dict(row, control=0, d1=1, d2=0, d2_tie=False)
        d = contrast({"H": [row] * 30, "X": [other] * 30}, "H", "X")
        self.assertEqual(d["d2"]["raw"], "H")
        self.assertEqual(d["d2"]["preferred"], "unclear")
        self.assertEqual(d["reversals"], ["control/d1"])

    def test_replay_and_cost(self):
        def run(seed):
            return screen(UNITS, seed, 4, BUDGET)

        out = run(789)
        self.assertEqual(out, run(789))
        self.assertNotEqual(out, run(790))
        self.assertEqual(out["battles"], 192)
        self.assertEqual({c["human"] for c in out["cases"]}, set(SEATS))
        for c in out["cases"]:
            unit = UNITS[c["human"]]
            plans = c["policies"]
            for p in PLANS:
                self.assertEqual(plans[p]["us"]["supply"]["mean"], 8 * unit.setup + 2 * unit.price)
                self.assertEqual(sum(plans[p]["inspection"].values()), 4)
                self.assertEqual(sum(plans[p]["destinations"].values()), 4)
                self.assertGreater(plans[p]["loss_ratio"], 0)
            for d in c["contrasts"]:
                a, b = plans[d["first"]], plans[d["second"]]
                for j in JOBS:
                    self.assertAlmostEqual(d[j]["mean"], a[j]["rate"] - b[j]["rate"])
                    self.assertEqual(d[j]["preferred"], "unclear")

    def test_cli(self):
        def cli(*args):
            return subprocess.run(
                [sys.executable, "-B", "-m", "tools.sim.paired", *args],
                check=False,
                text=True,
                cwd=Path(__file__).resolve().parents[3],
                capture_output=True,
                timeout=10,
            )

        out = cli("--synthetic", "--trials", "1", "--extra", "20", "--crowded", "--order", "event")
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(json.loads(out.stdout)["result"]["battles"], 48)
        for args in [
            ("--synthetic", "--supply", "39", "80"),
            ("--synthetic", "--trials", "501"),
            ("--synthetic", "--build", "test"),
            ("--src", "missing", "--build", "unsupported"),
        ]:
            out = cli(*args)
            self.assertEqual(out.returncode, 1)
            self.assertTrue(out.stderr.startswith("abstain:"))


load_tests = registered(Finite)
