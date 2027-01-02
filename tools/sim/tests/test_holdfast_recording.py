"""Recorded real-simulator proof for Holdfast (Gaps 7, 10, 11).

Proves behavior by what physically appears, moves, or fires in recorded Sedan-D0
simulator frames (not merely by API calls), comparing enabled vs off-switch baseline.
Skips cleanly when the private `sim.attack` runtime is unavailable.
"""

from __future__ import annotations

import importlib
import importlib.util
import math
import shutil
import tempfile
import unittest
from pathlib import Path

from tools.sim import attack_ab, earthworks, real_maps, replay, sim_truth, tech_levels, weapons

HAS_SIM_RUNTIME = (
    importlib.util.find_spec("sim") is not None and importlib.util.find_spec("sim.attack.world") is not None
)

HOLDFAST_TEMPLATE = (
    {"ObjectType": "FIRING_TRENCH_BASIC", "Position": {"X": -7180.0, "Y": 3620.0}, "Facing": 270.0},
    {"ObjectType": "FIRING_TRENCH_BASIC", "Position": {"X": 7220.0, "Y": 3620.0}, "Facing": 270.0},
    {"ObjectType": "FIRING_TRENCH_BASIC", "Position": {"X": 4600.0, "Y": 6200.0}, "Facing": 315.0},
)
STOCK_ATTRS = (
    "InfantryCompanyGermanCount",
    "InfantryCompanyBritishCount",
    "InfantryCompanyFrenchCount",
    "InfantryCompanyCount",
)


def _dist(ax: float, ay: float, bx: float, by: float) -> float:
    return math.hypot(bx - ax, by - ay)


def _make_feature_lua_root(tmp_dir: Path, overrides: dict[str, bool]) -> Path:
    dst_root = tmp_dir / "lua"
    shutil.copytree(attack_ab.REPO_LUA, dst_root)
    data_path = dst_root / "AI" / "Commander" / "V2_BattleCmd_Data.lua"
    txt = data_path.read_text(encoding="utf-8")
    for key, val in overrides.items():
        src_tok = f"{key} = {'false' if val else 'true'}"
        dst_tok = f"{key} = {'true' if val else 'false'}"
        txt = txt.replace(src_tok, dst_tok, 1)
    data_path.write_text(txt, encoding="utf-8")
    return dst_root


def _setup_sedan_defence(
    *,
    duration_s: float = 120.0,
    feature_overrides: dict[str, bool] | None = None,
    spawn_def_tank: bool = True,
    flip_flag_y_to_enemy: bool = False,
) -> dict[str, object]:
    rt = attack_ab.load_sim_runtime()
    spec = attack_ab.make_era_suite("late", 1, 1, duration_s, runtime=rt)[-1]
    atk_prof, def_prof = tech_levels.resolve_pair("late")
    spec = replay._apply_spec_techs(spec, atk_prof, def_prof, duel=True)
    tmp_ctx: tempfile.TemporaryDirectory[str] | None = None
    lua_root = attack_ab.REPO_LUA
    if feature_overrides:
        tmp_ctx = tempfile.TemporaryDirectory()
        lua_root = _make_feature_lua_root(Path(tmp_ctx.name), feature_overrides)
    paths = attack_ab.configure_sim_paths(rt.paths_cls, lua_root, None)
    h = rt.scen_mod.build_attack_world(
        spec, difficulty=2, apply_stock_difficulty_cheats=False, enable_reserve_shift=False
    )
    h.seed = 1917
    bmap = real_maps.load_battlefield_map("sedan-d0")
    real_maps.apply_real_map(h, bmap, modtools_lua=None, duel=True, variant=0)
    h = replay.reverse_assets(h)
    world = h.world
    players = [h.ai_player, h.human_player]
    replay._apply_tech_profiles(world, h, players, "late")
    promoted: dict[int, int] = {}
    weapons.ensure_sniper_elites(world, players, promoted_counts=promoted)
    weapons.install_weapons(world, los_fn=bmap.has_los, promoted_counts=promoted)
    sim_truth.install_world_truth(world)
    world.local_ai_player_id = h.ai_player.id
    north_p, south_p, north_hq = h.human_player, h.ai_player, h.enemy_hq
    for obj in list(world.objects.values()):
        is_tr = "TRENCH" in obj.obj_type.upper()
        is_hq = "HQ" in obj.states or "COMMAND" in obj.obj_type.upper()
        if obj.valid and obj.owner_id == north_p.id and is_tr and not is_hq:
            world.kill_object(obj.id, count_as_loss=False)
    north_p.currency = 4000.0
    south_p.currency = 0.0
    for attr in STOCK_ATTRS:
        north_p.attributes[attr] = 12
        south_p.attributes[attr] = 0
    hosts = replay.boot_hosts(rt, h, paths, spec, ("old", "new"))
    def_host = hosts[1]
    advance = replay.make_clock(hosts)
    advance(2.0)
    earthworks.purchase(def_host, north_p, north_hq, 1917, list(HOLDFAST_TEMPLATE))
    advance(5.5)
    rt.runner_mod.register_preplaced_attack_assets(def_host, replay.reverse_assets(h))
    advance(7.0)

    south_cos = [
        o
        for o in world.objects.values()
        if o.valid and o.owner_id == south_p.id and o.classification == "Company" and "AR_TYPE_INFANTRY" in o.states
    ]
    for co in south_cos[2:]:
        world.kill_object(co.id, count_as_loss=False)
    for idx, co in enumerate(south_cos[:2]):
        co.occupied_trench_id = None
        co.x, co.y = 7400.0 + idx * 140.0, 4400.0

    tank_obj = None
    if spawn_def_tank:
        sim_object_cls = importlib.import_module("sim.attack.world").SimObject
        tank_id = max(world.objects.keys(), default=1000) + 1
        tank_obj = world.add_object(
            sim_object_cls(
                id=tank_id,
                name="HOLDFAST_DEF_TANK_01",
                obj_type="COMPANY_TANK_GERMAN_M4",
                classification="Company",
                owner_id=north_p.id,
                team_id=north_p.team_id,
                x=1200.0,
                y=7400.0,
                health=1000.0,
                max_health=1000.0,
                states={"AR_TYPE_TANK_HEAVY"},
                is_tank=True,
                base_speed=120.0,
                column_speed=140.0,
            )
        )
    if flip_flag_y_to_enemy:
        for obj in world.objects.values():
            if obj.valid and "CapturePoint" in obj.states and obj.x > 0 and obj.y > 0:
                obj.capture_owning_team = south_p.team_id
                obj.owner_id = south_p.id
    return {
        "world": world,
        "def_host": def_host,
        "advance": advance,
        "north_p": north_p,
        "south_p": south_p,
        "tank": tank_obj,
        "duration_s": duration_s,
        "tmp_ctx": tmp_ctx,
    }


