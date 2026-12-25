"""Unit tests for shared tactical A/B runner and real-run calibration helpers (P222c, P221c, P220f, P222b).

Runs under tools/check with stdlib only (no lupa/numpy/scipy required).
"""

import unittest

from tools.sim.attack_ab import (
    ERA_SEEDS,
    METRICS_TO_REPORT,
    MIN_ASSAULT_COMPANIES,
    ForwardActivityTracker,
)
from tools.sim.real_runs import REAL_RUN_BENCHMARKS


class TacticalSimToolsTest(unittest.TestCase):
    def test_lone_scouts_never_counted_as_assaults(self) -> None:
        self.assertEqual(MIN_ASSAULT_COMPANIES, 3)
        tracker = ForwardActivityTracker()
        # 1-2 lone scouts cross all the way to 0.85 progress
        for t in (5.0, 10.0, 15.0, 20.0):
            tracker.observe(t, forward_mobile_count=1, max_progress=0.85)
        tracker.observe(25.0, forward_mobile_count=0, max_progress=0.85)
        for t in (55.0, 60.0):
            tracker.observe(t, forward_mobile_count=2, max_progress=0.75)
        res = tracker.summarize(duration_s=600.0)
        self.assertEqual(res["real_assault_rate"], 0.0)
        self.assertEqual(res["waves_per_10min"], 0.0)
        self.assertEqual(res["active_assault_time_share"], 0.0)
        self.assertEqual(res["lone_scout_episodes"], 2)

        # Now a real 4-company assault wave crosses
        tracker.observe(80.0, forward_mobile_count=4, max_progress=0.60)
        res2 = tracker.summarize(duration_s=600.0)
        self.assertEqual(res2["real_assault_rate"], 1.0)
        self.assertEqual(res2["time_to_first_assault_s"], 80.0)
        self.assertEqual(res2["waves_per_10min"], 1.0)

    def test_multiple_waves_require_cooldown_gap(self) -> None:
        tracker = ForwardActivityTracker()
        tracker.observe(30.0, forward_mobile_count=4, max_progress=0.4)
        tracker.observe(35.0, forward_mobile_count=0, max_progress=0.4)
        # Re-entering within 20s does not double-count wave 1
        tracker.observe(45.0, forward_mobile_count=3, max_progress=0.5)
        tracker.observe(50.0, forward_mobile_count=0, max_progress=0.5)
        # Entering after >=20s counts as wave 2
        tracker.observe(70.0, forward_mobile_count=5, max_progress=0.6)
        res = tracker.summarize(duration_s=600.0)
        self.assertEqual(res["waves_per_10min"], 2.0)

    def test_real_run_benchmarks_and_ab_metrics_complete(self) -> None:
        for run_id in ("P222c", "P221c", "P220f", "P222b"):
            bench = REAL_RUN_BENCHMARKS[run_id]
            self.assertEqual(bench.run_id, run_id)
            self.assertGreater(bench.duration_s, 0.0)
            self.assertEqual(bench.real_cps_captured, 0)
            self.assertGreaterEqual(bench.real_ai_soldiers_lost, 0)
            self.assertGreaterEqual(bench.real_enemy_soldiers_lost, 0)
            self.assertTrue(bench.real_notes)
        self.assertEqual(set(ERA_SEEDS), {"early", "mid", "late"})
        for key in ("real_assault_rate", "lone_scouts_sent", "defender_reserve_shifts", "hq_reinforcements_spawned"):
            self.assertIn(key, METRICS_TO_REPORT)


if __name__ == "__main__":
    unittest.main()
