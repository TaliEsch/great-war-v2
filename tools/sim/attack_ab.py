"""Shared 3-arm Campaign AI-Attacker Passivity & Casualty A/B Runner (Stock vs Stock-Dialed vs V2).

Replaces the scratch runner (`run_campaign_passivity_ab.py` / `run_stage2_3era_ab.py`)
so every chat uses the same calibrated battle simulator (`gq-sim-damage/work/sim/`)
with P222c-calibrated rifle lethality, strict `MoveToLocation` vs `Attack`/`AttackMove`
semantics, 20 s multi-pulse suppression barrages, build-17044257 per-soldier nil-HP
`ObjectHealthChanged` callbacks, reactive defender reserve shifting (for feints),
HQ reinforcement walk tracking, and strict >=3-company assault counting (never
counting lone 1-2 company scouts as attacks).

Helps in-game tests P222c, P222d, P221c, P220f, P222b, and P223a.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import importlib
import json
import random
import statistics
import subprocess
import sys
import time
from dataclasses import dataclass, replace
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
GREATWAR_ROOT = REPO_ROOT.parent
DEFAULT_V11_SIM_WORK = GREATWAR_ROOT / "gq-sim-damage/work"
DEFAULT_V10_SIM_WORK = GREATWAR_ROOT / "gq-sim-consolidate/work"
REPO_LUA = REPO_ROOT / "mod/Data/luaversions/current/lua"

MIN_ASSAULT_COMPANIES: int = 3
FORWARD_PROGRESS_THRESHOLD: float = 0.25
WAVE_GAP_S: float = 20.0
PREBATTLE_MIN_CURRENCY: float = 200.0
SLICE_STEP_S: float = 5.0

MID_TECHS: tuple[str, ...] = (
    "TECH_MECH_MechWarfare_1",
    "TECH_MECH_GasShells",
    "TECH_AIRSUP_FlightTech_1",
    "TECH_MECH_OrdersRollingBarrage",
    "TECH_MECH_AdvArtillery_1",
)
LATE_TECHS: tuple[str, ...] = (
    "TECH_MECH_MechWarfare_1",
    "TECH_MECH_GasShells",
    "TECH_AIRSUP_FlightTech_1",
    "TECH_AIRSUP_FlightTech_2",
    "TECH_MECH_OrdersRollingBarrage",
    "TECH_MECH_OrdersSmokeRounds",
    "TECH_MECH_TimedExplShells",
    "TECH_MECH_AdvArtillery_1",
    "TECH_INFCOM_FlameWarfare",
)
ERA_SEEDS: dict[str, int] = {"early": 19150422, "mid": 19160701, "late": 19180321}
METRICS_TO_REPORT: tuple[str, ...] = (
    "real_assault_rate",
    "time_to_first_assault_s",
    "active_assault_time_share",
    "waves_per_10min",
    "cp_success",
    "cps_captured",
    "ai_companies_lost",
    "enemy_companies_lost",
    "lone_scouts_sent",
    "defender_reserve_shifts",
    "hq_reinforcements_spawned",
    "supply_spent",
    "v2_call_offs",
    "lua_errors",
)


@dataclass
class ForwardActivityTracker:
    """Distinguish real assaults (>=3 mobile companies forward) from lone 1-2 company scouts."""

    min_assault_companies: int = MIN_ASSAULT_COMPANIES
    wave_gap_s: float = WAVE_GAP_S
    first_assault_t: float | None = None
    active_assault_slices: int = 0
    total_slices: int = 0
    wave_starts: int = 0
    lone_scout_episodes: int = 0
    max_progress: float = 0.0
    _last_wave_t: float = -999.0
    _in_wave: bool = False
    _in_scout: bool = False

    def observe(self, elapsed_s: float, forward_mobile_count: int, max_progress: float) -> None:
        """Record one time-slice observation of attacker forward companies."""
        self.total_slices += 1
        self.max_progress = max(self.max_progress, max_progress)
        if forward_mobile_count >= self.min_assault_companies:
            self.active_assault_slices += 1
            if self.first_assault_t is None:
                self.first_assault_t = elapsed_s
            if not self._in_wave and (elapsed_s - self._last_wave_t) >= self.wave_gap_s:
                self.wave_starts += 1
                self._last_wave_t = elapsed_s
            self._in_wave = True
            self._in_scout = False
            return
        self._in_wave = False
        if forward_mobile_count > 0:
            if not self._in_scout:
                self.lone_scout_episodes += 1
            self._in_scout = True
        else:
            self._in_scout = False

    def summarize(self, duration_s: float) -> dict[str, Any]:
        """Return assault and lone-scout summary metrics for one battle."""
        share = self.active_assault_slices / max(1, self.total_slices)
        waves_per_10m = self.wave_starts * (600.0 / max(1.0, duration_s))
        return {
            "real_assault_rate": 1.0 if self.first_assault_t is not None else 0.0,
            "time_to_first_assault_s": self.first_assault_t if self.first_assault_t is not None else duration_s,
            "active_assault_time_share": round(share, 4),
            "waves_per_10min": round(waves_per_10m, 3),
            "lone_scout_episodes": self.lone_scout_episodes,
            "max_progress": round(self.max_progress, 4),
        }


@dataclass(frozen=True)
class EraReportContext:
    """Metadata needed to format one era's 3-arm A/B report."""

    era: str
    commit: str
    duration_s: float


