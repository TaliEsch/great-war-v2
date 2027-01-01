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

    def test_purchase_forwards_layout_and_connects_only_matching_ends(self):
        hq = SimpleNamespace(id=1, x=0, y=0, faction="Faction1", states={"HQ"}, obj_type="HQ", valid=True)
        player = SimpleNamespace(id=10, currency=42)
        links = []
        objects = {1: hq}
        rows = [earthworks.site("COMMUNICATION_TRENCH_01", 1200, 400, 90)]

        def table_from(data, *, recursive):
            self.assertTrue(recursive)
            return data

        def buy(fn, request, ref, budget, layout):
            self.assertEqual((fn, request, ref, budget, layout), ("purchase", "create", 10, 42, rows))
            objects[2] = SimpleNamespace(id=2, x=1200, y=400, obj_type="COMMUNICATION_TRENCH_01", valid=True)
            objects[3] = SimpleNamespace(id=3, x=2000, y=0, obj_type="FIRING_TRENCH_BASIC_00", valid=True)

        host = SimpleNamespace(
            world=SimpleNamespace(objects=objects, connect_trenches=lambda a, b: links.append((a, b))),
            lua=SimpleNamespace(eval=lambda _: buy, table_from=table_from),
            _build_pgserver_lib=lambda: {"Request_Create_Structure": "create"},
            get_user_global=lambda _: "purchase",
            ref=lambda i: i,
        )
        earthworks.purchase(host, player, hq, 12, rows)
        self.assertEqual(links, [(1, 2)])
        self.assertEqual(earthworks.endpoints(objects[2]), [(960, 0), (1440, 800)])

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
