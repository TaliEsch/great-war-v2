"""Unit and real-runtime tests for stock Lua (`TGWAI.lua`) and offline practice-opponent wiring."""

from __future__ import annotations

import importlib.util
import unittest
from dataclasses import dataclass
from pathlib import Path
from types import SimpleNamespace

from tools.sim import attack_ab, earthworks, replay, sim_truth, stock_ai, tech_levels
from tools.sim.tests.test_weapons import _make_obj, _make_world

HAS_SIM_RUNTIME = (
    importlib.util.find_spec("sim") is not None and importlib.util.find_spec("sim.attack.world") is not None
)
HALF_WING_COUNT = 4
MIN_DEFEND_TRENCHED = 8
MIN_DEFEND_PROBING = 4


@dataclass
class _StubHandles:
    world: object
    ai_player: object
    human_player: object
    ai_hq: object
    enemy_hq: object
    ai_cps: list
    enemy_cps: list
    ai_heavy_arty: list
    ai_light_arty: list
    human_arty: list
    ai_balloon: object = None
    enemy_balloon: object = None
    enemy_wires: list = None
    enemy_turrets: list = None
    trench_templates: dict = None
    seed: int = 42


@dataclass(frozen=True)
class _StubSpec:
    scenario_id: str = "stub"
    seed: int = 42
    prebattle_offset_s: float = 0.0
    enemy_air_missions: bool = False
    enemy_arty_interval_s: float = 1e9
    defender_corps_strength: float = 0.0
    ai_tank_stock: int = 0
    ai_stormtrooper_stock: int = 0
    ai_air_wings: int = 0
    has_ai_balloon: bool = False
    ai_siege_artillery_count: int = 0
    ai_researched_techs: tuple = ()
    enemy_researched_techs: tuple = ()
    human_air_wings: int = 0
    has_late_war_tech: bool = False
    use_razorwire: bool = False
    concrete_turrets: bool = False
    has_at_turret: bool = False


class _StubTimers:
    now = 0.0

    def pop_due(self, _t):
        return None


class _StubWorld:
    def __init__(self):
        self.now = 0.0
        self.game_phase = "GAME_PHASE_TACTICAL_PREBATTLE"
        self.timers = _StubTimers()
        self.objects = {}
        self.trace = []
        self.lua_errors = []
        self.metrics = {}
        self.always_visible = True
        self.spawn_points = {}
        self._physics_hooks = []
        self.local_ai_player_id = None
        for hook in replay.HOOKS:
            setattr(self, hook, None)
        self.global_signals = {}
        self.object_signals = {}
        self.started_via_begin = False
        self._next_id = 500

    def add_physics_hook(self, fn):
        self._physics_hooks.append(fn)

    def set_external_creation_hook(self, fn):
        self._on_external_object_created = fn

    def begin_battle_phase(self):
        self.started_via_begin = True
        self.game_phase = "GAME_PHASE_TACTICAL_BATTLE"

    def step_physics(self, dt):
        self.now += dt
        for hook in list(self._physics_hooks):
            hook(self, dt)

    def _step_combat_and_capture(self, _dt):
        pass

    def add_company(self, *, obj_type, owner_id, x, y):
        oid = self._next_id
        self._next_id += 1
        team_id = self.objects[owner_id].team_id
        obj = _make_obj(oid, owner_id=owner_id, team_id=team_id, obj_type=obj_type, x=x, y=y)
        obj.order = None
        self.objects[oid] = obj
        return obj

    def record(self, kind, **data):
        self.trace.append(SimpleNamespace(t=self.now, kind=kind, data=data))

    def can_see_position(self, _pid, _x, _y):
        return True

    def is_los_blocked_by_smoke(self, *_a, **_kw):
        return False

    def connect_trenches(self, _a, _b):
        pass


