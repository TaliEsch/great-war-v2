"""Unit tests for XML-verified tactical weapon, cover, and structure truth rules."""

from __future__ import annotations

import importlib.util
import unittest
from types import SimpleNamespace

from tools.sim import earthworks, exam_hooks, replay, sim_truth, tech_levels, weapons
from tools.sim.tests.test_weapons import _make_obj, _make_world

FULL_HP = 300.0
HAS_SIM_RUNTIME = (
    importlib.util.find_spec("sim") is not None and importlib.util.find_spec("sim.attack.world") is not None
)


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

    def test_xml_prices_capacities_vision_and_artillery_arcs(self):
        self.assertEqual(sim_truth.xml_structure_price("FIRING_TRENCH_BASIC"), 2.0)
        self.assertEqual(sim_truth.xml_structure_price("TRENCH_TRIANGLE_TEST"), 20.0)
        self.assertEqual(sim_truth.xml_structure_price("FIRING_TRENCH_ADVANCED"), 30.0)
        self.assertEqual(sim_truth.xml_structure_price("TRENCH_RESERVE_BUNKER"), 100.0)
        self.assertEqual(sim_truth.xml_structure_price("GRID_PLACE_BARBWIRE_00"), 7.0)
        self.assertEqual(sim_truth.xml_structure_price("GRID_PLACE_RAZORWIRE_00"), 15.0)
        self.assertEqual(sim_truth.xml_structure_price("TRENCH_SPUR_OBS_BALLOON_ALLIES"), 150.0)
        self.assertIsNone(sim_truth.xml_structure_price("UNKNOWN_OBJECT"))

        self.assertEqual(
            sim_truth.xml_structure_max_occupation("FIRING_TRENCH_BASIC_00"), sim_truth.FIRING_TRENCH_MAX_OCCUPATION
        )
        self.assertEqual(
            sim_truth.xml_structure_max_occupation("TRENCH_RESERVE_BUNKER"), sim_truth.RESERVE_BUNKER_MAX_OCCUPATION
        )
        self.assertEqual(sim_truth.xml_structure_max_occupation("COMMUNICATION_TRENCH_00"), 0)
        self.assertEqual(sim_truth.xml_structure_max_occupation("TRENCH_SPUR_MG_VICKERS"), 0)
        self.assertIsNone(sim_truth.xml_structure_max_occupation("UNKNOWN_OBJECT"))

        p_tech = _make_obj(10, owner_id=10, classification="Player", states={"TECH_AIRSUP_ObservationTraining"})
        inf = _make_obj(1, owner_id=10, obj_type="COMPANY_INFANTRY_BRITISH")
        raider = _make_obj(2, owner_id=10, obj_type="COMPANY_INFANTRY_BRITISH_RAIDER")
        tank = _make_obj(3, owner_id=10, obj_type="COMPANY_TANK_BRITISH_M4", is_tank=True)
        fighter = _make_obj(4, owner_id=10, obj_type="COMPANY_Aircraft_British_Air_Superiority", is_aircraft=True)
        recon = _make_obj(5, owner_id=10, obj_type="COMPANY_Aircraft_British_Recon", is_aircraft=True)
        bal = _make_obj(
            6,
            owner_id=10,
            classification="Building",
            obj_type="TRENCH_SPUR_OBS_BALLOON_ALLIES",
            is_balloon=True,
            states={"IsDeployed"},
        )
        self.assertEqual(sim_truth.xml_unit_vision_radius(inf, p_tech.states), sim_truth.REVEAL_RIFLE_INFANTRY)
        self.assertEqual(sim_truth.xml_unit_vision_radius(raider, p_tech.states), sim_truth.REVEAL_ASSAULT_INFANTRY)
        self.assertEqual(sim_truth.xml_unit_vision_radius(tank, p_tech.states), sim_truth.REVEAL_TANK)
        self.assertEqual(sim_truth.xml_unit_vision_radius(fighter, p_tech.states), sim_truth.REVEAL_COMBAT_AIRCRAFT)
        self.assertEqual(sim_truth.xml_unit_vision_radius(recon, p_tech.states), sim_truth.REVEAL_RECON_AIRCRAFT)
        self.assertEqual(sim_truth.xml_unit_vision_radius(bal, p_tech.states), sim_truth.REVEAL_BALLOON_CLEAR_TECH)
        self.assertEqual(
            sim_truth.xml_unit_vision_radius(bal, {"TacticalFOWRevealRangeDecrease"}), sim_truth.REVEAL_BALLOON_FOG
        )
        self.assertEqual(
            sim_truth.xml_unit_vision_radius(bal, {"BlizzardFOWRevealRangeDecrease"}), sim_truth.REVEAL_BALLOON_BLIZZARD
        )
        self.assertTrue(sim_truth.is_whippet_tank("COMPANY_TANK_BRITISH_WHIPPET"))

        gun = _make_obj(
            7, owner_id=10, obj_type="TRENCH_ARTILLERY_COMPANY_BRITISH_00", y=7000.0, facing=270.0, is_artillery=True
        )
        self.assertTrue(sim_truth.is_in_artillery_arc(gun, 0.0, 0.0))
        self.assertFalse(sim_truth.is_in_artillery_arc(gun, 6000.0, 7000.0))
        self.assertTrue(sim_truth.is_in_artillery_arc(gun, 0.0, 12000.0, "SIEGE_BARRAGE"))
        self.assertEqual(exam_hooks.firing_sector(gun)["range_u"], sim_truth.HEAVY_ARTY_MAX_RANGE)
        # Non-artillery callers are never restricted by the artillery firing arc.
        self.assertTrue(sim_truth.is_in_artillery_arc(p_tech, 6000.0, 7000.0, "OFFMAP_SMOKE"))
        self.assertTrue(sim_truth.is_in_artillery_arc(inf, 6000.0, 7000.0, "GRENADE"))
        self.assertTrue(sim_truth.is_in_artillery_arc(tank, 6000.0, 7000.0, "TANK_SHOT"))
        self.assertFalse(sim_truth.is_siege_artillery("STRUCTURE_FACTION1_HQ_00_SPAWN_OBJECT"))
        self.assertEqual(
            sim_truth.xml_structure_max_health("STRUCTURE_FACTION1_HQ_00_SPAWN_OBJECT"),
            sim_truth.FORT_OR_BUNKER_MAX_HEALTH,
        )
        # Unset facing=0 (facing_explicit=False) shares south/north default between arc & exam_hooks.
        default_gun = _make_obj(
            8,
            owner_id=10,
            obj_type="TRENCH_ARTILLERY_COMPANY_BRITISH_00",
            y=7000.0,
            facing=0.0,
            facing_explicit=False,
            is_artillery=True,
        )
        self.assertEqual(exam_hooks.firing_sector(default_gun)["fire_bearing_deg"], 270.0)
        self.assertTrue(sim_truth.is_in_artillery_arc(default_gun, 0.0, 0.0))

    def test_earthworks_and_replay_xml_wiring(self):
        comm = _make_obj(1, classification="Building", obj_type="COMMUNICATION_TRENCH_TRIANGLE_TEST")
        earthworks.configure_structure(comm, "COMMUNICATION_TRENCH_TRIANGLE_TEST", 90.0)
        self.assertTrue(comm.is_comm_trench)
        self.assertEqual(comm.damage_group, "Armor_Neutral")
        self.assertEqual(comm.max_occupation, 0)
        self.assertEqual(comm.max_health, sim_truth.COMM_TRENCH_MAX_HEALTH)

        bal = _make_obj(2, classification="Building", obj_type="TRENCH_SPUR_OBS_BALLOON_ALLIES", max_health=999.0)
        earthworks.configure_structure(bal, "TRENCH_SPUR_OBS_BALLOON_ALLIES", 90.0)
        self.assertEqual(bal.max_health, sim_truth.BALLOON_HP_ALLIES)
        self.assertTrue(bal.facing_explicit)

        bunker = _make_obj(3, classification="Building", obj_type="TRENCH_RESERVE_BUNKER")
        earthworks.configure_structure(bunker, "TRENCH_RESERVE_BUNKER", 90.0)
        self.assertEqual(bunker.max_occupation, sim_truth.RESERVE_BUNKER_MAX_OCCUPATION)
        self.assertEqual(bunker.max_health, sim_truth.FORT_OR_BUNKER_MAX_HEALTH)

        lookup = replay.level_zero_lookup(lambda _t, _a: None)
        self.assertEqual(lookup("FIRING_TRENCH_BASIC_00", "TacticalPrice"), 2.0)
        self.assertEqual(lookup("GRID_PLACE_BARBWIRE_00", "TacticalPrice"), 7.0)
        self.assertEqual(lookup("TRENCH_RESERVE_BUNKER", "TacticalPrice"), 100.0)

    def test_step_xml_capture_blocks_tanks_and_captures_both_hqs_when_manning(self):
        hq_a = _make_obj(
            1,
            owner_id=10,
            team_id=0,
            classification="Building",
            obj_type="HQ_A",
            y=8000.0,
            capture_owning_team=0,
            capture_progress=0.0,
            capture_max=240.0,
            occupants=[],
            states={"HQ"},
        )
        hq_b = _make_obj(
            2,
            owner_id=11,
            team_id=1,
            classification="Building",
            obj_type="HQ_B",
            y=-8000.0,
            capture_owning_team=1,
            capture_progress=0.0,
            capture_max=240.0,
            occupants=[],
            states={"HQ"},
        )
        cp = _make_obj(
            3,
            owner_id=11,
            team_id=1,
            classification="Building",
            obj_type="CP_1",
            y=-2000.0,
            capture_owning_team=1,
            capture_progress=0.0,
            capture_max=240.0,
            occupants=[],
            states={"CapturePoint"},
        )
        tank = _make_obj(4, owner_id=10, team_id=0, obj_type="COMPANY_TANK_BRITISH_M4", is_tank=True, y=-2000.0)
        outside = _make_obj(5, owner_id=10, team_id=0, y=-7200.0)
        adj_tr = _make_obj(
            8, owner_id=11, team_id=1, classification="Building", obj_type="FIRING_TRENCH_BASIC", y=-7800.0
        )
        adj_manning = _make_obj(
            9, owner_id=10, team_id=0, y=-7800.0, occupied_trench_id=8, states={"InTrench", "ManningTrench"}
        )
        cap_events: list[tuple] = []
        world = _truth_world({1: hq_a, 2: hq_b, 3: cp, 4: tank, 5: outside, 8: adj_tr, 9: adj_manning})
        world.capture_radius = sim_truth.CP_TRACKING_DISTANCE
        world.on_capture_event = lambda *args: cap_events.append(args)
        sim_truth.step_xml_capture(world, 10.0)
        self.assertEqual(cp.capture_progress, 0.0)
        self.assertEqual(hq_b.capture_progress, 0.0)

        manning = _make_obj(
            6, owner_id=10, team_id=0, y=-8000.0, occupied_trench_id=2, states={"InTrench", "ManningTrench"}
        )
        flag_inf = _make_obj(7, owner_id=10, team_id=0, y=-2000.0)
        world.objects[6] = manning
        world.objects[7] = flag_inf
        sim_truth.step_xml_capture(world, 60.0)
        self.assertGreater(cp.capture_progress, 0.0)
        self.assertEqual(cp.capture_owning_team, 1)
        sim_truth.step_xml_capture(world, 65.0)
        self.assertEqual(cp.capture_owning_team, 0)
        self.assertEqual(hq_b.capture_owning_team, 0)
        self.assertEqual(hq_b.team_id, 0)
        self.assertEqual(hq_b.owner_id, 10)
        self.assertEqual(hq_b.capture_progress, 0.0)

        # Post-capture ticks do not keep firing "Attacking" for the new owner, and recapture works.
        cap_events.clear()
        world.now = 150.0
        sim_truth.step_xml_capture(world, 10.0)
        self.assertFalse(any(ev[0] == hq_b.id and ev[1] == "Attacking" for ev in cap_events))
        manning.valid = False
        recaptor = _make_obj(
            10, owner_id=11, team_id=1, y=-8000.0, occupied_trench_id=2, states={"InTrench", "ManningTrench"}
        )
        world.objects[10] = recaptor
        sim_truth.step_xml_capture(world, 125.0)
        self.assertEqual(hq_b.capture_owning_team, 1)

    def _stub_truth_world_and_objects(self):
        p_a = _make_obj(10, owner_id=10, team_id=0, classification="Player", states={"TECH_AIRSUP_EngineUpgrades"})
        bal = _make_obj(
            20,
            owner_id=10,
            team_id=0,
            classification="Building",
            obj_type="TRENCH_SPUR_OBS_BALLOON_ALLIES",
            health=330.0,
            max_health=330.0,
            is_balloon=True,
            states=set(),
        )
        air = _make_obj(
            30, owner_id=10, team_id=0, obj_type="COMPANY_Aircraft_British_Air_Superiority", is_aircraft=True
        )
        air.despawn_at = 45.0
        comp = _make_obj(40, owner_id=10, team_id=0, x=0.0, y=8950.0)
        comp.order = SimpleNamespace(kind="retreat", target_x=0.0, target_y=8950.0)
        gun = _make_obj(
            50, owner_id=10, team_id=0, obj_type="TRENCH_ARTILLERY_COMPANY_BRITISH_00", y=7000.0, facing=270.0
        )
        objects = {10: p_a, 20: bal, 30: air, 40: comp, 50: gun}
        world = _truth_world(objects, now=10.0)
        world.always_visible = False
        world.metrics = {}
        world.spawn_points = {10: (0.0, 9000.0)}
        world.object_signals = {}
        world.on_capture_event = None
        world.on_state_changed = None
        hooks: list = []
        scheduled: list[dict] = []
        smokes: list[dict] = []
        world.step_physics = lambda _dt: None
        world._step_combat_and_capture = lambda _dt: world.trace.append(("cp_captured", {}))
        world.add_physics_hook = hooks.append
        world.schedule_area_strike = lambda owner_id, kind, x, y, **kw: scheduled.append(
            {"owner_id": owner_id, "kind": kind, "x": x, "y": y, **kw}
        )
        world.add_smoke_zone = lambda owner_id=10, x=0.0, y=0.0, radius=600.0, duration_s=None: smokes.append(
            {"owner_id": owner_id, "x": x, "y": y, "radius": radius, "duration_s": duration_s}
        )
        sim_truth.install_world_truth(world)
        return world, objects, hooks, scheduled, smokes

    def test_install_world_truth_on_stubs(self):
        world, objects, _hooks, scheduled, smokes = self._stub_truth_world_and_objects()
        self.assertEqual(objects[20].max_health, sim_truth.BALLOON_HP_ALLIES)
        world.schedule_area_strike(10, "ROLLING_BARRAGE", 100.0, 200.0, suppress_s=10.0, delay_s=4.5)
        self.assertEqual(scheduled[0]["suppress_s"], sim_truth.ROLLING_SUPPRESS_S)
        self.assertEqual(scheduled[0]["delay_s"], 4.5)
        self.assertNotIn("kw", scheduled[0])
        self.assertTrue(scheduled[1]["creates_smoke"])
        self.assertEqual(scheduled[1]["delay_s"], 4.5)
        world.add_smoke_zone(10, 100.0, 200.0, sim_truth.ROLLING_SMOKE_RADIUS, 30.0)
        self.assertEqual(smokes[0]["duration_s"], sim_truth.ROLLING_SMOKE_DURATION_S)
        self.assertFalse(world.can_see_position(10, 0.0, 0.0))
        # Cached observer list (>=32 objects) invalidates cleanly after HQ ownership flips.
        for idx in range(100, 136):
            world.objects[idx] = _make_obj(idx, owner_id=10, classification="Building", obj_type="FIRING_TRENCH_BASIC")
        hq = _make_obj(
            200,
            owner_id=11,
            team_id=1,
            classification="Building",
            obj_type="HQ_B",
            x=5000.0,
            y=5000.0,
            capture_owning_team=1,
            capture_progress=0.0,
            capture_max=240.0,
            occupants=[],
            states={"HQ"},
        )
        world.objects[200] = hq
        self.assertTrue(world.can_see_position(11, 5000.0, 5000.0))
        self.assertFalse(world.can_see_position(10, 5000.0, 5000.0))
        captor = _make_obj(
            201,
            owner_id=10,
            team_id=0,
            x=5000.0,
            y=5000.0,
            occupied_trench_id=200,
            states={"InTrench", "ManningTrench"},
        )
        world.objects[201] = captor
        sim_truth.step_xml_capture(world, 125.0)
        self.assertEqual(hq.owner_id, 10)
        self.assertFalse(world.can_see_position(11, 5000.0, 5000.0))
        self.assertTrue(world.can_see_position(10, 5000.0, 5000.0))
        world._step_combat_and_capture(1.0)
        self.assertFalse(any(ev[0] == "cp_captured" for ev in world.trace))

    def test_observer_cache_invalidates_after_sniper_elite_promotion(self):
        p_g = _make_obj(
            10, owner_id=10, team_id=1, classification="Player", faction="Faction2", states={weapons.SNIPER_TECH}
        )
        ger = _make_obj(1, owner_id=10, team_id=1, faction="Faction2", obj_type="COMPANY_INFANTRY_GERMAN", x=0.0, y=0.0)
        objs = {10: p_g, 1: ger}
        for idx in range(100, 136):
            objs[idx] = _make_obj(
                idx, owner_id=10, team_id=1, classification="Building", obj_type="FIRING_TRENCH_BASIC"
            )
        world = _truth_world(objs, now=10.0)
        world.always_visible = False
        world.metrics = {}
        world.step_physics = lambda _dt: None
        world._step_combat_and_capture = lambda _dt: None
        sim_truth.install_world_truth(world)
        # Regular German rifleman reveals 4500 u; once promoted to German Elite, XML reveal drops to 4000 u.
        self.assertTrue(world.can_see_position(10, 4200.0, 0.0))
        weapons.ensure_sniper_elites(world, [p_g])
        self.assertIn("GERMAN_ELITE", ger.obj_type.upper())
        self.assertFalse(world.can_see_position(10, 4200.0, 0.0))
        self.assertTrue(world.can_see_position(10, 3900.0, 0.0))

    def test_wrap_host_truth_on_stubs(self):
        world, objects, hooks, _scheduled, _smokes = self._stub_truth_world_and_objects()
        bal, air, comp = objects[20], objects[30], objects[40]

        def untouched():
            return "untouched"

        wrapped_keys: list[str] = []

        def fake_wrap_api(tbl, _ref_to_id):
            wrapped_keys.extend(tbl.keys())
            return tbl

        pgsrv = {
            "Untouched_API": untouched,
            "Can_Ability_Target_Position": lambda *_a: True,
            "Use_Ability_Item_With_Target_Position": lambda *_a: True,
            "Use_Ability_Item_With_No_Target": lambda *_a: True,
            "Create_Reinforcement": lambda *_a, **_kw: 30,
            "Retreat_Company": lambda _ref: None,
        }
        host = SimpleNamespace(
            world=world,
            _pglua_cache={"Libs.PGServer": pgsrv},
            _public_libs={"Libs.PGServer": pgsrv},
            _wrap_api_table=fake_wrap_api,
            _ref_to_id=lambda _v: None,
            obj=lambda oid: objects.get(oid),
        )
        sim_truth.wrap_host_truth(host)
        self.assertIs(pgsrv["Untouched_API"], untouched)
        self.assertNotIn("Untouched_API", wrapped_keys)
        self.assertIn("Get_Company_Reinforcement_Limit", wrapped_keys)
        self.assertEqual(len(wrapped_keys), 6)

        self.assertTrue(pgsrv["Can_Ability_Target_Position"](50, "AREA_BARRAGE", 0.0, 0.0))
        self.assertFalse(pgsrv["Can_Ability_Target_Position"](50, "AREA_BARRAGE", 6000.0, 7000.0))
        self.assertTrue(pgsrv["Can_Ability_Target_Position"](10, "OFFMAP_SMOKE", 6000.0, 7000.0))
        pgsrv["Create_Reinforcement"](10, "COMPANY_Aircraft_British_Air_Superiority", 0.0, 0.0)
        self.assertAlmostEqual(
            air.despawn_at, 10.0 + sim_truth.AIR_SUPERIORITY_FUEL_S + sim_truth.AIR_ENGINE_UPGRADE_BONUS_S
        )
        self.assertTrue(pgsrv["Use_Ability_Item_With_No_Target"](20, "BALLOON_DEPLOY"))
        self.assertNotIn("IsDeployed", bal.states)
        self.assertFalse(pgsrv["Use_Ability_Item_With_No_Target"](20, "BALLOON_DEPLOY"))
        pgsrv["Retreat_Company"](40)
        self.assertEqual((comp.order.target_x, comp.order.target_y), (0.0, 9000.0))
        world.now = 16.0
        for hook in hooks:
            hook(world, 0.5)
        self.assertIn("IsDeployed", bal.states)
        self.assertFalse(comp.valid)

        lazy_pgsrv = dict(pgsrv)
        lazy_pgsrv["Can_Ability_Target_Position"] = lambda *_a: True
        lazy_host = SimpleNamespace(
            world=world,
            _pglua_cache={},
            _build_pgserver_lib=lambda: lazy_pgsrv,
            obj=lambda oid: objects.get(oid),
        )
        sim_truth.wrap_host_truth(lazy_host)
        built = lazy_host._build_pgserver_lib()
        self.assertFalse(built["Can_Ability_Target_Position"](50, "AREA_BARRAGE", 6000.0, 7000.0))


