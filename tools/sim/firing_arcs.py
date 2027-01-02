"""Directional 120-degree firing-trench parapet arcs, forest LOS enforcement, and shot telemetry.

Enforces verified build-17044257 earthworks geometry across every tactical battle:
- Firing trenches (`FIRING_TRENCH_*_00.._05`, `TRENCH_TRIANGLE_TEST*_00.._05`) fire through a
  120-degree (`+/-60 deg`) forward parapet arc around the piece's outward normal:
    `_00` -> 270.0 deg (S), `_01` -> 329.04 deg (SE), `_02` -> 30.96 deg (NE),
    `_03` -> 90.0 deg (N), `_04` -> 149.04 deg (NW), `_05` -> 210.96 deg (SW).
- HQs (`TRENCH_HQ_TRIANGLE`) and reserve bunkers (`TRENCH_RESERVE_BUNKER`) retain 360-degree fire.
- MG spurs (`TRENCH_SPUR_MG_*`) rotate 180 degrees from connector facing with a 120-degree arc
  (shared single source of truth imported by `weapons` and `exam_hooks`).
- Ensures terrain and forest LOS always gate direct infantry fire even when no smoke zones exist
  on the map, and records structured per-opportunity/shot telemetry (`trench_fire`, enriched
  `mg_fire`/`trench_gun_fire`) for flank-siting exams (D16/D17) and `AI-MUST-HAVES` audits.
"""

from __future__ import annotations

import math
from dataclasses import dataclass
from typing import Any

if __package__:
    from . import deployment
else:
    import deployment

TURRET_TOKENS: tuple[str, ...] = (
    "SPUR_MG",
    "TURRET_MG",
    "TURRET_FORT_MACHINE_GUN",
    "TURRET_FORT_CANNON",
    "TURRET_CANNON",
)
LATTICE_PREFIXES: tuple[str, ...] = (
    "FIRING_TRENCH_",
    "COMMUNICATION_TRENCH_",
    "TRENCH_RESERVE_BUNKER",
    "TRENCH_TRIANGLE_TEST",
)


class GroundPoint:
    """Lightweight point object for terrain LOS queries without per-call class allocation."""

    __slots__ = ("is_aircraft", "is_balloon", "is_tank", "x", "y")

    def __init__(self, x: float, y: float) -> None:
        self.x = x
        self.y = y
        self.is_aircraft = False
        self.is_balloon = False
        self.is_tank = False


def trench_endpoints(obj: Any) -> list[tuple[int, int]] | None:
    """Grid endpoints for a lattice trench/HQ piece, independent of render zoom."""
    kind = str(getattr(obj, "obj_type", "")).upper()
    if not kind.startswith(LATTICE_PREFIXES) and not deployment.is_hq_object(obj):
        return None
    scale = 0.5 if kind.startswith("COMMUNICATION_") else 1.0
    if kind.endswith(("_01", "_04")):
        dx, dy = 480, 800
    elif kind.endswith(("_02", "_05")):
        dx, dy = 480, -800
    else:
        dx, dy = 960, 0
    return [(round(obj.x + sign * dx * scale), round(obj.y + sign * dy * scale)) for sign in (-1, 1)]


# Verified parapet outward-normal bearings in standard math degrees (0=+X/E, 90=+Y/N, 270=-Y/S).
PARAPET_SUFFIX_BEARING_DEG: dict[str, float] = {
    "_00": 270.0,
    "_01": 329.04,
    "_02": 30.96,
    "_03": 90.0,
    "_04": 149.04,
    "_05": 210.96,
}
ANGLED_TRENCH_SUFFIXES: frozenset[str] = frozenset({"_01", "_02", "_04", "_05"})

TRENCH_HALF_ARC_DEG = 60.0  # 120-degree parapet arc (+/-60 deg)
SPUR_MG_HALF_ARC_DEG = 60.0  # Trench_Spur_MG_*.xml FireArcDegrees=120 / MaxRotationAngle=60
TURRET_MG_HALF_ARC_DEG = 60.0  # Turret_MG_*.xml MaxRotationAngle=60 (+/-60 deg = 120 deg sweep)
FIELD_CANNON_HALF_ARC_DEG = 70.0  # Light field / trench gun FireArcDegrees=140
FULL_CIRCLE_HALF_ARC_DEG = 180.0
DEFAULT_RIFLE_RANGE_U = 3200.0
TRENCH_RANGE_BONUS_U: dict[int, float] = {1: 0.0, 2: 200.0, 3: 300.0}
DEFAULT_MG_RANGE_U = 4000.0
DEFAULT_CANNON_RANGE_U = 4000.0
FORT_CANNON_RANGE_U = 2400.0
TRENCH_FIRE_EVENT_INTERVAL_S = 4.0
CLOSE_MELEE_DIST_U = 120.0
FOREST_FIRE_REVEAL_RADIUS_U = 900.0
MIN_ANGLED_OFFSET_DEG = 20.0
SUFFIX_LEN = 3
ENDPOINT_PAIR_LEN = 2
MIN_FACING_EPS = 1e-3
MIN_DIST_EPS = 1.0
MAX_TRACE_SNAPSHOT_RANGE = 1e9


