"""Standing calibration benchmarks and River-field scenario builders from live battle recordings.

Encodes verified numeric reference measurements (open/trench walking speed, flag capture rate,
contact timing, keyframe trench share, wing split, losses, and HQ-proximity invariants) and
tolerances for two recorded battles (`river_defend` 731 s HUD window and `river_attack` 613 s HUD
window), keeping HUD battle windows strictly separate from end-menu server tails.
"""

from __future__ import annotations

from collections.abc import Iterable
from dataclasses import dataclass
from typing import Any

from . import sim_truth, tech_levels, weapons

# Schematic 30x22 River battlefield geometry matching the two recorded calibration battles.
RIVER_SOUTH_HQ = (-460.0, -10780.0)
RIVER_NORTH_HQ = (980.0, 10820.0)
RIVER_SOUTH_SPAWN = (-460.0, -11800.0)
RIVER_NORTH_SPAWN = (980.0, 11800.0)
RIVER_SOUTH_FLAGS: tuple[tuple[str, float, float], ...] = (
    ("SOUTH_WEST_CP", -13903.0, -7581.0),
    ("SOUTH_EAST_CP", 13457.0, -8381.0),
)
RIVER_NORTH_FLAGS: tuple[tuple[str, float, float], ...] = (
    ("NORTH_WEST_CP", -9583.0, 7619.0),
    ("NORTH_EAST_CP", 12977.0, 6819.0),
)
RIVER_NORTH_TRENCHES: tuple[tuple[float, float], ...] = (
    (-13433.0, 6020.0),
    (-11513.0, 6020.0),
    (-9593.0, 6020.0),
    (-4313.0, 5220.0),
    (-2393.0, 5220.0),
    (-473.0, 5220.0),
    (3367.0, 5220.0),
    (5287.0, 5220.0),
    (7687.0, 4420.0),
    (9607.0, 4420.0),
    (11527.0, 4420.0),
    (13447.0, 4420.0),
    (15367.0, 4420.0),
    (-953.0, 10820.0),
    (2887.0, 10820.0),
)
RIVER_SOUTH_TRENCHES_DEFEND: tuple[tuple[float, float, int], ...] = (
    (-14849.0, -2800.0, 2),
    (-11489.0, -3600.0, 2),
    (-2369.0, -10774.0, 1),
)
RIVER_SOUTH_TRENCHES_ATTACK: tuple[tuple[float, float, int], ...] = (
    (-14849.0, -2800.0, 1),
    (-11489.0, -3600.0, 1),
    (991.0, -8374.0, 1),
    (-2369.0, -10774.0, 1),
)

HQ_PRESSURE_RADIUS_U = 2000.0
ASSAULT_SPEED_RANGE = (190.0, 220.0)
RIVER_ATTACK_INIT_AI = 23
RIVER_DEFEND_INIT_AI = 25
CP_CAPTURE_TIMEOUT_S = 100.0
ZERO_EPS = 1e-6
PHYSICS_METRIC_KEYS: frozenset[str] = frozenset(
    {
        "open_speed_u_s",
        "assault_speed_u_s",
        "comm_speed_u_s",
        "supply_trickle_delta",
        "cp_capture_cos",
        "tank_cp_progress",
        "rifle_dmg_to_trenched",
        "trench_melee_dmg_10s",
    }
)
SCENARIO_METRIC_KEYS: frozenset[str] = frozenset(
    {
        "first_contact_4500_s",
        "first_contact_3200_s",
        "ai_losses",
        "human_losses",
        "ai_trench_share",
        "flags_captured",
        "wing_left_share",
        "wing_right_share",
        "ai_reinforcements",
        "min_south_hq_dist_u",
        "south_hq_captured",
    }
)
KNOWN_METRIC_KEYS: frozenset[str] = PHYSICS_METRIC_KEYS | SCENARIO_METRIC_KEYS


