"""Replay tests require no private tactical runtime or Lua installation."""

import json
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

from tools.sim import attack_ab, earthworks, replay


class ReplayTest(unittest.TestCase):
    def test_opt_in(self):
        self.assertIsNone(attack_ab.parse_args([]).record)
        args = attack_ab.parse_args(["--record", "out.json", "--defender", "scripted"])
        self.assertEqual((args.record, args.defender), (Path("out.json"), "scripted"))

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
        players = [SimpleNamespace(states=set()), SimpleNamespace(states=set())]
        earthworks.grant_wire_tech(players, razorwire=True)
        for p in players:
            self.assertIn("TECH_TWAR_FieldDeter_1", p.states)
            self.assertIn("TECH_TWAR_FieldDeter_3", p.states)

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
