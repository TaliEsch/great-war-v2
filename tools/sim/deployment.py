"""Pre-battle direct deployment and in-battle map-edge reinforcement rules.

Implements the build-17044257 `PGServer.Create_Reinforcement(player, type, x, y, target_ref, fail_reason)`
and `PGServer.Get_Company_Reinforcement_Limit(player, type)` contracts consistently for every AI
(`old`, `new`, `stock_lua`, `stock_python`, and scripted opponents) across real and synthetic maps:

1. **Pre-battle (`game_phase != "GAME_PHASE_TACTICAL_BATTLE"`):**
   - Ground infantry with a valid friendly garrisonable `target_ref` (firing trench, HQ, reserve
     bunker) and free `max_occupation` capacity place directly inside that trench (`occupied_trench_id`
     set, zero walk from HQ). Full or invalid targets fail closed without spending Supply or pool.
   - Ground units (tanks, guns, open infantry) with `target_ref=None` place directly on legal
     owner-half deployment ground (clamped inside playable bounds and owner half; tanks nudged
     clear of blocking dense woods).
2. **In-battle (`game_phase == "GAME_PHASE_TACTICAL_BATTLE"`) and off-map aircraft:**
   - Reinforcements always enter from the owner's nearest map-edge
     `REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT` entrance (never from HQ) and receive a march-in
     `move` or `garrison` order toward the requested destination.
   - `Retreat_Company` likewise routes to the nearest owner map-edge entrance.
"""

from __future__ import annotations

import importlib
import math
from dataclasses import dataclass
from types import SimpleNamespace
from typing import Any

MAGNET_OBJ_TYPE = "REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT"
MAGNET_STATE = "ReinforcementSpawnMagnet"
MAGNET_INDESTRUCTIBLE_HP = 1e9
DEFAULT_BOUNDS: tuple[tuple[float, float], tuple[float, float]] = ((-12440.0, -13860.0), (12440.0, 13860.0))
BOUNDS_TUPLE_LEN = 4
BOUNDS_MARGIN_U = 200.0
LEGAL_HALF_MARGIN_U = 200.0
WOOD_CLEARANCE_U = 80.0
AIR_SUPERIORITY_FUEL_S = 90.0
AIR_ENGINE_UPGRADE_BONUS_S = 20.0
EPS = 1e-6
ARG_IDX_X = 2
ARG_IDX_Y = 3
MAX_ARG_COUNT_TARGET = 4
MAX_ARG_COUNT_FAIL = 5
MIN_GROUND_OCC = 1
ENTRANCE_SPAN_MIN_Y_U = 2000.0
HQ_STATE_NAMES: frozenset[str] = frozenset({"HQ", "HeadQuarters", "ScoreTrackCapturePointHQ", "AR_TYPE_TRENCH_HQ"})
CP_STATE_NAMES: frozenset[str] = frozenset({"CapturePoint", "ScoreTrackCapturePoint"})

