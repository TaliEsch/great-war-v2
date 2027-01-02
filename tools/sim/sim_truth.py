"""XML-verified tactical combat, vision, capture, artillery-arc, balloon, and retreat truth rules.

Centralizes stock tactical combat modifiers, structure prices/capacities/health, vision radii,
artillery firing arcs, and clean instance-scoped runtime wrappers (`install_world_truth`,
`wrap_host_truth`) for `BattlefieldWorld` and `SimulationHost` without mutating base `sim` globals.
"""

from __future__ import annotations

import inspect
import math
from typing import Any

from . import deployment, firing_arcs

# Stock structure TacticalPrice values
XML_STRUCTURE_PRICE_PATTERNS: tuple[tuple[str, float], ...] = (
    ("COMMUNICATION_TRENCH", 2.0),
    ("FIRING_TRENCH_ADVANCED", 30.0),
    ("TRENCH_TRIANGLE_TEST", 20.0),
    ("FIRING_TRENCH_IMPROVED", 20.0),
    ("FIRING_TRENCH_BASIC", 2.0),
    ("TRENCH_RESERVE_BUNKER", 100.0),
    ("TRENCH_SPUR_MG_CONCRETE", 50.0),
    ("TURRET_MG_CONCRETE", 50.0),
    ("TRENCH_SPUR_MG", 30.0),
    ("TURRET_MG", 30.0),
    ("TRENCH_SPUR_MORTAR_CONCRETE", 50.0),
    ("TURRET_MORTAR_CONCRETE", 50.0),
    ("TRENCH_SPUR_MORTAR", 30.0),
    ("TURRET_MORTAR", 30.0),
    ("TRENCH_SPUR_ANTIAIR", 18.0),
    ("TURRET_ANTIAIR", 18.0),
    ("TRENCH_SPUR_AMMODUMP", 25.0),
    ("STRUCTURE_AMMODUMP", 25.0),
    ("TRENCH_SPUR_OBS_BALLOON", 150.0),
    ("STRUCTURE_OBSERVATION_BALLOON", 150.0),
    ("GRID_PLACE_RAZORWIRE", 15.0),
    ("GRID_PLACE_BARBWIRE", 7.0),
    ("TRENCH_LIGHT_FIELD_GUN", 70.0),
    ("TRENCH_ARTILLERY_COMPANY_FRENCH_75", 70.0),
    ("TRENCH_ARTILLERY_COMPANY", 90.0),
    ("UNDERMINE_MOAB", 500.0),
    ("TURRET_FORT_", 0.0),
    ("HQ", 0.0),
)

# Stock RevealRadius values by object category, weather, and ObservationTraining
REVEAL_RIFLE_INFANTRY = 4500.0
REVEAL_ASSAULT_INFANTRY = 4000.0
REVEAL_GERMAN_ELITE = 4000.0
REVEAL_TANK = 4800.0
REVEAL_SPUR = 4800.0
REVEAL_HQ = 2000.0
REVEAL_ARTILLERY = 325.0
REVEAL_RECON_AIRCRAFT = 2000.0
REVEAL_COMBAT_AIRCRAFT = 0.0
REVEAL_BALLOON_CLEAR = 12000.0
REVEAL_BALLOON_CLEAR_TECH = 15000.0
REVEAL_BALLOON_FOG = 9000.0
REVEAL_BALLOON_FOG_TECH = 11000.0
REVEAL_BALLOON_BLIZZARD = 6000.0
REVEAL_BALLOON_BLIZZARD_TECH = 7500.0
FOREST_SPOT_RADIUS = 750.0
GAS_VISION_MULT = 0.75
FOG_VISION_MULT = 0.75
BLIZZARD_VISION_MULT = 0.50

# Stock artillery range & firing arc bounds (ArcRange = 140 deg -> +/-70 deg)
LIGHT_ARTY_MIN_RANGE = 1300.0
LIGHT_ARTY_MAX_RANGE = 17500.0
HEAVY_ARTY_MIN_RANGE = 2500.0
HEAVY_ARTY_MAX_RANGE = 20000.0
SIEGE_ARTY_MAX_RANGE = 30000.0
FIELD_ARTY_HALF_ARC_DEG = 70.0
FULL_CIRCLE_HALF_ARC_DEG = 180.0

# Stock observation balloon toggle timings & HP
BALLOON_TOGGLE_COOLDOWN_S = 20.0
BALLOON_DEPLOY_DELAY_S = 5.2
BALLOON_RETRACT_DELAY_S = 2.0
BALLOON_HP_ALLIES = 300.0
BALLOON_HP_GERMAN = 330.0

# Stock capture tracking radii, rates, and signal cadence
# Verified against Capturable_Strategic_Location_Marker.xml, Trench_HQ_Triangle.xml,
# and live recorded captures: RefreshInterval=0.5s, Pow(n, 1.0) -> 2.0 pts/co/s, OwnedCaptureValue=240.0 (120 co*s).
CP_TRACKING_DISTANCE = 2200.0
HQ_TRACKING_DISTANCE = 650.0
CP_CAPTURE_RATE = 2.0
HQ_CAPTURE_RATE = 2.0
CAPTURE_DECAY_RATE = 2.0
CAPTURE_SIGNAL_INTERVAL_S = 5.0
RETREAT_EXIT_RADIUS = 120.0

# Stock Rolling Barrage smoke, barrage suppression durations, and Air Superiority fuel
ROLLING_SMOKE_DURATION_S = 15.0
ROLLING_SMOKE_RADIUS = 600.0
ROLLING_SUPPRESS_S = 6.0
AIR_BURST_SUPPRESS_S = 6.0
AIR_SUPERIORITY_FUEL_S = deployment.AIR_SUPERIORITY_FUEL_S
AIR_ENGINE_UPGRADE_BONUS_S = deployment.AIR_ENGINE_UPGRADE_BONUS_S

# Stock open-ground direct-fire / indirect-fire cover multipliers
PRONE_COVER_MULT = 0.75
AFRICAN_OPEN_MULT = 0.90
SMOKE_COVER_MULT = 0.20
SMOKE_COVER_CANADIAN_MULT = 0.05

# Stock structure MaxHealth and MaxFriendlyOccupation constants
WIRE_MAX_HEALTH = 5.0
FORT_OR_BUNKER_MAX_HEALTH = 2000.0
CONCRETE_TURRET_MAX_HEALTH = 600.0
GERMAN_CONCRETE_MORTAR_MAX_HEALTH = 300.0
SPUR_STANDARD_MAX_HEALTH = 300.0
COMM_TRENCH_MAX_HEALTH = 600.0
FIRING_TRENCH_MAX_HEALTH = 800.0
FIRING_TRENCH_MAX_OCCUPATION = 2
RESERVE_BUNKER_MAX_OCCUPATION = 5

