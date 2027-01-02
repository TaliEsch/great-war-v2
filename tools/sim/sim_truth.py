"""XML-verified tactical combat and structure truth helpers for the battlefield simulator.

Centralizes stock tactical combat modifiers and structure health rules so `weapons.py`,
`tech_levels.py`, and subsequent truth layers share one source of truth without duplicating
constants.
"""

from __future__ import annotations

from typing import Any

# Stock open-ground direct-fire / indirect-fire cover multipliers
PRONE_COVER_MULT = 0.75
AFRICAN_OPEN_MULT = 0.90
SMOKE_COVER_MULT = 0.20
SMOKE_COVER_CANADIAN_MULT = 0.05

# Stock structure MaxHealth constants
WIRE_MAX_HEALTH = 5.0
BALLOON_HP_ALLIES = 300.0
BALLOON_HP_GERMAN = 330.0
FORT_OR_BUNKER_MAX_HEALTH = 2000.0
CONCRETE_TURRET_MAX_HEALTH = 600.0
GERMAN_CONCRETE_MORTAR_MAX_HEALTH = 300.0
SPUR_STANDARD_MAX_HEALTH = 300.0
COMM_TRENCH_MAX_HEALTH = 600.0
FIRING_TRENCH_MAX_HEALTH = 800.0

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