# Exact stock attribute pool keys matching `sim.core.combat_rules.COMPANY_POOL_ATTRIBUTES`.
_FALLBACK_POOL_ATTRS: dict[str, str] = {
    "COMPANY_INFANTRY_BRITISH": "InfantryCompanyBritishCount",
    "COMPANY_INFANTRY_BRITISH_ELITE": "EliteCompanyBritishCount",
    "COMPANY_INFANTRY_BRITISH_RAIDER": "InfantryCompanyRaiderCount",
    "COMPANY_INFANTRY_BRITISH_FLAMETHROWER": "InfantryCompanyFlamethrowerCount",
    "COMPANY_TANK_BRITISH_M1": "TankCompanyM1Count",
    "COMPANY_TANK_BRITISH_M1_F": "TankCompanyM1FCount",
    "COMPANY_TANK_BRITISH_M4": "TankCompanyM4Count",
    "COMPANY_TANK_BRITISH_M4_F": "TankCompanyM4FCount",
    "COMPANY_TANK_BRITISH_WHIPPET": "TankCompanyWhippetCount",
    "COMPANY_INFANTRY_FRENCH": "InfantryCompanyFrenchCount",
    "COMPANY_INFANTRY_FRENCH_ELITE": "EliteCompanyFrenchCount",
    "COMPANY_INFANTRY_FRENCH_RAIDER": "InfantryCompanyFRERaiderCount",
    "COMPANY_INFANTRY_FRENCH_FLAMETHROWER": "InfantryCompanyFREFlamethrowerCount",
    "COMPANY_TANK_FRENCH_FT": "TankCompanyFrenchCount",
    "COMPANY_TANK_FRENCH_FT_M": "TankCompanyFrenchMCount",
    "COMPANY_TANK_FRENCH_HEAVY": "FrenchHeavyTankCount",
    "COMPANY_INFANTRY_AMERICAN": "InfantryCompanyAmericanCount",
    "COMPANY_INFANTRY_AMERICAN_ELITE": "EliteCompanyAmericanCount",
    "COMPANY_INFANTRY_AMERICAN_RAIDER": "CompanyAmericanRaiderCount",
    "COMPANY_TANK_AMERICAN_FT": "TankCompanyAmericanCount",
    "COMPANY_TANK_AMERICAN_FT_M": "TankCompanyAmericanMCount",
    "COMPANY_INFANTRY_CANADIAN": "InfantryCompanyCanadianCount",
    "COMPANY_INFANTRY_CANADIAN_RAIDER": "CompanyCanadianRaiderCount",
    "COMPANY_INFANTRY_BELGIAN": "InfantryCompanyBelgianCount",
    "COMPANY_INFANTRY_INDIAN": "InfantryCompanyIndianCount",
    "COMPANY_INFANTRY_INDIAN_RAIDER": "InfantryCompanyIndianRaiderCount",
    "COMPANY_INFANTRY_AUSTRALIAN": "InfantryCompanyAustralianCount",
    "COMPANY_INFANTRY_GERMAN": "InfantryCompanyGermanCount",
    "COMPANY_INFANTRY_GERMAN_ELITE": "EliteCompanyGermanCount",
    "COMPANY_INFANTRY_GERMAN_CONSCRIPT": "ConscriptCompanyGermanCount",
    "COMPANY_INFANTRY_GERMAN_STORMTROOPER": "InfantryCompanyStormtrooperCount",
    "COMPANY_INFANTRY_STORMTROOPER": "InfantryCompanyStormtrooperCount",
    "COMPANY_INFANTRY_GERMAN_GRENADIER": "InfantryCompanyGrenadierCount",
    "COMPANY_TANK_GERMAN_M1": "TankCompanyGermanM1Count",
    "COMPANY_TANK_GERMAN_M4": "TankCompanyGermanM4Count",
    "COMPANY_TANK_GERMAN_M4_F": "TankCompanyGermanM4FCount",
    "COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V": "TankCompanySturmCount",
    "COMPANY_TANK_GERMAN_A7V": "TankCompanySturmCount",
}


def _load_pool_attrs() -> dict[str, str]:
    merged = dict(_FALLBACK_POOL_ATTRS)
    try:
        rules_mod = importlib.import_module("sim.core.combat_rules")
        live_map = getattr(rules_mod, "COMPANY_POOL_ATTRIBUTES", None)
        if isinstance(live_map, dict):
            merged.update({str(k).upper(): str(v) for k, v in live_map.items()})
    except ImportError:
        pass
    return merged


_COMPANY_POOL_ATTRS: dict[str, str] = _load_pool_attrs()
_ARTY_TOKENS = ("ARTY", "ARTILLERY", "FIELD_GUN", "HOWITZER", "BL60")


@dataclass(frozen=True)
class EntrancePoint:
    """One map-edge reinforcement entrance (`REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT`)."""

    obj_id: int | None
    name: str
    edge: str
    owner_id: int
    x: float
    y: float


def world_bounds(world: Any) -> tuple[tuple[float, float], tuple[float, float]]:
    """Return playable `(xmin, ymin), (xmax, ymax)` bounds for `world`."""
    bmap = getattr(world, "_terrain_bmap", None)
    if bmap is not None and hasattr(bmap, "bounds_xy"):
        return bmap.bounds_xy
    pb = getattr(world, "playable_bounds", None)
    if pb is not None and len(pb) == BOUNDS_TUPLE_LEN:
        return ((float(pb[0]), float(pb[1])), (float(pb[2]), float(pb[3])))
    return DEFAULT_BOUNDS


def default_entrances_for_bounds(
    bounds_xy: tuple[tuple[float, float], tuple[float, float]],
) -> tuple[tuple[tuple[str, str, float, float], ...], tuple[tuple[str, str, float, float], ...]]:
    """Return symmetric `(north_entrances, south_entrances)` on the playable map boundary."""
    (xmin, ymin), (xmax, ymax) = bounds_xy
    span_x = xmax - xmin
    span_y = ymax - ymin
    back_w = round(xmin + span_x * 0.22, 1)
    back_e = round(xmax - span_x * 0.22, 1)
    side_y = round(span_y * 0.14, 1)
    north = (
        ("N_BACK_W", "north", back_w, round(ymax, 1)),
        ("N_BACK_E", "north", back_e, round(ymax, 1)),
        ("N_SIDE_W", "west", round(xmin, 1), side_y),
        ("N_SIDE_E", "east", round(xmax, 1), side_y),
    )
    south = (
        ("S_BACK_W", "south", back_w, round(ymin, 1)),
        ("S_BACK_E", "south", back_e, round(ymin, 1)),
        ("S_SIDE_W", "west", round(xmin, 1), -side_y),
        ("S_SIDE_E", "east", round(xmax, 1), -side_y),
    )
    return north, south


