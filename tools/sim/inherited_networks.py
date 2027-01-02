"""Canonical inherited-trench start states, pre-plan ledger, and pre-battle transaction logging (Point 15).

Models carried-over battlefield trench networks in the exact form the game hands them over
(`FIRING_TRENCH_*`, `COMMUNICATION_TRENCH_*`, XML `max_health=800`, damaged HP, `facing`,
`max_occupation=2`, trench links, and initial company occupancy) across four standing start states:
  1. `own_intact`        - own pre-existing intact firing + support + comm network
  2. `own_damaged`       - own partly destroyed network (damaged works + genuine flank gap)
  3. `captured_reversed` - captured enemy network facing 180 deg away (empty + occupied works)
  4. `both_inherited`    - both sides start with pre-existing intact/damaged networks

Retains an immutable pre-plan ledger (frozen BEFORE any AI purchase/upgrade/repair/move) and
chronologically ordered pre-clock structure transactions so Prep and Line can audit AI-MUST-HAVES
Point 15 independently.
"""

from __future__ import annotations

import math
from typing import Any

if __package__:
    from . import deployment, earthworks, firing_arcs, sim_truth
else:
    import deployment
    import earthworks
    import firing_arcs
    import sim_truth

INHERITED_STATES: tuple[str, ...] = (
    "own_intact",
    "own_damaged",
    "captured_reversed",
    "both_inherited",
)

TRENCH_BASIC_HP = 800.0
DAMAGED_HP_PRIMARY = 401.5
DAMAGED_HP_SECONDARY = 317.5
WRONG_FACING_THRESHOLD_DEG = 105.0
OBSOLETE_FLAG_DIST_U = 6500.0
FRONT_X_BAYS: tuple[float, ...] = (-4800.0, -1600.0, 1600.0, 4800.0)
REAR_X_BAYS: tuple[float, ...] = (-2400.0, 2400.0)
DEFAULT_FRONT_Y = 3400.0
OCCUPIED_REVERSED_MAX = 2
MIN_PAIR_LEN = 2
HALF_CIRCLE_DEG = 180.0


def _is_firing_trench_type(obj_type: str) -> bool:
    up = str(obj_type or "").upper()
    return up.startswith(("FIRING_TRENCH_", "TRENCH_TRIANGLE_TEST", "TRENCH_RESERVE_BUNKER"))


def _side_geometry(world: Any, player: Any, bmap: Any | None) -> tuple[bool, float, float, float]:
    """Return `(is_north, threat_facing_deg, front_y, rear_y)` for `player`."""
    hq = next(
        (o for o in world.objects.values() if o.valid and o.owner_id == player.id and deployment.is_hq_object(o)),
        None,
    )
    if hq is not None:
        is_north = float(hq.y) >= 0.0
        hq_y = float(hq.y)
    elif bmap is not None:
        is_north = True
        hq_y = float(bmap.north_hq[1])
    else:
        is_north = getattr(player, "team_id", 0) == 0
        hq_y = 8000.0 if is_north else -8000.0

    sign = 1.0 if is_north else -1.0
    threat_facing = 270.0 if is_north else 90.0
    flags = [
        o for o in world.objects.values() if o.valid and deployment.is_cp_object(o) and (float(o.y) >= 0.0) == is_north
    ]
    if flags:
        avg_flag_y = sum(float(f.y) for f in flags) / len(flags)
        front_y = avg_flag_y
    else:
        front_y = sign * DEFAULT_FRONT_Y
    rear_y = front_y + sign * min(2400.0, max(1600.0, abs(hq_y - front_y) * 0.45))
    return is_north, threat_facing, round(front_y, 1), round(rear_y, 1)


def _clear_side_non_core_buildings(world: Any, owner_id: int) -> None:
    """Remove pre-existing non-HQ/non-flag/non-entrance buildings for `owner_id` before seeding."""
    removed_ids: set[int] = set()
    for obj in list(world.objects.values()):
        if not obj.valid or obj.owner_id != owner_id or obj.classification != "Building":
            continue
        if deployment.is_hq_object(obj) or deployment.is_cp_object(obj):
            continue
        if (
            "ReinforcementSpawnMagnet" in getattr(obj, "states", ())
            or "REINFORCEMENT_SPAWN_POINT" in str(getattr(obj, "obj_type", "")).upper()
        ):
            continue
        obj.valid = False
        occ_list = getattr(obj, "occupants", None)
        if isinstance(occ_list, list):
            occ_list.clear()
        removed_ids.add(obj.id)
    if removed_ids:
        for obj in world.objects.values():
            if obj.valid and getattr(obj, "occupied_trench_id", None) in removed_ids:
                obj.occupied_trench_id = None
                obj.states.discard("ManningTrench")
                obj.states.discard("InTrench")


