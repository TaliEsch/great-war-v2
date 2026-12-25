"""Real-run calibration cases (P222c, P221c, P220f, P222b) for the tactical battle simulator.

Helps in-game tests P222c, P222d, P221c, P220f, P222b, and P223a by locking
exact real-game evidence against both the frozen v1 baseline (`gq-sim-consolidate/work`)
and the calibrated `gq-sim-damage/work` simulator, plus a feint reserve-shift check.
"""

from __future__ import annotations

import argparse
import importlib
import json
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from .attack_ab import (
    DEFAULT_V10_SIM_WORK,
    DEFAULT_V11_SIM_WORK,
    REPO_LUA,
    bind_external_creation_hook,
    configure_sim_paths,
    ensure_sim_work_on_path,
    read_v2_called_off,
)

RIGHT_FLANK_X_MIN: float = 1000.0
P220F_WAVE2_TIME_S: float = 146.0
P222C_HALF_WAVE_SPLIT: int = 4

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
    """Observed real-game outcomes from play-evidence/<run>/log/."""

    run_id: str
    role: str
    duration_s: float
    real_cps_captured: int
    real_ai_soldiers_lost: int
    real_enemy_soldiers_lost: int
    real_notes: str


REAL_RUN_BENCHMARKS: dict[str, RealRunBenchmark] = {
    "P222c": RealRunBenchmark(
        run_id="P222c",
        role="1916 Campaign AI attack (CP A, 4 French inf in front trench, 9 deployed)",
        duration_s=280.0,
        real_cps_captured=0,
        real_ai_soldiers_lost=357,
        real_enemy_soldiers_lost=80,
        real_notes="0 German shots (MoveToLocation bug); 357 GE killed (~1785 HP); 80 FR killed by 3 sup barrages",
    ),
    "P221c": RealRunBenchmark(
        run_id="P221c",
        role="Late-War Skirmish AI attack (French Woods, 6 British inf + 2 MkIV holding)",
        duration_s=300.0,
        real_cps_captured=0,
        real_ai_soldiers_lost=488,
        real_enemy_soldiers_lost=217,
        real_notes="Rolling barrage 1176 hits (18 kills) + sup 241 hits; 488+ GE killed; GE inf shot tanks only",
    ),
    "P220f": RealRunBenchmark(
        run_id="P220f",
        role="Late-War Skirmish AI defence (French Woods, 2 British waves + 4 MkIV -> Z)",
        duration_s=300.0,
        real_cps_captured=0,
        real_ai_soldiers_lost=820,
        real_enemy_soldiers_lost=754,
        real_notes="Defence PASSED (Z & HQ held); Wave 1 wiped; 754 BR killed vs 820 GE killed (mostly MkIV tanks)",
    ),
    "P222b": RealRunBenchmark(
        run_id="P222b",
        role="1916 Campaign AI attack (undeployed defenders: 3 FR in far Command Trench)",
        duration_s=270.0,
        real_cps_captured=0,
        real_ai_soldiers_lost=0,
        real_enemy_soldiers_lost=0,
        real_notes="0 combat contact; 0 kills both sides (defenders not deployed on front CPs)",
    ),
}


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


def _resolve_classes(calibrated: bool) -> tuple[type, type, Path]:
    sim_work = DEFAULT_V11_SIM_WORK if calibrated else DEFAULT_V10_SIM_WORK
    ensure_sim_work_on_path(sim_work)
    world_mod = importlib.import_module("sim.attack.world")
    host_mod = importlib.import_module("sim.attack.host")
    return world_mod.BattlefieldWorld, host_mod.SimulationHost, sim_work


def _boot_v2(handles: _SceneHandles, host_cls: type, paths: Any, v2_lua: Path, seed: int) -> Any:
    runner_mod = importlib.import_module("sim.attack.attack_ab_runner")
    world = handles.world
    host = host_cls(world, paths=paths, seed=seed, extra_user_paths=[v2_lua])
    pg_game = host._pglua_cache["Libs.PGGame"]
    if "Create_Timer" not in pg_game:
        tlib = host._pglua_cache.get("Utils.Timers") or host._build_timers_lib()
        for fn_name in ("Create_Timer", "Start_Timer", "Stop_Timer", "Is_Timer_Active"):
            pg_game[fn_name] = tlib[fn_name]
    bind_external_creation_hook(world, host)
    host.boot_commander(v2_lua / "AI/V2_BestAI_Tactical.lua", ai_player_id=handles.ai_player.id)
    host.advance_to(5.05, physics_dt=0.5)
    if handles.ai_heavy_arty or handles.ai_light_arty or handles.enemy_wires:
        runner_mod._register_preplaced_attack_assets(host, handles)
    host.advance_to(7.0, physics_dt=0.5)
    host.start_battle_phase()
    return host