def _make_entrance_object(world: Any, player: Any, name: str, xy: tuple[float, float], edge: str) -> Any:
    x, y = float(xy[0]), float(xy[1])
    if hasattr(world, "add_trench"):
        obj = world.add_trench(
            name=name,
            obj_type=MAGNET_OBJ_TYPE,
            owner_id=player.id,
            x=x,
            y=y,
            max_occupation=0,
        )
        obj.states.clear()
        obj.states.add(MAGNET_STATE)
        obj.health = MAGNET_INDESTRUCTIBLE_HP
        obj.max_health = MAGNET_INDESTRUCTIBLE_HP
        obj.damage_group = "Armor_Neutral"
        obj.entrance_edge = edge
        return obj
    next_id = max(world.objects.keys(), default=0) + 1
    obj = SimpleNamespace(
        id=next_id,
        name=name,
        obj_type=MAGNET_OBJ_TYPE,
        classification="Building",
        owner_id=player.id,
        team_id=getattr(player, "team_id", 0),
        faction=getattr(player, "faction", ""),
        x=x,
        y=y,
        health=MAGNET_INDESTRUCTIBLE_HP,
        max_health=MAGNET_INDESTRUCTIBLE_HP,
        max_occupation=0,
        occupants=[],
        connected_trenches=set(),
        valid=True,
        is_wire=False,
        is_razorwire=False,
        is_turret=False,
        is_at_turret=False,
        is_mortar_spur=False,
        is_aa_spur=False,
        is_balloon=False,
        is_comm_trench=False,
        is_artillery=False,
        is_tank=False,
        is_aircraft=False,
        damage_group="Armor_Neutral",
        entrance_edge=edge,
        states={MAGNET_STATE},
    )
    world.objects[next_id] = obj
    return obj


def spawn_map_entrances(world: Any, north_player: Any, south_player: Any, bmap: Any = None) -> dict[int, list[Any]]:
    """Populate real `REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT` edge entrances for both sides."""
    for oid, obj in list(world.objects.items()):
        if MAGNET_STATE in getattr(obj, "states", ()) or str(getattr(obj, "obj_type", "")).upper() == MAGNET_OBJ_TYPE:
            del world.objects[oid]
    bounds_xy = bmap.bounds_xy if bmap is not None else world_bounds(world)
    if bmap is not None and getattr(bmap, "north_entrances", ()) and getattr(bmap, "south_entrances", ()):
        north_specs = tuple((e.name, e.edge, e.x, e.y) for e in bmap.north_entrances)
        south_specs = tuple((e.name, e.edge, e.x, e.y) for e in bmap.south_entrances)
    else:
        north_specs, south_specs = default_entrances_for_bounds(bounds_xy)

    entrances_by_owner: dict[int, list[EntrancePoint]] = {north_player.id: [], south_player.id: []}
    spawned: dict[int, list[Any]] = {north_player.id: [], south_player.id: []}
    seq = 0
    for player, specs in ((north_player, north_specs), (south_player, south_specs)):
        for label, edge, ex, ey in specs:
            mag_name = f"{MAGNET_OBJ_TYPE}_{seq:03d}"
            seq += 1
            obj = _make_entrance_object(world, player, mag_name, (ex, ey), edge)
            obj.entrance_label = label
            spawned[player.id].append(obj)
            entrances_by_owner[player.id].append(EntrancePoint(obj.id, label, edge, player.id, float(ex), float(ey)))
    world.entrances = entrances_by_owner
    spawn_points = getattr(world, "spawn_points", None)
    if isinstance(spawn_points, dict):
        for player, specs in ((north_player, north_specs), (south_player, south_specs)):
            rear = [s for s in specs if s[1] in ("north", "south")] or list(specs)
            mid = min(rear, key=lambda s: abs(s[2]))
            spawn_points[player.id] = (float(mid[2]), float(mid[3]))
    return spawned


def _to_entrance_point(obj: Any) -> EntrancePoint:
    return EntrancePoint(
        obj.id,
        str(getattr(obj, "entrance_label", obj.name)),
        str(getattr(obj, "entrance_edge", "edge")),
        int(obj.owner_id),
        float(obj.x),
        float(obj.y),
    )


def is_hq_object(obj: Any) -> bool:
    """Return True if `obj` is an HQ work under either real `ObjectStates.xml` or legacy sim tags."""
    states = getattr(obj, "states", ())
    if any(st in states for st in HQ_STATE_NAMES):
        return True
    kind = str(getattr(obj, "obj_type", "")).upper()
    return "_HQ_" in kind or kind.endswith("_HQ") or "TRENCH_HQ" in kind