def _spawn_inherited_trench(
    world: Any,
    owner_id: int,
    spec: tuple[str, str, float, float, float, float | None],
) -> Any:
    name, obj_type, x, y, facing, health = spec
    tr = world.add_trench(
        name=name,
        obj_type=obj_type,
        owner_id=owner_id,
        x=float(x),
        y=float(y),
        max_occupation=sim_truth.FIRING_TRENCH_MAX_OCCUPATION,
    )
    earthworks.configure_structure(tr, obj_type, facing)
    max_hp = float(getattr(tr, "max_health", TRENCH_BASIC_HP) or TRENCH_BASIC_HP)
    if max_hp <= 0.0:
        max_hp = TRENCH_BASIC_HP
        tr.max_health = max_hp
    if health is not None:
        tr.health = max(1.0, min(max_hp, float(health)))
    else:
        tr.health = max_hp
    return tr


def _seed_side_network(
    world: Any,
    player: Any,
    bmap: Any | None,
    *,
    mode: str,
) -> list[int]:
    """Seed one side's inherited network (`intact` | `damaged` | `reversed`) and return created IDs."""
    _clear_side_non_core_buildings(world, player.id)
    is_north, threat_facing, front_y, rear_y = _side_geometry(world, player, bmap)
    fwd_suffix = "00" if is_north else "03"
    rev_suffix = "03" if is_north else "00"
    use_reversed = mode == "reversed"
    suffix = rev_suffix if use_reversed else fwd_suffix
    facing = (threat_facing + HALF_CIRCLE_DEG) % 360.0 if use_reversed else threat_facing
    ft_type = f"FIRING_TRENCH_BASIC_{suffix}"
    tag = "N" if is_north else "S"

    created: list[int] = []
    front_objs: list[Any] = []
    if mode == "damaged":
        # 3 front trenches (2 damaged, 1 intact) + genuine flank gap at bay 3 (+4800).
        front_specs: tuple[tuple[float, float], ...] = (
            (FRONT_X_BAYS[0], DAMAGED_HP_PRIMARY),
            (FRONT_X_BAYS[1], TRENCH_BASIC_HP),
            (FRONT_X_BAYS[2], DAMAGED_HP_SECONDARY),
        )
    else:
        front_specs = tuple((bx, TRENCH_BASIC_HP) for bx in FRONT_X_BAYS)

    for idx, (bx, hp) in enumerate(front_specs):
        tr = _spawn_inherited_trench(world, player.id, (f"INH_{tag}_FRONT_{idx}", ft_type, bx, front_y, facing, hp))
        front_objs.append(tr)
        created.append(tr.id)

    rear_specs: tuple[tuple[float, float], ...]
    if mode == "damaged":
        rear_specs = ((REAR_X_BAYS[0], DAMAGED_HP_PRIMARY), (REAR_X_BAYS[1], TRENCH_BASIC_HP))
    elif mode == "reversed":
        rear_specs = ((0.0, TRENCH_BASIC_HP),)
    else:
        rear_specs = ((REAR_X_BAYS[0], TRENCH_BASIC_HP), (REAR_X_BAYS[1], TRENCH_BASIC_HP))

    rear_objs: list[Any] = []
    for idx, (rx, hp) in enumerate(rear_specs):
        tr = _spawn_inherited_trench(world, player.id, (f"INH_{tag}_REAR_{idx}", ft_type, rx, rear_y, facing, hp))
        rear_objs.append(tr)
        created.append(tr.id)

    # Connect rear works to nearest front works via communication trenches and trench graph links.
    comm_y = round((front_y + rear_y) * 0.5, 1)
    for idx, r_obj in enumerate(rear_objs):
        if not front_objs:
            break
        nearest_f = min(front_objs, key=lambda f: abs(float(f.x) - float(r_obj.x)))
        comm_x = round((float(r_obj.x) + float(nearest_f.x)) * 0.5, 1)
        comm = _spawn_inherited_trench(
            world,
            player.id,
            (f"INH_{tag}_COMM_{idx}", "COMMUNICATION_TRENCH_01", comm_x, comm_y, threat_facing, TRENCH_BASIC_HP),
        )
        created.append(comm.id)
        if hasattr(world, "connect_trenches"):
            world.connect_trenches(r_obj.id, comm.id)
            world.connect_trenches(comm.id, nearest_f.id)

    # On captured_reversed, place up to 2 own infantry companies in 2 reversed works (for relocation tests)
    # while leaving remaining captured works empty (for avoidance tests).
    if use_reversed and front_objs:
        inf = [
            o
            for o in world.objects.values()
            if o.valid
            and o.owner_id == player.id
            and o.classification == "Company"
            and not getattr(o, "is_tank", False)
            and not getattr(o, "is_artillery", False)
            and not getattr(o, "is_aircraft", False)
        ]
        for comp, tr in zip(inf[:OCCUPIED_REVERSED_MAX], front_objs[:OCCUPIED_REVERSED_MAX], strict=False):
            _seat_company_in_trench(world, comp, tr)

    return created