_ASSAULT_TOKENS = ("RAIDER", "GRENADIER", "FLAMETHROWER", "STORMTROOPER")
_NON_INFANTRY_TOKENS = ("TANK", "ARTY", "ARTILLERY", "AIRCRAFT", "FIELD_GUN")
_ARTILLERY_TOKENS = ("ARTY", "ARTILLERY", "FIELD_GUN")
_ZERO_OCC_TOKENS = (
    "BARBWIRE",
    "RAZORWIRE",
    "SPUR_",
    "TURRET_",
    "BALLOON",
    "AMMODUMP",
    "CAPTURE_POINT",
    "ARTILLERY",
    "FIELD_GUN",
)
_GARRISON_TRENCH_TOKENS = ("FIRING_TRENCH", "TRENCH_TRIANGLE_TEST", "TRENCH_HQ", "COMMAND_TRENCH", "HQ")
_PRONE_OR_COVER_STATES = ("InfantryProne", "ProneAttack", "InCoverRegion")
_AFRICAN_EXCLUDED_STATES = (
    "InTrench",
    "ManningTrench",
    "WalkingThroughCommunicationTrench",
    "InfantryProne",
    "ProneAttack",
)
_WIRE_HP_TOKENS = ("BARBWIRE", "RAZORWIRE", "BARB_WIRE", "RAZOR_WIRE")
_HEAVY_STRUCTURE_TOKENS = ("TURRET_FORT_", "RESERVE_BUNKER", "TRENCH_HQ", "COMMAND_TRENCH", "HQ")
_STANDARD_SPUR_TOKENS = (
    "SPUR_MG",
    "TURRET_MG",
    "SPUR_MORTAR",
    "TURRET_MORTAR",
    "SPUR_AA",
    "ANTIAIR",
    "AMMODUMP",
)
_RECON_SUFFIXES = ("_FIGHTER_02", "_NIEUPORT17C1_02", "_TRIPLANE_DR1_02")
_NORTH_FACING_DEG = 90.0
_SOUTH_FACING_DEG = 270.0
_EPS = 1e-6
_WHIPPET_POS_EPS = 1e-3
_CAPTURE_TRACE_KINDS = frozenset({"cp_captured", "hq_captured"})


class GroundPoint:
    """Lightweight point object for terrain LOS queries without per-call class allocation."""

    __slots__ = ("is_aircraft", "is_balloon", "is_tank", "x", "y")

    def __init__(self, x: float, y: float) -> None:
        self.x = x
        self.y = y
        self.is_aircraft = False
        self.is_balloon = False
        self.is_tank = False


def xml_structure_price(obj_type: str) -> float | None:
    """Return stock `TacticalPrice` for a tactical structure type, or None if unknown."""
    kind = str(obj_type).upper()
    for prefix, price in XML_STRUCTURE_PRICE_PATTERNS:
        if prefix in kind:
            return price
    return None


def xml_structure_max_occupation(obj_type: str) -> int | None:
    """Return stock `MaxFriendlyOccupation` for trenches, bunkers, spurs, and wire."""
    kind = str(obj_type).upper()
    occ: int | None = None
    if "RESERVE_BUNKER" in kind or "BUNKER" in kind:
        occ = RESERVE_BUNKER_MAX_OCCUPATION
    elif "COMMUNICATION_TRENCH" in kind or any(tok in kind for tok in _ZERO_OCC_TOKENS):
        occ = 0
    elif any(tok in kind for tok in _GARRISON_TRENCH_TOKENS):
        occ = FIRING_TRENCH_MAX_OCCUPATION
    return occ


def xml_structure_max_health(obj_type: str) -> float | None:
    """Return stock `MaxHealth` for tactical structures, spurs, wires, and balloons."""
    kind = str(obj_type).upper()
    health: float | None = None
    if any(tok in kind for tok in _WIRE_HP_TOKENS):
        health = WIRE_MAX_HEALTH
    elif "BALLOON" in kind and "AIRCRAFT" not in kind:
        health = BALLOON_HP_GERMAN if ("GERMAN" in kind or "_CP" in kind) else BALLOON_HP_ALLIES
    elif any(tok in kind for tok in _HEAVY_STRUCTURE_TOKENS):
        health = FORT_OR_BUNKER_MAX_HEALTH
    elif "CONCRETE" in kind and "MORTAR" in kind:
        # Stock XML sets German Concrete Mortar to 300 HP vs Allied 600 HP
        # (V2 mod stock_fixes.py raises it to 600 HP when the mod XML is active).
        health = GERMAN_CONCRETE_MORTAR_MAX_HEALTH if "GERMAN" in kind else CONCRETE_TURRET_MAX_HEALTH
    elif "CONCRETE" in kind and "MG" in kind:
        health = CONCRETE_TURRET_MAX_HEALTH
    elif any(tok in kind for tok in _STANDARD_SPUR_TOKENS):
        health = SPUR_STANDARD_MAX_HEALTH
    elif "COMMUNICATION_TRENCH" in kind:
        health = COMM_TRENCH_MAX_HEALTH
    elif "FIRING_TRENCH" in kind or "TRENCH_TRIANGLE_TEST" in kind:
        health = FIRING_TRENCH_MAX_HEALTH
    return health


def is_recon_aircraft(obj_type: str) -> bool:
    """Return True if `obj_type` is a Recon aircraft sortie (the only plane with FoW reveal)."""
    kind = str(obj_type).upper()
    return "RECON" in kind or kind.endswith(_RECON_SUFFIXES)


def is_base_infantry_company(obj: Any) -> bool:
    """Return True if `obj` is a living infantry company eligible for flag and HQ capture."""
    if not getattr(obj, "valid", False) or getattr(obj, "classification", "") != "Company":
        return False
    if getattr(obj, "is_tank", False) or getattr(obj, "is_artillery", False) or getattr(obj, "is_aircraft", False):
        return False
    kind = str(getattr(obj, "obj_type", "")).upper()
    return not any(tok in kind for tok in _NON_INFANTRY_TOKENS)


def is_whippet_tank(obj_type: str) -> bool:
    """Return True for Whippet tanks whose MG target filter excludes trenched infantry."""
    return "WHIPPET" in str(obj_type).upper()


def is_artillery_unit(obj: Any) -> bool:
    """Return True if `obj` is a field or siege artillery battery subject to artillery range/arc checks."""
    if getattr(obj, "is_artillery", False):
        return True
    kind = str(getattr(obj, "obj_type", "")).upper()
    return any(tok in kind for tok in _ARTILLERY_TOKENS)


def is_light_artillery(obj_type: str) -> bool:
    """Return True for light field artillery batteries (1300-17500 u range)."""
    kind = str(obj_type).upper()
    return any(tok in kind for tok in ("LIGHT", "FRENCH_75", "FIELD_GUN"))


def is_siege_artillery(obj_type: str) -> bool:
    """Return True for off-map siege artillery (0-30000 u, 360 deg)."""
    return "SIEGE" in str(obj_type).upper()


def artillery_range_bounds(obj_type: str) -> tuple[float, float, float]:
    """Return `(min_range_u, max_range_u, half_arc_deg)` for stock artillery classes."""
    if is_siege_artillery(obj_type):
        return (0.0, SIEGE_ARTY_MAX_RANGE, FULL_CIRCLE_HALF_ARC_DEG)
    if is_light_artillery(obj_type):
        return (LIGHT_ARTY_MIN_RANGE, LIGHT_ARTY_MAX_RANGE, FIELD_ARTY_HALF_ARC_DEG)
    return (HEAVY_ARTY_MIN_RANGE, HEAVY_ARTY_MAX_RANGE, FIELD_ARTY_HALF_ARC_DEG)


