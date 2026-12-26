"""Unit tests for shared tactical A/B runner and real-run calibration helpers (P222c, P221c, P220f, P222b).

Runs under tools/check with stdlib only using lightweight stub world/host doubles.
"""

from __future__ import annotations

import contextlib
import io
import json
import tempfile
import unittest
from dataclasses import dataclass, field, make_dataclass
from pathlib import Path
from types import SimpleNamespace
from typing import Any, ClassVar

from tools.sim import attack_ab, real_runs


@dataclass
class _StubPaths:
    stock_root: Path
    v2_lua: Path

    @classmethod
    def default(cls) -> _StubPaths:
        return cls(stock_root=Path("/stock/default"), v2_lua=Path("/stock/default/v2"))

    @classmethod
    def from_stock_root(cls, stock_root: Path, v2_lua: Path) -> _StubPaths:
        return cls(stock_root=stock_root, v2_lua=v2_lua)


@dataclass
class _StubObj:
    id: int
    owner_id: int
    classification: str = "Company"
    x: float = 0.0
    y: float = 0.0
    health: float = 300.0
    valid: bool = True
    is_artillery: bool = False
    is_aircraft: bool = False
    states: set[str] = field(default_factory=set)
    currency: float = 500.0
    order: Any = None
    capture_owning_team: int = 1
    team_id: int = 1


class _StubWorld:
    created_configs: ClassVar[list[dict[str, Any]]] = []

    def __init__(self, **kwargs: Any) -> None:
        _StubWorld.created_configs.append(kwargs)
        self.now = 0.0
        self.objects: dict[int, _StubObj] = {}
        self.spawn_points: dict[int, tuple[float, float]] = {}
        self.queued_prebattle: set[int] = set()
        self.strikes: list[dict[str, Any]] = []
        self.hooks: list[Any] = []
        self._next_id = 100

    def _add_obj(self, classification: str, **kwargs: Any) -> _StubObj:
        oid = int(kwargs.get("obj_id", self._next_id))
        self._next_id += 1
        obj = _StubObj(
            id=oid,
            owner_id=int(kwargs.get("owner_id", oid)),
            classification=classification,
            x=float(kwargs.get("x", 0.0)),
            y=float(kwargs.get("y", 0.0)),
            currency=float(kwargs.get("currency", 500.0)),
            states=set(kwargs.get("states", ())),
            team_id=int(kwargs.get("team_id", 0)),
        )
        self.objects[oid] = obj
        return obj

    def add_player(self, **kwargs: Any) -> _StubObj:
        return self._add_obj("Player", **kwargs)

    def add_trench(self, **kwargs: Any) -> _StubObj:
        return self._add_obj("Building", **kwargs)

    def add_company(self, **kwargs: Any) -> _StubObj:
        return self._add_obj("Company", **kwargs)

    def add_artillery(self, **kwargs: Any) -> _StubObj:
        obj = self.add_company(**kwargs)
        obj.is_artillery = True
        return obj

    def add_wire(self, **kwargs: Any) -> _StubObj:
        return self.add_trench(**kwargs)

    def connect_trenches(self, _a: int, _b: int) -> None:
        return None

    def exit_trench_physical(self, _cid: int) -> None:
        return None

    def add_physics_hook(self, fn: Any) -> None:
        self.hooks.append(fn)

    def set_external_creation_hook(self, fn: Any) -> None:
        _ = fn

    def begin_battle_phase(self) -> None:
        return None

    def advance_physics(self, duration_s: float, dt: float = 0.5) -> None:
        self.now += duration_s
        for fn in self.hooks:
            fn(self, dt)

    def schedule_area_strike(self, **kwargs: Any) -> None:
        self.strikes.append(kwargs)

    def has_queued_prebattle_bombardment(self, player_id: int) -> bool:
        return player_id in self.queued_prebattle

    def summarize_metrics(self) -> dict[str, Any]:
        return {
            "ai_hp_lost": 120.0,
            "ai_companies_lost": 1,
            "enemy_hp_lost": 300.0,
            "enemy_companies_lost": 2,
            "cps_captured": 1,
            "artillery_shots_fired": 2,
            "hq_reinforcements_spawned": 3,
            "defender_reserve_shifts": 1,
            "supply_spent": 40.0,
            "lua_errors": 0,
        }


