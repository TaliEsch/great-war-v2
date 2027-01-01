"""Exam fixture constraints and passive battle observations for tactical simulator verification.

Provides generic, strictly passive observation hooks (placements, supply spend, real firing arcs,
unit paths/exposure/marker entries, order transitions, trench occupancy, sight seen/lost times,
suppression windows, smoke clouds, decision beats, and battle clock) plus declarative fixture
constraints (`ExamFixture`) for repeatable short tactical checks without mutating simulation state.
"""

from __future__ import annotations

import math
from dataclasses import dataclass, field
from typing import Any, Callable

if __package__:
    from . import earthworks, real_maps, weapons
else:
    import earthworks
    import real_maps
    import weapons

DEFAULT_RIFLE_RANGE_U = 3200.0
TRENCH_RANGE_BONUS_U = {1: 0.0, 2: 200.0, 3: 300.0}
FIRING_TRENCH_HALF_ARC_DEG = 60.0
ARTILLERY_RANGE_U = 14000.0
GEOM_EPS = 1e-6
WIRE_COLLISION_RADIUS_U = 180.0
MIN_ANGLE_SEPARATION_DEG = 20.0
SIGHT_TARGET_KINDS = frozenset({"company", "tank", "mg", "mortar", "trench_gun", "gun", "balloon", "trench"})


@dataclass(frozen=True)
class BattleMarker:
    """Named battlefield zone, corridor, breach, exit, or gun site tracked passively."""

    name: str
    kind: str
    x: float = 0.0
    y: float = 0.0
    radius: float = 350.0
    points: tuple[tuple[float, float], ...] = ()

    def contains(self, x: float, y: float) -> bool:
        """Return True if `(x, y)` lies inside the marker radius or along its polyline corridor."""
        r2 = self.radius * self.radius
        if self.points:
            if len(self.points) == 1:
                px, py = self.points[0]
                return (x - px) ** 2 + (y - py) ** 2 <= r2
            return any(
                real_maps.dist_point_to_segment_sq((x, y), self.points[i], self.points[i + 1]) <= r2
                for i in range(len(self.points) - 1)
            )
        return (x - self.x) ** 2 + (y - self.y) ** 2 <= r2

    def to_dict(self) -> dict[str, Any]:
        return {
            "name": self.name,
            "kind": self.kind,
            "x": round(self.x, 1),
            "y": round(self.y, 1),
            "radius": round(self.radius, 1),
            "points": [[round(px, 1), round(py, 1)] for px, py in self.points],
        }


@dataclass(frozen=True)
class ExamFixture:
    """Optional starting-state constraints and timed stimuli for deterministic tactical checks."""

    site_templates: dict[int, list[dict[str, Any]]] = field(default_factory=dict)
    budgets: dict[int, float] = field(default_factory=dict)
    company_caps: dict[int, int] = field(default_factory=dict)
    strip_guns_for_sides: tuple[int, ...] = ()
    enable_smoke_without_guns: bool = False
    markers: tuple[BattleMarker, ...] = ()
    deadlines: dict[str, float] = field(default_factory=dict)
    scheduled_events: tuple[tuple[float, Callable[[Any, Any], None]], ...] = ()
    setup_fn: Callable[[Any, Any, list[Any], Any], None] | None = None
    post_purchase_fn: Callable[[Any, Any, list[Any]], None] | None = None


def _segment_hits_circle(
    p0: tuple[float, float], p1: tuple[float, float], center: tuple[float, float], radius: float
) -> bool:
    return real_maps.dist_point_to_segment_sq(center, p0, p1) <= radius * radius


def _trench_tier(obj_type: str) -> int:
    kind = str(obj_type).upper()
    if "ADVANCED" in kind:
        return 3
    if "TRIANGLE_TEST" in kind or "IMPROVED" in kind:
        return 2
    return 1


