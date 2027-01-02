"""Unit, real-runtime, and River-recording standing tests for the base-game stock AI opponent."""

from __future__ import annotations

import importlib
import importlib.util
import math
import unittest
from types import SimpleNamespace

from tools.sim import attack_ab, replay, stock_ai
from tools.sim import p311a_calibration as cal
from tools.sim.tests.test_weapons import _make_obj, _make_world

HAS_SIM_RUNTIME = (
    importlib.util.find_spec("sim") is not None and importlib.util.find_spec("sim.attack.world") is not None
)
CONTACT_REVEAL_U = 4500.0
CONTACT_RIFLE_U = 3200.0
FORWARD_Y_LIMIT_U = 7000.0
HALF_WING_COUNT = 4


def _ground_cos(world, owner_id: int) -> list:
    return [
        o
        for o in world.objects.values()
        if o.valid
        and o.owner_id == owner_id
        and o.classification == "Company"
        and not o.is_artillery
        and not o.is_aircraft
    ]


def _run_river_scenario(world_mod, scenario: str, *, seed: int = 42) -> dict:
    ref = cal.CALIBRATION_WINDOWS[scenario]
    ctx = cal.build_river_world(world_mod, scenario)
    world = ctx["world"]
    ai_p, hum_p = ctx["ai_player"], ctx["human_player"]
    south_hq, south_cps = ctx["south_hq"], ctx["south_cps"]
    stock_ai.install_stock_ai(world, ai_p, role=ref.ai_role, seed=seed)

    first_4500 = first_3200 = None
    min_hq_d = 1e9
    k_in_tr = k_tot = wing_l = wing_r = 0
    seen_ai = {o.id for o in _ground_cos(world, ai_p.id)}
    seen_hum = {o.id for o in _ground_cos(world, hum_p.id)}
    init_ai = len(seen_ai)

    for sec in range(1, int(ref.hud_duration_s) + 1):
        world.advance_physics(1.0, dt=0.5)
        ai_cos = _ground_cos(world, ai_p.id)
        hum_cos = _ground_cos(world, hum_p.id)
        seen_ai.update(o.id for o in ai_cos)
        seen_hum.update(o.id for o in hum_cos)
        if ai_cos and hum_cos:
            md = min(math.hypot(a.x - h.x, a.y - h.y) for a in ai_cos for h in hum_cos)
            if md <= CONTACT_REVEAL_U and first_4500 is None:
                first_4500 = float(sec)
            if md <= CONTACT_RIFLE_U and first_3200 is None:
                first_3200 = float(sec)
        inf_hq_ds = [math.hypot(a.x - south_hq.x, a.y - south_hq.y) for a in ai_cos if not a.is_tank]
        if inf_hq_ds:
            min_hq_d = min(min_hq_d, *inf_hq_ds)
        if sec % 10 == 0:
            ai_inf = [a for a in ai_cos if not a.is_tank]
            k_tot += len(ai_inf)
            k_in_tr += sum(1 for a in ai_inf if a.occupied_trench_id is not None)
            fwd_open = [a for a in ai_cos if a.occupied_trench_id is None and a.y < FORWARD_Y_LIMIT_U]
            wing_l += sum(1 for a in fwd_open if a.x < 0.0)
            wing_r += sum(1 for a in fwd_open if a.x >= 0.0)

    ai_alive = sum(1 for oid in seen_ai if world.objects[oid].valid)
    hum_alive = sum(1 for oid in seen_hum if world.objects[oid].valid)
    w_tot = max(1, wing_l + wing_r)
    return {
        "first_contact_4500_s": first_4500,
        "first_contact_3200_s": first_3200,
        "ai_losses": len(seen_ai) - ai_alive,
        "human_losses": len(seen_hum) - hum_alive,
        "ai_trench_share": k_in_tr / max(1, k_tot),
        "flags_captured": sum(1 for cp in south_cps if cp.capture_owning_team == ai_p.team_id),
        "wing_left_share": wing_l / w_tot,
        "wing_right_share": wing_r / w_tot,
        "ai_reinforcements": len(seen_ai) - init_ai,
        "min_south_hq_dist_u": min_hq_d,
        "south_hq_captured": south_hq.capture_owning_team == ai_p.team_id,
    }


class StockAIUnitTest(unittest.TestCase):
    def test_cli_accepts_stock_opponent_while_preserving_old_and_new(self):
        args = attack_ab.parse_args(["--attacker-cmd", "stock", "--defender-cmd", "new"])
        self.assertEqual((args.attacker_cmd, args.defender_cmd), ("stock", "new"))
        args2 = attack_ab.parse_args(["--attacker-cmd", "old", "--defender-cmd", "stock"])
        self.assertEqual((args2.attacker_cmd, args2.defender_cmd), ("old", "stock"))

    def _make_stub_stock_battle(self, n_cos: int, *, include_west_cp: bool = True):
        p_ai = _make_obj(10, owner_id=10, team_id=0, classification="Player", faction="Faction2", currency=2000.0)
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
            tr = _make_obj(40 + i, owner_id=10, team_id=0, classification="Building", obj_type="FIRING_TRENCH_BASIC")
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

    def test_attack_role_splits_wings_vacates_trenches_and_calls_reinforcements(self):
        world, objects, created_ids = self._make_stub_stock_battle(8, include_west_cp=True)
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

    def test_defend_role_keeps_majority_in_trenches_while_probing_weak_flank(self):
        world, objects, _created_ids = self._make_stub_stock_battle(14, include_west_cp=False)
        cmd = stock_ai.StockAICommander(player_id=10, role="defend", seed=3)
        cmd.step(world)
        world.now = 90.0
        cmd.step(world)
        in_tr = sum(1 for o in objects.values() if o.classification == "Company" and o.occupied_trench_id is not None)
        probing = sum(
            1
            for o in objects.values()
            if o.classification == "Company" and o.order is not None and o.order.kind == "attack"
        )
        self.assertGreaterEqual(in_tr, 8)
        self.assertGreaterEqual(probing, 4)


@unittest.skipUnless(HAS_SIM_RUNTIME, "requires private sim.attack runtime")
class StockAIRiverStandingTest(unittest.TestCase):
    def test_stock_ai_passes_both_recorded_river_calibration_windows(self):
        world_mod = importlib.import_module("sim.attack.world")
        for scenario in ("river_defend", "river_attack"):
            ref = cal.CALIBRATION_WINDOWS[scenario]
            measured = _run_river_scenario(world_mod, scenario, seed=42)
            violations = cal.evaluate_recording_metrics(ref, measured, require_keys=cal.SCENARIO_METRIC_KEYS)
            self.assertEqual(violations, [], f"{scenario} failed calibration: {measured}")

    def test_replay_runs_stock_attacker_against_new_defender_on_provins_d2(self):
        rt = attack_ab.load_sim_runtime()
        opts = attack_ab.RunArmOptions(scout_min=25, v2_lua_dir=attack_ab.REPO_LUA, stock_root=None)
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
            attacker_cmd="stock",
            defender_cmd="new",
            map_id="provins-d2",
        )
        res = replay.simulate(args, opts, rt, attack_ab.make_era_suite, attack_ab.configure_sim_paths)
        self.assertEqual(res["summary"]["elapsed"], 60.0)
        self.assertIn("observations", res)


if __name__ == "__main__":
    unittest.main()