def artillery_fire_bearing_deg(obj: Any) -> float:
    """Return effective firing centre bearing for a battery, handling unset default facing=0."""
    facing = getattr(obj, "facing", None)
    centre = float(facing) % 360.0 if facing is not None else 0.0
    if not getattr(obj, "facing_explicit", True) and centre == 0.0:
        return _SOUTH_FACING_DEG if float(getattr(obj, "y", 0.0)) > 0.0 else _NORTH_FACING_DEG
    return centre


def is_in_artillery_arc(gun: Any, target_x: float, target_y: float, ability_name: str = "") -> bool:
    """Enforce stock 140 deg (`+/-70 deg`) firing arc for field artillery abilities only."""
    if not is_artillery_unit(gun):
        return True
    ab_u = str(ability_name).upper()
    if "SIEGE" in ab_u or "UNDERMINE" in ab_u or is_siege_artillery(getattr(gun, "obj_type", "")):
        return True
    dx = float(target_x) - float(gun.x)
    dy = float(target_y) - float(gun.y)
    if dx * dx + dy * dy <= 1.0:
        return True
    if getattr(gun, "facing", None) is None:
        return True
    centre = artillery_fire_bearing_deg(gun)
    bearing = math.degrees(math.atan2(dy, dx)) % 360.0
    delta = abs(((bearing - centre + FULL_CIRCLE_HALF_ARC_DEG) % 360.0) - FULL_CIRCLE_HALF_ARC_DEG)
    return delta <= FIELD_ARTY_HALF_ARC_DEG + _EPS


_STATIC_VISION_CACHE: dict[tuple[str, str, bool, bool, bool, bool, bool, bool], tuple[float, bool]] = {}
_OBS_CACHE_MIN_OBJECTS = 32
_FOREST_SPOT_RADIUS_SQ = FOREST_SPOT_RADIUS * FOREST_SPOT_RADIUS


def _weather_flags(owner_states: Any, obj_states: Any) -> tuple[bool, bool]:
    if not owner_states and not obj_states:
        return False, False
    is_blizzard = (
        "BlizzardFOWRevealRangeDecrease" in owner_states
        or "ReducedVision_Blizzard" in owner_states
        or "BlizzardFOWRevealRangeDecrease" in obj_states
        or "ReducedVision_Blizzard" in obj_states
    )
    is_fog = (
        "TacticalFOWRevealRangeDecrease" in owner_states
        or "ReducedVision_Fog" in owner_states
        or "TacticalFOWRevealRangeDecrease" in obj_states
        or "ReducedVision_Fog" in obj_states
    )
    return is_blizzard, is_fog


def _static_vision_info(obj: Any) -> tuple[float, bool]:
    key = (
        str(getattr(obj, "obj_type", "")),
        str(getattr(obj, "classification", "")),
        bool(getattr(obj, "is_aircraft", False)),
        bool(getattr(obj, "is_balloon", False)),
        bool(getattr(obj, "is_tank", False)),
        bool(getattr(obj, "is_artillery", False)),
        bool(getattr(obj, "is_turret", False)),
        bool(getattr(obj, "is_mortar_spur", False)),
    )
    cached = _STATIC_VISION_CACHE.get(key)
    if cached is not None:
        return cached
    obj_type, cls_name, is_air, is_bal_flag, is_tank, is_arty, is_tur, is_mort = key
    kind = obj_type.upper()
    is_bal = is_bal_flag or ("BALLOON" in kind and not is_air)
    radius = 0.0
    if is_air:
        radius = REVEAL_RECON_AIRCRAFT if is_recon_aircraft(kind) else REVEAL_COMBAT_AIRCRAFT
    elif is_bal:
        radius = REVEAL_BALLOON_CLEAR
    elif cls_name == "Company":
        if is_arty:
            radius = REVEAL_ARTILLERY
        elif is_tank:
            radius = REVEAL_TANK
        elif any(tok in kind for tok in _ASSAULT_TOKENS):
            radius = REVEAL_ASSAULT_INFANTRY
        elif "GERMAN_ELITE" in kind:
            radius = REVEAL_GERMAN_ELITE
        else:
            radius = REVEAL_RIFLE_INFANTRY
    elif is_tur or is_mort or "SPUR_" in kind or "TURRET_" in kind:
        radius = REVEAL_SPUR
    res = (radius, is_bal)
    _STATIC_VISION_CACHE[key] = res
    return res


def xml_balloon_vision_radius(
    owner_states: Any,
    obj_states: Any = (),
    *,
    base_override: float | None = None,
) -> float:
    """Return stock Observation Balloon RevealRadius across weather and ObservationTraining."""
    ost = owner_states or ()
    has_tech = "TECH_AIRSUP_ObservationTraining" in ost
    is_blizzard, is_fog = _weather_flags(ost, obj_states)
    if has_tech:
        if is_blizzard:
            xml_r = REVEAL_BALLOON_BLIZZARD_TECH
        elif is_fog:
            xml_r = REVEAL_BALLOON_FOG_TECH
        else:
            xml_r = REVEAL_BALLOON_CLEAR_TECH
    elif is_blizzard:
        xml_r = REVEAL_BALLOON_BLIZZARD
    elif is_fog:
        xml_r = REVEAL_BALLOON_FOG
    else:
        xml_r = REVEAL_BALLOON_CLEAR
    if base_override is not None and abs(base_override - REVEAL_BALLOON_CLEAR) > _EPS:
        return float(base_override) * (xml_r / REVEAL_BALLOON_CLEAR)
    return xml_r


def xml_unit_vision_radius(
    obj: Any,
    owner_states: Any = (),
    *,
    balloon_base_override: float | None = None,
) -> float:
    """Return stock `RevealRadius` per object type, weather, tech, and gas state."""
    base_r, is_bal = _static_vision_info(obj)
    states = getattr(obj, "states", ())
    if is_bal:
        if "IsDeployed" not in states:
            return 0.0
        radius = xml_balloon_vision_radius(owner_states, states, base_override=balloon_base_override)
    elif base_r > 0.0:
        radius = base_r
    elif deployment.is_hq_object(obj):
        radius = REVEAL_HQ
    else:
        return 0.0
    if states and ("InGasAttack" in states or "SpurGasAttack" in states):
        radius *= GAS_VISION_MULT
    if not is_bal and (owner_states or states):
        is_blizzard, is_fog = _weather_flags(owner_states, states)
        if is_blizzard:
            radius *= BLIZZARD_VISION_MULT
        elif is_fog:
            radius *= FOG_VISION_MULT
    return radius


def invalidate_observer_cache(world: Any) -> None:
    """Clear the per-world cached observer index after ownership or unit-type mutations."""
    if hasattr(world, "_truth_obs_cache"):
        world._truth_obs_cache = None


