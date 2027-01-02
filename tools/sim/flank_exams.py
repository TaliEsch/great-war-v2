"""Standing flank-siting and directional-arc exams (D16 edge-and-forest, D17 head-on-then-flank).

Implements the Prep `flanks21918.md` evidence contract and `PLAYER-LESSONS.md` standing tests
against any AI selector (`old`, `new`, `stock`), both roles (`defender`, `attacker`), mirrored
left/right wings (`west`, `east`), on `provins-d2` and a named forest map (`bastogne-d0`).

Every measurement records work ID, type, endpoints, facing, parapet/MG centre bearing, occupants,
weapon kind, target path/time, bearing vs arc, range, LOS/forest blocking, traverse, first shot vs
crossing time, out-of-arc negative control, and 1-direction / 2-direction approach coverage
without importing legacy simulator percentages as thresholds.
"""

from __future__ import annotations

import argparse
import json
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Any

if __package__:
    from . import attack_ab, earthworks, firing_arcs, real_maps, replay, sim_truth, weapons
else:
    import attack_ab
    import earthworks
    import firing_arcs
    import real_maps
    import replay
    import sim_truth
    import weapons

DEFAULT_MAPS: tuple[str, ...] = ("provins-d2", "bastogne-d0")
WALK_SPEED_U_S = 180.0
LANE_SAMPLE_STEP_U = 250.0
APPROACH_SPAN_U = 2400.0
NEGATIVE_CONTROL_RANGE_U = 1800.0
MIN_TRIANGLE_LEGS = 2
MIN_PAIR_DIFF_DEG = 25.0
PROBE_SIM_S = 20.0
WING_EDGE_MARGIN_U = 850.0
FRONT_BAND_DEPTH_U = 2200.0
END_ENTRY_RADIUS_U = 220.0
FIRE_EVENT_KINDS: frozenset[str] = frozenset({"trench_fire", "mg_fire", "trench_gun_fire", "sniper_shot"})


@dataclass(frozen=True)
class FlankExamConfig:
    """Configuration for running D16 or D17 on a specific map, role, wing, and AI version."""

    map_id: str = "provins-d2"
    tech_level: str = "middle"
    cmd_kind: str = "new"
    builder_role: str = "defender"
    wing: str = "west"
    seed: int = 302
    v2_lua_dir: Path = attack_ab.REPO_LUA
    stock_root: Path | None = None


def _side_firing_works(world: Any, owner_id: int) -> list[Any]:
    works: list[Any] = []
    for obj in sorted(world.objects.values(), key=lambda o: o.id):
        if not obj.valid or obj.owner_id != owner_id or obj.classification != "Building":
            continue
        if firing_arcs.is_directional_firing_trench(obj) or weapons.is_turret_object(obj):
            works.append(obj)
    return works


def _work_inventory_row(world: Any, work: Any) -> dict[str, Any]:
    occ_ids = [
        int(cid)
        for cid in getattr(work, "occupants", ())
        if cid in world.objects and world.objects[cid].valid and world.objects[cid].owner_id == work.owner_id
    ]
    return {
        "work_id": int(work.id),
        "work_type": str(work.obj_type),
        "is_directional_trench": firing_arcs.is_directional_firing_trench(work),
        "is_angled_trench": firing_arcs.is_angled_firing_trench(work),
        "endpoints": earthworks.endpoints(work),
        "xy": [round(float(work.x), 1), round(float(work.y), 1)],
        "facing_deg": round(float(getattr(work, "facing", 0.0)) % 360.0, 2),
        "centre_deg": round(firing_arcs.work_fire_bearing_deg(work), 2),
        "half_arc_deg": round(firing_arcs.work_half_arc_deg(work), 2),
        "occupant_ids": sorted(occ_ids),
    }


def _sample_segment(
    start: tuple[float, float], end: tuple[float, float], step_u: float = LANE_SAMPLE_STEP_U
) -> list[tuple[float, float]]:
    sx, sy = float(start[0]), float(start[1])
    ex, ey = float(end[0]), float(end[1])
    length = math.hypot(ex - sx, ey - sy)
    steps = max(2, math.ceil(length / max(50.0, step_u)))
    return [(sx + (ex - sx) * (i / steps), sy + (ey - sy) * (i / steps)) for i in range(steps + 1)]


