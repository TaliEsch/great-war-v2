"""Unit and standing integration tests for `tools.sim.opponents` (21 fair practice opponents)."""

from __future__ import annotations

import importlib.util
import random
import unittest
from collections import defaultdict
from dataclasses import replace
from types import SimpleNamespace

from tools.sim import attack_ab, opponents, real_maps, sim_truth, tech_levels, weapons
from tools.sim.opponents import api as opp_api_mod
from tools.sim.opponents import runner as opp_runner

HAS_SIM_RUNTIME = (
    importlib.util.find_spec("sim") is not None and importlib.util.find_spec("sim.attack.world") is not None
)


THREE_FLAG_COUNT = 3
TWENTY_ONE_OPPONENTS = 21
TWO_OCC = 2
SMOKE_TIMESTAMPS = (5.0, 35.0, 70.0, 300.0)


def _mk_work(oid, team, xy, flags=(False,) * 6, occ_links=(0, 0, ())):
    return opp_api_mod.WorkView(oid, team, xy[0], xy[1], *flags, occ_links[0], occ_links[1], occ_links[2])


def _mk_unit(oid, xy, *, trench_id=None, is_tank=False, is_balloon=False):
    return opp_api_mod.UnitView(
        oid, xy[0], xy[1], 0.9, trench_id, is_tank, False, is_balloon, False, False, False, False, False
    )


def _replace_ns(ns, **updates):
    data = dict(vars(ns))
    data.update(updates)
    return SimpleNamespace(**data)


class _StubOrder:
    def __init__(self, **kw):
        self.__dict__.update(kw)


class _StubWorld:
    def __init__(self, bmap, *, forest_hiding=True):
        self.now = 10.0
        self.objects = {}
        self.metrics = {}
        self.trace = []
        self.always_visible = False
        self.balloon_vision_radius = 12000.0
        self.on_capture_event = None
        self.local_ai_player_id = None
        self._hooks = []
        self._smoke_zones = []
        real_maps.install_terrain_physics(self, bmap, forest_hiding=forest_hiding)
        sim_truth.install_world_truth(self)

    def step_physics(self, *_a, **_kw):
        return None

    def _step_combat_and_capture(self, *_a, **_kw):
        return None

    def add_physics_hook(self, fn):
        self._hooks.append(fn)

    def is_los_blocked_by_smoke(self, *_a, **_kw):
        return False

    def can_see_position(self, *_a):
        return True

    def record(self, kind, **data):
        self.trace.append(SimpleNamespace(t=self.now, kind=kind, data=data))


