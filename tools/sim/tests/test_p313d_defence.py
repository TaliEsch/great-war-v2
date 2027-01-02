"""Standing P313d Sedan-D0 North defence regression test (2-trench template and 0-trench fallback).

Reproduces the exact P313d setup: Sedan-D0 North defender, 12,000 Supply, 20 German companies,
two south-facing flag trenches (-7180, 3620) and (7220, 3620), and two attackers marching on Flag Y
(7660, 5660). Runs in full when the private tactical simulator runtime is available; skips cleanly
otherwise so offline CI without the private runtime stays green.
"""

from __future__ import annotations

import math
import unittest

from tools.sim import attack_ab, earthworks, real_maps, replay, sim_truth, tech_levels, weapons

P313D_NORTH_TEMPLATE = (
    {"ObjectType": "FIRING_TRENCH_BASIC", "Position": {"X": -7180.0, "Y": 3620.0}, "Facing": 269.97802734375},
    {"ObjectType": "FIRING_TRENCH_BASIC", "Position": {"X": 7220.0, "Y": 3620.0}, "Facing": 269.97802734375},
)
FLAG_X_XY = (-7180.0, 5900.0)
FLAG_Y_XY = (7660.0, 5660.0)
FLAG_GARRISON_RADIUS_U = 2800.0
FLAG_APPROACH_RADIUS_U = 3200.0
FLAG_ORDER_RADIUS_U = 1500.0
HQ_HEAP_RADIUS_U = 1800.0
STOCK_ATTRS = (
    "InfantryCompanyGermanCount",
    "InfantryCompanyBritishCount",
    "InfantryCompanyFrenchCount",
    "InfantryCompanyCount",
)


def _dist(ax: float, ay: float, bx: float, by: float) -> float:
    return math.hypot(bx - ax, by - ay)


def build_sedan_north_defence(
    template_rows: tuple[dict, ...],
    cfg: dict[str, object] | None = None,
) -> dict[str, object]:
    opts = cfg or {}
    duration_s = float(opts.get("duration_s", 240.0))
    suite_era = str(opts.get("suite_era", "mid"))
    tech_era = str(opts.get("tech_era", "middle"))
    north_supply = float(opts.get("north_supply", 12000.0))
    north_stock = int(opts.get("north_stock", 20))
    lua_root = opts.get("lua_root")
    south_xy = opts.get("south_xy", (7660.0, 4200.0))
    rt = attack_ab.load_sim_runtime()
    spec = attack_ab.make_era_suite(suite_era, 1, 1, duration_s, runtime=rt)[-1]
    atk_prof, def_prof = tech_levels.resolve_pair(tech_era)
    spec = replay._apply_spec_techs(spec, atk_prof, def_prof, duel=True)
    paths = attack_ab.configure_sim_paths(rt.paths_cls, lua_root or attack_ab.REPO_LUA, None)
    h = rt.scen_mod.build_attack_world(
        spec, difficulty=2, apply_stock_difficulty_cheats=False, enable_reserve_shift=False
    )
    h.seed = 1917
    bmap = real_maps.load_battlefield_map("sedan-d0")
    real_maps.apply_real_map(h, bmap, modtools_lua=None, duel=True, variant=0)
    h = replay.reverse_assets(h)
    world = h.world
    players = [h.ai_player, h.human_player]
    replay._apply_tech_profiles(world, h, players, tech_era)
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
    north_p.currency = north_supply
    south_p.currency = 0.0
    for attr in STOCK_ATTRS:
        north_p.attributes[attr] = north_stock
        south_p.attributes[attr] = 0
    hosts = replay.boot_hosts(rt, h, paths, spec, ("old", "new"))
    def_host = hosts[1]
    advance = replay.make_clock(hosts)
    advance(2.0)
    before_tr = {
        o.id for o in world.objects.values() if o.valid and o.owner_id == north_p.id and "TRENCH" in o.obj_type.upper()
    }
    earthworks.purchase(def_host, north_p, north_hq, 1917, list(template_rows))
    bought = [
        o
        for o in world.objects.values()
        if o.valid and o.owner_id == north_p.id and "TRENCH" in o.obj_type.upper() and o.id not in before_tr
    ]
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
    sx, sy = south_xy
    for idx, co in enumerate(south_cos[:2]):
        co.occupied_trench_id = None
        co.x, co.y = sx + idx * 140.0, sy
    return {
        "world": world,
        "def_host": def_host,
        "advance": advance,
        "north_p": north_p,
        "south_p": south_p,
        "north_hq": north_hq,
        "bought": bought,
    }