def is_cp_object(obj: Any) -> bool:
    """Return True if `obj` is a capture point under real `ObjectStates.xml` or legacy sim tags."""
    states = getattr(obj, "states", ())
    return any(st in states for st in CP_STATE_NAMES)


_is_hq_obj = is_hq_object
_is_cp_obj = is_cp_object


def _owner_anchor_y(world: Any, owner_id: int) -> float | None:
    for obj in world.objects.values():
        if getattr(obj, "valid", False) and getattr(obj, "owner_id", None) == owner_id and _is_hq_obj(obj):
            return float(obj.y)
    flag_ys = [
        float(obj.y)
        for obj in world.objects.values()
        if getattr(obj, "valid", False) and getattr(obj, "owner_id", None) == owner_id and _is_cp_obj(obj)
    ]
    if flag_ys:
        return sum(flag_ys) / len(flag_ys)
    return None


def filter_own_side_entrances(entrances: list[EntrancePoint], anchor_y: float | None) -> list[EntrancePoint]:
    """Filter entrances to the owner's half around magnet midpoint `(min_y + max_y) / 2` (translation-invariant)."""
    if not entrances or anchor_y is None:
        return list(entrances)
    min_y = min(e.y for e in entrances)
    max_y = max(e.y for e in entrances)
    if max_y - min_y < ENTRANCE_SPAN_MIN_Y_U:
        return list(entrances)
    mid_y = (min_y + max_y) * 0.5
    own_sign = float(anchor_y) - mid_y
    kept = [e for e in entrances if (e.y - mid_y) * own_sign >= 0.0]
    return kept if kept else list(entrances)


def _select_live_entrances(world: Any, player_id: int, all_mags: list[EntrancePoint]) -> list[EntrancePoint]:
    anchor_y = _owner_anchor_y(world, player_id)
    geo_mags = filter_own_side_entrances(all_mags, anchor_y)
    player_obj = world.objects.get(player_id)
    my_team = getattr(player_obj, "team_id", None)
    enemy_pids = {
        oid
        for oid, obj in world.objects.items()
        if oid != player_id
        and getattr(obj, "valid", False)
        and getattr(obj, "classification", "") == "Player"
        and (my_team is None or getattr(obj, "team_id", None) != my_team)
    }
    eligible = [e for e in geo_mags if e.owner_id not in enemy_pids]
    if anchor_y is not None and eligible:
        return eligible
    own_mags = [e for e in geo_mags if e.owner_id == player_id]
    if own_mags:
        return own_mags
    if anchor_y is not None:
        return geo_mags
    return [e for e in all_mags if e.owner_id == player_id]


def owner_entrances(world: Any, player_id: int) -> list[EntrancePoint]:
    """Return live own-side map-edge entrances for `player_id` (handling neutral/mixed owners & translated origins)."""
    all_mags = [
        _to_entrance_point(obj)
        for obj in world.objects.values()
        if getattr(obj, "valid", False)
        and (MAGNET_STATE in getattr(obj, "states", ()) or str(getattr(obj, "obj_type", "")).upper() == MAGNET_OBJ_TYPE)
    ]
    if all_mags:
        picked = _select_live_entrances(world, player_id, all_mags)
        if picked:
            return picked
    cached = getattr(world, "entrances", None)
    if isinstance(cached, dict) and cached.get(player_id):
        return list(cached[player_id])
    fallback = getattr(world, "spawn_points", {}).get(player_id)
    if fallback is not None:
        return [EntrancePoint(None, "FALLBACK_EDGE", "edge", player_id, float(fallback[0]), float(fallback[1]))]
    return []


def _hq_side_sign(world: Any, owner_id: int) -> float | None:
    anchor_y = _owner_anchor_y(world, owner_id)
    if anchor_y is None:
        return None
    (_, ymin), (_, ymax) = world_bounds(world)
    mid_y = (ymin + ymax) * 0.5
    return 1.0 if anchor_y >= mid_y else -1.0


def pick_nearest_entrance(world: Any, player_id: int, target_x: float, target_y: float) -> EntrancePoint | None:
    """Pick the owner's map-edge entrance closest to `(target_x, target_y)`."""
    pts = owner_entrances(world, player_id)
    if not pts:
        return None
    tx, ty = float(target_x), float(target_y)
    return min(pts, key=lambda e: (e.x - tx) ** 2 + (e.y - ty) ** 2)


