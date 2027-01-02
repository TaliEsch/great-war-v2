"""Unit and standing integration tests for `tools.sim.opponents` (21 fair practice opponents)."""

from __future__ import annotations

import importlib.util
import unittest
from dataclasses import replace
from types import SimpleNamespace

from tools.sim import attack_ab, opponents, real_maps, tech_levels, weapons

HAS_SIM_RUNTIME = (
    importlib.util.find_spec("sim") is not None and importlib.util.find_spec("sim.attack.world") is not None
)


THREE_FLAG_COUNT = 3


class OpponentsRosterAndPhysicsUnitTest(unittest.TestCase):
    def test_roster_has_all_12_player_scripts_and_all_10_red_team_exploits(self):
        players = [c for c in opponents.ALL_OPPONENT_CLASSES if c.source == "players"]
        red_team = [c for c in opponents.ALL_OPPONENT_CLASSES if c.source == "red_team"]
        self.assertEqual(len(players), 12)
        self.assertEqual(len(red_team), 9)
        self.assertEqual(len(opponents.OPPONENT_NAMES), 21)
        covered_rt = {rid for c in opponents.ALL_OPPONENT_CLASSES for rid in c.red_team_ids}
        self.assertEqual(covered_rt, set(range(1, 11)))
        self.assertEqual(len(opponents.list_opponents("attacker")), 13)
        self.assertEqual(len(opponents.list_opponents("defender")), 8)
        self.assertEqual(opponents.make_opponent("V and depth").name, "v_and_depth")
        self.assertEqual(opponents.make_opponent("edge and forest").name, "edge_and_forest")
        self.assertEqual(len(opponents.DAILY_FIVE), 5)
        with self.assertRaises(KeyError):
            opponents.make_opponent("nonexistent_opponent")

    def test_six_real_maps_load_with_terrain_features_and_jobs_summary(self):
        self.assertGreaterEqual(len(opponents.REAL_MAPS), 6)
        has_wooded = has_streams = has_three = 0
        for mid in opponents.REAL_MAPS:
            bm = real_maps.load_battlefield_map(mid)
            self.assertGreaterEqual(len(bm.north_flags), 2)
            self.assertGreaterEqual(len(bm.south_flags), 2)
            has_three += int(len(bm.north_flags) == THREE_FLAG_COUNT and len(bm.south_flags) == THREE_FLAG_COUNT)
            has_wooded += int(any(w.blocking for w in bm.woods))
            has_streams += int(bool(bm.streams))
        self.assertGreaterEqual(has_wooded, 4)
        self.assertGreaterEqual(has_streams, 3)
        self.assertGreaterEqual(has_three, 1)

        jobs = opponents.build_jobs(opponents.SuiteConfig(opponents=opponents.DAILY_FIVE, pairs_per_level=1))
        self.assertEqual(len(jobs), 50)
        self.assertEqual(opponents.main(["--list"]), 0)
        sample = [
            {
                "opponent": "head_on_then_flank",
                "display_name": "head-on then flank",
                "source": "players",
                "red_team_ids": (),
                "opponent_role": "attacker",
                "v2_role": "defender",
                "tech_level": "early",
                "verdict": "v2_win",
                "v2_companies_lost": 2,
                "opp_companies_lost": 15,
                "v2_in_trench_pct": 90.0,
                "flags_retaken": 1,
                "proof_ok": True,
                "elapsed_wall_s": 1.2,
                "lua_errors": 0,
            }
        ]
        summary = opponents.summarize_results(sample)
        self.assertEqual(summary["total_battles"], 1)
        self.assertEqual(summary["opponents"]["head_on_then_flank"]["v2_win_pct"], 100.0)

    def test_forest_hiding_conceals_from_balloons_and_distant_ground_but_not_close_scout_or_aircraft(self):
        wood = real_maps.WoodCopse(0.0, 0.0, 650.0, True)
        bmap = replace(
            real_maps.load_battlefield_map("provins-d2"),
            map_id="test-wood",
            woods=(wood,),
            elevation_points=(),
        )
        balloon = SimpleNamespace(
            id=1,
            valid=True,
            owner_id=10,
            classification="Building",
            obj_type="BALLOON",
            x=0.0,
            y=3000.0,
            is_aircraft=False,
            is_balloon=True,
            is_artillery=False,
            is_turret=False,
            states={"IsDeployed"},
        )
        distant_inf = SimpleNamespace(
            id=2,
            valid=True,
            owner_id=10,
            classification="Company",
            obj_type="COMPANY_INFANTRY_FRENCH",
            x=0.0,
            y=1800.0,
            is_aircraft=False,
            is_balloon=False,
            is_artillery=False,
            is_turret=False,
            states=set(),
        )
        world = SimpleNamespace(
            objects={1: balloon, 2: distant_inf},
            always_visible=False,
            vision_radius=3200.0,
            hq_vision_radius=2400.0,
            balloon_vision_radius=12000.0,
            spur_vision_radius=4800.0,
            add_physics_hook=lambda _fn: None,
            is_los_blocked_by_smoke=lambda *_a, **_kw: False,
            can_see_position=lambda *_a: True,
        )
        real_maps.install_terrain_physics(world, bmap)
        opponents.install_forest_hiding(world, bmap, enabled=True)
        self.assertFalse(world.can_see_position(10, 0.0, 0.0))
        self.assertTrue(world.is_los_blocked_by_smoke(0.0, 1800.0, 0.0, 0.0, False))
        self.assertTrue(world.can_see_position(10, 2000.0, 0.0))
        distant_inf.y = 600.0
        self.assertTrue(world.can_see_position(10, 0.0, 0.0))
        self.assertFalse(world.is_los_blocked_by_smoke(0.0, 600.0, 0.0, 0.0, False))
        distant_inf.y = 3000.0
        self.assertFalse(world.can_see_position(10, 0.0, 0.0))
        world.objects[3] = SimpleNamespace(
            id=3,
            valid=True,
            owner_id=10,
            classification="Company",
            obj_type="COMPANY_AIRCRAFT_FRENCH_RECON",
            x=0.0,
            y=3000.0,
            is_aircraft=True,
            is_balloon=False,
            is_artillery=False,
            is_turret=False,
            states=set(),
        )
        # XML RevealRadius for Recon aircraft is 2000 u: concealed at 3000 u, revealed at 1500 u.
        self.assertFalse(world.can_see_position(10, 0.0, 0.0))
        world.objects[3].y = 1500.0
        self.assertTrue(world.can_see_position(10, 0.0, 0.0))