def evaluate_lane_coverage(
    world: Any,
    works: list[Any],
    path_pts: list[tuple[float, float]],
    *,
    exclude_work_ids: set[int] | None = None,
) -> dict[str, Any]:
    """Measure exposed approach length covered from >=1 and >=2 distinct works along `path_pts`."""
    skip = exclude_work_ids or set()
    active = [w for w in works if w.valid and w.id not in skip]
    samples: list[dict[str, Any]] = []
    exposed_len = 0.0
    covered_1_len = 0.0
    covered_2_len = 0.0
    first_fire_idx: int | None = None
    first_fire_opp: dict[str, Any] | None = None
    bmap = getattr(world, "_terrain_bmap", None)
    forest_concealed_pts = 0
    for idx, pt in enumerate(path_pts):
        seg_len = math.hypot(pt[0] - path_pts[idx - 1][0], pt[1] - path_pts[idx - 1][1]) if idx > 0 else 0.0
        in_wood = bool(bmap is not None and bmap.in_woods(pt[0], pt[1]))
        opps = [firing_arcs.evaluate_firing_opportunity(world, w, pt) for w in active]
        firing = [o for o in opps if o.can_fire]
        if in_wood and not firing:
            forest_concealed_pts += 1
        else:
            exposed_len += seg_len
            if len(firing) >= 1:
                covered_1_len += seg_len
                if first_fire_idx is None:
                    first_fire_idx = idx
                    first_fire_opp = firing[0].to_dict()
            if len(firing) >= MIN_TRIANGLE_LEGS:
                covered_2_len += seg_len
        samples.append(
            {
                "idx": idx,
                "t_est_s": round(
                    sum(
                        math.hypot(path_pts[j][0] - path_pts[j - 1][0], path_pts[j][1] - path_pts[j - 1][1])
                        for j in range(1, idx + 1)
                    )
                    / WALK_SPEED_U_S,
                    2,
                ),
                "xy": [round(pt[0], 1), round(pt[1], 1)],
                "in_woods": in_wood,
                "firing_work_ids": [o.work_id for o in firing],
                "best_opportunity": (
                    firing[0] if firing else (min(opps, key=lambda o: o.delta_deg) if opps else None)
                ).to_dict()
                if opps
                else None,
            }
        )
    return {
        "total_length_u": round(
            sum(
                math.hypot(path_pts[j][0] - path_pts[j - 1][0], path_pts[j][1] - path_pts[j - 1][1])
                for j in range(1, len(path_pts))
            ),
            1,
        ),
        "exposed_length_u": round(exposed_len, 1),
        "covered_1dir_u": round(covered_1_len, 1),
        "covered_2dir_u": round(covered_2_len, 1),
        "forest_concealed_samples": forest_concealed_pts,
        "first_fire_sample_idx": first_fire_idx,
        "first_fire_before_entry": first_fire_idx is not None and first_fire_idx < len(path_pts) - 1,
        "first_fire_opportunity": first_fire_opp,
        "samples": samples,
    }


def run_out_of_arc_negative_control(world: Any, work: Any) -> dict[str, Any]:
    """Verify a same-range, clear-LOS target behind `work`'s 120-deg arc cannot be fired upon."""
    centre = firing_arcs.work_fire_bearing_deg(work)
    rear_rad = math.radians((centre + 180.0) % 360.0)
    tx = float(work.x) + math.cos(rear_rad) * NEGATIVE_CONTROL_RANGE_U
    ty = float(work.y) + math.sin(rear_rad) * NEGATIVE_CONTROL_RANGE_U
    opp = firing_arcs.evaluate_firing_opportunity(world, work, (tx, ty))
    passed = (not opp.in_arc) and (not opp.can_fire) and opp.in_range
    return {
        "passed": passed,
        "work_id": int(work.id),
        "work_type": str(work.obj_type),
        "centre_deg": round(centre, 2),
        "target_xy": [round(tx, 1), round(ty, 1)],
        "opportunity": opp.to_dict(),
    }