def nearest_passable_point(
    world: Any, move_class: str, x: float, y: float, *, side_sign: float | None = None
) -> tuple[bool, float, float]:
    """Clamp `(x, y)` inside playable bounds (and optional owner half) and nudge vehicles clear of dense woods."""
    (xmin, ymin), (xmax, ymax) = world_bounds(world)
    mid_y = (ymin + ymax) * 0.5
    y_lo = (
        max(ymin + BOUNDS_MARGIN_U, mid_y + LEGAL_HALF_MARGIN_U)
        if side_sign is not None and side_sign > 0.0
        else ymin + BOUNDS_MARGIN_U
    )
    y_hi = (
        min(ymax - BOUNDS_MARGIN_U, mid_y - LEGAL_HALF_MARGIN_U)
        if side_sign is not None and side_sign < 0.0
        else ymax - BOUNDS_MARGIN_U
    )
    px = max(xmin + BOUNDS_MARGIN_U, min(xmax - BOUNDS_MARGIN_U, float(x)))
    py = max(y_lo, min(y_hi, float(y)))
    bmap = getattr(world, "_terrain_bmap", None)
    mc_up = str(move_class or "").upper()
    avoid_blocking = any(tok in mc_up for tok in ("TANK", "VEH", "ARMOR", "ARTY"))
    if bmap is not None and avoid_blocking:
        for wood in getattr(bmap, "woods", ()):
            if not wood.blocking:
                continue
            dx, dy = px - wood.x, py - wood.y
            d = math.hypot(dx, dy)
            need = wood.radius + WOOD_CLEARANCE_U
            if d < need:
                ux, uy = (
                    (dx / d, dy / d)
                    if d > EPS
                    else (0.0, side_sign if side_sign is not None else (1.0 if py >= mid_y else -1.0))
                )
                if side_sign is not None and ((wood.y + uy * need) - mid_y) * side_sign < LEGAL_HALF_MARGIN_U:
                    uy = side_sign
                    ux = 0.0 if abs(dx) < EPS else math.copysign(0.5, dx)
                    norm = math.hypot(ux, uy)
                    ux, uy = ux / norm, uy / norm
                px = max(xmin + BOUNDS_MARGIN_U, min(xmax - BOUNDS_MARGIN_U, wood.x + ux * need))
                py = max(y_lo, min(y_hi, wood.y + uy * need))
    return True, px, py


def _owner_side_sign(world: Any, owner_id: int) -> float:
    hq_sign = _hq_side_sign(world, owner_id)
    if hq_sign is not None:
        return hq_sign
    (_xmin, ymin), (_xmax, ymax) = world_bounds(world)
    mid_y = (ymin + ymax) * 0.5
    pts = owner_entrances(world, owner_id)
    if pts:
        avg_y = sum(p.y for p in pts) / len(pts)
        return 1.0 if avg_y >= mid_y else -1.0
    sp = getattr(world, "spawn_points", {}).get(owner_id)
    if sp is not None:
        return 1.0 if float(sp[1]) >= mid_y else -1.0
    return 1.0


def resolve_prebattle_ground_xy(
    world: Any, owner_id: int, x: float, y: float, *, is_tank: bool = False
) -> tuple[float, float]:
    """Clamp a pre-battle ground placement onto legal owner-half passable terrain."""
    side_sign = _owner_side_sign(world, owner_id)
    _, px, py = nearest_passable_point(
        world, "TankPassability" if is_tank else "GroundNormal", x, y, side_sign=side_sign
    )
    return px, py


# NOTE: `COMPANY_INFANTRY_INDIAN_RAIDER` is intentionally omitted — stock `Faction1_Unit_Voters.xml:216`
# unlocks Indian Raiders without `TECH_INFCOM_EliteTraining`.
_OFFLINE_TECH_VOTERS: dict[str, tuple[str, ...]] = {
    "COMPANY_INFANTRY_GERMAN_STORMTROOPER": ("TECH_INFCOM_FlameWarfare",),
    "COMPANY_INFANTRY_STORMTROOPER": ("TECH_INFCOM_FlameWarfare",),
    "COMPANY_INFANTRY_BRITISH_FLAMETHROWER": ("TECH_INFCOM_FlameWarfare",),
    "COMPANY_INFANTRY_FRENCH_FLAMETHROWER": ("TECH_INFCOM_FlameWarfare",),
    "COMPANY_INFANTRY_GERMAN_GRENADIER": ("TECH_INFCOM_EliteTraining",),
    "COMPANY_INFANTRY_BRITISH_RAIDER": ("TECH_INFCOM_EliteTraining",),
    "COMPANY_INFANTRY_FRENCH_RAIDER": ("TECH_INFCOM_EliteTraining",),
    "COMPANY_INFANTRY_AMERICAN_RAIDER": ("TECH_INFCOM_EliteTraining",),
    "COMPANY_INFANTRY_CANADIAN_RAIDER": ("TECH_INFCOM_EliteTraining",),
}