def firing_sector(obj: Any) -> dict[str, Any] | None:
    """Return real weapon or firing-trench arc/range geometry for `obj`, or None if non-firing."""
    if not getattr(obj, "valid", True):
        return None
    kind = str(getattr(obj, "obj_type", "")).upper()
    states = getattr(obj, "states", ())
    if "HQ" in states or "CapturePoint" in states:
        return None
    if weapons.is_mortar_object(obj):
        return {
            "id": obj.id,
            "owner_id": obj.owner_id,
            "obj_type": obj.obj_type,
            "kind": "mortar",
            "x": round(float(obj.x), 1),
            "y": round(float(obj.y), 1),
            "facing": round(float(getattr(obj, "facing", 0.0)) % 360.0, 1),
            "fire_bearing_deg": round(float(getattr(obj, "facing", 0.0)) % 360.0, 1),
            "half_arc_deg": 180.0,
            "min_range_u": weapons.MORTAR_MIN_RANGE,
            "range_u": weapons.mortar_max_range(obj.obj_type),
        }
    if weapons.is_turret_object(obj):
        is_at = bool(getattr(obj, "is_at_turret", False) or "CANNON" in kind)
        is_fort = "TURRET_FORT_" in kind
        rng = (
            weapons.FORT_CANNON_RANGE
            if (is_at and is_fort)
            else (weapons.FIELD_CANNON_RANGE if is_at else weapons.SPUR_MG_RANGE)
        )
        return {
            "id": obj.id,
            "owner_id": obj.owner_id,
            "obj_type": obj.obj_type,
            "kind": "trench_gun" if is_at else "mg",
            "x": round(float(obj.x), 1),
            "y": round(float(obj.y), 1),
            "facing": round(float(getattr(obj, "facing", 0.0)) % 360.0, 1),
            "fire_bearing_deg": round(weapons.weapon_fire_bearing_deg(obj), 1),
            "half_arc_deg": round(weapons.weapon_half_arc_deg(obj), 1),
            "min_range_u": 0.0,
            "range_u": rng,
        }
    if getattr(obj, "is_artillery", False) or "ARTILLERY" in kind or "FIELD_GUN" in kind:
        return {
            "id": obj.id,
            "owner_id": obj.owner_id,
            "obj_type": obj.obj_type,
            "kind": "gun",
            "x": round(float(obj.x), 1),
            "y": round(float(obj.y), 1),
            "facing": round(float(getattr(obj, "facing", 0.0)) % 360.0, 1),
            "fire_bearing_deg": round(float(getattr(obj, "facing", 0.0)) % 360.0, 1),
            "half_arc_deg": 180.0,
            "min_range_u": 0.0,
            "range_u": ARTILLERY_RANGE_U,
        }
    if kind.startswith(("FIRING_TRENCH_", "TRENCH_TRIANGLE_TEST")):
        facing = float(getattr(obj, "facing", 0.0)) % 360.0
        tier = _trench_tier(kind)
        return {
            "id": obj.id,
            "owner_id": obj.owner_id,
            "obj_type": obj.obj_type,
            "kind": "trench",
            "x": round(float(obj.x), 1),
            "y": round(float(obj.y), 1),
            "facing": round(facing, 1),
            "fire_bearing_deg": round(facing, 1),
            "half_arc_deg": FIRING_TRENCH_HALF_ARC_DEG,
            "min_range_u": 0.0,
            "range_u": DEFAULT_RIFLE_RANGE_U + TRENCH_RANGE_BONUS_U[tier],
        }
    return None


def sector_covers_point(sector: dict[str, Any], x: float, y: float) -> bool:
    """Return True if `(x, y)` lies within `sector`'s legal range and firing arc."""
    dx = float(x) - float(sector["x"])
    dy = float(y) - float(sector["y"])
    dist = math.hypot(dx, dy)
    if dist < float(sector.get("min_range_u", 0.0)) - GEOM_EPS or dist > float(sector["range_u"]) + GEOM_EPS:
        return False
    half_arc = float(sector["half_arc_deg"])
    if half_arc >= 180.0 or dist <= 1.0:
        return True
    bearing = math.degrees(math.atan2(dy, dx)) % 360.0
    centre = float(sector["fire_bearing_deg"]) % 360.0
    delta = abs(((bearing - centre + 180.0) % 360.0) - 180.0)
    return delta <= half_arc + GEOM_EPS