class _StubHost:
    def __init__(self, world, **kw):
        self.world = world
        self.init_kwargs = kw
        self.booted: list[tuple[str, int | None]] = []
        self._pglua_cache = {}
        self.lua = SimpleNamespace(eval=lambda _s: (lambda *_a: None), table_from=lambda rows, **_kw: rows)

    def _build_pgserver_lib(self):
        def req(_p, obj_type, x, y, facing, *_rest):
            oid = self.world._next_id
            self.world._next_id += 1
            owner_id = self.world.local_ai_player_id or 10
            obj = _make_obj(
                oid,
                owner_id=owner_id,
                team_id=self.world.objects[owner_id].team_id,
                classification="Building",
                obj_type=obj_type,
                x=x,
                y=y,
                facing=facing,
            )
            self.world.objects[oid] = obj
            return oid, None

        return {"Request_Create_Structure": req}

    def ref(self, oid):
        return oid

    def get_user_global(self, _name):
        return None

    def emit_global_signal(self, *_a):
        pass

    def boot_commander(self, entry, ai_player_id=None):
        self.booted.append((str(entry), ai_player_id))

    def start_battle_phase(self):
        self.world.game_phase = "GAME_PHASE_TACTICAL_BATTLE"

    def advance_to(self, target, physics_dt=0.25):
        while self.world.now < target - 1e-9:
            self.world.step_physics(min(physics_dt, target - self.world.now))

    def _fire_timer(self, _ev):
        pass