@dataclass(frozen=True)
class ArcEvaluation:
    """Geometric bearing vs firing-arc check for one firing work and one target point."""

    in_arc: bool
    centre_deg: float
    bearing_deg: float
    delta_deg: float
    half_arc_deg: float
    fire_xy: tuple[float, float]


@dataclass(frozen=True)
class FiringOpportunity:
    """Complete evidence record for one work's firing opportunity against a target point."""

    work_id: int
    work_type: str
    facing_deg: float
    centre_deg: float
    half_arc_deg: float
    occupant_ids: tuple[int, ...]
    weapon_kind: str
    target_xy: tuple[float, float]
    range_u: float
    max_range_u: float
    in_range: bool
    bearing_deg: float
    delta_deg: float
    in_arc: bool
    los_clear: bool
    forest_blocked: bool
    smoke_blocked: bool
    can_fire: bool
    traverse_deg: float

    def to_dict(self) -> dict[str, Any]:
        return {
            "work_id": self.work_id,
            "work_type": self.work_type,
            "facing_deg": round(self.facing_deg, 2),
            "centre_deg": round(self.centre_deg, 2),
            "half_arc_deg": round(self.half_arc_deg, 2),
            "occupant_ids": list(self.occupant_ids),
            "weapon_kind": self.weapon_kind,
            "target_xy": [round(self.target_xy[0], 1), round(self.target_xy[1], 1)],
            "range_u": round(self.range_u, 1),
            "max_range_u": round(self.max_range_u, 1),
            "in_range": self.in_range,
            "bearing_deg": round(self.bearing_deg, 2),
            "delta_deg": round(self.delta_deg, 2),
            "in_arc": self.in_arc,
            "los_clear": self.los_clear,
            "forest_blocked": self.forest_blocked,
            "smoke_blocked": self.smoke_blocked,
            "can_fire": self.can_fire,
            "traverse_deg": round(self.traverse_deg, 2),
        }


class TruthCombatGateList(list[Any]):
    """Empty-iterable list subclass that evaluates truthy so world combat always invokes LOS/arc checks."""

    def __bool__(self) -> bool:
        return True


def bearing_deg(x0: float, y0: float, x1: float, y1: float) -> float:
    """Return math bearing in `[0, 360)` degrees from `(x0, y0)` to `(x1, y1)`."""
    return math.degrees(math.atan2(float(y1) - float(y0), float(x1) - float(x0))) % 360.0


def angle_delta_deg(a: float, b: float) -> float:
    """Smallest unsigned angular difference in `[0, 180]` degrees between `a` and `b`."""
    return abs(((float(a) - float(b) + 180.0) % 360.0) - 180.0)


def is_directional_firing_trench(obj: Any) -> bool:
    """Return True for garrisonable directional firing trenches (`FIRING_TRENCH_*`, `TRENCH_TRIANGLE_TEST*`)."""
    if obj is None or not getattr(obj, "valid", False):
        return False
    if getattr(obj, "classification", "") != "Building":
        return False
    if deployment.is_hq_object(obj) or deployment.is_cp_object(obj):
        return False
    kind = str(getattr(obj, "obj_type", "")).upper()
    if "COMMUNICATION" in kind or "RESERVE_BUNKER" in kind or "BUNKER" in kind:
        return False
    if getattr(obj, "is_comm_trench", False) or getattr(obj, "is_wire", False) or getattr(obj, "is_turret", False):
        return False
    return kind.startswith(("FIRING_TRENCH", "TRENCH_TRIANGLE_TEST"))


def trench_tier(kind: str) -> int:
    """Return firing-trench tier (1=Basic, 2=Improved/Triangle, 3=Advanced)."""
    up = str(kind).upper()
    if "ADVANCED" in up:
        return 3
    if "IMPROVED" in up or "TRIANGLE_TEST" in up:
        return 2
    return 1


