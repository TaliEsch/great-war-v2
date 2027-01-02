"""Faithful pure-Python opponent model of the base game's stock tactical AI.

Models the verified behavior of the base game's own tactical AI observed in live recordings
(both Attack and Defend roles): lower trench occupancy than V2, splitting forces across left and
right wings, assaulting occupied trenches in melee to open flank flags, and calling fresh
reinforcement waves up to population cap. Intended as a selectable opponent (`--attacker-cmd stock`
/ `--defender-cmd stock`), never as the evaluation yardstick.
"""

from __future__ import annotations

import math
import random
import sys
from dataclasses import dataclass, field
from typing import Any

from . import sim_truth

STOCK_TICK_INTERVAL_S = 2.0
ATTACK_WAVE1_DELAY_S = 10.0
ATTACK_WAVE2_DELAY_S = 55.0
DEFEND_PROBE1_DELAY_S = 75.0
DEFEND_PROBE2_DELAY_S = 240.0
ATTACK_REINF_INTERVAL_S = 30.0
DEFEND_REINF_INTERVAL_S = 140.0
DEFEND_EARLY_REINF_S = 30.0
ATTACK_REINF_BATCH = 3
DEFEND_REINF_BATCH = 2
INFANTRY_REINF_COST = 20.0
TANK_REINF_COST = 90.0
DEFEND_INITIAL_TANKS = 2
ATTACK_TANK_START_S = 160.0
ATTACK_TANK_MOD = 7
ATTACK_TANK_REM = 5
HQ_PRESSURE_STANDOFF_U = 1550.0
HQ_STORM_QUOTA = 2
ARTY_BARRAGE_COST = 35.0
ARTY_BARRAGE_CD_S = 45.0
ENEMY_TRENCH_GUARD_RADIUS_U = 6500.0
WING_DIRECT_ASSIGN_X_U = 3500.0
ATTACK_HQ_KEEP_MIN_COS = 6
ATTACK_REAR_GUARD_COUNT = 3
DEFEND_PROBE_SIZE = 6
DEFEND_PROBE2_SIZE = 7
ATTACK_MAX_REINF = 20
DEFEND_MAX_REINF = 6


def _order_cls(world: Any) -> Any:
    """Resolve `CompanyOrder` class from `world`'s module (works on real and stub worlds)."""
    for obj in world.objects.values():
        if getattr(obj, "order", None) is not None:
            return type(obj.order)
    world_mod = type(world).__module__
    if world_mod != "builtins":
        mod = sys.modules.get(world_mod)
        if mod is not None and hasattr(mod, "CompanyOrder"):
            return mod.CompanyOrder
    return _StubOrder


@dataclass
class _StubOrder:
    kind: str
    target_id: int | None = None
    target_x: float | None = None
    target_y: float | None = None


def _is_ground_combat_company(obj: Any, owner_id: int) -> bool:
    return (
        bool(getattr(obj, "valid", False))
        and getattr(obj, "owner_id", None) == owner_id
        and getattr(obj, "classification", "") == "Company"
        and not getattr(obj, "is_artillery", False)
        and not getattr(obj, "is_aircraft", False)
    )


def _is_infantry(obj: Any) -> bool:
    return not getattr(obj, "is_tank", False) and sim_truth.is_base_infantry_company(obj)


def _wing_of_x(x: float, mid_x: float) -> str:
    return "left" if x < mid_x else "right"


def _dist(a: Any, b: Any) -> float:
    return math.hypot(float(a.x) - float(b.x), float(a.y) - float(b.y))