def _check_unit_tech_voter(owner: Any, ot_up: str) -> tuple[bool, str]:
    req_techs: tuple[str, ...] = _OFFLINE_TECH_VOTERS.get(ot_up, ())
    if "TANK" in ot_up and not req_techs:
        req_techs = ("TECH_MECH_MechWarfare_1",)
    if not req_techs:
        return True, ""
    states = getattr(owner, "states", None)
    if states is None:
        return False, "DIRECT_PLACE_FAILED_TECH_METADATA_ABSENT"
    for rt in req_techs:
        if rt not in states:
            return False, f"DIRECT_PLACE_FAILED_MISSING_TECH:{rt}"
    return True, ""


def company_reinforcement_limit(owner: Any, obj_type: str) -> tuple[int, str]:
    """Match stock `PGServer.Get_Company_Reinforcement_Limit(player, obj_type)` from pools and tech voters."""
    if owner is None or not getattr(owner, "valid", False):
        return 0, "INVALID_PLAYER_REF"
    attrs = getattr(owner, "attributes", None) or {}
    ot_up = str(obj_type).upper()
    voter_ok, voter_reason = _check_unit_tech_voter(owner, ot_up)
    if not voter_ok:
        return 0, voter_reason
    if "AIRCRAFT" in ot_up:
        faction = str(getattr(owner, "faction", ""))
        if faction == "Faction2" or "GERMAN" in ot_up:
            keys: tuple[str, ...] = ("AircraftWingGermanCount",)
        elif "BRITISH" in ot_up:
            keys = ("AircraftWingBritishCount", "AircraftWingFrenchCount")
        else:
            keys = ("AircraftWingFrenchCount", "AircraftWingBritishCount")
        populated = [k for k in keys if k in attrs]
        if not populated:
            return 1, ""
        best = max(int(float(attrs.get(k, 0.0))) for k in populated)
        return (best, "") if best > 0 else (0, "DIRECT_PLACE_FAILED_NO_AIRCRAFT_WINGS")
    spec_key = _COMPANY_POOL_ATTRS.get(ot_up)
    cls_key = "TankCompanyCount" if "TANK" in ot_up else ("InfantryCompanyCount" if "INFANTRY" in ot_up else None)
    counts: list[int] = []
    if spec_key is not None and spec_key in attrs:
        counts.append(int(float(attrs[spec_key])))
    if cls_key is not None and cls_key in attrs:
        counts.append(int(float(attrs[cls_key])))
    if not counts:
        rem_pop = max(0, int(getattr(owner, "max_population", 30)) - int(getattr(owner, "population", 0)))
        return rem_pop, ""
    limit = max(0, min(counts))
    return (limit, "") if limit > 0 else (0, "DIRECT_PLACE_FAILED_NO_UNIT_POOL")


def _set_fail_reason(fail_reason: Any, code: str) -> None:
    if fail_reason is not None:
        fail_reason[0] = code


def _trench_occupation(world: Any, trench_id: int, owner_id: int) -> int:
    fn = getattr(world, "get_trench_occupation", None)
    if callable(fn):
        return int(fn(trench_id, owner_id))
    tr = world.objects.get(trench_id)
    if tr is None:
        return 0
    return sum(
        1
        for cid in getattr(tr, "occupants", ())
        if cid in world.objects and world.objects[cid].valid and world.objects[cid].owner_id == owner_id
    )


def validate_prebattle_trench_target(
    world: Any, owner_id: int, target_obj: Any, unit_flags: tuple[bool, bool, bool]
) -> tuple[bool, str]:
    """Validate direct pre-battle placement into a friendly trench/HQ/bunker."""
    is_aircraft, is_tank, is_arty = unit_flags
    if is_aircraft or is_tank or is_arty:
        return False, "DIRECT_PLACE_FAILED_INVALID_TARGET"
    if target_obj is None or not getattr(target_obj, "valid", False):
        return False, "DIRECT_PLACE_FAILED_INVALID_TARGET"
    if getattr(target_obj, "classification", "") != "Building" or getattr(target_obj, "owner_id", None) != owner_id:
        return False, "DIRECT_PLACE_FAILED_INVALID_TARGET"
    max_occ = int(getattr(target_obj, "max_occupation", 0) or 0)
    if max_occ < MIN_GROUND_OCC or getattr(target_obj, "is_comm_trench", False):
        return False, "DIRECT_PLACE_FAILED_INVALID_TARGET"
    if _trench_occupation(world, target_obj.id, owner_id) >= max_occ:
        return False, "DIRECT_PLACE_FAILED_TRENCH_FULL"
    return True, ""


def _tag_last_spawn_event(world: Any, comp_id: int, extra: dict[str, Any]) -> None:
    trace = getattr(world, "trace", None)
    if not trace:
        return
    for ev in reversed(trace[-8:]):
        if getattr(ev, "kind", "") == "spawn_reinforcement" and ev.data.get("company_id") == comp_id:
            ev.data.update(extra)
            return