def distinct_firing_angles(
    sectors: list[dict[str, Any]],
    x: float,
    y: float,
    *,
    min_separation_deg: float = MIN_ANGLE_SEPARATION_DEG,
) -> bool:
    """Return True if at least two distinct works legally cover `(x, y)` from distinct angles."""
    covering = [s for s in sectors if sector_covers_point(s, x, y)]
    for idx, first in enumerate(covering):
        b1 = math.degrees(math.atan2(y - float(first["y"]), x - float(first["x"]))) % 360.0
        for second in covering[idx + 1 :]:
            if first["id"] == second["id"]:
                continue
            b2 = math.degrees(math.atan2(y - float(second["y"]), x - float(second["x"]))) % 360.0
            sep = abs(((b1 - b2 + 180.0) % 360.0) - 180.0)
            if sep >= min_separation_deg:
                return True
    return False


def segment_crosses_breach(
    p0: tuple[float, float],
    p1: tuple[float, float],
    wire_positions: list[tuple[float, float]],
    breach: BattleMarker,
) -> tuple[bool, bool]:
    """Return `(crosses_breach, hits_intact_wire)` for a movement segment `p0 -> p1`."""
    crosses_breach = _segment_hits_circle(p0, p1, (breach.x, breach.y), breach.radius)
    hits_wire = any(
        _segment_hits_circle(p0, p1, (wx, wy), WIRE_COLLISION_RADIUS_U) and not breach.contains(wx, wy)
        for wx, wy in wire_positions
    )
    return crosses_breach, hits_wire


def smoke_blocks_ray(
    smoke_events: list[dict[str, Any]],
    t: float,
    p0: tuple[float, float],
    p1: tuple[float, float],
) -> bool:
    """Return True if any recorded smoke cloud active at `t` blocks the sightline `p0 -> p1`."""
    for zone in smoke_events:
        if float(zone["start_t"]) <= t <= float(zone["expires_t"]):
            if _segment_hits_circle(p0, p1, (float(zone["x"]), float(zone["y"])), float(zone["radius"])):
                return True
    return False


def apply_fixture_constraints(
    world: Any,
    handles: Any,
    players: list[Any],
    fixture: ExamFixture,
    templates: dict[int, list[dict[str, Any]]],
    bmap: Any = None,
) -> None:
    """Apply `ExamFixture` budgets, company caps, site constraints, gun stripping, and custom setup."""
    for side_idx, budget in fixture.budgets.items():
        if 0 <= side_idx < len(players):
            players[side_idx].currency = float(budget)
    for side_idx, sites in fixture.site_templates.items():
        if 0 <= side_idx < len(players):
            templates[players[side_idx].id] = list(sites)
    for side_idx, cap in fixture.company_caps.items():
        if 0 <= side_idx < len(players):
            pid = players[side_idx].id
            comps = [
                o
                for o in sorted(world.objects.values(), key=lambda x: x.id)
                if o.valid
                and o.owner_id == pid
                and o.classification == "Company"
                and not (o.is_artillery or o.is_aircraft)
            ]
            for extra in comps[max(0, int(cap)) :]:
                world.kill_object(extra.id, count_as_loss=False)
    for side_idx in fixture.strip_guns_for_sides:
        if 0 <= side_idx < len(players):
            pid = players[side_idx].id
            for obj in list(world.objects.values()):
                if obj.valid and obj.owner_id == pid and (obj.is_artillery or "ARTILLERY" in str(obj.obj_type).upper()):
                    world.kill_object(obj.id, count_as_loss=False)
            if fixture.enable_smoke_without_guns:
                players[side_idx].states.add("TECH_MECH_OrdersSmokeRounds")
    if fixture.setup_fn is not None:
        fixture.setup_fn(world, handles, players, bmap)


def run_scheduled_events(
    scheduled: list[tuple[float, Callable[[Any, Any], None]]],
    fired: set[int],
    elapsed_s: float,
    world: Any,
    handles: Any,
) -> None:
    """Fire any fixture scheduled callbacks whose trigger time `<= elapsed_s` once each."""
    for idx, (trigger_s, fn) in enumerate(scheduled):
        if idx not in fired and elapsed_s >= trigger_s - GEOM_EPS:
            fired.add(idx)
            fn(world, handles)


