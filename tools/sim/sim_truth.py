"""XML-verified tactical combat, vision, capture, artillery-arc, balloon, and retreat truth rules.

Centralizes stock tactical combat modifiers, structure prices/capacities/health, vision radii,
artillery firing arcs, and clean runtime wrappers (`install_world_truth`, `wrap_host_truth`) for
`BattlefieldWorld` and `SimulationHost` without editing the read-only base `sim` package.
"""

from __future__ import annotations

import importlib
import math
from typing import Any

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
CP_TRACKING_DISTANCE = 2200.0
HQ_TRACKING_DISTANCE = 650.0
CP_CAPTURE_RATE = 3.0
HQ_CAPTURE_RATE = 4.5
CAPTURE_DECAY_RATE = 2.0
CAPTURE_SIGNAL_INTERVAL_S = 5.0
RETREAT_EXIT_RADIUS = 120.0

# Stock Rolling Barrage smoke, barrage suppression durations, and Air Superiority fuel
ROLLING_SMOKE_DURATION_S = 15.0
ROLLING_SMOKE_RADIUS = 600.0
ROLLING_SUPPRESS_S = 6.0
AIR_BURST_SUPPRESS_S = 6.0
AIR_SUPERIORITY_FUEL_S = 90.0
AIR_ENGINE_UPGRADE_BONUS_S = 20.0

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
_GARRISON_TRENCH_TOKENS = ("FIRING_TRENCH", "TRENCH_TRIANGLE_TEST", "TRENCH_HQ", "COMMAND_TRENCH")
_PRONE_OR_COVER_STATES = ("InfantryProne", "ProneAttack", "InCoverRegion")
_AFRICAN_EXCLUDED_STATES = (
    "InTrench",
    "ManningTrench",
    "WalkingThroughCommunicationTrench",
    "InfantryProne",
    "ProneAttack",
)
_WIRE_HP_TOKENS = ("BARBWIRE", "RAZORWIRE", "BARB_WIRE", "RAZOR_WIRE")
_HEAVY_STRUCTURE_TOKENS = ("TURRET_FORT_", "RESERVE_BUNKER", "TRENCH_HQ", "COMMAND_TRENCH")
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
_CAPTURE_TRACE_KINDS = frozenset({"cp_captured", "hq_captured"})


class _GroundPoint:
    """Lightweight reusable point object for terrain LOS queries without per-call class allocation."""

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
    elif any(tok in kind for tok in _GARRISON_TRENCH_TOKENS) or kind == "HQ":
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


def is_light_artillery(obj_type: str) -> bool:
    """Return True for light field artillery batteries (1300-17500 u range)."""
    kind = str(obj_type).upper()
    return any(tok in kind for tok in ("LIGHT", "FRENCH_75", "FIELD_GUN"))


def is_siege_artillery(obj_type: str) -> bool:
    """Return True for off-map siege artillery (0-30000 u, 360 deg)."""
    kind = str(obj_type).upper()
    return "SIEGE" in kind or "SPAWN_OBJECT" in kind


def artillery_range_bounds(obj_type: str) -> tuple[float, float, float]:
    """Return `(min_range_u, max_range_u, half_arc_deg)` for stock artillery classes."""
    if is_siege_artillery(obj_type):
        return (0.0, SIEGE_ARTY_MAX_RANGE, FULL_CIRCLE_HALF_ARC_DEG)
    if is_light_artillery(obj_type):
        return (LIGHT_ARTY_MIN_RANGE, LIGHT_ARTY_MAX_RANGE, FIELD_ARTY_HALF_ARC_DEG)
    return (HEAVY_ARTY_MIN_RANGE, HEAVY_ARTY_MAX_RANGE, FIELD_ARTY_HALF_ARC_DEG)