class StockAIUnitTest(unittest.TestCase):
    def test_cli_accepts_stock_opponent_while_preserving_old_and_new(self):
        args = attack_ab.parse_args(["--attacker-cmd", "stock", "--defender-cmd", "new"])
        self.assertEqual((args.attacker_cmd, args.defender_cmd), ("stock", "new"))
        args2 = attack_ab.parse_args(["--attacker-cmd", "old", "--defender-cmd", "stock"])
        self.assertEqual((args2.attacker_cmd, args2.defender_cmd), ("old", "stock"))

    def _make_stub_stock_battle(self, n_cos: int, *, include_west_cp: bool = True, tank_tech: bool = False):
        states = {stock_ai.TANK_UNLOCK_TECH} if tank_tech else set()
        p_ai = _make_obj(
            10, owner_id=10, team_id=0, classification="Player", faction="Faction2", currency=2000.0, states=states
        )
        p_ai.max_population = 30
        p_en = _make_obj(11, owner_id=11, team_id=1, classification="Player", faction="Faction1", currency=2000.0)
        hq_n = _make_obj(
            20, owner_id=10, team_id=0, classification="Building", obj_type="HQ_N", x=0.0, y=9000.0, states={"HQ"}
        )
        hq_s = _make_obj(
            21, owner_id=11, team_id=1, classification="Building", obj_type="HQ_S", x=0.0, y=-9000.0, states={"HQ"}
        )
        cp_r = _make_obj(
            31,
            owner_id=11,
            team_id=1,
            classification="Building",
            obj_type="CP_R",
            x=6000.0,
            y=-5000.0,
            capture_owning_team=1,
            states={"CapturePoint"},
        )
        objects = {10: p_ai, 11: p_en, 20: hq_n, 21: hq_s, 31: cp_r}
        if include_west_cp:
            objects[30] = _make_obj(
                30,
                owner_id=11,
                team_id=1,
                classification="Building",
                obj_type="CP_L",
                x=-6000.0,
                y=-5000.0,
                capture_owning_team=1,
                states={"CapturePoint"},
            )
        for i in range(n_cos):
            tr = _make_obj(
                40 + i,
                owner_id=10,
                team_id=0,
                classification="Building",
                obj_type="FIRING_TRENCH_BASIC_00",
                max_occupation=sim_truth.FIRING_TRENCH_MAX_OCCUPATION,
            )
            tr.x, tr.y = (-4000.0 if i < HALF_WING_COUNT else 4000.0), 4000.0
            comp = _make_obj(
                70 + i,
                owner_id=10,
                team_id=0,
                obj_type="COMPANY_INFANTRY_GERMAN",
                x=tr.x,
                y=tr.y,
                occupied_trench_id=tr.id,
                states={"InTrench", "ManningTrench"},
            )
            comp.order = None
            objects[tr.id] = tr
            objects[comp.id] = comp
        next_id = [200]
        created_ids: list[int] = []
        world = _make_world(objects, now=0.0)
        world.game_phase = "GAME_PHASE_TACTICAL_BATTLE"
        world.spawn_points = {10: (0.0, 10000.0)}
        world._on_external_object_created = created_ids.append

        def add_company(*, obj_type, owner_id, x, y):
            oid = next_id[0]
            next_id[0] += 1
            obj = _make_obj(oid, owner_id=owner_id, team_id=0, obj_type=obj_type, x=x, y=y)
            obj.order = None
            objects[oid] = obj
            return obj

        world.add_company = add_company
        return world, objects, created_ids

    def test_attack_role_splits_wings_assaults_garrisoned_hq_and_gates_tanks_on_tech(self):
        world, objects, created_ids = self._make_stub_stock_battle(8, include_west_cp=True, tank_tech=False)
        cmd = stock_ai.StockAICommander(player_id=10, role="attack", seed=7)
        cmd.step(world)
        world.now = 65.0
        cmd.step(world)

        self.assertGreaterEqual(len(created_ids), 2)
        orders = [o.order for o in objects.values() if o.classification == "Company" and o.order is not None]
        self.assertTrue(any(ord_.target_x < 0.0 for ord_ in orders))
        self.assertTrue(any(ord_.target_x > 0.0 for ord_ in orders))
        in_tr = sum(1 for o in objects.values() if o.classification == "Company" and o.occupied_trench_id is not None)
        self.assertLess(in_tr, HALF_WING_COUNT)

        # Early-war (without TECH_MECH_MechWarfare_1) never spawns tanks even after ATTACK_TANK_START_S.
        cmd._reinforcements_called = stock_ai.ATTACK_TANK_REM
        unit_no_tech, _ = cmd._pick_reinf_type(objects[10], stock_ai.ATTACK_TANK_START_S + 10.0)
        self.assertNotIn("TANK", unit_no_tech)
        objects[10].states.add(stock_ai.TANK_UNLOCK_TECH)
        unit_with_tech, _ = cmd._pick_reinf_type(objects[10], stock_ai.ATTACK_TANK_START_S + 10.0)
        self.assertIn("TANK", unit_with_tech)

        # Once all flank CPs fall, attackers assault a garrisoned enemy HQ directly (no artificial standoff).
        objects[30].capture_owning_team = 0
        objects[31].capture_owning_team = 0
        objects[150] = _make_obj(
            150, owner_id=11, team_id=1, obj_type="COMPANY_INFANTRY_BRITISH", x=0.0, y=-9000.0, occupied_trench_id=21
        )
        world.now = 120.0
        cmd.step(world)
        enemy_hq_id = objects[21].id
        ai_id = objects[10].id
        hq_orders = [
            o.order
            for o in objects.values()
            if o.owner_id == ai_id
            and o.classification == "Company"
            and o.order is not None
            and o.order.target_id == enemy_hq_id
        ]
        self.assertTrue(hq_orders)
        self.assertTrue(all(o.kind == "garrison" for o in hq_orders))

    def test_defend_role_skips_zero_occ_structures_and_artillery_handles_out_of_arc_and_miss_backoff(self):
        world, objects, _ = self._make_stub_stock_battle(14, include_west_cp=False, tank_tech=False)
        # Add non-garrisonable AA spur, ammo dump, and 0-capacity building: must never be garrisoned.
        objects[90] = _make_obj(
            90, owner_id=10, team_id=0, classification="Building", obj_type="TRENCH_SPUR_ANTIAIR", max_occupation=0
        )
        objects[91] = _make_obj(
            91, owner_id=10, team_id=0, classification="Building", obj_type="TRENCH_SPUR_AMMODUMP", max_occupation=0
        )
        objects[92] = _make_obj(
            92, owner_id=10, team_id=0, classification="Building", obj_type="FIRING_TRENCH_BASIC_00", max_occupation=0
        )
        open_inf = _make_obj(95, owner_id=10, team_id=0, obj_type="COMPANY_INFANTRY_GERMAN", x=0.0, y=4000.0)
        open_inf.order = None
        objects[95] = open_inf
        # Artillery facing south (270 deg): enemy 160 is out-of-arc east, enemy 161 is in-arc south.
        gun = _make_obj(
            96,
            owner_id=10,
            team_id=0,
            obj_type="TRENCH_ARTILLERY_COMPANY_GERMAN_00",
            x=0.0,
            y=7000.0,
            facing=270.0,
            is_artillery=True,
        )
        objects[96] = gun
        objects[160] = _make_obj(160, owner_id=11, team_id=1, x=7000.0, y=7000.0)
        objects[161] = _make_obj(161, owner_id=11, team_id=1, x=0.0, y=0.0)
        strikes: list[dict] = []
        world.schedule_area_strike = lambda **kw: strikes.append(kw)

        cmd = stock_ai.StockAICommander(player_id=10, role="defend", seed=3)
        cmd.step(world)
        world.now = 90.0
        cmd.step(world)
        in_tr = sum(1 for o in objects.values() if o.classification == "Company" and o.occupied_trench_id is not None)
        probing = sum(
            1
            for o in objects.values()
            if o.classification == "Company" and getattr(o, "order", None) is not None and o.order.kind == "attack"
        )
        self.assertGreaterEqual(in_tr, MIN_DEFEND_TRENCHED)
        self.assertGreaterEqual(probing, MIN_DEFEND_PROBING)
        self.assertNotIn(open_inf.order.target_id if open_inf.order else None, {90, 91, 92})
        # Artillery skipped out-of-arc enemy 160 and fired on in-arc enemy 161.
        self.assertEqual(len(strikes), 1)
        self.assertEqual((strikes[0]["x"], strikes[0]["y"]), (0.0, 0.0))

        # When only out-of-arc target remains, miss advances _next_arty_at by ARTY_MISS_RETRY_S.
        objects[161].valid = False
        world.now = 200.0
        cmd.step(world)
        self.assertEqual(len(strikes), 1)
        self.assertAlmostEqual(cmd._next_arty_at, 200.0 + stock_ai.ARTY_MISS_RETRY_S)

    def test_replay_simulate_stub_wiring_for_stock_attacker_defender_and_stock_vs_stock(self):
        built_worlds: list[_StubWorld] = []

        def _make_handles():
            w = _StubWorld()
            built_worlds.append(w)
            p0 = _make_obj(10, owner_id=10, team_id=0, classification="Player", faction="Faction2", currency=600.0)
            p0.max_population = 30
            p1 = _make_obj(11, owner_id=11, team_id=1, classification="Player", faction="Faction1", currency=600.0)
            p1.max_population = 30
            hq0 = _make_obj(
                20,
                owner_id=10,
                team_id=0,
                classification="Building",
                obj_type="HQ_N",
                x=0.0,
                y=6000.0,
                faction="Faction2",
                states={"HQ"},
            )
            hq1 = _make_obj(
                21,
                owner_id=11,
                team_id=1,
                classification="Building",
                obj_type="HQ_S",
                x=0.0,
                y=-6000.0,
                faction="Faction1",
                states={"HQ"},
            )
            cp = _make_obj(
                30,
                owner_id=11,
                team_id=1,
                classification="Building",
                obj_type="CP_1",
                x=2000.0,
                y=-2000.0,
                capture_owning_team=1,
                states={"CapturePoint"},
            )
            for o in (p0, p1, hq0, hq1, cp):
                w.objects[o.id] = o
            w.spawn_points = {10: (0.0, 6500.0), 11: (0.0, -6500.0)}
            return _StubHandles(
                world=w,
                ai_player=p0,
                human_player=p1,
                ai_hq=hq0,
                enemy_hq=hq1,
                ai_cps=[],
                enemy_cps=[cp],
                ai_heavy_arty=[],
                ai_light_arty=[],
                human_arty=[],
                ai_balloon=None,
                enemy_balloon=None,
                enemy_wires=[],
                enemy_turrets=[],
                trench_templates={},
            )

        rt = SimpleNamespace(
            host_cls=_StubHost,
            paths_cls=None,
            scen_mod=SimpleNamespace(build_attack_world=lambda *_a, **_kw: _make_handles()),
            runner_mod=SimpleNamespace(register_preplaced_attack_assets=lambda *_a: None),
        )
        opts = SimpleNamespace(v2_lua_dir=Path("."), stock_root=None)

        def make_suite(_e, _n, seed, _d, **_kw):
            return [_StubSpec(seed=seed)]

        def cfg_paths(_c, v2_lua, _s):
            return SimpleNamespace(v2_lua=v2_lua, modtools_lua=None)

        for atk_cmd, def_cmd in (("stock", "old"), ("old", "stock"), ("stock", "stock")):
            args = SimpleNamespace(
                record=None,
                observe=True,
                fixture=None,
                era_list=["early"],
                tech_level="early",
                battle_index=0,
                record_seed=42,
                duration=25.0,
                defender="ai",
                attacker_cmd=atk_cmd,
                defender_cmd=def_cmd,
                map_id="synthetic",
            )
            res = replay.simulate(args, opts, rt, make_suite, cfg_paths)
            w_end = built_worlds[-1]
            self.assertEqual(res["summary"]["elapsed"], 25.0)
            self.assertEqual(w_end.started_via_begin, atk_cmd == "stock" and def_cmd == "stock")
            # Symmetric template earthworks purchase ran for stock sides without tech-locked wire/mortars.
            self.assertGreater(len(res["trenches"]), 0)
            purchased_types = [o.obj_type.upper() for o in w_end.objects.values() if o.classification == "Building"]
            self.assertFalse(any("BARBWIRE" in t or "MORTAR" in t for t in purchased_types))
            # Stock fallback side spawned fresh reinforcements and issued orders during the 25 s battle.
            stock_owner = 10 if atk_cmd == "stock" else 11
            stock_cos = [
                o for o in w_end.objects.values() if o.classification == "Company" and o.owner_id == stock_owner
            ]
            self.assertTrue(stock_cos)
            if atk_cmd == "stock":
                self.assertTrue(any(getattr(o, "order", None) is not None for o in stock_cos))

        # Verify _apply_spec_techs wires every tech-profile field on the spec cleanly.
        late_atk, late_def = tech_levels.resolve_pair("late")
        wired = replay._apply_spec_techs(_StubSpec(), late_atk, late_def, duel=True)
        self.assertFalse(wired.enemy_air_missions)
        self.assertEqual(wired.enemy_arty_interval_s, 1e9)
        self.assertEqual(wired.defender_corps_strength, 0.0)
        self.assertEqual(wired.ai_stormtrooper_stock, late_atk.stormtroopers)
        self.assertEqual(wired.ai_air_wings, late_atk.air_wings)
        self.assertEqual(wired.has_ai_balloon, late_atk.has_balloon)
        self.assertEqual(wired.enemy_researched_techs, late_def.techs)
        self.assertEqual(wired.human_air_wings, late_def.air_wings)
        self.assertTrue(wired.concrete_turrets)
        self.assertTrue(wired.has_at_turret)

        # Verify use_lua_stock=True path passes virtual_user_modules and boots STRATEGY_ROUTER.
        h_lua = _make_handles()
        rt_lua = SimpleNamespace(
            host_cls=_StubHost,
            runner_mod=SimpleNamespace(STRATEGY_ROUTER=Path("AI/V2_StrategyRouter.lua")),
        )
        paths_lua = SimpleNamespace(v2_lua=Path("v2"), modtools_lua=Path("modtools"))
        hosts_lua = replay.boot_hosts(rt_lua, h_lua, paths_lua, _StubSpec(), cmd_kinds=("stock", "new"))
        self.assertEqual(
            hosts_lua[0].init_kwargs.get("virtual_user_modules"), {"V2_ActiveStrategy": {"id": "stock", "params": {}}}
        )
        self.assertEqual(hosts_lua[0].booted, [("AI/V2_StrategyRouter.lua", h_lua.ai_player.id)])
        self.assertEqual(hosts_lua[0].decision, {"kind": "stock_lua", "role": "attack"})

    def test_earthworks_direct_template_purchase_enforces_tech_gates_and_nonzero_price(self):
        spawned: list[str] = []

        def req(_p, obj_type, *_rest):
            spawned.append(obj_type)
            return len(spawned), None

        rows = [
            earthworks.site("FIRING_TRENCH_BASIC_00", 0.0, 0.0, 90.0),
            earthworks.site("GRID_PLACE_BARBWIRE_00", 100.0, 0.0, 90.0),
            earthworks.site("TRENCH_SPUR_MORTAR_STOKES", 200.0, 0.0, 90.0),
            earthworks.site("TURRET_FORT_CANNON_ALLIES", 300.0, 0.0, 90.0),
        ]
        early_p = _make_obj(10, owner_id=10, classification="Player", currency=500.0, states=set())
        earthworks._purchase_template_directly(req, 10, early_p, rows)
        self.assertEqual(spawned, ["FIRING_TRENCH_BASIC_00"])

        spawned.clear()
        mid_p = _make_obj(
            10,
            owner_id=10,
            classification="Player",
            currency=500.0,
            states={tech_levels.WIRE_TECH, tech_levels.MORTAR_TECH},
        )
        earthworks._purchase_template_directly(req, 10, mid_p, rows)
        self.assertEqual(spawned, ["FIRING_TRENCH_BASIC_00", "GRID_PLACE_BARBWIRE_00", "TRENCH_SPUR_MORTAR_STOKES"])

    def test_earthworks_purchase_dispatch_precedence_and_pbm_configure_structure(self):
        calls: list[str] = []
        world, player, hq, raw_req, pg_cache, pg_public, host_cls = _make_pbm_purchase_fixture()
        template = [
            earthworks.site("FIRING_TRENCH_BASIC_00", 0.0, -3500.0, 90.0),
            earthworks.site("TRENCH_SPUR_MG_CONCRETE", 400.0, -3500.0, 180.0),
            earthworks.site("GRID_PLACE_BARBWIRE_00", 0.0, -3000.0, 90.0),
        ]

        # 1. Dispatch precedence: v2 > pbm > direct fallback.
        pbm_stub = {
            "GameplayData": {"ready": True},
            "PurchaseTrenches": lambda _s, p_ref, _sup, lay: (
                calls.append("pbm"),
                [
                    pg_cache["Request_Create_Structure"](
                        p_ref, row["ObjectType"], row["Position"]["X"], row["Position"]["Y"], row["Facing"], True, False
                    )
                    for row in lay
                ],
            ),
        }
        v2_host = host_cls({"V2_BestAI_PurchaseTrenches": lambda *_a: calls.append("v2"), "PreBattleManager": pbm_stub})
        earthworks.purchase(v2_host, player, hq, seed=7, template=template)
        self.assertEqual(calls, ["v2"])

        # 2. Initialized PreBattleManager path swaps host Libs.PGServer tables in Python,
        # restores them afterward, and applies configure_structure to spawned structures.
        calls.clear()
        before_pbm = set(world.objects)
        pbm_host = host_cls({"PreBattleManager": pbm_stub})
        earthworks.purchase(pbm_host, player, hq, seed=7, template=template)
        self.assertEqual(calls, ["pbm"])
        self.assertIs(pg_cache["Request_Create_Structure"], raw_req)
        self.assertIs(pg_public["Request_Create_Structure"], raw_req)
        by_type = {world.objects[oid].obj_type: world.objects[oid] for oid in set(world.objects) - before_pbm}
        self.assertEqual(by_type["FIRING_TRENCH_BASIC_00"].max_occupation, 2)
        self.assertTrue(by_type["FIRING_TRENCH_BASIC_00"].facing_explicit)
        self.assertTrue(by_type["TRENCH_SPUR_MG_CONCRETE"].is_turret)
        self.assertEqual(by_type["TRENCH_SPUR_MG_CONCRETE"].max_occupation, 0)
        self.assertIn("SuppressionImmune", by_type["TRENCH_SPUR_MG_CONCRETE"].states)
        self.assertTrue(by_type["GRID_PLACE_BARBWIRE_00"].is_wire)
        self.assertTrue(earthworks.WIRE_STATES.issubset(by_type["GRID_PLACE_BARBWIRE_00"].states))

        # 2b. Restoration holds even if PreBattleManager:PurchaseTrenches raises.
        def _boom(*_a):
            self.assertIsNot(pg_cache["Request_Create_Structure"], raw_req)
            self.assertIsNot(pg_public["Request_Create_Structure"], raw_req)
            raise RuntimeError("boom")

        boom_host = host_cls({"PreBattleManager": {"GameplayData": {"ready": True}, "PurchaseTrenches": _boom}})
        with self.assertRaisesRegex(RuntimeError, "boom"):
            earthworks.purchase(boom_host, player, hq, seed=7, template=template)
        self.assertIs(pg_cache["Request_Create_Structure"], raw_req)
        self.assertIs(pg_public["Request_Create_Structure"], raw_req)

        # 2c. Distinct Python wrapper objects aliasing the same underlying Lua table still restore `raw_req`.
        backing = {"Request_Create_Structure": raw_req}

        class _LuaTableAlias:
            def __getitem__(self, key):
                return backing[key]

            def __setitem__(self, key, value):
                backing[key] = value

        alias_host = host_cls({"PreBattleManager": pbm_stub})
        alias_host._pglua_cache = {"Libs.PGServer": _LuaTableAlias()}
        alias_host._public_libs = {"Libs.PGServer": _LuaTableAlias()}
        alias_host._globals["PGServer"] = _LuaTableAlias()
        earthworks.purchase(alias_host, player, hq, seed=7, template=template)
        self.assertIs(backing["Request_Create_Structure"], raw_req)

        # 3. Uninitialized PreBattleManager (GameplayData is None) falls back to direct purchase.
        uninit_host = host_cls({"PreBattleManager": {"GameplayData": None, "PurchaseTrenches": lambda *_a: None}})
        self.assertIsNone(earthworks._stock_lua_purchase_fn(uninit_host))
        before_ids = set(world.objects)
        earthworks.purchase(uninit_host, player, hq, seed=7, template=template)
        added = [world.objects[oid].obj_type for oid in set(world.objects) - before_ids]
        self.assertEqual(added, ["FIRING_TRENCH_BASIC_00"])


