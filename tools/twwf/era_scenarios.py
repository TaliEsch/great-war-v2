"""Era-true battle simulator scenarios for Stage 2/3 AI A/B evaluation.

Stock Skirmish presets ignore era (all three include tanks, siege artillery, and
aircraft, and Skirmish Early War still unlocks MechWarfare_1). These deterministic
specs generate era-true Early (1914-15), Mid (1916), and Late (1917-18) armies with
Fog of War enabled (`always_visible=False`) for `battle-sim-v1` screening, judged
strictly on `ACCURACY.md` trusted metrics (never HP damage).
"""

from __future__ import annotations

import random
from dataclasses import dataclass

ERAS: tuple[str, ...] = ("early", "mid", "late")

# Trusted battle-sim-v1 tactical metrics per gq-sim-consolidate ACCURACY.md.
TRUSTED_SIM_METRICS: tuple[str, ...] = (
    "ai_pre_battle_spawns",
    "ai_hq_damage_taken",
    "cp_captures_combat",
    "ai_live_reserves_tanks",
    "ai_live_reserves_aircraft",
    "ai_companies_lost",
    "ai_live_reserves_total",
)

# Explicitly excluded unreliable metrics (negative correlation / large bias in ACCURACY.md).
EXCLUDED_SIM_METRICS: tuple[str, ...] = (
    "ai_unit_hp_taken",
    "ai_unit_hp_dealt",
    "ai_companies_fought",
)

ERA_ARCHETYPES: tuple[str, ...] = (
    "fortified_wire_belt",
    "asymmetric_weak_flank",
    "fog_blind_wire_assault",
)


@dataclass(frozen=True)
class EraScenarioSpec:
    """Deterministic era-true scenario matching battle-sim-v1 AttackScenarioSpec fields."""

    scenario_id: str
    era: str
    seed: int
    archetype: str
    battle_duration_s: float
    prebattle_offset_s: float
    ai_currency: float
    ai_regular_stock: int
    ai_stormtrooper_stock: int
    ai_tank_stock: int
    ai_heavy_arty_count: int
    ai_light_arty_count: int
    ai_siege_artillery_count: int
    ai_air_wings: int
    human_air_wings: int
    has_ai_balloon: bool
    has_late_war_tech: bool
    weak_flank: str
    wire_density: str
    use_razorwire: bool
    concrete_turrets: bool
    has_at_turret: bool
    has_decoy_rear_turret: bool
    enemy_air_missions: bool
    enemy_arty_interval_s: float
    always_visible: bool
    vision_radius: float
    ai_researched_techs: tuple[str, ...]
    enemy_researched_techs: tuple[str, ...]

    def to_sim_kwargs(self) -> dict[str, object]:
        """Return exact keyword arguments for battle-sim-v1 AttackScenarioSpec."""
        return {
            "scenario_id": self.scenario_id,
            "era": self.era,
            "seed": self.seed,
            "archetype": self.archetype,
            "battle_duration_s": self.battle_duration_s,
            "prebattle_offset_s": self.prebattle_offset_s,
            "ai_currency": self.ai_currency,
            "ai_regular_stock": self.ai_regular_stock,
            "ai_stormtrooper_stock": self.ai_stormtrooper_stock,
            "ai_tank_stock": self.ai_tank_stock,
            "ai_heavy_arty_count": self.ai_heavy_arty_count,
            "ai_light_arty_count": self.ai_light_arty_count,
            "ai_siege_artillery_count": self.ai_siege_artillery_count,
            "ai_air_wings": self.ai_air_wings,
            "human_air_wings": self.human_air_wings,
            "has_ai_balloon": self.has_ai_balloon,
            "has_late_war_tech": self.has_late_war_tech,
            "weak_flank": self.weak_flank,
            "wire_density": self.wire_density,
            "use_razorwire": self.use_razorwire,
            "concrete_turrets": self.concrete_turrets,
            "has_at_turret": self.has_at_turret,
            "has_decoy_rear_turret": self.has_decoy_rear_turret,
            "enemy_air_missions": self.enemy_air_missions,
            "enemy_arty_interval_s": self.enemy_arty_interval_s,
            "always_visible": self.always_visible,
            "vision_radius": self.vision_radius,
            "ai_researched_techs": self.ai_researched_techs,
            "enemy_researched_techs": self.enemy_researched_techs,
        }


_ERA_PROFILES: dict[str, dict[str, object]] = {
    "early": {
        "supply": (650.0, 900.0),
        "regulars": (22, 28),
        "stormtroopers": (0, 0),
        "tanks": (0, 0),
        "heavy_arty": 1,
        "light_arty": 2,
        "siege_arty": 0,
        "air_wings": 0,
        "balloon": False,
        "late_tech": False,
        "razorwire": False,
        "concrete": False,
        "at_turret": False,
        "techs": (
            "TECH_TWAR_TrenchEngineer_1",
            "TECH_TWAR_FieldDeter_1",
        ),
    },
    "mid": {
        "supply": (800.0, 1050.0),
        "regulars": (24, 30),
        "stormtroopers": (0, 0),
        "tanks": (1, 2),
        "heavy_arty": 2,
        "light_arty": 2,
        "siege_arty": 1,
        "air_wings": 1,
        "balloon": True,
        "late_tech": False,
        "razorwire": False,
        "concrete": False,
        "at_turret": False,
        "techs": (
            "TECH_AIRSUP_FlightTech_1",
            "TECH_AIRSUP_ObservationBalloons",
            "TECH_MECH_AdvArtillery_1",
            "TECH_MECH_MechWarfare_1",
            "TECH_MECH_OrdersRollingBarrage",
            "TECH_MECH_GasShells",
            "TECH_TWAR_IndirectWeapon_1",
            "TECH_TWAR_TrenchEngineer_2",
            "TECH_TWAR_FieldDeter_1",
        ),
    },
    "late": {
        "supply": (900.0, 1200.0),
        "regulars": (24, 30),
        "stormtroopers": (4, 6),
        "tanks": (3, 4),
        "heavy_arty": 2,
        "light_arty": 2,
        "siege_arty": 1,
        "air_wings": 2,
        "balloon": True,
        "late_tech": True,
        "razorwire": True,
        "concrete": True,
        "at_turret": True,
        "techs": (
            "TECH_AIRSUP_FlightTech_1",
            "TECH_AIRSUP_FlightTech_2",
            "TECH_AIRSUP_ObservationBalloons",
            "TECH_INFCOM_EliteTraining",
            "TECH_INFCOM_FlameWarfare",
            "TECH_MECH_AdvArtillery_1",
            "TECH_MECH_MechWarfare_1",
            "TECH_MECH_MechWarfare_2",
            "TECH_MECH_MechWarfare_3",
            "TECH_MECH_OrdersRollingBarrage",
            "TECH_MECH_OrdersSmokeRounds",
            "TECH_MECH_GasShells",
            "TECH_MECH_TimedExplShells",
            "TECH_TWAR_AutoWeapons_3",
            "TECH_TWAR_IndirectWeapon_3",
            "TECH_TWAR_FieldDeter_3",
        ),
    },
}