def is_in_artillery_arc(gun: Any, target_x: float, target_y: float, ability_name: str = "") -> bool:
    """Enforce stock 140 deg (`+/-70 deg`) firing arc for field artillery abilities."""
    ab_u = str(ability_name).upper()
    if "SIEGE" in ab_u or "UNDERMINE" in ab_u or is_siege_artillery(getattr(gun, "obj_type", "")):
        return True
    dx = float(target_x) - float(gun.x)
    dy = float(target_y) - float(gun.y)
    if dx * dx + dy * dy <= 1.0:
        return True
    facing = getattr(gun, "facing", None)
    if facing is None:
        return True
    centre = float(facing) % 360.0
    if not getattr(gun, "facing_explicit", True) and centre == 0.0:
        centre = _SOUTH_FACING_DEG if float(gun.y) > 0.0 else _NORTH_FACING_DEG
    bearing = math.degrees(math.atan2(dy, dx)) % 360.0
    delta = abs(((bearing - centre + FULL_CIRCLE_HALF_ARC_DEG) % 360.0) - FULL_CIRCLE_HALF_ARC_DEG)
    return delta <= FIELD_ARTY_HALF_ARC_DEG + 1e-6


def xml_balloon_vision_radius(
    owner_states: Any,
    obj_states: Any = (),
    *,
    base_override: float | None = None,
) -> float:
    """Return stock Observation Balloon RevealRadius across weather and ObservationTraining."""
    ost = owner_states or ()
    wst = set(ost) | set(obj_states or ())
    has_tech = "TECH_AIRSUP_ObservationTraining" in ost
    is_blizzard = "BlizzardFOWRevealRangeDecrease" in wst or "ReducedVision_Blizzard" in wst
    is_fog = "TacticalFOWRevealRangeDecrease" in wst or "ReducedVision_Fog" in wst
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


def _base_company_vision_radius(obj: Any, kind: str) -> float:
    if getattr(obj, "is_artillery", False):
        return REVEAL_ARTILLERY
    if getattr(obj, "is_tank", False):
        return REVEAL_TANK
    if any(tok in kind for tok in _ASSAULT_TOKENS):
        return REVEAL_ASSAULT_INFANTRY
    if "GERMAN_ELITE" in kind:
        return REVEAL_GERMAN_ELITE
    return REVEAL_RIFLE_INFANTRY


def xml_unit_vision_radius(
    obj: Any,
    owner_states: Any = (),
    *,
    balloon_base_override: float | None = None,
) -> float:
    """Return stock `RevealRadius` per object type, weather, tech, and gas state."""
    kind = str(getattr(obj, "obj_type", "")).upper()
    states = getattr(obj, "states", ())
    is_bal = bool(getattr(obj, "is_balloon", False) or ("BALLOON" in kind and not getattr(obj, "is_aircraft", False)))
    radius = 0.0
    if getattr(obj, "is_aircraft", False):
        radius = REVEAL_RECON_AIRCRAFT if is_recon_aircraft(kind) else REVEAL_COMBAT_AIRCRAFT
    elif is_bal:
        if "IsDeployed" in states:
            radius = xml_balloon_vision_radius(owner_states, states, base_override=balloon_base_override)
    elif getattr(obj, "classification", "") == "Company":
        radius = _base_company_vision_radius(obj, kind)
    elif "HQ" in states:
        radius = REVEAL_HQ
    elif (
        getattr(obj, "is_turret", False)
        or getattr(obj, "is_mortar_spur", False)
        or "SPUR_" in kind
        or "TURRET_" in kind
    ):
        radius = REVEAL_SPUR
    if radius <= 0.0:
        return 0.0
    if "InGasAttack" in states or "SpurGasAttack" in states:
        radius *= GAS_VISION_MULT
    if not is_bal and owner_states:
        if "BlizzardFOWRevealRangeDecrease" in owner_states:
            radius *= BLIZZARD_VISION_MULT
        if "TacticalFOWRevealRangeDecrease" in owner_states:
            radius *= FOG_VISION_MULT
    return radius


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
    hq_r2 = HQ_TRACKING_DISTANCE * HQ_TRACKING_DISTANCE
    enemies_manning = [
        c
        for c in infantry
        if c.team_id != hq.team_id
        and (
            c.occupied_trench_id == hq.id
            or ("ManningTrench" in c.states and (c.x - hq.x) ** 2 + (c.y - hq.y) ** 2 <= hq_r2)
        )
    ]
    n_enemies = len(enemies_manning)
    hq_occ = world.get_trench_occupation(hq.id, hq.owner_id or -1) if hasattr(world, "get_trench_occupation") else 0
    if n_enemies > hq_occ:
        hq.capture_progress = min(
            hq.capture_max, hq.capture_progress + HQ_CAPTURE_RATE * cap_mult * (n_enemies - hq_occ) * dt
        )
        if is_ai_hq and hasattr(world, "metrics"):
            world.metrics["hq_capture_progress"] = max(
                world.metrics.get("hq_capture_progress", 0.0), hq.capture_progress
            )
        enemy_team = enemies_manning[0].team_id
        if hq.capture_progress >= hq.capture_max and hq.capture_owning_team != enemy_team:
            hq.capture_owning_team = enemy_team
            if is_ai_hq and hasattr(world, "metrics"):
                world.metrics["hq_captured"] = 1
            world.record("hq_captured", hq_id=hq.id, new_team=enemy_team)
            if getattr(world, "on_capture_event", None) is not None:
                world.on_capture_event(hq.id, "Captured", hq.capture_max, hq.capture_max, enemy_team, enemy_team)
        else:
            _emit_attacking_signal(world, hq, (hq.capture_progress, hq.capture_max, enemy_team, hq.team_id))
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
    full_flip = cp.capture_max * 2.0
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