def trench_range_u(kind: str, base_rifle_range_u: float = DEFAULT_RIFLE_RANGE_U) -> float:
    """Return XML rifle engagement range for a firing trench of `kind`."""
    return float(base_rifle_range_u) + TRENCH_RANGE_BONUS_U[trench_tier(kind)]


def weapon_fire_bearing_deg(obj: Any) -> float:
    """Return a fixed weapon's true centre-of-fire bearing in math degrees (0=+X, 90=+Y, 270=-Y).

    Stock `Trench_Spur_MG_*.xml` places the connector at 0 deg and muzzle at -180 deg, so
    template `Facing` points into the trench and the gun fires along `(facing + 180) % 360`.
    """
    facing = float(getattr(obj, "facing", 0.0)) % 360.0
    if "SPUR_MG" in str(getattr(obj, "obj_type", "")).upper():
        return (facing + 180.0) % 360.0
    return facing


def weapon_half_arc_deg(obj: Any) -> float:
    """Return XML half-arc in degrees for fixed MG spurs, turrets, mortars, and trench cannons."""
    kind = str(getattr(obj, "obj_type", "")).upper()
    if "SPUR_MORTAR" in kind or "TURRET_FORT_" in kind:
        return FULL_CIRCLE_HALF_ARC_DEG
    if "SPUR_MG" in kind:
        return SPUR_MG_HALF_ARC_DEG
    if "TURRET_MG" in kind:
        return TURRET_MG_HALF_ARC_DEG
    if "CANNON" in kind or "FIELD_GUN" in kind:
        return FIELD_CANNON_HALF_ARC_DEG
    return FULL_CIRCLE_HALF_ARC_DEG


def in_weapon_firing_arc(obj: Any, target_x: float, target_y: float) -> bool:
    """Check whether `(target_x, target_y)` lies inside fixed weapon `obj`'s real firing arc."""
    half_arc = weapon_half_arc_deg(obj)
    if half_arc >= FULL_CIRCLE_HALF_ARC_DEG:
        return True
    dx = float(target_x) - float(obj.x)
    dy = float(target_y) - float(obj.y)
    if dx * dx + dy * dy <= MIN_DIST_EPS:
        return True
    bearing = math.degrees(math.atan2(dy, dx)) % 360.0
    centre = weapon_fire_bearing_deg(obj)
    return angle_delta_deg(bearing, centre) <= half_arc + 1e-6


def is_angled_firing_trench(obj: Any) -> bool:
    """Return True only when a directional firing trench carries an angled `_01/_02/_04/_05` geometry."""
    if not is_directional_firing_trench(obj):
        return False
    kind = str(getattr(obj, "obj_type", "")).upper()
    if kind[-3:] in ANGLED_TRENCH_SUFFIXES:
        return True
    facing = trench_fire_bearing_deg(obj)
    return min(angle_delta_deg(facing, 90.0), angle_delta_deg(facing, 270.0)) >= MIN_ANGLED_OFFSET_DEG


def trench_fire_bearing_deg(tr: Any) -> float:
    """Return the outward parapet bearing in degrees for a firing trench."""
    kind = str(getattr(tr, "obj_type", "")).upper()
    suf = kind[-SUFFIX_LEN:] if len(kind) >= SUFFIX_LEN else ""
    if suf in PARAPET_SUFFIX_BEARING_DEG:
        return PARAPET_SUFFIX_BEARING_DEG[suf]
    facing = getattr(tr, "facing", None)
    if facing is not None:
        fac = float(facing) % 360.0
        if getattr(tr, "facing_explicit", True) or abs(fac) > MIN_FACING_EPS:
            return fac
    return 270.0 if float(getattr(tr, "y", 0.0)) >= 0.0 else 90.0


def work_fire_bearing_deg(work: Any) -> float:
    """Return true centre-of-fire bearing for any firing work (trench, MG spur/turret, cannon)."""
    if is_directional_firing_trench(work):
        return trench_fire_bearing_deg(work)
    return weapon_fire_bearing_deg(work)


def work_half_arc_deg(work: Any) -> float:
    """Return half-arc in degrees (60 deg firing trenches/MGs, 70 deg cannons, 180 deg HQ/bunkers)."""
    if is_directional_firing_trench(work):
        return TRENCH_HALF_ARC_DEG
    kind = str(getattr(work, "obj_type", "")).upper()
    if "BUNKER" in kind or deployment.is_hq_object(work):
        return FULL_CIRCLE_HALF_ARC_DEG
    return weapon_half_arc_deg(work)