def _candidate_observers(world: Any, player_id: int) -> list[tuple[Any, float, bool, bool, bool]]:
    objs = world.objects
    n_objs = len(objs)

    def _entry(o: Any) -> tuple[Any, float, bool, bool, bool] | None:
        base_r, is_bal = _static_vision_info(o)
        if base_r <= 0.0 and not is_bal:
            if not deployment.is_hq_object(o):
                return None
            base_r = REVEAL_HQ
        is_air = bool(getattr(o, "is_aircraft", False))
        is_ground_co = not is_air and o.classification == "Company" and not getattr(o, "is_artillery", False)
        return (o, base_r, is_bal, is_air, is_ground_co)

    if n_objs < _OBS_CACHE_MIN_OBJECTS:
        res: list[tuple[Any, float, bool, bool, bool]] = []
        for o in objs.values():
            if o.valid and o.owner_id == player_id and o.classification != "Player":
                ent = _entry(o)
                if ent is not None:
                    res.append(ent)
        return res
    cache = getattr(world, "_truth_obs_cache", None)
    if cache is None or cache[0] != n_objs:
        by_owner: dict[int, list[tuple[Any, float, bool, bool, bool]]] = {}
        for o in objs.values():
            if o.classification == "Player" or o.owner_id is None:
                continue
            ent = _entry(o)
            if ent is not None:
                by_owner.setdefault(o.owner_id, []).append(ent)
        cache = (n_objs, by_owner)
        world._truth_obs_cache = cache
    return cache[1].get(player_id, [])


def _unit_radius_fast(
    base_r: float,
    is_bal: bool,
    obj_states: Any,
    owner_states: Any,
    precomp: tuple[float, float, float],
) -> float:
    bal_default_r, bal_override, owner_w_mult = precomp
    if is_bal:
        if "IsDeployed" not in obj_states:
            return 0.0
        radius = (
            xml_balloon_vision_radius(owner_states, obj_states, base_override=bal_override)
            if (
                "BlizzardFOWRevealRangeDecrease" in obj_states
                or "ReducedVision_Blizzard" in obj_states
                or "TacticalFOWRevealRangeDecrease" in obj_states
                or "ReducedVision_Fog" in obj_states
            )
            else bal_default_r
        )
    else:
        radius = base_r * owner_w_mult
        if obj_states:
            if "BlizzardFOWRevealRangeDecrease" in obj_states or "ReducedVision_Blizzard" in obj_states:
                radius = base_r * BLIZZARD_VISION_MULT
            elif owner_w_mult > FOG_VISION_MULT and (
                "TacticalFOWRevealRangeDecrease" in obj_states or "ReducedVision_Fog" in obj_states
            ):
                radius = base_r * FOG_VISION_MULT
    if obj_states and ("InGasAttack" in obj_states or "SpurGasAttack" in obj_states):
        radius *= GAS_VISION_MULT
    return radius


def player_can_see_point(world: Any, player_id: int, x: float, y: float, bmap: Any = None) -> bool:
    """Fast unified visibility check for `player_id` at `(x, y)` using XML radii, smoke, terrain, and woods."""
    owner = world.objects.get(player_id)
    owner_states = getattr(owner, "states", ()) if owner is not None else ()
    bal_override = float(getattr(world, "balloon_vision_radius", REVEAL_BALLOON_CLEAR))
    bal_default_r = xml_balloon_vision_radius(owner_states, (), base_override=bal_override)
    owner_blizz, owner_fog = _weather_flags(owner_states, ())
    owner_w_mult = BLIZZARD_VISION_MULT if owner_blizz else (FOG_VISION_MULT if owner_fog else 1.0)
    precomp = (bal_default_r, bal_override, owner_w_mult)
    if bmap is None:
        bmap = getattr(world, "_terrain_bmap", None)
    los_fn = getattr(world, "_terrain_los_fn", None) or (bmap.has_los if bmap is not None else None)
    smoke_fn = (
        firing_arcs.unwrap_directional_arc_los(getattr(world, "_smoke_los_raw", world.is_los_blocked_by_smoke))
        if getattr(world, "_smoke_zones", None)
        else None
    )
    tgt_in_woods = bool(getattr(world, "forest_hiding_enabled", True) and bmap is not None and bmap.in_woods(x, y))
    tgt_pt: GroundPoint | None = None
    for obj, base_r, is_bal, is_air, is_ground_co in _candidate_observers(world, player_id):
        if not obj.valid or obj.owner_id != player_id:
            continue
        if tgt_in_woods and not is_air and not is_ground_co:
            continue
        dx = x - obj.x
        dy = y - obj.y
        d2 = dx * dx + dy * dy
        if tgt_in_woods and not is_air and d2 > _FOREST_SPOT_RADIUS_SQ:
            continue
        radius = _unit_radius_fast(base_r, is_bal, obj.states, owner_states, precomp)
        if radius <= 0.0 or d2 > radius * radius:
            continue
        if smoke_fn is not None and smoke_fn(obj.x, obj.y, x, y, is_aircraft_observer=is_air):
            continue
        if los_fn is not None:
            if tgt_pt is None:
                tgt_pt = GroundPoint(x, y)
            if not los_fn(obj, tgt_pt):
                continue
        return True
    return False


def smoke_cover_mult(target: Any) -> float:
    """Return open-ground `InSmoke` direct-fire multiplier (`0.20x` standard, `0.05x` Canadian)."""
    if getattr(target, "is_tank", False) or getattr(target, "is_aircraft", False):
        return 1.0
    states = getattr(target, "states", ())
    if "InSmoke" not in states:
        return 1.0
    if getattr(target, "occupied_trench_id", None) is not None or "WalkingThroughCommunicationTrench" in states:
        return 1.0
    if "CANADIAN" in str(getattr(target, "obj_type", "")).upper():
        return SMOKE_COVER_CANADIAN_MULT
    return SMOKE_COVER_MULT


def prone_or_cover_region_mult(target: Any) -> float:
    """Return open-ground `InfantryProne` / `ProneAttack` / `InCoverRegion` cover multiplier (`0.75x`)."""
    if getattr(target, "is_tank", False) or getattr(target, "is_aircraft", False):
        return 1.0
    if getattr(target, "occupied_trench_id", None) is not None:
        return 1.0
    states = getattr(target, "states", ())
    if "WalkingThroughCommunicationTrench" in states:
        return 1.0
    if any(st in states for st in _PRONE_OR_COVER_STATES):
        return PRONE_COVER_MULT
    return 1.0


def african_open_ground_mult(target: Any) -> float:
    """Return open-ground African infantry nationality cover multiplier (`0.90x`)."""
    if "AFRICAN" not in str(getattr(target, "obj_type", "")).upper():
        return 1.0
    if getattr(target, "occupied_trench_id", None) is not None:
        return 1.0
    states = getattr(target, "states", ())
    if any(st in states for st in _AFRICAN_EXCLUDED_STATES):
        return 1.0
    return AFRICAN_OPEN_MULT


