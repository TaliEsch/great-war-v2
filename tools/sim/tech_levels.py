"""Canonical research-based battle tech setups (EARLY, MIDDLE, LATE, UNEVEN) from real game XML.

All unlock identifiers match `Faction1_Structure_Voters.xml`, `Research_Effect_Generators.xml`,
and `sim/core/xml_data.py`. Nothing is invented.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any

if __package__:
    from . import deployment, sim_truth
else:
    import deployment
    import sim_truth

# Firing trench levels:
# L1: FIRING_TRENCH_BASIC (no tech, price 2, HP 800, 0.2s pre-battle, cover 0.60x, +0u range)
# L2: TRENCH_TRIANGLE_TEST (TECH_TWAR_TrenchEngineer_1, price 20, HP 800, 0.2s, cover 0.40x, +200u)
# L3: FIRING_TRENCH_ADVANCED (TECH_TWAR_TrenchEngineer_2, price 30, HP 800, 0.2s, cover 0.20x, +300u)
# Note: Only concrete/fort turrets carry SuppressionImmune, not L2/L3 firing trenches.
TRENCH_TECH_L2 = "TECH_TWAR_TrenchEngineer_1"
TRENCH_TECH_L3 = "TECH_TWAR_TrenchEngineer_2"
WIRE_TECH = "TECH_TWAR_FieldDeter_1"
RAZORWIRE_TECH = "TECH_TWAR_FieldDeter_3"
MORTAR_TECH = "TECH_TWAR_IndirectWeapon_1"
CONCRETE_MORTAR_TECH = "TECH_TWAR_IndirectWeapon_3"
CONCRETE_MG_TECH = "TECH_TWAR_AutoWeapons_3"
SNIPER_TECH = "TECH_INFCOM_SniperTraining"
BUNKER_TECH = "TECH_TWAR_StagingArea_1"

EARLY_TECHS: tuple[str, ...] = ()

MIDDLE_TECHS: tuple[str, ...] = (
    WIRE_TECH,
    MORTAR_TECH,
    TRENCH_TECH_L2,
    SNIPER_TECH,
    "TECH_MECH_OrdersSmokeRounds",
    "TECH_MECH_OrdersRollingBarrage",
    "TECH_MECH_GasShells",
    "TECH_MECH_AdvArtillery_1",
    "TECH_AIRSUP_FlightTech_1",
    "TECH_AIRSUP_MissionBalloon",
    "TECH_AIRSUP_InterrupterGear",
    "TECH_MECH_MechWarfare_1",
)

LATE_TECHS: tuple[str, ...] = (
    *MIDDLE_TECHS,
    TRENCH_TECH_L3,
    RAZORWIRE_TECH,
    CONCRETE_MG_TECH,
    CONCRETE_MORTAR_TECH,
    BUNKER_TECH,
    "TECH_AIRSUP_FlightTech_2",
    "TECH_AIRSUP_MissionHarrass",
    "TECH_MECH_TimedExplShells",
    "TECH_INFCOM_FlameWarfare",
)


@dataclass(frozen=True)
class SideTechProfile:
    """Real research unlocks and force availability for one side of a battle."""

    name: str
    techs: tuple[str, ...]
    trench_level: int  # 1=Basic, 2=Improved (TRENCH_TRIANGLE_TEST), 3=Advanced Concrete
    tanks: int
    stormtroopers: int
    air_wings: int
    has_balloon: bool
    siege_arty: int


SIDE_PROFILES: dict[str, SideTechProfile] = {
    "early": SideTechProfile(
        name="early",
        techs=EARLY_TECHS,
        trench_level=1,
        tanks=0,
        stormtroopers=0,
        air_wings=0,
        has_balloon=False,
        siege_arty=0,
    ),
    "middle": SideTechProfile(
        name="middle",
        techs=MIDDLE_TECHS,
        trench_level=2,
        tanks=2,
        stormtroopers=0,
        air_wings=1,
        has_balloon=True,
        siege_arty=1,
    ),
    "late": SideTechProfile(
        name="late",
        techs=LATE_TECHS,
        trench_level=3,
        tanks=3,
        stormtroopers=4,
        air_wings=2,
        has_balloon=True,
        siege_arty=1,
    ),
}

TECH_LEVEL_PAIRS: dict[str, tuple[str, str]] = {
    "early": ("early", "early"),
    "middle": ("middle", "middle"),
    "mid": ("middle", "middle"),
    "late": ("late", "late"),
    "uneven_atk": ("late", "early"),
    "uneven_def": ("early", "late"),
}

VALID_TECH_LEVELS: tuple[str, ...] = ("early", "middle", "late", "uneven_atk", "uneven_def")

SIM_LIMITATIONS: tuple[str, ...] = (
    "undermine tunnels disabled (TECH_TWAR_DeathFromBelow)",
    "no in-battle trench digging or upgrading (pre-battle only, matching game XML)",
    "air-to-air dogfight interception and tank breakdown/ditch-crossing simplified",
    "real-battle empirical calibration margin pending live battle-record traces",
)

ROTATION_SUFFIXES = ("_00", "_01", "_02", "_03", "_04", "_05")
TRENCH_LEVEL_PREFIXES = {
    1: "FIRING_TRENCH_BASIC",
    2: "TRENCH_TRIANGLE_TEST",
    3: "FIRING_TRENCH_ADVANCED",
}


def resolve_pair(level_name: str) -> tuple[SideTechProfile, SideTechProfile]:
    """Return `(attacker_profile, defender_profile)` for EARLY, MIDDLE, LATE, or UNEVEN."""
    key = level_name.strip().lower()
    if key not in TECH_LEVEL_PAIRS:
        msg = f"Unknown tech level {level_name!r}; expected one of {VALID_TECH_LEVELS}"
        raise ValueError(msg)
    atk_k, def_k = TECH_LEVEL_PAIRS[key]
    return SIDE_PROFILES[atk_k], SIDE_PROFILES[def_k]


def unlocked_trench_level(states: Any) -> int:
    """Return highest firing trench level (1..3) unlocked by a player's research states."""
    if TRENCH_TECH_L3 in states:
        return 3
    if TRENCH_TECH_L2 in states:
        return 2
    return 1