@dataclass(frozen=True)
class CalibrationWindow:
    """Numeric reference targets and tolerances for one recorded live battle HUD window.

    `open_speed_range` targets unobstructed straight-line 1 s moving cruise speed (matching the
    XML `MaxSpeed = 165 u/s` and consecutive-moving-tick live medians of `164.8` / `154.9 u/s`),
    distinct from battle-wide all-open-tick medians (`100.5` / `110.5 u/s`) which include turns,
    wire delays, and brief halts.
    """

    name: str
    ai_role: str
    hud_duration_s: float
    open_speed_range: tuple[float, float]
    comm_speed_range: tuple[float, float]
    cp_capture_cos_range: tuple[float, float]
    first_contact_4500_range: tuple[float, float]
    first_contact_3200_range: tuple[float, float]
    ai_losses_range: tuple[int, int]
    human_losses_range: tuple[int, int]
    ai_trench_share_range: tuple[float, float]
    flags_captured_range: tuple[int, int]
    min_wing_share: float
    min_reinforcements: int
    expect_hq_pressure_2000: bool
    expect_hq_captured: bool = False


RIVER_DEFEND_REF = CalibrationWindow(
    name="river_defend",
    ai_role="defend",
    hud_duration_s=731.0,
    open_speed_range=(150.0, 180.0),
    comm_speed_range=(220.0, 330.0),
    cp_capture_cos_range=(110.0, 145.0),
    first_contact_4500_range=(80.0, 340.0),
    first_contact_3200_range=(100.0, 450.0),
    ai_losses_range=(0, 10),
    human_losses_range=(1, 6),
    ai_trench_share_range=(0.50, 0.90),
    flags_captured_range=(1, 2),
    min_wing_share=0.15,
    min_reinforcements=2,
    expect_hq_pressure_2000=False,
)

RIVER_ATTACK_REF = CalibrationWindow(
    name="river_attack",
    ai_role="attack",
    hud_duration_s=613.0,
    open_speed_range=(145.0, 180.0),
    comm_speed_range=(220.0, 330.0),
    cp_capture_cos_range=(110.0, 145.0),
    first_contact_4500_range=(55.0, 240.0),
    first_contact_3200_range=(65.0, 270.0),
    ai_losses_range=(4, 28),
    human_losses_range=(1, 5),
    ai_trench_share_range=(0.05, 0.42),
    flags_captured_range=(2, 2),
    min_wing_share=0.15,
    min_reinforcements=8,
    expect_hq_pressure_2000=True,
)

CALIBRATION_WINDOWS: dict[str, CalibrationWindow] = {
    RIVER_DEFEND_REF.name: RIVER_DEFEND_REF,
    RIVER_ATTACK_REF.name: RIVER_ATTACK_REF,
}


def _check_bounds(violations: list[str], label: str, val: float, bounds: tuple[float, float]) -> None:
    lo, hi = bounds
    if val < lo or val > hi:
        violations.append(f"{label}={val:.2f} outside [{lo:.2f}, {hi:.2f}]")


def _check_physics_metrics(measured: dict[str, Any], violations: list[str]) -> None:
    if "assault_speed_u_s" in measured:
        val = measured["assault_speed_u_s"]
        if val is None:
            violations.append("assault_speed_u_s=None")
        else:
            _check_bounds(violations, "assault_speed_u_s", float(val), ASSAULT_SPEED_RANGE)
    for zero_key in ("supply_trickle_delta", "tank_cp_progress", "rifle_dmg_to_trenched"):
        if zero_key not in measured:
            continue
        val = measured[zero_key]
        if val is None:
            violations.append(f"{zero_key}=None")
        elif abs(float(val)) > ZERO_EPS:
            violations.append(f"{zero_key}={float(val):.2f} != 0.00")
    if "trench_melee_dmg_10s" in measured:
        val = measured["trench_melee_dmg_10s"]
        if val is None:
            violations.append("trench_melee_dmg_10s=None")
        elif float(val) <= 0.0:
            violations.append(f"trench_melee_dmg_10s={float(val):.2f} <= 0.00")