def _emit_attacking_signal(world: Any, obj: Any, args: tuple[float, float, int, int]) -> None:
    cb = getattr(world, "on_capture_event", None)
    if cb is None:
        return
    last_state = getattr(obj, "_last_capture_signal_state", "")
    last_t = float(getattr(obj, "_last_capture_signal_t", -1e9))
    if last_state != "Attacking" or (world.now - last_t) >= CAPTURE_SIGNAL_INTERVAL_S:
        obj._last_capture_signal_state = "Attacking"
        obj._last_capture_signal_t = world.now
        progress, max_val, team_id, own_team = args
        cb(obj.id, "Attacking", progress, max_val, team_id, own_team)


def _step_hq_capture(world: Any, hq: Any, infantry: list[Any], dt: float, cap_mult: float) -> None:
    ai_pid = getattr(world, "local_ai_player_id", None)
    is_ai_hq = ai_pid is not None and hq.owner_id == ai_pid
    hq_team = hq.capture_owning_team
    hq_r2 = HQ_TRACKING_DISTANCE * HQ_TRACKING_DISTANCE
    # Stock Faraday_HQ_Trench_Capture_Target_Filter requires BaseInfantry MANNING this HQ trench.
    enemies_manning = [
        c
        for c in infantry
        if c.team_id != hq_team and c.occupied_trench_id == hq.id and (c.x - hq.x) ** 2 + (c.y - hq.y) ** 2 <= hq_r2
    ]
    n_enemies = len(enemies_manning)
    hq_occ = sum(
        1
        for cid in getattr(hq, "occupants", ())
        if cid in world.objects and world.objects[cid].valid and world.objects[cid].team_id == hq_team
    )
    if n_enemies > hq_occ:
        hq.capture_progress = min(
            hq.capture_max, hq.capture_progress + HQ_CAPTURE_RATE * cap_mult * (n_enemies - hq_occ) * dt
        )
        if is_ai_hq and hasattr(world, "metrics"):
            world.metrics["hq_capture_progress"] = max(
                world.metrics.get("hq_capture_progress", 0.0), hq.capture_progress
            )
        captor = enemies_manning[0]
        enemy_team = captor.team_id
        if hq.capture_progress >= hq.capture_max:
            hq.capture_owning_team = enemy_team
            hq.team_id = enemy_team
            hq.owner_id = captor.owner_id
            hq.faction = captor.faction
            hq.capture_progress = 0.0
            hq._last_capture_signal_state = ""
            invalidate_observer_cache(world)
            if is_ai_hq and hasattr(world, "metrics"):
                world.metrics["hq_captured"] = 1
            world.record("hq_captured", hq_id=hq.id, new_team=enemy_team)
            if getattr(world, "on_capture_event", None) is not None:
                world.on_capture_event(hq.id, "Captured", hq.capture_max, hq.capture_max, enemy_team, enemy_team)
        else:
            _emit_attacking_signal(world, hq, (hq.capture_progress, hq.capture_max, enemy_team, hq_team))
    elif n_enemies == 0 and hq.capture_progress > 0.0:
        hq.capture_progress = max(0.0, hq.capture_progress - CAPTURE_DECAY_RATE * dt)
        hq._last_capture_signal_state = ""


def _complete_cp_flip(world: Any, cp: Any, top_team: int, new_owner: tuple[int, str], full_flip: float) -> None:
    old_team = cp.capture_owning_team
    cp.capture_owning_team = top_team
    cp.owner_id, cp.faction = new_owner
    cp.capture_progress = 0.0
    cp._last_capture_signal_state = ""
    world.record("cp_captured", cp_id=cp.id, cp_name=cp.name, old_team=old_team, new_team=top_team)
    ai_pid = getattr(world, "local_ai_player_id", None)
    if (
        ai_pid is not None
        and ai_pid in world.objects
        and top_team == world.objects[ai_pid].team_id
        and hasattr(world, "metrics")
    ):
        world.metrics["ai_cps_captured"] = world.metrics.get("ai_cps_captured", 0) + 1
    if getattr(world, "on_capture_event", None) is not None:
        world.on_capture_event(cp.id, "Captured", full_flip, full_flip, top_team, top_team)


def _step_cp_capture(world: Any, cp: Any, infantry: list[Any], dt: float, cap_mult: float) -> None:
    cap_r = float(getattr(world, "capture_radius", CP_TRACKING_DISTANCE))
    cap_r2 = cap_r * cap_r
    full_flip = cp.capture_max
    team_counts: dict[int, int] = {}
    team_owner: dict[int, tuple[int, str]] = {}
    for comp in infantry:
        if (comp.x - cp.x) ** 2 + (comp.y - cp.y) ** 2 <= cap_r2:
            team_counts[comp.team_id] = team_counts.get(comp.team_id, 0) + 1
            team_owner[comp.team_id] = (comp.owner_id or 0, comp.faction)
    if not team_counts:
        if cp.capture_progress > 0.0:
            cp.capture_progress = max(0.0, cp.capture_progress - CAPTURE_DECAY_RATE * dt)
        cp._last_capture_signal_state = ""
        return
    ranked = sorted(team_counts.items(), key=lambda kv: kv[1], reverse=True)
    top_team, top_cnt = ranked[0]
    second_cnt = ranked[1][1] if len(ranked) > 1 else 0
    if top_cnt <= second_cnt:
        return
    if top_team != cp.capture_owning_team:
        cp.capture_progress += CP_CAPTURE_RATE * cap_mult * (top_cnt - second_cnt) * dt
        if cp.capture_progress >= full_flip:
            _complete_cp_flip(world, cp, top_team, team_owner[top_team], full_flip)
        else:
            _emit_attacking_signal(world, cp, (cp.capture_progress, full_flip, top_team, cp.capture_owning_team))
    elif cp.capture_progress > 0.0:
        cp.capture_progress = max(0.0, cp.capture_progress - CP_CAPTURE_RATE * (top_cnt - second_cnt) * dt)
        cb = getattr(world, "on_capture_event", None)
        if cb is not None and getattr(cp, "_last_capture_signal_state", "") != "Reinforcing":
            cp._last_capture_signal_state = "Reinforcing"
            cp._last_capture_signal_t = world.now
            cb(cp.id, "Reinforcing", cp.capture_progress, full_flip, top_team, cp.capture_owning_team)


def step_xml_capture(world: Any, dt: float, cap_objs: list[Any] | None = None) -> None:
    """Resolve Control Point (2200 u, BaseInfantry) and symmetric dual-HQ (650 u, manning) capture."""
    infantry = [o for o in world.objects.values() if is_base_infantry_company(o)]
    cap_mult = float(getattr(world, "physics_capture_mult", 1.0))
    targets = cap_objs if cap_objs is not None else world.objects.values()
    for obj in targets:
        if not obj.valid:
            continue
        if deployment.is_hq_object(obj):
            _step_hq_capture(world, obj, infantry, dt, cap_mult)
        elif deployment.is_cp_object(obj):
            _step_cp_capture(world, obj, infantry, dt, cap_mult)


def is_in_firing_trench(comp: Any, objects: dict[int, Any]) -> bool:
    """Return True if `comp` occupies a valid non-HQ, non-communication firing trench."""
    tid = getattr(comp, "occupied_trench_id", None)
    if tid is None:
        return False
    tr = objects.get(tid)
    if tr is None or not tr.valid:
        return False
    kind = str(getattr(tr, "obj_type", "")).upper()
    return not getattr(tr, "is_comm_trench", False) and not deployment.is_hq_object(tr) and "COMMUNICATION" not in kind


