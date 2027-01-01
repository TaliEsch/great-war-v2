"""Unit tests for canonical EARLY/MIDDLE/LATE/UNEVEN tech levels and firing trench tiers."""

from __future__ import annotations

import unittest
from types import SimpleNamespace

from tools.sim import tech_levels


class TechLevelsTest(unittest.TestCase):
    def test_four_canonical_levels_and_uneven_both_directions(self):
        early_a, early_d = tech_levels.resolve_pair("early")
        self.assertEqual((early_a.trench_level, early_d.trench_level), (1, 1))
        self.assertNotIn(tech_levels.WIRE_TECH, early_a.techs)
        self.assertNotIn(tech_levels.MORTAR_TECH, early_a.techs)
        self.assertEqual((early_a.tanks, early_a.air_wings), (0, 0))

        mid_a, _mid_d = tech_levels.resolve_pair("middle")
        self.assertEqual(mid_a.trench_level, 2)
        self.assertIn(tech_levels.WIRE_TECH, mid_a.techs)
        self.assertIn(tech_levels.MORTAR_TECH, mid_a.techs)
        self.assertIn(tech_levels.TRENCH_TECH_L2, mid_a.techs)
        self.assertNotIn(tech_levels.TRENCH_TECH_L3, mid_a.techs)

        late_a, _late_d = tech_levels.resolve_pair("late")
        self.assertEqual(late_a.trench_level, 3)
        self.assertIn(tech_levels.TRENCH_TECH_L3, late_a.techs)
        self.assertIn(tech_levels.RAZORWIRE_TECH, late_a.techs)

        ua_atk, ua_def = tech_levels.resolve_pair("uneven_atk")
        ud_atk, ud_def = tech_levels.resolve_pair("uneven_def")
        self.assertEqual((ua_atk.name, ua_def.name), ("late", "early"))
        self.assertEqual((ud_atk.name, ud_def.name), ("early", "late"))
        self.assertTrue(tech_levels.SIM_LIMITATIONS)

    def test_trench_level_mapping_preserves_rotation_suffix(self):
        self.assertEqual(
            tech_levels.firing_trench_type_for_level("FIRING_TRENCH_BASIC_02", 2), "TRENCH_TRIANGLE_TEST_02"
        )
        self.assertEqual(
            tech_levels.firing_trench_type_for_level("FIRING_TRENCH_BASIC_04", 3), "FIRING_TRENCH_ADVANCED_04"
        )
        self.assertEqual(
            tech_levels.firing_trench_type_for_level("FIRING_TRENCH_BASIC_00", 3), "FIRING_TRENCH_ADVANCED"
        )

    def test_apply_side_techs_replaces_stale_and_upgrades_starting_works(self):
        player = SimpleNamespace(id=10, faction="Faction1", states={"TECH_OLD", "PlayerReady"})
        _atk, prof = tech_levels.resolve_pair("uneven_def")
        tech_levels.apply_side_techs(player, prof)
        self.assertNotIn("TECH_OLD", player.states)
        self.assertIn("PlayerReady", player.states)
        self.assertIn(tech_levels.TRENCH_TECH_L3, player.states)

        tr = SimpleNamespace(
            id=1,
            owner_id=10,
            valid=True,
            classification="Building",
            obj_type="FIRING_TRENCH_BASIC_01",
            health=800.0,
            max_health=800.0,
            damage_group="Armor_Trench",
            states={"CanGarrison"},
        )
        mg = SimpleNamespace(
            id=2,
            owner_id=10,
            valid=True,
            classification="Building",
            obj_type="TRENCH_SPUR_MG_VICKERS_01",
            health=300.0,
            max_health=300.0,
            damage_group="Armor_Structure",
            states=set(),
        )
        world = SimpleNamespace(objects={1: tr, 2: mg})
        count = tech_levels.upgrade_starting_works(world, player, prof)
        self.assertEqual(count, 2)
        self.assertEqual(tr.obj_type, "FIRING_TRENCH_ADVANCED_01")
        self.assertEqual(mg.obj_type, "TRENCH_SPUR_MG_CONCRETE_ALLIES")
        self.assertEqual(mg.damage_group, "Armor_Concrete")
        self.assertIn("SuppressionImmune", mg.states)
