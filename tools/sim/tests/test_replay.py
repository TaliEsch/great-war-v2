"""Replay tests require no private tactical runtime or Lua installation."""

import json
import tempfile
import unittest
from dataclasses import make_dataclass
from pathlib import Path
from types import SimpleNamespace

from tools.sim import attack_ab, earthworks, exam_hooks, replay

FAKE_ATK_ID = 10
FAKE_DEF_ID = 11
FAKE_FLAG_Y = -2000.0


_FakeSpec = make_dataclass(
    "_FakeSpec",
    [
        ("scenario_id", str, "fake_sim"),
        ("seed", int, 42),
        ("prebattle_offset_s", float, 0.0),
        ("ai_tank_stock", int, 0),
        ("ai_stormtrooper_stock", int, 0),
        ("ai_air_wings", int, 0),
        ("has_ai_balloon", bool, False),
        ("ai_siege_artillery_count", int, 0),
        ("ai_researched_techs", tuple, ()),
        ("enemy_researched_techs", tuple, ()),
        ("human_air_wings", int, 0),
        ("has_late_war_tech", bool, False),
        ("use_razorwire", bool, False),
        ("concrete_turrets", bool, False),
        ("has_at_turret", bool, False),
    ],
    frozen=True,
)


class _FakeWorld:
    def __init__(self):
        self.now = 0.0
        self.local_ai_player_id = FAKE_ATK_ID
        self.always_visible = False
        self.trace = []
        self.lua_errors = []
        self._smoke_zones = []
        self.on_health_changed = None
        self.objects = {
            FAKE_ATK_ID: SimpleNamespace(
                id=FAKE_ATK_ID,
                name="P0",
                obj_type="PLAYER",
                valid=True,
                classification="Player",
                owner_id=FAKE_ATK_ID,
                team_id=1,
                faction="Faction1",
                currency=500.0,
                states=set(),
            ),
            FAKE_DEF_ID: SimpleNamespace(
                id=FAKE_DEF_ID,
                name="P1",
                obj_type="PLAYER",
                valid=True,
                classification="Player",
                owner_id=FAKE_DEF_ID,
                team_id=2,
                faction="Faction2",
                currency=500.0,
                states=set(),
            ),
            1: _fake_entity(1, "HQ0", "HQ_ALLIES", FAKE_ATK_ID, y=8000.0, states={"HQ"}),
            2: _fake_entity(2, "HQ1", "HQ_GERMAN", FAKE_DEF_ID, y=-8000.0, states={"HQ"}),
            3: _fake_entity(3, "CP1", "CAPTURE_POINT", FAKE_DEF_ID, y=FAKE_FLAG_Y, states={"CapturePoint"}),
            5: _fake_entity(5, "TR1", "FIRING_TRENCH_BASIC_00", FAKE_DEF_ID, y=FAKE_FLAG_Y + 400.0),
            4: _fake_entity(
                4,
                "C0",
                "COMPANY_INFANTRY_BRITISH",
                FAKE_ATK_ID,
                y=2000.0,
                classification="Company",
                order=SimpleNamespace(kind="move", target_id=None, target_x=0.0, target_y=FAKE_FLAG_Y),
            ),
        }

    def record(self, kind, **data):
        self.trace.append(SimpleNamespace(t=self.now, kind=kind, data=data))

    def can_see_position(self, player_id, x, y):
        self.trace.append(SimpleNamespace(t=self.now, kind="probe", data={"p": player_id, "x": x, "y": y}))
        return True

    def is_los_blocked_by_smoke(self, *_a, **_kw):
        return False

    def set_external_creation_hook(self, _fn):
        return None

    def add_turret(self, *, name, obj_type, owner_id, x, y):
        oid = max(self.objects) + 1
        obj = _fake_entity(oid, name, obj_type, owner_id, x=x, y=y, is_turret=True, is_at_turret=True)
        self.objects[oid] = obj
        return obj

    def kill_object(self, oid, *, count_as_loss=True):
        self.objects[oid].valid = False
        if count_as_loss:
            self.record("object_killed", id=oid)

    def _step_combat_and_capture(self, dt):
        comp = self.objects[4]
        if comp.valid:
            comp.y -= 25.0 * dt
            if comp.y <= FAKE_FLAG_Y and self.objects[3].capture_owning_team != 1:
                self.objects[3].capture_owning_team = 1
                self.record("cp_captured", id=3, team=1)