def _begin_direct_battle(world: Any) -> None:
    vars(world)["game_phase"] = "GAME_PHASE_TACTICAL_BATTLE"


def _advance_tracking_call_offs(host: Any, end_t: float, step_s: float = 5.0) -> int:
    call_offs = 0
    prev = False
    cur = host.world.now
    while cur < end_t:
        cur = min(end_t, cur + step_s)
        host.advance_to(cur, physics_dt=0.5)
        now_co = read_v2_called_off(host)
        if now_co and not prev:
            call_offs += 1
        prev = now_co
    return call_offs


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


def _create_base_world(
    world_cls: type,
    *,
    is_human_attacker: bool,
    instance_name: str,
    techs: tuple[str, ...],
    ai_cfg: tuple[float, dict[str, int]],
) -> tuple[Any, Any, Any, Any, Any]:
    w = world_cls(
        is_campaign=True,
        is_human_attacker=is_human_attacker,
        instance_name=instance_name,
        defender_region=32,
        front_age=17,
        front_battles=0,
        difficulty=2,
        apply_stock_difficulty_cheats=False,
        default_company_cost=10.0,
        always_visible=False,
        vision_radius=3400.0,
        enable_combat=True,
    )
    st = set(techs)
    human = w.add_player(
        name="HUMAN_ALLIES",
        team_id=0,
        faction="Faction1",
        is_human=True,
        currency=800.0,
        max_population=30,
        attributes={
            "InfantryCompanyCount": 20,
            "InfantryCompanyFrenchCount": 20,
            "InfantryCompanyBritishCount": 20,
            "TankCompanyCount": 6,
            "TankCompanyM4Count": 6,
        },
        states=st,
        obj_id=10,
    )
    ai_currency, ai_attrs = ai_cfg
    ai = w.add_player(
        name="AIPLAYER",
        team_id=1,
        faction="Faction2",
        is_human=False,
        currency=ai_currency,
        max_population=30,
        attributes=ai_attrs,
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


def _build_p222c_world(world_cls: type, *, deployed_front: bool, preplace_wave: bool) -> _SceneHandles:
    w, human, ai, ai_hq, en_hq = _create_base_world(
        world_cls,
        is_human_attacker=False,
        instance_name="FAR_20X25_MAP_02_000_ALLIED_1916",
        techs=TECHS_1916,
        ai_cfg=(500.0, {"InfantryCompanyCount": 12, "InfantryCompanyGermanCount": 12}),
    )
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
    *, order_mode: str, calibrated: bool, suppress_both: bool = False, trenched: bool = True
) -> dict[str, Any]:
    """Run exact P222c 8-company wave + suppression barrages under controlled order modes."""
    world_cls, _host_cls, sim_work = _resolve_classes(calibrated)
    configure_sim_paths(sim_work, REPO_LUA)
    company_order = importlib.import_module("sim.attack.world").CompanyOrder

    h = _build_p222c_world(world_cls, deployed_front=True, preplace_wave=True)
    w = h.world
    _begin_direct_battle(w)
    tr_a_w, tr_a_e, cp_a = h.extras["tr_a_w"], h.extras["tr_a_e"], h.extras["cp_a"]
    fr_a = [
        o for o in w.objects.values() if o.owner_id == h.human_player.id and o.classification == "Company" and o.x < 0
    ]
    if not trenched:
        for fc in fr_a:
            w.exit_trench_physical(fc.id)

    # Match P222c timing: barrage 1 lands 4 s before the wave enters rifle range (21:42:20 vs 21:42:24).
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
            radius=1200.0,
            hp_damage=22.0,
            morale_damage=40.0,
            damage_type="Damage_Artillery",
            suppress_s=11.0,
            affects_hq=True,
        )
    for idx, comp in enumerate(h.extras["ge_cos"]):
        if order_mode == "move_only":
            comp.order = company_order(kind="move", target_x=cp_a.x, target_y=cp_a.y)
        elif order_mode == "attack_order":
            tgt = fr_a[idx % len(fr_a)]
            comp.order = company_order(kind="attack", target_id=tgt.id, target_x=tgt.x, target_y=tgt.y)
        elif order_mode == "storm_trench":
            tr = tr_a_w if idx < P222C_HALF_WAVE_SPLIT else tr_a_e
            comp.order = company_order(kind="garrison", target_id=tr.id, target_x=tr.x, target_y=tr.y)
        else:
            raise ValueError(f"Unknown order_mode: {order_mode}")
    for _ in range(560):
        w.timers.now += 0.5
        w.step_physics(0.5)
    m = dict(w.summarize_metrics())
    m["order_mode"] = order_mode
    return m