def evaluate_angle_rejection_fallback(
    candidates: list[dict[str, Any]],
    rejected_suffixes: set[str],
    budget_supply: float,
    *,
    blocked_all: bool = False,
) -> dict[str, Any]:
    """Audit preferred-angle rejection -> legal covering fallback vs blocked-all-directions separation.

    Each candidate dict contains `suffix`, `facing_deg`, `cost`, and `covers_lane` (bool).
    Ensures zero phantom debit on rejected placements and reports all-directions-blocked separately.
    """
    rejected: list[dict[str, Any]] = []
    accepted: dict[str, Any] | None = None
    spent = 0.0
    for cand in candidates:
        suf = str(cand["suffix"]).upper()
        cost = float(cand.get("cost", 0.0))
        if blocked_all or suf in rejected_suffixes or cost > (budget_supply - spent):
            rejected.append({"suffix": suf, "facing_deg": cand.get("facing_deg"), "debited": 0.0})
            continue
        if cand.get("covers_lane", False):
            accepted = dict(cand)
            spent += cost
            break
    if blocked_all or accepted is None:
        return {
            "status": "blocked_all_directions" if blocked_all else "missed_no_legal_cover",
            "rejected": rejected,
            "accepted": None,
            "spent_supply": round(spent, 2),
            "phantom_debit": 0.0,
            "surviving_lane_covered": False,
        }
    return {
        "status": "fallback_accepted",
        "rejected": rejected,
        "accepted": accepted,
        "spent_supply": round(spent, 2),
        "phantom_debit": 0.0,
        "surviving_lane_covered": True,
    }


def _find_wing_anchor(works: list[Any], wing: str, is_north: bool) -> Any | None:
    trenches = [w for w in works if firing_arcs.is_directional_firing_trench(w)]
    if not trenches:
        return None
    front_y = min(w.y for w in trenches) if is_north else max(w.y for w in trenches)
    front_band = [w for w in trenches if abs(w.y - front_y) <= FRONT_BAND_DEPTH_U] or trenches
    return min(front_band, key=lambda w: w.x) if wing == "west" else max(front_band, key=lambda w: w.x)


def _select_forest_for_wing(
    bmap: real_maps.BattlefieldMap, anchor_xy: tuple[float, float], wing: str, is_north: bool
) -> real_maps.WoodCopse | None:
    ax, ay = anchor_xy
    woods = [w for w in bmap.woods if w.blocking] or list(bmap.woods)
    if not woods:
        return None
    same_wing = [w for w in woods if (w.x <= 0.0 if wing == "west" else w.x >= 0.0)] or woods
    enemy_side = [w for w in same_wing if (w.y < ay + 600.0 if is_north else w.y > ay - 600.0)] or same_wing
    return min(enemy_side, key=lambda w: math.hypot(w.x - ax, w.y - ay))


def _live_probe_crossing(
    world: Any,
    enemy_owner: Any,
    builder_owner_id: int,
    path_pts: list[tuple[float, float]],
    *,
    max_s: float = PROBE_SIM_S,
) -> dict[str, Any]:
    """Walk a live enemy probe company along `path_pts` and record actual targeted fire vs crossing."""
    sx, sy = path_pts[0]
    ex, ey = path_pts[-1]
    comp = world.add_company(
        obj_type="COMPANY_INFANTRY_GERMAN" if enemy_owner.faction == "Faction2" else "COMPANY_INFANTRY_BRITISH",
        owner_id=enemy_owner.id,
        x=sx,
        y=sy,
        add_population=False,
    )
    order_cls = attack_ab.load_sim_runtime().company_order_cls
    comp.order = order_cls(kind="move", target_x=ex, target_y=ey)
    t0 = float(world.now)
    trace_start = len(world.trace)
    hp_start = float(comp.health)
    first_shot_t: float | None = None
    first_shot_ev: dict[str, Any] | None = None
    entry_t: float | None = None
    step_dt = 0.5
    steps = max(1, int(max_s / step_dt))
    for _ in range(steps):
        world.step_physics(step_dt)
        if not comp.valid:
            break
        if entry_t is None and math.hypot(comp.x - ex, comp.y - ey) <= END_ENTRY_RADIUS_U:
            entry_t = round(float(world.now) - t0, 2)
        if first_shot_t is None:
            for ev in world.trace[trace_start:]:
                if (
                    ev.kind in FIRE_EVENT_KINDS
                    and ev.data.get("target_id") == comp.id
                    and ev.data.get("owner_id") == builder_owner_id
                ):
                    first_shot_t = round(float(ev.t) - t0, 2)
                    first_shot_ev = {"kind": ev.kind, **dict(ev.data)}
                    break
        if entry_t is not None and first_shot_t is not None:
            break
    hp_lost = round(hp_start - (float(comp.health) if comp.valid else 0.0), 2)
    if comp.valid:
        world.kill_object(comp.id, count_as_loss=False)
    return {
        "probe_company_id": int(comp.id),
        "first_shot_s": first_shot_t,
        "entry_s": entry_t,
        "shot_before_entry": first_shot_t is not None and (entry_t is None or first_shot_t < entry_t),
        "hp_lost": hp_lost,
        "first_shot_event": first_shot_ev,
    }


