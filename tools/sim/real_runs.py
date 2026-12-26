"""Real-run calibration cases (P222c, P221c, P220f, P222b) for the tactical battle simulator.

Helps in-game tests P222c, P222d, P221c, P220f, P222b, and P223a by locking
observed play-evidence benchmarks against the calibrated `sim.attack` simulator,
including controlled `MoveToLocation` vs `Attack` vs `GarrisonTrench` fire-back
checks, full Lua AI replays, and a defender reserve-shift feint check.
"""

from __future__ import annotations

import argparse
import json
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from .attack_ab import (
    REPO_LUA,
    SimRuntime,
    advance_tracking_call_offs,
    advance_tracking_first_contact,
    boot_v2_commander,
    configure_sim_paths,
    load_sim_runtime,
)

RIGHT_FLANK_X_MIN: float = 1000.0
P220F_WAVE2_TIME_S: float = 146.0  # Real P220f second British wave launch time (t=139 s + 7 s pre-battle).
P222C_HALF_WAVE_SPLIT: int = 4
P222C_SUP_RADIUS: float = 1200.0  # Light artillery suppression barrage XML radius.
P222C_SUP_HP_BASE: float = 22.0  # Legacy single-pulse base HP argument (expanded into 4x28 pulses by sim).
P222C_SUP_MORALE_BASE: float = 40.0  # Legacy single-pulse morale argument (expanded into 4x14 pulses by sim).
P222C_SUP_LOCK_S: float = 11.0  # Legacy single-pulse suppression argument (expanded to 20 s lockdown by sim).

TECHS_1916: tuple[str, ...] = ("TECH_INFCOM_Rifleman_1", "TECH_INFCOM_Rifleman_2")
TECHS_LATE_WAR: tuple[str, ...] = (
    "TECH_MECH_MechWarfare_1",
    "TECH_MECH_MechWarfare_2",
    "TECH_MECH_MechWarfare_3",
    "TECH_MECH_OrdersRollingBarrage",
    "TECH_MECH_OrdersSmokeRounds",
    "TECH_MECH_GasShells",
    "TECH_MECH_TimedExplShells",
    "TECH_MECH_AdvArtillery_1",
    "TECH_INFCOM_EliteTraining",
    "TECH_INFCOM_FlameWarfare",
    "TECH_AIRSUP_FlightTech_1",
    "TECH_AIRSUP_FlightTech_2",
)


@dataclass(frozen=True)
class RealRunBenchmark:
    """Observed real-game outcomes (actual HP lost per side over the battle window) from play-evidence."""

    run_id: str
    role: str
    duration_s: float
    real_cps_captured: int
    real_ai_hp_lost: float
    real_enemy_hp_lost: float
    real_notes: str


REAL_RUN_BENCHMARKS: dict[str, RealRunBenchmark] = {
    "P222c": RealRunBenchmark(
        run_id="P222c",
        role="1916 Campaign AI attack (fbb28102, CP A, 4 FR inf in front trench, 9 deployed)",
        duration_s=280.0,
        real_cps_captured=0,
        real_ai_hp_lost=1785.0,
        real_enemy_hp_lost=459.9,
        real_notes="0 GE shots (MoveToLocation bug); 357 GE killed (1785 HP); 80 FR killed (460 HP) by 3 sup barrages",
    ),
    "P221c": RealRunBenchmark(
        run_id="P221c",
        role="Late-War Skirmish AI attack (f982ec67, French Woods, 6 BR inf + 2 MkIV holding)",
        duration_s=300.0,
        real_cps_captured=0,
        real_ai_hp_lost=4096.8,
        real_enemy_hp_lost=900.0,
        real_notes="3338 GE inf + 759 veh HP lost; 758 BR HP from GE MkIV_F MG + 142 HP rolling/sup barrages",
    ),
    "P220f": RealRunBenchmark(
        run_id="P220f",
        role="Late-War Skirmish AI defence (French Woods, 2 BR waves + 4 MkIV -> Z)",
        duration_s=300.0,
        real_cps_captured=0,
        real_ai_hp_lost=5787.2,
        real_enemy_hp_lost=5493.3,
        real_notes="Defence PASSED (Z held); 4587 GE inf + 1200 veh HP vs 2983 BR inf + 2511 veh HP",
    ),
    "P222b": RealRunBenchmark(
        run_id="P222b",
        role="1916 Campaign AI attack (bc0a9378, undeployed defenders: 3 FR in far Command Trench)",
        duration_s=270.0,
        real_cps_captured=0,
        real_ai_hp_lost=0.0,
        real_enemy_hp_lost=0.0,
        real_notes="0 combat contact; 0 HP lost both sides (defenders not deployed on front CPs)",
    ),
    "P223b": RealRunBenchmark(
        run_id="P223b",
        role="Late-War Skirmish AI attack (AI2g 35a3703c, French Woods, 7 BR inf defending)",
        duration_s=680.0,
        real_cps_captured=0,
        real_ai_hp_lost=3015.0,
        real_enemy_hp_lost=269.6,
        real_notes="Called off 1.3s after first BR hit (6->0 callbacks); 0 GE inf shots; 270 BR HP from tank MGs",
    ),
}