def run_p222c_lua(*, calibrated: bool, v2_lua: Path = REPO_LUA, seed: int = 22201) -> dict[str, Any]:
    """Run full V2_BestAI_Tactical.lua on P222c."""
    world_cls, host_cls, sim_work = _resolve_classes(calibrated)
    paths = configure_sim_paths(sim_work, v2_lua)
    h = _build_p222c_world(world_cls, deployed_front=True, preplace_wave=False)
    host = _boot_v2(h, host_cls, paths, v2_lua, seed)
    call_offs = _advance_tracking_call_offs(host, 287.0)
    m = dict(h.world.summarize_metrics())
    m["v2_call_offs"] = call_offs
    return m


def run_p222b_lua(*, calibrated: bool, v2_lua: Path = REPO_LUA, seed: int = 22202) -> dict[str, Any]:
    """Run full V2_BestAI_Tactical.lua on P222b (undeployed defenders at far HQ)."""
    world_cls, host_cls, sim_work = _resolve_classes(calibrated)
    paths = configure_sim_paths(sim_work, v2_lua)
    h = _build_p222c_world(world_cls, deployed_front=False, preplace_wave=False)
    host = _boot_v2(h, host_cls, paths, v2_lua, seed)
    call_offs = _advance_tracking_call_offs(host, 277.0)
    m = dict(h.world.summarize_metrics())
    m["v2_call_offs"] = call_offs
    return m


def run_p221c_lua(*, calibrated: bool, v2_lua: Path = REPO_LUA, seed: int = 22101) -> dict[str, Any]:
    """Run full V2_BestAI_Tactical.lua on P221c (Late-War Skirmish, 6 BR inf + 2 MkIV holding)."""
    world_cls, host_cls, sim_work = _resolve_classes(calibrated)
    paths = configure_sim_paths(sim_work, v2_lua)
    w, human, ai, ai_hq, en_hq = _create_base_world(
        world_cls,
        is_human_attacker=False,
        instance_name="V2_WAIST_00",
        techs=TECHS_LATE_WAR,
        ai_cfg=(
            550.0,
            {
                "InfantryCompanyCount": 14,
                "InfantryCompanyGermanCount": 8,
                "InfantryCompanyStormtrooperCount": 2,
                "EliteCompanyGermanCount": 4,
                "TankCompanyCount": 3,
                "TankCompanyGermanM4Count": 1,
                "TankCompanyGermanM4FCount": 1,
                "GermanLightTankCannonCount": 1,
            },
        ),
    )
    _add_cp(w, "CAPTURE_POINT_GERMAN_01_000", ai.id, (0.0, 3000.0), 51)
    _add_cp(w, "CAPTURE_POINT_ALLIED_01_000", human.id, (-2400.0, -2000.0), 53)
    _add_cp(w, "CAPTURE_POINT_ALLIED_02_000", human.id, (2400.0, -2000.0), 54)
    tg = _add_basic_trench(w, "GERMAN_JUMP_C", ai.id, (0.0, 2600.0), 61)
    w.connect_trenches(ai_hq.id, tg.id)
    for tid, tx in ((71, -2400.0), (72, 0.0), (73, 2400.0)):
        tr = _add_basic_trench(w, f"BRIT_TR_{tid}", human.id, (tx, -1400.0), tid)
        for _ in range(2):
            w.add_company(obj_type="COMPANY_INFANTRY_BRITISH", owner_id=human.id, x=tx, y=-1400.0, trench_id=tr.id)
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
    host = _boot_v2(handles, host_cls, paths, v2_lua, seed)
    call_offs = _advance_tracking_call_offs(host, 307.0)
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
        comp.order = company_order(kind="move", target_x=cp_z.x, target_y=cp_z.y)
    for tx in (-480.0, 480.0):
        tk = w.add_company(obj_type="COMPANY_TANK_BRITISH_M4", owner_id=human_id, x=tx, y=-2000.0)
        tk.order = company_order(kind="move", target_x=cp_z.x, target_y=cp_z.y)