def ensure_sim_work_on_path(sim_work: Path) -> None:
    """Ensure `sim_work` is first on `sys.path`, reloading `sim.*` if switching sim trees."""
    target = str(sim_work.resolve())
    existing = sys.modules.get("sim")
    if existing is not None:
        mod_file = getattr(existing, "__file__", "") or ""
        if not str(Path(mod_file).resolve()).startswith(target):
            for key in [k for k in sys.modules if k == "sim" or k.startswith("sim.")]:
                del sys.modules[key]
    if target in sys.path:
        sys.path.remove(target)
    sys.path.insert(0, target)


def configure_sim_paths(sim_work: Path, v2_lua_dir: Path) -> Any:
    """Build a `SimPaths` object pointing at `sim_work` stock data and `v2_lua_dir`."""
    ensure_sim_work_on_path(sim_work)
    paths_mod = importlib.import_module("sim.core.paths")
    if not (sim_work.parent / "input" / "game-modtools" / "lua").is_dir():
        vars(paths_mod)["find_study_root"] = lambda _start=None: DEFAULT_V11_SIM_WORK.parent
    base = paths_mod.SimPaths.default(sim_work)
    return replace(base, v2_lua=v2_lua_dir)


def bind_external_creation_hook(world: Any, host: Any) -> None:
    """Wire world external-spawn callback to Lua ServerObjectCreationEvent."""
    vars(world)["_on_external_object_created"] = lambda oid: host.emit_global_signal(
        "ServerObjectCreationEvent", {"ObjectID": oid, "Object": host.ref(oid)}
    )


def make_era_suite(era: str, n_seeds: int, base_seed: int, duration_s: float) -> list[Any]:
    """Build N deterministic paired AttackScenarioSpecs for Early, Mid, or Late war."""
    ensure_sim_work_on_path(DEFAULT_V11_SIM_WORK)
    scen_mod = importlib.import_module("sim.attack.attack_scenarios")
    archetypes = scen_mod.ATTACK_ARCHETYPES
    spec_cls = scen_mod.AttackScenarioSpec

    rng = random.Random(base_seed)
    specs: list[Any] = []
    for i in range(n_seeds):
        arch = archetypes[i % len(archetypes)]
        seed = base_seed + i * 7919 + rng.randint(1, 997)
        srng = random.Random(seed)
        contested = i % 2 == 1
        base = spec_cls(
            scenario_id=f"{era}_{i + 1:02d}_{'cnt' if contested else 'std'}_{arch}",
            seed=seed,
            archetype=arch,
            battle_duration_s=duration_s,
            prebattle_offset_s=round(srng.uniform(0.0, 3.0), 2),
            ai_currency=round(srng.uniform(450.0, 750.0) if contested else srng.uniform(800.0, 1150.0), 1),
            ai_regular_stock=srng.randint(11, 16) if contested else srng.randint(18, 26),
            ai_stormtrooper_stock=0,
            ai_tank_stock=0,
            ai_heavy_arty_count=2,
            ai_light_arty_count=2,
            has_ai_balloon=False,
            has_late_war_tech=False,
            weak_flank=("left", "center", "right", "none")[i % 4],
            wire_density=("light", "medium", "heavy")[i % 3],
            use_razorwire=(era == "late"),
            concrete_turrets=(era != "early" and i % 2 == 0),
            has_at_turret=(era != "early"),
            has_decoy_rear_turret=(i % 3 == 0),
            enemy_air_missions=(era != "early"),
            enemy_arty_interval_s=round(srng.uniform(18.0, 28.0), 1),
            always_visible=False,
            vision_radius=3200.0,
            ai_air_wings=0,
            human_air_wings=(0 if era == "early" else 2),
            ai_siege_artillery_count=0,
            ai_researched_techs=(),
            enemy_researched_techs=(),
        )
        if era == "mid":
            base = replace(
                base,
                ai_tank_stock=2,
                has_ai_balloon=True,
                ai_air_wings=1,
                ai_siege_artillery_count=1,
                ai_researched_techs=MID_TECHS,
            )
        elif era == "late":
            base = replace(
                base,
                ai_tank_stock=3,
                ai_stormtrooper_stock=4,
                has_ai_balloon=True,
                has_late_war_tech=True,
                ai_air_wings=2,
                ai_siege_artillery_count=1,
                ai_researched_techs=LATE_TECHS,
            )
        specs.append(base)
    return specs