def _trench_parapet_points(tr: Any) -> tuple[tuple[float, float], ...]:
    cx, cy = float(tr.x), float(tr.y)
    pts = trench_endpoints(tr)
    if not pts or len(pts) != ENDPOINT_PAIR_LEN:
        return ((cx, cy),)
    (ax, ay), (bx, by) = pts
    return (
        (cx, cy),
        ((cx + float(ax)) * 0.5, (cy + float(ay)) * 0.5),
        ((cx + float(bx)) * 0.5, (cy + float(by)) * 0.5),
    )


def evaluate_work_arc(work: Any, target_x: float, target_y: float) -> ArcEvaluation:
    """Evaluate target bearing vs firing arc for a trench, MG spur/turret, or cannon."""
    centre = work_fire_bearing_deg(work)
    half_arc = work_half_arc_deg(work)
    tx, ty = float(target_x), float(target_y)
    sample_pts = (
        _trench_parapet_points(work) if is_directional_firing_trench(work) else ((float(work.x), float(work.y)),)
    )
    best: ArcEvaluation | None = None
    for fx, fy in sample_pts:
        dx, dy = tx - fx, ty - fy
        if dx * dx + dy * dy <= MIN_DIST_EPS:
            return ArcEvaluation(True, centre, centre, 0.0, half_arc, (fx, fy))
        brg = bearing_deg(fx, fy, tx, ty)
        delta = angle_delta_deg(brg, centre)
        in_arc = half_arc >= FULL_CIRCLE_HALF_ARC_DEG or delta <= half_arc + 1e-6
        cand = ArcEvaluation(in_arc, centre, brg, delta, half_arc, (fx, fy))
        if best is None or cand.delta_deg < best.delta_deg:
            best = cand
    assert best is not None
    return best


def is_in_trench_arc(tr: Any, target_x: float, target_y: float) -> bool:
    """Return True if `(target_x, target_y)` lies inside `tr`'s 120-deg arc (360 deg if non-directional)."""
    if not is_directional_firing_trench(tr):
        return True
    dx = float(target_x) - float(tr.x)
    dy = float(target_y) - float(tr.y)
    if dx * dx + dy * dy <= CLOSE_MELEE_DIST_U * CLOSE_MELEE_DIST_U:
        return True
    return evaluate_work_arc(tr, target_x, target_y).in_arc


def _work_occupants_and_weapon(world: Any, work: Any) -> tuple[tuple[int, ...], str, float]:
    kind = str(getattr(work, "obj_type", "")).upper()
    if getattr(work, "is_turret", False) or any(tok in kind for tok in TURRET_TOKENS):
        is_at = bool(getattr(work, "is_at_turret", False) or "CANNON" in kind)
        is_fort = "TURRET_FORT_" in kind
        max_r = (
            FORT_CANNON_RANGE_U if (is_at and is_fort) else (DEFAULT_CANNON_RANGE_U if is_at else DEFAULT_MG_RANGE_U)
        )
        return (int(work.id),), ("trench_gun" if is_at else "mg"), max_r
    occ_ids: list[int] = []
    bonus = TRENCH_RANGE_BONUS_U[trench_tier(kind)] if is_directional_firing_trench(work) else 0.0
    max_r = DEFAULT_RIFLE_RANGE_U + bonus
    for cid in getattr(work, "occupants", ()):
        comp = world.objects.get(cid)
        if comp is not None and comp.valid and comp.owner_id == work.owner_id:
            occ_ids.append(int(comp.id))
            comp_r = float(getattr(comp, "attack_range", DEFAULT_RIFLE_RANGE_U) or DEFAULT_RIFLE_RANGE_U)
            max_r = max(max_r, comp_r + bonus)
    return tuple(sorted(occ_ids)), "trench_rifle", max_r


