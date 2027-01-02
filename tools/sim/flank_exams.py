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


def _work_legally_covers_lane(world: Any, work: Any, lane_pts: list[tuple[float, float]]) -> bool:
    max_r = firing_arcs.trench_range_u(str(getattr(work, "obj_type", "")))
    bmap = getattr(world, "_terrain_bmap", None)
    for pt in lane_pts:
        arc = firing_arcs.evaluate_work_arc(work, pt[0], pt[1])
        if not arc.in_arc:
            continue
        if math.hypot(pt[0] - arc.fire_xy[0], pt[1] - arc.fire_xy[1]) > max_r + 1e-6:
            continue
        if bmap is not None and not bmap.has_los(
            sim_truth.GroundPoint(float(work.x), float(work.y)), sim_truth.GroundPoint(pt[0], pt[1])
        ):
            continue
        return True
    return False


def evaluate_angle_rejection_fallback(
    world: Any,
    req_create: Any,
    player: Any,
    candidates: list[dict[str, Any]],
    lane_pts: list[tuple[float, float]],
) -> dict[str, Any]:
    """Audit preferred-angle rejection -> legal covering fallback through real `Request_Create_Structure`.

    Measures actual `player.currency` deltas across every rejected and accepted placement attempt
    (never hardcoding `phantom_debit`) and separates `blocked_all_directions` from `fallback_accepted`.
    """
    start_supply = float(player.currency)
    rejected: list[dict[str, Any]] = []
    accepted: dict[str, Any] | None = None
    phantom_debit = 0.0
    for cand in candidates:
        obj_type = str(cand["obj_type"])
        cx, cy = float(cand["x"]), float(cand["y"])
        facing_deg = float(cand.get("facing_deg", 0.0))
        player_ref = cand.get("player_ref", player)
        before_ids = set(world.objects)
        before_supply = float(player.currency)
        ref, err = req_create(player_ref, obj_type, cx, cy, facing_deg, True, False)
        after_supply = float(player.currency)
        debited = round(before_supply - after_supply, 4)
        if ref is None:
            if debited > 0.0:
                phantom_debit += debited
            rejected.append(
                {
                    "obj_type": obj_type,
                    "facing_deg": round(facing_deg, 2),
                    "error": str(err or "rejected"),
                    "debited": debited,
                }
            )
            continue
        new_ids = sorted(set(world.objects) - before_ids)
        created = world.objects[new_ids[0]] if new_ids else None
        covers = created is not None and _work_legally_covers_lane(world, created, lane_pts)
        if covers:
            accepted = {
                "obj_type": obj_type,
                "work_id": int(created.id),
                "facing_deg": round(facing_deg, 2),
                "debited": debited,
            }
            break
    spent = round(start_supply - float(player.currency), 2)
    phantom_out = round(phantom_debit, 4)
    if accepted is None:
        all_rejected = bool(candidates) and len(rejected) == len(candidates)
        return {
            "status": "blocked_all_directions" if all_rejected else "missed_no_legal_cover",
            "rejected": rejected,
            "accepted": None,
            "spent_supply": spent,
            "phantom_debit": phantom_out,
            "surviving_lane_covered": False,
        }
    return {
        "status": "fallback_accepted",
        "rejected": rejected,
        "accepted": accepted,
        "spent_supply": spent,
        "phantom_debit": phantom_out,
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


def _setup_builder_world(
    cfg: FlankExamConfig, *, start_battle: bool = True
) -> tuple[Any, Any, real_maps.BattlefieldMap, Any, Any, Any]:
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
        start_battle=start_battle,
    )
    h, _spec, bmap, hosts, _obs, _lvl = replay.setup_prebattle_world(
        args, opts, rt, attack_ab.make_era_suite, attack_ab.configure_sim_paths
    )
    builder_idx = 0 if cfg.builder_role == "attacker" else 1
    builder_player = h.ai_player if builder_idx == 0 else h.human_player
    probe_player = h.human_player if builder_idx == 0 else h.ai_player
    return h.world, h, bmap, builder_player, probe_player, hosts[builder_idx]


def _audit_d16_rejection_fallback(
    cfg: FlankExamConfig, anchor_xy: tuple[float, float], edge_lane: list[tuple[float, float]], is_north: bool
) -> dict[str, Any]:
    """Run real `Request_Create_Structure` preferred-site refusal + covering fallback audit on an isolated world."""
    world, _h, _bmap, builder_player, _probe_player, host = _setup_builder_world(cfg, start_battle=False)
    req_create = host._build_pgserver_lib()["Request_Create_Structure"]
    player_ref = host.ref(builder_player.id)
    preferred_suf = ("_05" if cfg.wing == "west" else "_01") if is_north else ("_04" if cfg.wing == "west" else "_02")
    fallback_suf = "_00" if is_north else "_03"
    pref_bearing = firing_arcs.PARAPET_SUFFIX_BEARING_DEG[preferred_suf]
    fall_bearing = firing_arcs.PARAPET_SUFFIX_BEARING_DEG[fallback_suf]
    rear_dir = 1.0 if is_north else -1.0
    out_dir = -1.0 if cfg.wing == "west" else 1.0
    builder_player.currency = max(float(builder_player.currency), 100.0)
    # Candidate 1 hits the occupied anchor footprint -> real `object is blocking build space.` refusal;
    # Candidate 2+ step onto nearby open flank ground covering `edge_lane` via real `Request_Create_Structure`.
    candidates = [
        {
            "obj_type": f"FIRING_TRENCH_BASIC{preferred_suf}",
            "x": anchor_xy[0],
            "y": anchor_xy[1],
            "facing_deg": pref_bearing,
            "player_ref": player_ref,
        },
        {
            "obj_type": f"FIRING_TRENCH_BASIC{preferred_suf}",
            "x": anchor_xy[0] + out_dir * 900.0,
            "y": anchor_xy[1] + rear_dir * 900.0,
            "facing_deg": pref_bearing,
            "player_ref": player_ref,
        },
        {
            "obj_type": f"FIRING_TRENCH_BASIC{fallback_suf}",
            "x": anchor_xy[0] + out_dir * 1200.0,
            "y": anchor_xy[1] + rear_dir * 1200.0,
            "facing_deg": fall_bearing,
            "player_ref": player_ref,
        },
    ]
    return evaluate_angle_rejection_fallback(world, req_create, builder_player, candidates, edge_lane)