def _wrap_whippet_trench_filter(world: Any) -> None:
    """Instance-scoped Whippet MG exclusion against trenched infantry (no module-global patching)."""
    raw_cover = getattr(world, "_trench_cover_mult", None)
    if not callable(raw_cover):
        return

    def truth_trench_cover_mult(
        target: Any,
        *,
        is_artillery: bool = False,
        is_mg: bool = False,
        attacker_pos: tuple[float, float] | None = None,
        **kwargs: Any,
    ) -> float:
        if (
            is_mg
            and not is_artillery
            and attacker_pos is not None
            and getattr(world, "enforce_trench_target_filters", True)
            and is_in_firing_trench(target, world.objects)
        ):
            ax, ay = float(attacker_pos[0]), float(attacker_pos[1])
            for obj in world.objects.values():
                if (
                    obj.valid
                    and getattr(obj, "is_tank", False)
                    and is_whippet_tank(getattr(obj, "obj_type", ""))
                    and abs(float(obj.x) - ax) <= _WHIPPET_POS_EPS
                    and abs(float(obj.y) - ay) <= _WHIPPET_POS_EPS
                ):
                    return 0.0
        return float(raw_cover(target, is_artillery=is_artillery, is_mg=is_mg, attacker_pos=attacker_pos, **kwargs))

    world._trench_cover_mult = truth_trench_cover_mult


def _step_pending_balloons(world: Any) -> None:
    pending_balloons: list[dict[str, Any]] = getattr(world, "_pending_balloon_toggles", [])
    if not pending_balloons:
        return
    still: list[dict[str, Any]] = []
    for item in pending_balloons:
        if world.now < item["ready_at"] - 1e-9:
            still.append(item)
            continue
        bal = world.objects.get(item["balloon_id"])
        if bal is None or not bal.valid:
            continue
        if item["deploy"]:
            bal.states.add("IsDeployed")
            change = "Added"
        else:
            bal.states.discard("IsDeployed")
            change = "Removed"
        world.record("balloon_toggled", balloon_id=bal.id, owner_id=bal.owner_id, change=change)
        if getattr(world, "on_state_changed", None) is not None:
            world.on_state_changed(bal.id, "IsDeployed", change)
    world._pending_balloon_toggles = still


def _step_retreating_companies(world: Any) -> None:
    spawn_points = getattr(world, "spawn_points", {})
    retreating_ids: set[int] = getattr(world, "_retreating_ids", set())
    for obj in list(world.objects.values()):
        if not obj.valid or getattr(obj, "classification", "") != "Company":
            retreating_ids.discard(obj.id)
            continue
        if getattr(obj, "is_aircraft", False) or getattr(obj, "is_artillery", False):
            continue
        order = getattr(obj, "order", None)
        if order is not None and getattr(order, "kind", None) == "retreat":
            retreating_ids.add(obj.id)
        elif obj.id not in retreating_ids or order is not None:
            retreating_ids.discard(obj.id)
            continue
        entrances = deployment.owner_entrances(world, obj.owner_id)
        exit_pts = [(e.x, e.y) for e in entrances]
        if not exit_pts:
            sp = spawn_points.get(obj.owner_id)
            if sp is not None:
                exit_pts = [(float(sp[0]), float(sp[1]))]
        if not exit_pts:
            continue
        nearest_xy = min(exit_pts, key=lambda pt: (pt[0] - obj.x) ** 2 + (pt[1] - obj.y) ** 2)
        if order is not None and (
            order.target_x is None
            or order.target_y is None
            or (abs(order.target_x - obj.x) < 1.0 and abs(order.target_y - obj.y) < 1.0)
        ):
            order.target_x, order.target_y = float(nearest_xy[0]), float(nearest_xy[1])
        if any(math.hypot(obj.x - ex, obj.y - ey) <= RETREAT_EXIT_RADIUS for ex, ey in exit_pts):
            retreating_ids.discard(obj.id)
            world.record("company_retreated", company_id=obj.id, owner_id=obj.owner_id)
            world.kill_object(obj.id, count_as_loss=False)
    world._retreating_ids = retreating_ids


def _step_retreats_and_balloons(world: Any, _dt: float) -> None:
    _step_pending_balloons(world)
    _step_retreating_companies(world)


def _bind_call_kwargs(fn: Any, args: tuple[Any, ...], kwargs: dict[str, Any]) -> dict[str, Any]:
    if not args:
        return dict(kwargs)
    try:
        sig = inspect.signature(fn)
        bound = sig.bind(*args, **kwargs)
        params: dict[str, Any] = {}
        for name, val in bound.arguments.items():
            param = sig.parameters.get(name)
            if param is not None and param.kind == inspect.Parameter.VAR_KEYWORD and isinstance(val, dict):
                params.update(val)
            else:
                params[name] = val
        return params
    except (TypeError, ValueError):
        return dict(kwargs)


def _wrap_strikes_and_smoke(world: Any) -> None:
    rolling_smoke_sites: list[tuple[float, float, float]] = []

    if hasattr(world, "schedule_area_strike"):
        raw_schedule = world.schedule_area_strike

        def xml_schedule_area_strike(*args: Any, **kwargs: Any) -> Any:
            params = _bind_call_kwargs(raw_schedule, args, kwargs)
            kind_u = str(params.get("kind", "")).upper()
            if "ROLLING" in kind_u and not params.get("creates_smoke", False):
                params["suppress_s"] = ROLLING_SUPPRESS_S
                res = raw_schedule(**params)
                sx, sy = float(params["x"]), float(params["y"])
                rolling_smoke_sites.append((round(sx, 1), round(sy, 1), round(ROLLING_SMOKE_RADIUS, 1)))
                raw_schedule(
                    owner_id=params["owner_id"],
                    kind=f"{params['kind']}_SMOKE",
                    x=sx,
                    y=sy,
                    delay_s=params.get("delay_s", 3.5),
                    radius=ROLLING_SMOKE_RADIUS,
                    hp_damage=0.0,
                    morale_damage=0.0,
                    damage_type="Damage_Neutral",
                    creates_smoke=True,
                )
                return res
            if "AIR_BURST" in kind_u or "AIRBURST" in kind_u:
                params["suppress_s"] = AIR_BURST_SUPPRESS_S
            elif "SIEGE" in kind_u:
                params["suppress_s"] = 0.0
            elif "HARASSMENT" in kind_u or "STRAFING" in kind_u:
                params["suppress_s"] = 0.0
                params["morale_damage"] = 0.0
            return raw_schedule(**params)

        world.schedule_area_strike = xml_schedule_area_strike

    if hasattr(world, "add_smoke_zone"):
        raw_smoke = world.add_smoke_zone

        def xml_add_smoke_zone(*args: Any, **kwargs: Any) -> Any:
            params = _bind_call_kwargs(raw_smoke, args, kwargs)
            sx = float(params.get("x", 0.0))
            sy = float(params.get("y", 0.0))
            rad = params.get("radius")
            rad_f = float(rad) if rad is not None else -1.0
            site_key = (round(sx, 1), round(sy, 1), round(rad_f, 1))
            if site_key in rolling_smoke_sites:
                rolling_smoke_sites.remove(site_key)
                params["duration_s"] = ROLLING_SMOKE_DURATION_S
            elif rad_f == ROLLING_SMOKE_RADIUS and params.get("duration_s") is None:
                params["duration_s"] = ROLLING_SMOKE_DURATION_S
            return raw_smoke(**params)

        world.add_smoke_zone = xml_add_smoke_zone


