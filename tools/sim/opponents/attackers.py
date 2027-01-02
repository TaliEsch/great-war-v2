"""All 13 fair Attacker practice opponents (8 Player-Lessons + 5 Red-Team)."""

from __future__ import annotations

import random
from typing import Any

from .api import (
    BaseOpponent,
    OpponentAPI,
    Role,
    clamp,
    deploy_in_trenches_two_per,
    deploy_standard_corps,
    dist,
    fire_priority_support,
    nearest_enemy_mg,
    nearest_enemy_wire,
    nearest_work,
    ordered_enemy_cps,
    pick_assault_target_work,
    pick_wood_near,
    reinforce_if_needed,
    safe_fire_heavy,
    safe_fire_suppression,
    select_attacker_target,
    split_flag_holders,
    spread_assault,
    visible_enemy_balloon,
)

COIN_FLIP = 0.5
STAGE_Y = 2200.0
ARTY_CD_FAST = 10.0
ARTY_CD_STD = 11.0
MIN_PROOF_STEPS = 5
MIN_PROOF_SHOTS = 2
MIN_SUP_PROOF = 6
MIN_BLITZ_START_S = 278.0
BLITZ_START_S = 280.0
BLITZ_WAVE2_S = 296.0
FEINT_END_S = 46.0
FEINT_PULLBACK_S = 28.0
EDGE_STAGE_S = 42.0
EDGE_WAVE2_S = 58.0
EDGE_MIN_HP = 0.28
DOUBLE_MIN_HP = 0.35
KILLBOX_HOLD_S = 75.0
BALLOON_HUNT_END_S = 75.0
BALLOON_WAIT_S = 28.0
BALLOON_CLEAR_S = 35.0
YOYO_INTERVAL_S = 32.0
YOYO_MIN_SUPPLY = 70.0
RUSH_SCOUT_S = 30.0
RUSH_COL_DIST = 2800.0
GAP_BREACH_COUNT = 3
MIN_TWO = 2
EARLY_ARTY_S = 4.0
EARLY_SUP_S = 3.0
EARLY_HEAVY_S = 5.0
PREP_FIRE_S = 6.0
GAP_SMOKE_S = 8.0
ARTY_CD_FAST_SUP = 8.0
ARTY_CD_BLITZ = 9.0
ARTY_CD_YOYO = 12.0
ARTY_CD_HEAVY = 18.0
SMOKE_START_S = 12.0
SMOKE_CD_EDGE_S = 48.0
SMOKE_CD_GAP_S = 45.0
EDGE_BAL_CUTOFF_S = 90.0
EDGE_TRENCH_SCAN_U = 3200.0
HEADON_RECON_S = 12.0
HEADON_W1_S = 16.0
HEADON_W2_S = 36.0
HEADON_W3_S = 64.0
FEINT_W2_S = 64.0
RUSH_ENEMY_SCAN_U = 3200.0
RUSH_WIRE_SCAN_U = 2800.0
SUP_W1_S = 12.0
SUP_W2_S = 32.0
BAL_BUST_CD_S = 25.0
BAL_RECON_CD_S = 24.0
BAL_W2_S = 48.0
BAIT_W1_S = 10.0
BAIT_W2_S = 28.0
KILLBOX_SCAN_U = 3600.0
KILLBOX_WOOD_LIMIT = 6
DOUBLE_W1_S = 12.0
DOUBLE_W2_S = 22.0
DOUBLE_W3_S = 34.0
YOYO_ARTY_S = 10.0
YOYO_W1_S = 20.0
YOYO_W2_S = 42.0
SNIPE_ARTY_S = 18.0
SNIPE_W1_S = 22.0
SNIPE_W2_S = 42.0
DECOY_ARTY_S = 16.0
DECOY_W1_S = 24.0
DECOY_W2_S = 44.0
BLITZ_STAGE_START_S = 20.0
BLITZ_STAGE_END_S = 275.0
BLITZ_REINF_S = 220.0
BLITZ_WOOD_DIST_U = 350.0


def _pick_wing_anchor(api: OpponentAPI, rng: random.Random, default_x: float = 4200.0) -> tuple[int, Any, float]:
    wing = -1 if rng.random() < COIN_FLIP else 1
    ecps = ordered_enemy_cps(api, wing)
    anchor = ecps[0] if ecps else api.intel.enemy_hq()
    wx = ecps[0].x if ecps else wing * default_x
    return wing, anchor, wx