@dataclass
class StockAICommander:
    """Deterministic base-game stock AI opponent controller for Attack or Defend role."""

    player_id: int
    role: str = "attack"
    seed: int = 0
    _rng: random.Random = field(init=False, repr=False)
    _next_tick: float = 0.0
    _battle_start: float | None = None
    _next_reinf_at: float = 18.0
    _reinforcements_called: int = 0
    _next_arty_at: float = 35.0
    _company_wings: dict[int, str] = field(default_factory=dict)
    _probe_ids: dict[str, set[int]] = field(default_factory=lambda: {"left": set(), "right": set()})
    _initial_ground: int = 0

    def __post_init__(self) -> None:
        self._rng = random.Random(self.seed + self.player_id * 97)
        if self.role == "defend":
            self._next_reinf_at = 12.0

    def step(self, world: Any) -> None:
        """Advance stock AI decisions on `world` when in the tactical battle phase."""
        if getattr(world, "game_phase", "GAME_PHASE_TACTICAL_BATTLE") != "GAME_PHASE_TACTICAL_BATTLE":
            return
        if self._battle_start is None:
            self._battle_start = float(world.now)
            self._initial_ground = sum(
                1 for o in world.objects.values() if _is_ground_combat_company(o, self.player_id)
            )
        elapsed = float(world.now) - self._battle_start
        if elapsed + 1e-6 < self._next_tick:
            return
        self._next_tick = elapsed + STOCK_TICK_INTERVAL_S
        player = world.objects.get(self.player_id)
        if player is None or not player.valid:
            return

        ctx = self._gather_context(world, player)
        self._maybe_reinforce(world, player, ctx, elapsed)
        self._maybe_fire_artillery(world, player, ctx, elapsed)
        if self.role == "attack":
            self._step_attack(world, ctx, elapsed)
        else:
            self._step_defend(world, ctx, elapsed)

    def _classify_building(self, obj: Any, team_id: int, ctx: dict[str, Any]) -> None:
        if "HQ" in obj.states:
            ctx["own_hq" if obj.team_id == team_id else "enemy_hq"] = obj
        elif "CapturePoint" in obj.states:
            ctx["own_cps" if obj.capture_owning_team == team_id else "enemy_cps"].append(obj)
        elif not (
            getattr(obj, "is_wire", False)
            or getattr(obj, "is_turret", False)
            or getattr(obj, "is_balloon", False)
            or getattr(obj, "is_mortar_spur", False)
            or getattr(obj, "is_comm_trench", False)
        ):
            ctx["own_trenches" if obj.team_id == team_id else "enemy_trenches"].append(obj)

    def _gather_context(self, world: Any, player: Any) -> dict[str, Any]:
        ctx: dict[str, Any] = {
            "own_cos": [],
            "enemy_cos": [],
            "own_trenches": [],
            "enemy_trenches": [],
            "enemy_cps": [],
            "own_cps": [],
            "own_hq": None,
            "enemy_hq": None,
            "own_arty": [],
        }
        for obj in world.objects.values():
            if not obj.valid:
                continue
            cls = getattr(obj, "classification", "")
            if cls == "Building":
                self._classify_building(obj, player.team_id, ctx)
            elif cls == "Company":
                is_arty = bool(getattr(obj, "is_artillery", False))
                is_air = bool(getattr(obj, "is_aircraft", False))
                if obj.owner_id == self.player_id:
                    if is_arty:
                        ctx["own_arty"].append(obj)
                    elif not is_air:
                        ctx["own_cos"].append(obj)
                elif obj.team_id != player.team_id and not is_arty and not is_air:
                    ctx["enemy_cos"].append(obj)
        ctx["own_cos"].sort(key=lambda o: o.id)
        ctx["enemy_cps"].sort(key=lambda o: o.id)
        all_cps = ctx["own_cps"] + ctx["enemy_cps"]
        ctx["mid_x"] = sum(cp.x for cp in all_cps) / len(all_cps) if all_cps else 0.0
        return ctx

    def _wing_defence_score(self, cp: Any, enemy_cos: list[Any]) -> int:
        return sum(1 for e in enemy_cos if _dist(e, cp) <= ENEMY_TRENCH_GUARD_RADIUS_U)

    def _pick_reinf_type(self, player: Any, elapsed: float) -> tuple[str, float]:
        is_allies = player.faction == "Faction1"
        want_tank = (
            self.role == "defend"
            and self._reinforcements_called < DEFEND_INITIAL_TANKS
            and player.currency >= TANK_REINF_COST * 2.0
        ) or (
            self.role == "attack"
            and elapsed >= ATTACK_TANK_START_S
            and self._reinforcements_called % ATTACK_TANK_MOD == ATTACK_TANK_REM
            and player.currency >= TANK_REINF_COST * 2.0
        )
        if want_tank:
            return ("COMPANY_TANK_BRITISH_M4" if is_allies else "COMPANY_TANK_GERMAN_A7V"), TANK_REINF_COST
        if is_allies:
            pool = ("COMPANY_INFANTRY_BRITISH", "COMPANY_INFANTRY_FRENCH", "COMPANY_INFANTRY_BRITISH_ELITE")
        else:
            pool = ("COMPANY_INFANTRY_GERMAN", "COMPANY_INFANTRY_GERMAN_ELITE", "COMPANY_INFANTRY_GERMAN_CONSCRIPT")
        return pool[self._reinforcements_called % len(pool)], INFANTRY_REINF_COST

    def _maybe_reinforce(self, world: Any, player: Any, ctx: dict[str, Any], elapsed: float) -> None:
        if elapsed < self._next_reinf_at:
            return
        max_reinf = ATTACK_MAX_REINF if self.role == "attack" else DEFEND_MAX_REINF
        if self._reinforcements_called >= max_reinf:
            return
        max_pop = int(getattr(player, "max_population", 30) or 30)
        cur_pop = len(ctx["own_cos"])
        if (
            self.role == "defend"
            and elapsed > DEFEND_EARLY_REINF_S
            and cur_pop >= self._initial_ground + DEFEND_INITIAL_TANKS
        ):
            self._next_reinf_at = elapsed + DEFEND_EARLY_REINF_S
            return
        batch = ATTACK_REINF_BATCH if self.role == "attack" else DEFEND_REINF_BATCH
        spawn_xy = getattr(world, "spawn_points", {}).get(self.player_id)
        if spawn_xy is None:
            hq = ctx["own_hq"]
            spawn_xy = (float(hq.x), float(hq.y)) if hq is not None else (0.0, 9000.0)
        for spawned in range(batch):
            if cur_pop + spawned >= max_pop or self._reinforcements_called >= max_reinf:
                break
            unit_type, cost = self._pick_reinf_type(player, elapsed)
            if player.currency < cost:
                break
            player.currency -= cost
            jitter_x = self._rng.uniform(-450.0, 450.0)
            comp = world.add_company(
                obj_type=unit_type,
                owner_id=self.player_id,
                x=float(spawn_xy[0]) + jitter_x,
                y=float(spawn_xy[1]),
            )
            on_created = getattr(world, "_on_external_object_created", None)
            if callable(on_created):
                on_created(comp.id)
            ctx["own_cos"].append(comp)
            self._reinforcements_called += 1
        interval = ATTACK_REINF_INTERVAL_S if self.role == "attack" else DEFEND_REINF_INTERVAL_S
        self._next_reinf_at = elapsed + interval

    def _maybe_fire_artillery(self, world: Any, player: Any, ctx: dict[str, Any], elapsed: float) -> None:
        if elapsed < self._next_arty_at or not ctx["own_arty"] or not ctx["enemy_cos"]:
            return
        if player.currency < ARTY_BARRAGE_COST or not hasattr(world, "schedule_area_strike"):
            return
        spotted = [e for e in ctx["enemy_cos"] if world.can_see_position(self.player_id, e.x, e.y)]
        if not spotted:
            return
        target = spotted[0]
        for gun in ctx["own_arty"]:
            min_r, max_r, _ = sim_truth.artillery_range_bounds(gun.obj_type)
            d = _dist(gun, target)
            if min_r <= d <= max_r and sim_truth.is_in_artillery_arc(gun, target.x, target.y, "AREA_BARRAGE"):
                player.currency -= ARTY_BARRAGE_COST
                world.schedule_area_strike(
                    owner_id=self.player_id,
                    kind="LIGHT_ARTY_BARRAGE",
                    x=float(target.x),
                    y=float(target.y),
                    delay_s=3.5,
                    radius=650.0,
                    hp_damage=45.0,
                    morale_damage=20.0,
                    suppress_s=6.0,
                    damage_type="Damage_Artillery",
                )
                self._next_arty_at = elapsed + ARTY_BARRAGE_CD_S
                return

    def _issue_order(
        self,
        world: Any,
        comp: Any,
        kind: str,
        target_xy: tuple[float, float],
        target_id: int | None = None,
    ) -> None:
        if "InMeleeCombat" in comp.states:
            return
        if comp.occupied_trench_id is not None and comp.occupied_trench_id != target_id:
            if hasattr(world, "exit_trench_physical"):
                world.exit_trench_physical(comp.id)
            else:
                comp.occupied_trench_id = None
                comp.states.discard("InTrench")
                comp.states.discard("ManningTrench")
        order_cls = _order_cls(world)
        comp.order = order_cls(
            kind=kind, target_id=target_id, target_x=float(target_xy[0]), target_y=float(target_xy[1])
        )

    def _enemy_trench_blocking_wing(self, wing: str, mid_x: float, ctx: dict[str, Any], target_cp: Any) -> Any | None:
        occupied_ids = {
            e.occupied_trench_id
            for e in ctx["enemy_cos"]
            if e.occupied_trench_id is not None and _wing_of_x(e.x, mid_x) == wing
        }
        candidates = [
            tr
            for tr in ctx["enemy_trenches"]
            if tr.id in occupied_ids and _dist(tr, target_cp) <= ENEMY_TRENCH_GUARD_RADIUS_U
        ]
        if not candidates:
            return None
        own_hq = ctx["own_hq"]
        if own_hq is not None:
            return min(candidates, key=lambda tr: _dist(tr, own_hq))
        return candidates[0]

    def _order_wing_assault(
        self, world: Any, comps: list[Any], wing: str, target_cp: Any | None, ctx: dict[str, Any]
    ) -> None:
        mid_x = ctx["mid_x"]
        if target_cp is not None:
            blocking_tr = self._enemy_trench_blocking_wing(wing, mid_x, ctx, target_cp)
            inf_comps = [c for c in comps if _is_infantry(c)]
            if blocking_tr is not None:
                n_def = sum(1 for e in ctx["enemy_cos"] if e.occupied_trench_id == blocking_tr.id)
                assault_quota = min(len(inf_comps), max(3, n_def + 2))
            else:
                assault_quota = 0
            assault_ids = {c.id for c in inf_comps[:assault_quota]}
            for comp in comps:
                if blocking_tr is not None and comp.id in assault_ids:
                    self._issue_order(world, comp, "garrison", (blocking_tr.x, blocking_tr.y), target_id=blocking_tr.id)
                else:
                    off_x = ((comp.id % 5) - 2) * 180.0
                    off_y = (((comp.id // 5) % 3) - 1) * 180.0
                    self._issue_order(world, comp, "attack", (target_cp.x + off_x, target_cp.y + off_y))
            return

        # All flank CPs captured: apply pressure cordon outside enemy HQ (never piling into garrisoned HQ).
        enemy_hq = ctx["enemy_hq"]
        if enemy_hq is None:
            return
        hq_defenders = [e for e in ctx["enemy_cos"] if e.occupied_trench_id == enemy_hq.id]
        sign_y = 1.0 if (ctx["own_hq"] is not None and ctx["own_hq"].y > enemy_hq.y) else -1.0
        for idx, comp in enumerate(comps):
            if not hq_defenders and idx < HQ_STORM_QUOTA and _is_infantry(comp):
                self._issue_order(world, comp, "garrison", (enemy_hq.x, enemy_hq.y), target_id=enemy_hq.id)
            else:
                spread_x = ((idx % 5) - 2) * 320.0
                stand_y = enemy_hq.y + sign_y * HQ_PRESSURE_STANDOFF_U
                self._issue_order(world, comp, "move", (enemy_hq.x + spread_x, stand_y))

    def _step_attack(self, world: Any, ctx: dict[str, Any], elapsed: float) -> None:
        if elapsed < ATTACK_WAVE1_DELAY_S:
            return
        mid_x = ctx["mid_x"]
        enemy_cps = ctx["enemy_cps"]
        cps_by_wing: dict[str, Any] = {}
        for cp in sorted(enemy_cps, key=lambda c: self._wing_defence_score(c, ctx["enemy_cos"])):
            w = _wing_of_x(cp.x, mid_x)
            cps_by_wing.setdefault(w, cp)
        ordered_wings = list(cps_by_wing.keys()) or ["right", "left"]
        primary_wing = ordered_wings[0]
        secondary_wing = (
            ordered_wings[1] if len(ordered_wings) > 1 else ("left" if primary_wing == "right" else "right")
        )

        own_hq = ctx["own_hq"]
        active_cos = [
            c
            for c in ctx["own_cos"]
            if not (
                own_hq is not None
                and c.occupied_trench_id == own_hq.id
                and len(ctx["own_cos"]) > ATTACK_HQ_KEEP_MIN_COS
            )
        ]
        # Keep only a tiny rear HQ garrison (low trench share matching River B ~18%).
        if len(active_cos) > ATTACK_REAR_GUARD_COUNT + 4:
            rear_sorted = sorted(active_cos, key=lambda c: _dist(c, own_hq) if own_hq else c.id)
            rear_ids = {c.id for c in rear_sorted[:ATTACK_REAR_GUARD_COUNT] if c.occupied_trench_id is not None}
            active_cos = [c for c in active_cos if c.id not in rear_ids]

        # Assign each company permanently to left or right wing, balancing both wings.
        left_cos: list[Any] = []
        right_cos: list[Any] = []
        for comp in active_cos:
            w = self._company_wings.get(comp.id)
            if w is None:
                if abs(comp.x - mid_x) > WING_DIRECT_ASSIGN_X_U:
                    w = _wing_of_x(comp.x, mid_x)
                else:
                    w = "left" if len(left_cos) <= len(right_cos) else "right"
                self._company_wings[comp.id] = w
            (left_cos if w == "left" else right_cos).append(comp)

        wing_map = {"left": left_cos, "right": right_cos}
        self._order_wing_assault(world, wing_map[primary_wing], primary_wing, cps_by_wing.get(primary_wing), ctx)
        if elapsed >= ATTACK_WAVE2_DELAY_S:
            sec_cp = cps_by_wing.get(secondary_wing) or cps_by_wing.get(primary_wing)
            self._order_wing_assault(world, wing_map[secondary_wing], secondary_wing, sec_cp, ctx)

    def _select_probe_group(self, wing: str, desired: int, ctx: dict[str, Any]) -> list[Any]:
        mid_x = ctx["mid_x"]
        live_by_id = {c.id: c for c in ctx["own_cos"]}
        group = [live_by_id[cid] for cid in list(self._probe_ids[wing]) if cid in live_by_id]
        self._probe_ids[wing] = {c.id for c in group}
        other_wing = "left" if wing == "right" else "right"
        other_ids = self._probe_ids[other_wing]
        if len(group) < desired:
            own_hq = ctx["own_hq"]
            candidates = [
                c
                for c in ctx["own_cos"]
                if c.id not in self._probe_ids[wing]
                and c.id not in other_ids
                and (own_hq is None or c.occupied_trench_id != own_hq.id)
            ]
            # Prefer units already on this wing (or tanks) near the front.
            candidates.sort(
                key=lambda c: (
                    0 if (_wing_of_x(c.x, mid_x) == wing or getattr(c, "is_tank", False)) else 1,
                    abs(c.y),
                )
            )
            for c in candidates[: max(0, desired - len(group))]:
                group.append(c)
                self._probe_ids[wing].add(c.id)
        return group

    def _return_to_trenches(self, world: Any, comps: list[Any], ctx: dict[str, Any]) -> None:
        if not ctx["own_trenches"]:
            return
        occ_counts: dict[int, int] = {}
        for c in ctx["own_cos"]:
            if c.occupied_trench_id is not None:
                occ_counts[c.occupied_trench_id] = occ_counts.get(c.occupied_trench_id, 0) + 1
        for comp in comps:
            if not _is_infantry(comp) or comp.occupied_trench_id is not None:
                continue
            free = [
                tr
                for tr in ctx["own_trenches"]
                if occ_counts.get(tr.id, 0) < max(1, int(getattr(tr, "max_occupation", 2) or 2))
            ]
            if not free:
                break
            best_tr = min(free, key=lambda tr: _dist(comp, tr))
            occ_counts[best_tr.id] = occ_counts.get(best_tr.id, 0) + 1
            self._issue_order(world, comp, "garrison", (best_tr.x, best_tr.y), target_id=best_tr.id)

    def _step_defend(self, world: Any, ctx: dict[str, Any], elapsed: float) -> None:
        mid_x = ctx["mid_x"]
        enemy_cps = sorted(ctx["enemy_cps"], key=lambda c: self._wing_defence_score(c, ctx["enemy_cos"]))
        cps_by_wing: dict[str, Any] = {}
        for cp in enemy_cps:
            cps_by_wing.setdefault(_wing_of_x(cp.x, mid_x), cp)
        ordered_wings = list(cps_by_wing.keys())

        # Keep majority of force garrisoned in trenches (~70-80% K-tick share), detaching
        # timed flank counterattack groups onto undefended/weak wings without rushing enemy HQ.
        active_probe_ids: set[int] = set()
        if elapsed >= DEFEND_PROBE1_DELAY_S and ordered_wings:
            w1 = ordered_wings[0]
            desired = (
                DEFEND_PROBE2_SIZE
                if self._wing_defence_score(cps_by_wing[w1], ctx["enemy_cos"]) > 0
                else DEFEND_PROBE_SIZE
            )
            g1 = self._select_probe_group(w1, desired, ctx)
            active_probe_ids.update(c.id for c in g1)
            self._order_wing_assault(world, g1, w1, cps_by_wing[w1], ctx)
        if elapsed >= DEFEND_PROBE2_DELAY_S and len(ordered_wings) > 1:
            w2 = ordered_wings[1]
            g2 = self._select_probe_group(w2, DEFEND_PROBE2_SIZE, ctx)
            active_probe_ids.update(c.id for c in g2)
            self._order_wing_assault(world, g2, w2, cps_by_wing[w2], ctx)

        # Any remaining open infantry not assigned to an active flank probe returns to friendly trenches.
        reserve_open = [c for c in ctx["own_cos"] if c.id not in active_probe_ids and c.occupied_trench_id is None]
        if reserve_open:
            self._return_to_trenches(world, reserve_open, ctx)


def install_stock_ai(world: Any, player: Any, *, role: str = "attack", seed: int = 0) -> StockAICommander:
    """Attach a `StockAICommander` to `world` via its physics hook list and return it."""
    cmd = StockAICommander(player_id=player.id, role=role, seed=seed)
    world.add_physics_hook(lambda w, _dt: cmd.step(w))
    return cmd