def _run_sedan_north_defence(template_rows: tuple[dict, ...], duration_s: float = 240.0) -> dict[str, int | bool]:
    ctx = build_sedan_north_defence(template_rows, {"duration_s": duration_s})
    world = ctx["world"]
    def_host = ctx["def_host"]
    advance = ctx["advance"]
    north_p = ctx["north_p"]
    north_hq = ctx["north_hq"]
    bought = ctx["bought"]
    def_host.start_battle_phase()
    advance(world.now + duration_s)
    ncos = [
        o
        for o in world.objects.values()
        if o.valid and o.owner_id == north_p.id and o.classification == "Company" and "AR_TYPE_INFANTRY" in o.states
    ]
    flags = [o for o in world.objects.values() if o.valid and "CapturePoint" in o.states]
    flag_y = next(f for f in flags if f.x > 0 and f.y > 0)
    flag_x = next(f for f in flags if f.x < 0 and f.y > 0)
    return {
        "bought_trenches": len(bought),
        "ncos": len(ncos),
        "in_trench": sum(1 for c in ncos if c.occupied_trench_id is not None),
        "near_x": sum(1 for c in ncos if _dist(c.x, c.y, *FLAG_X_XY) <= FLAG_GARRISON_RADIUS_U),
        "near_y": sum(1 for c in ncos if _dist(c.x, c.y, *FLAG_Y_XY) <= FLAG_GARRISON_RADIUS_U),
        "moving_or_at_y": sum(
            1
            for c in ncos
            if _dist(c.x, c.y, *FLAG_Y_XY) <= FLAG_APPROACH_RADIUS_U
            or (
                c.order is not None
                and c.order.target_x is not None
                and _dist(c.order.target_x, c.order.target_y, *FLAG_Y_XY) <= FLAG_ORDER_RADIUS_U
            )
        ),
        "near_hq": sum(1 for c in ncos if _dist(c.x, c.y, north_hq.x, north_hq.y) <= HQ_HEAP_RADIUS_U),
        "x_held": flag_x.capture_owning_team == north_p.team_id,
        "y_held": flag_y.capture_owning_team == north_p.team_id,
        "lua_errors": len(world.lua_errors),
    }


class TestP313dSedanNorthDefence(unittest.TestCase):
    def _require_sim_runtime(self) -> None:
        try:
            attack_ab.load_sim_runtime()
        except (RuntimeError, ImportError) as exc:
            self.skipTest(f"private tactical sim runtime unavailable: {exc}")

    def test_p313d_two_flag_trenches_bought_garrisoned_and_reserves_forward(self) -> None:
        self._require_sim_runtime()
        res = _run_sedan_north_defence(P313D_NORTH_TEMPLATE)
        self.assertEqual(res["lua_errors"], 0)
        self.assertEqual(res["bought_trenches"], 2)
        self.assertGreaterEqual(res["in_trench"], 4)
        self.assertGreaterEqual(res["near_x"], 2)
        self.assertGreaterEqual(res["near_y"], 2)
        self.assertLessEqual(res["near_hq"], 2)
        self.assertTrue(res["x_held"])
        self.assertTrue(res["y_held"])

    def test_p313d_zero_trench_fallback_reinforces_and_defends_both_flags(self) -> None:
        self._require_sim_runtime()
        res = _run_sedan_north_defence(())
        self.assertEqual(res["lua_errors"], 0)
        self.assertEqual(res["bought_trenches"], 0)
        self.assertGreaterEqual(res["ncos"], 8)
        self.assertGreaterEqual(res["near_x"], 2)
        self.assertGreaterEqual(res["moving_or_at_y"], 2)
        self.assertTrue(res["x_held"])
        self.assertTrue(res["y_held"])


if __name__ == "__main__":
    unittest.main()