def run_p220f_lua(*, calibrated: bool, v2_lua: Path = REPO_LUA, seed: int = 22001) -> dict[str, Any]:
    """Run full V2_BestAI_Tactical.lua on P220f (AI defence vs 2 British waves + 4 MkIV tanks)."""
    world_cls, host_cls, sim_work = _resolve_classes(calibrated)
    paths = configure_sim_paths(sim_work, v2_lua)
    company_order = importlib.import_module("sim.attack.world").CompanyOrder

    w, human, ai, ai_hq, en_hq = _create_base_world(
        world_cls,
        is_human_attacker=True,
        instance_name="V2_WAIST_00",
        techs=TECHS_LATE_WAR,
        ai_cfg=(
            900.0,
            {
                "InfantryCompanyCount": 20,
                "InfantryCompanyGermanCount": 14,
                "EliteCompanyGermanCount": 6,
                "TankCompanyCount": 2,
                "TankCompanyGermanM4FCount": 2,
            },
        ),
    )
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
        (tr_z1, "COMPANY_INFANTRY_GERMAN"),
        (tr_z2, "COMPANY_INFANTRY_JAEGER_ELITE"),
        (tr_z2, "COMPANY_INFANTRY_GERMAN"),
        (tr_z3, "COMPANY_INFANTRY_GERMAN"),
        (tr_z3, "COMPANY_INFANTRY_GERMAN"),
    ):
        w.add_company(obj_type=ot, owner_id=ai.id, x=tr.x, y=tr.y, trench_id=tr.id)
    w.add_company(obj_type="COMPANY_TANK_GERMAN_M4_F", owner_id=ai.id, x=0.0, y=3200.0)
    _spawn_p220f_human_wave(w, human.id, cp_z, inf_count=6, company_order=company_order)

    wave2 = {"done": False}

    def _spawn_wave2(ww: Any, _dt: float) -> None:
        if not wave2["done"] and ww.now >= P220F_WAVE2_TIME_S:
            wave2["done"] = True
            _spawn_p220f_human_wave(ww, human.id, cp_z, inf_count=4, company_order=company_order)

    w.add_physics_hook(_spawn_wave2)
    ai_heavy, ai_light = _add_german_batteries(w, ai.id, light_count=1)
    handles = _SceneHandles(w, ai, human, ai_hq, en_hq, ai_heavy, ai_light, [], {})
    host = _boot_v2(handles, host_cls, paths, v2_lua, seed)
    host.advance_to(307.0, physics_dt=0.5)
    m = dict(w.summarize_metrics())
    m["z_held"] = cp_z.capture_owning_team == ai.team_id
    return m


