"""Unit tests for XML-verified tactical weapon, cover, and structure truth rules."""

from __future__ import annotations

import unittest
from types import SimpleNamespace

from tools.sim import sim_truth, tech_levels, weapons
from tools.sim.tests.test_weapons import _make_obj, _make_world

FULL_HP = 300.0


def _truth_world(objects, *, now: float = 10.0):
    world = _make_world(objects, now=now)
    world.enforce_trench_target_filters = True
    world.enable_prone_cover = True
    return world


class SimTruthWeaponsTest(unittest.TestCase):
    def test_mg_flat_erf_120_arc_tech_cover_and_brush_exclusion(self):
        tur = _make_obj(
            10,
            owner_id=2,
            team_id=1,
            obj_type="TURRET_MG_VICKERS",
            classification="Building",
            facing=90.0,
            is_turret=True,
        )
        self.assertEqual(weapons.weapon_half_arc_deg(tur), weapons.TURRET_MG_HALF_ARC_DEG)
        self.assertFalse(weapons.in_firing_arc(tur, 1000.0, 400.0))

        p2 = _make_obj(2, owner_id=2, team_id=1, classification="Player")
        near = _make_obj(1, y=400.0, health=FULL_HP, max_health=FULL_HP)
        far = _make_obj(3, y=3800.0, health=FULL_HP, max_health=FULL_HP)
        weapons.step_turrets(_truth_world({2: p2, 10: tur, 1: near}), 1.0, [near], [tur])
        weapons.step_turrets(_truth_world({2: p2, 10: tur, 3: far}), 1.0, [far], [tur])
        self.assertAlmostEqual(FULL_HP - near.health, FULL_HP - far.health, places=5)
        self.assertAlmostEqual(FULL_HP - near.health, weapons.SPUR_MG_DPS, places=5)
        self.assertNotIn("UnderSuppression", near.states)

        p2.states.add(weapons.AUTO_WEAPONS_1_TECH)
        covered = _make_obj(4, y=1000.0, health=FULL_HP, max_health=FULL_HP, states={"InSmoke", "InfantryProne"})
        weapons.step_turrets(_truth_world({2: p2, 10: tur, 4: covered}), 1.0, [covered], [tur])
        expected = (
            weapons.SPUR_MG_DPS * weapons.AUTO_WEAPONS_1_MULT * sim_truth.SMOKE_COVER_MULT * sim_truth.PRONE_COVER_MULT
        )
        self.assertAlmostEqual(FULL_HP - covered.health, expected, places=5)

        canadian = _make_obj(6, obj_type="COMPANY_INFANTRY_CANADIAN", y=1000.0, states={"InSmoke"})
        self.assertAlmostEqual(sim_truth.smoke_cover_mult(canadian), sim_truth.SMOKE_COVER_CANADIAN_MULT)
        african = _make_obj(7, obj_type="COMPANY_INFANTRY_AFRICAN", y=1000.0)
        self.assertAlmostEqual(sim_truth.african_open_ground_mult(african), sim_truth.AFRICAN_OPEN_MULT)

        in_brush = _make_obj(5, y=1000.0, health=FULL_HP, max_health=FULL_HP, states={"IsInBrush"})
        weapons.step_turrets(_truth_world({2: p2, 10: tur, 5: in_brush}), 1.0, [in_brush], [tur])
        self.assertEqual(in_brush.health, FULL_HP)

        smoke_tank = _make_obj(
            8,
            obj_type="COMPANY_TANK_BRITISH_MKIV_MALE",
            y=1000.0,
            health=FULL_HP,
            max_health=FULL_HP,
            is_tank=True,
            damage_group="Armor_Tank",
            states={"InSmoke"},
        )
        self.assertEqual(sim_truth.smoke_cover_mult(smoke_tank), 1.0)
        at_gun = _make_obj(
            12,
            owner_id=2,
            team_id=1,
            obj_type="TURRET_FORT_CANNON_GERMAN",
            classification="Building",
            is_turret=True,
            is_at_turret=True,
        )
        weapons.step_turrets(_truth_world({2: p2, 12: at_gun, 8: smoke_tank}), 1.0, [smoke_tank], [at_gun])
        self.assertAlmostEqual(FULL_HP - smoke_tank.health, weapons.FORT_CANNON_DPS, places=5)

        comm_mover = _make_obj(9, states={"WalkingThroughCommunicationTrench", "InCoverRegion", "InSmoke"})
        self.assertEqual(sim_truth.prone_or_cover_region_mult(comm_mover), 1.0)
        self.assertEqual(sim_truth.smoke_cover_mult(comm_mover), 1.0)

    def test_mortar_indirect_weapon_2_brush_and_bunker_hq_suppression_exclusions(self):
        p2 = _make_obj(2, owner_id=2, team_id=1, classification="Player", states={weapons.INDIRECT_WEAPON_2_TECH})
        mortar = _make_obj(
            11,
            owner_id=2,
            team_id=1,
            obj_type="TRENCH_SPUR_MORTAR_GERMAN",
            classification="Building",
            is_mortar_spur=True,
        )
        bunker = _make_obj(20, obj_type="TRENCH_RESERVE_BUNKER", classification="Building", y=2000.0)
        hq = _make_obj(21, obj_type="TRENCH_HQ_TRIANGLE", classification="Building", y=2050.0, states={"HQ"})
        open_tgt = _make_obj(1, y=2000.0, health=FULL_HP, max_health=FULL_HP)
        bunker_tgt = _make_obj(3, y=2050.0, occupied_trench_id=20)
        hq_tgt = _make_obj(4, y=2050.0, occupied_trench_id=21)
        comm_tgt = _make_obj(6, y=2050.0, states={"WalkingThroughCommunicationTrench"})
        brush_tgt = _make_obj(5, y=1000.0, health=FULL_HP, max_health=FULL_HP, states={"IsInBrush"})
        world = _truth_world(
            {2: p2, 11: mortar, 20: bunker, 21: hq, 1: open_tgt, 3: bunker_tgt, 4: hq_tgt, 6: comm_tgt, 5: brush_tgt},
            now=20.0,
        )
        weapons.step_mortars(world, 1.0, [open_tgt, bunker_tgt, hq_tgt, comm_tgt, brush_tgt], [mortar], [])
        self.assertEqual(brush_tgt.health, FULL_HP)
        self.assertAlmostEqual(
            FULL_HP - open_tgt.health, weapons.MORTAR_BASE_DPS * weapons.INDIRECT_WEAPON_2_MULT, places=4
        )
        self.assertIn("UnderSuppression", open_tgt.states)
        self.assertIn("UnderSuppression", comm_tgt.states)
        self.assertNotIn("UnderSuppression", bunker_tgt.states)
        self.assertNotIn("UnderSuppression", hq_tgt.states)

    def test_sniper_assault_12hp_cap_and_smoke_cover(self):
        p1 = _make_obj(100, owner_id=100, team_id=0, classification="Player", states={weapons.SNIPER_TECH})
        p2 = _make_obj(101, owner_id=101, team_id=1, classification="Player")
        tr = _make_obj(20, owner_id=100, team_id=0, obj_type="FIRING_TRENCH_BASIC_00", classification="Building")
        elite = _make_obj(
            1,
            owner_id=100,
            team_id=0,
            obj_type="COMPANY_INFANTRY_BRITISH_ELITE",
            occupied_trench_id=20,
            states={"ManningTrench", "InTrench"},
            next_sniper_inf_at=10.0,
        )
        storm = _make_obj(
            2,
            owner_id=101,
            team_id=1,
            obj_type="COMPANY_INFANTRY_GERMAN_STORMTROOPER",
            y=3000.0,
            health=FULL_HP,
            max_health=FULL_HP,
        )
        weapons.step_snipers(_truth_world({100: p1, 101: p2, 20: tr, 1: elite, 2: storm}, now=10.0), [elite, storm])
        self.assertAlmostEqual(FULL_HP - storm.health, weapons.SOLDIER_HP_ASSAULT, places=5)

        storm_smoke = _make_obj(
            3,
            owner_id=101,
            team_id=1,
            obj_type="COMPANY_INFANTRY_GERMAN_STORMTROOPER",
            y=3000.0,
            health=FULL_HP,
            max_health=FULL_HP,
            states={"InSmoke"},
        )
        elite.next_sniper_inf_at = 20.0
        weapons.step_snipers(
            _truth_world({100: p1, 101: p2, 20: tr, 1: elite, 3: storm_smoke}, now=20.0), [elite, storm_smoke]
        )
        self.assertAlmostEqual(
            FULL_HP - storm_smoke.health, weapons.SOLDIER_HP_ASSAULT * sim_truth.SMOKE_COVER_MULT, places=5
        )

    def test_l2_l3_trenches_not_suppression_immune_and_german_concrete_mortar_300hp(self):
        ger = SimpleNamespace(id=20, faction="Faction2", states=set(tech_levels.LATE_TECHS))
        allies = SimpleNamespace(id=21, faction="Faction1", states=set(tech_levels.LATE_TECHS))
        tr = _make_obj(
            1,
            owner_id=20,
            team_id=1,
            classification="Building",
            obj_type="FIRING_TRENCH_BASIC_00",
            states={"CanGarrison"},
        )
        gmort = _make_obj(2, owner_id=20, team_id=1, classification="Building", obj_type="TRENCH_SPUR_MORTAR_GERMAN")
        amort = _make_obj(3, owner_id=21, team_id=0, classification="Building", obj_type="TRENCH_SPUR_MORTAR_STOKES")
        over_mg = _make_obj(
            4,
            owner_id=21,
            team_id=0,
            classification="Building",
            obj_type="TRENCH_SPUR_MG_VICKERS_01",
            health=800.0,
            max_health=800.0,
        )
        world = SimpleNamespace(objects={1: tr, 2: gmort, 3: amort, 4: over_mg})
        tech_levels.upgrade_starting_works(world, ger)
        tech_levels.upgrade_starting_works(world, allies)
        self.assertEqual(tr.obj_type, "FIRING_TRENCH_ADVANCED")
        self.assertNotIn("SuppressionImmune", tr.states)
        self.assertEqual(
            (gmort.obj_type, gmort.max_health),
            ("TRENCH_SPUR_MORTAR_CONCRETE_GERMAN", sim_truth.GERMAN_CONCRETE_MORTAR_MAX_HEALTH),
        )
        self.assertEqual(
            (amort.obj_type, amort.max_health),
            ("TRENCH_SPUR_MORTAR_CONCRETE_ALLIES", sim_truth.CONCRETE_TURRET_MAX_HEALTH),
        )
        self.assertEqual(
            (over_mg.obj_type, over_mg.health, over_mg.max_health),
            (
                "TRENCH_SPUR_MG_CONCRETE_ALLIES",
                sim_truth.CONCRETE_TURRET_MAX_HEALTH,
                sim_truth.CONCRETE_TURRET_MAX_HEALTH,
            ),
        )
        self.assertIn("SuppressionImmune", gmort.states)
        self.assertEqual(
            sim_truth.xml_structure_max_health("TRENCH_SPUR_OBS_BALLOON_ALLIES"), sim_truth.BALLOON_HP_ALLIES
        )
        self.assertEqual(sim_truth.xml_structure_max_health("TRENCH_SPUR_OBS_BALLOON_CP"), sim_truth.BALLOON_HP_GERMAN)
        self.assertEqual(sim_truth.xml_structure_max_health("GRID_PLACE_BARBWIRE_00"), sim_truth.WIRE_MAX_HEALTH)
        self.assertEqual(
            sim_truth.xml_structure_max_health("COMMUNICATION_TRENCH_TRIANGLE_TEST"), sim_truth.COMM_TRENCH_MAX_HEALTH
        )
        self.assertEqual(sim_truth.xml_structure_max_health("FIRING_TRENCH_BASIC"), sim_truth.FIRING_TRENCH_MAX_HEALTH)
        self.assertEqual(
            sim_truth.xml_structure_max_health("TURRET_FORT_CANNON_ALLIES"), sim_truth.FORT_OR_BUNKER_MAX_HEALTH
        )
        self.assertEqual(
            sim_truth.xml_structure_max_health("TRENCH_SPUR_MG_CONCRETE_ALLIES"), sim_truth.CONCRETE_TURRET_MAX_HEALTH
        )
        self.assertEqual(
            sim_truth.xml_structure_max_health("TRENCH_SPUR_MG_VICKERS"), sim_truth.SPUR_STANDARD_MAX_HEALTH
        )


if __name__ == "__main__":
    unittest.main()
