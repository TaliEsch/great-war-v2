"""W4 invented fixtures only. These are never live observations."""

import unittest
from dataclasses import replace
from pathlib import Path
from typing import ClassVar
from unittest.mock import patch

from tools.sim.calibration import calibrate, check_short, score_short
from tools.sim.data import document, synthetic
from tools.sim.objectives import score
from tools.twwf.tests import registered

FIX = document(Path(__file__).with_name("ownership.json"))
POINTS = FIX["initial"]


class Trace(unittest.TestCase):
    def test_replays(self):
        for case in FIX["cases"]:
            for order, key in [("timer", "expect"), ("event", "event_first")]:
                with self.subTest(id=case["id"], order=order):
                    row = score(
                        POINTS,
                        case["events"],
                        case.get("end", 240),
                        early=case.get("early", False),
                        order=order,
                        challenged=case.get("challenged"),
                    )
                    want = case.get(key, case["expect"])
                    self.assertEqual({k: row[k] for k in want}, want)

    def test_jobs_are_not_zero_sum(self):
        for us, them in [("us", "them"), ("them", "us")]:
            row = score(dict(H=us, J=us, X=them, Y=them), [[50, "H", them], [80, "Y", us]], 240)
            self.assertEqual((row["d1"], row["d2"], row["draw"]), (1, 1, 1))
        quiet = score(POINTS, [], 240)
        self.assertIsNone(quiet["challenged"])
        self.assertFalse(quiet["lost_home_before_check"])
        self.assertTrue(score(POINTS, [], 240, challenged=True)["challenged"])

    def test_overlap_tie_and_requirements(self):
        self.assertIsNone(score({"J": "us"}, [], 240)["d1"])
        self.assertIsNone(score({"J": "us", "X": "them"}, [], 240)["d2"])
        self.assertEqual(score(POINTS, [], 179)["d2_status"], "not_observed")
        events = [[60, "H", "them"], [180, "J", "them"], [180, "X", "us"]]
        self.assertTrue(score(POINTS, events, 240)["d2_tie"])  # mixed callback order matters
        with self.assertRaises(ValueError):
            score(POINTS, [], 240, observed=False)
        for seq in [[[30, "H", None]], [[50, "H", "them"], [49, "H", "us"]], [[241, "H", "us"]], [[5, "Z", "them"]]]:
            with self.assertRaises(ValueError):
                score(POINTS, seq, 240)


class HeldOut(unittest.TestCase):
    # A hand-labelled score sentinel independent of the predictor. No game origin or AR fit.
    row: ClassVar[dict] = dict(
        id="invented",
        evidence="arithmetic-only",
        split="test",
        attacker="central",
        setup="fresh-basic-point",
        pressure="light",
        objective="X",
        end=120,
        hold=60,
        arrivals={"attacker": "none", "defender": 35},
        changes=[[10, True], [75, False]],
    )

    def test_sentinel_and_abstentions(self):
        with self.assertRaises(ValueError):
            calibrate(synthetic(), FIX, 0, 100)
        with patch("tools.sim.calibration.battle", return_value=dict(control=1, consolidation=0, longest=30)):
            result = score_short(synthetic(), [self.row], 10, 100)
        self.assertEqual(result["longest_seconds_mae"]["mean"], 35)
        for job in ["control", "consolidation"]:
            self.assertEqual(result["class_error"][job]["rate"], 1)
        for bad in [
            dict(split="fit"),
            dict(changes=None),
            dict(changes=[[40, None]]),
            dict(arrivals={"attacker": None, "defender": 35}),
            dict(arrivals={"attacker": 6, "defender": 35}),
        ]:
            with self.assertRaises(ValueError):
                check_short(dict(self.row, **bad))

    def test_coverage_and_cross_family_leak(self):
        # Structural guards only. Dummy digest cannot be opened by the real adapter.
        r = replace(synthetic(), version="fixture-only", fingerprint="never-real")
        fixture = dict(
            schema=1,
            origin="private-live-ui",
            build=r.version,
            fingerprint=r.fingerprint,
            allied="british",
            auto=[],
            short=[self.row],
        )
        with (
            patch("tools.sim.calibration.score_short", return_value={}),
            patch("tools.sim.calibration.score_auto") as ar,
        ):
            out = calibrate(r, fixture, 0, 100)
            self.assertEqual(len(out["insufficient"]), 4)
            self.assertNotIn("relative_scale", out)
            ar.assert_not_called()
        for key in ("id", "evidence"):
            bad = dict(id="other", evidence="other")
            bad[key] = self.row[key]
            with self.assertRaisesRegex(ValueError, "repeated"):
                calibrate(r, dict(fixture, auto=[bad]), 0, 100)
        with self.assertRaisesRegex(ValueError, "private-live-ui"):
            calibrate(r, dict(fixture, origin=FIX["origin"]), 0, 100)


load_tests = registered(Trace, HeldOut)
