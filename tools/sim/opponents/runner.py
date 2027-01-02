"""Fair real-map opponent battle runner on Range's corrected simulator (`sim_truth`)."""

from __future__ import annotations

import argparse
import concurrent.futures
import importlib
import json
import math
import os
import random
import statistics
import time
from collections import defaultdict
from dataclasses import dataclass, replace
from pathlib import Path
from typing import Any

from .. import attack_ab, earthworks, real_maps, sim_truth, stock_ai, tech_levels, weapons
from .api import (
    DAILY_FIVE,
    DEFAULT_TRENCH_CAP,
    EPS,
    LEVEL_SUPPLY,
    MIN_TWO_CO,
    REAL_MAPS,
    TECH_LEVELS,
    BaseOpponent,
    OpponentAPI,
    Role,
    SideContext,
    apply_trench_capacity,
    clamp,
    install_forest_hiding,
    is_firing_trench_type,
    make_fair_host,
)
from .attackers import ATTACKER_CLASSES
from .defenders import DEFENDER_CLASSES

ALL_OPPONENT_CLASSES: tuple[type[BaseOpponent], ...] = (*ATTACKER_CLASSES, *DEFENDER_CLASSES)
OPPONENTS: dict[str, type[BaseOpponent]] = {cls.name: cls for cls in ALL_OPPONENT_CLASSES}
OPPONENT_NAMES: tuple[str, ...] = tuple(OPPONENTS.keys())
LEVEL_BASE_SEEDS: dict[str, int] = {
    "early": 19150422,
    "middle": 19160701,
    "late": 19180321,
    "uneven_atk": 19180808,
    "uneven_def": 19150925,
}
V2_GARRISON_COUNT = 16
STEP_DT_S = 0.5
OPP_STEP_S = 2.0
PREBATTLE_DIG_T = 2.0
PREBATTLE_REG_T = 5.5
PREBATTLE_END_T = 7.0
HQ_CAPTURE_RADIUS_U = 1100.0
HQ_CAPTURE_RATE = 4.5
DECISIVE_FLAG_FRAC = 0.6
ATT_WIN_HP_RATIO = 0.85
DEF_WIN_HP_RATIO = 1.35
DEF_CLEAN_HP_RATIO = 2.0
BLED_MARGIN = 4
CHECKPOINT_EVERY = 20
TEMPLATE_Y_CUTOFF = 1200.0


def list_opponents(role: Role | None = None) -> tuple[str, ...]:
    if role is None:
        return OPPONENT_NAMES
    return tuple(name for name, cls in OPPONENTS.items() if cls.role == role)


def make_opponent(name: str) -> BaseOpponent:
    if name in OPPONENTS:
        return OPPONENTS[name]()
    norm = name.strip().lower()
    for cls in ALL_OPPONENT_CLASSES:
        if cls.display_name.lower() == norm:
            return cls()
    msg = f"Unknown opponent {name!r}; valid names: {OPPONENT_NAMES}"
    raise KeyError(msg)


@dataclass(frozen=True)
class BattleConfig:
    """Configuration for one fair opponent battle."""

    opponent_name: str
    tech_level: str = "middle"
    map_id: str = "provins-d2"
    seed: int = 19160701
    v2_faction: str = "Faction1"
    v2_cmd: str = "old"
    duration_s: float = 480.0
    enable_forest_hiding: bool = True
    trench_max_occupation: int = DEFAULT_TRENCH_CAP
    maps_dir: Path = real_maps.MAPS_DIR


@dataclass(frozen=True)
class BattleResult:
    """Full telemetry and fairness outcome for one opponent battle."""

    opponent: str
    display_name: str
    source: str
    red_team_ids: tuple[int, ...]
    opponent_role: Role
    v2_role: Role
    v2_cmd: str
    boot_kind: str
    tech_level: str
    map_id: str
    seed: int
    v2_faction: str
    verdict: str
    defender_flags_held: int
    defender_flags_total: int
    attacker_flags_held: int
    attacker_flags_total: int
    flags_retaken: int
    hq_captured: bool
    v2_companies_lost: int
    opp_companies_lost: int
    v2_hp_lost: float
    opp_hp_lost: float
    v2_supply_start: float
    opp_supply_start: float
    v2_supply_spent: float
    opp_supply_spent: float
    v2_in_trench_pct: float
    opp_in_trench_pct: float
    opp_in_woods_pct: float
    v2_double_stacked_peak: int
    opp_double_stacked_peak: int
    first_flag_fall_s: float | None
    fog_checks: int
    lua_errors: int
    proof_ok: bool
    proof_detail: str
    moment_wrong: str
    elapsed_wall_s: float
    forest_hiding: bool
    trench_max_occupation: int

    def to_dict(self) -> dict[str, Any]:
        return {
            "opponent": self.opponent,
            "display_name": self.display_name,
            "source": self.source,
            "red_team_ids": self.red_team_ids,
            "opponent_role": self.opponent_role,
            "v2_role": self.v2_role,
            "v2_cmd": self.v2_cmd,
            "boot_kind": self.boot_kind,
            "tech_level": self.tech_level,
            "map_id": self.map_id,
            "seed": self.seed,
            "v2_faction": self.v2_faction,
            "verdict": self.verdict,
            "defender_flags_held": self.defender_flags_held,
            "defender_flags_total": self.defender_flags_total,
            "attacker_flags_held": self.attacker_flags_held,
            "attacker_flags_total": self.attacker_flags_total,
            "flags_retaken": self.flags_retaken,
            "hq_captured": self.hq_captured,
            "v2_companies_lost": self.v2_companies_lost,
            "opp_companies_lost": self.opp_companies_lost,
            "v2_hp_lost": self.v2_hp_lost,
            "opp_hp_lost": self.opp_hp_lost,
            "v2_supply_start": self.v2_supply_start,
            "opp_supply_start": self.opp_supply_start,
            "v2_supply_spent": self.v2_supply_spent,
            "opp_supply_spent": self.opp_supply_spent,
            "v2_in_trench_pct": self.v2_in_trench_pct,
            "opp_in_trench_pct": self.opp_in_trench_pct,
            "opp_in_woods_pct": self.opp_in_woods_pct,
            "v2_double_stacked_peak": self.v2_double_stacked_peak,
            "opp_double_stacked_peak": self.opp_double_stacked_peak,
            "first_flag_fall_s": self.first_flag_fall_s,
            "fog_checks": self.fog_checks,
            "lua_errors": self.lua_errors,
            "proof_ok": self.proof_ok,
            "proof_detail": self.proof_detail,
            "moment_wrong": self.moment_wrong,
            "elapsed_wall_s": self.elapsed_wall_s,
            "forest_hiding": self.forest_hiding,
            "trench_max_occupation": self.trench_max_occupation,
        }