def _wrap_world_vision(world: Any) -> None:
    if not hasattr(world, "can_see_position"):
        return

    def xml_can_see_position(player_id: int, x: float, y: float) -> bool:
        if getattr(world, "custom_visibility", None) is not None:
            res = bool(world.custom_visibility(player_id, x, y))
            world.record("can_see_position", player_id=player_id, x=round(x, 2), y=round(y, 2), result=res)
            return res
        if getattr(world, "always_visible", False):
            world.record("can_see_position", player_id=player_id, x=round(x, 2), y=round(y, 2), result=True)
            return True
        res = player_can_see_point(world, player_id, x, y)
        world.record("can_see_position", player_id=player_id, x=round(x, 2), y=round(y, 2), result=res)
        return res

    world.can_see_position = xml_can_see_position


def _trace_event_kind(ev: Any) -> str:
    if hasattr(ev, "kind"):
        return str(ev.kind)
    if isinstance(ev, tuple) and ev:
        return str(ev[0])
    return ""


def _wrap_world_capture(world: Any) -> None:
    base_step = world._step_combat_and_capture
    cap_cache: list[Any] = [-1, []]

    def truth_step_combat_and_capture(dt: float) -> None:
        n_objs = len(world.objects)
        if cap_cache[0] != n_objs:
            cap_cache[0] = n_objs
            cap_cache[1] = [
                o for o in world.objects.values() if deployment.is_cp_object(o) or deployment.is_hq_object(o)
            ]
        cap_objs = [o for o in cap_cache[1] if o.valid]
        snap = {
            o.id: (
                o.capture_progress,
                o.capture_owning_team,
                o.team_id,
                o.owner_id,
                o.faction,
                getattr(o, "_last_capture_signal_state", ""),
                getattr(o, "_last_capture_signal_t", -1e9),
            )
            for o in cap_objs
        }
        m_snap = (
            world.metrics.get("hq_captured", 0),
            world.metrics.get("hq_capture_progress", 0.0),
            world.metrics.get("ai_cps_captured", 0),
        )
        trace_len = len(world.trace)
        saved_cap_cb = world.on_capture_event
        world.on_capture_event = None
        orig_smoke_zones = getattr(world, "_smoke_zones", None)
        gate_list: firing_arcs.TruthCombatGateList | None = None
        if getattr(world, "game_phase", "") == "GAME_PHASE_TACTICAL_BATTLE":
            trench_idx, open_pos = firing_arcs.build_occupied_trench_index(world)
            world._arc_trench_index = trench_idx
            world._arc_open_positions = open_pos
            if (
                isinstance(orig_smoke_zones, list)
                and not orig_smoke_zones
                and (trench_idx or getattr(world, "_terrain_bmap", None) is not None)
            ):
                gate_list = firing_arcs.TruthCombatGateList()
                world._smoke_zones = gate_list
        try:
            base_step(dt)
        finally:
            world.on_capture_event = saved_cap_cb
            if orig_smoke_zones is not None:
                if gate_list:
                    orig_smoke_zones.extend(gate_list)
                world._smoke_zones = orig_smoke_zones
        firing_arcs.record_trench_fire_events(world)
        for o in cap_objs:
            if o.id in snap:
                (
                    o.capture_progress,
                    o.capture_owning_team,
                    o.team_id,
                    o.owner_id,
                    o.faction,
                    o._last_capture_signal_state,
                    o._last_capture_signal_t,
                ) = snap[o.id]
        world.metrics["hq_captured"], world.metrics["hq_capture_progress"], world.metrics["ai_cps_captured"] = m_snap
        if len(world.trace) > trace_len:
            world.trace[trace_len:] = [
                ev for ev in world.trace[trace_len:] if _trace_event_kind(ev) not in _CAPTURE_TRACE_KINDS
            ]
        step_xml_capture(world, dt, cap_objs=cap_objs)

    world._step_combat_and_capture = truth_step_combat_and_capture


def _sync_initial_world_objects(world: Any, *, real_only_states: bool) -> None:
    for obj in world.objects.values():
        if not getattr(obj, "valid", False):
            continue
        states = getattr(obj, "states", None)
        if isinstance(states, set):
            if "HQ" in states:
                states.update(("HeadQuarters", "ScoreTrackCapturePointHQ", "AR_TYPE_TRENCH_HQ"))
            if "CapturePoint" in states:
                states.add("ScoreTrackCapturePoint")
        if getattr(obj, "is_balloon", False):
            xml_hp = xml_structure_max_health(obj.obj_type)
            if xml_hp is not None and abs(float(obj.max_health) - xml_hp) > _EPS:
                ratio = float(obj.health) / max(1.0, float(obj.max_health))
                obj.max_health = xml_hp
                obj.health = xml_hp * ratio
    if real_only_states:
        deployment.apply_real_only_object_states(world)


def install_world_truth(world: Any, *, real_only_states: bool = False) -> None:
    """Install XML-verified capture, vision, strike, balloon, retreat, and Whippet fixes onto `world`."""
    if getattr(world, "_sim_truth_installed", False):
        if real_only_states:
            deployment.apply_real_only_object_states(world)
        return
    if not (hasattr(world, "step_physics") and hasattr(world, "metrics")):
        return
    world._sim_truth_installed = True
    world._pending_balloon_toggles = []
    world._balloon_cooldowns = {}
    world._retreating_ids = set()
    _sync_initial_world_objects(world, real_only_states=real_only_states)
    _wrap_whippet_trench_filter(world)
    _wrap_strikes_and_smoke(world)
    _wrap_world_vision(world)
    firing_arcs.install_directional_combat_arcs(world)
    _wrap_world_capture(world)
    if hasattr(world, "add_physics_hook"):
        world.add_physics_hook(_step_retreats_and_balloons)


def _handle_balloon_toggle(host: Any, world: Any, src_obj: Any, item_s: str) -> bool:
    cds: dict[int, float] = getattr(world, "_balloon_cooldowns", {})
    if cds.get(src_obj.id, -1e9) > world.now + 1e-9:
        return False
    deploying = "IsDeployed" not in src_obj.states
    delay = BALLOON_DEPLOY_DELAY_S if deploying else BALLOON_RETRACT_DELAY_S
    cds[src_obj.id] = world.now + BALLOON_TOGGLE_COOLDOWN_S
    world._balloon_cooldowns = cds
    pending: list[dict[str, Any]] = getattr(world, "_pending_balloon_toggles", [])
    pending = [p for p in pending if p["balloon_id"] != src_obj.id]
    pending.append({"balloon_id": src_obj.id, "deploy": deploying, "ready_at": world.now + delay})
    world._pending_balloon_toggles = pending
    world.record("use_ability", source_id=src_obj.id, item=item_s, deploy=deploying, delay_s=delay)
    if (src_obj.id, "ObjectItemAbilityActivated") in getattr(world, "object_signals", ()):
        host.emit_object_signal(src_obj.id, "ObjectItemAbilityActivated", {"AbilityName": item_s})
    return True