def _count_forward_mobile(world: Any, ai_player_id: int, ai_hq_y: float, span: float) -> tuple[int, float]:
    forward = 0
    max_prog = 0.0
    for obj in world.objects.values():
        if not obj.valid or obj.owner_id != ai_player_id or obj.classification != "Company":
            continue
        if obj.is_artillery or obj.is_aircraft or obj.health <= 0.0:
            continue
        prog = abs(obj.y - ai_hq_y) / span
        max_prog = max(max_prog, prog)
        if prog >= FORWARD_PROGRESS_THRESHOLD:
            forward += 1
    return forward, max_prog


def _apply_stock_arm_limits(host: Any, handles: Any, spec: Any, arm: str, scout_min: int) -> None:
    ai_data = host.get_user_global("AIData")
    if ai_data is None:
        return
    mgrs = ai_data["Managers"]
    offense_mgr = mgrs["OffenseManager"] if mgrs is not None else None
    ability_mgr = mgrs["AbilityManager"] if mgrs is not None else None
    if arm == "stock":
        ai_data["MinNumberDefenders"] = 5
        ai_data["MaxAttackSize"] = 12
        ai_data["ScoutingPermissionMinimumCompanies"] = scout_min
        if offense_mgr is not None:
            offense_mgr["OriginalAttackSize"] = 12
        return
    if arm != "stock_dialed":
        return
    ai_data["MinNumberDefenders"] = 5
    ai_data["MaxAttackSize"] = 40
    ai_data["MaxActiveTanks"] = 30
    ai_data["MaxCommonArtillery"] = 5
    ai_data["MaxPrimaryArtillery"] = 15
    ai_data["MaxSecondaryArtillery"] = 10
    ai_data["Currency_PrebattleBombardmentMinimum"] = PREBATTLE_MIN_CURRENCY
    ai_data["ScoutingPermissionMinimumCompanies"] = scout_min
    if offense_mgr is not None:
        offense_mgr["OriginalAttackSize"] = 40
        offense_mgr["MaximumTanks"] = 30
    if ability_mgr is not None:
        ability_mgr["FiredSiegeArtillery"] = -999999
    _queue_dialed_prebattle_shelling(host, handles, spec)