@unittest.skipUnless(HAS_SIM_RUNTIME, "requires private sim.attack runtime")
class SimTruthRealRuntimeTest(unittest.TestCase):
    def _build_real_world_and_host(self):
        world_mod = importlib.import_module("sim.attack.world")
        host_mod = importlib.import_module("sim.attack.host")
        paths_mod = importlib.import_module("sim.core.paths")
        world = world_mod.BattlefieldWorld(enable_combat=True, always_visible=False)
        p_a = world.add_player(name="ALLIES", team_id=0, faction="Faction1", is_human=False, currency=1000.0)
        p_g = world.add_player(name="GERMAN", team_id=1, faction="Faction2", is_human=True, currency=1000.0)
        world.spawn_points[p_a.id] = (0.0, 9000.0)
        world.spawn_points[p_g.id] = (0.0, -9000.0)
        world.add_trench(
            name="HQ_A",
            obj_type="STRUCTURE_FACTION1_HQ_00_SPAWN_OBJECT",
            owner_id=p_a.id,
            x=0.0,
            y=8000.0,
            max_occupation=2,
            is_hq=True,
        )
        hq_g = world.add_trench(
            name="HQ_G",
            obj_type="STRUCTURE_FACTION2_HQ_00_SPAWN_OBJECT",
            owner_id=p_g.id,
            x=0.0,
            y=-8000.0,
            max_occupation=2,
            is_hq=True,
        )
        cp = world.add_trench(
            name="CP_1",
            obj_type="CAPTURE_POINT_GERMAN_01",
            owner_id=p_g.id,
            x=0.0,
            y=-2000.0,
            max_occupation=0,
            is_capture_point=True,
        )
        sim_truth.install_world_truth(world)
        host = host_mod.SimulationHost(world, paths=paths_mod.SimPaths.default(), seed=1234)
        sim_truth.wrap_host_truth(host)
        world.begin_battle_phase()
        return world_mod, world, host, p_a, p_g, hq_g, cp

    def test_real_world_whippet_instance_scope_and_hq_capture(self):
        world_mod, world, _host, p_a, p_g, hq_g, cp = self._build_real_world_and_host()
        tr = world.add_trench(
            name="TR_G", obj_type="FIRING_TRENCH_BASIC_00", owner_id=p_g.id, x=2000.0, y=-2000.0, max_occupation=2
        )
        def_inf = world.add_company(
            obj_type="COMPANY_INFANTRY_GERMAN", owner_id=p_g.id, x=2000.0, y=-2000.0, trench_id=tr.id
        )
        world.add_company(obj_type="COMPANY_TANK_BRITISH_WHIPPET", owner_id=p_a.id, x=2000.0, y=-1000.0)
        hp0 = def_inf.health
        world.advance_physics(2.0, dt=0.5)
        self.assertEqual(def_inf.health, hp0)
        self.assertEqual(cp.capture_progress, 0.0)

        plain_world = world_mod.BattlefieldWorld(enable_combat=True, always_visible=True)
        pa2 = plain_world.add_player(name="A", team_id=0, faction="Faction1", is_human=False, currency=1000.0)
        pg2 = plain_world.add_player(name="G", team_id=1, faction="Faction2", is_human=True, currency=1000.0)
        tr2 = plain_world.add_trench(
            name="TR2", obj_type="FIRING_TRENCH_BASIC_00", owner_id=pg2.id, x=0.0, y=0.0, max_occupation=2
        )
        inf2 = plain_world.add_company(
            obj_type="COMPANY_INFANTRY_GERMAN", owner_id=pg2.id, x=0.0, y=0.0, trench_id=tr2.id
        )
        plain_world.add_company(obj_type="COMPANY_TANK_BRITISH_WHIPPET", owner_id=pa2.id, x=0.0, y=800.0)
        plain_world.begin_battle_phase()
        plain_hp0 = inf2.health
        plain_world.advance_physics(2.0, dt=0.5)
        self.assertLess(inf2.health, plain_hp0)

        atk_inf = world.add_company(
            obj_type="COMPANY_INFANTRY_BRITISH", owner_id=p_a.id, x=hq_g.x, y=hq_g.y, trench_id=hq_g.id
        )
        atk_inf.states.add("ManningTrench")
        world.advance_physics(125.0, dt=1.0)
        self.assertEqual(hq_g.capture_owning_team, p_a.team_id)

    def test_real_host_pgserver_truth_wrappers(self):
        _world_mod, world, host, p_a, _p_g, _hq_g, _cp = self._build_real_world_and_host()
        pgsrv = host._pglua_cache["Libs.PGServer"]
        self.assertEqual(
            host.lua.eval("function(f) return type(f) end")(pgsrv["Can_Ability_Target_Position"]), "function"
        )
        gun = world.add_artillery(
            name="GUN_A", obj_type="TRENCH_ARTILLERY_COMPANY_BRITISH_00", owner_id=p_a.id, x=0.0, y=7000.0
        )
        gun.facing = 270.0
        self.assertTrue(pgsrv["Can_Ability_Target_Position"](host.ref(gun.id), "AREA_BARRAGE", 0.0, 0.0))
        self.assertFalse(pgsrv["Can_Ability_Target_Position"](host.ref(gun.id), "AREA_BARRAGE", 7000.0, 7000.0))
        bal = world.add_balloon(
            name="BAL_A", obj_type="TRENCH_SPUR_OBS_BALLOON_ALLIES", owner_id=p_a.id, x=0.0, y=6000.0
        )
        bal.states.discard("IsDeployed")
        self.assertTrue(pgsrv["Use_Ability_Item_With_No_Target"](host.ref(bal.id), "BALLOON_DEPLOY"))
        self.assertNotIn("IsDeployed", bal.states)
        self.assertFalse(pgsrv["Use_Ability_Item_With_No_Target"](host.ref(bal.id), "BALLOON_DEPLOY"))
        world.advance_physics(6.0, dt=0.5)
        self.assertIn("IsDeployed", bal.states)

        p_a.states.add("TECH_AIRSUP_FlightTech_1")
        air_ref = pgsrv["Create_Reinforcement"](host.ref(p_a.id), "COMPANY_Aircraft_British_Air_Superiority", 0.0, 0.0)
        air_obj = host.obj(air_ref)
        self.assertIsNotNone(air_obj)
        self.assertGreaterEqual(air_obj.despawn_at - world.now, sim_truth.AIR_SUPERIORITY_FUEL_S - 0.5)

        ret_inf = world.add_company(obj_type="COMPANY_INFANTRY_BRITISH", owner_id=p_a.id, x=0.0, y=8920.0)
        pgsrv["Retreat_Company"](host.ref(ret_inf.id))
        world.advance_physics(2.0, dt=0.5)
        self.assertFalse(ret_inf.valid)

    def test_real_host_user_require_is_non_caching_like_game_sandbox(self):
        _world_mod, _world, host, _p_a, _p_g, _hq_g, _cp = self._build_real_world_and_host()
        distinct, leaked = host.lua.eval(
            """function(env)
                local a = env.require('AI.Commander.V2_BattleCmd_Takeover')
                a._non_cache_probe = 777
                local b = env.require('AI.Commander.V2_BattleCmd_Takeover')
                return a ~= b, b._non_cache_probe == nil
            end"""
        )(host._user_env)
        self.assertTrue(distinct)
        self.assertTrue(leaked)


class NonCachingUserRequireUnitTest(unittest.TestCase):
    def test_wrap_host_truth_disables_user_cache_and_rebinds_user_env_require(self):
        loads = []
        cache: dict[str, object] = {}

        def fake_user_require(name: str):
            if name in cache:
                return cache[name]
            tbl = {"id": len(loads) + 1}
            loads.append(name)
            cache[name] = tbl
            return tbl

        user_env: dict[str, object] = {"require": fake_user_require}
        host = SimpleNamespace(
            world=SimpleNamespace(),
            _user_require=fake_user_require,
            _user_cache=cache,
            _user_env=user_env,
        )
        sim_truth.wrap_host_truth(host)
        first = host._user_env["require"]("V2.Core")
        second = host._user_env["require"]("V2.Core")
        self.assertIsNot(first, second)
        self.assertEqual(loads, ["V2.Core", "V2.Core"])


if __name__ == "__main__":
    unittest.main()