def _garrison_order_for_company(comp: Any, target_obj: Any) -> None:
    cur_order = getattr(comp, "order", None)
    if cur_order is not None:
        order_cls = type(cur_order)
        comp.order = order_cls(kind="garrison", target_id=target_obj.id, target_x=target_obj.x, target_y=target_obj.y)
    else:
        comp.order = SimpleNamespace(
            kind="garrison", target_id=target_obj.id, target_x=target_obj.x, target_y=target_obj.y
        )


def _unpack_reinforcement_args(
    args: tuple[Any, ...], kwargs: dict[str, Any]
) -> tuple[Any, str, float, float, Any, Any]:
    player_ref = args[0] if len(args) > 0 else kwargs.get("player_ref")
    obj_type = str(args[1] if len(args) > 1 else kwargs.get("obj_type", ""))
    x = float(args[ARG_IDX_X] if len(args) > ARG_IDX_X else kwargs.get("x", 0.0))
    y = float(args[ARG_IDX_Y] if len(args) > ARG_IDX_Y else kwargs.get("y", 0.0))
    target_ref = args[MAX_ARG_COUNT_TARGET] if len(args) > MAX_ARG_COUNT_TARGET else kwargs.get("target_ref")
    fail_reason = args[MAX_ARG_COUNT_FAIL] if len(args) > MAX_ARG_COUNT_FAIL else kwargs.get("fail_reason")
    return player_ref, obj_type, x, y, target_ref, fail_reason


def _apply_post_spawn_behavior(
    world: Any,
    owner: Any,
    comp: Any,
    plan: dict[str, Any],
) -> None:
    is_prebattle = plan["is_prebattle"]
    is_aircraft = plan["is_aircraft"]
    target_obj = plan["target_obj"]
    if is_aircraft and "AIR_SUPERIORITY" in plan["ot_up"]:
        bonus = AIR_ENGINE_UPGRADE_BONUS_S if "TECH_AIRSUP_EngineUpgrades" in owner.states else 0.0
        comp.despawn_at = world.now + AIR_SUPERIORITY_FUEL_S + bonus
    if is_prebattle and not is_aircraft:
        comp.order = None
        if target_obj is not None and hasattr(world, "enter_trench_physical"):
            world.enter_trench_physical(comp.id, target_obj.id)
        _tag_last_spawn_event(
            world,
            comp.id,
            {
                "direct_placed": True,
                "phase": getattr(world, "game_phase", "GAME_PHASE_PRE_BATTLE"),
                "target_trench_id": target_obj.id if target_obj is not None else None,
                "entrance_id": None,
                "entrance_edge": None,
            },
        )
        return
    if (
        not is_aircraft
        and not plan["is_tank"]
        and not plan["is_arty"]
        and target_obj is not None
        and getattr(target_obj, "valid", False)
        and target_obj.owner_id == owner.id
        and int(getattr(target_obj, "max_occupation", 0) or 0) > 0
    ):
        _garrison_order_for_company(comp, target_obj)
    ent = plan["entrance"]
    _tag_last_spawn_event(
        world,
        comp.id,
        {
            "direct_placed": False,
            "phase": getattr(world, "game_phase", "GAME_PHASE_TACTICAL_BATTLE"),
            "target_trench_id": target_obj.id if target_obj is not None else None,
            "entrance_id": ent.obj_id if ent is not None else None,
            "entrance_edge": ent.edge if ent is not None else "edge",
            "entrance_x": ent.x if ent is not None else comp.x,
            "entrance_y": ent.y if ent is not None else comp.y,
        },
    )


def _resolve_spawn_plan(
    world: Any, owner: Any, obj_type: str, target_obj: Any, req_xy: tuple[float, float]
) -> dict[str, Any]:
    ot_up = obj_type.upper()
    is_aircraft = "AIRCRAFT" in ot_up
    is_tank = "TANK" in ot_up
    is_arty = any(tok in ot_up for tok in _ARTY_TOKENS)
    is_prebattle = getattr(world, "game_phase", "GAME_PHASE_PRE_BATTLE") != "GAME_PHASE_TACTICAL_BATTLE"
    has_valid_target = target_obj is not None and getattr(target_obj, "valid", False)
    dest_x = float(target_obj.x) if has_valid_target else req_xy[0]
    dest_y = float(target_obj.y) if has_valid_target else req_xy[1]
    entrance: EntrancePoint | None = None
    if is_prebattle and not is_aircraft:
        spawn_xy = (
            (float(target_obj.x), float(target_obj.y))
            if has_valid_target
            else resolve_prebattle_ground_xy(world, owner.id, dest_x, dest_y, is_tank=is_tank)
        )
    else:
        entrance = pick_nearest_entrance(world, owner.id, dest_x, dest_y)
        spawn_xy = (entrance.x, entrance.y) if entrance is not None else (dest_x, dest_y)
    return {
        "is_prebattle": is_prebattle,
        "is_aircraft": is_aircraft,
        "is_tank": is_tank,
        "is_arty": is_arty,
        "ot_up": ot_up,
        "target_obj": target_obj,
        "dest_xy": (dest_x, dest_y),
        "spawn_xy": spawn_xy,
        "entrance": entrance,
    }


