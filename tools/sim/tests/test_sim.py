"""Offline regression controls. No game inputs, observations or working directory needed."""

import json
import subprocess
import sys
import unittest
from dataclasses import replace
from pathlib import Path
from unittest.mock import patch
from xml.etree.ElementTree import fromstring

from tools.sim.battle import Group, Layout, battle, layouts, retention, tape
from tools.sim.calibration import calibrate, check_short, score_auto
from tools.sim.data import SEATS, attr, document, integer, load, parse, synthetic
from tools.sim.experiment import compare, paired, rate
from tools.sim.settlement import auto_step, automatic, campaign, debrief, field_band, power
from tools.twwf.tests import registered

FIT_PAIRS = 2


HERE = Path(__file__).resolve().parent
POINTS = HERE / "offset.json"
BLANK = HERE.parent / "observations.blank.json"
R = synthetic()
SUPPLY = dict.fromkeys(SEATS, 400)
FRESH = dict.fromkeys(SEATS, 0)


class Input(unittest.TestCase):
    def test_settlement_call_forms(self):
        by_position = auto_step(R, "allied", SUPPLY, FRESH, R.will, 2, "central")
        by_name = auto_step(R, "allied", SUPPLY, FRESH, human="central", before=R.will, round_to=2)
        self.assertEqual(by_position, by_name)
        for args, kwargs in [
            ((R.will, 2), {}),
            ((R.will, 2, "central"), {"human": "central"}),
            ((R.will, 2, "central", None, None), {}),
            ((R.will, 2, "central"), {"round": 2}),
        ]:
            with self.subTest(args=args, kwargs=kwargs), self.assertRaises(TypeError):
                auto_step(R, "allied", SUPPLY, FRESH, *args, **kwargs)

    def test_projection_direction_and_abstentions(self):
        (p,) = layouts(POINTS, "P", 0.2)
        self.assertEqual(p.delays("allied"), (30, 5))
        self.assertEqual(p.delays("central"), (5, 30))
        self.assertEqual(layouts(POINTS, "P", 0.19)[0].allied, 35)
        self.assertEqual(p.units, "fixture cost")
        self.assertEqual(len(p.projection_sha256), 64)
        for args in [
            (POINTS, "Q", 1),
            (POINTS, "P", None),
            (POINTS, "P", 0.1),
            (POINTS, "P", float("nan")),
            (POINTS, "P", 0),
            (POINTS, "R", 1),
            (None, "P", 1),
            (BLANK, "P", 1),
        ]:
            with self.assertRaises(ValueError):
                layouts(*args)

    def test_no_ambiguous_data(self):
        for text in ['{"id":"P","id":"Q"}', "[NaN]", "[Infinity]"]:
            with self.assertRaises(ValueError):
                parse(text)
        with self.assertRaises(ValueError):
            integer(True)
        with self.assertRaisesRegex(ValueError, "unreviewed"):
            load(HERE, "other")

    def test_override_and_inheritance(self):
        def node(k, v):
            return fromstring(
                "<X><AttributeDirectoryComponent><DynamicBaseValues><Entry>"
                f"<Key>{k}</Key><Value><OverrideValue>{v}</OverrideValue></Value>"
                "</Entry></DynamicBaseValues></AttributeDirectoryComponent></X>"
            )

        self.assertEqual(attr(node("B", 1), "A", node("A", 2)), 2)
        self.assertEqual(attr(node("A", 0), "A", node("A", 2)), 0)

    def test_cli(self):
        def cli(*args):
            return subprocess.run(
                [sys.executable, "-B", "-m", "tools.sim", *args],
                check=False,
                cwd=HERE.parents[2],
                text=True,
                capture_output=True,
                timeout=10,
            )

        out = cli("compare", "--synthetic", "--trials", "3")
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(json.loads(out.stdout)["result"]["battles"], 96)
        for args in [
            ("compare", "--synthetic", "--hold", "0"),
            ("compare", "--src", "missing"),
            ("compare", "--synthetic", "--end", "300", "--trials", "2000"),
            ("auto", "--synthetic", "--supply", "0", "25", "--human", "central"),
            ("calibrate", "--synthetic", str(BLANK)),
        ]:
            bad = cli(*args)
            self.assertNotEqual(bad.returncode, 0)
            self.assertNotIn("Traceback", bad.stderr)