@dataclass(frozen=True)
class BaseWorldSpec:
    """Parameters defining a real-run calibration world's mode, map, and faction setup."""

    is_campaign: bool
    is_human_attacker: bool
    instance_name: str
    techs: tuple[str, ...]
    ai_currency: float
    ai_attrs: dict[str, int]
    human_attrs: dict[str, int] | None = None


@dataclass
class _SceneHandles:
    world: Any
    ai_player: Any
    human_player: Any
    ai_hq: Any
    enemy_hq: Any
    ai_heavy_arty: list[Any]
    ai_light_arty: list[Any]
    enemy_wires: list[Any]
    extras: dict[str, Any]


def _add_cp(world: Any, name: str, owner_id: int, pos: tuple[float, float], obj_id: int) -> Any:
    return world.add_trench(
        name=name,
        obj_type="CAPTURE_POINT",
        owner_id=owner_id,
        x=pos[0],
        y=pos[1],
        max_occupation=0,
        is_capture_point=True,
        states=set(),
        obj_id=obj_id,
    )


def _add_basic_trench(world: Any, name: str, owner_id: int, pos: tuple[float, float], obj_id: int) -> Any:
    return world.add_trench(
        name=name,
        obj_type="FIRING_TRENCH_BASIC",
        owner_id=owner_id,
        x=pos[0],
        y=pos[1],
        max_occupation=2,
        obj_id=obj_id,
    )


def _create_base_world(world_cls: Any, spec: BaseWorldSpec) -> tuple[Any, Any, Any, Any, Any]:
    w = world_cls(
        is_campaign=spec.is_campaign,
        is_human_attacker=spec.is_human_attacker,
        instance_name=spec.instance_name,
        defender_region=32 if spec.is_campaign else -1,
        front_age=17 if spec.is_campaign else 0,
        front_battles=0,
        difficulty=2,
        apply_stock_difficulty_cheats=False,
        default_company_cost=10.0,
        always_visible=False,
        vision_radius=3400.0,
        enable_combat=True,
    )
    st = set(spec.techs)
    human_attrs = spec.human_attrs or {
        "InfantryCompanyCount": 20,
        "InfantryCompanyFrenchCount": 20,
        "InfantryCompanyBritishCount": 20,
        "TankCompanyCount": 6,
        "TankCompanyM4Count": 6,
    }
    human = w.add_player(
        name="HUMAN_ALLIES",
        team_id=0,
        faction="Faction1",
        is_human=True,
        currency=800.0,
        max_population=30,
        attributes=human_attrs,
        states=st,
        obj_id=10,
    )
    ai = w.add_player(
        name="AIPLAYER",
        team_id=1,
        faction="Faction2",
        is_human=False,
        currency=spec.ai_currency,
        max_population=30,
        attributes=spec.ai_attrs,
        states=st,
        obj_id=11,
    )
    w.spawn_points[human.id] = (0.0, -9500.0)
    w.spawn_points[ai.id] = (0.0, 8400.0)
    ai_hq = w.add_trench(
        name="GERMAN_COMMAND_TRNCH",
        obj_type="TRENCH_HQ_TRIANGLE",
        owner_id=ai.id,
        x=0.0,
        y=7800.0,
        max_occupation=2,
        is_hq=True,
        obj_id=20,
    )
    en_hq = w.add_trench(
        name="PLAYER_COMMAND_TRENCH",
        obj_type="TRENCH_HQ_TRIANGLE",
        owner_id=human.id,
        x=0.0,
        y=-8000.0,
        max_occupation=3,
        is_hq=True,
        obj_id=21,
    )
    return w, human, ai, ai_hq, en_hq


def _add_german_batteries(w: Any, ai_id: int, *, light_count: int = 2) -> tuple[list[Any], list[Any]]:
    heavy = [
        w.add_artillery(
            name="AI_HEAVY_1",
            obj_type="COMPANY_ARTY_GERMAN_HOWITZER_00",
            owner_id=ai_id,
            x=-1800.0,
            y=6800.0,
        ),
    ]
    light = [
        w.add_artillery(
            name="AI_LIGHT_1",
            obj_type="TRENCH_LIGHT_FIELD_GUN_COMPANY_GERMAN_00",
            owner_id=ai_id,
            x=-1200.0,
            y=6200.0,
        ),
    ]
    if light_count > 1:
        light.append(
            w.add_artillery(
                name="AI_LIGHT_2",
                obj_type="COMPANY_ARTY_GERMAN_LIGHT_FIELD_GUN_00",
                owner_id=ai_id,
                x=1200.0,
                y=6200.0,
            )
        )
    return heavy, light