def _seat_company_in_trench(world: Any, comp: Any, tr: Any) -> None:
    """Seat `comp` cleanly into `tr`, syncing occupants list, `occupied_trench_id`, and trench states."""
    if hasattr(world, "enter_trench_physical"):
        world.enter_trench_physical(comp.id, tr.id)
        comp.states.add("ManningTrench")
        comp.states.add("InTrench")
        return
    prev_tid = getattr(comp, "occupied_trench_id", None)
    if prev_tid is not None and prev_tid != tr.id:
        prev_tr = world.objects.get(prev_tid)
        prev_occ = getattr(prev_tr, "occupants", None) if prev_tr is not None else None
        if isinstance(prev_occ, list) and comp.id in prev_occ:
            prev_occ.remove(comp.id)
    comp.x = float(tr.x)
    comp.y = float(tr.y)
    comp.occupied_trench_id = tr.id
    occ_list = getattr(tr, "occupants", None)
    if isinstance(occ_list, list) and comp.id not in occ_list:
        occ_list.append(comp.id)
    comp.states.add("ManningTrench")
    comp.states.add("InTrench")


def apply_inherited_state(
    world: Any,
    players: list[Any],
    state_name: str,
    *,
    bmap: Any | None = None,
    subject_side: int = 0,
) -> list[int]:
    """Seed one of the four canonical Point 15 inherited trench states onto `world` before pre-battle."""
    if state_name in ("none", "", None):
        return []
    if state_name not in INHERITED_STATES:
        msg = f"Unknown inherited state: {state_name!r} (expected one of {INHERITED_STATES})"
        raise ValueError(msg)
    if not players or not (0 <= subject_side < len(players)):
        msg = f"Invalid subject_side={subject_side} for {len(players)} player(s)"
        raise ValueError(msg)

    created: list[int] = []
    if state_name == "own_intact":
        created.extend(_seed_side_network(world, players[subject_side], bmap, mode="intact"))
    elif state_name == "own_damaged":
        created.extend(_seed_side_network(world, players[subject_side], bmap, mode="damaged"))
    elif state_name == "captured_reversed":
        created.extend(_seed_side_network(world, players[subject_side], bmap, mode="reversed"))
    elif state_name == "both_inherited":
        created.extend(_seed_side_network(world, players[0], bmap, mode="intact"))
        if len(players) >= MIN_PAIR_LEN:
            created.extend(_seed_side_network(world, players[1], bmap, mode="damaged"))

    earthworks.apply_trench_capacities(world)
    return created


def _connected_trench_ids(world: Any, oid: int, building_ids: list[int]) -> list[int]:
    adj = getattr(world, "trench_links", None)
    if isinstance(adj, dict) and oid in adj:
        return sorted(int(x) for x in adj[oid] if int(x) != oid)
    if hasattr(world, "is_trench_connected"):
        return sorted(
            other for other in building_ids if other != oid and bool(world.is_trench_connected(oid, other, False))
        )
    return []


def _classify_inherited_work(
    obj: Any,
    kind: str,
    facing_vs_threat: float | None,
    nearest_flag_dist: float | None,
) -> tuple[str, str]:
    obj_type = str(getattr(obj, "obj_type", ""))
    result: tuple[str, str]
    if kind == "HQ":
        result = ("hq", "command_hq")
    elif "COMMUNICATION_TRENCH" in obj_type.upper():
        result = ("comm", "communication_link")
    elif not _is_firing_trench_type(obj_type):
        result = ("support", f"support_{kind}")
    elif facing_vs_threat is not None and facing_vs_threat >= WRONG_FACING_THRESHOLD_DEG:
        result = ("wrong_facing", f"facing_offset_{facing_vs_threat:.0f}deg_away_from_threat")
    elif nearest_flag_dist is not None and nearest_flag_dist > OBSOLETE_FLAG_DIST_U:
        result = ("obsolete", f"far_from_flags_{nearest_flag_dist:.0f}u")
    else:
        hp = float(getattr(obj, "health", 0.0) or 0.0)
        max_hp = float(getattr(obj, "max_health", 0.0) or 0.0)
        if max_hp > 0.0 and hp < max_hp - 1e-3:
            result = ("repairable", f"damaged_{hp:.1f}_of_{max_hp:.1f}")
        else:
            result = ("useful", "intact_forward_facing")
    return result