class Objective(unittest.TestCase):
    def test_boundary_and_reset(self):
        self.assertEqual(retention([], 90, 30)["longest"], 0)
        x = retention([(5, True), (34, False), (34, True)], 63, 30)
        self.assertEqual((x["resets"], x["control"], x["consolidation"], x["longest"]), (1, 1, 0, 29))
        x = retention([(5, True), (34, False), (36, True), (66, False)], 80, 30)
        self.assertEqual((x["control"], x["consolidation"], x["completed_at"]), (0, 1, 66))
        self.assertEqual(retention([(50, True)], 80, 30)["completed_at"], 80)
        for seq in [[(1, False)], [(2, True), (1, False)], [(2, True), (4, True)], [(100, True)]]:
            with self.assertRaises(ValueError):
                retention(seq, 90, 30)

    def test_morale_cap_and_cost_once(self):
        u = R.units["allied"]
        g = Group(u, 3, 5, R.fatigue)
        self.assertEqual(g.break_at, 30)
        g.apply(1e5, False)
        self.assertEqual(g.stats()["broken"], 3)
        g.choose(5, "reserve", True)
        self.assertEqual(g.strength(5), 0)
        self.assertEqual(g.strength(10), 2)
        g.apply(1e5, False)
        g.choose(15, "reserve", False)
        self.assertEqual(g.strength(15), 0)
        self.assertEqual(g.stats()["supply"], 3 * 3 + 2 * 8)
        self.assertEqual(g.stats()["lost"], 150)
        self.assertEqual(g.stats()["replacement"], 105)

    def test_no_payout_or_causal_change(self):
        args = (R, "central", Layout("L", 5, 30), "light", ("reserve", "early"), tape(9, 120))
        x, y = (battle(*args, hold) for hold in [1, 120])
        for key in ("score", "attacker", "defender", "delta", "changes", "field", "control"):
            self.assertEqual(x[key], y[key])
        self.assertEqual(y["consolidation"], 0)
        self.assertEqual(y["defender"]["order"], 5)
        self.assertEqual(y["attacker"]["supply"], 3 * 4 + 2 * 7)

    def test_common_tapes(self):
        def run(seed):
            return compare(R, layouts(None, None, None), 20, seed, 120, 40, False, False, R.will, 2)

        a = run(88)
        self.assertEqual(a, run(88))
        self.assertNotEqual(a, run(89))
        self.assertEqual(a["battles"], 640)
        self.assertEqual(a["independent_tapes"], 20)
        self.assertEqual({c["attacker"] for c in a["cases"]}, set(SEATS))
        for c in a["cases"]:
            self.assertEqual(len(c["matchups"]), 4)
            ee, er, re, rr = c["matchups"]
            for job in ("consolidation", "control"):
                for d, (x, y) in zip(
                    c["paired_early_minus_reserve"], [(ee, re), (er, rr), (er, ee), (rr, re)], strict=False
                ):
                    self.assertAlmostEqual(d[job]["mean"], x[job]["rate"] - y[job]["rate"])
            for m in c["matchups"]:
                self.assertEqual(sum(m["will_winners"].values()), 20)
                wins = sum(n for k, n in m["field"].items() if k.startswith("attacker_"))
                self.assertEqual(m["attacker_field_band_rate"]["rate"], wins / 20)

    def test_paired_decisions(self):
        self.assertEqual(paired([0] * 100)["preference"], "unclear")
        self.assertEqual(paired([1] * 19)["preference"], "unclear")
        self.assertEqual(paired([1] * 20)["preference"], "early")
        self.assertEqual(paired([-1] * 20)["preference"], "reserve")
        self.assertEqual(rate([False] * 500)["ci95"][0], 0.0)
        self.assertEqual(rate([True] * 500)["ci95"][1], 1.0)
        self.assertAlmostEqual(rate([False] * 10)["ci95"][1], 0.2775, places=4)