def _fake_entity(oid, name, obj_type, owner_id, **extra):
    is_atk = owner_id == FAKE_ATK_ID
    fields = dict(
        id=oid,
        name=name,
        obj_type=obj_type,
        valid=True,
        classification="Building",
        owner_id=owner_id,
        team_id=1 if is_atk else 2,
        capture_owning_team=1 if is_atk else 2,
        faction="Faction1" if is_atk else "Faction2",
        x=0.0,
        y=0.0,
        facing=270.0 if is_atk else 90.0,
        health=100.0,
        max_health=100.0,
        morale=100.0,
        occupied_trench_id=None,
        order=None,
        suppressed_until=-1.0,
        next_sniper_inf_at=-1.0,
        next_sniper_tank_at=-1.0,
        damage_group="Armor_Infantry",
        is_artillery=False,
        is_aircraft=False,
        is_tank=False,
        is_stormtrooper=False,
        is_pioneer=False,
        is_wire=False,
        is_turret=False,
        is_at_turret=False,
        is_mortar_spur=False,
        is_aa_spur=False,
        is_balloon=False,
        states=set(),
    )
    fields.update(extra)
    return SimpleNamespace(**fields)


class _FakeHost:
    def __init__(self, world, **_kw):
        self.world = world
        self.decision = {"action": "advance", "reason": "test"}
        self.lua = SimpleNamespace(
            eval=lambda _src: (lambda *_a: None),
            table_from=lambda rows, recursive=True: rows,
        )

    def _build_pggame_lib(self):
        return {"Get_Default_Attribute_Value": lambda *_a: 10.0}

    def _build_pgserver_lib(self):
        return {"Request_Create_Structure": lambda *_a: (None, None)}

    def get_user_global(self, _name):
        return lambda *_a: None

    def ref(self, oid):
        return oid

    def boot_commander(self, *_a, **_kw):
        return None

    def start_battle_phase(self):
        return None

    def advance_to(self, target, physics_dt=0.25):
        while self.world.now < target - 1e-9:
            dt = min(physics_dt, target - self.world.now)
            self.world.now += dt
            self.world._step_combat_and_capture(dt)


def _make_fake_runtime():
    def build_world(_spec, **_kw):
        w = _FakeWorld()
        return SimpleNamespace(
            world=w,
            ai_player=w.objects[FAKE_ATK_ID],
            human_player=w.objects[FAKE_DEF_ID],
            ai_hq=w.objects[1],
            enemy_hq=w.objects[2],
            ai_cps=[],
            enemy_cps=[w.objects[3]],
            ai_heavy_arty=[],
            ai_light_arty=[],
            human_arty=[],
            ai_balloon=None,
            enemy_balloon=None,
            enemy_wires=[],
            enemy_turrets=[],
            trench_templates={},
        )

    return SimpleNamespace(
        host_cls=_FakeHost,
        paths_cls=object,
        scen_mod=SimpleNamespace(build_attack_world=build_world),
        runner_mod=SimpleNamespace(register_preplaced_attack_assets=lambda *_a: None),
    )