def run_feint_demo(*, with_feint: bool) -> dict[str, Any]:
    """Verify defender reserve shifting: feinting Left draws reserves so a Right main push fares better."""
    world_cls, _host_cls, sim_work = _resolve_classes(calibrated=True)
    configure_sim_paths(sim_work, REPO_LUA)
    company_order = importlib.import_module("sim.attack.world").CompanyOrder
    scen_mod = importlib.import_module("sim.attack.attack_scenarios")

    w = world_cls(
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
    scen_mod.attach_defender_reserve_shifter(
        w,
        defender_owner_id=human.id,
        attacker_owner_id=ai.id,
        sectors=[
            scen_mod.DefenderSector("left", cp_l.x, cp_l.y, (tr_l1.id, tr_l2.id)),
            scen_mod.DefenderSector("right", cp_r.x, cp_r.y, (tr_r1.id, tr_r2.id)),
        ],
        config=scen_mod.ReserveShiftConfig(rear_trench_ids=(tr_res.id,)),
    )
    _begin_direct_battle(w)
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
            comp.order = company_order(kind="move", target_x=comp.x, target_y=1950.0)
    main_launch_t = 20.0 if with_feint else 0.0
    launched = False
    for _ in range(440):
        w.timers.now += 0.5
        if not launched and w.now >= main_launch_t:
            launched = True
            w.schedule_area_strike(
                owner_id=ai.id,
                kind="UNIVERSAL_LIGHT_ARTILLERY_SUPPRESSION_BARRAGE_ABILITY_ITEM",
                x=tr_r1.x,
                y=tr_r1.y,
                delay_s=6.0,
                radius=900.0,
                hp_damage=22.0,
                morale_damage=40.0,
                damage_type="Damage_Artillery",
                suppress_s=11.0,
            )
            for comp in main_cos:
                comp.order = company_order(kind="garrison", target_id=tr_r1.id, target_x=tr_r1.x, target_y=tr_r1.y)
        w.step_physics(0.5)
    m = dict(w.summarize_metrics())
    m["with_feint"] = with_feint
    m["right_defenders_left"] = sum(
        1
        for o in w.objects.values()
        if o.valid and o.owner_id == human.id and o.classification == "Company" and o.x > RIGHT_FLANK_X_MIN
    )
    return m


def main() -> None:
    """CLI entry point for before/after real-run calibration and feint checks."""
    ap = argparse.ArgumentParser(description="Run real-run calibration suite (P222c, P221c, P220f, P222b).")
    ap.add_argument("--mode", choices=("before", "after", "feint"), default="after")
    ap.add_argument("--json-out", type=Path, default=None)
    args = ap.parse_args()

    if args.mode == "feint":
        res = {"no_feint": run_feint_demo(with_feint=False), "with_feint": run_feint_demo(with_feint=True)}
        print(json.dumps(res, indent=2))
        return

    cal = args.mode == "after"
    results = {
        "mode": args.mode,
        "P222c_move_only": run_p222c_controlled(order_mode="move_only", calibrated=cal),
        "P222c_attack_order": run_p222c_controlled(order_mode="attack_order", calibrated=cal),
        "P222c_storm_1sup": run_p222c_controlled(order_mode="storm_trench", calibrated=cal),
        "P222c_storm_2sup": run_p222c_controlled(order_mode="storm_trench", calibrated=cal, suppress_both=True),
        "P222c_open_move": run_p222c_controlled(order_mode="move_only", calibrated=cal, trenched=False),
        "P222c_open_attack": run_p222c_controlled(order_mode="attack_order", calibrated=cal, trenched=False),
        "P222c_lua": run_p222c_lua(calibrated=cal),
        "P221c_lua": run_p221c_lua(calibrated=cal),
        "P220f_lua": run_p220f_lua(calibrated=cal),
        "P222b_lua": run_p222b_lua(calibrated=cal),
    }
    print(f"=== REAL-RUN CALIBRATION ({args.mode.upper()}) ===")
    for run_id, bench in REAL_RUN_BENCHMARKS.items():
        print(
            f"  [REAL {run_id}] cps={bench.real_cps_captured} "
            f"ai_soldiers={bench.real_ai_soldiers_lost} en_soldiers={bench.real_enemy_soldiers_lost} "
            f"| {bench.real_notes}"
        )
    for name, m in results.items():
        if not isinstance(m, dict):
            continue
        extra = f" z_held={m['z_held']}" if "z_held" in m else ""
        co = f" call_offs={m['v2_call_offs']}" if "v2_call_offs" in m else ""
        reinf = m.get("hq_reinforcements_spawned", 0)
        print(
            f"  {name:20s}: ai_hp={m['ai_hp_lost']:7.1f} ai_cos={m['ai_companies_lost']:2d} | "
            f"en_hp={m['enemy_hp_lost']:7.1f} en_cos={m['enemy_companies_lost']:2d} | "
            f"cps={m['cps_captured']} arty={m['artillery_shots_fired']} hq_reinf={reinf}{co}{extra}"
        )
    if args.json_out is not None:
        args.json_out.write_text(json.dumps(results, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