def _make_pbm_purchase_fixture():
    world = _StubWorld()
    player = _make_obj(10, owner_id=10, team_id=0, classification="Player", currency=600.0, states=set())
    hq = _make_obj(20, owner_id=10, team_id=0, classification="Building", obj_type="TRENCH_HQ", x=0.0, y=-4000.0)
    hq.faction = "FRENCH"
    world.objects[10] = player
    world.objects[20] = hq

    def raw_req(owner_id, obj_type, x, y, _facing, *_rest):
        oid = world._next_id
        world._next_id += 1
        obj = _make_obj(
            oid,
            owner_id=owner_id,
            team_id=0,
            classification="Building",
            obj_type=obj_type,
            x=x,
            y=y,
            facing=0.0,
            health=100.0,
            max_health=100.0,
            states=set(),
        )
        obj.facing_explicit = False
        world.objects[oid] = obj
        return oid, None

    pg_cache = {"Request_Create_Structure": raw_req}
    pg_public = {"Request_Create_Structure": raw_req}

    class _LuaStub:
        def table_from(self, rows, recursive=True):
            assert recursive
            return rows

        def eval(self, src):
            if "pbm:PurchaseTrenches" in src:
                return lambda pbm, p_ref, sup, lay: pbm["PurchaseTrenches"](pbm, p_ref, sup, lay)
            return lambda fn, req, p_ref, sup, lay: fn(req, p_ref, sup, lay)

    class _PurchaseHost:
        def __init__(self, globals_map):
            self.world = world
            self._globals = globals_map
            self._pglua_cache = {"Libs.PGServer": pg_cache}
            self._public_libs = {"Libs.PGServer": pg_public}
            self.lua = _LuaStub()

        def get_user_global(self, name):
            return self._globals.get(name)

        def ref(self, oid):
            return oid

        def _build_pgserver_lib(self):
            return {"Request_Create_Structure": raw_req}

    return world, player, hq, raw_req, pg_cache, pg_public, _PurchaseHost