@unittest.skipUnless(HAS_SIM_RUNTIME, "requires private sim.attack runtime")
class TestHoldfastRecording(unittest.TestCase):
    def test_gap7_defending_tank_physically_moves_toward_breakthrough_vs_off_switch(self) -> None:
        on_ctx = _setup_sedan_defence(duration_s=90.0, spawn_def_tank=True)
        tank_on = on_ctx["tank"]
        start_xy = (tank_on.x, tank_on.y)
        on_ctx["def_host"].start_battle_phase()
        world_on = on_ctx["world"]
        max_disp_on = 0.0
        for _ in range(90):
            on_ctx["advance"](world_on.now + 1.0)
            if tank_on.valid:
                max_disp_on = max(max_disp_on, _dist(start_xy[0], start_xy[1], tank_on.x, tank_on.y))
        self.assertEqual(len(world_on.lua_errors), 0)
        self.assertGreater(
            max_disp_on,
            600.0,
            f"Defending tank must physically move toward Flag Y breakthrough (moved only {max_disp_on:.1f}u)",
        )

        off_ctx = _setup_sedan_defence(
            duration_s=60.0, feature_overrides={"gap7_defence_tanks": False}, spawn_def_tank=True
        )
        try:
            tank_off = off_ctx["tank"]
            off_start = (tank_off.x, tank_off.y)
            off_ctx["def_host"].start_battle_phase()
            world_off = off_ctx["world"]
            for _ in range(60):
                off_ctx["advance"](world_off.now + 1.0)
            disp_off = _dist(off_start[0], off_start[1], tank_off.x, tank_off.y)
            self.assertEqual(len(world_off.lua_errors), 0)
            self.assertLess(
                disp_off,
                50.0,
                f"Baseline gap7_defence_tanks=false must leave defending tank stationary (moved {disp_off:.1f}u)",
            )
        finally:
            if off_ctx["tmp_ctx"] is not None:
                off_ctx["tmp_ctx"].cleanup()

    def test_gap7_flank_refusal_occupies_covering_side_trench_when_wing_flag_lost(self) -> None:
        ctx = _setup_sedan_defence(
            duration_s=90.0, spawn_def_tank=False, flip_flag_y_to_enemy=True
        )
        world = ctx["world"]
        north_p = ctx["north_p"]
        flank_trench = next(
            o
            for o in world.objects.values()
            if o.valid and o.owner_id == north_p.id and "TRENCH" in o.obj_type.upper() and _dist(o.x, o.y, 4600.0, 6200.0) < 300.0
        )
        ctx["def_host"].start_battle_phase()
        occupied_flank = False
        for _ in range(90):
            ctx["advance"](world.now + 1.0)
            for o in world.objects.values():
                if o.valid and o.owner_id == north_p.id and o.classification == "Company":
                    if o.occupied_trench_id == flank_trench.id:
                        occupied_flank = True
        self.assertEqual(len(world.lua_errors), 0)
        self.assertTrue(
            occupied_flank,
            "Spare company must physically enter covering flank-refusal trench (4600, 6200) after Flag Y loss",
        )

    def test_gap11_ally_attack_rpc_physically_moves_companies_in_recording(self) -> None:
        ctx = _setup_sedan_defence(duration_s=60.0, spawn_def_tank=False)
        world = ctx["world"]
        north_p = ctx["north_p"]
        ctx["def_host"].start_battle_phase()
        ctx["advance"](world.now + 5.0)
        target_x, target_y = 0.0, 1500.0
        def_host = ctx["def_host"]
        rpc_fn = def_host.get_user_global("AISendAttack") or def_host.get_user_global("V2_BC_RpcSendAtk")
        self.assertIsNotNone(rpc_fn, "AISendAttack RPC wrapper must be bound in def_host user env")
        payload = def_host._py_to_lua(
            {"ForceName": "AllyPush", "Target": {"x": target_x, "y": target_y}, "AnyInfantryCount": 2}
        )
        rpc_fn(payload)
        closest_after = 1e9
        for _ in range(55):
            ctx["advance"](world.now + 1.0)
            for o in world.objects.values():
                if o.valid and o.owner_id == north_p.id and o.classification == "Company":
                    closest_after = min(closest_after, _dist(o.x, o.y, target_x, target_y))
        self.assertEqual(len(world.lua_errors), 0)
        self.assertLess(
            closest_after,
            4500.0,
            f"AISendAttack RPC must physically advance companies toward (0, 1500) (closest={closest_after:.1f}u)",
        )


if __name__ == "__main__":
    unittest.main()
