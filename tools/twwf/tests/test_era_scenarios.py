"""Tests for era-true Early/Mid/Late simulator scenario definitions."""

from __future__ import annotations

import unittest

from tools.twwf.era_scenarios import (
    ERAS,
    EXCLUDED_SIM_METRICS,
    TRUSTED_SIM_METRICS,
    build_all_era_suites,
    build_era_suite,
    summarize_attack_outcomes,
)


class EraScenariosTest(unittest.TestCase):
    def test_early_era_has_zero_tanks_aircraft_gas_or_stormtroopers(self) -> None:
        suite = build_era_suite("early", n_scenarios=6)
        self.assertEqual(len(suite), 6)
        for spec in suite:
            self.assertEqual(spec.era, "early")
            self.assertEqual(spec.ai_tank_stock, 0)
            self.assertEqual(spec.ai_air_wings, 0)
            self.assertEqual(spec.human_air_wings, 0)
            self.assertEqual(spec.ai_stormtrooper_stock, 0)
            self.assertEqual(spec.ai_siege_artillery_count, 0)
            self.assertFalse(spec.has_ai_balloon)
            self.assertFalse(spec.has_late_war_tech)
            self.assertFalse(spec.enemy_air_missions)
            self.assertFalse(spec.always_visible)
            self.assertNotIn("TECH_MECH_MechWarfare_1", spec.ai_researched_techs)
            self.assertNotIn("TECH_MECH_GasShells", spec.ai_researched_techs)

    def test_mid_and_late_eras_scale_capabilities_with_fog_on(self) -> None:
        suites = build_all_era_suites(per_era=3)
        self.assertEqual(tuple(suites.keys()), ERAS)
        for spec in suites["mid"]:
            self.assertGreaterEqual(spec.ai_tank_stock, 1)
            self.assertEqual(spec.ai_air_wings, 1)
            self.assertEqual(spec.ai_stormtrooper_stock, 0)
            self.assertTrue(spec.has_ai_balloon)
            self.assertFalse(spec.has_late_war_tech)
            self.assertFalse(spec.always_visible)
            self.assertIn("TECH_MECH_GasShells", spec.ai_researched_techs)
            self.assertIn("TECH_MECH_OrdersRollingBarrage", spec.ai_researched_techs)
        for spec in suites["late"]:
            self.assertGreaterEqual(spec.ai_tank_stock, 3)
            self.assertGreaterEqual(spec.ai_stormtrooper_stock, 4)
            self.assertEqual(spec.ai_air_wings, 2)
            self.assertTrue(spec.has_late_war_tech)
            self.assertTrue(spec.concrete_turrets)
            self.assertFalse(spec.always_visible)
            self.assertIn("TECH_MECH_OrdersSmokeRounds", spec.ai_researched_techs)
            self.assertIn("TECH_INFCOM_FlameWarfare", spec.ai_researched_techs)

    def test_deterministic_and_trusted_metrics_exclude_hp_damage(self) -> None:
        self.assertEqual(build_era_suite("mid", 3, base_seed=42), build_era_suite("mid", 3, base_seed=42))
        self.assertTrue(set(TRUSTED_SIM_METRICS).isdisjoint(EXCLUDED_SIM_METRICS))
        self.assertNotIn("ai_unit_hp_dealt", TRUSTED_SIM_METRICS)
        self.assertNotIn("ai_unit_hp_taken", TRUSTED_SIM_METRICS)
        with self.assertRaises(ValueError):
            build_era_suite("future", 3)
        with self.assertRaises(ValueError):
            build_era_suite("early", 0)

    def test_sim_kwargs_and_attack_success_rate_summary(self) -> None:
        spec = build_era_suite("late", 1, base_seed=77)[0]
        kwargs = spec.to_sim_kwargs()
        self.assertEqual(kwargs["era"], "late")
        self.assertEqual(kwargs["always_visible"], False)
        self.assertEqual(kwargs["vision_radius"], 4500.0)
        self.assertEqual(kwargs["ai_heavy_arty_count"], 2)
        self.assertEqual(kwargs["ai_light_arty_count"], 2)
        self.assertTrue(kwargs["use_razorwire"])
        self.assertTrue(kwargs["has_at_turret"])
        self.assertTrue(kwargs["has_decoy_rear_turret"])

        summary = summarize_attack_outcomes(
            [
                {"attacks_launched": 2, "trenches_taken_and_held": 1},
                {"attacks_launched": 0, "trenches_taken_and_held": 0},
                {"attacks_launched": 2, "trenches_taken_and_held": 2},
            ]
        )
        self.assertAlmostEqual(summary["attack_frequency"], 2 / 3)
        self.assertAlmostEqual(summary["attack_success_rate"], 3 / 4)
        self.assertEqual(summarize_attack_outcomes([])["attack_success_rate"], 0.0)