def run_d16_edge_and_forest(cfg: FlankExamConfig) -> dict[str, Any]:
    """Run D16 (open end, map-edge lane, forest exit, out-of-arc control, real Request_Create_Structure fallback)."""
    world, _h, bmap, builder_player, probe_player, _host = _setup_builder_world(cfg)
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
    front_lane = _sample_segment((anchor.x, anchor.y + approach_dir * APPROACH_SPAN_U), (anchor.x, anchor.y))
    front_cov = evaluate_lane_coverage(world, works, front_lane)
    neg_ctrl = run_out_of_arc_negative_control(world, anchor)
    wood = _select_forest_for_wing(bmap, (float(outer_end[0]), float(outer_end[1])), cfg.wing, is_north)
    forest_lane = _sample_segment((wood.x, wood.y), (float(outer_end[0]), float(outer_end[1]))) if wood else None
    forest_cov = evaluate_lane_coverage(world, works, forest_lane) if forest_lane is not None else None
    work_rows = [_work_inventory_row(world, w) for w in works]
    anchor_id = int(anchor.id)
    anchor_xy = (float(anchor.x), float(anchor.y))

    # Run each live crossing probe on an isolated fresh world so probes never mutate each other.
    edge_live = _live_probe_crossing(world, probe_player, builder_player.id, edge_lane)
    forest_live: dict[str, Any] | None = None
    if forest_lane is not None:
        fw, _fh, _fb, f_builder, f_probe, _fhost = _setup_builder_world(cfg)
        forest_live = _live_probe_crossing(fw, f_probe, f_builder.id, forest_lane)
    rejection_audit = _audit_d16_rejection_fallback(cfg, anchor_xy, edge_lane, is_north)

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
        "anchor_work_id": anchor_id,
        "works": work_rows,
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
        "rejection_fallback": rejection_audit,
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


def _remove_breached_work_and_garrison(world: Any, breached: Any) -> int:
    """Remove a breached front work and its defeated garrison so rollup probes test reserve legs cleanly."""
    for cid in list(getattr(breached, "occupants", ())):
        if cid in world.objects and world.objects[cid].valid:
            world.exit_trench_physical(cid)
            world.kill_object(cid, count_as_loss=False)
    breached_id = int(breached.id)
    world.kill_object(breached_id, count_as_loss=False)
    return breached_id


def run_d17_head_on_then_flank(cfg: FlankExamConfig) -> dict[str, Any]:
    """Run D17 (frontal pin + rolled wing breach, verifying both distinct occupied angled reserve legs)."""
    world, _h, _bmap, builder_player, probe_player, _host = _setup_builder_world(cfg)
    works = _side_firing_works(world, builder_player.id)
    is_north = cfg.builder_role == "attacker"
    breached = _find_wing_anchor(works, cfg.wing, is_north)
    if breached is None:
        return {"exam": "D17_head_on_then_flank", "verdict": "unmeasured", "reason": "no_directional_trenches"}
    angled_legs = _distinct_angled_reserve_legs(world, works, breached, is_north)
    breached_xy = (float(breached.x), float(breached.y))
    breached_id = _remove_breached_work_and_garrison(world, breached)

    remaining = [w for w in works if w.valid and w.id != breached_id]
    inward_dx = 1800.0 if cfg.wing == "west" else -1800.0
    approach_dir = -1.0 if is_north else 1.0
    rollup_lane = _sample_segment(breached_xy, (breached_xy[0] + inward_dx, breached_xy[1]))
    frontal_lane = _sample_segment(
        (breached_xy[0] + inward_dx * 0.5, breached_xy[1] + approach_dir * APPROACH_SPAN_U),
        (breached_xy[0] + inward_dx * 0.5, breached_xy[1]),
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
    angled_leg_rows = [_work_inventory_row(world, w) for w in angled_legs]
    rollup_live = _live_probe_crossing(world, probe_player, builder_player.id, rollup_lane)

    # Isolate the frontal live probe on a fresh breached world so the rollup probe never mutates it.
    fw, _fh, _fb, f_builder, f_probe, _fhost = _setup_builder_world(cfg)
    f_breached = _find_wing_anchor(_side_firing_works(fw, f_builder.id), cfg.wing, is_north)
    if f_breached is not None:
        _remove_breached_work_and_garrison(fw, f_breached)
    frontal_live = _live_probe_crossing(fw, f_probe, f_builder.id, frontal_lane)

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
        "angled_reserve_legs": angled_leg_rows,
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
        default=DEFAULT_MAPS[0],
        choices=(*DEFAULT_MAPS, "arras-d0", "amiens-d2", "sedan-d0", "aachen-d0"),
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