def rotation_suffix(obj_type: str) -> str:
    """Extract trailing `_00`..`_05` lattice rotation suffix if present."""
    upper = str(obj_type).upper()
    for suf in ROTATION_SUFFIXES:
        if upper.endswith(suf):
            return suf
    return ""


def firing_trench_type_for_level(obj_type: str, level: int) -> str:
    """Map a firing trench type to the requested level (1..3) preserving its rotation suffix."""
    prefix = TRENCH_LEVEL_PREFIXES.get(level, TRENCH_LEVEL_PREFIXES[1])
    suf = rotation_suffix(obj_type)
    if level > 1 and suf == "_00":
        return prefix
    return f"{prefix}{suf}"


def apply_side_techs(player: Any, profile: SideTechProfile) -> None:
    """Replace any stale `TECH_*` states on `player` with `profile.techs` cleanly."""
    for st in [s for s in player.states if str(s).startswith("TECH_")]:
        player.states.discard(st)
    player.states.update(profile.techs)


def upgrade_starting_works(world: Any, player: Any) -> int:
    """Promote pre-existing basic firing trenches / spurs on `player`'s side to unlocked tier."""
    level = unlocked_trench_level(player.states)
    promoted = 0
    for obj in world.objects.values():
        if not obj.valid or obj.owner_id != player.id or obj.classification != "Building":
            continue
        kind = str(obj.obj_type).upper()
        if deployment.is_hq_object(obj) or deployment.is_cp_object(obj) or deployment.MAGNET_STATE in obj.states:
            continue
        if kind.startswith(("FIRING_TRENCH_BASIC", "FIRING_TRENCH_IMPROVED", "TRENCH_TRIANGLE_TEST")):
            target = firing_trench_type_for_level(kind, level)
            if target != kind:
                obj.obj_type = target
                promoted += 1
        elif CONCRETE_MG_TECH in player.states and kind.startswith("TRENCH_SPUR_MG") and "CONCRETE" not in kind:
            obj.obj_type = (
                "TRENCH_SPUR_MG_CONCRETE_ALLIES" if player.faction == "Faction1" else "TRENCH_SPUR_MG_CONCRETE_GERMAN"
            )
            mg_hp = sim_truth.xml_structure_max_health(obj.obj_type) or sim_truth.CONCRETE_TURRET_MAX_HEALTH
            obj.health = mg_hp
            obj.max_health = mg_hp
            obj.damage_group = "Armor_Concrete"
            obj.states.add("SuppressionImmune")
            promoted += 1
        elif CONCRETE_MORTAR_TECH in player.states and kind.startswith("TRENCH_SPUR_MORTAR") and "CONCRETE" not in kind:
            obj.obj_type = (
                "TRENCH_SPUR_MORTAR_CONCRETE_ALLIES"
                if player.faction == "Faction1"
                else "TRENCH_SPUR_MORTAR_CONCRETE_GERMAN"
            )
            mortar_hp = sim_truth.xml_structure_max_health(obj.obj_type) or sim_truth.CONCRETE_TURRET_MAX_HEALTH
            obj.health = mortar_hp
            obj.max_health = mortar_hp
            obj.damage_group = "Armor_Concrete"
            obj.states.add("SuppressionImmune")
            promoted += 1
    if promoted:
        sim_truth.invalidate_observer_cache(world)
    return promoted