def _check_forest_and_los(world: Any, work: Any, target_xy: tuple[float, float]) -> tuple[bool, bool, bool]:
    tx, ty = float(target_xy[0]), float(target_xy[1])
    wx, wy = float(work.x), float(work.y)
    smoke_fn = getattr(world, "_smoke_los_raw", None)
    if not callable(smoke_fn):
        smoke_fn = getattr(world, "is_los_blocked_by_smoke", None)
    smoke_raw = unwrap_directional_arc_los(smoke_fn)
    smoke_blocked = bool(
        getattr(world, "_smoke_zones", None)
        and callable(smoke_raw)
        and smoke_raw(wx, wy, tx, ty, is_aircraft_observer=False)
    )
    bmap = getattr(world, "_terrain_bmap", None)
    forest_blocked = False
    los_clear = not smoke_blocked
    if bmap is not None:
        dist_u = math.hypot(tx - wx, ty - wy)
        concealed = (
            bool(getattr(world, "forest_hiding_enabled", True))
            and dist_u > FOREST_FIRE_REVEAL_RADIUS_U
            and bmap.in_woods(tx, ty)
            and not bmap.in_woods(wx, wy)
        )
        if concealed or not bmap.has_los(GroundPoint(wx, wy), GroundPoint(tx, ty)):
            forest_blocked = True
            los_clear = False
    return los_clear, forest_blocked, smoke_blocked


def evaluate_firing_opportunity(world: Any, work: Any, target_xy: tuple[float, float]) -> FiringOpportunity:
    """Return full arc, range, LOS, forest, occupant, and traverse evidence for `work` vs `target_xy`."""
    tx, ty = float(target_xy[0]), float(target_xy[1])
    arc = evaluate_work_arc(work, tx, ty)
    occ_ids, weapon_kind, max_r = _work_occupants_and_weapon(world, work)
    range_u = math.hypot(tx - arc.fire_xy[0], ty - arc.fire_xy[1])
    in_range = range_u <= max_r + 1e-6
    los_clear, forest_blocked, smoke_blocked = _check_forest_and_los(world, work, (tx, ty))
    has_crew = bool(occ_ids)
    can_fire = bool(has_crew and in_range and arc.in_arc and los_clear)
    return FiringOpportunity(
        work_id=int(work.id),
        work_type=str(getattr(work, "obj_type", "")),
        facing_deg=float(getattr(work, "facing", 0.0)) % 360.0,
        centre_deg=arc.centre_deg,
        half_arc_deg=arc.half_arc_deg,
        occupant_ids=occ_ids,
        weapon_kind=weapon_kind,
        target_xy=(tx, ty),
        range_u=range_u,
        max_range_u=max_r,
        in_range=in_range,
        bearing_deg=arc.bearing_deg,
        delta_deg=arc.delta_deg,
        in_arc=arc.in_arc,
        los_clear=los_clear,
        forest_blocked=forest_blocked,
        smoke_blocked=smoke_blocked,
        can_fire=can_fire,
        traverse_deg=arc.delta_deg,
    )


def _pos_key(x: float, y: float) -> tuple[int, int]:
    return (round(float(x) * 2.0), round(float(y) * 2.0))


def build_occupied_trench_index(world: Any) -> tuple[dict[tuple[int, int], Any], set[tuple[int, int]]]:
    """Build per-tick lookup of occupied directional firing trenches and open-ground company positions."""
    trench_by_pos: dict[tuple[int, int], Any] = {}
    open_positions: set[tuple[int, int]] = set()
    for obj in world.objects.values():
        if not getattr(obj, "valid", False):
            continue
        if getattr(obj, "classification", "") == "Company":
            if getattr(obj, "is_aircraft", False) or getattr(obj, "is_artillery", False):
                continue
            tid = getattr(obj, "occupied_trench_id", None)
            if tid is None:
                open_positions.add(_pos_key(obj.x, obj.y))
            else:
                tr = world.objects.get(tid)
                if is_directional_firing_trench(tr):
                    trench_by_pos[_pos_key(obj.x, obj.y)] = tr
    return trench_by_pos, open_positions


def record_fire_event(
    world: Any,
    ev_kind: str,
    work: Any,
    tgt: Any,
    extra: dict[str, Any] | None = None,
) -> None:
    """Record a standardized directional firing telemetry event (`trench_fire`, `mg_fire`, `trench_gun_fire`)."""
    arc = evaluate_work_arc(work, tgt.x, tgt.y)
    payload: dict[str, Any] = {
        "work_id": int(work.id),
        "work_type": str(work.obj_type),
        "owner_id": int(work.owner_id),
        "target_id": int(tgt.id),
        "facing_deg": round(float(getattr(work, "facing", 0.0)) % 360.0, 2),
        "centre_deg": round(arc.centre_deg, 2),
        "bearing_deg": round(arc.bearing_deg, 2),
        "delta_deg": round(arc.delta_deg, 2),
        "half_arc_deg": round(arc.half_arc_deg, 2),
        "range_u": round(math.hypot(tgt.x - arc.fire_xy[0], tgt.y - arc.fire_xy[1]), 1),
        "x": round(float(work.x), 1),
        "y": round(float(work.y), 1),
        "tx": round(float(tgt.x), 1),
        "ty": round(float(tgt.y), 1),
    }
    if extra:
        payload.update(extra)
    world.record(ev_kind, **payload)