def _queue_dialed_prebattle_shelling(host: Any, handles: Any, spec: Any) -> None:
    ai_p = handles.ai_player
    already_queued = any(pid == ai_p.id for pid, _ in handles.world._queued_prebattle_bombardments)
    siege_cnt = int(spec.ai_siege_artillery_count)
    if (
        not already_queued
        and siege_cnt > 0
        and "TECH_MECH_AdvArtillery_1" in ai_p.states
        and float(ai_p.currency) >= PREBATTLE_MIN_CURRENCY
    ):
        max_affordable = max(1, int((float(ai_p.currency) - 110.0) // 90.0))
        days = min(4, siege_cnt * 2, max_affordable)
        if days >= 1:
            pg_srv = host._pglua_cache["Libs.PGServer"]
            pg_srv["Queue_Pre_Battle_Artillery_Event"](host.ref(ai_p.id), days)


def read_v2_called_off(host: Any) -> bool:
    """Return True if V2's active enemy_commander_attack slot is currently marked `called_off`."""
    st = host.get_user_global("V2_BestAI_State")
    root = st["root"] if st is not None else None
    slots = root["slots"] if root is not None else None
    aslot = slots["enemy_commander_attack"] if slots is not None else None
    adata = aslot["data"] if aslot is not None else None
    return bool(adata["called_off"]) if adata is not None else False


def _step_battle_slices(
    host: Any, handles: Any, spec: Any, t_battle: float, arm: str
) -> tuple[ForwardActivityTracker, int]:
    world = handles.world
    ai_hq_y = handles.ai_hq.y
    span = abs(handles.enemy_hq.y - ai_hq_y) or 1.0
    n_slices = round(spec.battle_duration_s / SLICE_STEP_S)
    tracker = ForwardActivityTracker()
    v2_call_offs = 0
    prev_called_off = False
    for step in range(1, n_slices + 1):
        elapsed_s = step * SLICE_STEP_S
        host.advance_to(t_battle + elapsed_s, physics_dt=0.5)
        fwd, mp = _count_forward_mobile(world, handles.ai_player.id, ai_hq_y, span)
        tracker.observe(elapsed_s, fwd, mp)
        if arm == "v2":
            co_now = read_v2_called_off(host)
            if co_now and not prev_called_off:
                v2_call_offs += 1
            prev_called_off = co_now
    return tracker, v2_call_offs


def run_one_arm(
    spec: Any,
    arm: str,
    scout_min: int = 25,
    v2_lua_dir: Path = REPO_LUA,
    *,
    enable_reserve_shift: bool = True,
) -> dict[str, Any]:
    """Run one AttackScenarioSpec under `stock`, `stock_dialed`, or `v2` using calibrated `sim.attack`."""
    paths = configure_sim_paths(DEFAULT_V11_SIM_WORK, v2_lua_dir)
    host_cls = importlib.import_module("sim.attack.host").SimulationHost
    scen_mod = importlib.import_module("sim.attack.attack_scenarios")
    runner_mod = importlib.import_module("sim.attack.attack_ab_runner")

    handles = scen_mod.build_attack_world(
        spec,
        difficulty=2,
        apply_stock_difficulty_cheats=False,
        enable_reserve_shift=enable_reserve_shift,
    )
    world = handles.world

    if arm in ("stock", "stock_dialed"):
        host = host_cls(
            world,
            paths=paths,
            seed=spec.seed,
            virtual_user_modules={"V2_ActiveStrategy": {"id": "stock", "params": {}}},
        )
        entry = runner_mod.STRATEGY_ROUTER
    else:
        host = host_cls(world, paths=paths, seed=spec.seed, extra_user_paths=[v2_lua_dir])
        entry = v2_lua_dir / "AI/V2_BestAI_Tactical.lua"

    bind_external_creation_hook(world, host)
    host.boot_commander(entry, ai_player_id=handles.ai_player.id)
    host.advance_to(5.05, physics_dt=0.5)
    runner_mod._register_preplaced_attack_assets(host, handles)
    _apply_stock_arm_limits(host, handles, spec, arm, scout_min)
    t_battle = 5.05 + spec.prebattle_offset_s
    host.advance_to(t_battle, physics_dt=0.5)
    host.start_battle_phase()

    tracker, v2_call_offs = _step_battle_slices(host, handles, spec, t_battle, arm)
    m = dict(world.summarize_metrics())
    m.update(tracker.summarize(spec.battle_duration_s))
    m["lone_scouts_sent"] = max(int(m.get("lone_scouts_sent", 0)), int(m.get("lone_scout_episodes", 0)))
    m["cp_success"] = 1.0 if m.get("cps_captured", 0) >= 1 else 0.0
    m["v2_call_offs"] = v2_call_offs
    if arm == "v2":
        st = host.get_user_global("V2_BestAI_State")
        m["v2_mode"] = str(st["mode"]) if st is not None and st["mode"] is not None else "nil"
        m["v2_atk_ticks"] = int(st["attack_ticks"] or 0) if st is not None else 0
        m["v2_fallback"] = bool(st["attack_fallback"]) if st is not None else False
    return m


def run_triplet(job: tuple[Any, int, Path]) -> tuple[str, dict[str, Any], dict[str, Any], dict[str, Any]]:
    """Execute one paired (stock, stock_dialed, v2) battle triplet."""
    spec, scout_min, v2_lua_dir = job
    return (
        spec.scenario_id,
        run_one_arm(spec, "stock", scout_min, v2_lua_dir),
        run_one_arm(spec, "stock_dialed", scout_min, v2_lua_dir),
        run_one_arm(spec, "v2", scout_min, v2_lua_dir),
    )


def _wilcoxon_p(vals_a: list[float], vals_b: list[float]) -> float:
    diffs = [b - a for a, b in zip(vals_a, vals_b, strict=True)]
    if all(d == 0.0 for d in diffs):
        return 1.0
    scipy_stats = importlib.import_module("scipy.stats")
    try:
        return float(scipy_stats.wilcoxon(diffs, zero_method="wilcox").pvalue)
    except ValueError:
        return 1.0


def _summarize_era(
    ctx: EraReportContext,
    rows_s: list[dict[str, Any]],
    rows_d: list[dict[str, Any]],
    rows_v: list[dict[str, Any]],
) -> dict[str, Any]:
    era_out: dict[str, Any] = {}
    header = (
        f"\n=== ERA: {ctx.era.upper()} (N={len(rows_v)} paired seeds, "
        f"{ctx.duration_s:.0f}s, commit={ctx.commit[:8]}) ==="
    )
    print(header)
    for key in METRICS_TO_REPORT:
        vs = [float(r.get(key, 0.0)) for r in rows_s]
        vd = [float(r.get(key, 0.0)) for r in rows_d]
        vv = [float(r.get(key, 0.0)) for r in rows_v]
        ms_mean, md_mean, mv_mean = statistics.fmean(vs), statistics.fmean(vd), statistics.fmean(vv)
        p_stk, p_dia = _wilcoxon_p(vs, vv), _wilcoxon_p(vd, vv)
        era_out[key] = {
            "stock": round(ms_mean, 4),
            "stock_dialed": round(md_mean, 4),
            "v2": round(mv_mean, 4),
            "delta_vs_stock": round(mv_mean - ms_mean, 4),
            "p_vs_stock": round(p_stk, 4),
            "delta_vs_dialed": round(mv_mean - md_mean, 4),
            "p_vs_dialed": round(p_dia, 4),
        }
        print(
            f"  {key:26s}: stock={ms_mean:7.3f}  dialed={md_mean:7.3f}  v2={mv_mean:7.3f}  "
            f"d_stk={mv_mean - ms_mean:+7.3f}(p={p_stk:.4f})  d_dia={mv_mean - md_mean:+7.3f}(p={p_dia:.4f})"
        )
    era_out["v2_fallbacks"] = sum(1 for r in rows_v if r.get("v2_fallback"))
    era_out["v2_avg_ticks"] = round(statistics.fmean([float(r.get("v2_atk_ticks", 0)) for r in rows_v]), 1)
    era_out["v2_modes"] = sorted({str(r.get("v2_mode", "?")) for r in rows_v})
    return era_out


def main() -> None:
    """CLI entry point for the shared 3-arm Campaign AI-Attacker benchmark."""
    ap = argparse.ArgumentParser(description="Shared calibrated 3-arm Campaign AI-Attacker A/B runner.")
    ap.add_argument("--seeds", type=int, default=12)
    ap.add_argument("--workers", type=int, default=6)
    ap.add_argument("--duration", type=float, default=600.0)
    ap.add_argument("--scout-min", type=int, default=25)
    ap.add_argument("--v2-lua", type=Path, default=None)
    ap.add_argument("--eras", type=str, default="early,mid,late")
    ap.add_argument("--out", type=Path, default=None)
    args = ap.parse_args()

    v2_lua_dir = args.v2_lua if args.v2_lua is not None else REPO_LUA
    era_list = [e.strip() for e in args.eras.split(",") if e.strip()]
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=REPO_ROOT, text=True).strip()
    t0 = time.time()
    summary: dict[str, Any] = {
        "v2_commit": commit,
        "seeds_per_era": args.seeds,
        "duration_s": args.duration,
        "scout_min": args.scout_min,
        "arms": ["stock", "stock_dialed", "v2"],
        "eras": {},
    }
    for era in era_list:
        specs = make_era_suite(era, args.seeds, ERA_SEEDS[era], args.duration)
        rows_s, rows_d, rows_v = [], [], []
        with concurrent.futures.ProcessPoolExecutor(max_workers=args.workers) as ex:
            for _sid, ms, md, mv in ex.map(run_triplet, [(s, args.scout_min, v2_lua_dir) for s in specs]):
                rows_s.append(ms)
                rows_d.append(md)
                rows_v.append(mv)
        ctx = EraReportContext(era=era, commit=commit, duration_s=args.duration)
        summary["eras"][era] = _summarize_era(ctx, rows_s, rows_d, rows_v)
    summary["elapsed_s"] = round(time.time() - t0, 1)
    print(f"\nDone in {summary['elapsed_s']}s.")
    if args.out is not None:
        args.out.write_text(json.dumps(summary, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