def _check_wing_metrics(ref: CalibrationWindow, measured: dict[str, Any], violations: list[str]) -> None:
    for wing_key in ("wing_left_share", "wing_right_share"):
        if wing_key not in measured:
            continue
        val = measured[wing_key]
        if val is None:
            violations.append(f"{wing_key}=None")
        elif float(val) < ref.min_wing_share:
            violations.append(f"{wing_key}={float(val):.2f} < {ref.min_wing_share:.2f}")
    if "ai_reinforcements" in measured:
        val = measured["ai_reinforcements"]
        if val is None:
            violations.append("ai_reinforcements=None")
        elif int(val) < ref.min_reinforcements:
            violations.append(f"ai_reinforcements={val} < {ref.min_reinforcements}")


def _check_hq_metrics(ref: CalibrationWindow, measured: dict[str, Any], violations: list[str]) -> None:
    if "min_south_hq_dist_u" in measured:
        val = measured["min_south_hq_dist_u"]
        if val is None:
            violations.append("min_south_hq_dist_u=None")
        else:
            min_d = float(val)
            reached_2000 = min_d <= HQ_PRESSURE_RADIUS_U
            if reached_2000 != ref.expect_hq_pressure_2000:
                violations.append(
                    f"min_south_hq_dist_u={min_d:.0f} (<=2000={reached_2000}, expected={ref.expect_hq_pressure_2000})"
                )
    if "south_hq_captured" in measured:
        val = measured["south_hq_captured"]
        if val is None:
            violations.append("south_hq_captured=None")
        elif bool(val) != ref.expect_hq_captured:
            violations.append(f"south_hq_captured={val} (expected={ref.expect_hq_captured})")


def evaluate_recording_metrics(
    ref: CalibrationWindow,
    measured: dict[str, Any],
    *,
    require_keys: Iterable[str] | None = None,
) -> list[str]:
    """Compare measured simulation metrics against `ref`'s recorded tolerances."""
    violations: list[str] = []
    unknown = sorted(set(measured) - KNOWN_METRIC_KEYS)
    if unknown:
        violations.append(f"unknown metric keys: {unknown}")
    if require_keys is not None:
        missing = sorted(k for k in require_keys if k not in measured)
        if missing:
            violations.append(f"missing required metrics: {missing}")
    scalar_checks: tuple[tuple[str, tuple[float, float]], ...] = (
        ("open_speed_u_s", ref.open_speed_range),
        ("comm_speed_u_s", ref.comm_speed_range),
        ("cp_capture_cos", ref.cp_capture_cos_range),
        ("first_contact_4500_s", ref.first_contact_4500_range),
        ("first_contact_3200_s", ref.first_contact_3200_range),
        ("ai_losses", ref.ai_losses_range),
        ("human_losses", ref.human_losses_range),
        ("ai_trench_share", ref.ai_trench_share_range),
        ("flags_captured", ref.flags_captured_range),
    )
    for key, bounds in scalar_checks:
        if key not in measured:
            continue
        val = measured[key]
        if val is None:
            violations.append(f"{key}=None")
        else:
            _check_bounds(violations, key, float(val), bounds)
    _check_physics_metrics(measured, violations)
    _check_wing_metrics(ref, measured, violations)
    _check_hq_metrics(ref, measured, violations)
    return violations