def make_unit_attrs(fac: str, prof: tech_levels.SideTechProfile) -> dict[str, float]:
    reg = 24
    stm = max(prof.stormtroopers, MIN_TWO_CO if prof.name == "middle" else 0)
    tnk, aw = prof.tanks, prof.air_wings
    if fac == "Faction1":
        return {
            "InfantryCompanyCount": float(reg + stm),
            "InfantryCompanyFrenchCount": float(reg),
            "InfantryCompanyBritishCount": float(reg // 2),
            "InfantryCompanyFrenchEliteCount": float(stm),
            "TankCompanyCount": float(tnk),
            "TankCompanyBritishMkIVCount": float(tnk),
            "TankCompanyBritishM4Count": float(tnk),
            "AircraftWingFrenchCount": float(aw),
            "AircraftWingBritishCount": float(aw),
        }
    return {
        "InfantryCompanyCount": float(reg + stm),
        "InfantryCompanyGermanCount": float(reg),
        "InfantryCompanyStormtrooperCount": float(stm),
        "TankCompanyCount": float(tnk),
        "TankCompanyGermanM4Count": float(tnk),
        "AircraftWingGermanCount": float(aw),
    }


def _ensure_cp_count(world: Any, cps: list[Any], needed: int, owner: Any, prefix: str) -> list[Any]:
    out = list(cps)
    while len(out) < needed:
        idx = len(out) + 1
        out.append(
            world.add_trench(
                name=f"{prefix}_{idx:02d}",
                obj_type="CAPTURE_POINT",
                owner_id=owner.id,
                x=0.0,
                y=0.0,
                max_occupation=0,
                is_capture_point=True,
                states=set(),
            )
        )
    return out


def _deploy_v2_defender_garrison(world: Any, host: Any, v2_pl: Any, hq: Any, paths: Any) -> None:
    trenches = sorted(
        [
            o
            for o in world.objects.values()
            if o.valid
            and o.owner_id == v2_pl.id
            and o.classification == "Building"
            and is_firing_trench_type(o.obj_type)
            and o.max_occupation > 0
        ],
        key=lambda o: -abs(o.y - hq.y),
    )
    if not trenches:
        return
    xml_mod = importlib.import_module("sim.core.xml_data")
    rules_mod = importlib.import_module("sim.core.combat_rules")
    inf = "COMPANY_INFANTRY_FRENCH" if v2_pl.faction == "Faction1" else "COMPANY_INFANTRY_GERMAN"
    cost = xml_mod.lookup_company_price(
        inf, pre_battle=True, default_cost=5.0, xml_root=getattr(paths, "modtools_xml", None)
    )
    deployed = 0
    for tr in trenches[::2] + trenches[1::2] + trenches[::2]:
        if deployed >= V2_GARRISON_COUNT or v2_pl.population >= v2_pl.max_population or v2_pl.currency < cost:
            break
        if world.get_trench_occupation(tr.id, v2_pl.id) >= tr.max_occupation:
            continue
        ok, _, _ = rules_mod.check_and_consume_unit_pool(v2_pl.attributes, inf, v2_pl.faction, consume=True)
        if not ok:
            break
        v2_pl.currency -= cost
        comp = world.add_company(obj_type=inf, owner_id=v2_pl.id, x=tr.x, y=tr.y, trench_id=tr.id, add_population=True)
        host.emit_global_signal("ServerObjectCreationEvent", {"ObjectID": comp.id, "Object": host.ref(comp.id)})
        world.sync_terrain_regions([comp.id])
        deployed += 1


def _filter_template_for_side(rows: list[dict[str, Any]] | None, *, is_north: bool) -> list[dict[str, Any]] | None:
    if not rows:
        return None
    kept = [
        r
        for r in rows
        if (
            float(r["Position"]["Y"]) >= TEMPLATE_Y_CUTOFF
            if is_north
            else float(r["Position"]["Y"]) <= -TEMPLATE_Y_CUTOFF
        )
    ]
    return kept or None


def _spawn_baseline_assets(
    w: Any, bmap: real_maps.BattlefieldMap, pl: Any, prof: tech_levels.SideTechProfile, *, is_north: bool
) -> tuple[list[Any], list[Any], Any | None]:
    (xmin, ymin), (xmax, ymax) = bmap.bounds_xy
    allies = pl.faction == "Faction1"
    h_ot = "COMPANY_ARTY_BRITISH_BL60" if allies else "COMPANY_ARTY_GERMAN_HOWITZER_00"
    l_ot = "COMPANY_ARTY_FRENCH_75" if allies else "COMPANY_ARTY_GERMAN_LIGHT_FIELD_GUN_00"
    y_h = clamp(8800.0 if is_north else -8800.0, ymin + 1000.0, ymax - 1000.0)
    y_l = clamp(7800.0 if is_north else -7800.0, ymin + 1500.0, ymax - 1500.0)
    heavies = [
        w.add_artillery(
            name=f"{pl.name}_HEAVY_{i + 1}",
            obj_type=h_ot,
            owner_id=pl.id,
            x=clamp(-2600.0 + i * 5200.0, xmin + 1200.0, xmax - 1200.0),
            y=y_h,
        )
        for i in range(MIN_TWO_CO)
    ]
    lights = [
        w.add_artillery(
            name=f"{pl.name}_LIGHT_{i + 1}",
            obj_type=l_ot,
            owner_id=pl.id,
            x=clamp(-3600.0 + i * 7200.0, xmin + 1200.0, xmax - 1200.0),
            y=y_l,
        )
        for i in range(MIN_TWO_CO)
    ]
    bal = None
    if prof.has_balloon:
        hq_pos = bmap.north_hq if is_north else bmap.south_hq
        bal = w.add_balloon(
            name=f"{pl.name}_BALLOON",
            obj_type="STRUCTURE_OBSERVATION_BALLOON_ALLIES" if allies else "STRUCTURE_OBSERVATION_BALLOON_CP",
            owner_id=pl.id,
            x=clamp(hq_pos[0] + (1800.0 if is_north else -1800.0), xmin + 1500.0, xmax - 1500.0),
            y=clamp(5200.0 if is_north else -5200.0, ymin + 1500.0, ymax - 1500.0),
            deployed=True,
        )
    return heavies, lights, bal


def _boot_v2_commander(rt: Any, w: Any, paths: Any, cfg: BattleConfig, side: tuple[Any, Role]) -> tuple[Any, str]:
    v2_pl, v2_role = side
    strategy_router = getattr(getattr(rt, "runner_mod", None), "STRATEGY_ROUTER", None)
    use_lua_stock = bool(cfg.v2_cmd == "stock" and strategy_router is not None and getattr(paths, "modtools_lua", None))
    host_kw: dict[str, Any] = {
        "paths": paths,
        "seed": cfg.seed,
        "extra_user_paths": [paths.v2_lua],
        "trench_max_occupation": cfg.trench_max_occupation,
    }
    if use_lua_stock:
        host_kw["virtual_user_modules"] = {"V2_ActiveStrategy": {"id": "stock", "params": {}}}
    host = make_fair_host(rt, w, **host_kw)
    w.set_external_creation_hook(
        lambda oid: host.emit_global_signal("ServerObjectCreationEvent", {"ObjectID": oid, "Object": host.ref(oid)})
    )
    if cfg.v2_cmd == "stock" and use_lua_stock:
        host.boot_commander(strategy_router, ai_player_id=v2_pl.id)
        return host, "stock_lua"
    if cfg.v2_cmd == "stock":
        stock_ai.install_stock_ai(w, v2_pl, role=("attack" if v2_role == "attacker" else "defend"), seed=cfg.seed)
        return host, "stock_python"
    entry = (
        paths.v2_lua / "AI/Commander/V2_BattleCmd_Entry.lua"
        if cfg.v2_cmd == "new"
        else paths.v2_lua / "AI/V2_BestAI_Tactical.lua"
    )
    host.boot_commander(entry, ai_player_id=v2_pl.id)
    return host, ("v2_new" if cfg.v2_cmd == "new" else "v2_old")


def _build_clean_world(
    rt: Any, cfg: BattleConfig, opp: BaseOpponent, bmap: real_maps.BattlefieldMap, paths: Any
) -> dict[str, Any]:
    opp_role: Role = opp.role
    v2_role: Role = "defender" if opp_role == "attacker" else "attacker"
    atk_prof, def_prof = tech_levels.resolve_pair(cfg.tech_level)
    starting_supply = float(LEVEL_SUPPLY[cfg.tech_level])
    opp_fac = "Faction1" if cfg.v2_faction == "Faction2" else "Faction2"
    att_fac = opp_fac if opp_role == "attacker" else cfg.v2_faction
    def_fac = cfg.v2_faction if opp_role == "attacker" else opp_fac
    spec = rt.scen_mod.AttackScenarioSpec(
        scenario_id=f"{opp.name}_{cfg.tech_level}_{cfg.map_id}_{cfg.v2_faction}_{cfg.seed}",
        seed=cfg.seed,
        archetype="fortified_wire_belt",
        battle_duration_s=cfg.duration_s,
        prebattle_offset_s=1.0,
        ai_currency=starting_supply,
        ai_regular_stock=24,
        ai_stormtrooper_stock=atk_prof.stormtroopers,
        ai_tank_stock=atk_prof.tanks,
        ai_heavy_arty_count=2,
        ai_light_arty_count=2,
        has_ai_balloon=atk_prof.has_balloon,
        has_late_war_tech=(atk_prof.name == "late"),
        weak_flank="none",
        wire_density="light",
        use_razorwire=(def_prof.name == "late"),
        concrete_turrets=(def_prof.name == "late"),
        has_at_turret=(def_prof.name != "early"),
        has_decoy_rear_turret=False,
        enemy_air_missions=False,
        enemy_arty_interval_s=1e9,
        always_visible=False,
        vision_radius=3200.0,
        ai_air_wings=atk_prof.air_wings,
        human_air_wings=def_prof.air_wings,
        ai_researched_techs=atk_prof.techs,
        enemy_researched_techs=def_prof.techs,
        ai_faction=att_fac,
    )
    h = rt.scen_mod.build_attack_world(
        spec, difficulty=2, apply_stock_difficulty_cheats=False, enable_reserve_shift=False
    )
    w = h.world
    w._physics_hooks = []
    w.always_visible = False
    w.enforce_trench_target_filters = True
    att_pl, def_pl = h.ai_player, h.human_player
    h.ai_cps = _ensure_cp_count(w, h.ai_cps, len(bmap.north_flags), att_pl, "CP_NORTH")
    h.enemy_cps = _ensure_cp_count(w, h.enemy_cps, len(bmap.south_flags), def_pl, "CP_SOUTH")
    templates = real_maps.apply_real_map(
        h, bmap, modtools_lua=getattr(paths, "modtools_lua", None), duel=True, variant=abs(cfg.seed) % 3
    )
    install_forest_hiding(w, bmap, enabled=cfg.enable_forest_hiding)
    for o in list(w.objects.values()):
        if o.classification == "Building" and not ("HQ" in o.states or "CapturePoint" in o.states):
            for c in list(o.occupants):
                w.exit_trench_physical(c)
            w.kill_object(o.id, count_as_loss=False)
            del w.objects[o.id]
        elif o.classification == "Company":
            w.kill_object(o.id, count_as_loss=False)
            del w.objects[o.id]
    for pl, fac, prof in ((att_pl, att_fac, atk_prof), (def_pl, def_fac, def_prof)):
        pl.population = 0
        pl.currency = starting_supply
        tech_levels.apply_side_techs(pl, prof)
        pl.attributes = make_unit_attrs(fac, prof)
    apply_trench_capacity(h.ai_hq, cfg.trench_max_occupation)
    apply_trench_capacity(h.enemy_hq, cfg.trench_max_occupation)
    att_assets = _spawn_baseline_assets(w, bmap, att_pl, atk_prof, is_north=True)
    def_assets = _spawn_baseline_assets(w, bmap, def_pl, def_prof, is_north=False)
    promoted_counts: dict[int, int] = {}
    weapons.ensure_trench_guns(w, [att_pl, def_pl], (h.ai_hq, h.enemy_hq))
    weapons.install_weapons(w, los_fn=bmap.has_los, promoted_counts=promoted_counts)
    sim_truth.install_world_truth(w)
    return {
        "world": w,
        "handles": h,
        "spec": spec,
        "templates": templates,
        "att_pl": att_pl,
        "def_pl": def_pl,
        "atk_prof": atk_prof,
        "def_prof": def_prof,
        "v2_role": v2_role,
        "opp_role": opp_role,
        "att_assets": att_assets,
        "def_assets": def_assets,
        "promoted_counts": promoted_counts,
        "starting_supply": starting_supply,
    }


def _build_v2_handles(h: Any, v2_role: Role, state: dict[str, Any]) -> Any:
    att_pl, def_pl = state["att_pl"], state["def_pl"]
    att_heavy, att_light, att_bal = state["att_assets"]
    def_heavy, def_light, def_bal = state["def_assets"]
    if v2_role == "attacker":
        return replace(
            h,
            ai_player=att_pl,
            human_player=def_pl,
            ai_heavy_arty=att_heavy,
            ai_light_arty=att_light,
            human_arty=def_light + def_heavy,
            enemy_wires=[],
            enemy_turrets=[],
            ai_balloon=att_bal,
            enemy_balloon=def_bal,
        )
    return replace(
        h,
        ai_player=def_pl,
        human_player=att_pl,
        ai_hq=h.enemy_hq,
        enemy_hq=h.ai_hq,
        ai_cps=h.enemy_cps,
        enemy_cps=h.ai_cps,
        ai_heavy_arty=def_heavy,
        ai_light_arty=def_light,
        human_arty=att_light + att_heavy,
        enemy_wires=[],
        enemy_turrets=[],
        ai_balloon=def_bal,
        enemy_balloon=att_bal,
    )


def _setup_battle(rt: Any, cfg: BattleConfig, opp: BaseOpponent) -> dict[str, Any]:
    bmap = real_maps.load_battlefield_map(cfg.map_id, maps_dir=cfg.maps_dir)
    paths = attack_ab.configure_sim_paths(rt.paths_cls, attack_ab.REPO_LUA, None)
    st = _build_clean_world(rt, cfg, opp, bmap, paths)
    w, h, v2_role, opp_role = st["world"], st["handles"], st["v2_role"], st["opp_role"]
    att_pl, def_pl = st["att_pl"], st["def_pl"]
    v2_pl = def_pl if v2_role == "defender" else att_pl
    opp_pl = att_pl if opp_role == "attacker" else def_pl
    opp_prof = st["atk_prof"] if opp_role == "attacker" else st["def_prof"]
    v2_pl.is_human = False
    opp_pl.is_human = True
    w.local_ai_player_id = v2_pl.id
    w.is_human_attacker = v2_role == "defender"

    host, boot_kind = _boot_v2_commander(rt, w, paths, cfg, (v2_pl, v2_role))
    opp_ctx = SideContext(w, opp_pl.id, opp_role, opp_prof, bmap, forest_hiding=cfg.enable_forest_hiding)
    opp_api = OpponentAPI(opp_ctx, host, paths=paths)
    host.advance_to(PREBATTLE_DIG_T, physics_dt=STEP_DT_S)
    v2_hq = h.enemy_hq if v2_role == "defender" else h.ai_hq
    v2_tpl = _filter_template_for_side(st["templates"].get(v2_pl.id), is_north=(v2_role == "attacker"))
    earthworks.purchase(host, v2_pl, v2_hq, cfg.seed, v2_tpl)
    tech_levels.upgrade_starting_works(w, v2_pl)
    for o in w.objects.values():
        if o.valid and o.owner_id == v2_pl.id:
            apply_trench_capacity(o, cfg.trench_max_occupation)
    if v2_role == "defender":
        _deploy_v2_defender_garrison(w, host, v2_pl, v2_hq, paths)
    opp.prebattle(opp_api, random.Random(cfg.seed + 1337))
    tech_levels.upgrade_starting_works(w, opp_pl)
    for o in w.objects.values():
        if o.valid and o.owner_id == opp_pl.id:
            apply_trench_capacity(o, cfg.trench_max_occupation)
    host.advance_to(PREBATTLE_REG_T, physics_dt=STEP_DT_S)
    if boot_kind != "stock_python":
        rt.runner_mod.register_preplaced_attack_assets(host, _build_v2_handles(h, v2_role, st))
    host.advance_to(PREBATTLE_END_T + st["spec"].prebattle_offset_s, physics_dt=STEP_DT_S)
    if boot_kind != "stock_python":
        host.start_battle_phase()
    else:
        w.begin_battle_phase()
    weapons.ensure_sniper_elites(w, [att_pl, def_pl], promoted_counts=st["promoted_counts"])
    w.metrics["starting_ai_currency"] = st["starting_supply"]
    return {
        "world": w,
        "host": host,
        "handles": h,
        "opp_api": opp_api,
        "att_pl": att_pl,
        "def_pl": def_pl,
        "v2_pl": v2_pl,
        "opp_pl": opp_pl,
        "atk_prof": st["atk_prof"],
        "def_prof": st["def_prof"],
        "v2_role": v2_role,
        "opp_role": opp_role,
        "boot_kind": boot_kind,
        "starting_supply": st["starting_supply"],
        "t0": w.now,
    }


def _step_other_hq_capture(w: Any, hq_obj: Any, enemy_team: int, owner_pid: int) -> bool:
    r2 = HQ_CAPTURE_RADIUS_U * HQ_CAPTURE_RADIUS_U
    en_at_hq = sum(
        1
        for c in w.objects.values()
        if c.valid
        and c.classification == "Company"
        and not (c.is_artillery or c.is_aircraft or c.is_tank)
        and c.team_id == enemy_team
        and (c.x - hq_obj.x) ** 2 + (c.y - hq_obj.y) ** 2 <= r2
    )
    own_occ = w.get_trench_occupation(hq_obj.id, owner_pid)
    if en_at_hq > own_occ:
        hq_obj.capture_progress = min(
            hq_obj.capture_max, hq_obj.capture_progress + HQ_CAPTURE_RATE * (en_at_hq - own_occ) * STEP_DT_S
        )
        if hq_obj.capture_progress >= hq_obj.capture_max:
            w.record("hq_captured", hq_id=hq_obj.id)
            return True
    return False


def _sample_battle_occupancy(w: Any, v2_pid: int, opp_pid: int) -> tuple[int, int, int, int, int, int, int]:
    v2_tr = v2_tot = opp_tr = opp_tot = opp_woods = 0
    v2_occ: dict[int, int] = defaultdict(int)
    opp_occ: dict[int, int] = defaultdict(int)
    for c in w.objects.values():
        if not c.valid or c.classification != "Company" or c.is_artillery or c.is_aircraft or c.is_tank:
            continue
        if c.owner_id == v2_pid:
            v2_tot += 1
            if c.occupied_trench_id is not None:
                v2_tr += 1
                v2_occ[c.occupied_trench_id] += 1
        elif c.owner_id == opp_pid:
            opp_tot += 1
            if c.occupied_trench_id is not None:
                opp_tr += 1
                opp_occ[c.occupied_trench_id] += 1
            if "IsInBrush" in c.states:
                opp_woods += 1
    v2_dbl = sum(1 for n in v2_occ.values() if n >= MIN_TWO_CO)
    opp_dbl = sum(1 for n in opp_occ.values() if n >= MIN_TWO_CO)
    return v2_tr, v2_tot, opp_tr, opp_tot, opp_woods, v2_dbl, opp_dbl


def _check_hq_captures(ctx: dict[str, Any]) -> tuple[bool, bool]:
    w, h, v2_role = ctx["world"], ctx["handles"], ctx["v2_role"]
    att_pl, def_pl = ctx["att_pl"], ctx["def_pl"]
    if v2_role == "attacker":
        if _step_other_hq_capture(w, h.enemy_hq, att_pl.team_id, def_pl.id):
            return True, False
        return False, h.ai_hq.capture_progress >= h.ai_hq.capture_max
    if h.enemy_hq.capture_progress >= h.enemy_hq.capture_max:
        return True, False
    return False, _step_other_hq_capture(w, h.ai_hq, def_pl.team_id, att_pl.id)


def _run_battle_loop(ctx: dict[str, Any], opp: BaseOpponent, duration_s: float) -> dict[str, Any]:
    w, host = ctx["world"], ctx["host"]
    v2_pl, opp_pl = ctx["v2_pl"], ctx["opp_pl"]
    opp_api, t0 = ctx["opp_api"], ctx["t0"]
    v2_tr = v2_tot = opp_tr = opp_tot = opp_woods = v2_dbl = opp_dbl = 0
    next_opp_t, end_t = t0, t0 + duration_s
    def_hq_cap = att_hq_cap = False
    while w.now < end_t - EPS:
        nxt = min(end_t, w.now + STEP_DT_S)
        if ctx["boot_kind"] != "stock_python":
            host.advance_to(nxt, physics_dt=STEP_DT_S)
        else:
            w.advance_physics(nxt - w.now, dt=STEP_DT_S)
        if w.now >= next_opp_t - EPS:
            opp_api.intel.refresh_vision()
            opp.step(opp_api, w.now - t0)
            s_v2_tr, s_v2_tot, s_opp_tr, s_opp_tot, s_woods, s_v2_d, s_opp_d = _sample_battle_occupancy(
                w, v2_pl.id, opp_pl.id
            )
            v2_tr += s_v2_tr
            v2_tot += s_v2_tot
            opp_tr += s_opp_tr
            opp_tot += s_opp_tot
            opp_woods += s_woods
            v2_dbl = max(v2_dbl, s_v2_d)
            opp_dbl = max(opp_dbl, s_opp_d)
            next_opp_t += OPP_STEP_S
        def_hq_cap, att_hq_cap = _check_hq_captures(ctx)
        if def_hq_cap or att_hq_cap:
            break
    return {
        "v2_tr_pct": round(100.0 * v2_tr / max(1, v2_tot), 1),
        "opp_tr_pct": round(100.0 * opp_tr / max(1, opp_tot), 1),
        "opp_woods_pct": round(100.0 * opp_woods / max(1, opp_tot), 1),
        "v2_double_peak": v2_dbl,
        "opp_double_peak": opp_dbl,
        "def_hq_cap": def_hq_cap,
        "att_hq_cap": att_hq_cap,
    }


def _scan_failure_trace(ctx: dict[str, Any]) -> dict[str, Any]:
    w, h, t0, v2_role, v2_pl = ctx["world"], ctx["handles"], ctx["t0"], ctx["v2_role"], ctx["v2_pl"]
    def_cp_ids = {cp.id for cp in h.enemy_cps}
    att_cp_ids = {cp.id for cp in h.ai_cps}
    def_team = v2_pl.team_id if v2_role == "defender" else 1 - v2_pl.team_id
    att_team = 1 - def_team
    ev: dict[str, Any] = {"first_loss": None, "first_retake": None, "v2_bal_lost": None, "first_att_loss": None}
    for e in w.trace:
        if e.t < t0 - EPS:
            continue
        rt_s = round(e.t - t0, 1)
        if e.kind == "cp_captured":
            cid, nt = e.data.get("cp_id"), e.data.get("new_team")
            if cid in def_cp_ids and nt == att_team and ev["first_loss"] is None:
                ev["first_loss"] = (rt_s, e.data.get("cp_name", str(cid)))
            elif cid in def_cp_ids and nt == def_team and ev["first_retake"] is None:
                ev["first_retake"] = (rt_s, e.data.get("cp_name", str(cid)))
            elif cid in att_cp_ids and nt == def_team and ev["first_att_loss"] is None:
                ev["first_att_loss"] = (rt_s, e.data.get("cp_name", str(cid)))
        elif (
            e.kind in ("balloon_busted", "object_killed")
            and ev["v2_bal_lost"] is None
            and e.data.get("owner_id") == v2_pl.id
            and ("BALLOON" in str(e.data.get("obj_type", "")).upper() or e.kind == "balloon_busted")
        ):
            ev["v2_bal_lost"] = rt_s
    return ev


def _format_defender_failure(
    ev: dict[str, Any], loop_stats: dict[str, Any], flags: tuple[int, int], losses: tuple[int, int]
) -> str:
    def_held, def_total = flags
    v2_lost, opp_lost = losses
    first_loss, first_retake, v2_bal_lost = ev["first_loss"], ev["first_retake"], ev["v2_bal_lost"]
    if loop_stats["def_hq_cap"]:
        return f"t={first_loss[0]:.0f}s: first flag fell, line collapsed to HQ" if first_loss else "Defender HQ overrun"
    if first_loss is not None and first_retake is None:
        extra = (
            f" (balloon lost t={v2_bal_lost:.0f}s)" if v2_bal_lost is not None and v2_bal_lost < first_loss[0] else ""
        )
        return f"t={first_loss[0]:.0f}s: flag lost ({first_loss[1]}), 0 retakes; ended {def_held}/{def_total}{extra}"
    if v2_lost > opp_lost + BLED_MARGIN:
        return f"Held {def_held}/{def_total} flags but bled {v2_lost} vs {opp_lost} companies"
    return f"V2 defence held {def_held}/{def_total} flags ({v2_lost} vs {opp_lost} lost)"


def _detect_failure_moment(ctx: dict[str, Any], loop_stats: dict[str, Any], def_held: int, def_total: int) -> str:
    w = ctx["world"]
    ev = _scan_failure_trace(ctx)
    v2_lost, opp_lost = int(w.metrics["ai_companies_lost"]), int(w.metrics["enemy_companies_lost"])
    if ctx["v2_role"] == "defender":
        return _format_defender_failure(ev, loop_stats, (def_held, def_total), (v2_lost, opp_lost))
    first_loss, first_retake, first_att_loss = ev["first_loss"], ev["first_retake"], ev["first_att_loss"]
    if first_att_loss is not None:
        return f"t={first_att_loss[0]:.0f}s: V2 rear flag lost (in-trench {loop_stats['v2_tr_pct']:.0f}%)"
    if def_held == def_total and v2_lost > opp_lost:
        return f"Stalled 0/{def_total} flags; lost {v2_lost} vs {opp_lost} companies"
    if first_loss is not None and first_retake is not None and def_held == def_total:
        return f"t={first_retake[0]:.0f}s: flag taken t={first_loss[0]:.0f}s retaken; 0/{def_total} held"
    return f"V2 attack held {def_total - def_held}/{def_total} enemy flags ({v2_lost} vs {opp_lost} lost)"


def run_battle(cfg: BattleConfig) -> BattleResult:
    """Execute one fair battle between a V2/stock commander and a scripted opponent on Range's true sim."""
    t_wall0 = time.perf_counter()
    rt = attack_ab.load_sim_runtime()
    opp = make_opponent(cfg.opponent_name)
    ctx = _setup_battle(rt, cfg, opp)
    loop_stats = _run_battle_loop(ctx, opp, cfg.duration_s)
    w, h, t0 = ctx["world"], ctx["handles"], ctx["t0"]
    att_pl, def_pl, v2_pl, opp_pl = ctx["att_pl"], ctx["def_pl"], ctx["v2_pl"], ctx["opp_pl"]
    def_cp_ids = {cp.id for cp in h.enemy_cps}
    def_total, att_total = len(h.enemy_cps), len(h.ai_cps)
    def_held = sum(1 for cp in h.enemy_cps if cp.capture_owning_team == def_pl.team_id)
    att_held = sum(1 for cp in h.ai_cps if cp.capture_owning_team == att_pl.team_id)
    retakes = sum(
        1
        for e in w.trace
        if e.t >= t0
        and e.kind == "cp_captured"
        and e.data.get("cp_id") in def_cp_ids
        and e.data.get("new_team") == def_pl.team_id
    )
    first_fall = next(
        (
            round(e.t - t0, 1)
            for e in w.trace
            if e.t >= t0
            and e.kind == "cp_captured"
            and e.data.get("cp_id") in def_cp_ids
            and e.data.get("new_team") == att_pl.team_id
        ),
        None,
    )
    v2_co_lost = int(w.metrics["ai_companies_lost"])
    opp_co_lost = int(w.metrics["enemy_companies_lost"])
    v2_hp_lost = round(float(w.metrics["ai_hp_lost"]), 1)
    opp_hp_lost = round(float(w.metrics["enemy_hp_lost"]), 1)
    att_hp = opp_hp_lost if ctx["opp_role"] == "attacker" else v2_hp_lost
    def_hp = v2_hp_lost if ctx["opp_role"] == "attacker" else opp_hp_lost
    def_lost, att_lost = def_total - def_held, att_total - att_held
    decisive = max(1, math.ceil(def_total * DECISIVE_FLAG_FRAC))
    att_won = not loop_stats["att_hq_cap"] and (
        loop_stats["def_hq_cap"]
        or def_lost >= decisive
        or (def_lost >= 1 and att_lost == 0 and def_hp >= ATT_WIN_HP_RATIO * max(1.0, att_hp))
    )
    def_won = loop_stats["att_hq_cap"] or (
        not loop_stats["def_hq_cap"]
        and (
            (def_lost == 0 and def_hp <= DEF_CLEAN_HP_RATIO * max(1.0, att_hp))
            or (def_lost < def_total and (att_lost > def_lost or att_hp >= DEF_WIN_HP_RATIO * max(1.0, def_hp)))
        )
    )
    if att_won and not def_won:
        verdict = "opp_win" if ctx["opp_role"] == "attacker" else "v2_win"
    elif def_won and not att_won:
        verdict = "opp_win" if ctx["opp_role"] == "defender" else "v2_win"
    else:
        verdict = "draw"
    proof_ok, proof_detail = opp.behavior_proof(
        {
            "action_log": dict(ctx["opp_api"].action_log),
            "attacker_tech": ctx["atk_prof"].name,
            "defender_tech": ctx["def_prof"].name,
            "opp_in_woods_pct": loop_stats["opp_woods_pct"],
            "opp_double_stacked_peak": loop_stats["opp_double_peak"],
        }
    )
    moment = _detect_failure_moment(ctx, loop_stats, def_held, def_total)
    supply0 = ctx["starting_supply"]
    return BattleResult(
        opponent=opp.name,
        display_name=opp.display_name,
        source=opp.source,
        red_team_ids=opp.red_team_ids,
        opponent_role=ctx["opp_role"],
        v2_role=ctx["v2_role"],
        v2_cmd=cfg.v2_cmd,
        boot_kind=ctx["boot_kind"],
        tech_level=cfg.tech_level,
        map_id=cfg.map_id,
        seed=cfg.seed,
        v2_faction=cfg.v2_faction,
        verdict=verdict,
        defender_flags_held=def_held,
        defender_flags_total=def_total,
        attacker_flags_held=att_held,
        attacker_flags_total=att_total,
        flags_retaken=retakes,
        hq_captured=loop_stats["def_hq_cap"],
        v2_companies_lost=v2_co_lost,
        opp_companies_lost=opp_co_lost,
        v2_hp_lost=v2_hp_lost,
        opp_hp_lost=opp_hp_lost,
        v2_supply_start=supply0,
        opp_supply_start=supply0,
        v2_supply_spent=round(supply0 - float(v2_pl.currency), 1),
        opp_supply_spent=round(supply0 - float(opp_pl.currency), 1),
        v2_in_trench_pct=loop_stats["v2_tr_pct"],
        opp_in_trench_pct=loop_stats["opp_tr_pct"],
        opp_in_woods_pct=loop_stats["opp_woods_pct"],
        v2_double_stacked_peak=loop_stats["v2_double_peak"],
        opp_double_stacked_peak=loop_stats["opp_double_peak"],
        first_flag_fall_s=first_fall,
        fog_checks=ctx["opp_api"].intel.fog_checks,
        lua_errors=len(w.lua_errors),
        proof_ok=proof_ok,
        proof_detail=proof_detail,
        moment_wrong=moment,
        elapsed_wall_s=round(time.perf_counter() - t_wall0, 3),
        forest_hiding=cfg.enable_forest_hiding,
        trench_max_occupation=cfg.trench_max_occupation,
    )


@dataclass(frozen=True)
class SuiteConfig:
    """Configuration for a deterministic side-swapped opponent suite."""

    opponents: tuple[str, ...] = OPPONENT_NAMES
    levels: tuple[str, ...] = TECH_LEVELS
    maps: tuple[str, ...] = REAL_MAPS
    pairs_per_level: int = 10
    duration_s: float = 480.0
    v2_cmd: str = "old"
    workers: int = 1
    enable_forest_hiding: bool = True
    trench_max_occupation: int = DEFAULT_TRENCH_CAP
    output_path: Path | None = None


def build_jobs(suite: SuiteConfig) -> list[BattleConfig]:
    """Build deterministic side-swapped battle jobs covering all maps and tech levels."""
    jobs: list[BattleConfig] = []
    for lv_idx, level in enumerate(suite.levels):
        base = LEVEL_BASE_SEEDS.get(level, 19160000 + lv_idx * 1000)
        for opp in suite.opponents:
            for pair_idx in range(suite.pairs_per_level):
                map_id = suite.maps[(pair_idx + lv_idx) % len(suite.maps)]
                seed = base + pair_idx * 7919
                for v2_fac in ("Faction1", "Faction2"):
                    jobs.append(
                        BattleConfig(
                            opponent_name=opp,
                            tech_level=level,
                            map_id=map_id,
                            seed=seed,
                            v2_faction=v2_fac,
                            v2_cmd=suite.v2_cmd,
                            duration_s=suite.duration_s,
                            enable_forest_hiding=suite.enable_forest_hiding,
                            trench_max_occupation=suite.trench_max_occupation,
                        )
                    )
    return jobs


def _run_job_worker(cfg: BattleConfig) -> dict[str, Any]:
    return run_battle(cfg).to_dict()


def summarize_results(rows: list[dict[str, Any]]) -> dict[str, Any]:
    """Aggregate win/draw/loss rates and key metrics by opponent and tech level."""
    by_opp: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for r in rows:
        by_opp[r["opponent"]].append(r)
    summary: dict[str, Any] = {
        "total_battles": len(rows),
        "lua_errors": sum(r["lua_errors"] for r in rows),
        "opponents": {},
    }
    for opp in OPPONENT_NAMES:
        items = by_opp.get(opp)
        if not items:
            continue
        n = len(items)
        opp_wins = sum(1 for r in items if r["verdict"] == "opp_win")
        v2_wins = sum(1 for r in items if r["verdict"] == "v2_win")
        by_level: dict[str, dict[str, Any]] = {}
        for lv in TECH_LEVELS:
            lv_items = [r for r in items if r["tech_level"] == lv]
            if not lv_items:
                continue
            ln = len(lv_items)
            ow = sum(1 for r in lv_items if r["verdict"] == "opp_win")
            vw = sum(1 for r in lv_items if r["verdict"] == "v2_win")
            by_level[lv] = {
                "n": ln,
                "opp_win_pct": round(100.0 * ow / ln, 1),
                "v2_win_pct": round(100.0 * vw / ln, 1),
                "draw_pct": round(100.0 * (ln - ow - vw) / ln, 1),
                "v2_lost": round(statistics.mean(r["v2_companies_lost"] for r in lv_items), 1),
                "opp_lost": round(statistics.mean(r["opp_companies_lost"] for r in lv_items), 1),
            }
        summary["opponents"][opp] = {
            "display_name": items[0]["display_name"],
            "source": items[0]["source"],
            "red_team_ids": items[0]["red_team_ids"],
            "opponent_role": items[0]["opponent_role"],
            "v2_role": items[0]["v2_role"],
            "n": n,
            "opp_win_pct": round(100.0 * opp_wins / n, 1),
            "v2_win_pct": round(100.0 * v2_wins / n, 1),
            "draw_pct": round(100.0 * (n - opp_wins - v2_wins) / n, 1),
            "v2_lost_avg": round(statistics.mean(r["v2_companies_lost"] for r in items), 1),
            "opp_lost_avg": round(statistics.mean(r["opp_companies_lost"] for r in items), 1),
            "v2_trench_pct": round(statistics.mean(r["v2_in_trench_pct"] for r in items), 1),
            "retakes_avg": round(statistics.mean(r["flags_retaken"] for r in items), 2),
            "proof_pass_pct": round(100.0 * sum(1 for r in items if r["proof_ok"]) / n, 1),
            "wall_s_avg": round(statistics.mean(r["elapsed_wall_s"] for r in items), 2),
            "by_level": by_level,
        }
    return summary


def run_baseline(suite: SuiteConfig) -> dict[str, Any]:
    """Run paired side-swapped battles (<= 2 workers) with incremental JSON checkpointing."""
    workers = max(1, min(MIN_TWO_CO, int(suite.workers)))
    jobs = build_jobs(suite)
    t0 = time.perf_counter()
    results: list[dict[str, Any]] = []

    def _payload() -> dict[str, Any]:
        return {
            "meta": {
                "opponents": list(suite.opponents),
                "levels": list(suite.levels),
                "maps": list(suite.maps),
                "pairs_per_level": suite.pairs_per_level,
                "duration_s": suite.duration_s,
                "v2_cmd": suite.v2_cmd,
                "forest_hiding": suite.enable_forest_hiding,
                "trench_max_occupation": suite.trench_max_occupation,
                "wall_s": round(time.perf_counter() - t0, 2),
                "completed": len(results),
                "planned": len(jobs),
            },
            "summary": summarize_results(results),
            "battles": results,
        }

    def _save() -> None:
        if suite.output_path is None:
            return
        suite.output_path.parent.mkdir(parents=True, exist_ok=True)
        tmp = suite.output_path.with_suffix(suite.output_path.suffix + ".tmp")
        tmp.write_text(json.dumps(_payload(), indent=2), encoding="utf-8")
        os.replace(tmp, suite.output_path)

    stream = (
        (_run_job_worker(job) for job in jobs)
        if workers == 1
        else concurrent.futures.ProcessPoolExecutor(max_workers=workers).map(_run_job_worker, jobs)
    )
    for idx, row in enumerate(stream, 1):
        results.append(row)
        if idx % CHECKPOINT_EVERY == 0 or idx == len(jobs):
            print(
                f"[{idx:4d}/{len(jobs)}] elapsed={time.perf_counter() - t0:6.1f}s "
                f"last={row['opponent']}/{row['tech_level']}/{row['map_id']}->{row['verdict']}",
                flush=True,
            )
            _save()
    return _payload()


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Great War V2 practice opponents on the corrected simulator")
    p.add_argument("--list", action="store_true", help="List all 21 opponents and exit")
    p.add_argument("--opponents", type=str, default="", help="Comma-separated opponent names (default: all 21)")
    p.add_argument("--levels", type=str, default="", help="Comma-separated tech levels (default: all 5)")
    p.add_argument("--maps", type=str, default="", help="Comma-separated real maps (default: 6 real maps)")
    p.add_argument("--v2-cmd", choices=("old", "new", "stock"), default="old", help="Commander under test")
    p.add_argument("--daily", action="store_true", help="Run quick daily 5-opponent check on 1 core (<5 min)")
    p.add_argument("--pairs", type=int, default=10, help="Paired seed/map slots per (opponent, level); x2 for swaps")
    p.add_argument("--duration", type=float, default=480.0, help="Battle duration in seconds")
    p.add_argument("--workers", type=int, default=1, help="Parallel processes (capped at 2)")
    p.add_argument("--no-forest-hiding", action="store_true", help="Ablation: disable IsInBrush forest hiding")
    p.add_argument("--trench-cap", type=int, default=DEFAULT_TRENCH_CAP, help="Firing trench max_occupation")
    p.add_argument("--out", type=Path, default=None, help="Output JSON path")
    return p.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    if args.list:
        for i, name in enumerate(OPPONENT_NAMES, 1):
            cls = OPPONENTS[name]
            rt = f" RT#{','.join(map(str, cls.red_team_ids))}" if cls.red_team_ids else ""
            print(f"{i:2d}. {name:28s} [{cls.role:8s}] ({cls.source:8s}{rt}) — {cls.display_name}")
        return 0
    suite = (
        SuiteConfig(
            opponents=DAILY_FIVE,
            levels=TECH_LEVELS,
            maps=REAL_MAPS,
            pairs_per_level=1,
            duration_s=args.duration,
            v2_cmd=args.v2_cmd,
            workers=1,
            enable_forest_hiding=not args.no_forest_hiding,
            trench_max_occupation=args.trench_cap,
            output_path=args.out,
        )
        if args.daily
        else SuiteConfig(
            opponents=tuple(x.strip() for x in args.opponents.split(",") if x.strip()) or OPPONENT_NAMES,
            levels=tuple(x.strip() for x in args.levels.split(",") if x.strip()) or TECH_LEVELS,
            maps=tuple(x.strip() for x in args.maps.split(",") if x.strip()) or REAL_MAPS,
            pairs_per_level=args.pairs,
            duration_s=args.duration,
            v2_cmd=args.v2_cmd,
            workers=args.workers,
            enable_forest_hiding=not args.no_forest_hiding,
            trench_max_occupation=args.trench_cap,
            output_path=args.out,
        )
    )
    res = run_baseline(suite)
    print(
        f"Done: {res['meta']['completed']} battles in {res['meta']['wall_s']}s, "
        f"lua_errors={res['summary']['lua_errors']}"
    )
    for name, st in res["summary"]["opponents"].items():
        print(
            f"  {name:28s} [{st['opponent_role'][:3]}] opp_win={st['opp_win_pct']:5.1f}% "
            f"v2_win={st['v2_win_pct']:5.1f}% lost={st['v2_lost_avg']:4.1f}v{st['opp_lost_avg']:4.1f} "
            f"proof={st['proof_pass_pct']:5.1f}% ({st['wall_s_avg']:.2f}s/b)"
        )
    return 0