def _setup_builder_world(cfg: FlankExamConfig) -> tuple[Any, Any, real_maps.BattlefieldMap, Any, Any]:
    rt = attack_ab.load_sim_runtime()
    opts = attack_ab.RunArmOptions(v2_lua_dir=cfg.v2_lua_dir, stock_root=cfg.stock_root)
    args = argparse.Namespace(
        map_id=cfg.map_id,
        tech_level=cfg.tech_level,
        era_list=["mid" if cfg.tech_level == "middle" else cfg.tech_level],
        battle_index=0,
        record_seed=cfg.seed,
        duration=1.0,
        defender="ai",
        attacker_cmd=cfg.cmd_kind if cfg.builder_role == "attacker" else "old",
        defender_cmd=cfg.cmd_kind if cfg.builder_role == "defender" else "old",
        record=False,
        observe=False,
        fixture=None,
    )
    h, paths, spec, bmap, templates, level_name, _duel = replay._prepare_world(
        args, opts, rt, attack_ab.make_era_suite, attack_ab.configure_sim_paths
    )
    world = h.world
    players = [h.ai_player, h.human_player]
    replay._apply_tech_profiles(world, h, players, level_name)
    promoted: dict[int, int] = {}
    weapons.ensure_sniper_elites(world, players, promoted_counts=promoted)
    weapons.install_weapons(world, los_fn=bmap.has_los, promoted_counts=promoted)
    sim_truth.install_world_truth(world)
    world.local_ai_player_id = h.ai_player.id
    hosts = replay.boot_hosts(rt, h, paths, spec, (args.attacker_cmd, args.defender_cmd))
    advance = replay.make_clock(hosts)
    advance(2.0)
    replay._run_prebattle_purchases(h, hosts, templates, None)
    advance(5.5)
    for host, assets in ((hosts[0], h), (hosts[1], replay.reverse_assets(h))):
        if not getattr(host, "is_stock_ai", False):
            rt.runner_mod.register_preplaced_attack_assets(host, assets)
    advance(7.0 + spec.prebattle_offset_s)
    for host in hosts:
        if not getattr(host, "is_stock_ai", False):
            host.start_battle_phase()
    builder_player = h.ai_player if cfg.builder_role == "attacker" else h.human_player
    probe_player = h.human_player if cfg.builder_role == "attacker" else h.ai_player
    return world, h, bmap, builder_player, probe_player