def step_xml_capture(world: Any, dt: float) -> None:
    """Resolve Control Point (2200 u, BaseInfantry) and symmetric dual-HQ (650 u, manning) capture."""
    infantry = [o for o in world.objects.values() if is_base_infantry_company(o)]
    cap_mult = float(getattr(world, "physics_capture_mult", 1.0))
    for obj in world.objects.values():
        if not obj.valid:
            continue
        if "HQ" in obj.states:
            _step_hq_capture(world, obj, infantry, dt, cap_mult)
        elif "CapturePoint" in obj.states:
            _step_cp_capture(world, obj, infantry, dt, cap_mult)


def _patch_whippet_trench_filter() -> None:
    """Enforce stock Whippet MG exclusion against trenched infantry on `sim.attack.world`."""
    try:
        attack_world_mod = importlib.import_module("sim.attack.world")
    except ModuleNotFoundError:
        return
    orig = getattr(attack_world_mod, "tank_direct_fire_dps", None)
    if not callable(orig) or getattr(orig, "_sim_truth_whippet", False):
        return

    def patched_tank_direct_fire_dps(src: Any, *args: Any, **kwargs: Any) -> tuple[float, str]:
        if (
            kwargs.get("enforce_trench_filters", True)
            and kwargs.get("target_in_firing_trench", False)
            and is_whippet_tank(getattr(src, "obj_type", ""))
        ):
            return (0.0, "Damage_MachineGun")
        return orig(src, *args, **kwargs)

    patched_tank_direct_fire_dps._sim_truth_whippet = True
    attack_world_mod.tank_direct_fire_dps = patched_tank_direct_fire_dps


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
    for obj in list(world.objects.values()):
        if not obj.valid or getattr(obj, "classification", "") != "Company":
            continue
        if getattr(obj, "is_aircraft", False) or getattr(obj, "is_artillery", False):
            continue
        order = getattr(obj, "order", None)
        if order is None or getattr(order, "kind", None) != "retreat":
            continue
        exit_xy = spawn_points.get(obj.owner_id)
        if exit_xy is None:
            continue
        if (
            order.target_x is None
            or order.target_y is None
            or (abs(order.target_x - obj.x) < 1.0 and abs(order.target_y - obj.y) < 1.0)
        ):
            order.target_x, order.target_y = float(exit_xy[0]), float(exit_xy[1])
        if math.hypot(obj.x - exit_xy[0], obj.y - exit_xy[1]) <= RETREAT_EXIT_RADIUS:
            world.record("company_retreated", company_id=obj.id, owner_id=obj.owner_id)
            world.kill_object(obj.id, count_as_loss=False)


def _step_retreats_and_balloons(world: Any, _dt: float) -> None:
    _step_pending_balloons(world)
    _step_retreating_companies(world)