class EdgeAndForestOpponent(BaseOpponent):
    name = "edge_and_forest"
    display_name = "edge and forest"
    role: Role = "attacker"
    source = "players"

    def __init__(self) -> None:
        self.wing = -1
        self.guard_ids: set[int] = set()
        self.wood_wp: tuple[float, float] | None = None
        self.last_smoke_t = -999.0
        self.last_arty_t = -999.0
        self.edge_steps = 0
        self.wood_steps = 0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        self.wing = -1 if rng.random() < COIN_FLIP else 1
        (xmin, _), (xmax, ymax) = api.intel.map_bounds()
        ecps = ordered_enemy_cps(api, self.wing)
        edge_cp = ecps[0] if ecps else api.intel.enemy_hq()
        ex = (xmin + 1600.0) if self.wing < 0 else (xmax - 1600.0)
        qx = (xmax - 3200.0) if self.wing < 0 else (xmin + 3200.0)
        wood = pick_wood_near(
            api, ex, (STAGE_Y + edge_cp.y) * 0.5, y_bounds=(edge_cp.y + 800.0, STAGE_Y + 1200.0), max_dist=6500.0
        )
        self.wood_wp = (wood.x, wood.y) if wood is not None else None
        api.dig_heavy_arty(ex * 0.45, min(ymax - 1600.0, 8600.0))
        api.dig_heavy_arty(ex * 0.20, min(ymax - 1200.0, 9000.0))
        trs = [
            tid
            for tid in (
                api.dig_trench(ex, STAGE_Y),
                api.dig_trench(ex - self.wing * 1400.0, STAGE_Y),
                api.dig_trench(ex, STAGE_Y + 1100.0),
                api.dig_trench(ex - self.wing * 1400.0, STAGE_Y + 1100.0),
            )
            if tid is not None
        ]
        q_tr = api.dig_trench(qx, STAGE_Y + 600.0)
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        deploy_standard_corps(api, trs, 20, fallback_xy=(ex - self.wing * 600.0, STAGE_Y + 600.0), spec=(4, 6, 2))
        for _ in range(MIN_TWO):
            gid = api.deploy_company("regular", qx, STAGE_Y + 600.0, trench_id=q_tr)
            if gid is not None:
                self.guard_ids.add(gid)

    def _fire_edge_support(
        self, api: OpponentAPI, t: float, edge_cp: Any, target_cp: Any, aim_xy: tuple[float, float]
    ) -> None:
        if t >= EARLY_ARTY_S and t - self.last_arty_t >= ARTY_CD_STD:
            bal = visible_enemy_balloon(api)
            if (bal and t < EDGE_BAL_CUTOFF_S and safe_fire_heavy(api, bal.x, bal.y, target_cp)) or (
                fire_priority_support(api, target_cp, aim_xy, mg_radius=4400.0)
            ):
                self.last_arty_t = t
        if (
            t >= SMOKE_START_S
            and t - self.last_smoke_t >= SMOKE_CD_EDGE_S
            and api.intel.has_tech("TECH_MECH_OrdersSmokeRounds")
        ):
            smx = self.wood_wp[0] if self.wood_wp else edge_cp.x
            smy = (self.wood_wp[1] + edge_cp.y) * 0.5 if self.wood_wp else edge_cp.y + 1800.0
            if api.fire_smoke(smx, smy):
                self.last_smoke_t = t

    def _step_edge_assault(
        self, api: OpponentAPI, t: float, edge_cp: Any, assault: list[Any], bounds_x: tuple[float, float]
    ) -> None:
        xmin, xmax = bounds_x
        stage_x = self.wood_wp[0] if self.wood_wp else (xmin + 1400.0 if self.wing < 0 else xmax - 1400.0)
        stage_y = self.wood_wp[1] if self.wood_wp else edge_cp.y + 2400.0
        if t < EDGE_STAGE_S:
            for idx, c in enumerate(assault):
                if not c.in_melee:
                    api.order_move(
                        c.id, stage_x - self.wing * (idx % 3) * 380.0, stage_y + (idx // 3) * 380.0, column=True
                    )
            return
        fit = [c for c in assault if c.hp_frac >= EDGE_MIN_HP or c.is_tank]
        wing_trs = sorted(
            [
                w
                for w in api.intel.revealed_works()
                if w.is_firing_trench
                and w.my_occupants == 0
                and dist(w.x, w.y, edge_cp.x, edge_cp.y) <= EDGE_TRENCH_SCAN_U
            ],
            key=lambda w: (-w.x * self.wing, -w.y),
        )
        if wing_trs:
            for idx, c in enumerate(fit[:7]):
                if not c.in_melee:
                    tr = wing_trs[min(idx // 2, len(wing_trs) - 1)]
                    api.order_attack_pos(c.id, tr.x, tr.y)
        else:
            spread_assault(api, fit[:7], edge_cp.x + self.wing * 350.0, edge_cp.y)
        if t >= EDGE_WAVE2_S:
            spread_assault(api, fit[7:], edge_cp.x, edge_cp.y)

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = ordered_enemy_cps(api, self.wing)
        if not ecps:
            return
        edge_cp, edge_owned, target_cp, tx, ty, _ = select_attacker_target(api, ecps)
        assault = [c for c in api.intel.my_companies() if c.id not in self.guard_ids]
        if any(c.in_brush for c in assault):
            self.wood_steps += 1
        (xmin, _), (xmax, _) = api.intel.map_bounds()
        half_w = (xmax - xmin) * 0.5
        if assault and sum(1 for c in assault if c.x * self.wing > half_w * 0.30) >= max(1, len(assault) // 2):
            self.edge_steps += 1
        self._fire_edge_support(api, t, edge_cp, target_cp, (tx, ty))
        if not edge_owned:
            self._step_edge_assault(api, t, edge_cp, assault, (xmin, xmax))
        else:
            owned = [c for c in ecps if c.capture_team == api.intel.team_id()]
            pushers = split_flag_holders(api, assault, owned)
            spread_assault(api, pushers, target_cp.x + self.wing * 500.0, target_cp.y)
        reinforce_if_needed(api, target_cp.x, target_cp.y, desired_pop=22, min_supply=100.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        ok = self.edge_steps >= MIN_PROOF_STEPS and len(self.guard_ids) <= MIN_TWO
        return ok, f"edge_steps={self.edge_steps}, wood_steps={self.wood_steps}, quiet_guards={len(self.guard_ids)}"


class HeadOnThenFlankOpponent(BaseOpponent):
    name = "head_on_then_flank"
    display_name = "head-on then flank"
    role: Role = "attacker"
    source = "players"

    def __init__(self) -> None:
        self.wing = -1
        self.wave1_ids: set[int] = set()
        self.wave2_ids: set[int] = set()
        self.prep_fired = False
        self.flank_pivoted = False
        self.last_arty_t = -999.0
        self.balloon_hunted = False

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        self.wing = -1 if rng.random() < COIN_FLIP else 1
        (_, _), (_, ymax) = api.intel.map_bounds()
        ecps = ordered_enemy_cps(api, self.wing)
        wx = ecps[0].x if ecps else self.wing * 4200.0
        trs = [
            tid
            for tid in (
                api.dig_trench(wx - 700.0, STAGE_Y),
                api.dig_trench(wx + 700.0, STAGE_Y),
                api.dig_trench(wx - 700.0, STAGE_Y + 1100.0),
                api.dig_trench(wx + 700.0, STAGE_Y + 1100.0),
            )
            if tid is not None
        ]
        t_quiet = api.dig_trench(-wx, STAGE_Y + 600.0)
        api.dig_heavy_arty(wx * 0.45, min(ymax - 1400.0, 8600.0))
        api.dig_light_arty(wx * 0.5, min(ymax - 2000.0, 7800.0))
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        self.wave1_ids.update(deploy_in_trenches_two_per(api, trs[:2], 9, fallback_xy=(wx, STAGE_Y)))
        self.wave2_ids.update(
            deploy_standard_corps(api, trs[2:], 10, fallback_xy=(wx, STAGE_Y + 1100.0), spec=(4, 5, 2))
        )
        for i in range(MIN_TWO):
            kind = "elite" if api.intel.tech_tier() != "early" else "regular"
            if api.deploy_company(kind, wx + (i - 0.5) * 600.0, STAGE_Y + 2000.0) is None:
                api.deploy_company("regular", wx + (i - 0.5) * 600.0, STAGE_Y + 2000.0)
        api.deploy_company("regular", -wx, STAGE_Y + 600.0, trench_id=t_quiet)

    def _fire_headon_support(
        self, api: OpponentAPI, t: float, first_cp: Any, target_cp: Any, aim_xy: tuple[float, float]
    ) -> None:
        tx, ty = aim_xy
        if not self.balloon_hunted and t >= EARLY_ARTY_S:
            bal = visible_enemy_balloon(api)
            if bal is not None:
                if api.fire_heavy(bal.x, bal.y) or api.launch_air("balloon_bust", bal.x, bal.y) is not None:
                    self.balloon_hunted = True
            elif t >= HEADON_RECON_S:
                api.launch_air("recon", first_cp.x, first_cp.y)
                self.balloon_hunted = True
        if not self.prep_fired and t >= PREP_FIRE_S:
            safe_fire_heavy(api, tx - 650.0, ty, target_cp)
            safe_fire_heavy(api, tx + 650.0, ty, target_cp)
            safe_fire_suppression(api, tx, ty, target_cp)
            self.prep_fired = True
            self.last_arty_t = t
        elif t - self.last_arty_t >= ARTY_CD_STD:
            wire = nearest_enemy_wire(api, target_cp.x, target_cp.y, 2800.0)
            if (wire and safe_fire_heavy(api, wire.x, wire.y, target_cp)) or fire_priority_support(
                api, target_cp, (tx, ty), mg_radius=4400.0
            ):
                self.last_arty_t = t

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = ordered_enemy_cps(api, self.wing)
        if not ecps:
            return
        first_cp, first_owned, target_cp, tx, ty, _ = select_attacker_target(api, ecps)
        self._fire_headon_support(api, t, first_cp, target_cp, (tx, ty))
        cos = api.intel.my_companies()
        if not first_owned:
            w1 = [c for c in cos if c.id in self.wave1_ids]
            w2 = [c for c in cos if c.id in self.wave2_ids]
            rest = [c for c in cos if c.id not in self.wave1_ids and c.id not in self.wave2_ids]
            if t >= HEADON_W1_S:
                spread_assault(api, w1, tx, ty, spread_x=520.0)
            if t >= HEADON_W2_S:
                spread_assault(api, w2, first_cp.x, first_cp.y, spread_x=560.0)
            if t >= HEADON_W3_S:
                spread_assault(api, rest, first_cp.x, first_cp.y, spread_x=500.0)
        else:
            self.flank_pivoted = True
            owned = [c for c in ecps if c.capture_team == api.intel.team_id()]
            pushers = split_flag_holders(api, cos, owned)
            spread_assault(api, pushers, target_cp.x + self.wing * 650.0, target_cp.y, spread_x=520.0)
        reinforce_if_needed(api, target_cp.x, target_cp.y, desired_pop=22, min_supply=110.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        shots = stats["action_log"].get("fire_heavy", 0) + stats["action_log"].get("fire_suppression", 0)
        return (
            self.prep_fired and shots >= MIN_PROOF_SHOTS,
            f"prep={self.prep_fired}, flank_pivoted={self.flank_pivoted}",
        )


class FeintLeftAttackRightOpponent(BaseOpponent):
    name = "feint_left_attack_right"
    display_name = "feint left, attack right"
    role: Role = "attacker"
    source = "players"
    red_team_ids = (2,)

    def __init__(self) -> None:
        self.feint_wing = -1
        self.feint_ids: set[int] = set()
        self.main_ids: set[int] = set()
        self.main_wood: tuple[float, float] | None = None
        self.feint_shelled = False
        self.main_started = False
        self.last_arty_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        self.feint_wing = -1 if rng.random() < COIN_FLIP else 1
        ecps = ordered_enemy_cps(api, self.feint_wing)
        feint_cp = ecps[0] if ecps else api.intel.enemy_hq()
        main_cp = ecps[-1] if ecps else api.intel.enemy_hq()
        fx, mx = feint_cp.x, main_cp.x
        wood = pick_wood_near(api, mx, 1000.0, y_bounds=(main_cp.y + 1200.0, 4800.0), max_dist=6000.0)
        self.main_wood = (wood.x, wood.y) if wood is not None else None
        api.dig_heavy_arty(mx * 0.4, 8600.0)
        api.dig_light_arty(mx * 0.4, 7600.0)
        tf = api.dig_trench(fx, STAGE_Y)
        m_trs = [
            tid
            for tid in (
                api.dig_trench(mx - 800.0, STAGE_Y + 600.0),
                api.dig_trench(mx + 800.0, STAGE_Y + 600.0),
                api.dig_trench(mx, STAGE_Y + 1600.0),
            )
            if tid is not None
        ]
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        for i in range(4):
            cid = api.deploy_company("regular", fx + (i - 1.5) * 450.0, STAGE_Y, trench_id=tf if i < MIN_TWO else None)
            if cid is not None:
                self.feint_ids.add(cid)
        self.main_ids.update(deploy_standard_corps(api, m_trs, 18, fallback_xy=(mx, STAGE_Y + 800.0), spec=(4, 5, 2)))

    def _step_feint_phase(self, api: OpponentAPI, t: float, feint_cp: Any, cos: list[Any]) -> None:
        for idx, c in enumerate(cos):
            if c.id in self.feint_ids and not c.in_melee:
                dest_y = feint_cp.y + 3400.0 if t < FEINT_PULLBACK_S else 2600.0
                api.order_move(c.id, feint_cp.x + (idx - 1.5) * 450.0, dest_y, column=True)
            elif c.id in self.main_ids and self.main_wood is not None and not c.in_melee:
                api.order_move(c.id, self.main_wood[0], self.main_wood[1], column=True)

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = ordered_enemy_cps(api, self.feint_wing)
        if len(ecps) < MIN_TWO:
            return
        feint_cp = ecps[0]
        cos = api.intel.my_companies()
        if t >= MIN_TWO and not self.feint_shelled:
            fx, fy, _ = pick_assault_target_work(api, feint_cp)
            safe_fire_suppression(api, fx, fy, feint_cp)
            self.feint_shelled = True
            self.last_arty_t = t
        if t < FEINT_END_S:
            self._step_feint_phase(api, t, feint_cp, cos)
            return
        main_cp, main_owned, target_cp, tx, ty, _ = select_attacker_target(api, ecps, primary_idx=-1)
        if not self.main_started:
            api.fire_smoke(tx, ty + 1200.0)
            api.fire_rolling(tx, ty + 800.0, facing_deg=270.0)
            safe_fire_heavy(api, tx, ty, target_cp)
            safe_fire_suppression(api, tx, ty, target_cp)
            self.main_started = True
            self.last_arty_t = t
        elif t - self.last_arty_t >= ARTY_CD_STD and fire_priority_support(api, target_cp, (tx, ty), mg_radius=4400.0):
            self.last_arty_t = t
        for c in cos:
            if c.id in self.feint_ids and not c.in_melee:
                api.order_attack_pos(c.id, feint_cp.x, feint_cp.y)
        mains = [c for c in cos if c.id not in self.feint_ids]
        if main_owned:
            mains = split_flag_holders(api, mains, [main_cp])
        spread_assault(api, mains[:7], tx, ty, spread_x=540.0)
        if t >= FEINT_W2_S:
            spread_assault(api, mains[7:], target_cp.x, target_cp.y, spread_x=540.0)
        reinforce_if_needed(api, target_cp.x, target_cp.y, desired_pop=22, min_supply=110.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        ok = self.feint_shelled and self.main_started and len(self.feint_ids) >= MIN_TWO
        return (
            ok,
            f"feint_shelled={self.feint_shelled}, main_started={self.main_started}, feint_cos={len(self.feint_ids)}",
        )


class RushTheEmptyLineOpponent(BaseOpponent):
    name = "rush_the_empty_line"
    display_name = "rush the empty line"
    role: Role = "attacker"
    source = "players"

    def __init__(self) -> None:
        self.scout_ids: dict[int, int] = {}
        self.chosen_lane: int | None = None
        self.recon_sent = False
        self.last_arty_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        ecps = api.intel.enemy_side_cps()
        for idx, cp in enumerate(ecps):
            tid = api.dig_trench(cp.x, STAGE_Y)
            cid = api.deploy_company("regular", cp.x, STAGE_Y, trench_id=tid)
            if cid is not None:
                self.scout_ids[cid] = idx
        api.dig_heavy_arty(0.0, 8600.0)
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        deploy_standard_corps(api, [], 20, fallback_xy=(0.0, STAGE_Y + 700.0), spec=(4, 5, 2))

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = api.intel.enemy_side_cps()
        if not ecps:
            return
        if not self.recon_sent and t >= MIN_TWO:
            api.launch_air("recon", ecps[0].x, ecps[0].y)
            self.recon_sent = True
        cos = api.intel.my_companies()
        if self.chosen_lane is None:
            for c in cos:
                if c.id in self.scout_ids:
                    cp = ecps[self.scout_ids[c.id] % len(ecps)]
                    api.order_move(c.id, cp.x, cp.y + 2200.0, column=True)
            if t < RUSH_SCOUT_S:
                return
            vis = api.intel.visible_enemies() + [u for _, u in api.intel.remembered_enemies(40.0)]
            works = api.intel.revealed_works()
            scores = [
                (
                    len({e.id for e in vis if not e.is_balloon and dist(e.x, e.y, cp.x, cp.y) <= RUSH_ENEMY_SCAN_U}) * 3
                    + sum(1 for w in works if w.is_mg and dist(w.x, w.y, cp.x, cp.y) <= RUSH_ENEMY_SCAN_U) * 2
                    + sum(1 for w in works if w.is_wire and dist(w.x, w.y, cp.x, cp.y) <= RUSH_WIRE_SCAN_U),
                    idx,
                )
                for idx, cp in enumerate(ecps)
            ]
            self.chosen_lane = min(scores)[1]
        primary, prim_owned, target_cp, tx, ty, _ = select_attacker_target(api, ecps, primary_idx=self.chosen_lane)
        if t - self.last_arty_t >= ARTY_CD_STD and fire_priority_support(api, target_cp, (tx, ty)):
            self.last_arty_t = t
        pushers = split_flag_holders(api, cos, [primary]) if prim_owned else cos
        (xmin, _), (xmax, _) = api.intel.map_bounds()
        for idx, c in enumerate(pushers):
            if c.in_melee:
                continue
            ox = clamp(tx + ((idx % 3) - 1) * 520.0, xmin + 500.0, xmax - 500.0)
            if dist(c.x, c.y, ox, ty) > RUSH_COL_DIST:
                api.order_move(c.id, ox, ty + 800.0, column=True)
            else:
                api.order_attack_pos(c.id, ox, ty)
        reinforce_if_needed(api, target_cp.x, target_cp.y, desired_pop=22, min_supply=100.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        return self.chosen_lane is not None, f"chosen_lane={self.chosen_lane}, scouts={len(self.scout_ids)}"


class SuppressionBarrageSpamOpponent(BaseOpponent):
    name = "suppression_barrage_spam"
    display_name = "suppression barrage spam"
    role: Role = "attacker"
    source = "players"

    def __init__(self) -> None:
        self.lane = 0
        self.last_sup_t = -999.0
        self.last_heavy_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        ecps = api.intel.enemy_side_cps()
        self.lane = rng.randrange(max(1, len(ecps)))
        lx = ecps[self.lane].x if ecps else 0.0
        (_, _), (_, ymax) = api.intel.map_bounds()
        api.dig_light_arty(lx - 1800.0, min(ymax - 2200.0, 7400.0))
        api.dig_light_arty(lx + 1800.0, min(ymax - 2200.0, 7400.0))
        trs = [tid for tid in (api.dig_trench(lx - 700.0, STAGE_Y), api.dig_trench(lx + 700.0, STAGE_Y)) if tid]
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        deploy_standard_corps(api, trs, 21, fallback_xy=(lx, 2600.0), spec=(4, 0, 0))

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = api.intel.enemy_side_cps()
        if not ecps:
            return
        _p, _po, target_cp, tx, ty, _ = select_attacker_target(api, ecps, primary_idx=self.lane % len(ecps))
        if t >= EARLY_SUP_S and t - self.last_sup_t >= ARTY_CD_FAST_SUP:
            mg = nearest_enemy_mg(api, tx, ty, 4200.0)
            ax, ay = (mg.x, mg.y) if (mg and int(t // 8) % 3 == MIN_TWO) else (tx, ty)
            if safe_fire_suppression(api, ax, ay, target_cp):
                self.last_sup_t = t
        if t >= EARLY_HEAVY_S and t - self.last_heavy_t >= ARTY_CD_HEAVY:
            wire = nearest_enemy_wire(api, tx, ty, 2800.0)
            mg = nearest_enemy_mg(api, tx, ty, 4200.0)
            if (
                (wire and safe_fire_heavy(api, wire.x, wire.y, target_cp))
                or (mg and safe_fire_heavy(api, mg.x, mg.y, target_cp))
                or safe_fire_heavy(api, tx, ty, target_cp)
            ):
                self.last_heavy_t = t
        owned = [c for c in ecps if c.capture_team == api.intel.team_id()]
        attackers = split_flag_holders(api, api.intel.my_companies(), owned)
        if t >= SUP_W1_S:
            spread_assault(api, attackers[:7], tx, ty, spread_x=540.0)
        if t >= SUP_W2_S:
            spread_assault(api, attackers[7:], target_cp.x, target_cp.y, spread_x=540.0)
        reinforce_if_needed(api, target_cp.x, target_cp.y, desired_pop=22, min_supply=90.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        sups = stats["action_log"].get("fire_suppression", 0)
        extra_l = stats["action_log"].get("light_arty_dug", 0)
        return sups >= MIN_SUP_PROOF and extra_l >= 1, f"sup_shots={sups}, extra_light_guns={extra_l}"


class BlindTheBalloonFirstOpponent(BaseOpponent):
    name = "blind_the_balloon_first"
    display_name = "blind the balloon first"
    role: Role = "attacker"
    source = "players"

    def __init__(self) -> None:
        self.wing = -1
        self.balloon_down = False
        self.air_sent_t = -999.0
        self.last_arty_t = -999.0
        self.hunted_balloon = False

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        self.wing = -1 if rng.random() < COIN_FLIP else 1
        ecps = ordered_enemy_cps(api, self.wing)
        wx = ecps[0].x if ecps else self.wing * 4200.0
        api.dig_heavy_arty(wx * 0.4, 8600.0)
        trs = [tid for tid in (api.dig_trench(wx - 700.0, STAGE_Y), api.dig_trench(wx + 700.0, STAGE_Y)) if tid]
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        deploy_standard_corps(api, trs, 21, fallback_xy=(wx, 2600.0), spec=(4, 4, 2))

    def _hunt_enemy_balloon(self, api: OpponentAPI, t: float) -> None:
        ehq = api.intel.enemy_hq()
        bal = visible_enemy_balloon(api)
        if bal is not None:
            self.hunted_balloon = True
            if t - self.air_sent_t >= BAL_BUST_CD_S and api.launch_air("balloon_bust", bal.x, bal.y) is not None:
                self.air_sent_t = t
            if t - self.last_arty_t >= ARTY_CD_FAST and (
                api.fire_heavy(bal.x, bal.y) or api.fire_suppression(bal.x, bal.y)
            ):
                self.last_arty_t = t
        elif t - self.air_sent_t >= BAL_RECON_CD_S:
            if api.launch_air("recon", ehq.x, ehq.y + 2200.0) is not None:
                self.hunted_balloon = True
            if api.launch_air("balloon_bust", ehq.x, ehq.y + 2200.0) is not None:
                self.hunted_balloon = True
            self.air_sent_t = t
        if t >= BALLOON_CLEAR_S and bal is None:
            self.balloon_down = True

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = ordered_enemy_cps(api, self.wing)
        if not ecps:
            return
        if not self.balloon_down and t < BALLOON_HUNT_END_S:
            self._hunt_enemy_balloon(api, t)
        if t < BALLOON_WAIT_S:
            return
        primary, prim_owned, target_cp, tx, ty, _ = select_attacker_target(api, ecps)
        if t - self.last_arty_t >= ARTY_CD_STD and fire_priority_support(api, target_cp, (tx, ty)):
            self.last_arty_t = t
        cos = api.intel.my_companies()
        pushers = split_flag_holders(api, cos, [primary]) if prim_owned else cos
        spread_assault(api, pushers[:7], tx, ty, spread_x=540.0)
        if t >= BAL_W2_S:
            spread_assault(api, pushers[7:], target_cp.x, target_cp.y, spread_x=540.0)
        reinforce_if_needed(api, target_cp.x, target_cp.y, desired_pop=22, min_supply=110.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        ok = self.hunted_balloon or stats["attacker_tech"] == "early"
        return ok, f"hunted_balloon={self.hunted_balloon}, air={stats['action_log'].get('air_sorties', 0)}"


class BaitTheCounterAttackOpponent(BaseOpponent):
    name = "bait_the_counter_attack"
    display_name = "bait the counter-attack"
    role: Role = "attacker"
    source = "players"
    red_team_ids = (1,)

    def __init__(self) -> None:
        self.wing = -1
        self.captured_at: float | None = None
        self.ambush_wood: tuple[float, float] | None = None
        self.bait_orders = 0
        self.killbox_shots = 0
        self.last_arty_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        self.wing, bait_cp, _ = _pick_wing_anchor(api, rng)
        wood = pick_wood_near(
            api, bait_cp.x, bait_cp.y + 1800.0, y_bounds=(bait_cp.y - 600.0, bait_cp.y + 3800.0), max_dist=4200.0
        )
        self.ambush_wood = (wood.x, wood.y) if wood is not None else None
        api.dig_heavy_arty(bait_cp.x * 0.4, 8600.0)
        trs = [
            tid
            for tid in (api.dig_trench(bait_cp.x - 700.0, STAGE_Y), api.dig_trench(bait_cp.x + 700.0, STAGE_Y))
            if tid
        ]
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        deploy_standard_corps(api, trs, 21, fallback_xy=(bait_cp.x, 2600.0), spec=(0, 4, 2))

    def _step_bait_killbox(self, api: OpponentAPI, t: float, bait_cp: Any, cos: list[Any]) -> None:
        vis = api.intel.visible_enemies()
        approaching = [e for e in vis if not e.is_balloon and dist(e.x, e.y, bait_cp.x, bait_cp.y) <= KILLBOX_SCAN_U]
        if approaching and t - self.last_arty_t >= ARTY_CD_FAST:
            tgt = min(approaching, key=lambda e: dist(e.x, e.y, bait_cp.x, bait_cp.y))
            if safe_fire_heavy(api, tgt.x, tgt.y) or safe_fire_suppression(api, tgt.x, tgt.y):
                self.last_arty_t = t
                self.killbox_shots += 1
        rest = split_flag_holders(api, cos, [bait_cp])
        for idx, c in enumerate(rest):
            if c.in_melee:
                continue
            if self.ambush_wood is not None and idx < KILLBOX_WOOD_LIMIT:
                api.order_move(c.id, self.ambush_wood[0], self.ambush_wood[1])
            elif c.trench_id is None:
                api.order_move(c.id, bait_cp.x + (idx % 3 - 1) * 700.0, bait_cp.y + 1100.0)

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = ordered_enemy_cps(api, self.wing)
        if not ecps:
            return
        bait_cp, bait_owned, target_cp, tx, ty, _ = select_attacker_target(api, ecps)
        if bait_owned and self.captured_at is None:
            self.captured_at = t
        cos = api.intel.my_companies()
        if not bait_owned:
            if (
                t >= EARLY_ARTY_S
                and t - self.last_arty_t >= ARTY_CD_STD
                and fire_priority_support(api, bait_cp, (tx, ty))
            ):
                self.last_arty_t = t
            if t >= BAIT_W1_S:
                spread_assault(api, cos[:7], tx, ty, spread_x=520.0)
                self.bait_orders += 1
            if t >= BAIT_W2_S:
                spread_assault(api, cos[7:], bait_cp.x, bait_cp.y, spread_x=540.0)
        elif self.captured_at is not None and (t - self.captured_at) < KILLBOX_HOLD_S:
            self._step_bait_killbox(api, t, bait_cp, cos)
        else:
            if t - self.last_arty_t >= ARTY_CD_STD and (
                safe_fire_suppression(api, tx, ty, target_cp) or safe_fire_heavy(api, tx, ty, target_cp)
            ):
                self.last_arty_t = t
            pushers = split_flag_holders(api, cos, [bait_cp])
            spread_assault(api, pushers, tx, ty, spread_x=540.0)
        reinforce_if_needed(api, bait_cp.x, bait_cp.y, desired_pop=22, min_supply=110.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        ok = self.bait_orders >= MIN_PROOF_STEPS or self.captured_at is not None
        return ok, f"bait_orders={self.bait_orders}, captured_at={self.captured_at}, killbox_shots={self.killbox_shots}"


class DoubleUpTrenchSweepOpponent(BaseOpponent):
    name = "double_up_trench_sweep"
    display_name = "double-up trench sweep"
    role: Role = "attacker"
    source = "players"

    def __init__(self) -> None:
        self.wing = -1
        self.last_arty_t = -999.0
        self.paired_assaults = 0
        self.wounded_pulled = 0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        self.wing, _, wx = _pick_wing_anchor(api, rng, default_x=4000.0)
        api.dig_heavy_arty(wx * 0.4, 8600.0)
        trs = [tid for tid in (api.dig_trench(wx - 700.0, STAGE_Y), api.dig_trench(wx + 700.0, STAGE_Y)) if tid]
        api.dig_trench(wx, 4400.0)
        api.auto_connect_nearby_trenches(max_dist=2200.0)
        deploy_standard_corps(api, trs, 22, fallback_xy=(wx, 2600.0), spec=(4, 5, 0))

    def _pull_wounded(self, api: OpponentAPI, cos: list[Any], target_x: float) -> list[Any]:
        rest_tr = nearest_work(api.intel.my_trenches(), target_x, 5200.0)
        fit = [c for c in cos if c.hp_frac >= DOUBLE_MIN_HP or c.is_tank]
        for wco in [c for c in cos if c.hp_frac < DOUBLE_MIN_HP and not c.is_tank]:
            if not wco.in_melee:
                self.wounded_pulled += 1
                if rest_tr and rest_tr.my_occupants < rest_tr.max_occupation:
                    api.order_garrison(wco.id, rest_tr.id)
                else:
                    api.order_move(wco.id, target_x, 5200.0)
        return fit

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = ordered_enemy_cps(api, self.wing)
        if not ecps:
            return
        _p, _po, target_cp, tx, ty, target_tid = select_attacker_target(api, ecps)
        if (
            t >= EARLY_ARTY_S
            and t - self.last_arty_t >= ARTY_CD_FAST
            and fire_priority_support(api, target_cp, (tx, ty))
        ):
            self.last_arty_t = t
        fit = self._pull_wounded(api, api.intel.my_companies(), target_cp.x)
        owned = [c for c in ecps if c.capture_team == api.intel.team_id()]
        attackers = split_flag_holders(api, fit, owned)
        if t >= DOUBLE_W1_S and len(attackers) >= MIN_TWO:
            attackers.sort(key=lambda c: (-c.hp_frac, dist(c.x, c.y, tx, ty)))
            self.paired_assaults += 1
            for c in attackers[:2]:
                if not c.in_melee:
                    if target_tid is not None:
                        api.order_garrison(c.id, target_tid)
                    else:
                        api.order_attack_pos(c.id, tx, ty)
            if t >= DOUBLE_W2_S:
                spread_assault(api, attackers[2:4], tx, ty, spread_x=300.0)
            if t >= DOUBLE_W3_S:
                spread_assault(api, attackers[4:10], target_cp.x, target_cp.y, spread_x=480.0)
        reinforce_if_needed(api, target_cp.x, target_cp.y, desired_pop=22, min_supply=100.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        return (
            self.paired_assaults >= MIN_PROOF_STEPS,
            f"paired_assaults={self.paired_assaults}, wounded_pulled={self.wounded_pulled}",
        )


class BalloonYoYoDrainOpponent(BaseOpponent):
    name = "balloon_yoyo_drain"
    display_name = "balloon yo-yo drain"
    role: Role = "attacker"
    source = "red_team"
    red_team_ids = (3,)

    def __init__(self) -> None:
        self.wing = -1
        self.last_air_t = -999.0
        self.last_arty_t = -999.0
        self.yoyo_cycles = 0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        self.wing, _, wx = _pick_wing_anchor(api, rng)
        trs = [tid for tid in (api.dig_trench(wx - 700.0, 3200.0), api.dig_trench(wx + 700.0, 3200.0)) if tid]
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        deploy_standard_corps(api, trs, 18, fallback_xy=(wx, 2600.0), spec=(3, 0, 1))

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = ordered_enemy_cps(api, self.wing)
        if not ecps:
            return
        ehq = api.intel.enemy_hq()
        primary, prim_owned, target_cp, tx, ty, _ = select_attacker_target(api, ecps)
        if t >= PREP_FIRE_S and t - self.last_air_t >= YOYO_INTERVAL_S and api.intel.supply() >= YOYO_MIN_SUPPLY:
            bal = visible_enemy_balloon(api)
            ax, ay = (bal.x, bal.y) if bal is not None else (ehq.x, ehq.y + 2400.0)
            role = "recon" if (self.yoyo_cycles % 2 == 0) else "air_sup"
            oid = api.launch_air(role, ax, ay)
            if oid is None and role != "recon":
                oid = api.launch_air("recon", ax, ay)
            if oid is not None or (
                api.intel.tech_tier() == "early" and safe_fire_suppression(api, primary.x, primary.y, primary)
            ):
                self.yoyo_cycles += 1
                self.last_air_t = t
        if (
            t >= YOYO_ARTY_S
            and t - self.last_arty_t >= ARTY_CD_YOYO
            and fire_priority_support(api, target_cp, (tx, ty))
        ):
            self.last_arty_t = t
        cos = api.intel.my_companies()
        pushers = split_flag_holders(api, cos, [primary]) if prim_owned else cos
        if t >= YOYO_W1_S:
            spread_assault(api, pushers[:6], tx, ty, spread_x=540.0)
        if t >= YOYO_W2_S:
            spread_assault(api, pushers[6:], target_cp.x, target_cp.y, spread_x=540.0)
        reinforce_if_needed(api, target_cp.x, target_cp.y, desired_pop=20, min_supply=140.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        return (
            self.yoyo_cycles >= MIN_TWO,
            f"yoyo_cycles={self.yoyo_cycles}, air={stats['action_log'].get('air_sorties', 0)}",
        )


class RearBatterySnipeOpponent(BaseOpponent):
    name = "rear_battery_snipe"
    display_name = "rear battery snipe"
    role: Role = "attacker"
    source = "red_team"
    red_team_ids = (5,)

    def __init__(self) -> None:
        self.wing = -1
        self.raider_ids: set[int] = set()
        self.bait_fired = False
        self.raiders_deep = 0
        self.last_arty_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        self.wing = -1 if rng.random() < COIN_FLIP else 1
        (xmin, _), (xmax, _) = api.intel.map_bounds()
        ecps = ordered_enemy_cps(api, self.wing)
        main_cp = ecps[-1] if ecps else api.intel.enemy_hq()
        raid_x = (xmin + 1000.0) if self.wing < 0 else (xmax - 1000.0)
        api.dig_light_arty(raid_x * 0.7, 3600.0)
        trs = [
            tid for tid in (api.dig_trench(main_cp.x - 700.0, 3200.0), api.dig_trench(main_cp.x + 700.0, 3200.0)) if tid
        ]
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        for i in range(MIN_TWO):
            kind = (
                "tank"
                if api.intel.has_tech("TECH_MECH_MechWarfare_1")
                else ("storm" if api.intel.tech_tier() == "late" else "regular")
            )
            rid = api.deploy_company(kind, raid_x, 2600.0 + i * 500.0) or api.deploy_company(
                "regular", raid_x, 2600.0 + i * 500.0
            )
            if rid is not None:
                self.raider_ids.add(rid)
        deploy_standard_corps(api, trs, 19, fallback_xy=(main_cp.x, 2600.0), spec=(4, 0, 0))

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = ordered_enemy_cps(api, self.wing)
        if not ecps:
            return
        ehq = api.intel.enemy_hq()
        (xmin, ymin), (xmax, _) = api.intel.map_bounds()
        edge_x = (xmin + 900.0) if self.wing < 0 else (xmax - 900.0)
        if not self.bait_fired and t >= EARLY_ARTY_S and api.fire_suppression(ecps[0].x, ecps[0].y):
            self.bait_fired = True
            self.last_arty_t = t
        cos = api.intel.my_companies()
        en_arty = api.intel.visible_enemy_artillery()
        rear_y = max(ymin + 1400.0, ehq.y + 1200.0)
        for r in [c for c in cos if c.id in self.raider_ids]:
            if r.in_melee:
                continue
            if r.y < ecps[0].y - 800.0:
                self.raiders_deep += 1
            if en_arty:
                api.order_attack_obj(r.id, min(en_arty, key=lambda g: dist(g.x, g.y, r.x, r.y)).id)
            elif r.y > rear_y + 1200.0:
                api.order_move(r.id, edge_x, rear_y, column=True)
            else:
                api.order_attack_pos(r.id, ehq.x, rear_y)
        main_cp, main_owned, target_cp, tx, ty, _ = select_attacker_target(api, ecps, primary_idx=-1)
        if (
            t >= SNIPE_ARTY_S
            and t - self.last_arty_t >= ARTY_CD_STD
            and fire_priority_support(api, target_cp, (tx, ty))
        ):
            self.last_arty_t = t
        mains = [c for c in cos if c.id not in self.raider_ids]
        if main_owned:
            mains = split_flag_holders(api, mains, [main_cp])
        if t >= SNIPE_W1_S:
            spread_assault(api, mains[:6], tx, ty, spread_x=540.0)
        if t >= SNIPE_W2_S:
            spread_assault(api, mains[6:], target_cp.x, target_cp.y, spread_x=540.0)
        reinforce_if_needed(api, target_cp.x, target_cp.y, desired_pop=22, min_supply=110.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        ok = len(self.raider_ids) >= MIN_TWO and self.bait_fired
        return ok, f"raiders={len(self.raider_ids)}, deep_steps={self.raiders_deep}, bait={self.bait_fired}"


class InterFlagRollUpOpponent(BaseOpponent):
    name = "inter_flag_rollup"
    display_name = "inter-flag roll-up"
    role: Role = "attacker"
    source = "red_team"
    red_team_ids = (7,)

    def __init__(self) -> None:
        self.gap_x = 0.0
        self.gap_orders = 0
        self.breached_rear = False
        self.last_arty_t = -999.0
        self.last_smoke_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        ecps = api.intel.enemy_side_cps()
        self.gap_x = (ecps[0].x + ecps[1].x) * 0.5 if len(ecps) >= MIN_TWO else 0.0
        api.dig_heavy_arty(self.gap_x * 0.4, 8600.0)
        trs = [
            tid
            for tid in (api.dig_trench(self.gap_x - 650.0, STAGE_Y), api.dig_trench(self.gap_x + 650.0, STAGE_Y))
            if tid
        ]
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        deploy_standard_corps(api, trs, 21, fallback_xy=(self.gap_x, 2600.0), spec=(4, 5, 2))

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = api.intel.enemy_side_cps()
        if not ecps:
            return
        front_y = sum(c.y for c in ecps) / len(ecps)
        rear_y = front_y - 2200.0
        cos = api.intel.my_companies()
        if sum(1 for c in cos if c.y <= front_y - 1200.0) >= GAP_BREACH_COUNT:
            self.breached_rear = True
        if (
            t >= GAP_SMOKE_S
            and t - self.last_smoke_t >= SMOKE_CD_GAP_S
            and api.intel.has_tech("TECH_MECH_OrdersSmokeRounds")
            and api.fire_smoke(self.gap_x, front_y + 1200.0)
        ):
            self.last_smoke_t = t
        enemy_cps = [c for c in ecps if c.capture_team != api.intel.team_id()]
        target_cp = min(enemy_cps, key=lambda c: abs(c.x - self.gap_x)) if enemy_cps else api.intel.enemy_hq()
        if (
            t >= EARLY_HEAVY_S
            and t - self.last_arty_t >= ARTY_CD_STD
            and fire_priority_support(api, target_cp, (self.gap_x, front_y + 400.0))
        ):
            self.last_arty_t = t
        owned = [c for c in ecps if c.capture_team == api.intel.team_id()]
        pushers = split_flag_holders(api, cos, owned)
        if not self.breached_rear:
            self.gap_orders += 1
            for idx, c in enumerate(pushers):
                if not c.in_melee:
                    ox = self.gap_x + ((idx % 3) - 1) * 420.0
                    if c.y > front_y + 1800.0:
                        api.order_move(c.id, ox, rear_y, column=True)
                    else:
                        api.order_attack_pos(c.id, ox, rear_y)
        else:
            spread_assault(api, pushers, target_cp.x, target_cp.y - 400.0, spread_x=480.0)
        reinforce_if_needed(api, self.gap_x, rear_y, desired_pop=22, min_supply=100.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        ok = self.gap_orders >= MIN_PROOF_STEPS or self.breached_rear
        return ok, f"gap_x={self.gap_x:.0f}, gap_orders={self.gap_orders}, breached_rear={self.breached_rear}"


class LoneTankDecoyOpponent(BaseOpponent):
    name = "lone_tank_decoy"
    display_name = "lone-tank decoy"
    role: Role = "attacker"
    source = "red_team"
    red_team_ids = (9,)

    def __init__(self) -> None:
        self.decoy_wing = -1
        self.decoy_ids: set[int] = set()
        self.last_arty_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        self.decoy_wing = -1 if rng.random() < COIN_FLIP else 1
        ecps = ordered_enemy_cps(api, self.decoy_wing)
        decoy_cp = ecps[0] if ecps else api.intel.enemy_hq()
        real_cp = ecps[-1] if len(ecps) >= MIN_TWO else decoy_cp
        for i in range(MIN_TWO):
            kind = "tank" if api.intel.has_tech("TECH_MECH_MechWarfare_1") else "regular"
            tid = api.deploy_company(kind, decoy_cp.x + (i - 0.5) * 600.0, 2600.0) or api.deploy_company(
                "regular", decoy_cp.x + (i - 0.5) * 600.0, 2600.0
            )
            if tid is not None:
                self.decoy_ids.add(tid)
        trs = [
            tid
            for tid in (api.dig_trench(real_cp.x - 700.0, STAGE_Y), api.dig_trench(real_cp.x + 700.0, STAGE_Y))
            if tid
        ]
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        deploy_standard_corps(api, trs, 19, fallback_xy=(real_cp.x, 2600.0), spec=(4, 0, 0))

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = ordered_enemy_cps(api, self.decoy_wing)
        if not ecps:
            return
        decoy_cp = ecps[0]
        ehq = api.intel.enemy_hq()
        cos = api.intel.my_companies()
        for d in [c for c in cos if c.id in self.decoy_ids]:
            if not d.in_melee:
                dx, dy = (decoy_cp.x, decoy_cp.y) if d.y > decoy_cp.y + 800.0 else (ehq.x, ehq.y)
                api.order_attack_pos(d.id, dx, dy)
        real_cp, real_owned, target_cp, tx, ty, _ = select_attacker_target(api, ecps, primary_idx=-1)
        if (
            t >= DECOY_ARTY_S
            and t - self.last_arty_t >= ARTY_CD_STD
            and fire_priority_support(api, target_cp, (tx, ty))
        ):
            self.last_arty_t = t
        mains = [c for c in cos if c.id not in self.decoy_ids]
        if real_owned:
            mains = split_flag_holders(api, mains, [real_cp])
        if t >= DECOY_W1_S:
            spread_assault(api, mains[:6], tx, ty, spread_x=540.0)
        if t >= DECOY_W2_S:
            spread_assault(api, mains[6:], target_cp.x, target_cp.y, spread_x=540.0)
        reinforce_if_needed(api, target_cp.x, target_cp.y, desired_pop=22, min_supply=110.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        return len(
            self.decoy_ids
        ) >= 1, f"decoy_units={len(self.decoy_ids)}, tanks={stats['action_log'].get('tanks_deployed', 0)}"


class FalseQuietBlitzOpponent(BaseOpponent):
    name = "false_quiet_blitz"
    display_name = "false quiet blitz"
    role: Role = "attacker"
    source = "red_team"
    red_team_ids = (10,)

    def __init__(self) -> None:
        self.wing = -1
        self.stage_wood: tuple[float, float] | None = None
        self.blitz_started_t: float | None = None
        self.blitz_shots = 0
        self.last_arty_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        self.wing, tgt_cp, _ = _pick_wing_anchor(api, rng)
        wood = pick_wood_near(api, tgt_cp.x, 1200.0, y_bounds=(200.0, 4800.0), max_dist=6000.0)
        self.stage_wood = (wood.x, wood.y) if wood is not None else None
        trs = [
            tid
            for tid in (
                api.dig_trench(tgt_cp.x - 800.0, 2400.0),
                api.dig_trench(tgt_cp.x + 800.0, 2400.0),
                api.dig_trench(tgt_cp.x, 3600.0),
            )
            if tid is not None
        ]
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        deploy_standard_corps(api, trs, 22, fallback_xy=(tgt_cp.x, 2800.0), spec=(4, 5, 2))

    def step(self, api: OpponentAPI, t: float) -> None:
        ecps = ordered_enemy_cps(api, self.wing)
        if not ecps:
            return
        tgt_cp, tgt_owned, cur_cp, tx, ty, _ = select_attacker_target(api, ecps)
        cos = api.intel.my_companies()
        if t < BLITZ_START_S:
            if self.stage_wood is not None and BLITZ_STAGE_START_S <= t < BLITZ_STAGE_END_S:
                for c in cos[:10]:
                    if not c.in_melee and not c.is_tank and dist(c.x, c.y, *self.stage_wood) > BLITZ_WOOD_DIST_U:
                        api.order_move(c.id, self.stage_wood[0], self.stage_wood[1], column=True)
            if t >= BLITZ_REINF_S:
                reinforce_if_needed(api, tgt_cp.x, 3600.0, desired_pop=24, min_supply=140.0)
            return
        if self.blitz_started_t is None:
            self.blitz_started_t = t
            api.fire_smoke(tx, ty + 1200.0)
            api.fire_rolling(tx, ty + 700.0, facing_deg=270.0)
            if safe_fire_heavy(api, tx, ty, tgt_cp):
                self.blitz_shots += 1
            if safe_fire_suppression(api, tx, ty, tgt_cp):
                self.blitz_shots += 1
            self.last_arty_t = t
        elif t - self.last_arty_t >= ARTY_CD_BLITZ and fire_priority_support(api, cur_cp, (tx, ty), mg_radius=4400.0):
            self.last_arty_t = t
            self.blitz_shots += 1
        pushers = split_flag_holders(api, cos, [tgt_cp]) if tgt_owned else cos
        spread_assault(api, pushers[:10], tx, ty, spread_x=520.0)
        if t >= BLITZ_WAVE2_S:
            spread_assault(api, pushers[10:], cur_cp.x, cur_cp.y, spread_x=560.0)
        reinforce_if_needed(api, cur_cp.x, cur_cp.y, desired_pop=26, min_supply=60.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        ok = (
            self.blitz_started_t is not None
            and self.blitz_started_t >= MIN_BLITZ_START_S
            and self.blitz_shots >= MIN_PROOF_SHOTS
        )
        return ok, f"blitz_start={self.blitz_started_t}, blitz_shots={self.blitz_shots}"


ATTACKER_CLASSES: tuple[type[BaseOpponent], ...] = (
    EdgeAndForestOpponent,
    HeadOnThenFlankOpponent,
    FeintLeftAttackRightOpponent,
    RushTheEmptyLineOpponent,
    SuppressionBarrageSpamOpponent,
    BlindTheBalloonFirstOpponent,
    BaitTheCounterAttackOpponent,
    DoubleUpTrenchSweepOpponent,
    BalloonYoYoDrainOpponent,
    RearBatterySnipeOpponent,
    InterFlagRollUpOpponent,
    LoneTankDecoyOpponent,
    FalseQuietBlitzOpponent,
)