def _passive_can_see(world: Any, observer_id: int, x: float, y: float) -> bool:
    trace = getattr(world, "trace", None)
    start = len(trace) if isinstance(trace, list) else None
    try:
        return bool(world.can_see_position(observer_id, x, y))
    finally:
        if start is not None:
            del trace[start:]


class BattleObserver:
    """Strictly passive observer collecting exam-relevant placements, paths, orders, sight, and arcs."""

    def __init__(self, players: list[Any], markers: tuple[BattleMarker, ...] = ()) -> None:
        self.players = list(players)
        self.side_by_player = {p.id: idx for idx, p in enumerate(players)}
        self.markers = tuple(markers)
        self.placements: list[dict[str, Any]] = []
        self.spend_ledger: list[dict[str, Any]] = []
        self.firing_arcs: list[dict[str, Any]] = []
        self.orders: list[dict[str, Any]] = []
        self.paths: dict[int, dict[str, Any]] = {}
        self.occupancy_events: list[dict[str, Any]] = []
        self.sight_events: list[dict[str, Any]] = []
        self.suppression_events: list[dict[str, Any]] = []
        self.smoke_events: list[dict[str, Any]] = []
        self.decisions: list[dict[str, Any]] = []
        self._known_ids: set[int] = set()
        self._last_supply: dict[int, float] = {idx: float(p.currency) for idx, p in enumerate(players)}
        self._last_order: dict[int, tuple[Any, ...]] = {}
        self._last_trench: dict[int, int | None] = {}
        self._last_suppressed: dict[int, bool] = {}
        self._last_seen: dict[tuple[int, int], bool] = {}
        self._last_decision: dict[int, dict[str, Any]] = {}
        self._last_sample_t: float | None = None
        self._seen_smoke: set[tuple[int, int, int, int]] = set()

    def record_prebattle_purchase(self, world: Any, side_idx: int, before_ids: set[int], before_supply: float) -> None:
        """Record newly created prebattle works and Supply spend for `side_idx`."""
        player = self.players[side_idx]
        after_supply = float(player.currency)
        if abs(after_supply - before_supply) > GEOM_EPS:
            self.spend_ledger.append(
                {
                    "t": 0.0,
                    "phase": "prebattle",
                    "side": side_idx,
                    "before": round(before_supply, 2),
                    "after": round(after_supply, 2),
                    "delta": round(after_supply - before_supply, 2),
                }
            )
        self._last_supply[side_idx] = after_supply
        for oid in sorted(set(world.objects) - before_ids):
            obj = world.objects[oid]
            if not obj.valid or obj.owner_id != player.id:
                continue
            self.placements.append(self._placement_row(0.0, "prebattle", side_idx, obj))
        self._known_ids.update(world.objects.keys())

    def snapshot_initial_state(self, world: Any) -> None:
        """Capture starting object IDs, firing arcs, and supply right as tactical battle begins."""
        self._known_ids = set(world.objects.keys())
        self._last_supply = {idx: float(p.currency) for idx, p in enumerate(self.players)}
        self.firing_arcs = [
            sec for obj in sorted(world.objects.values(), key=lambda o: o.id) if (sec := firing_sector(obj)) is not None
        ]

    def sample(self, world: Any, hosts: list[Any], elapsed_s: float) -> None:
        """Passively record one time-beat of battle telemetry without mutating `world`."""
        t = round(float(elapsed_s), 2)
        dt = 0.0 if self._last_sample_t is None else max(0.0, float(elapsed_s) - self._last_sample_t)
        self._last_sample_t = float(elapsed_s)
        self._sample_supply_and_spawns(world, t)
        self._sample_decisions(hosts, t)
        self._sample_smoke(world, t)
        trench_counts: dict[int, int] = {}
        for obj in world.objects.values():
            if obj.valid and getattr(obj, "occupied_trench_id", None) is not None:
                tid = obj.occupied_trench_id
                trench_counts[tid] = trench_counts.get(tid, 0) + 1
        for obj in sorted(world.objects.values(), key=lambda o: o.id):
            if not obj.valid or obj.classification == "Player":
                continue
            side = self.side_by_player.get(obj.owner_id)
            if side is None:
                continue
            self._sample_suppression(world, obj, side, t)
            if obj.classification == "Company" and not obj.is_aircraft:
                self._sample_company(obj, side, t, dt)
            self._sample_sight(world, obj, side, t, trench_counts)

    def _placement_row(self, t: float, phase: str, side: int, obj: Any) -> dict[str, Any]:
        return {
            "t": t,
            "phase": phase,
            "side": side,
            "id": obj.id,
            "obj_type": obj.obj_type,
            "kind": earthworks.classify_object(obj),
            "x": round(float(obj.x), 1),
            "y": round(float(obj.y), 1),
            "facing": round(float(getattr(obj, "facing", 0.0)) % 360.0, 1),
            "sector": firing_sector(obj),
        }

    def _sample_supply_and_spawns(self, world: Any, t: float) -> None:
        for side_idx, player in enumerate(self.players):
            cur = float(player.currency)
            prev = self._last_supply.get(side_idx, cur)
            if abs(cur - prev) > GEOM_EPS:
                self.spend_ledger.append(
                    {
                        "t": t,
                        "phase": "battle",
                        "side": side_idx,
                        "before": round(prev, 2),
                        "after": round(cur, 2),
                        "delta": round(cur - prev, 2),
                    }
                )
                self._last_supply[side_idx] = cur
        new_ids = sorted(set(world.objects) - self._known_ids)
        for oid in new_ids:
            obj = world.objects[oid]
            if not obj.valid or obj.classification == "Player":
                continue
            side = self.side_by_player.get(obj.owner_id)
            if side is not None:
                self.placements.append(self._placement_row(t, "battle", side, obj))
        self._known_ids.update(new_ids)

    def _sample_decisions(self, hosts: list[Any], t: float) -> None:
        for side_idx, host in enumerate(hosts):
            dec = getattr(host, "decision", None)
            if not dec:
                continue
            if dec != self._last_decision.get(side_idx):
                self._last_decision[side_idx] = dict(dec)
                self.decisions.append({"t": t, "side": side_idx, **dec})

    def _sample_smoke(self, world: Any, t: float) -> None:
        for zone in getattr(world, "_smoke_zones", ()):
            expires_at = float(zone.get("expires_at", 0.0))
            if expires_at <= world.now:
                continue
            key = (
                round(float(zone["x"])),
                round(float(zone["y"])),
                round(float(zone["radius"])),
                round(expires_at * 10),
            )
            if key not in self._seen_smoke:
                self._seen_smoke.add(key)
                remaining = max(0.0, expires_at - float(world.now))
                self.smoke_events.append(
                    {
                        "x": round(float(zone["x"]), 1),
                        "y": round(float(zone["y"]), 1),
                        "radius": round(float(zone["radius"]), 1),
                        "start_t": t,
                        "expires_t": round(t + remaining, 2),
                    }
                )

    def _sample_suppression(self, world: Any, obj: Any, side: int, t: float) -> None:
        sup = bool(
            float(getattr(obj, "suppressed_until", -1.0)) > float(world.now)
            or "UnderSuppression" in getattr(obj, "states", ())
        )
        prev = self._last_suppressed.get(obj.id, False)
        if sup != prev:
            self._last_suppressed[obj.id] = sup
            self.suppression_events.append(
                {
                    "t": t,
                    "unit_id": obj.id,
                    "side": side,
                    "kind": earthworks.classify_object(obj),
                    "state": "suppressed" if sup else "recovered",
                }
            )

    def _sample_company(self, obj: Any, side: int, t: float, dt: float) -> None:
        order = getattr(obj, "order", None)
        sig = (order.kind, order.target_id, round(order.target_x, 1), round(order.target_y, 1)) if order else None
        if sig is not None and sig != self._last_order.get(obj.id):
            self._last_order[obj.id] = sig
            self.orders.append(
                {
                    "t": t,
                    "unit_id": obj.id,
                    "side": side,
                    "kind": order.kind,
                    "target_id": order.target_id,
                    "target_x": round(float(order.target_x), 1),
                    "target_y": round(float(order.target_y), 1),
                    "from_x": round(float(obj.x), 1),
                    "from_y": round(float(obj.y), 1),
                    "in_trench_id": obj.occupied_trench_id,
                }
            )
        prev_tid = self._last_trench.get(obj.id)
        cur_tid = obj.occupied_trench_id
        if obj.id in self._last_trench and cur_tid != prev_tid:
            if prev_tid is not None:
                self.occupancy_events.append(
                    {"t": t, "unit_id": obj.id, "side": side, "trench_id": prev_tid, "event": "exit"}
                )
            if cur_tid is not None:
                self.occupancy_events.append(
                    {"t": t, "unit_id": obj.id, "side": side, "trench_id": cur_tid, "event": "enter"}
                )
        self._last_trench[obj.id] = cur_tid

        entry = self.paths.get(obj.id)
        x, y = round(float(obj.x), 1), round(float(obj.y), 1)
        exposed = cur_tid is None and "IsInBrush" not in getattr(obj, "states", ())
        if entry is None:
            entry = {
                "unit_id": obj.id,
                "side": side,
                "obj_type": obj.obj_type,
                "kind": earthworks.classify_object(obj),
                "exposed_s": 0.0,
                "covered_s": 0.0,
                "distance_u": 0.0,
                "marker_entries": {},
                "samples": [],
            }
            self.paths[obj.id] = entry
        elif entry["samples"]:
            px, py = entry["samples"][-1][1], entry["samples"][-1][2]
            entry["distance_u"] = round(entry["distance_u"] + math.hypot(x - px, y - py), 1)
            if exposed:
                entry["exposed_s"] = round(entry["exposed_s"] + dt, 2)
            else:
                entry["covered_s"] = round(entry["covered_s"] + dt, 2)
        for marker in self.markers:
            if marker.name not in entry["marker_entries"] and marker.contains(x, y):
                entry["marker_entries"][marker.name] = t
        entry["samples"].append([t, x, y, cur_tid, 1 if exposed else 0])

    def _sample_sight(self, world: Any, obj: Any, side: int, t: float, trench_counts: dict[int, int]) -> None:
        kind = earthworks.classify_object(obj)
        if kind not in SIGHT_TARGET_KINDS or len(self.players) < 2:
            return
        obs_side = 1 - side
        obs_player = self.players[obs_side]
        seen = _passive_can_see(world, obs_player.id, float(obj.x), float(obj.y))
        key = (obs_side, obj.id)
        prev = self._last_seen.get(key)
        if prev is None:
            self._last_seen[key] = seen
            if not seen:
                return
        elif seen == prev:
            return
        else:
            self._last_seen[key] = seen
        hit_markers = [m.name for m in self.markers if m.contains(float(obj.x), float(obj.y))]
        self.sight_events.append(
            {
                "t": t,
                "observer_side": obs_side,
                "target_id": obj.id,
                "target_kind": kind,
                "state": "seen" if seen else "lost",
                "x": round(float(obj.x), 1),
                "y": round(float(obj.y), 1),
                "in_trench_id": getattr(obj, "occupied_trench_id", None),
                "occupied_count": trench_counts.get(obj.id, 0) if kind == "trench" else None,
                "markers": hit_markers,
            }
        )

    def to_dict(
        self,
        world: Any,
        start_t: float,
        duration_s: float,
        fixture: ExamFixture | None = None,
    ) -> dict[str, Any]:
        """Serialize all collected passive observations for exam verification."""
        elapsed = round(float(world.now) - float(start_t), 2)
        deadlines = dict(fixture.deadlines) if fixture is not None else {}
        victory_clock = float(deadlines.get("victory_clock_s", duration_s))
        return {
            "placements": self.placements,
            "spend_ledger": self.spend_ledger,
            "firing_arcs": self.firing_arcs,
            "orders": self.orders,
            "paths": list(self.paths.values()),
            "occupancy_events": self.occupancy_events,
            "sight_events": self.sight_events,
            "suppression_events": self.suppression_events,
            "smoke_events": self.smoke_events,
            "decisions": self.decisions,
            "markers": [m.to_dict() for m in self.markers],
            "deadlines": deadlines,
            "clock": {
                "elapsed_s": elapsed,
                "duration_s": round(float(duration_s), 2),
                "victory_clock_s": round(victory_clock, 2),
                "remaining_s": round(max(0.0, victory_clock - elapsed), 2),
            },
        }