def build_river_world(
    world_mod: Any,
    scenario: str = "river_attack",
    *,
    tech_level: str | None = "middle",
) -> dict[str, Any]:
    """Construct the schematic 30x22 River battlefield with XML truth rules and scenario role/tech."""
    if scenario not in CALIBRATION_WINDOWS:
        msg = f"Unknown calibration scenario {scenario!r}"
        raise ValueError(msg)
    is_attack = CALIBRATION_WINDOWS[scenario].ai_role == "attack"
    world = world_mod.BattlefieldWorld(
        enable_combat=True,
        always_visible=False,
        is_campaign=False,
        is_human_attacker=not is_attack,
    )
    ai_player = world.add_player(name="GERMAN_AI", team_id=0, faction="Faction2", is_human=False, currency=11000.0)
    human_player = world.add_player(name="BRITISH_HUM", team_id=1, faction="Faction1", is_human=True, currency=6460.0)
    if tech_level is not None:
        atk_prof, def_prof = tech_levels.resolve_pair(tech_level)
        tech_levels.apply_side_techs(ai_player, atk_prof if is_attack else def_prof)
        tech_levels.apply_side_techs(human_player, def_prof if is_attack else atk_prof)
    world.spawn_points[ai_player.id] = RIVER_NORTH_SPAWN
    world.spawn_points[human_player.id] = RIVER_SOUTH_SPAWN
    world.local_ai_player_id = ai_player.id

    north_hq = world.add_trench(
        name="NORTH_HQ",
        obj_type="STRUCTURE_FACTION2_HQ_00_SPAWN_OBJECT",
        owner_id=ai_player.id,
        x=RIVER_NORTH_HQ[0],
        y=RIVER_NORTH_HQ[1],
        max_occupation=sim_truth.FIRING_TRENCH_MAX_OCCUPATION,
        is_hq=True,
    )
    south_hq = world.add_trench(
        name="SOUTH_HQ",
        obj_type="STRUCTURE_FACTION1_HQ_00_SPAWN_OBJECT",
        owner_id=human_player.id,
        x=RIVER_SOUTH_HQ[0],
        y=RIVER_SOUTH_HQ[1],
        max_occupation=sim_truth.FIRING_TRENCH_MAX_OCCUPATION,
        is_hq=True,
    )
    north_cps = [
        world.add_trench(
            name=name,
            obj_type="CAPTURE_POINT_GERMAN_01",
            owner_id=ai_player.id,
            x=fx,
            y=fy,
            max_occupation=0,
            is_capture_point=True,
        )
        for name, fx, fy in RIVER_NORTH_FLAGS
    ]
    south_cps = [
        world.add_trench(
            name=name,
            obj_type="CAPTURE_POINT_ALLIED_01",
            owner_id=human_player.id,
            x=fx,
            y=fy,
            max_occupation=0,
            is_capture_point=True,
        )
        for name, fx, fy in RIVER_SOUTH_FLAGS
    ]

    ai_trenches = [
        world.add_trench(
            name=f"NORTH_TR_{idx}",
            obj_type="FIRING_TRENCH_BASIC_00",
            owner_id=ai_player.id,
            x=tx,
            y=ty,
            max_occupation=sim_truth.FIRING_TRENCH_MAX_OCCUPATION,
        )
        for idx, (tx, ty) in enumerate(RIVER_NORTH_TRENCHES)
    ]
    # Populate North AI infantry matching initial recorded counts (23 attack, 25 defend).
    target_ai = RIVER_ATTACK_INIT_AI if is_attack else RIVER_DEFEND_INIT_AI
    ai_types = ("COMPANY_INFANTRY_GERMAN", "COMPANY_INFANTRY_GERMAN_CONSCRIPT", "COMPANY_INFANTRY_GERMAN_ELITE")
    placed = 0
    for tr in [north_hq, *ai_trenches]:
        for _ in range(sim_truth.FIRING_TRENCH_MAX_OCCUPATION):
            if placed >= target_ai:
                break
            comp = world.add_company(
                obj_type=ai_types[placed % len(ai_types)],
                owner_id=ai_player.id,
                x=tr.x,
                y=tr.y,
                trench_id=tr.id,
            )
            comp.states.add("ManningTrench")
            placed += 1

    # Populate passive entrenched South Human garrison matching River A (6) and River B (5).
    hq_guard = world.add_company(
        obj_type="COMPANY_INFANTRY_BRITISH",
        owner_id=human_player.id,
        x=south_hq.x,
        y=south_hq.y,
        trench_id=south_hq.id,
    )
    hq_guard.states.add("ManningTrench")
    south_rows = RIVER_SOUTH_TRENCHES_ATTACK if is_attack else RIVER_SOUTH_TRENCHES_DEFEND
    south_trenches = []
    for idx, (tx, ty, count) in enumerate(south_rows):
        tr = world.add_trench(
            name=f"SOUTH_TR_{idx}",
            obj_type="FIRING_TRENCH_BASIC_00",
            owner_id=human_player.id,
            x=tx,
            y=ty,
            max_occupation=sim_truth.FIRING_TRENCH_MAX_OCCUPATION,
        )
        south_trenches.append(tr)
        for _ in range(count):
            comp = world.add_company(
                obj_type="COMPANY_INFANTRY_BRITISH",
                owner_id=human_player.id,
                x=tr.x,
                y=tr.y,
                trench_id=tr.id,
            )
            comp.states.add("ManningTrench")

    weapons.install_weapons(world)
    sim_truth.install_world_truth(world)
    world.begin_battle_phase()
    return {
        "world": world,
        "ai_player": ai_player,
        "human_player": human_player,
        "north_hq": north_hq,
        "south_hq": south_hq,
        "north_cps": north_cps,
        "south_cps": south_cps,
        "ai_trenches": ai_trenches,
        "south_trenches": south_trenches,
    }