def _wrap_strikes_and_smoke(world: Any) -> None:
    if hasattr(world, "schedule_area_strike"):
        raw_schedule = world.schedule_area_strike

        def xml_schedule_area_strike(*args: Any, **kwargs: Any) -> Any:
            kind_u = str(kwargs.get("kind", "")).upper()
            if "ROLLING" in kind_u and not kwargs.get("creates_smoke", False):
                kwargs["suppress_s"] = ROLLING_SUPPRESS_S
                res = raw_schedule(*args, **kwargs)
                raw_schedule(
                    owner_id=kwargs["owner_id"],
                    kind=f"{kwargs['kind']}_SMOKE",
                    x=kwargs["x"],
                    y=kwargs["y"],
                    delay_s=kwargs.get("delay_s", 3.5),
                    radius=ROLLING_SMOKE_RADIUS,
                    hp_damage=0.0,
                    morale_damage=0.0,
                    damage_type="Damage_Neutral",
                    creates_smoke=True,
                )
                return res
            if "AIR_BURST" in kind_u or "AIRBURST" in kind_u:
                kwargs["suppress_s"] = AIR_BURST_SUPPRESS_S
            elif "SIEGE" in kind_u:
                kwargs["suppress_s"] = 0.0
            elif "HARASSMENT" in kind_u or "STRAFING" in kind_u:
                kwargs["suppress_s"] = 0.0
                kwargs["morale_damage"] = 0.0
            return raw_schedule(*args, **kwargs)

        world.schedule_area_strike = xml_schedule_area_strike

    if hasattr(world, "add_smoke_zone"):
        raw_smoke = world.add_smoke_zone

        def xml_add_smoke_zone(*args: Any, **kwargs: Any) -> Any:
            if kwargs.get("radius") == ROLLING_SMOKE_RADIUS and kwargs.get("duration_s") is None:
                kwargs["duration_s"] = ROLLING_SMOKE_DURATION_S
            return raw_smoke(*args, **kwargs)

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
        player_obj = world.objects.get(player_id)
        p_states = player_obj.states if player_obj is not None else ()
        bal_override = float(getattr(world, "balloon_vision_radius", REVEAL_BALLOON_CLEAR))
        terrain_los = getattr(world, "_terrain_los_fn", None)
        tgt_pt = _GroundPoint(x, y)
        res = False
        for obj in world.objects.values():
            if not obj.valid or obj.owner_id != player_id or obj.classification == "Player":
                continue
            radius = xml_unit_vision_radius(obj, p_states, balloon_base_override=bal_override)
            if radius <= 0.0 or (obj.x - x) ** 2 + (obj.y - y) ** 2 > radius * radius:
                continue
            if getattr(world, "_smoke_zones", None) and world.is_los_blocked_by_smoke(
                obj.x, obj.y, x, y, is_aircraft_observer=bool(getattr(obj, "is_aircraft", False))
            ):
                continue
            if callable(terrain_los) and not terrain_los(obj, tgt_pt):
                continue
            res = True
            break
        world.record("can_see_position", player_id=player_id, x=round(x, 2), y=round(y, 2), result=res)
        return res

    world.can_see_position = xml_can_see_position