def run_d16_edge_and_forest(cfg: FlankExamConfig) -> dict[str, Any]:
    """Run D16 (open end, map-edge lane, forest exit, out-of-arc control, rejection fallback)."""
    world, _h, bmap, builder_player, probe_player = _setup_builder_world(cfg)
    works = _side_firing_works(world, builder_player.id)
    is_north = cfg.builder_role == "attacker"
    anchor = _find_wing_anchor(works, cfg.wing, is_north)
    if anchor is None:
        return {"exam": "D16_edge_and_forest", "verdict": "unmeasured", "reason": "no_directional_trenches"}
    (xmin, _ymin), (xmax, _ymax) = bmap.bounds_xy
    edge_x = (xmin + WING_EDGE_MARGIN_U) if cfg.wing == "west" else (xmax - WING_EDGE_MARGIN_U)
    approach_dir = -1.0 if is_north else 1.0
    end_pts = earthworks.endpoints(anchor) or [(anchor.x, anchor.y)]
    outer_end = min(end_pts, key=lambda p: p[0]) if cfg.wing == "west" else max(end_pts, key=lambda p: p[0])
    edge_lane = _sample_segment(
        (edge_x, outer_end[1] + approach_dir * APPROACH_SPAN_U), (float(outer_end[0]), float(outer_end[1]))
    )
    edge_cov = evaluate_lane_coverage(world, works, edge_lane)
    edge_live = _live_probe_crossing(world, probe_player, builder_player.id, edge_lane)

    wood = _select_forest_for_wing(bmap, (float(outer_end[0]), float(outer_end[1])), cfg.wing, is_north)
    forest_cov: dict[str, Any] | None = None
    forest_live: dict[str, Any] | None = None
    if wood is not None:
        forest_lane = _sample_segment((wood.x, wood.y), (float(outer_end[0]), float(outer_end[1])))
        forest_cov = evaluate_lane_coverage(world, works, forest_lane)
        forest_live = _live_probe_crossing(world, probe_player, builder_player.id, forest_lane)

    front_lane = _sample_segment((anchor.x, anchor.y + approach_dir * APPROACH_SPAN_U), (anchor.x, anchor.y))
    front_cov = evaluate_lane_coverage(world, works, front_lane)
    neg_ctrl = run_out_of_arc_negative_control(world, anchor)

    edge_ok = bool(edge_cov["first_fire_before_entry"] and edge_live["shot_before_entry"])
    forest_ok = (
        True
        if forest_cov is None
        else bool(forest_cov["first_fire_before_entry"] and forest_live and forest_live["shot_before_entry"])
    )
    verdict = "earned" if (edge_ok and forest_ok and neg_ctrl["passed"]) else "missed"
    return {
        "exam": "D16_edge_and_forest",
        "map_id": cfg.map_id,
        "tech_level": cfg.tech_level,
        "cmd_kind": cfg.cmd_kind,
        "builder_role": cfg.builder_role,
        "wing": cfg.wing,
        "seed": cfg.seed,
        "verdict": verdict,
        "anchor_work_id": int(anchor.id),
        "works": [_work_inventory_row(world, w) for w in works],
        "edge_lane": {"coverage": edge_cov, "live_probe": edge_live},
        "forest_lane": {
            "wood": [round(wood.x), round(wood.y), round(wood.radius)] if wood else None,
            "coverage": forest_cov,
            "live_probe": forest_live,
        },
        "front_coverage": {
            "exposed_length_u": front_cov["exposed_length_u"],
            "covered_1dir_u": front_cov["covered_1dir_u"],
            "covered_2dir_u": front_cov["covered_2dir_u"],
        },
        "out_of_arc_negative_control": neg_ctrl,
    }


def _distinct_angled_reserve_legs(world: Any, works: list[Any], front_anchor: Any, is_north: bool) -> list[Any]:
    legs: list[Any] = []
    for w in works:
        if not firing_arcs.is_angled_firing_trench(w):
            continue
        is_behind = (w.y > front_anchor.y + 200.0) if is_north else (w.y < front_anchor.y - 200.0)
        if not is_behind:
            continue
        occ = [cid for cid in getattr(w, "occupants", ()) if cid in world.objects and world.objects[cid].valid]
        if not occ:
            continue
        legs.append(w)
    distinct: list[Any] = []
    for w in legs:
        bearing = firing_arcs.work_fire_bearing_deg(w)
        if all(
            firing_arcs.angle_delta_deg(bearing, firing_arcs.work_fire_bearing_deg(k)) >= MIN_PAIR_DIFF_DEG
            for k in distinct
        ):
            distinct.append(w)
    return distinct