def _tbl_get(tbl: Any, key: str) -> Any:
    if isinstance(tbl, dict):
        return tbl.get(key)
    try:
        return tbl[key]
    except KeyError:
        return None


def _make_artillery_wrappers(host: Any, pgsrv: Any) -> dict[str, Any]:
    updates: dict[str, Any] = {}
    raw_can = _tbl_get(pgsrv, "Can_Ability_Target_Position")
    if callable(raw_can):

        def xml_can_ability_target(art_ref: Any, ability_name: str, x: float, y: float) -> bool:
            if not raw_can(art_ref, ability_name, x, y):
                return False
            art = host.obj(art_ref)
            return not (art is not None and not is_in_artillery_arc(art, float(x), float(y), str(ability_name)))

        updates["Can_Ability_Target_Position"] = xml_can_ability_target

    raw_use = _tbl_get(pgsrv, "Use_Ability_Item_With_Target_Position")
    if callable(raw_use):

        def xml_use_ability_pos(src: Any, item: Any, x: float, y: float, facing: Any = None) -> bool:
            art = host.obj(src)
            if art is not None and not is_in_artillery_arc(art, float(x), float(y), str(item)):
                return False
            return bool(raw_use(src, item, x, y, facing))

        updates["Use_Ability_Item_With_Target_Position"] = xml_use_ability_pos

    return updates


def _make_air_balloon_retreat_wrappers(host: Any, world: Any, pgsrv: Any) -> dict[str, Any]:
    updates: dict[str, Any] = {}
    raw_no_tgt = _tbl_get(pgsrv, "Use_Ability_Item_With_No_Target")
    if callable(raw_no_tgt):

        def xml_use_ability_no_target(src: Any, item: Any) -> bool:
            src_obj = host.obj(src)
            item_s = str(item)
            if (
                src_obj is not None
                and src_obj.valid
                and getattr(src_obj, "is_balloon", False)
                and "BALLOON" in item_s.upper()
            ):
                return _handle_balloon_toggle(host, world, src_obj, item_s)
            return bool(raw_no_tgt(src, item))

        updates["Use_Ability_Item_With_No_Target"] = xml_use_ability_no_target

    raw_create_reinf = _tbl_get(pgsrv, "Create_Reinforcement")
    raw_retreat = _tbl_get(pgsrv, "Retreat_Company")
    updates.update(deployment.make_reinforcement_wrappers(host, world, raw_create_reinf, raw_retreat))
    return updates


def _apply_pgserver_truth(host: Any, pgsrv: Any) -> None:
    world = host.world
    updates = {
        **_make_artillery_wrappers(host, pgsrv),
        **_make_air_balloon_retreat_wrappers(host, world, pgsrv),
    }
    if not updates:
        return
    wrap_py_fn = getattr(host, "_wrap_py_fn", None)
    wrap_api = getattr(host, "_wrap_api_table", None)
    ref_to_id = getattr(host, "_ref_to_id", None)
    if callable(wrap_py_fn):
        updates = {key: wrap_py_fn(fn) for key, fn in updates.items()}
    elif callable(wrap_api) and ref_to_id is not None:
        wrap_api(updates, ref_to_id)
    seen_ids: set[int] = set()
    for tbl in (pgsrv, getattr(host, "_public_libs", {}).get("Libs.PGServer")):
        if tbl is None or id(tbl) in seen_ids:
            continue
        seen_ids.add(id(tbl))
        for key, fn in updates.items():
            tbl[key] = fn
    use_pos = _tbl_get(pgsrv, "Use_Ability_Item_With_Target_Position")
    if hasattr(host, "_use_ability_pos_fn") and use_pos is not None:
        host._use_ability_pos_fn = use_pos


def _apply_pggame_truth(host: Any, pggame: Any) -> None:
    world = host.world

    def passable_point(_player_ref: Any, move_class: str, x: float, y: float) -> tuple[bool, float, float]:
        return deployment.nearest_passable_point(world, str(move_class), float(x), float(y))

    wrap_py_fn = getattr(host, "_wrap_py_fn", None)
    wrapped = wrap_py_fn(passable_point) if callable(wrap_py_fn) else passable_point
    seen_ids: set[int] = set()
    for tbl in (pggame, getattr(host, "_public_libs", {}).get("Libs.PGGame")):
        if tbl is None or id(tbl) in seen_ids:
            continue
        seen_ids.add(id(tbl))
        tbl["Get_Nearest_Passable_Point"] = wrapped


def _install_non_caching_user_require(host: Any) -> None:
    """Match build-17044257 Sandbox:restricted_require: re-run user modules on every require()."""
    raw_require = getattr(host, "_user_require", None)
    user_cache = getattr(host, "_user_cache", None)
    if not callable(raw_require) or not isinstance(user_cache, dict):
        return

    def non_caching_require(mod_name: str) -> Any:
        name = str(mod_name)
        user_cache.pop(name, None)
        return raw_require(name)

    host._user_require = non_caching_require
    user_env = getattr(host, "_user_env", None)
    if user_env is not None:
        wrap_py_fn = getattr(host, "_wrap_py_fn", None)
        user_env["require"] = wrap_py_fn(non_caching_require) if callable(wrap_py_fn) else non_caching_require


def wrap_host_truth(host: Any) -> None:
    """Wrap `SimulationHost` for non-caching require, artillery arcs, Air Superiority 90s, balloons, and retreat."""
    if getattr(host, "_sim_truth_host_wrapped", False):
        return
    host._sim_truth_host_wrapped = True
    _install_non_caching_user_require(host)
    pglua_cache = getattr(host, "_pglua_cache", None)
    if isinstance(pglua_cache, dict) and "Libs.PGGame" in pglua_cache:
        _apply_pggame_truth(host, pglua_cache["Libs.PGGame"])
    else:
        raw_game_builder = getattr(host, "_build_pggame_lib", None)
        if callable(raw_game_builder):

            def wrapped_game_builder() -> Any:
                lib = raw_game_builder()
                if isinstance(lib, dict):
                    _apply_pggame_truth(host, lib)
                return lib

            host._build_pggame_lib = wrapped_game_builder
    if isinstance(pglua_cache, dict) and "Libs.PGServer" in pglua_cache:
        _apply_pgserver_truth(host, pglua_cache["Libs.PGServer"])
        return
    raw_builder = getattr(host, "_build_pgserver_lib", None)
    if callable(raw_builder):

        def wrapped_builder() -> Any:
            lib = raw_builder()
            if isinstance(lib, dict):
                _apply_pgserver_truth(host, lib)
            return lib

        host._build_pgserver_lib = wrapped_builder