class _StubHost:
    def __init__(self, world: _StubWorld, **kwargs: Any) -> None:
        self.world = world
        self.kwargs = kwargs
        self.prebattle_calls: list[tuple[int, int]] = []
        self.booted: list[tuple[Path, int]] = []
        self.signals: list[tuple[str, dict[str, Any]]] = []
        self.called_off_schedule: set[int] = {16, 26}
        self._globals: dict[str, Any] = {
            "AIData": {"Managers": {"OffenseManager": {}, "AbilityManager": {}}},
            "V2_BestAI_State": {
                "mode": "attack",
                "attack_ticks": 12,
                "attack_fallback": False,
                "root": {"slots": {"enemy_commander_attack": {"data": {"called_off": False}}}},
            },
        }

    def ref(self, oid: int) -> int:
        return oid

    def get_user_global(self, name: str) -> Any:
        return self._globals.get(name)

    def emit_global_signal(self, name: str, payload: dict[str, Any]) -> None:
        self.signals.append((name, payload))

    def boot_commander(self, entry: Path, ai_player_id: int) -> None:
        self.booted.append((entry, ai_player_id))

    def advance_to(self, t: float, physics_dt: float = 0.5) -> None:
        self.world.now = max(self.world.now, t)
        self._globals["V2_BestAI_State"]["root"]["slots"]["enemy_commander_attack"]["data"]["called_off"] = (
            round(self.world.now) in self.called_off_schedule
        )
        _ = physics_dt

    def start_battle_phase(self) -> None:
        self.world.begin_battle_phase()

    def queue_prebattle_artillery(self, player_id: int, days: int) -> bool:
        self.prebattle_calls.append((player_id, days))
        self.world.queued_prebattle.add(player_id)
        return True


_STUB_SPEC_FIELDS = (
    "scenario_id",
    "seed",
    "archetype",
    "battle_duration_s",
    "prebattle_offset_s",
    "ai_currency",
    "ai_regular_stock",
    "ai_stormtrooper_stock",
    "ai_tank_stock",
    "ai_heavy_arty_count",
    "ai_light_arty_count",
    "has_ai_balloon",
    "has_late_war_tech",
    "weak_flank",
    "wire_density",
    "use_razorwire",
    "concrete_turrets",
    "has_at_turret",
    "has_decoy_rear_turret",
    "enemy_air_missions",
    "enemy_arty_interval_s",
    "always_visible",
    "vision_radius",
    "ai_air_wings",
    "human_air_wings",
    "ai_siege_artillery_count",
    "ai_researched_techs",
    "enemy_researched_techs",
)
_StubSpec = make_dataclass("_StubSpec", [(name, Any) for name in _STUB_SPEC_FIELDS], frozen=True)