def _measure_speeds_and_supply(world_mod: Any) -> tuple[float, float, float, float]:
    world = world_mod.BattlefieldWorld(enable_combat=False, always_visible=True)
    player = world.add_player(name="P1", team_id=0, faction="Faction2", is_human=False, currency=5000.0)
    sup0 = player.currency
    reg = world.add_company(obj_type="COMPANY_INFANTRY_GERMAN", owner_id=player.id, x=0.0, y=0.0)
    assault = world.add_company(obj_type="COMPANY_INFANTRY_GERMAN_GRENADIER", owner_id=player.id, x=0.0, y=1000.0)
    tr_a = world.add_trench(name="TR_A", obj_type="FIRING_TRENCH_BASIC_00", owner_id=player.id, x=0.0, y=3000.0)
    comm = world.add_trench(
        name="COMM_1", obj_type="COMMUNICATION_TRENCH_TRIANGLE_TEST", owner_id=player.id, x=500.0, y=3000.0
    )
    comm.is_comm_trench = True
    tr_b = world.add_trench(name="TR_B", obj_type="FIRING_TRENCH_BASIC_00", owner_id=player.id, x=1500.0, y=3000.0)
    world.connect_trenches(tr_a.id, comm.id)
    world.connect_trenches(comm.id, tr_b.id)
    comm_walker = world.add_company(
        obj_type="COMPANY_INFANTRY_GERMAN", owner_id=player.id, x=tr_a.x, y=tr_a.y, trench_id=tr_a.id
    )
    sim_truth.install_world_truth(world)
    world.begin_battle_phase()
    reg.order = world_mod.CompanyOrder(kind="move", target_x=4000.0, target_y=0.0)
    assault.order = world_mod.CompanyOrder(kind="move", target_x=4000.0, target_y=1000.0)
    world.exit_trench_physical(comm_walker.id)
    comm_walker.states.add("WalkingThroughCommunicationTrench")
    comm_walker.order = world_mod.CompanyOrder(kind="garrison", target_id=tr_b.id, target_x=tr_b.x, target_y=tr_b.y)
    x0_comm = comm_walker.x
    world.advance_physics(2.0, dt=0.5)
    comm_speed = (comm_walker.x - x0_comm) / 2.0
    world.advance_physics(8.0, dt=0.5)
    open_reg_speed = reg.x / 10.0
    open_assault_speed = assault.x / 10.0
    supply_delta = player.currency - sup0
    return open_reg_speed, open_assault_speed, comm_speed, supply_delta


