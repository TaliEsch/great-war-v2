"""Lightweight pure-Python practice opponent for offline simulations without stock Lua.

When local game Lua is available, `replay.py` boots the real unmodified base-game stock AI
(`TGWAI.lua` via `STRATEGY_ROUTER` with `V2_ActiveStrategy.id = "stock"`). This module serves
solely as the deterministic offline fallback when stock Lua is absent: it splits troops across
left and right wings, vacates trenches more aggressively on attack, brings fresh reinforcement
waves (with tank tech gating), and assaults occupied trenches/HQs normally. It is a practice
opponent, never a calibration yardstick, and does not claim P311a V2 recordings were pure stock AI.
"""

from __future__ import annotations

import math
import random
import sys
from dataclasses import dataclass, field
from typing import Any

if __package__:
    from . import deployment, earthworks, sim_truth
else:
    import deployment
    import earthworks
    import sim_truth

# Decision cadence and wave staging delays (seconds of battle clock).
STOCK_TICK_INTERVAL_S = 2.0  # Matches stock manager 2 s polling cadence.
ATTACK_WAVE1_DELAY_S = 10.0  # Initial staging window before launching first attack wing.
ATTACK_WAVE2_DELAY_S = 45.0  # Staggered second wing launch so wings press sequentially.
DEFEND_PROBE1_DELAY_S = 75.0  # Initial hold before detaching first defensive flank probe.
DEFEND_PROBE2_DELAY_S = 240.0  # Later counter-probe on opposite wing once battle develops.

# Reinforcement cadence, batch sizes, and stock XML unit costs/caps.
ATTACK_REINF_INTERVAL_S = 30.0  # Attack reinforcement wave cadence (seconds).
DEFEND_REINF_INTERVAL_S = 140.0  # Defensive replacement cadence (seconds).
DEFEND_EARLY_REINF_S = 30.0  # Early-battle guard window before capping defensive replacements.
ATTACK_REINF_BATCH = 3  # Companies requested per offensive reinforcement wave.
DEFEND_REINF_BATCH = 2  # Companies requested per defensive reinforcement wave.
INFANTRY_REINF_COST = 20.0  # Approximate stock rifle company tactical price (XML 15-25 Supply).
TANK_REINF_COST = 90.0  # Approximate stock heavy/medium tank tactical price (XML 75-110 Supply).
TANK_UNLOCK_TECH = "TECH_MECH_MechWarfare_1"  # Stock XML unit voter tech gating tank spawns.
DEFEND_INITIAL_TANKS = 2  # Initial armour reserve cap when tanks are unlocked on defence.
ATTACK_TANK_START_S = 160.0  # Earliest battle time an attacker wave mixes in a tank.
ATTACK_TANK_MOD = 7  # Mix 1 tank per 7 reinforced companies when tech & Supply permit.
ATTACK_TANK_REM = 5  # Offset so first mixed tank arrives in wave 2, not wave 1.
ATTACK_MAX_REINF = 20  # Upper bound on total offensive reinforcements per battle.
DEFEND_MAX_REINF = 6  # Upper bound on total defensive reinforcements per battle.

# Artillery barrage timing & stock XML cost/effect defaults (Light Suppression barrage).
ARTY_BARRAGE_COST = 35.0  # Approximate barrage reserve threshold before firing support.
ARTY_BARRAGE_CD_S = 45.0  # Cooldown between stock-style periodic artillery salvos.
ARTY_MISS_RETRY_S = 10.0  # Backoff when no spotted enemy lies inside gun arc/range.
ARTY_DELAY_S = 3.5  # Stock artillery shell flight delay (seconds).
ARTY_RADIUS_U = 650.0  # Standard area barrage effective radius (world units).
ARTY_HP_DAMAGE = 45.0  # Standard light barrage per-strike HP damage.
ARTY_MORALE_DAMAGE = 20.0  # Standard light barrage per-strike morale shock.

