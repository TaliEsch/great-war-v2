"""Standing calibration tests verifying simulator physics and tolerances against live battle recordings."""

from __future__ import annotations

import importlib
import importlib.util
import unittest

from tools.sim import p311a_calibration as cal

HAS_SIM_RUNTIME = (
    importlib.util.find_spec("sim") is not None and importlib.util.find_spec("sim.attack.world") is not None
)


class P311aCalibrationToleranceTest(unittest.TestCase):
    def test_reference_windows_pass_recorded_live_metrics(self):
        river_a_recorded = {
            "open_speed_u_s": 164.8,
            "comm_speed_u_s": 253.4,
            "cp_capture_cos": 125.5,
            "first_contact_4500_s": 200.0,
            "first_contact_3200_s": 325.0,
            "ai_losses": 2,
            "human_losses": 4,
            "ai_trench_share": 0.754,
            "flags_captured": 2,
            "wing_left_share": 0.55,
            "wing_right_share": 0.32,
            "ai_reinforcements": 4,
            "min_south_hq_dist_u": 8022.0,
            "south_hq_captured": False,
        }
        river_b_recorded = {
            "open_speed_u_s": 154.9,
            "comm_speed_u_s": 252.1,
            "cp_capture_cos": 124.0,
            "first_contact_4500_s": 137.0,
            "first_contact_3200_s": 147.0,
            "ai_losses": 15,
            "human_losses": 3,
            "ai_trench_share": 0.178,
            "flags_captured": 2,
            "wing_left_share": 0.35,
            "wing_right_share": 0.56,
            "ai_reinforcements": 19,
            "min_south_hq_dist_u": 1129.0,
            "south_hq_captured": False,
        }
        self.assertEqual(cal.evaluate_recording_metrics(cal.RIVER_DEFEND_REF, river_a_recorded), [])
        self.assertEqual(cal.evaluate_recording_metrics(cal.RIVER_ATTACK_REF, river_b_recorded), [])
        self.assertEqual(cal.RIVER_DEFEND_REF.hud_duration_s, 731.0)
        self.assertEqual(cal.RIVER_ATTACK_REF.hud_duration_s, 613.0)

    def test_tolerance_checker_catches_uncalibrated_cp_rate_hq_pressure_and_trench_share(self):
        bad_a = {
            "cp_capture_cos": 160.0,  # old uncalibrated 480 / 3.0 rate
            "ai_trench_share": 0.21,  # biased delta-tick value instead of unbiased keyframe share
            "min_south_hq_dist_u": 1500.0,  # violates River A HUD-window HQ invariant (>2000u)
        }
        errs_a = cal.evaluate_recording_metrics(cal.RIVER_DEFEND_REF, bad_a)
        self.assertEqual(len(errs_a), 3)

        bad_b = {
            "first_contact_3200_s": None,
            "min_south_hq_dist_u": 5000.0,  # violates River B HUD-window HQ pressure (<=2000u)
            "south_hq_captured": True,
        }
        errs_b = cal.evaluate_recording_metrics(cal.RIVER_ATTACK_REF, bad_b)
        self.assertEqual(len(errs_b), 3)

        # Unknown keys, missing required keys, None values (incl. south_hq_captured), and bad physics fail cleanly.
        errs_schema = cal.evaluate_recording_metrics(
            cal.RIVER_ATTACK_REF,
            {
                "bogus_metric": 1.0,
                "ai_losses": None,
                "south_hq_captured": None,
                "assault_speed_u_s": 50.0,
                "supply_trickle_delta": 10.0,
            },
            require_keys=("open_speed_u_s", "ai_losses"),
        )
        self.assertEqual(len(errs_schema), 6)


@unittest.skipUnless(HAS_SIM_RUNTIME, "requires private sim.attack runtime")
class P311aPhysicsStandingTest(unittest.TestCase):
    def test_standing_physics_calibration_matches_both_recorded_battles(self):
        world_mod = importlib.import_module("sim.attack.world")
        metrics = cal.measure_physics_calibration(world_mod)
        self.assertEqual(cal.evaluate_recording_metrics(cal.RIVER_DEFEND_REF, metrics), [])
        self.assertEqual(cal.evaluate_recording_metrics(cal.RIVER_ATTACK_REF, metrics), [])
        self.assertGreaterEqual(metrics["assault_speed_u_s"], cal.ASSAULT_SPEED_RANGE[0])
        self.assertLessEqual(metrics["assault_speed_u_s"], cal.ASSAULT_SPEED_RANGE[1])
        self.assertEqual(metrics["supply_trickle_delta"], 0.0)
        self.assertEqual(metrics["tank_cp_progress"], 0.0)
        self.assertEqual(metrics["rifle_dmg_to_trenched"], 0.0)
        self.assertGreater(metrics["trench_melee_dmg_10s"], 0.0)

    def test_build_river_worlds_match_recorded_starting_force_and_flag_geometry(self):
        world_mod = importlib.import_module("sim.attack.world")
        for scenario, exp_ai, exp_hum in (("river_defend", 25, 6), ("river_attack", 23, 5)):
            ctx = cal.build_river_world(world_mod, scenario)
            world = ctx["world"]
            ai_cos = [
                o
                for o in world.objects.values()
                if o.valid and o.owner_id == ctx["ai_player"].id and o.classification == "Company"
            ]
            hum_cos = [
                o
                for o in world.objects.values()
                if o.valid and o.owner_id == ctx["human_player"].id and o.classification == "Company"
            ]
            self.assertEqual(len(ai_cos), exp_ai)
            self.assertEqual(len(hum_cos), exp_hum)
            self.assertEqual(len(ctx["north_cps"]), 2)
            self.assertEqual(len(ctx["south_cps"]), 2)
            self.assertFalse(world.is_campaign)
            self.assertEqual(world.is_human_attacker, scenario == "river_defend")
            self.assertTrue(ctx["ai_player"].states)


if __name__ == "__main__":
    unittest.main()