def _measure_capture_and_trench_combat(world_mod: Any) -> tuple[float, float, float, float]:
    world = world_mod.BattlefieldWorld(enable_combat=True, always_visible=True)
    p0 = world.add_player(name="ATK", team_id=0, faction="Faction2", is_human=False, currency=5000.0)
    p1 = world.add_player(name="DEF", team_id=1, faction="Faction1", is_human=True, currency=5000.0)
    cp = world.add_trench(
        name="CP_TEST",
        obj_type="CAPTURE_POINT_ALLIED_01",
        owner_id=p1.id,
        x=0.0,
        y=0.0,
        max_occupation=0,
        is_capture_point=True,
    )
    tank = world.add_company(obj_type="COMPANY_TANK_GERMAN_A7V", owner_id=p0.id, x=200.0, y=0.0)
    tr = world.add_trench(
        name="TR_DEF", obj_type="FIRING_TRENCH_BASIC_00", owner_id=p1.id, x=8000.0, y=0.0, max_occupation=2
    )
    def_inf = world.add_company(obj_type="COMPANY_INFANTRY_BRITISH", owner_id=p1.id, x=tr.x, y=tr.y, trench_id=tr.id)
    def_inf.states.add("ManningTrench")
    atk_rifle = world.add_company(obj_type="COMPANY_INFANTRY_GERMAN", owner_id=p0.id, x=6000.0, y=0.0)
    sim_truth.install_world_truth(world)
    world.begin_battle_phase()
    hp_before_rifle = def_inf.health
    world.advance_physics(10.0, dt=0.5)
    tank_cp_progress = cp.capture_progress
    rifle_dmg_to_trenched = hp_before_rifle - def_inf.health
    tank.valid = False
    atk_rifle.valid = False

    # Measure 2-company uncontested CP capture cost in company-seconds.
    world.add_company(obj_type="COMPANY_INFANTRY_GERMAN", owner_id=p0.id, x=300.0, y=0.0)
    world.add_company(obj_type="COMPANY_INFANTRY_GERMAN", owner_id=p0.id, x=-300.0, y=0.0)
    t_start = world.now
    while cp.capture_owning_team != p0.team_id and (world.now - t_start) < CP_CAPTURE_TIMEOUT_S:
        world.advance_physics(0.5, dt=0.5)
    cp_capture_cos = (world.now - t_start) * 2.0

    # Confirm trench melee damages trenched defenders (matching all 7 recorded human deaths).
    world.add_company(obj_type="COMPANY_INFANTRY_GERMAN", owner_id=p0.id, x=tr.x, y=tr.y, trench_id=tr.id)
    hp_before_melee = def_inf.health
    world.advance_physics(10.0, dt=0.5)
    melee_dmg = hp_before_melee - def_inf.health
    return cp_capture_cos, tank_cp_progress, rifle_dmg_to_trenched, melee_dmg


def measure_physics_calibration(world_mod: Any) -> dict[str, float]:
    """Run deterministic micro-experiments verifying simulator physics against recorded live battles."""
    open_reg, open_assault, comm_speed, supply_delta = _measure_speeds_and_supply(world_mod)
    cp_cos, tank_prog, rifle_dmg, melee_dmg = _measure_capture_and_trench_combat(world_mod)
    return {
        "open_speed_u_s": open_reg,
        "assault_speed_u_s": open_assault,
        "comm_speed_u_s": comm_speed,
        "supply_trickle_delta": supply_delta,
        "cp_capture_cos": cp_cos,
        "tank_cp_progress": tank_prog,
        "rifle_dmg_to_trenched": rifle_dmg,
        "trench_melee_dmg_10s": melee_dmg,
    }