class _StubIntel:
    def __init__(self, role):
        self._role = role
        self._team = 0 if role == "attacker" else 1
        self._enemy_team = 1 - self._team
        y_hq = 6000.0 if role == "attacker" else -6000.0
        y_tr = 2200.0 if role == "attacker" else -3500.0
        y_en = -3600.0 if role == "attacker" else 3600.0
        hq_flags = (False, False, False, False, False, False)
        cp_flags = (True, False, False, False, False, False)
        tr_flags = (False, True, False, False, False, False)
        wire_flags = (False, False, False, True, False, False)
        mg_flags = (False, False, False, False, True, False)
        self._hq = _mk_work(1, self._team, (0.0, y_hq), hq_flags, (2, 0, ()))
        self._ehq = _mk_work(2, self._enemy_team, (0.0, -y_hq), hq_flags, (2, 0, ()))
        self._north_cps = [
            _mk_work(10, 0, (-4000.0, 4200.0), cp_flags),
            _mk_work(11, 0, (4000.0, 4200.0), cp_flags),
        ]
        self._south_cps = [
            _mk_work(20, 1, (-4000.0, -4200.0), cp_flags),
            _mk_work(21, 1, (4000.0, -4200.0), cp_flags),
        ]
        t1 = _mk_work(30, self._team, (-2000.0, y_tr), tr_flags, (2, 1, (31,)))
        t2 = _mk_work(31, self._team, (2000.0, y_tr), tr_flags, (2, 0, (30,)))
        self._works = {w.id: w for w in (self._hq, self._ehq, *self._north_cps, *self._south_cps, t1, t2)}
        self._enemy_works = [
            _mk_work(40, self._enemy_team, (-4000.0, y_en), tr_flags, (2, 0, ())),
            _mk_work(41, self._enemy_team, (-4000.0, y_en * 0.85), mg_flags),
            _mk_work(42, self._enemy_team, (-3600.0, y_en * 0.92), wire_flags),
        ]
        self._cos = [
            _mk_unit(100 + i, (-3000.0 + i * 1500.0, y_tr), trench_id=30 if i == 0 else None) for i in range(4)
        ]
        self._enemies = [
            _mk_unit(200, (-4000.0, -3800.0 if role == "attacker" else -3000.0)),
            _mk_unit(201, (0.0, -5000.0 if role == "attacker" else 5000.0), is_balloon=True),
        ]

    def map_bounds(self):
        return ((-8000.0, -8000.0), (8000.0, 8000.0))

    def woods(self):
        return (real_maps.WoodCopse(-3800.0, -2500.0, 600.0, True), real_maps.WoodCopse(3800.0, 1200.0, 600.0, False))

    def my_hq(self):
        return self._hq

    def enemy_hq(self):
        return self._ehq

    def all_cps(self):
        return self._north_cps + self._south_cps

    def my_side_cps(self):
        return self._north_cps if self._role == "attacker" else self._south_cps

    def enemy_side_cps(self):
        return self._south_cps if self._role == "attacker" else self._north_cps

    def my_companies(self):
        return list(self._cos)

    def my_trenches(self):
        return [self._works[30], self._works[31]]

    def visible_enemies(self):
        return list(self._enemies)

    def remembered_enemies(self, max_age_s=45.0):
        return [(1.0, self._enemies[0])] if max_age_s > 0.0 else []

    def visible_enemy_artillery(self):
        return []

    def revealed_works(self):
        return list(self._enemy_works)

    def work_by_id(self, oid):
        return self._works.get(oid)

    def my_artillery(self):
        return [
            opp_api_mod.ArtilleryView(50, 0.0, 6500.0, True, True),
            opp_api_mod.ArtilleryView(51, 500.0, 7000.0, False, True),
        ]

    def team_id(self):
        return self._team

    def supply(self):
        return 850.0

    def population(self):
        return len(self._cos)

    def max_population(self):
        return 28

    def tech_tier(self):
        return "late"

    def has_tech(self, _name):
        return True


