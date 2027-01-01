"""Replay tests require no private tactical runtime or Lua installation."""

import json
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

from tools.sim import attack_ab, replay


class ReplayTest(unittest.TestCase):
    def test_opt_in(self):
        self.assertIsNone(attack_ab.parse_args([]).record)
        args = attack_ab.parse_args(["--record", "out.json", "--defender", "scripted"])
        self.assertEqual((args.record, args.defender), (Path("out.json"), "scripted"))

    def test_trench_price_accepts_default_level(self):
        prices = {("FIRING_TRENCH_BASIC", "TACTICALPRICE"): 2.0}
        get = replay.level_zero_lookup(lambda kind, attr: prices.get((kind, attr)))
        for level in ((), (None,), (0,)):
            self.assertEqual(get("FIRING_TRENCH_BASIC", "TACTICALPRICE", *level), 2.0)
        self.assertIsNone(get("UNKNOWN", "TACTICALPRICE", 0))
        self.assertIsNone(get("FIRING_TRENCH_BASIC", "TACTICALPRICE", 1))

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