def _build_p222c_world(world_cls: Any, *, deployed_front: bool, preplace_wave: bool) -> _SceneHandles:
    spec = BaseWorldSpec(
        is_campaign=True,
        is_human_attacker=False,
        instance_name="FAR_20X25_MAP_02_000_ALLIED_1916",
        techs=TECHS_1916,
        ai_currency=500.0,
        ai_attrs={"InfantryCompanyCount": 12, "InfantryCompanyGermanCount": 12},
    )
    w, human, ai, ai_hq, en_hq = _create_base_world(world_cls, spec)
    _add_cp(w, "CAPTURE_POINT_GERMAN_01_000", ai.id, (-3400.0, 3200.0), 51)
    _add_cp(w, "CAPTURE_POINT_GERMAN_02_000", ai.id, (3400.0, 3200.0), 52)
    cp_a = _add_cp(w, "CAPTURE_POINT_ALLIED_01_000", human.id, (-3400.0, -2000.0), 53)
    _add_cp(w, "CAPTURE_POINT_ALLIED_02_000", human.id, (3400.0, -2000.0), 54)

    t_gl = _add_basic_trench(w, "GERMAN_JUMP_LEFT", ai.id, (-3400.0, 2400.0), 61)
    t_gc = _add_basic_trench(w, "GERMAN_JUMP_CENTER", ai.id, (0.0, 2600.0), 62)
    t_gr = _add_basic_trench(w, "GERMAN_JUMP_RIGHT", ai.id, (3400.0, 2400.0), 63)
    w.connect_trenches(ai_hq.id, t_gc.id)
    w.connect_trenches(t_gc.id, t_gl.id)
    w.connect_trenches(t_gc.id, t_gr.id)

    tr_a_w = _add_basic_trench(w, "ALLIED_TRENCH_A_WEST", human.id, (-4100.0, -1300.0), 71)
    tr_a_e = _add_basic_trench(w, "ALLIED_TRENCH_A_EAST", human.id, (-2700.0, -1300.0), 72)
    tr_b_w = _add_basic_trench(w, "ALLIED_TRENCH_B_WEST", human.id, (2600.0, -1300.0), 73)
    tr_b_c = _add_basic_trench(w, "ALLIED_TRENCH_B_CENTER", human.id, (3500.0, -1300.0), 74)
    tr_b_e = _add_basic_trench(w, "ALLIED_TRENCH_B_EAST", human.id, (4300.0, -1600.0), 75)

    if deployed_front:
        for tr, cnt in ((tr_a_w, 2), (tr_a_e, 2), (tr_b_w, 2), (tr_b_c, 2), (tr_b_e, 1)):
            for _ in range(cnt):
                w.add_company(obj_type="COMPANY_INFANTRY_FRENCH", owner_id=human.id, x=tr.x, y=tr.y, trench_id=tr.id)
    else:
        for _ in range(3):
            w.add_company(
                obj_type="COMPANY_INFANTRY_FRENCH",
                owner_id=human.id,
                x=en_hq.x,
                y=en_hq.y,
                trench_id=en_hq.id,
            )

    ai_heavy, ai_light = _add_german_batteries(w, ai.id)
    ge_cos = (
        [
            w.add_company(
                obj_type="COMPANY_INFANTRY_GERMAN",
                owner_id=ai.id,
                x=-4200.0 + (i % P222C_HALF_WAVE_SPLIT) * 450.0,
                y=2400.0 + (i // P222C_HALF_WAVE_SPLIT) * 350.0,
            )
            for i in range(8)
        ]
        if preplace_wave
        else []
    )
    return _SceneHandles(
        world=w,
        ai_player=ai,
        human_player=human,
        ai_hq=ai_hq,
        enemy_hq=en_hq,
        ai_heavy_arty=ai_heavy,
        ai_light_arty=ai_light,
        enemy_wires=[],
        extras={"ge_cos": ge_cos, "tr_a_w": tr_a_w, "tr_a_e": tr_a_e, "cp_a": cp_a},
    )


def run_p222c_controlled(
    *,
    order_mode: str,
    suppress_both: bool = False,
    trenched: bool = True,
    runtime: SimRuntime | None = None,
) -> dict[str, Any]:
    """Run exact P222c 8-company wave + suppression barrages under controlled order modes."""
    rt = runtime or load_sim_runtime()
    h = _build_p222c_world(rt.world_cls, deployed_front=True, preplace_wave=True)
    w = h.world
    w.begin_battle_phase()
    tr_a_w, tr_a_e, cp_a = h.extras["tr_a_w"], h.extras["tr_a_e"], h.extras["cp_a"]
    fr_a = [
        o for o in w.objects.values() if o.owner_id == h.human_player.id and o.classification == "Company" and o.x < 0
    ]
    if not trenched:
        for fc in fr_a:
            w.exit_trench_physical(fc.id)

    # Match P222c barrage cadence: barrage 1 lands 4 s before the wave enters rifle range (21:42:20 vs 21:42:24).
    strikes = (
        [(bt, tx) for bt in (2.0, 32.0, 62.0) for tx in (tr_a_w.x, tr_a_e.x)]
        if suppress_both
        else [(2.0, tr_a_w.x), (78.0, tr_a_e.x), (152.0, tr_a_e.x)]
    )
    for bt, tx in strikes:
        w.schedule_area_strike(
            owner_id=h.ai_player.id,
            kind="UNIVERSAL_LIGHT_ARTILLERY_SUPPRESSION_BARRAGE_ABILITY_ITEM",
            x=tx,
            y=tr_a_w.y,
            delay_s=bt,
            radius=P222C_SUP_RADIUS,
            hp_damage=P222C_SUP_HP_BASE,
            morale_damage=P222C_SUP_MORALE_BASE,
            damage_type="Damage_Artillery",
            suppress_s=P222C_SUP_LOCK_S,
            affects_hq=True,
        )
    for idx, comp in enumerate(h.extras["ge_cos"]):
        if order_mode == "move_only":
            comp.order = rt.company_order_cls(kind="move", target_x=cp_a.x, target_y=cp_a.y)
        elif order_mode == "attack_order":
            tgt = fr_a[idx % len(fr_a)]
            comp.order = rt.company_order_cls(kind="attack", target_id=tgt.id, target_x=tgt.x, target_y=tgt.y)
        elif order_mode == "storm_trench":
            tr = tr_a_w if idx < P222C_HALF_WAVE_SPLIT else tr_a_e
            comp.order = rt.company_order_cls(kind="garrison", target_id=tr.id, target_x=tr.x, target_y=tr.y)
        else:
            raise ValueError(f"Unknown order_mode: {order_mode}")
    w.advance_physics(280.0, dt=0.5)
    m = dict(w.summarize_metrics())
    m["order_mode"] = order_mode
    return m


def run_p222c_lua(
    *,
    v2_lua: Path = REPO_LUA,
    stock_root: Path | None = None,
    seed: int = 22201,
    runtime: SimRuntime | None = None,
) -> dict[str, Any]:
    """Run full V2_BestAI_Tactical.lua on P222c (1916 Campaign attack)."""
    rt = runtime or load_sim_runtime()
    paths = configure_sim_paths(rt.paths_cls, v2_lua, stock_root)
    h = _build_p222c_world(rt.world_cls, deployed_front=True, preplace_wave=False)
    host = boot_v2_commander(h, rt, paths, seed=seed)
    call_offs = advance_tracking_call_offs(host, 287.0)
    m = dict(h.world.summarize_metrics())
    m["v2_call_offs"] = call_offs
    return m


def run_p222b_lua(
    *,
    v2_lua: Path = REPO_LUA,
    stock_root: Path | None = None,
    seed: int = 22202,
    runtime: SimRuntime | None = None,
) -> dict[str, Any]:
    """Run full V2_BestAI_Tactical.lua on P222b (1916 Campaign attack, undeployed defenders at HQ)."""
    rt = runtime or load_sim_runtime()
    paths = configure_sim_paths(rt.paths_cls, v2_lua, stock_root)
    h = _build_p222c_world(rt.world_cls, deployed_front=False, preplace_wave=False)
    host = boot_v2_commander(h, rt, paths, seed=seed)
    call_offs = advance_tracking_call_offs(host, 277.0)
    m = dict(h.world.summarize_metrics())
    m["v2_call_offs"] = call_offs
    return m


def _add_skirmish_cps_and_jump(w: Any, ai: Any, human: Any, ai_hq: Any) -> None:
    _add_cp(w, "CAPTURE_POINT_GERMAN_01_000", ai.id, (0.0, 3000.0), 51)
    _add_cp(w, "CAPTURE_POINT_ALLIED_01_000", human.id, (-2400.0, -2000.0), 53)
    _add_cp(w, "CAPTURE_POINT_ALLIED_02_000", human.id, (2400.0, -2000.0), 54)
    tg = _add_basic_trench(w, "GERMAN_JUMP_C", ai.id, (0.0, 2600.0), 61)
    w.connect_trenches(ai_hq.id, tg.id)


def _add_british_trenches(w: Any, human_id: int, slots: tuple[tuple[int, float, int], ...]) -> None:
    for tid, tx, cnt in slots:
        tr = _add_basic_trench(w, f"BRIT_TR_{tid}", human_id, (tx, -1400.0), tid)
        for _ in range(cnt):
            w.add_company(obj_type="COMPANY_INFANTRY_BRITISH", owner_id=human_id, x=tx, y=-1400.0, trench_id=tr.id)


def run_p221c_lua(
    *,
    v2_lua: Path = REPO_LUA,
    stock_root: Path | None = None,
    seed: int = 22101,
    runtime: SimRuntime | None = None,
) -> dict[str, Any]:
    """Run full V2_BestAI_Tactical.lua on P221c (Late-War Skirmish attack, 6 BR inf + 2 MkIV)."""
    rt = runtime or load_sim_runtime()
    paths = configure_sim_paths(rt.paths_cls, v2_lua, stock_root)
    spec = BaseWorldSpec(
        is_campaign=False,
        is_human_attacker=False,
        instance_name="V2_WAIST_00",
        techs=TECHS_LATE_WAR,
        ai_currency=550.0,
        ai_attrs={
            "InfantryCompanyCount": 14,
            "InfantryCompanyGermanCount": 8,
            "InfantryCompanyStormtrooperCount": 2,
            "EliteCompanyGermanCount": 4,
            "TankCompanyCount": 3,
            "TankCompanyGermanM4Count": 1,
            "TankCompanyGermanM4FCount": 1,
            "GermanLightTankCannonCount": 1,
        },
        human_attrs={
            "InfantryCompanyCount": 6,
            "InfantryCompanyBritishCount": 6,
            "TankCompanyCount": 2,
            "TankCompanyM4Count": 2,
        },
    )
    w, human, ai, ai_hq, en_hq = _create_base_world(rt.world_cls, spec)
    _add_skirmish_cps_and_jump(w, ai, human, ai_hq)
    _add_british_trenches(w, human.id, ((71, -2400.0, 2), (72, 0.0, 2), (73, 2400.0, 2)))
    w.add_company(obj_type="COMPANY_TANK_BRITISH_M4", owner_id=human.id, x=-600.0, y=-1100.0)
    w.add_company(obj_type="COMPANY_TANK_BRITISH_M4", owner_id=human.id, x=600.0, y=-1100.0)
    w.add_company(obj_type="COMPANY_TANK_GERMAN_M4_F", owner_id=ai.id, x=-400.0, y=2800.0)
    w.add_company(obj_type="COMPANY_TANK_GERMAN_LIGHT_C", owner_id=ai.id, x=400.0, y=2800.0)
    ai_heavy, ai_light = _add_german_batteries(w, ai.id)
    wires = [
        w.add_wire(
            name=f"RW_{k}", obj_type="GRID_PLACE_RAZORWIRE_00", owner_id=human.id, x=-2400.0 + k * 800.0, y=-600.0
        )
        for k in range(7)
    ]
    handles = _SceneHandles(w, ai, human, ai_hq, en_hq, ai_heavy, ai_light, wires, {})
    host = boot_v2_commander(handles, rt, paths, seed=seed)
    call_offs = advance_tracking_call_offs(host, 307.0)
    m = dict(w.summarize_metrics())
    m["v2_call_offs"] = call_offs
    return m


def _spawn_p220f_human_wave(w: Any, human_id: int, cp_z: Any, *, inf_count: int, company_order: Any) -> None:
    span = 2400.0 if inf_count > P222C_HALF_WAVE_SPLIT else 1800.0
    step = span / max(1, inf_count - 1)
    for i in range(inf_count):
        comp = w.add_company(
            obj_type="COMPANY_INFANTRY_BRITISH",
            owner_id=human_id,
            x=-span / 2.0 + i * step,
            y=-2200.0,
        )
        comp.order = company_order(kind="attack_move", target_x=cp_z.x, target_y=cp_z.y)
    for tx in (-480.0, 480.0):
        tk = w.add_company(obj_type="COMPANY_TANK_BRITISH_M4", owner_id=human_id, x=tx, y=-2000.0)
        tk.order = company_order(kind="attack_move", target_x=cp_z.x, target_y=cp_z.y)


def run_p220f_lua(
    *,
    v2_lua: Path = REPO_LUA,
    stock_root: Path | None = None,
    seed: int = 22001,
    runtime: SimRuntime | None = None,
) -> dict[str, Any]:
    """Run full V2_BestAI_Tactical.lua on P220f (Late-War Skirmish AI defence vs 2 British waves)."""
    rt = runtime or load_sim_runtime()
    paths = configure_sim_paths(rt.paths_cls, v2_lua, stock_root)
    spec = BaseWorldSpec(
        is_campaign=False,
        is_human_attacker=True,
        instance_name="V2_WAIST_00",
        techs=TECHS_LATE_WAR,
        ai_currency=900.0,
        ai_attrs={
            "InfantryCompanyCount": 20,
            "InfantryCompanyGermanCount": 14,
            "EliteCompanyGermanCount": 6,
            "TankCompanyCount": 2,
            "TankCompanyGermanM4FCount": 2,
        },
    )
    w, human, ai, ai_hq, en_hq = _create_base_world(rt.world_cls, spec)
    cp_z = _add_cp(w, "CAPTURE_POINT_GERMAN_01_000", ai.id, (0.0, 1800.0), 51)
    _add_cp(w, "CAPTURE_POINT_ALLIED_01_000", human.id, (0.0, -2400.0), 53)
    tr_z1 = _add_basic_trench(w, "GERMAN_Z_FWD_L", ai.id, (-700.0, 1400.0), 61)
    tr_z2 = _add_basic_trench(w, "GERMAN_Z_FWD_R", ai.id, (700.0, 1400.0), 62)
    tr_z3 = _add_basic_trench(w, "GERMAN_Z_REAR", ai.id, (0.0, 2800.0), 63)
    w.connect_trenches(ai_hq.id, tr_z3.id)
    w.connect_trenches(tr_z3.id, tr_z1.id)
    w.connect_trenches(tr_z3.id, tr_z2.id)
    for tr, ot in (
        (tr_z1, "COMPANY_INFANTRY_GERMAN_ELITE"),
        (tr_z1, "COMPANY_INFANTRY_GERMAN_GRENADIER"),
        (tr_z2, "COMPANY_INFANTRY_JAEGER_ELITE"),
        (tr_z2, "COMPANY_INFANTRY_GERMAN"),
        (tr_z3, "COMPANY_INFANTRY_GERMAN"),
        (tr_z3, "COMPANY_INFANTRY_GERMAN"),
    ):
        w.add_company(obj_type=ot, owner_id=ai.id, x=tr.x, y=tr.y, trench_id=tr.id)
    w.add_company(obj_type="COMPANY_TANK_GERMAN_M4_F", owner_id=ai.id, x=0.0, y=3200.0)
    # Match real P220f Late-War Skirmish razorwire belt in front of Z (10 segments in damage log).
    for k in range(5):
        w.add_wire(
            name=f"GERMAN_Z_RW_{k}",
            obj_type="GRID_PLACE_RAZORWIRE_00",
            owner_id=ai.id,
            x=-1000.0 + k * 500.0,
            y=900.0,
        )
    _spawn_p220f_human_wave(w, human.id, cp_z, inf_count=6, company_order=rt.company_order_cls)

    wave2 = {"done": False}

    def _spawn_wave2(ww: Any, _dt: float) -> None:
        if not wave2["done"] and ww.now >= P220F_WAVE2_TIME_S:
            wave2["done"] = True
            _spawn_p220f_human_wave(ww, human.id, cp_z, inf_count=4, company_order=rt.company_order_cls)

    w.add_physics_hook(_spawn_wave2)
    ai_heavy, ai_light = _add_german_batteries(w, ai.id, light_count=1)
    handles = _SceneHandles(w, ai, human, ai_hq, en_hq, ai_heavy, ai_light, [], {})
    host = boot_v2_commander(handles, rt, paths, seed=seed)
    host.advance_to(307.0, physics_dt=0.5)
    m = dict(w.summarize_metrics())
    m["z_held"] = cp_z.capture_owning_team == ai.team_id
    return m


def run_p223b_lua(
    *,
    v2_lua: Path = REPO_LUA,
    stock_root: Path | None = None,
    seed: int = 22302,
    duration_s: float = 680.0,
    runtime: SimRuntime | None = None,
) -> dict[str, Any]:
    """Run full V2_BestAI_Tactical.lua on P223b (Late-War Skirmish, 7 BR inf defending)."""
    rt = runtime or load_sim_runtime()
    paths = configure_sim_paths(rt.paths_cls, v2_lua, stock_root)
    spec = BaseWorldSpec(
        is_campaign=False,
        is_human_attacker=False,
        instance_name="V2_WAIST_00",
        techs=TECHS_LATE_WAR,
        ai_currency=750.0,
        ai_attrs={
            "InfantryCompanyCount": 18,
            "InfantryCompanyGermanCount": 6,
            "EliteCompanyGermanCount": 6,
            "InfantryCompanyStormtrooperCount": 2,
            "ConscriptCompanyGermanCount": 4,
            "TankCompanyCount": 3,
            "TankCompanyGermanM4Count": 1,
            "TankCompanyGermanM4FCount": 1,
            "TankCompanyGermanSturmpanzerwagenA7VCount": 1,
        },
        human_attrs={"InfantryCompanyCount": 7, "InfantryCompanyBritishCount": 7},
    )
    w, human, ai, ai_hq, en_hq = _create_base_world(rt.world_cls, spec)
    _add_skirmish_cps_and_jump(w, ai, human, ai_hq)
    _add_british_trenches(w, human.id, ((71, -2800.0, 2), (72, -1600.0, 2), (73, 1800.0, 2), (74, 2800.0, 1)))
    ai_heavy, ai_light = _add_german_batteries(w, ai.id)
    handles = _SceneHandles(w, ai, human, ai_hq, en_hq, ai_heavy, ai_light, [], {})
    host = boot_v2_commander(handles, rt, paths, seed=seed)
    battle_start_t = w.now
    first_dmg_s, first_co_s, call_offs = advance_tracking_first_contact(
        host, battle_start_t + duration_s, battle_start_t, step_s=1.0
    )
    m = dict(w.summarize_metrics())
    m["v2_call_offs"] = call_offs
    m["first_dmg_s"] = first_dmg_s
    m["first_calloff_s"] = first_co_s
    m["calloff_delay_s"] = None if (first_dmg_s is None or first_co_s is None) else round(first_co_s - first_dmg_s, 1)
    return m


def run_feint_demo(*, with_feint: bool, runtime: SimRuntime | None = None) -> dict[str, Any]:
    """Verify defender reserve shifting: feinting Left draws reserves so a Right main push fares better."""
    rt = runtime or load_sim_runtime()
    w = rt.world_cls(
        is_campaign=True,
        is_human_attacker=False,
        instance_name="V2_WAIST_00",
        difficulty=2,
        apply_stock_difficulty_cheats=False,
        always_visible=False,
        vision_radius=3600.0,
        enable_combat=True,
    )
    human = w.add_player(name="HUMAN_ALLIES", team_id=0, faction="Faction1", is_human=True, currency=800.0, obj_id=10)
    ai = w.add_player(name="AIPLAYER", team_id=1, faction="Faction2", is_human=False, currency=800.0, obj_id=11)
    cp_l = _add_cp(w, "CP_L", human.id, (-4200.0, -2000.0), 53)
    cp_r = _add_cp(w, "CP_R", human.id, (4200.0, -2000.0), 54)
    tr_l1 = _add_basic_trench(w, "TR_L1", human.id, (-4200.0, -1400.0), 71)
    tr_l2 = _add_basic_trench(w, "TR_L2", human.id, (-3500.0, -1800.0), 72)
    tr_r1 = _add_basic_trench(w, "TR_R1", human.id, (4200.0, -1400.0), 73)
    tr_r2 = _add_basic_trench(w, "TR_R2", human.id, (3500.0, -1800.0), 74)
    tr_res = _add_basic_trench(w, "TR_REAR_RES", human.id, (0.0, -2000.0), 75)
    w.add_company(obj_type="COMPANY_INFANTRY_FRENCH", owner_id=human.id, x=tr_l1.x, y=tr_l1.y, trench_id=tr_l1.id)
    w.add_company(obj_type="COMPANY_INFANTRY_FRENCH", owner_id=human.id, x=tr_r1.x, y=tr_r1.y, trench_id=tr_r1.id)
    for _ in range(2):
        w.add_company(
            obj_type="COMPANY_INFANTRY_FRENCH", owner_id=human.id, x=tr_res.x, y=tr_res.y, trench_id=tr_res.id
        )
    rt.scen_mod.attach_defender_reserve_shifter(
        w,
        defender_owner_id=human.id,
        attacker_owner_id=ai.id,
        sectors=[
            rt.scen_mod.DefenderSector("left", cp_l.x, cp_l.y, (tr_l1.id, tr_l2.id)),
            rt.scen_mod.DefenderSector("right", cp_r.x, cp_r.y, (tr_r1.id, tr_r2.id)),
        ],
        config=rt.scen_mod.ReserveShiftConfig(rear_trench_ids=(tr_res.id,)),
    )
    w.begin_battle_phase()
    feint_cos = [
        w.add_company(obj_type="COMPANY_INFANTRY_GERMAN", owner_id=ai.id, x=-4200.0 + i * 350.0, y=2400.0)
        for i in range(2)
    ]
    main_cos = [
        w.add_company(obj_type="COMPANY_INFANTRY_GERMAN", owner_id=ai.id, x=3850.0 + i * 220.0, y=2800.0)
        for i in range(4)
    ]
    if with_feint:
        for comp in feint_cos:
            comp.order = rt.company_order_cls(kind="move", target_x=comp.x, target_y=1950.0)
    main_launch_t = 20.0 if with_feint else 0.0
    if main_launch_t > 0.0:
        w.advance_physics(main_launch_t, dt=0.5)
    # Suppress Right front trench 6 s after main push launches so storming wave arrives under lockdown.
    w.schedule_area_strike(
        owner_id=ai.id,
        kind="UNIVERSAL_LIGHT_ARTILLERY_SUPPRESSION_BARRAGE_ABILITY_ITEM",
        x=tr_r1.x,
        y=tr_r1.y,
        delay_s=6.0,
        radius=900.0,
        hp_damage=P222C_SUP_HP_BASE,
        morale_damage=P222C_SUP_MORALE_BASE,
        damage_type="Damage_Artillery",
        suppress_s=P222C_SUP_LOCK_S,
    )
    for comp in main_cos:
        comp.order = rt.company_order_cls(kind="garrison", target_id=tr_r1.id, target_x=tr_r1.x, target_y=tr_r1.y)
    w.advance_physics(220.0 - main_launch_t, dt=0.5)
    m = dict(w.summarize_metrics())
    m["with_feint"] = with_feint
    m["right_defenders_left"] = sum(
        1
        for o in w.objects.values()
        if o.valid and o.owner_id == human.id and o.classification == "Company" and o.x > RIGHT_FLANK_X_MIN
    )
    return m


def _print_calibration_table(results: dict[str, Any], sim_commit: str) -> None:
    print(f"=== REAL-RUN CALIBRATION (sim={sim_commit}) ===")
    for run_id, bench in REAL_RUN_BENCHMARKS.items():
        print(
            f"  [REAL {run_id}] cps={bench.real_cps_captured} "
            f"ai_hp={bench.real_ai_hp_lost:7.1f} en_hp={bench.real_enemy_hp_lost:7.1f} "
            f"({bench.duration_s:.0f}s) | {bench.real_notes}"
        )
    for name, m in results.items():
        if not isinstance(m, dict):
            continue
        extra = f" z_held={m['z_held']}" if "z_held" in m else ""
        dt_co = f" dt_co={m['calloff_delay_s']}s" if m.get("calloff_delay_s") is not None else ""
        co = f" call_offs={m['v2_call_offs']}" if "v2_call_offs" in m else ""
        reinf = m.get("hq_reinforcements_spawned", 0)
        print(
            f"  {name:20s}: ai_hp={m['ai_hp_lost']:7.1f} ai_cos={m['ai_companies_lost']:2d} | "
            f"en_hp={m['enemy_hp_lost']:7.1f} en_cos={m['enemy_companies_lost']:2d} | "
            f"cps={m['cps_captured']} arty={m['artillery_shots_fired']} hq_reinf={reinf}{co}{dt_co}{extra}"
        )


def main(argv: list[str] | None = None, *, runtime: SimRuntime | None = None) -> None:
    """CLI entry point for real-run calibration and feint reserve-shift checks."""
    ap = argparse.ArgumentParser(description="Run real-run calibration suite (P222c, P221c, P220f, P222b, P223b).")
    ap.add_argument("--mode", choices=("all", "feint"), default="all")
    ap.add_argument("--v2-lua", type=Path, default=REPO_LUA)
    ap.add_argument("--stock-root", type=Path, default=None)
    ap.add_argument("--json-out", type=Path, default=None)
    args = ap.parse_args(argv)

    rt = runtime or load_sim_runtime()
    if args.mode == "feint":
        payload: dict[str, Any] = {
            "sim_commit": rt.sim_commit,
            "no_feint": run_feint_demo(with_feint=False, runtime=rt),
            "with_feint": run_feint_demo(with_feint=True, runtime=rt),
        }
        print(json.dumps(payload, indent=2))
    else:
        payload = {
            "sim_commit": rt.sim_commit,
            "P222c_move_only": run_p222c_controlled(order_mode="move_only", runtime=rt),
            "P222c_attack_order": run_p222c_controlled(order_mode="attack_order", runtime=rt),
            "P222c_storm_1sup": run_p222c_controlled(order_mode="storm_trench", runtime=rt),
            "P222c_storm_2sup": run_p222c_controlled(order_mode="storm_trench", suppress_both=True, runtime=rt),
            "P222c_open_move": run_p222c_controlled(order_mode="move_only", trenched=False, runtime=rt),
            "P222c_open_attack": run_p222c_controlled(order_mode="attack_order", trenched=False, runtime=rt),
            "P222c_lua": run_p222c_lua(v2_lua=args.v2_lua, stock_root=args.stock_root, runtime=rt),
            "P221c_lua": run_p221c_lua(v2_lua=args.v2_lua, stock_root=args.stock_root, runtime=rt),
            "P220f_lua": run_p220f_lua(v2_lua=args.v2_lua, stock_root=args.stock_root, runtime=rt),
            "P222b_lua": run_p222b_lua(v2_lua=args.v2_lua, stock_root=args.stock_root, runtime=rt),
            "P223b_lua": run_p223b_lua(v2_lua=args.v2_lua, stock_root=args.stock_root, runtime=rt),
        }
        _print_calibration_table(payload, rt.sim_commit)

    if args.json_out is not None:
        args.json_out.write_text(json.dumps(payload, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