@unittest.skipUnless(HAS_SIM_RUNTIME, "requires private sim.attack runtime")
class OpponentsRealSimIntegrationTest(unittest.TestCase):
    def test_two_company_trench_capacity_and_mg_180_flip(self):
        rt = attack_ab.load_sim_runtime()
        paths = attack_ab.configure_sim_paths(rt.paths_cls, attack_ab.REPO_LUA, None)
        spec = rt.scen_mod.AttackScenarioSpec(
            scenario_id="test_cap",
            seed=123,
            archetype="fortified_wire_belt",
            battle_duration_s=60.0,
            prebattle_offset_s=0.0,
            ai_currency=900.0,
            ai_regular_stock=24,
            ai_stormtrooper_stock=4,
            ai_tank_stock=3,
            ai_heavy_arty_count=2,
            ai_light_arty_count=2,
            has_ai_balloon=True,
            has_late_war_tech=True,
            weak_flank="none",
            wire_density="light",
            use_razorwire=False,
            concrete_turrets=False,
            has_at_turret=False,
            has_decoy_rear_turret=False,
            enemy_air_missions=False,
            enemy_arty_interval_s=1e9,
            always_visible=False,
            vision_radius=3200.0,
            ai_researched_techs=tech_levels.LATE_TECHS,
            enemy_researched_techs=tech_levels.LATE_TECHS,
        )
        h = rt.scen_mod.build_attack_world(
            spec, difficulty=2, apply_stock_difficulty_cheats=False, enable_reserve_shift=False
        )
        w = h.world
        bmap = real_maps.load_battlefield_map("provins-d2")
        host = opponents.make_fair_host(
            rt, w, paths=paths, seed=123, extra_user_paths=[paths.v2_lua], trench_max_occupation=2
        )
        def_pl = h.human_player
        def_pl.currency = 900.0
        tech_levels.apply_side_techs(def_pl, tech_levels.SIDE_PROFILES["late"])
        def_pl.attributes = opponents.make_unit_attrs(def_pl.faction, tech_levels.SIDE_PROFILES["late"])
        api = opponents.OpponentAPI(
            opponents.SideContext(w, def_pl.id, "defender", tech_levels.SIDE_PROFILES["late"], bmap),
            host,
            paths=paths,
        )
        tid = api.dig_trench(0.0, -4000.0)
        self.assertIsNotNone(tid)
        self.assertEqual(w.objects[tid].max_occupation, 2)
        c1 = api.deploy_company("regular", 0.0, -4000.0, trench_id=tid)
        c2 = api.deploy_company("regular", 0.0, -4000.0, trench_id=tid)
        c3 = api.deploy_company("regular", 0.0, -4000.0, trench_id=tid)
        self.assertEqual(w.objects[c1].occupied_trench_id, tid)
        self.assertEqual(w.objects[c2].occupied_trench_id, tid)
        self.assertIsNone(w.objects[c3].occupied_trench_id)
        bid = api.dig_bunker(2000.0, -5000.0)
        self.assertEqual(w.objects[bid].max_occupation, 5)
        mg_id = api.dig_mg(1000.0, -4000.0, fire_bearing_deg=90.0)
        self.assertAlmostEqual(weapons.weapon_fire_bearing_deg(w.objects[mg_id]), 90.0)
        self.assertTrue(weapons.in_firing_arc(w.objects[mg_id], 1000.0, -1000.0))
        self.assertFalse(weapons.in_firing_arc(w.objects[mg_id], 1000.0, -6000.0))

    def test_fair_battle_repeatability_and_new_commander_support(self):
        cfg = opponents.BattleConfig(
            opponent_name="head_on_then_flank",
            tech_level="early",
            map_id="provins-d2",
            seed=19150422,
            v2_faction="Faction2",
            v2_cmd="new",
            duration_s=60.0,
        )
        r1 = opponents.run_battle(cfg)
        r2 = opponents.run_battle(cfg)
        self.assertEqual(r1.lua_errors, 0)
        self.assertEqual(r1.v2_supply_start, r1.opp_supply_start)
        self.assertEqual(r1.boot_kind, "v2_new")
        self.assertGreater(r1.fog_checks, 0)
        d1, d2 = r1.to_dict(), r2.to_dict()
        d1.pop("elapsed_wall_s")
        d2.pop("elapsed_wall_s")
        self.assertEqual(d1, d2)

        res = opponents.run_baseline(
            opponents.SuiteConfig(
                opponents=("v_and_depth",),
                levels=("early",),
                maps=("provins-d2",),
                pairs_per_level=1,
                duration_s=45.0,
                v2_cmd="old",
            )
        )
        self.assertEqual(res["meta"]["completed"], 2)
        self.assertEqual(res["summary"]["lua_errors"], 0)


if __name__ == "__main__":
    unittest.main()