class _DirectionalArcLosGate:
    """Callable LOS wrapper adding 120-deg directional firing-trench arc gating."""

    def __init__(self, world: Any, raw_los: Any) -> None:
        self._world = world
        self._raw_los = raw_los

    def __call__(self, x0: float, y0: float, x1: float, y1: float, is_aircraft_observer: bool = False) -> bool:
        if self._raw_los(x0, y0, x1, y1, is_aircraft_observer=is_aircraft_observer):
            return True
        if is_aircraft_observer:
            return False
        trench_idx: dict[tuple[int, int], Any] = getattr(self._world, "_arc_trench_index", {})
        if not trench_idx:
            return False
        key = _pos_key(x0, y0)
        tr = trench_idx.get(key)
        if tr is None or key in getattr(self._world, "_arc_open_positions", ()):
            return False
        return not is_in_trench_arc(tr, x1, y1)


def unwrap_directional_arc_los(los_fn: Any) -> Any:
    """Unwrap any `_DirectionalArcLosGate` layers to obtain the underlying raw smoke/terrain LOS callable."""
    cur = los_fn
    while isinstance(cur, _DirectionalArcLosGate):
        cur = cur._raw_los
    return cur


def install_directional_combat_arcs(world: Any) -> None:
    """Wrap `world.is_los_blocked_by_smoke` so directional firing-trench 120-deg arcs always apply."""
    raw_los = getattr(world, "is_los_blocked_by_smoke", None)
    if not callable(raw_los) or isinstance(raw_los, _DirectionalArcLosGate):
        return
    if getattr(world, "_smoke_los_raw", None) is None:
        world._smoke_los_raw = unwrap_directional_arc_los(raw_los)
    if not hasattr(world, "_arc_trench_index"):
        world._arc_trench_index = {}
    if not hasattr(world, "_arc_open_positions"):
        world._arc_open_positions = set()
    if not hasattr(world, "_trench_fire_last_t"):
        world._trench_fire_last_t = {}
    world.is_los_blocked_by_smoke = _DirectionalArcLosGate(world, raw_los)


def record_trench_fire_events(world: Any) -> None:
    """Emit throttled `trench_fire` telemetry events for entrenched infantry actively engaging targets."""
    if getattr(world, "game_phase", "") != "GAME_PHASE_TACTICAL_BATTLE":
        return
    last_t_map: dict[tuple[int, int], float] = getattr(world, "_trench_fire_last_t", {})
    now = float(getattr(world, "now", 0.0))
    for obj in world.objects.values():
        if not getattr(obj, "valid", False) or getattr(obj, "classification", "") != "Company":
            continue
        if "InCombat" not in getattr(obj, "states", ()) or getattr(obj, "is_tank", False):
            continue
        tid = getattr(obj, "occupied_trench_id", None)
        if tid is None:
            continue
        tr = world.objects.get(tid)
        if not is_directional_firing_trench(tr):
            continue
        known = getattr(obj, "known_targets", None)
        if not known:
            continue
        tgt = _nearest_fireable_target(world, obj, tr, known)
        if tgt is None:
            continue
        pair_key = (int(tr.id), int(tgt.id))
        prev = last_t_map.get(pair_key, -MAX_TRACE_SNAPSHOT_RANGE)
        if now < prev + TRENCH_FIRE_EVENT_INTERVAL_S:
            continue
        last_t_map[pair_key] = now
        record_fire_event(world, "trench_fire", tr, tgt, {"occupant_id": int(obj.id)})
    world._trench_fire_last_t = last_t_map


def _nearest_fireable_target(world: Any, src: Any, tr: Any, target_ids: list[int]) -> Any:
    best = None
    best_d2 = float("inf")
    for tid in target_ids:
        tgt = world.objects.get(tid)
        if tgt is None or not tgt.valid or tgt.team_id == src.team_id:
            continue
        d2 = (tgt.x - src.x) ** 2 + (tgt.y - src.y) ** 2
        if d2 >= best_d2:
            continue
        if not evaluate_firing_opportunity(world, tr, (tgt.x, tgt.y)).can_fire:
            continue
        best_d2 = d2
        best = tgt
    return best