class _StubOpponentAPI:
    def __init__(self, role):
        self.intel = _StubIntel(role)
        self.action_log = defaultdict(int)
        self._next_id = 500

    def _alloc(self, key, x=0.0, y=0.0):
        self._next_id += 1
        self.action_log[key] += 1
        tr_flags = (False, True, False, False, False, False)
        self.intel._works[self._next_id] = _mk_work(
            self._next_id, self.intel.team_id(), (float(x), float(y)), tr_flags, (2, 0, ())
        )
        return self._next_id

    def dig_trench(self, x, y, **_kw):
        return self._alloc("trenches_dug", x, y)

    def dig_bunker(self, x, y, **_kw):
        return self._alloc("bunkers_dug", x, y)

    def dig_comm(self, x, y, **_kw):
        return self._alloc("comms_dug", x, y)

    def dig_wire(self, x, y, **_kw):
        return self._alloc("wires_dug", x, y)

    def dig_mg(self, x, y, **_kw):
        return self._alloc("mgs_dug", x, y)

    def dig_mortar(self, x, y, **_kw):
        return self._alloc("mortars_dug", x, y)

    def dig_light_arty(self, x, y):
        return self._alloc("light_arty_dug", x, y)

    def dig_heavy_arty(self, x, y):
        return self._alloc("heavy_arty_dug", x, y)

    def connect_trenches(self, _a, _b):
        return True

    def auto_connect_nearby_trenches(self, **_kw):
        return 1

    def forfeit_starting_artillery(self):
        self.action_log["arty_forfeited"] += 4
        return 4

    def deploy_company(self, kind, x, y, **_kw):
        cid = self._alloc("deployed", x, y)
        if kind == "tank":
            self.action_log["tanks_deployed"] += 1
        self.intel._cos.append(_mk_unit(cid, (float(x), float(y)), is_tank=(kind == "tank")))
        return cid

    def reinforce(self, _kind, x, y):
        return self._alloc("reinforced", x, y)

    def launch_air(self, _role, x, y):
        return self._alloc("air_sorties", x, y)

    def fire_suppression(self, _x, _y):
        self.action_log["fire_suppression"] += 1
        return True

    def fire_heavy(self, _x, _y):
        self.action_log["fire_heavy"] += 1
        return True

    def fire_smoke(self, _x, _y):
        self.action_log["fire_smoke"] += 1
        return True

    def fire_rolling(self, _x, _y, **_kw):
        self.action_log["fire_rolling"] += 1
        return True

    def order_move(self, _cid, _x, _y, **_kw):
        self.action_log["orders"] += 1
        return True

    def order_attack_pos(self, _cid, _x, _y):
        self.action_log["orders"] += 1
        return True

    def order_attack_obj(self, _cid, _tid):
        self.action_log["orders"] += 1
        return True

    def order_garrison(self, _cid, _tid):
        self.action_log["orders"] += 1
        return True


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

    def test_forest_hiding_enabled_and_disabled_under_sim_truth(self):
        wood = real_maps.WoodCopse(0.0, 0.0, 650.0, True)
        bmap = replace(
            real_maps.load_battlefield_map("provins-d2"),
            map_id="test-wood",
            woods=(wood,),
            elevation_points=(),
        )
        world = _StubWorld(bmap, forest_hiding=True)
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
        world.objects = {1: balloon, 2: distant_inf}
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

        # With forest_hiding=False under sim_truth, distant ground & balloons see through woods and LOS is unblocked.
        no_hide = _StubWorld(bmap, forest_hiding=False)
        no_hide.objects = {1: balloon, 2: _replace_ns(distant_inf, y=1800.0)}
        self.assertTrue(no_hide.can_see_position(10, 0.0, 0.0))
        self.assertFalse(no_hide.is_los_blocked_by_smoke(0.0, 1800.0, 0.0, 0.0, False))

    def test_fog_intel_concealment_and_order_attack_obj_rejects_unseen_targets(self):
        wood = real_maps.WoodCopse(0.0, 0.0, 650.0, True)
        bmap = replace(
            real_maps.load_battlefield_map("provins-d2"),
            map_id="test-fog",
            woods=(wood,),
            elevation_points=(),
        )
        world = _StubWorld(bmap, forest_hiding=True)
        p1 = SimpleNamespace(
            id=10,
            valid=True,
            team_id=0,
            faction="Faction1",
            currency=850.0,
            population=1,
            states=set(),
            classification="Player",
            obj_type="PLAYER",
            owner_id=10,
            is_aircraft=False,
            is_balloon=False,
            is_tank=False,
            is_artillery=False,
            is_turret=False,
        )
        p2 = _replace_ns(p1, id=20, team_id=1, faction="Faction2", population=2, owner_id=20)
        my_co = SimpleNamespace(
            id=101,
            valid=True,
            owner_id=10,
            team_id=0,
            classification="Company",
            obj_type="COMPANY_INFANTRY_FRENCH",
            x=0.0,
            y=1800.0,
            health=100.0,
            max_health=100.0,
            occupied_trench_id=None,
            order=None,
            formation="Skirmish",
            is_tank=False,
            is_artillery=False,
            is_aircraft=False,
            is_balloon=False,
            suppressed_until=0.0,
            states=set(),
        )
        hidden_wood = _replace_ns(
            my_co,
            id=201,
            owner_id=20,
            team_id=1,
            obj_type="COMPANY_INFANTRY_GERMAN",
            x=0.0,
            y=0.0,
            states={"IsInBrush"},
        )
        fogged_en = _replace_ns(hidden_wood, id=202, x=0.0, y=-7000.0, states=set())
        visible_en = _replace_ns(hidden_wood, id=203, x=2000.0, y=1800.0, states=set())
        world.objects = {o.id: o for o in (p1, p2, my_co, hidden_wood, fogged_en, visible_en)}
        stub_host = SimpleNamespace(
            _pglua_cache={
                "Libs.PGServer": {
                    "Request_Create_Structure": lambda *_a: (None, "err"),
                    "Create_Reinforcement": lambda *_a: None,
                    "Use_Ability_Item_With_Target_Position": lambda *_a: False,
                }
            }
        )
        ctx = opponents.SideContext(world, 10, "attacker", tech_levels.SIDE_PROFILES["middle"], bmap)
        api = opponents.OpponentAPI(ctx, stub_host, order_cls=_StubOrder)
        self.assertEqual([u.id for u in api.intel.visible_enemies()], [203])
        self.assertFalse(api.order_attack_obj(101, 201))
        self.assertFalse(api.order_attack_obj(101, 202))
        self.assertIsNone(my_co.order)
        self.assertTrue(api.order_attack_obj(101, 203))
        self.assertEqual(my_co.order.target_id, 203)

    def test_hq_capture_detection_under_sim_truth_and_verdict_classification(self):
        bmap = real_maps.load_battlefield_map("provins-d2")
        world = _StubWorld(bmap)
        att_pl = SimpleNamespace(id=1, team_id=0, faction="Faction1")
        def_pl = SimpleNamespace(id=2, team_id=1, faction="Faction2")
        ai_hq = SimpleNamespace(
            id=10,
            valid=True,
            owner_id=1,
            team_id=0,
            faction="Faction1",
            capture_owning_team=0,
            capture_progress=0.0,
            capture_max=10.0,
            x=0.0,
            y=5000.0,
            occupants=[],
            states={"HQ"},
        )
        enemy_hq = _replace_ns(
            ai_hq,
            id=11,
            owner_id=2,
            team_id=1,
            faction="Faction2",
            capture_owning_team=1,
            y=-5000.0,
            occupants=[30],
        )
        captor = SimpleNamespace(
            id=30,
            valid=True,
            owner_id=1,
            team_id=0,
            faction="Faction1",
            classification="Company",
            obj_type="COMPANY_INFANTRY_FRENCH",
            x=0.0,
            y=-5000.0,
            occupied_trench_id=11,
            is_tank=False,
            is_artillery=False,
            is_aircraft=False,
            states=set(),
        )
        world.objects = {10: ai_hq, 11: enemy_hq, 30: captor}
        ctx = {"handles": SimpleNamespace(ai_hq=ai_hq, enemy_hq=enemy_hq), "att_pl": att_pl, "def_pl": def_pl}
        self.assertEqual(opp_runner._check_hq_captures(ctx), (False, False))
        sim_truth.step_xml_capture(world, dt=10.0)
        self.assertEqual(enemy_hq.capture_progress, 0.0)
        self.assertEqual(enemy_hq.capture_owning_team, 0)
        self.assertEqual(opp_runner._check_hq_captures(ctx), (True, False))

        self.assertEqual(opp_runner._classify_verdict("attacker", (2, 2, 2, 2), (True, False), (50.0, 10.0)), "opp_win")
        self.assertEqual(opp_runner._classify_verdict("defender", (2, 2, 2, 2), (True, False), (50.0, 10.0)), "v2_win")
        self.assertEqual(opp_runner._classify_verdict("defender", (0, 2, 2, 2), (False, True), (10.0, 50.0)), "opp_win")
        self.assertEqual(
            opp_runner._classify_verdict("attacker", (2, 2, 2, 2), (False, False), (100.0, 50.0)), "v2_win"
        )
        self.assertEqual(opp_runner._classify_verdict("attacker", (1, 2, 1, 2), (False, False), (100.0, 100.0)), "draw")

    def test_all_21_opponents_smoke_prebattle_step_and_proof(self):
        self.assertEqual(len(opponents.ALL_OPPONENT_CLASSES), TWENTY_ONE_OPPONENTS)
        for idx, cls in enumerate(opponents.ALL_OPPONENT_CLASSES):
            opp = cls()
            stub_api = _StubOpponentAPI(cls.role)
            opp.prebattle(stub_api, random.Random(100 + idx))
            for ts in SMOKE_TIMESTAMPS:
                opp.step(stub_api, ts)
            proof_ok, proof_detail = opp.behavior_proof(
                {
                    "action_log": dict(stub_api.action_log),
                    "attacker_tech": "late",
                    "defender_tech": "late",
                    "opp_in_woods_pct": 10.0,
                    "opp_double_stacked_peak": TWO_OCC,
                }
            )
            self.assertIsInstance(proof_ok, bool)
            self.assertIsInstance(proof_detail, str)
            self.assertGreater(len(proof_detail), 0, f"empty proof_detail for {cls.name}")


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