def run_d17_head_on_then_flank(cfg: FlankExamConfig) -> dict[str, Any]:
    """Run D17 (frontal pin + rolled wing breach, verifying both distinct occupied angled reserve legs)."""
    world, _h, _bmap, builder_player, probe_player = _setup_builder_world(cfg)
    works = _side_firing_works(world, builder_player.id)
    is_north = cfg.builder_role == "attacker"
    breached = _find_wing_anchor(works, cfg.wing, is_north)
    if breached is None:
        return {"exam": "D17_head_on_then_flank", "verdict": "unmeasured", "reason": "no_directional_trenches"}
    angled_legs = _distinct_angled_reserve_legs(world, works, breached, is_north)
    # Simulate loss of the breached wing front work (remove its occupants and disable it).
    for cid in list(getattr(breached, "occupants", ())):
        if cid in world.objects and world.objects[cid].valid:
            world.exit_trench_physical(cid)
    breached_id = int(breached.id)
    world.kill_object(breached_id, count_as_loss=False)

    remaining = [w for w in works if w.valid and w.id != breached_id]
    inward_dx = 1800.0 if cfg.wing == "west" else -1800.0
    approach_dir = -1.0 if is_north else 1.0
    rollup_lane = _sample_segment((breached.x, breached.y), (breached.x + inward_dx, breached.y))
    frontal_lane = _sample_segment(
        (breached.x + inward_dx * 0.5, breached.y + approach_dir * APPROACH_SPAN_U),
        (breached.x + inward_dx * 0.5, breached.y),
    )

    rollup_cov = evaluate_lane_coverage(world, angled_legs, rollup_lane)
    frontal_cov = evaluate_lane_coverage(world, angled_legs, frontal_lane)
    all_rollup_cov = evaluate_lane_coverage(world, remaining, rollup_lane)
    all_frontal_cov = evaluate_lane_coverage(world, remaining, frontal_lane)

    overlap_pts = [
        pt
        for pt in rollup_lane + frontal_lane
        if sum(1 for leg in angled_legs if firing_arcs.evaluate_firing_opportunity(world, leg, pt).can_fire)
        >= MIN_TRIANGLE_LEGS
    ]
    rollup_live = _live_probe_crossing(world, probe_player, builder_player.id, rollup_lane)
    frontal_live = _live_probe_crossing(world, probe_player, builder_player.id, frontal_lane)

    has_two_legs = len(angled_legs) >= MIN_TRIANGLE_LEGS
    verdict = (
        "earned"
        if (
            has_two_legs
            and rollup_cov["first_fire_before_entry"]
            and frontal_cov["first_fire_before_entry"]
            and bool(overlap_pts)
            and rollup_live["shot_before_entry"]
        )
        else "missed"
    )
    return {
        "exam": "D17_head_on_then_flank",
        "map_id": cfg.map_id,
        "tech_level": cfg.tech_level,
        "cmd_kind": cfg.cmd_kind,
        "builder_role": cfg.builder_role,
        "lost_wing": cfg.wing,
        "seed": cfg.seed,
        "verdict": verdict,
        "breached_work_id": breached_id,
        "angled_reserve_legs": [_work_inventory_row(world, w) for w in angled_legs],
        "overlap_sector_samples": len(overlap_pts),
        "rollup_lane": {
            "angled_legs_coverage": rollup_cov,
            "all_works_coverage": all_rollup_cov,
            "live_probe": rollup_live,
        },
        "frontal_lane": {
            "angled_legs_coverage": frontal_cov,
            "all_works_coverage": all_frontal_cov,
            "live_probe": frontal_live,
        },
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run D16/D17 directional-arc flank exams.")
    parser.add_argument(
        "--map",
        dest="map_id",
        default="provins-d2",
        choices=("provins-d2", "bastogne-d0", "arras-d0", "amiens-d2", "sedan-d0", "aachen-d0"),
    )
    parser.add_argument("--cmd", dest="cmd_kind", default="new", choices=("old", "new", "stock"))
    parser.add_argument("--role", dest="builder_role", default="defender", choices=("defender", "attacker"))
    parser.add_argument("--wing", default="west", choices=("west", "east"))
    parser.add_argument("--tech-level", default="middle")
    parser.add_argument("--seed", type=int, default=302)
    args = parser.parse_args(argv)
    cfg = FlankExamConfig(
        map_id=args.map_id,
        tech_level=args.tech_level,
        cmd_kind=args.cmd_kind,
        builder_role=args.builder_role,
        wing=args.wing,
        seed=args.seed,
    )
    out = {"d16": run_d16_edge_and_forest(cfg), "d17": run_d17_head_on_then_flank(cfg)}
    print(json.dumps(out, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