@unittest.skipUnless(HAS_SIM_RUNTIME, "requires private sim.attack runtime")
class StockLuaRealRuntimeTest(unittest.TestCase):
    def test_replay_boots_real_stock_lua_against_new_defender_and_attacker(self):
        rt = attack_ab.load_sim_runtime()
        opts = attack_ab.RunArmOptions(scout_min=25, v2_lua_dir=attack_ab.REPO_LUA, stock_root=None)
        for atk_cmd, def_cmd in (("stock", "new"), ("new", "stock")):
            args = SimpleNamespace(
                record=None,
                observe=True,
                fixture=None,
                era_list=["early"],
                tech_level="early",
                battle_index=0,
                record_seed=101,
                duration=60.0,
                defender="ai",
                attacker_cmd=atk_cmd,
                defender_cmd=def_cmd,
                map_id="provins-d2",
            )
            res = replay.simulate(args, opts, rt, attack_ab.make_era_suite, attack_ab.configure_sim_paths)
            self.assertEqual(res["summary"]["elapsed"], 60.0)
            self.assertIn("observations", res)
            self.assertGreater(len(res["trenches"]), 0)
            self.assertGreater(len(res["summary"]["live_units"]), 0)
            self.assertGreater(res["summary"]["event_count"], 0)
            # Verify stock Lua booted cleanly (not Python fallback) via both boot_decisions and decision metadata.
            stock_idx = 0 if atk_cmd == "stock" else 1
            v2_idx = 1 - stock_idx
            self.assertEqual(res["boot_decisions"][stock_idx]["kind"], "stock_lua")
            self.assertEqual(res["boot_decisions"][v2_idx]["kind"], "v2_new")


if __name__ == "__main__":
    unittest.main()