class Ledgers(unittest.TestCase):
    def test_field_gap_and_strict_client(self):
        self.assertEqual(field_band(0, 0), "stalemate")
        self.assertEqual(field_band(241, 159), "unresolved_41")
        self.assertEqual(field_band(2, 1), "attacker_standard")
        self.assertEqual(field_band(1, 2), "defender_standard")
        self.assertEqual(debrief(R, 8, 10), ("even", -1, -1))
        self.assertEqual(debrief(R, 13, 10), ("up", 2, -4))
        with self.assertRaises(ValueError):
            debrief(R, 1, 0)

    def test_drain_ceiling_and_tie(self):
        for human, ai in [("allied", "central"), ("central", "allied")]:
            self.assertEqual(campaign(R, R.will, FRESH, 16, human)["winner"], ai)
            now = dict.fromkeys(SEATS, 5)
            self.assertEqual(campaign(R, now, FRESH, 11, human)["next"], now)
            self.assertEqual(campaign(R, now, FRESH, 12, human)["winner"], ai)
            now[human] += 1
            self.assertEqual(campaign(R, now, FRESH, 12, human)["winner"], human)
            now[human] = R.ceiling
            path = campaign(R, now, {human: 2, ai: -6}, 2, human)
            self.assertEqual(path["after_battle"][human], R.ceiling)
            self.assertIsNone(path["next"])
            self.assertEqual(path["winner"], human)

    def test_ai_turn_does_not_end_at_attack(self):
        now = dict.fromkeys(SEATS, 5)
        for human, ai in [("allied", "central"), ("central", "allied")]:
            post = auto_step(R, ai, SUPPLY, FRESH, now, 12, human)
            out = post["campaign_by_attacker_result"]["down"]
            self.assertEqual(out["next"], {ai: -11, human: -2})
            self.assertEqual(out["winner"], human)
            post = auto_step(R, human, SUPPLY, FRESH, now, 12, human)
            self.assertIsNone(post["campaign_by_attacker_result"]["down"]["next"])

    def test_two_wave_cap_and_budget(self):
        twice = dict.fromkeys(SEATS, 2)
        self.assertEqual(power(R, "allied", 400, 0, True, 2), 180)
        self.assertAlmostEqual(power(R, "allied", 60, 0, True, 2), power(R, "allied", 60, 0, True, 1))
        with self.assertRaises(ValueError):
            automatic(replace(R, total_pop=23), "allied", SUPPLY, FRESH, corps=twice)
        with self.assertRaises(ValueError):
            automatic(replace(R, support_cap=3), "central", SUPPLY, FRESH, corps=twice)

    def test_automatic_signs_cap_probability(self):
        for side, rival in [("allied", "central"), ("central", "allied")]:
            out = auto_step(R, side, SUPPLY, FRESH, R.will, 2, side)
            self.assertAlmostEqual(sum(out["probability"].values()), 1.0)
            self.assertAlmostEqual(out["ratio"], R.corps[side].attack / R.corps[rival].defense)
            self.assertEqual(out["campaign_by_attacker_result"]["down"]["after_battle"], {side: 72, rival: 81})
            self.assertLess(power(R, side, 50, 1, True), power(R, side, 50, 0, True))
        with self.assertRaises(ValueError):
            automatic(replace(R, pop=11), "central", SUPPLY, FRESH)