def _invoke_with_spawn_point(world: Any, owner_id: int, spawn_xy: tuple[float, float], fn: Any) -> Any:
    spawn_points = getattr(world, "spawn_points", None)
    had_prev = isinstance(spawn_points, dict) and owner_id in spawn_points
    prev_sp = spawn_points.get(owner_id) if isinstance(spawn_points, dict) else None
    if isinstance(spawn_points, dict):
        spawn_points[owner_id] = spawn_xy
    try:
        return fn()
    finally:
        if isinstance(spawn_points, dict):
            if had_prev:
                spawn_points[owner_id] = prev_sp
            else:
                spawn_points.pop(owner_id, None)


def _make_create_wrapper(host: Any, world: Any, raw_create: Any) -> Any:
    def create_reinforcement(*args: Any, **kwargs: Any) -> Any:
        player_ref, obj_type, x, y, target_ref, fail_reason = _unpack_reinforcement_args(args, kwargs)
        owner = host.obj(player_ref)
        if owner is None or not getattr(owner, "valid", False):
            _set_fail_reason(fail_reason, "DIRECT_PLACE_FAILED_INVALID_PLAYER")
            return None
        target_obj = host.obj(target_ref) if target_ref is not None else None
        plan = _resolve_spawn_plan(world, owner, obj_type, target_obj, (x, y))
        if plan["is_prebattle"] and target_ref is not None:
            ok, reason = validate_prebattle_trench_target(
                world, owner.id, target_obj, (plan["is_aircraft"], plan["is_tank"], plan["is_arty"])
            )
            if not ok:
                _set_fail_reason(fail_reason, reason)
                return None
        dest_x, dest_y = plan["dest_xy"]
        ref = _invoke_with_spawn_point(
            world,
            owner.id,
            plan["spawn_xy"],
            lambda: raw_create(player_ref, obj_type, dest_x, dest_y, target_ref, fail_reason),
        )
        if ref is not None:
            comp = host.obj(ref)
            if comp is not None:
                _apply_post_spawn_behavior(world, owner, comp, plan)
        return ref

    return create_reinforcement


def _make_retreat_wrapper(host: Any, world: Any, raw_retreat: Any) -> Any:
    def retreat_company(comp_ref: Any) -> None:
        raw_retreat(comp_ref)
        comp = host.obj(comp_ref)
        if comp is not None and comp.valid and comp.order is not None:
            retreating_ids: set[int] = getattr(world, "_retreating_ids", set())
            retreating_ids.add(comp.id)
            world._retreating_ids = retreating_ids
            ent = pick_nearest_entrance(world, comp.owner_id, comp.x, comp.y)
            if ent is not None:
                comp.order.target_x = ent.x
                comp.order.target_y = ent.y

    return retreat_company


def apply_real_only_object_states(world: Any) -> None:
    """Strip legacy sim-only `'HQ'`/`'CapturePoint'`/`'UnderFire'` tags, leaving real ObjectStates.xml states."""
    world._real_only_states = True
    for obj in world.objects.values():
        if not getattr(obj, "valid", False):
            continue
        states = getattr(obj, "states", None)
        if not isinstance(states, set):
            continue
        if "HQ" in states or is_hq_object(obj):
            states.discard("HQ")
            states.update(("HeadQuarters", "ScoreTrackCapturePointHQ", "AR_TYPE_TRENCH_HQ"))
        if "CapturePoint" in states or is_cp_object(obj):
            states.discard("CapturePoint")
            states.add("ScoreTrackCapturePoint")
        states.discard("UnderFire")


def make_reinforcement_wrappers(host: Any, world: Any, raw_create: Any, raw_retreat: Any) -> dict[str, Any]:
    """Build `PGServer` wrappers for `Create_Reinforcement`, `Get_Company_Reinforcement_Limit`, and retreat."""
    updates: dict[str, Any] = {
        "Get_Company_Reinforcement_Limit": lambda player_ref, obj_type: company_reinforcement_limit(
            host.obj(player_ref), str(obj_type)
        )
    }
    if callable(raw_create):
        updates["Create_Reinforcement"] = _make_create_wrapper(host, world, raw_create)
    if callable(raw_retreat):
        updates["Retreat_Company"] = _make_retreat_wrapper(host, world, raw_retreat)
    return updates