def freeze_pre_plan_ledger(
    world: Any,
    players: list[Any],
    *,
    bmap: Any | None = None,
    state_name: str = "none",
    subject_side: int = 0,
) -> dict[str, Any]:
    """Freeze immutable pre-plan work/unit ledger before any AI pre-battle purchase or move."""
    pid_to_side = {p.id: idx for idx, p in enumerate(players)}
    threat_by_side = {idx: _side_geometry(world, p, bmap)[1] for idx, p in enumerate(players)}
    flags = [o for o in world.objects.values() if o.valid and deployment.is_cp_object(o)]
    occupants_by_trench: dict[int, list[int]] = {}
    for obj in world.objects.values():
        if obj.valid and obj.classification == "Company" and getattr(obj, "occupied_trench_id", None) is not None:
            tid = int(obj.occupied_trench_id)
            occupants_by_trench.setdefault(tid, []).append(int(obj.id))

    building_ids = sorted(
        int(o.id)
        for o in world.objects.values()
        if o.valid and o.classification == "Building" and not deployment.is_cp_object(o)
    )
    works: list[dict[str, Any]] = []
    work_class_by_id: dict[int, str] = {}
    for oid in building_ids:
        obj = world.objects[oid]
        kind = earthworks.classify_object(obj)
        if kind in ("flag", "entrance"):
            continue
        side = pid_to_side.get(obj.owner_id, 2)
        facing_raw = getattr(obj, "facing", None)
        facing = None if facing_raw is None else round(float(facing_raw) % 360.0, 2)
        threat_deg = threat_by_side.get(side)
        if facing is None and _is_firing_trench_type(str(getattr(obj, "obj_type", ""))):
            bearing = firing_arcs.trench_fire_bearing_deg(obj)
            facing = round(bearing % 360.0, 2)
        facing_offset = (
            round(firing_arcs.angle_delta_deg(facing, threat_deg), 2)
            if facing is not None and threat_deg is not None
            else None
        )
        nearest_flag_id: int | None = None
        nearest_flag_dist: float | None = None
        if flags:
            nf = min(flags, key=lambda f: math.hypot(float(f.x) - float(obj.x), float(f.y) - float(obj.y)))
            nearest_flag_id = int(nf.id)
            nearest_flag_dist = round(math.hypot(float(nf.x) - float(obj.x), float(nf.y) - float(obj.y)), 1)
        wclass, reason = _classify_inherited_work(obj, kind, facing_offset, nearest_flag_dist)
        work_class_by_id[oid] = wclass
        pts = earthworks.endpoints(obj)
        works.append(
            {
                "id": oid,
                "owner_id": obj.owner_id,
                "side": side,
                "obj_type": str(getattr(obj, "obj_type", "")),
                "kind": kind,
                "x": round(float(obj.x), 1),
                "y": round(float(obj.y), 1),
                "endpoints": [[round(float(px), 1), round(float(py), 1)] for px, py in pts] if pts else None,
                "facing": facing,
                "facing_vs_threat_deg": facing_offset,
                "health": round(float(getattr(obj, "health", 0.0) or 0.0), 2),
                "max_health": round(float(getattr(obj, "max_health", 0.0) or 0.0), 2),
                "level": firing_arcs.trench_tier(str(getattr(obj, "obj_type", ""))),
                "capacity": int(getattr(obj, "max_occupation", 0) or 0),
                "occupants": sorted(occupants_by_trench.get(oid, ())),
                "links": _connected_trench_ids(world, oid, building_ids),
                "nearest_flag_id": nearest_flag_id,
                "nearest_flag_dist": nearest_flag_dist,
                "classification": wclass,
                "reason": reason,
            }
        )

    units: list[dict[str, Any]] = []
    for oid in sorted(world.objects):
        obj = world.objects[oid]
        if not obj.valid or obj.classification != "Company":
            continue
        if getattr(obj, "is_artillery", False) or getattr(obj, "is_aircraft", False):
            continue
        occ = getattr(obj, "occupied_trench_id", None)
        occ_id = None if occ is None else int(occ)
        units.append(
            {
                "id": int(oid),
                "owner_id": obj.owner_id,
                "side": pid_to_side.get(obj.owner_id, 2),
                "obj_type": str(getattr(obj, "obj_type", "")),
                "x": round(float(obj.x), 1),
                "y": round(float(obj.y), 1),
                "occupied_trench_id": occ_id,
                "initial_work_class": work_class_by_id.get(occ_id) if occ_id is not None else None,
            }
        )

    return {
        "state_name": state_name,
        "subject_side": subject_side,
        "pre_plan_supply": [round(float(p.currency), 1) for p in players],
        "works": works,
        "units": units,
    }