def _make_stub_runtime() -> attack_ab.SimRuntime:
    def _build_attack_world(spec: Any, **_kwargs: Any) -> Any:
        w = _StubWorld(is_campaign=True, is_human_attacker=False)
        ai = w.add_player(obj_id=11, currency=spec.ai_currency, states=set(spec.ai_researched_techs))
        ai_hq = w.add_trench(obj_id=20, owner_id=ai.id, y=7800.0)
        en_hq = w.add_trench(obj_id=21, owner_id=10, y=-8000.0)
        for i in range(4):
            w.add_company(obj_id=200 + i, owner_id=ai.id, y=2000.0)
        return SimpleNamespace(
            world=w,
            ai_player=ai,
            ai_hq=ai_hq,
            enemy_hq=en_hq,
            ai_heavy_arty=[],
            ai_light_arty=[],
            enemy_wires=[],
        )

    scen_mod = SimpleNamespace(
        ATTACK_ARCHETYPES=("fortified_wire_belt",),
        AttackScenarioSpec=_StubSpec,
        build_attack_world=_build_attack_world,
        DefenderSector=lambda *a, **kw: (a, kw),
        ReserveShiftConfig=lambda **kw: kw,
        attach_defender_reserve_shifter=lambda *_a, **_kw: {"shifts": 1},
    )
    runner_mod = SimpleNamespace(
        STRATEGY_ROUTER=Path("/sim/V2_StrategyRouter.lua"),
        register_preplaced_attack_assets=lambda _h, _handles: None,
    )
    return attack_ab.SimRuntime(
        world_cls=_StubWorld,
        host_cls=_StubHost,
        company_order_cls=lambda **kw: SimpleNamespace(**kw),
        paths_cls=_StubPaths,
        scen_mod=scen_mod,
        runner_mod=runner_mod,
        sim_commit="abc12345",
    )