# Spatial thresholds (world units) and group sizing.
ENEMY_TRENCH_GUARD_RADIUS_U = sim_truth.CP_TRACKING_DISTANCE * 3.0  # Front belt guarding a flank CP.
WING_DIRECT_ASSIGN_X_U = 3500.0  # Units beyond +/-3500 u of map centre keep their natural wing.
ATTACK_HQ_KEEP_MIN_COS = 6  # Retain HQ guard only while attacker still fields >6 companies.
ATTACK_REAR_GUARD_COUNT = 3  # Small rear security detachment kept in own trenches on attack.
DEFEND_PROBE_SIZE = 6  # Companies detached on first defensive flank counterattack.
DEFEND_PROBE2_SIZE = 7  # Companies detached on second defensive flank counterattack.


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


def _trench_capacity(obj: Any) -> int:
    """Return explicit integer garrison capacity for `obj` (0 for non-garrisonable works)."""
    raw = getattr(obj, "max_occupation", None)
    if raw is not None:
        return max(0, int(raw))
    xml_occ = sim_truth.xml_structure_max_occupation(str(getattr(obj, "obj_type", "")))
    return max(0, int(xml_occ)) if xml_occ is not None else 0


@dataclass
class StockAICommander:
    """Deterministic pure-Python practice opponent for Attack or Defend role."""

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
        """Advance opponent decisions on `world` when in the tactical battle phase."""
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
        if deployment.is_hq_object(obj):
            ctx["own_hq" if obj.team_id == team_id else "enemy_hq"] = obj
        elif deployment.is_cp_object(obj):
            ctx["own_cps" if obj.capture_owning_team == team_id else "enemy_cps"].append(obj)
        elif earthworks.classify_object(obj) == "trench" and _trench_capacity(obj) > 0:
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
        ctx["enemy_cos"].sort(key=lambda o: o.id)
        ctx["enemy_cps"].sort(key=lambda o: o.id)
        ctx["own_arty"].sort(key=lambda o: o.id)
        all_cps = ctx["own_cps"] + ctx["enemy_cps"]
        ctx["mid_x"] = sum(cp.x for cp in all_cps) / len(all_cps) if all_cps else 0.0
        return ctx

    def _wing_defence_score(self, cp: Any, enemy_cos: list[Any]) -> int:
        return sum(1 for e in enemy_cos if _dist(e, cp) <= ENEMY_TRENCH_GUARD_RADIUS_U)

    def _pick_reinf_type(self, player: Any, elapsed: float) -> tuple[str, float]:
        is_allies = player.faction == "Faction1"
        has_tank_tech = TANK_UNLOCK_TECH in getattr(player, "states", ())
        want_tank = has_tank_tech and (
            (
                self.role == "defend"
                and self._reinforcements_called < DEFEND_INITIAL_TANKS
                and player.currency >= TANK_REINF_COST * 2.0
            )
            or (
                self.role == "attack"
                and elapsed >= ATTACK_TANK_START_S
                and self._reinforcements_called % ATTACK_TANK_MOD == ATTACK_TANK_REM
                and player.currency >= TANK_REINF_COST * 2.0
            )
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
        focus = ctx["enemy_cps"][0] if (self.role == "attack" and ctx["enemy_cps"]) else ctx["own_hq"]
        tx = float(focus.x) if focus is not None else 0.0
        ty = float(focus.y) if focus is not None else 0.0
        ent = deployment.pick_nearest_entrance(world, self.player_id, tx, ty)
        if ent is not None:
            spawn_xy = (ent.x, ent.y)
        else:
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
            jitter = self._rng.uniform(-450.0, 450.0)
            edge = ent.edge if ent is not None else "north"
            sx = float(spawn_xy[0]) + (0.0 if edge in ("east", "west") else jitter)
            sy = float(spawn_xy[1]) + (jitter if edge in ("east", "west") else 0.0)
            (xmin, ymin), (xmax, ymax) = deployment.world_bounds(world)
            sx = max(xmin, min(xmax, sx))
            sy = max(ymin, min(ymax, sy))
            comp = world.add_company(
                obj_type=unit_type,
                owner_id=self.player_id,
                x=sx,
                y=sy,
            )
            if hasattr(world, "record"):
                world.record(
                    "spawn_reinforcement",
                    company_id=comp.id,
                    obj_type=comp.obj_type,
                    owner_id=self.player_id,
                    x=comp.x,
                    y=comp.y,
                    target_x=tx,
                    target_y=ty,
                    cost=cost,
                    is_aircraft=False,
                    direct_placed=False,
                    entrance_id=ent.obj_id if ent is not None else None,
                    entrance_edge=ent.edge if ent is not None else "edge",
                    entrance_x=float(spawn_xy[0]),
                    entrance_y=float(spawn_xy[1]),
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
        for gun in ctx["own_arty"]:
            min_r, max_r, _ = sim_truth.artillery_range_bounds(gun.obj_type)
            for target in spotted:
                d = _dist(gun, target)
                if min_r <= d <= max_r and sim_truth.is_in_artillery_arc(gun, target.x, target.y, "AREA_BARRAGE"):
                    player.currency -= ARTY_BARRAGE_COST
                    world.schedule_area_strike(
                        owner_id=self.player_id,
                        kind="LIGHT_ARTY_BARRAGE",
                        x=float(target.x),
                        y=float(target.y),
                        delay_s=ARTY_DELAY_S,
                        radius=ARTY_RADIUS_U,
                        hp_damage=ARTY_HP_DAMAGE,
                        morale_damage=ARTY_MORALE_DAMAGE,
                        suppress_s=sim_truth.ROLLING_SUPPRESS_S,
                        damage_type="Damage_Artillery",
                    )
                    self._next_arty_at = elapsed + ARTY_BARRAGE_CD_S
                    return
        self._next_arty_at = elapsed + ARTY_MISS_RETRY_S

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

        # All flank CPs captured: storm enemy HQ with standard trench-assault rules.
        enemy_hq = ctx["enemy_hq"]
        if enemy_hq is None:
            return
        for comp in comps:
            if _is_infantry(comp):
                self._issue_order(world, comp, "garrison", (enemy_hq.x, enemy_hq.y), target_id=enemy_hq.id)
            else:
                self._issue_order(world, comp, "attack", (enemy_hq.x, enemy_hq.y))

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
        if len(active_cos) > ATTACK_REAR_GUARD_COUNT + 4:
            rear_sorted = sorted(active_cos, key=lambda c: _dist(c, own_hq) if own_hq else c.id)
            rear_ids = {c.id for c in rear_sorted[:ATTACK_REAR_GUARD_COUNT] if c.occupied_trench_id is not None}
            active_cos = [c for c in active_cos if c.id not in rear_ids]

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
        garrisonable = [tr for tr in ctx["own_trenches"] if _trench_capacity(tr) > 0]
        if not garrisonable:
            return
        occ_counts: dict[int, int] = {}
        for c in ctx["own_cos"]:
            if c.occupied_trench_id is not None:
                occ_counts[c.occupied_trench_id] = occ_counts.get(c.occupied_trench_id, 0) + 1
        for comp in comps:
            if not _is_infantry(comp) or comp.occupied_trench_id is not None:
                continue
            free = [tr for tr in garrisonable if occ_counts.get(tr.id, 0) < _trench_capacity(tr)]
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

        reserve_open = [c for c in ctx["own_cos"] if c.id not in active_probe_ids and c.occupied_trench_id is None]
        if reserve_open:
            self._return_to_trenches(world, reserve_open, ctx)


def install_stock_ai(world: Any, player: Any, *, role: str = "attack", seed: int = 0) -> StockAICommander:
    """Attach a `StockAICommander` to `world` via its physics hook list and return it."""
    cmd = StockAICommander(player_id=player.id, role=role, seed=seed)
    world.add_physics_hook(lambda w, _dt: cmd.step(w))
    return cmd