def build_era_suite(
    era: str,
    n_scenarios: int = 9,
    *,
    base_seed: int = 19160501,
    battle_duration_s: float = 240.0,
) -> list[EraScenarioSpec]:
    """Build deterministic era-true Fog-ON scenarios for one war era (`early`, `mid`, `late`)."""
    if era not in _ERA_PROFILES:
        raise ValueError(f"unknown era: {era!r}")
    if n_scenarios < 1:
        raise ValueError("n_scenarios must be >= 1")
    prof = _ERA_PROFILES[era]
    rng = random.Random(base_seed + ERAS.index(era) * 100003)
    lo_sup, hi_sup = prof["supply"]
    lo_reg, hi_reg = prof["regulars"]
    lo_st, hi_st = prof["stormtroopers"]
    lo_tk, hi_tk = prof["tanks"]
    techs = prof["techs"]
    assert isinstance(lo_sup, float) and isinstance(hi_sup, float)
    assert isinstance(lo_reg, int) and isinstance(hi_reg, int)
    assert isinstance(lo_st, int) and isinstance(hi_st, int)
    assert isinstance(lo_tk, int) and isinstance(hi_tk, int)
    assert isinstance(techs, tuple)

    specs: list[EraScenarioSpec] = []
    for i in range(n_scenarios):
        arch = ERA_ARCHETYPES[i % len(ERA_ARCHETYPES)]
        seed = base_seed + ERAS.index(era) * 100003 + i * 7919 + rng.randint(1, 997)
        srng = random.Random(seed)
        flank = srng.choice(("left", "right")) if arch == "asymmetric_weak_flank" else "none"
        air_wings = int(prof["air_wings"])
        specs.append(
            EraScenarioSpec(
                scenario_id=f"{era.upper()}_{i + 1:03d}_{arch}",
                era=era,
                seed=seed,
                archetype=arch,
                battle_duration_s=battle_duration_s,
                prebattle_offset_s=round(srng.uniform(0.0, 4.0), 2),
                ai_currency=round(srng.uniform(lo_sup, hi_sup), 1),
                ai_regular_stock=srng.randint(lo_reg, hi_reg),
                ai_stormtrooper_stock=srng.randint(lo_st, hi_st),
                ai_tank_stock=srng.randint(lo_tk, hi_tk),
                ai_heavy_arty_count=int(prof["heavy_arty"]),
                ai_light_arty_count=int(prof["light_arty"]),
                ai_siege_artillery_count=int(prof["siege_arty"]),
                ai_air_wings=air_wings,
                human_air_wings=air_wings,
                has_ai_balloon=bool(prof["balloon"]),
                has_late_war_tech=bool(prof["late_tech"]),
                weak_flank=flank,
                wire_density="heavy" if arch == "fortified_wire_belt" else "medium",
                use_razorwire=bool(prof["razorwire"]),
                concrete_turrets=bool(prof["concrete"]),
                has_at_turret=bool(prof["at_turret"]),
                has_decoy_rear_turret=True,
                enemy_air_missions=air_wings > 0,
                enemy_arty_interval_s=50.0,
                always_visible=False,
                vision_radius=4500.0,
                ai_researched_techs=techs,
                enemy_researched_techs=techs,
            )
        )
    return specs


def build_all_era_suites(
    per_era: int = 6,
    *,
    base_seed: int = 19160501,
) -> dict[str, list[EraScenarioSpec]]:
    """Build balanced Early, Mid, and Late era scenario suites for scaled A/B screening."""
    return {era: build_era_suite(era, per_era, base_seed=base_seed) for era in ERAS}


def summarize_attack_outcomes(runs: list[dict[str, int]]) -> dict[str, float]:
    """Summarize attack frequency AND attack success rate (trenches/CPs taken and held)."""
    total = len(runs)
    if total == 0:
        return {"battles": 0.0, "attack_frequency": 0.0, "attack_success_rate": 0.0}
    battles_with_attack = sum(1 for r in runs if r.get("attacks_launched", 0) > 0)
    total_attacks = sum(max(0, r.get("attacks_launched", 0)) for r in runs)
    total_held = sum(max(0, r.get("trenches_taken_and_held", 0)) for r in runs)
    return {
        "battles": float(total),
        "attack_frequency": battles_with_attack / total,
        "attack_success_rate": (total_held / total_attacks) if total_attacks > 0 else 0.0,
    }