class Calibration(unittest.TestCase):
    def setUp(self):
        self.r = replace(R, version="test", fingerprint="test-adapter")
        self.doc = dict(
            document(BLANK), build="test", allied="british", fingerprint="test-adapter", origin="private-live-ui"
        )

    def test_no_ground_truth(self):
        with self.assertRaisesRegex(ValueError, "no ground truth"):
            calibrate(self.r, document(BLANK), 1, 100)
        with self.assertRaisesRegex(ValueError, "synthetic"):
            calibrate(R, self.doc, 1, 100)
        with self.assertRaisesRegex(ValueError, "private-live-ui"):
            calibrate(self.r, dict(self.doc, origin="proxy", short=[{}]), 1, 100)

    def test_short_timing_and_missing_coverage(self):
        row = dict(
            document(HERE.parent / "short.row.json"),
            id="A",
            evidence="B",
            attacker="central",
            objective="P",
            setup="fresh-basic-point",
            pressure="light",
            end=60,
            hold=20,
            arrivals={"attacker": 15, "defender": "none"},
            changes=[[9, True], [29, False]],
        )
        self.assertEqual(check_short(row)["consolidation"], 1)
        with self.assertRaises(ValueError):
            check_short(dict(row, split="fit"))
        with self.assertRaises(ValueError):
            check_short(dict(row, arrivals={"attacker": None, "defender": "none"}))
        with patch("tools.sim.calibration.score_short", return_value={}) as spy:
            out = calibrate(self.r, dict(self.doc, short=[row]), 1, 100)
            self.assertTrue(out["insufficient"])
            spy.assert_called_once()

    @patch("tools.sim.calibration.automatic")
    def test_holdout_math_and_pair_leak(self, mock):
        # Arbitrary probability vector independent of the model; no generated labels.
        mock.return_value = {
            "probability": {"TotalVictory": 0.6, "MinorLoss": 0.4},
            "expected_delta": {"allied": -3, "central": 0},
        }
        a = dict(
            document(HERE.parent / "auto.row.json"),
            id="1",
            evidence="a",
            pair="x",
            attacker="allied",
            attacker_result="loss",
            will_before=R.will,
            will_after=dict.fromkeys(SEATS, 78),
            setup="base-corps-normal",
            fatigue=FRESH,
            supply=SUPPLY,
            split="test",
            corps=dict.fromkeys(SEATS, 1),
        )
        b = dict(a, id="2", evidence="b", attacker="central", attacker_result="win")
        out = score_auto(self.r, [a, b], 1.0)
        self.assertEqual(out["class_error"]["rate"], 0.5)
        self.assertAlmostEqual(out["brier_sum"]["mean"], 0.52)
        self.assertEqual(out["will_mae"]["central"]["mean"], 2)
        self.assertIsNone(out["pair_means"]["class_error"]["se"])
        # Four pairs. Assert the grid never sees holdout ids, including on a score tie.
        rows = [
            dict(row, id=str(i) + s, evidence="ev" + str(i) + s, pair=str(i), split="fit" if i < FIT_PAIRS else "test")
            for i in range(4)
            for s, row in [("a", a), ("b", b)]
        ]
        with patch("tools.sim.calibration.score_auto", wraps=score_auto) as spy:
            scored = calibrate(self.r, dict(self.doc, auto=rows), 2, 100)
        self.assertEqual(scored["relative_scale"], 1.0)
        self.assertIn("no fit sensitivity to scale", scored["insufficient"])
        self.assertEqual(spy.call_count, 7)
        for i, call in enumerate(spy.call_args_list):
            self.assertEqual(call.args[1], rows[4:] if i in (0, 6) else rows[:4])
        with self.assertRaisesRegex(ValueError, "pair leaked"):
            calibrate(self.r, dict(self.doc, auto=[a, dict(b, split="fit")]), 2, 100)
        with self.assertRaisesRegex(ValueError, "repeated"):
            calibrate(self.r, dict(self.doc, auto=[a, a]), 2, 100)


load_tests = registered(Input, Objective, Ledgers, Calibration)


if __name__ == "__main__":
    unittest.main()