class ReplayTest(unittest.TestCase):
    def test_opt_in(self):
        self.assertIsNone(attack_ab.parse_args([]).record)
        args = attack_ab.parse_args(["--record", "out.json", "--defender", "scripted", "--tech-level", "uneven_atk"])
        self.assertEqual((args.record, args.defender, args.tech_level), (Path("out.json"), "scripted", "uneven_atk"))
        with self.assertRaises(SystemExit):
            attack_ab.parse_args(["--map", "provins-d2"])
        with self.assertRaises(SystemExit):
            attack_ab.parse_args(["--tech-level", "early"])

    def test_record_uses_benchmark_seed(self):
        for era, seed in attack_ab.ERA_SEEDS.items():
            args = attack_ab.parse_args(["--record", "battle.json", "--eras", era])
            self.assertEqual(args.record_seed, seed)

    def test_defender_clock_is_local_and_signals_reach_both_hosts(self):
        calls = []
        world = SimpleNamespace(now=5, timers=SimpleNamespace(now=5), global_signals={}, local_ai_player_id=10)
        view = replay.defender_view(world, 11)
        self.assertEqual(view.timers.now, 5)
        view.timers.now = 7
        view.global_signals[1] = True
        view.now = 6
        self.assertEqual((world.now, world.timers.now, world.global_signals), (6, 5, {}))
        self.assertEqual((world.local_ai_player_id, view.local_ai_player_id), (10, 11))
        for signal in replay.SIGNALS:
            setattr(world, signal, lambda arg, key=signal: calls.append((key, 10, arg)))
            setattr(view, signal, lambda arg, key=signal: calls.append((key, 11, arg)))
        world.has_terrain_region_listener = lambda: False
        world.invoke_ability_pos = None
        replay.join_hosts(world, view, 11)
        for signal in replay.SIGNALS:
            getattr(world, signal)(42)
            self.assertEqual(calls[-2:], [(signal, 10, 42), (signal, 11, 42)])

    def test_joined_hosts_share_listeners_but_route_abilities_by_owner(self):
        objects = {1: SimpleNamespace(owner_id=10), 2: SimpleNamespace(owner_id=11)}
        world = SimpleNamespace(objects=objects, **dict.fromkeys(replay.SIGNALS))
        world.has_terrain_region_listener = lambda: False
        world.invoke_ability_pos = lambda source, pos: ("attack", source, pos)
        defender = SimpleNamespace(
            hooks={
                "has_terrain_region_listener": lambda: True,
                "invoke_ability_pos": lambda source, pos: ("defend", source, pos),
            }
        )
        replay.join_hosts(world, defender, 11)
        self.assertTrue(world.has_terrain_region_listener())
        self.assertEqual(world.invoke_ability_pos(1, 42), ("attack", 1, 42))
        self.assertEqual(world.invoke_ability_pos(2, 43), ("defend", 2, 43))

    def test_trench_price_accepts_default_level(self):
        prices = {("FIRING_TRENCH_BASIC", "TACTICALPRICE"): 2.0}
        get = replay.level_zero_lookup(lambda kind, attr: prices.get((kind, attr)))
        for level in ((), (None,), (0,)):
            self.assertEqual(get("FIRING_TRENCH_BASIC", "TACTICALPRICE", *level), 2.0)
        self.assertIsNone(get("UNKNOWN", "TACTICALPRICE", 0))
        self.assertIsNone(get("FIRING_TRENCH_BASIC", "TACTICALPRICE", 1))

    def test_authored_layout_wins_even_when_empty(self):
        args = ((100, -8500), "Faction1", 12)
        authored = [earthworks.site("FIRING_TRENCH_BASIC_00", 42, 10, 90)]
        self.assertEqual(earthworks.layout(*args, template=authored), authored)
        self.assertEqual(earthworks.layout(*args, template=[]), [])
        generated = earthworks.layout(*args)
        self.assertEqual(generated, earthworks.layout(*args))
        self.assertTrue(any(row["ObjectType"].startswith("COMMUNICATION_") for row in generated))

    def test_salients_and_wire_mirror_without_crossing_midfield(self):
        for seed in range(8):
            north = earthworks.layout((0, 8000), "Faction2", seed)
            south = earthworks.layout((0, -8500), "Faction1", seed)
            for n, s in zip(north, south, strict=True):
                a, b = n["Position"], s["Position"]
                self.assertEqual((a["X"], 8000 - a["Y"]), (b["X"], b["Y"] + 8500))
                self.assertGreater(a["Y"], 0)
                self.assertLess(b["Y"], 0)
                expected_facing = (120, 300) if "SPUR_MG" in n["ObjectType"] else (270, 90)
                self.assertEqual((n["Facing"], s["Facing"]), expected_facing)
            front = 8000 - earthworks.FRONT * 800
            wire = [r["Position"]["Y"] for r in north if "BARBWIRE" in r["ObjectType"]]
            self.assertLess(max(wire), front)
            self.assertTrue(any(r["Position"]["Y"] < front for r in north if "FIRING" in r["ObjectType"]))

    def test_purchase_forwards_layout_and_connects_only_matching_ends(self):
        hq = SimpleNamespace(id=1, owner_id=10, x=0, y=0, faction="Faction1", states={"HQ"}, obj_type="HQ", valid=True)
        player = SimpleNamespace(id=10, currency=42)
        links = []

        def existing(owner, x):
            return SimpleNamespace(owner_id=owner, x=x, y=800, obj_type="FIRING_TRENCH_BASIC_00", valid=True)

        objects = {1: hq, 4: existing(10, 2400), 5: existing(11, 480), 6: existing(10, 4320)}
        rows = [earthworks.site("COMMUNICATION_TRENCH_01", 1200, 400, 90)]

        def table_from(data, *, recursive):
            self.assertTrue(recursive)
            return data

        def buy(fn, request, ref, budget, layout):
            self.assertEqual((fn, ref, budget, layout), ("purchase", 10, 42, rows))
            self.assertTrue(callable(request))
            objects[2] = SimpleNamespace(
                id=2, owner_id=10, x=1200, y=400, obj_type="COMMUNICATION_TRENCH_01", valid=True
            )
            objects[3] = SimpleNamespace(id=3, owner_id=10, x=2000, y=0, obj_type="FIRING_TRENCH_BASIC_00", valid=True)

        host = SimpleNamespace(
            world=SimpleNamespace(objects=objects, connect_trenches=lambda a, b: links.append((a, b))),
            lua=SimpleNamespace(eval=lambda _: buy, table_from=table_from),
            _build_pgserver_lib=lambda: {"Request_Create_Structure": lambda *a: (None, None)},
            get_user_global=lambda _: "purchase",
            ref=lambda i: i,
        )
        earthworks.purchase(host, player, hq, 12, rows)
        self.assertEqual(links, [(1, 2), (2, 4)])
        self.assertEqual(earthworks.endpoints(objects[2]), [(960, 0), (1440, 800)])

    def test_wire_tech_and_structure_wrapper(self):
        objects = {}
        world = SimpleNamespace(objects=objects)

        def raw_create(_p, kind, x, y, _facing, _inst, _pers):
            oid = len(objects) + 1
            objects[oid] = SimpleNamespace(
                id=oid,
                obj_type=kind,
                x=x,
                y=y,
                valid=True,
                health=800.0,
                max_health=800.0,
                max_occupation=1,
                is_wire=False,
                is_razorwire=False,
                is_turret=False,
                is_at_turret=False,
                is_mortar_spur=False,
                is_balloon=False,
                damage_group="Armor_Structure",
                facing=0.0,
                facing_explicit=False,
                states={"CanGarrison"},
            )
            return oid, None

        create = earthworks.wrap_request_create(world, raw_create)
        create(1, "GRID_PLACE_RAZORWIRE_02", 10, 20, 149.0, True, False)
        create(1, "TRENCH_SPUR_MG_CONCRETE_GERMAN", 30, 40, 59.0, True, False)
        create(1, "TRENCH_SPUR_MORTAR_STOKES", 50, 60, 270.0, True, False)
        create(1, "TRENCH_SPUR_OBS_BALLOON_ALLIES", 70, 80, 90.0, True, False)

        wire, mg, mortar, balloon = objects[1], objects[2], objects[3], objects[4]
        self.assertTrue(wire.is_wire and wire.is_razorwire)
        self.assertEqual((wire.max_occupation, wire.damage_group, wire.facing), (0, "Armor_Wire", 149.0))
        self.assertNotIn("CanGarrison", wire.states)
        self.assertTrue(mg.is_turret and not mg.is_at_turret and "SuppressionImmune" in mg.states)
        self.assertEqual((mg.max_occupation, mg.facing), (0, 59.0))
        self.assertTrue(mortar.is_mortar_spur and mortar.max_occupation == 0)
        self.assertTrue(balloon.is_balloon and "IsDeployed" in balloon.states)
        self.assertEqual(replay.classify_object(wire), "wire")
        self.assertEqual(replay.classify_object(mg), "mg")
        self.assertEqual(replay.classify_object(mortar), "mortar")
        self.assertEqual(replay.classify_object(balloon), "balloon")

    def test_recording_on_and_off_yield_identical_summary(self):
        # Verify passive snapshot never mutates world objects or trace during a recorded run.
        obj = SimpleNamespace(
            id=1,
            name="c1",
            obj_type="COMPANY_INFANTRY_BRITISH",
            valid=True,
            classification="Company",
            owner_id=10,
            order=None,
            x=7.0,
            y=8.0,
            occupied_trench_id=51,
            health=75.0,
            max_health=100.0,
            morale=80.0,
            is_artillery=False,
            is_aircraft=False,
            is_tank=False,
            is_wire=False,
            states=set(),
        )
        players = [SimpleNamespace(id=10, currency=500.0), SimpleNamespace(id=11, currency=450.0)]
        trace = ["seed"]

        def see(pid, x, y):
            trace.append((pid, x, y))
            return True

        world = SimpleNamespace(now=12.0, objects={1: obj}, trace=trace, can_see_position=see, _smoke_zones=[])
        off_summary = replay.battle_summary(world, players, 2.0, [])
        _ = replay.snapshot(world, players, [], 10.0, {})
        on_summary = replay.battle_summary(world, players, 2.0, [])
        self.assertEqual(off_summary, on_summary)
        self.assertEqual(trace, ["seed"])

    def test_simulate_record_on_and_off_yield_identical_summary_and_events(self):
        """Exercise replay.simulate directly with record=None vs record=Path and verify bit-identical results."""
        rt = _make_fake_runtime()
        opts = SimpleNamespace(v2_lua_dir=Path("/tmp"), stock_root=None)
        base_args = dict(
            era_list=["early"],
            tech_level="early",
            battle_index=0,
            record_seed=42,
            duration=6.0,
            defender="scripted",
            map_id="synthetic",
        )

        def make_suite(_e, _n, seed, _d, **_kw):
            return [_FakeSpec(seed=seed)]

        def cfg_paths(_c, v2_lua, _s):
            return SimpleNamespace(v2_lua=v2_lua, modtools_lua=None)

        off = replay.simulate(SimpleNamespace(record=None, **base_args), opts, rt, make_suite, cfg_paths)
        on = replay.simulate(SimpleNamespace(record=Path("out.json"), **base_args), opts, rt, make_suite, cfg_paths)
        self.assertEqual(off["frames"], [])
        self.assertEqual(len(on["frames"]), 7)
        self.assertEqual(
            off["boot_decisions"],
            [{"kind": "v2_old", "role": "attack", "requested": "old"}],
        )
        self.assertEqual(on["boot_decisions"], off["boot_decisions"])
        self.assertEqual(off["summary"], on["summary"])
        self.assertEqual(off["events"], on["events"])
        self.assertNotIn("observations", off)
        self.assertIn("observations", on)

        fx = exam_hooks.ExamFixture(budgets={0: 275.0}, deadlines={"victory_clock_s": 60.0})
        with_fx = replay.simulate(
            SimpleNamespace(record=None, fixture=fx, **base_args), opts, rt, make_suite, cfg_paths
        )
        self.assertEqual(with_fx["frames"], [])
        self.assertEqual(with_fx["summary"]["supply"][0], 275.0)
        self.assertEqual(with_fx["observations"]["clock"]["victory_clock_s"], 60.0)
        # Normal field maps never spawn free fort trench cannons even at late tech; late trenches still upgrade.
        self.assertEqual(
            [a for a in on["observations"]["firing_arcs"] if a["kind"] == "trench_gun"],
            [],
        )
        late_args = dict(base_args, era_list=["late"], tech_level="late", record=None, observe=True)
        late_res = replay.simulate(SimpleNamespace(**late_args), opts, rt, make_suite, cfg_paths)
        self.assertEqual(
            [a for a in late_res["observations"]["firing_arcs"] if a["kind"] == "trench_gun"],
            [],
        )
        trench_arcs = [a for a in late_res["observations"]["firing_arcs"] if a["kind"] == "trench"]
        self.assertEqual(len(trench_arcs), 1)
        self.assertEqual(trench_arcs[0]["obj_type"], "FIRING_TRENCH_ADVANCED")
        self.assertEqual(trench_arcs[0]["range_u"], exam_hooks.DEFAULT_RIFLE_RANGE_U + 300.0)

    def test_embed(self):
        data = {"scenario": "</script><script>bad()", "frames": []}
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "record.json"
            replay.write_recording(path, data)
            self.assertEqual(json.loads(path.read_text()), data)
            page = path.with_suffix(".html")
            replay.write_recording(page, data)
            text = page.read_text()
            self.assertNotIn(data["scenario"], text)
            self.assertIn(path.read_text(), text)

    def test_snapshot_is_passive(self):
        obj = SimpleNamespace(
            id=1,
            valid=True,
            classification="Company",
            owner_id=10,
            order=None,
            x=7,
            y=8,
            occupied_trench_id=51,
            health=75,
            max_health=100,
        )
        trace = ["original"]

        def see(pid, x, y):
            trace.append((pid, x, y))
            return False

        players = [SimpleNamespace(id=i, currency=500) for i in (10, 11)]
        world = SimpleNamespace(objects={1: obj}, trace=trace, can_see_position=see, _smoke_zones=[])
        before = vars(obj).copy()
        frame = replay.snapshot(world, players, [], 4, {1: ["company"]})
        self.assertEqual(frame["units"], [[1, 7, 8, 0, 51, 75, 1, None]])
        self.assertEqual(trace, ["original"])
        self.assertEqual(vars(obj), before)

    def test_decision_is_a_copy_not_a_second_call(self):
        output = {"action": "HOLD", "reason": "line_stable"}
        calls = []

        def decide():
            calls.append(1)
            return output

        def wrap(fn, capture):
            def observe():
                result = fn()
                capture(result)
                return result

            return observe

        host = SimpleNamespace(lua=SimpleNamespace(eval=lambda _: wrap))
        module = {"decide_defense": decide}
        replay.observe_decisions(host, "V2.Mechanics.enemy_commander", module)
        self.assertIs(module["decide_defense"](), output)
        self.assertEqual(calls, [1])
        output.clear()
        self.assertEqual(host.decision, {"action": "HOLD", "reason": "line_stable"})
        attack = {"step": decide}
        output.update(last_order="withdraw", call_off_reason="losses")
        replay.observe_decisions(host, "V2.Mechanics.enemy_commander_attack", attack)
        self.assertIs(attack["step"](), output)
        self.assertEqual(host.decision, {"action": "withdraw", "call_off_reason": "losses"})
        new_def = {"step_defence": decide}
        output.clear()
        output.update(action="DEFENCE_STEP", reason="need_based", issued=3, clock_hold=False)
        replay.observe_decisions(host, "AI.Commander.V2_BattleCmd_Defence", new_def)
        self.assertIs(new_def["step_defence"](), output)
        self.assertEqual(
            host.decision, {"action": "DEFENCE_STEP", "reason": "need_based", "issued": 3, "clock_hold": False}
        )
        new_atk = {"step_attack": decide}
        output.clear()
        output.update(action="ASSAULT", reason="assault_synchronized_wave", phase="ASSAULT", axis_id=54, issued=6)
        replay.observe_decisions(host, "AI.Commander.V2_BattleCmd_Attack", new_atk)
        self.assertIs(new_atk["step_attack"](), output)
        self.assertEqual(
            host.decision,
            {
                "action": "ASSAULT",
                "reason": "assault_synchronized_wave",
                "phase": "ASSAULT",
                "axis_id": 54,
                "issued": 6,
            },
        )
        paths = SimpleNamespace(v2_lua=Path("/v2"))
        self.assertEqual(replay._commander_entry(paths, "old"), Path("/v2/AI/V2_BestAI_Tactical.lua"))
        self.assertEqual(replay._commander_entry(paths, "new"), Path("/v2/AI/Commander/V2_BattleCmd_Entry.lua"))

    def test_make_clock_records_side1_timer_errors_without_crashing(self):
        world = SimpleNamespace(now=0.0, lua_errors=[])
        popped = [SimpleNamespace(label="side1_tick")]

        class _Timers:
            now = 0.0

            def pop_due(self, _t):
                return popped.pop(0) if popped else None

        view = SimpleNamespace(timers=_Timers(), lua_errors=world.lua_errors)

        def _adv0(target, physics_dt=0.25):
            world.now = float(target) + (0.0 * physics_dt)

        def _boom(_ev):
            msg = "simulated side-1 lua fault"
            raise RuntimeError(msg)

        h0 = SimpleNamespace(world=world, advance_to=_adv0)
        h1 = SimpleNamespace(world=view, _fire_timer=_boom)
        advance = replay.make_clock([h0, h1])
        advance(0.25)
        self.assertEqual(world.now, 0.25)
        self.assertEqual(view.timers.now, 0.25)
        self.assertEqual(len(world.lua_errors), 1)
        self.assertIn("simulated side-1 lua fault", world.lua_errors[0])

        # When _fire_timer already appended to world.lua_errors (like SimulationHost._fire_timer),
        # make_clock must not duplicate the entry and must still record subsequent errors.
        popped.append(SimpleNamespace(label="side1_tick_2"))

        def _boom_already_logged(_ev):
            world.lua_errors.append("t=0.50 side1_tick_2: inner fault")
            msg = "inner fault"
            raise RuntimeError(msg)

        h1._fire_timer = _boom_already_logged
        advance(0.50)
        self.assertEqual(len(world.lua_errors), 2)
        self.assertEqual(world.lua_errors[1], "t=0.50 side1_tick_2: inner fault")

    def test_attach_creation_hook_and_boot_single_commander(self):
        emitted = []

        class _StubHost:
            def __init__(self, *, is_stock_ai=False, tag="h"):
                self.is_stock_ai = is_stock_ai
                self.tag = tag
                self.booted = []

            def ref(self, oid):
                return f"ref:{oid}"

            def emit_global_signal(self, sig, payload):
                emitted.append((self.tag, sig, payload["ObjectID"], payload["Object"]))

            def boot_commander(self, entry, *, ai_player_id):
                self.booted.append((entry, ai_player_id))

        hooks = []
        world = SimpleNamespace(set_external_creation_hook=hooks.append)
        h_lua = _StubHost(is_stock_ai=False, tag="lua")
        h_py = _StubHost(is_stock_ai=True, tag="py")
        replay.attach_creation_hook(world, [h_lua, h_py])
        hooks[-1](42)
        self.assertEqual(emitted, [("lua", "ServerObjectCreationEvent", 42, "ref:42")])

        created_kw = []

        def _factory(_world, **kw):
            created_kw.append(kw)
            return _StubHost(tag="fac")

        rt = SimpleNamespace(runner_mod=SimpleNamespace(STRATEGY_ROUTER=Path("/router.lua")))
        paths = SimpleNamespace(v2_lua=Path("/v2"), modtools_lua=Path("/mt"))
        player = SimpleNamespace(id=7)

        host_new, kind_new = replay.boot_single_commander(
            rt,
            world,
            player,
            paths,
            {"kind": "v2_new", "role": "defend", "seed": 5, "host_factory": _factory, "wrap_truth": False},
        )
        self.assertEqual(kind_new, "v2_new")
        self.assertEqual(host_new.booted, [(Path("/v2/AI/Commander/V2_BattleCmd_Entry.lua"), 7)])
        self.assertNotIn("virtual_user_modules", created_kw[-1])

        host_stk, kind_stk = replay.boot_single_commander(
            rt,
            world,
            player,
            paths,
            {"kind": "stock", "role": "attack", "seed": 9, "host_factory": _factory, "wrap_truth": False},
        )
        self.assertEqual(kind_stk, "stock_lua")
        self.assertEqual(host_stk.booted, [(Path("/router.lua"), 7)])
        self.assertEqual(created_kw[-1]["virtual_user_modules"], {"V2_ActiveStrategy": {"id": "stock", "params": {}}})