class TacticalSimToolsTest(unittest.TestCase):
    def test_lone_scouts_and_wave_dips_counted_accurately(self) -> None:
        self.assertEqual(attack_ab.MIN_ASSAULT_COMPANIES, 3)
        tracker = attack_ab.ForwardActivityTracker()
        # Two separate lone-scout probes (from 0 -> 1 or 2 companies) are never counted as assaults.
        for t in (5.0, 10.0, 15.0):
            tracker.observe(t, forward_mobile_count=1, max_progress=0.85)
        tracker.observe(20.0, forward_mobile_count=0, max_progress=0.85)
        for t in (25.0, 30.0):
            tracker.observe(t, forward_mobile_count=2, max_progress=0.75)
        tracker.observe(35.0, forward_mobile_count=0, max_progress=0.75)
        res = tracker.summarize(duration_s=600.0)
        self.assertEqual(res["real_assault_rate"], 0.0)
        self.assertEqual(res["waves_per_10min"], 0.0)
        self.assertEqual(res["lone_scout_episodes"], 2)

        # A wave lasting >=20 s that briefly dips to 2 survivors for 5 s and returns to 3 is ONE wave,
        # and its depleted survivors are NOT miscounted as a lone scout.
        for t in (40.0, 45.0, 50.0, 55.0, 60.0, 65.0):
            tracker.observe(t, forward_mobile_count=4, max_progress=0.60)
        tracker.observe(70.0, forward_mobile_count=2, max_progress=0.60)
        tracker.observe(75.0, forward_mobile_count=3, max_progress=0.60)
        # Dropping to 0 for >=20 s then sending a fresh wave counts as wave 2.
        for t in (80.0, 85.0, 90.0, 95.0):
            tracker.observe(t, forward_mobile_count=0, max_progress=0.60)
        tracker.observe(100.0, forward_mobile_count=5, max_progress=0.65)
        res2 = tracker.summarize(duration_s=600.0)
        self.assertEqual(res2["real_assault_rate"], 1.0)
        self.assertEqual(res2["time_to_first_assault_s"], 40.0)
        self.assertEqual(res2["waves_per_10min"], 2.0)
        self.assertEqual(res2["lone_scout_episodes"], 2)

    def test_configure_sim_paths_default_and_explicit_root(self) -> None:
        v2 = Path("/repo/lua")
        p_def = attack_ab.configure_sim_paths(_StubPaths, v2)
        self.assertEqual(p_def.v2_lua, v2)
        self.assertEqual(p_def.stock_root, Path("/stock/default"))
        p_exp = attack_ab.configure_sim_paths(_StubPaths, v2, Path("/custom/stock"))
        self.assertEqual(p_exp.stock_root, Path("/custom/stock"))
        self.assertEqual(p_exp.v2_lua, v2)

    def test_count_forward_mobile_and_stock_limits(self) -> None:
        w = _StubWorld()
        w.add_company(obj_id=1, owner_id=11, y=2000.0)  # prog = 5800 / 15800 = 0.367 >= 0.25
        w.add_company(obj_id=2, owner_id=11, y=7000.0)  # prog = 800 / 15800 = 0.051 < 0.25
        w.add_artillery(obj_id=3, owner_id=11, y=1000.0)  # artillery excluded
        fwd, max_p = attack_ab._count_forward_mobile(w, 11, 7800.0, 15800.0)
        self.assertEqual(fwd, 1)
        self.assertAlmostEqual(max_p, 5800.0 / 15800.0, places=4)

        ai = w.add_player(obj_id=11, currency=450.0, states={"TECH_MECH_AdvArtillery_1"})
        host = _StubHost(w)
        handles = SimpleNamespace(world=w, ai_player=ai)
        spec = SimpleNamespace(ai_siege_artillery_count=2)
        attack_ab._apply_stock_arm_limits(host, handles, spec, "stock", scout_min=25)
        self.assertEqual(host.get_user_global("AIData")["MaxAttackSize"], 12)
        self.assertEqual(host.prebattle_calls, [])

        attack_ab._apply_stock_arm_limits(host, handles, spec, "stock_dialed", scout_min=25)
        self.assertEqual(host.get_user_global("AIData")["MaxAttackSize"], 40)
        self.assertEqual(host.get_user_global("AIData")["Managers"]["AbilityManager"]["FiredSiegeArtillery"], -999999)
        self.assertEqual(host.prebattle_calls, [(11, 3)])

    def test_call_off_edges_and_run_one_arm_and_summarize(self) -> None:
        rt = _make_stub_runtime()
        spec = SimpleNamespace(
            scenario_id="mid_01",
            seed=42,
            battle_duration_s=30.0,
            prebattle_offset_s=1.0,
            ai_currency=500.0,
            ai_siege_artillery_count=1,
            ai_researched_techs=("TECH_MECH_AdvArtillery_1",),
        )
        m_stk = attack_ab.run_one_arm(spec, "stock", runtime=rt)
        m_dia = attack_ab.run_one_arm(spec, "stock_dialed", runtime=rt)
        m_v2 = attack_ab.run_one_arm(spec, "v2", runtime=rt)
        self.assertEqual(m_stk["cp_success"], 1.0)
        self.assertEqual(m_dia["v2_call_offs"], 0)
        self.assertEqual(m_v2["v2_mode"], "attack")
        self.assertEqual(m_v2["v2_call_offs"], 2)
        self.assertEqual(m_v2["sim_commit"], "abc12345")
        with self.assertRaises(ValueError):
            attack_ab.run_one_arm(spec, "bogus_arm", runtime=rt)

        self.assertEqual(attack_ab._wilcoxon_p([1.0, 2.0], [1.0, 2.0]), 1.0)
        self.assertEqual(attack_ab._fmt_p(None), "   n/a")
        ctx = attack_ab.EraReportContext(era="mid", commit="deadbeef1234", sim_commit="abc12345", duration_s=30.0)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            era_sum = attack_ab._summarize_era(ctx, [m_stk], [m_dia], [m_v2])
        self.assertIn("sim=abc12345", buf.getvalue())
        self.assertEqual(era_sum["v2_modes"], ["attack"])
        self.assertEqual(era_sum["v2_avg_ticks"], 12.0)

    def test_make_era_suite_early_mid_late_overrides(self) -> None:
        rt = _make_stub_runtime()
        early = attack_ab.make_era_suite("early", 2, 100, 300.0, runtime=rt)
        mid = attack_ab.make_era_suite("mid", 2, 100, 300.0, runtime=rt)
        late = attack_ab.make_era_suite("late", 2, 100, 300.0, runtime=rt)
        self.assertEqual((early[0].ai_tank_stock, mid[0].ai_tank_stock, late[0].ai_tank_stock), (0, 2, 3))
        self.assertEqual(early[0].ai_researched_techs, ())
        self.assertEqual(mid[0].ai_researched_techs, attack_ab.MID_TECHS)
        self.assertEqual(late[0].ai_researched_techs, attack_ab.LATE_TECHS)
        self.assertTrue(late[0].use_razorwire and late[0].has_late_war_tech)

    def test_p222c_controlled_order_modes_and_p223b_calloff_timing(self) -> None:
        rt = _make_stub_runtime()
        for mode in ("move_only", "attack_order", "storm_trench"):
            m = real_runs.run_p222c_controlled(order_mode=mode, suppress_both=(mode == "storm_trench"), runtime=rt)
            self.assertEqual(m["order_mode"], mode)
        m_open = real_runs.run_p222c_controlled(order_mode="attack_order", trenched=False, runtime=rt)
        self.assertEqual(m_open["order_mode"], "attack_order")
        with self.assertRaises(ValueError):
            real_runs.run_p222c_controlled(order_mode="invalid", runtime=rt)

        m_223b = real_runs.run_p223b_lua(duration_s=30.0, runtime=rt)
        self.assertEqual(m_223b["v2_call_offs"], 2)
        self.assertEqual(m_223b["first_dmg_s"], 1.0)
        self.assertEqual(m_223b["first_calloff_s"], 9.0)
        self.assertEqual(m_223b["calloff_delay_s"], 8.0)

    def test_attack_ab_cli_validation(self) -> None:
        args = attack_ab.parse_args(["--seeds", "2", "--eras", "early,late", "--duration", "120"])
        self.assertEqual(args.era_list, ["early", "late"])
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            attack_ab.parse_args(["--seeds", "0"])
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            attack_ab.parse_args(["--eras", "bogus"])

    def test_real_runs_skirmish_mode_and_feint_json_out(self) -> None:
        rt = _make_stub_runtime()
        _StubWorld.created_configs.clear()
        real_runs.run_p222c_lua(runtime=rt)
        real_runs.run_p221c_lua(runtime=rt)
        real_runs.run_p220f_lua(runtime=rt)
        real_runs.run_p222b_lua(runtime=rt)
        real_runs.run_p223b_lua(duration_s=20.0, runtime=rt)
        modes = [cfg["is_campaign"] for cfg in _StubWorld.created_configs]
        self.assertEqual(modes, [True, False, False, True, False])

        with tempfile.TemporaryDirectory() as tmp:
            out_path = Path(tmp) / "feint.json"
            with contextlib.redirect_stdout(io.StringIO()):
                real_runs.main(["--mode", "feint", "--json-out", str(out_path)], runtime=rt)
            data = json.loads(out_path.read_text(encoding="utf-8"))
            self.assertEqual(data["sim_commit"], "abc12345")
            self.assertIn("no_feint", data)
            self.assertIn("with_feint", data)
            self.assertFalse(data["no_feint"]["with_feint"])
            self.assertTrue(data["with_feint"]["with_feint"])

    def test_real_run_benchmarks_and_ab_metrics_complete(self) -> None:
        for run_id in ("P222c", "P221c", "P220f", "P222b", "P223b"):
            bench = real_runs.REAL_RUN_BENCHMARKS[run_id]
            self.assertEqual(bench.run_id, run_id)
            self.assertGreater(bench.duration_s, 0.0)
            self.assertEqual(bench.real_cps_captured, 0)
            self.assertGreaterEqual(bench.real_ai_hp_lost, 0.0)
            self.assertGreaterEqual(bench.real_enemy_hp_lost, 0.0)
            self.assertTrue(bench.real_notes)
        self.assertEqual(set(attack_ab.ERA_SEEDS), {"early", "mid", "late"})
        for key in ("real_assault_rate", "lone_scouts_sent", "defender_reserve_shifts", "hq_reinforcements_spawned"):
            self.assertIn(key, attack_ab.METRICS_TO_REPORT)


if __name__ == "__main__":
    unittest.main()