def _wrap_world_capture(world: Any) -> None:
    base_step = world._step_combat_and_capture

    def truth_step_combat_and_capture(dt: float) -> None:
        cap_objs = [o for o in world.objects.values() if o.valid and ("CapturePoint" in o.states or "HQ" in o.states)]
        snap = {
            o.id: (
                o.capture_progress,
                o.capture_owning_team,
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
        try:
            base_step(dt)
        finally:
            world.on_capture_event = saved_cap_cb
        for o in cap_objs:
            if o.id in snap:
                (
                    o.capture_progress,
                    o.capture_owning_team,
                    o.owner_id,
                    o.faction,
                    o._last_capture_signal_state,
                    o._last_capture_signal_t,
                ) = snap[o.id]
        world.metrics["hq_captured"], world.metrics["hq_capture_progress"], world.metrics["ai_cps_captured"] = m_snap
        if len(world.trace) > trace_len:
            world.trace[trace_len:] = [ev for ev in world.trace[trace_len:] if ev.kind not in _CAPTURE_TRACE_KINDS]
        step_xml_capture(world, dt)

    world._step_combat_and_capture = truth_step_combat_and_capture


def install_world_truth(world: Any) -> None:
    """Install XML-verified capture, vision, strike, balloon, retreat, and Whippet fixes onto `world`."""
    if getattr(world, "_sim_truth_installed", False):
        return
    world._sim_truth_installed = True
    world._pending_balloon_toggles = []
    world._balloon_cooldowns = {}
    _patch_whippet_trench_filter()
    if not (hasattr(world, "step_physics") and hasattr(world, "metrics")):
        return
    for obj in world.objects.values():
        if getattr(obj, "valid", False) and getattr(obj, "is_balloon", False):
            xml_hp = xml_structure_max_health(obj.obj_type)
            if xml_hp is not None and abs(float(obj.max_health) - xml_hp) > _EPS:
                ratio = float(obj.health) / max(1.0, float(obj.max_health))
                obj.max_health = xml_hp
                obj.health = xml_hp * ratio
    _wrap_strikes_and_smoke(world)
    _wrap_world_vision(world)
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


def _make_artillery_wrappers(host: Any, pgsrv: dict[str, Any]) -> dict[str, Any]:
    raw_can = pgsrv["Can_Ability_Target_Position"]
    raw_use = pgsrv["Use_Ability_Item_With_Target_Position"]

    def xml_can_ability_target(art_ref: Any, ability_name: str, x: float, y: float) -> bool:
        if not raw_can(art_ref, ability_name, x, y):
            return False
        art = host.obj(art_ref)
        return not (art is not None and not is_in_artillery_arc(art, float(x), float(y), str(ability_name)))

    def xml_use_ability_pos(src: Any, item: Any, x: float, y: float, facing: Any = None) -> bool:
        art = host.obj(src)
        if art is not None and not is_in_artillery_arc(art, float(x), float(y), str(item)):
            return False
        return bool(raw_use(src, item, x, y, facing))

    return {
        "Can_Ability_Target_Position": xml_can_ability_target,
        "Use_Ability_Item_With_Target_Position": xml_use_ability_pos,
    }


def _make_air_balloon_retreat_wrappers(host: Any, world: Any, pgsrv: dict[str, Any]) -> dict[str, Any]:
    raw_no_tgt = pgsrv["Use_Ability_Item_With_No_Target"]
    raw_create_reinf = pgsrv["Create_Reinforcement"]
    raw_retreat = pgsrv["Retreat_Company"]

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

    def xml_create_reinforcement(*args: Any, **kwargs: Any) -> Any:
        ref = raw_create_reinf(*args, **kwargs)
        player_ref = args[0] if args else kwargs.get("player_ref")
        obj_type = args[1] if len(args) > 1 else kwargs.get("obj_type", "")
        if ref is not None and "AIR_SUPERIORITY" in str(obj_type).upper():
            comp = host.obj(ref)
            owner = host.obj(player_ref)
            if comp is not None and owner is not None:
                bonus = AIR_ENGINE_UPGRADE_BONUS_S if "TECH_AIRSUP_EngineUpgrades" in owner.states else 0.0
                comp.despawn_at = world.now + AIR_SUPERIORITY_FUEL_S + bonus
        return ref

    def xml_retreat_company(comp_ref: Any) -> None:
        raw_retreat(comp_ref)
        comp = host.obj(comp_ref)
        if comp is not None and comp.valid and comp.order is not None:
            exit_xy = getattr(world, "spawn_points", {}).get(comp.owner_id)
            if exit_xy is not None:
                comp.order.target_x = float(exit_xy[0])
                comp.order.target_y = float(exit_xy[1])

    return {
        "Use_Ability_Item_With_No_Target": xml_use_ability_no_target,
        "Create_Reinforcement": xml_create_reinforcement,
        "Retreat_Company": xml_retreat_company,
    }


def wrap_host_truth(host: Any) -> None:
    """Wrap `SimulationHost` PGServer APIs for artillery arcs, Air Superiority 90s, balloon delays, and retreat."""
    if getattr(host, "_sim_truth_host_wrapped", False):
        return
    pglua_cache = getattr(host, "_pglua_cache", None)
    if not isinstance(pglua_cache, dict) or "Libs.PGServer" not in pglua_cache:
        return
    host._sim_truth_host_wrapped = True
    world = host.world
    pgsrv = pglua_cache["Libs.PGServer"]
    updates = {
        **_make_artillery_wrappers(host, pgsrv),
        **_make_air_balloon_retreat_wrappers(host, world, pgsrv),
    }
    wrap_api = getattr(host, "_wrap_api_table", None)
    ref_to_id = getattr(host, "_ref_to_id", None)
    for tbl in (pgsrv, getattr(host, "_public_libs", {}).get("Libs.PGServer")):
        if tbl is None:
            continue
        for key, fn in updates.items():
            tbl[key] = fn
        if callable(wrap_api) and ref_to_id is not None:
            wrap_api(tbl, ref_to_id)
    if hasattr(host, "_use_ability_pos_fn"):
        host._use_ability_pos_fn = pgsrv["Use_Ability_Item_With_Target_Position"]
