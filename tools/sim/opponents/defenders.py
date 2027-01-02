"""All 8 fair Defender practice opponents (4 Player-Lessons + 4 Red-Team)."""

from __future__ import annotations

import random
from itertools import pairwise
from typing import Any

from .. import tech_levels
from .api import (
    BaseOpponent,
    OpponentAPI,
    Role,
    UnitView,
    WorkView,
    defender_shell_open_and_retake,
    deploy_in_trenches_two_per,
    dist,
    pick_wood_near,
    reinforce_if_needed,
    safe_fire_heavy,
    safe_fire_suppression,
)

MIN_TWO = 2
MIN_THREE = 3
MIN_FOUR = 4
MIN_FIVE = 5
ROTATE_HP = 0.35
FIT_HP = 0.50
FORT_COUNTER_S = 300.0
FORT_CLOSE_DIST = 5800.0
FORT_MIN_HP = 0.45
L2_MIN_HP = 0.55
BAIT_NEAR_DIST = 2800.0
CONTESTED_DIST = 500.0
PRESSURE_DIST = 5200.0
HOT_PRESSURE_DIST = 4800.0
PING_PONG_ARTY_DIST = 4200.0
SKIRMISH_DIST = 2600.0
TANK_MAX_Y = 2000.0
INF_SPLIT_MAX_Y = 2200.0
ARTY_CD_FAST = 9.0
ARTY_CD_STD = 10.0
ARTY_CD_SLOW = 11.0
ARTY_CD_HEAVY = 12.0
ARTY_CD_HEAVY_INF = 14.0
PEEK_PERIOD = 14
AMBUSH_HOLD_DIST = 250.0
LINE2_CONNECT_DX_U = 2800.0
SCREEN_WOOD_Y_MIN = -5500.0
SCREEN_WOOD_Y_MAX = -1800.0
ESCORT_DX_U = 2200.0


def _defender_snapshot(api: OpponentAPI) -> tuple[list[WorkView], list[UnitView], list[UnitView]]:
    return (
        api.intel.my_side_cps(),
        [e for e in api.intel.visible_enemies() if not e.is_balloon],
        api.intel.my_companies(),
    )


def _garrison_hq_and_connect(api: OpponentAPI, hq: WorkView, *, max_dist: float = 2200.0) -> None:
    api.auto_connect_nearby_trenches(max_dist=max_dist)
    api.deploy_company("regular", hq.x, hq.y, trench_id=hq.id)


def _retake_and_reinforce_rear(
    api: OpponentAPI,
    vis: list[UnitView],
    cos: list[UnitView],
    dcps: list[WorkView],
    timing: tuple[float, float, float],
) -> float:
    last_t = defender_shell_open_and_retake(api, vis, cos, dcps, timing=timing)
    reinforce_if_needed(api, dcps[0].x if dcps else 0.0, -5200.0, desired_pop=22, min_supply=90.0)
    return last_t


class VAndDepthOpponent(BaseOpponent):
    name = "v_and_depth"
    display_name = "V and depth"
    role: Role = "defender"
    source = "players"

    def __init__(self) -> None:
        self.sector_front: dict[int, list[int]] = {}
        self.sector_rear: dict[int, list[int]] = {}
        self.lateral_shifts = 0
        self.gegenstoss_orders = 0

    def _build_sector_v(self, api: OpponentAPI, idx: int, cp: WorkView) -> int | None:
        self.sector_front[idx] = []
        self.sector_rear[idx] = []
        ft_l = api.dig_trench(cp.x - 1350.0, cp.y + 850.0)
        ft_c = api.dig_trench(cp.x, cp.y + 1050.0)
        ft_r = api.dig_trench(cp.x + 1350.0, cp.y + 850.0)
        mid_l = api.dig_trench(cp.x - 1100.0, cp.y - 700.0)
        mid_r = api.dig_trench(cp.x + 1100.0, cp.y - 700.0)
        c_l = api.dig_comm(cp.x - 550.0, cp.y - 1600.0, suffix="02")
        c_r = api.dig_comm(cp.x + 550.0, cp.y - 1600.0, suffix="01")
        apex = api.dig_trench(cp.x, cp.y - 2500.0)
        self.sector_front[idx].extend(t for t in (ft_l, ft_c, ft_r) if t is not None)
        self.sector_rear[idx].extend(t for t in (mid_l, mid_r, apex) if t is not None)
        for a, b in (
            (ft_l, ft_c),
            (ft_c, ft_r),
            (ft_l, mid_l),
            (ft_c, mid_l),
            (ft_c, mid_r),
            (ft_r, mid_r),
            (mid_l, c_l),
            (mid_r, c_r),
            (c_l, apex),
            (c_r, apex),
        ):
            api.connect_trenches(a, b)
        return apex

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        api.forfeit_starting_artillery()
        dcps = api.intel.my_side_cps()
        hq = api.intel.my_hq()
        apex_ids = [aid for idx, cp in enumerate(dcps) if (aid := self._build_sector_v(api, idx, cp)) is not None]
        for a, b in pairwise(apex_ids):
            wa, wb = api.intel.work_by_id(a), api.intel.work_by_id(b)
            if wa and wb:
                steps = max(MIN_TWO, int(dist(wa.x, wa.y, wb.x, wb.y) // 1600.0))
                prev = a
                for s in range(1, steps):
                    frac = s / steps
                    cid = api.dig_comm(wa.x + (wb.x - wa.x) * frac, wa.y + (wb.y - wa.y) * frac)
                    if cid is not None:
                        api.connect_trenches(prev, cid)
                        prev = cid
                api.connect_trenches(prev, b)
        if apex_ids:
            mid_apex = apex_ids[len(apex_ids) // 2]
            wa = api.intel.work_by_id(mid_apex)
            if wa:
                c_hq = api.dig_comm((wa.x + hq.x) * 0.5, (wa.y + hq.y) * 0.5, suffix="01")
                api.connect_trenches(mid_apex, c_hq)
                api.connect_trenches(c_hq, hq.id)
        if dcps:
            api.dig_mg(dcps[0].x - 1600.0, dcps[0].y + 200.0, fire_bearing_deg=70.0)
            api.dig_mg(dcps[-1].x + 1600.0, dcps[-1].y + 200.0, fire_bearing_deg=110.0)
        all_trs = [tid for idx in range(len(dcps)) for tid in self.sector_front[idx] + self.sector_rear[idx]]
        deploy_in_trenches_two_per(api, all_trs, 22, fallback_xy=(hq.x, hq.y + 1500.0))
        api.deploy_company("regular", hq.x, hq.y, trench_id=hq.id)

    def _find_contested(self, api: OpponentAPI, n_sectors: int, vis: list[UnitView]) -> WorkView | None:
        for idx in range(n_sectors):
            for tid in self.sector_front.get(idx, []) + self.sector_rear.get(idx, []):
                w = api.intel.work_by_id(tid)
                if w is not None and any(dist(e.x, e.y, w.x, w.y) <= CONTESTED_DIST for e in vis):
                    return w
        return None

    def _shift_lateral(
        self, api: OpponentAPI, cos: list[UnitView], dcps: list[WorkView], pressure: list[int], hot_idx: int
    ) -> None:
        open_hot = [
            w
            for tid in self.sector_front.get(hot_idx, []) + self.sector_rear.get(hot_idx, [])
            if (w := api.intel.work_by_id(tid)) is not None and w.my_occupants < w.max_occupation
        ]
        if not open_hot:
            return
        donors = [
            c
            for qi in range(len(dcps))
            if qi != hot_idx and pressure[qi] == 0
            for c in cos
            if c.trench_id in set(self.sector_rear.get(qi, [])) and not c.in_melee and c.hp_frac >= FIT_HP
        ]
        for r, dst in zip(donors, open_hot, strict=False):
            api.order_garrison(r.id, dst.id)
            self.lateral_shifts += 1

    def step(self, api: OpponentAPI, t: float) -> None:
        dcps, vis, cos = _defender_snapshot(api)
        if not dcps:
            return
        hq = api.intel.my_hq()
        pressure = [
            sum(1 for e in vis if dist(e.x, e.y, cp.x, cp.y) <= PRESSURE_DIST)
            + (8 if cp.capture_team != api.intel.team_id() else 0)
            for cp in dcps
        ]
        hot_idx = max(range(len(dcps)), key=lambda i: pressure[i])
        for c in cos:
            if not c.in_melee and c.hp_frac < ROTATE_HP and c.trench_id in self.sector_front.get(hot_idx, ()):
                open_rear = [
                    tid
                    for tid in self.sector_rear.get(hot_idx, ())
                    if (w := api.intel.work_by_id(tid)) is not None and w.my_occupants < w.max_occupation
                ]
                if open_rear:
                    api.order_garrison(c.id, open_rear[0])
        contested = self._find_contested(api, len(dcps), vis)
        lost_cps = [c for c in dcps if c.capture_team != api.intel.team_id()]
        if contested is not None:
            fit = sorted(
                [c for c in cos if not c.in_melee and c.hp_frac >= FIT_HP and c.trench_id not in (contested.id, hq.id)],
                key=lambda c: dist(c.x, c.y, contested.x, contested.y),
            )
            for r in fit[:2]:
                api.order_attack_pos(r.id, contested.x, contested.y)
                self.gegenstoss_orders += 1
        elif lost_cps:
            lcp = lost_cps[0]
            fit = sorted(
                [c for c in cos if not c.in_melee and c.hp_frac >= FIT_HP and c.trench_id != hq.id],
                key=lambda c: dist(c.x, c.y, lcp.x, lcp.y),
            )
            for r in fit[:3]:
                api.order_attack_pos(r.id, lcp.x, lcp.y)
                self.gegenstoss_orders += 1
        elif pressure[hot_idx] >= MIN_TWO:
            self._shift_lateral(api, cos, dcps, pressure, hot_idx)
        empty_trs = [tr for tr in api.intel.my_trenches() if tr.my_occupants < tr.max_occupation]
        for c in cos:
            if c.trench_id is None and not c.has_order and not c.in_melee and empty_trs:
                api.order_garrison(c.id, min(empty_trs, key=lambda tr: dist(tr.x, tr.y, c.x, c.y)).id)
        reinforce_if_needed(api, dcps[hot_idx].x, dcps[hot_idx].y - 1200.0, desired_pop=24, min_supply=40.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        forfeited = stats["action_log"].get("arty_forfeited", 0)
        fired = stats["action_log"].get("fire_heavy", 0) + stats["action_log"].get("fire_suppression", 0)
        ok = forfeited >= MIN_FOUR and fired == 0
        return (
            ok,
            f"arty_forfeited={forfeited}, shots={fired}, shifts={self.lateral_shifts}, "
            f"gegenstoss={self.gegenstoss_orders}",
        )


class DrawThemIntoMGsOpponent(BaseOpponent):
    name = "draw_them_into_mgs"
    display_name = "draw them into machine guns"
    role: Role = "defender"
    source = "players"

    def __init__(self) -> None:
        self.bait_idx = 0
        self.bait_front_id: int | None = None
        self.bait_rear_ids: list[int] = []
        self.last_arty_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        dcps = api.intel.my_side_cps()
        hq = api.intel.my_hq()
        self.bait_idx = rng.randrange(max(1, len(dcps)))
        use_razor = api.intel.has_tech(tech_levels.RAZORWIRE_TECH)
        for idx, cp in enumerate(dcps):
            ft = api.dig_trench(cp.x, cp.y + 700.0)
            rt1 = api.dig_trench(cp.x - 1200.0, cp.y - 900.0)
            rt2 = api.dig_trench(cp.x + 1200.0, cp.y - 900.0)
            if idx == self.bait_idx:
                self.bait_front_id = ft
                rt3 = api.dig_trench(cp.x, cp.y - 1700.0)
                self.bait_rear_ids = [t for t in (rt1, rt2, rt3) if t is not None]
                for wx in (-900.0, -300.0, 300.0, 900.0):
                    api.dig_wire(cp.x + wx, cp.y + 1500.0, razor=use_razor)
                api.dig_mg(cp.x - 1700.0, cp.y - 200.0, fire_bearing_deg=55.0)
                api.dig_mg(cp.x + 1700.0, cp.y - 200.0, fire_bearing_deg=125.0)
                api.dig_mg(cp.x, cp.y - 1400.0, fire_bearing_deg=90.0)
                api.deploy_company("regular", cp.x, cp.y + 700.0, trench_id=ft)
                deploy_in_trenches_two_per(api, self.bait_rear_ids, 5, fallback_xy=(cp.x, cp.y - 900.0))
            else:
                ft2 = api.dig_trench(cp.x + (1200.0 if idx == 0 else -1200.0), cp.y + 500.0)
                for wx in (-450.0, 450.0):
                    api.dig_wire(cp.x + wx, cp.y + 1450.0, razor=False)
                api.dig_mg(cp.x + (1200.0 if idx == 0 else -1200.0), cp.y - 300.0, fire_bearing_deg=90.0)
                trs = [t for t in (ft, ft2, rt1, rt2) if t is not None]
                deploy_in_trenches_two_per(api, trs, 6, fallback_xy=(cp.x, cp.y))
        _garrison_hq_and_connect(api, hq)

    def step(self, api: OpponentAPI, t: float) -> None:
        dcps, vis, cos = _defender_snapshot(api)
        self.last_arty_t = defender_shell_open_and_retake(
            api, vis, cos, dcps, timing=(t, self.last_arty_t, ARTY_CD_SLOW)
        )
        if self.bait_front_id is not None and dcps:
            bcp = dcps[self.bait_idx % len(dcps)]
            if any(e.trench_id is None and dist(e.x, e.y, bcp.x, bcp.y) <= BAIT_NEAR_DIST for e in vis):
                btr = api.intel.work_by_id(self.bait_front_id)
                if btr is not None and btr.my_occupants < btr.max_occupation:
                    rears = [c for c in cos if c.trench_id in self.bait_rear_ids and not c.in_melee]
                    if rears:
                        api.order_garrison(rears[0].id, self.bait_front_id)
        empty_trs = [tr for tr in api.intel.my_trenches() if tr.my_occupants < tr.max_occupation]
        if empty_trs:
            reinforce_if_needed(api, empty_trs[0].x, empty_trs[0].y, desired_pop=22, min_supply=90.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        mgs = stats["action_log"].get("mgs_dug", 0)
        return mgs >= MIN_THREE, f"mgs_dug={mgs}, wires_dug={stats['action_log'].get('wires_dug', 0)}"


class NoFrontCommWireRiflesOpponent(BaseOpponent):
    name = "no_front_comm_wire_rifles"
    display_name = "no front comm, wire and rifles"
    role: Role = "defender"
    source = "players"

    def __init__(self) -> None:
        self.line1_ids: list[int] = []
        self.line2_ids: list[int] = []
        self.line3_ids: list[int] = []
        self.sidesteps = 0
        self.last_arty_t = -999.0

    def _connect_lines(self, api: OpponentAPI, hq: WorkView, y_line2: float, y_line3: float) -> None:
        for a, b in pairwise(self.line1_ids):
            api.connect_trenches(a, b)
        for a, b in pairwise(self.line2_ids):
            api.connect_trenches(a, b)
        for b in self.line3_ids:
            if (wb := api.intel.work_by_id(b)) is not None:
                cid = api.dig_comm(wb.x, (y_line2 + y_line3) * 0.5, suffix="01")
                for a in self.line2_ids:
                    if (wa := api.intel.work_by_id(a)) is not None and abs(wa.x - wb.x) <= LINE2_CONNECT_DX_U:
                        api.connect_trenches(a, cid)
                api.connect_trenches(b, cid)
        c_hq = api.dig_comm(hq.x, (y_line3 + hq.y) * 0.5, suffix="01")
        for b in self.line3_ids:
            api.connect_trenches(b, c_hq)
        api.connect_trenches(c_hq, hq.id)

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        dcps = api.intel.my_side_cps()
        hq = api.intel.my_hq()
        y_front = min(-2400.0, max((c.y for c in dcps), default=-4800.0) + 900.0)
        y_line2 = y_front - 2200.0
        y_line3 = max(hq.y + 1800.0, y_line2 - 2200.0)
        x_lo = min((c.x for c in dcps), default=-5000.0) - 1200.0
        x_hi = max((c.x for c in dcps), default=5000.0) + 1200.0
        for i in range(8):
            x = x_lo + (x_hi - x_lo) * i / 7.0
            if (tid := api.dig_trench(x, y_front)) is not None:
                self.line1_ids.append(tid)
            api.dig_wire(x - 350.0, y_front + 850.0)
            api.dig_wire(x + 350.0, y_front + 850.0)
        self.line2_ids = [
            tid
            for i in range(6)
            if (tid := api.dig_trench(x_lo + (x_hi - x_lo) * i / 5.0, y_line2, improved=True)) is not None
        ]
        self.line3_ids = [
            tid
            for x in (hq.x - 2200.0, hq.x, hq.x + 2200.0)
            if (tid := api.dig_trench(x, y_line3, improved=True)) is not None
        ]
        self._connect_lines(api, hq, y_line2, y_line3)
        api.dig_light_arty(hq.x - 2800.0, max(api.intel.map_bounds()[0][1] + 1400.0, hq.y + 1200.0))
        for i, tid in enumerate(self.line1_ids):
            if i not in (MIN_TWO, MIN_FIVE):
                w = api.intel.work_by_id(tid)
                api.deploy_company("regular", w.x if w else 0.0, y_front, trench_id=tid)
        deploy_in_trenches_two_per(api, self.line2_ids + self.line3_ids, 14, fallback_xy=(hq.x, y_line2))
        api.deploy_company("regular", hq.x, hq.y, trench_id=hq.id)

    def step(self, api: OpponentAPI, t: float) -> None:
        _, vis, cos = _defender_snapshot(api)
        trs_by_id = {tr.id: tr for tr in api.intel.my_trenches()}
        for c in cos:
            if (
                not c.in_melee
                and c.suppressed
                and c.trench_id in self.line1_ids
                and (cur := trs_by_id.get(c.trench_id))
            ):
                nbrs = [
                    trs_by_id[n]
                    for n in cur.connected_ids
                    if n in trs_by_id and trs_by_id[n].my_occupants < trs_by_id[n].max_occupation
                ]
                if nbrs:
                    api.order_garrison(c.id, nbrs[0].id)
                    self.sidesteps += 1
        self.last_arty_t = defender_shell_open_and_retake(api, vis, [], [], timing=(t, self.last_arty_t, ARTY_CD_FAST))
        lost = [c for c in api.intel.my_side_cps() if c.capture_team != api.intel.team_id()]
        if lost:
            lcp = lost[0]
            if t - self.last_arty_t >= ARTY_CD_STD and safe_fire_suppression(api, lcp.x, lcp.y):
                self.last_arty_t = t
            res = sorted(
                [c for c in cos if c.trench_id in self.line2_ids and not c.in_melee and c.hp_frac > L2_MIN_HP],
                key=lambda c: dist(c.x, c.y, lcp.x, lcp.y),
            )
            for r in res[:2]:
                api.order_attack_pos(r.id, lcp.x, lcp.y)
        reinforce_if_needed(api, api.intel.my_hq().x, -5000.0, desired_pop=22, min_supply=90.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        mgs = stats["action_log"].get("mgs_dug", 0)
        mortars = stats["action_log"].get("mortars_dug", 0)
        ok = mgs == 0 and mortars == 0 and len(self.line1_ids) >= MIN_FOUR
        return ok, f"mgs={mgs}, l1={len(self.line1_ids)}, sidesteps={self.sidesteps}"


class CommandTrenchFortressOpponent(BaseOpponent):
    name = "command_trench_fortress"
    display_name = "command trench fortress"
    role: Role = "defender"
    source = "players"

    def __init__(self) -> None:
        self.inner_trench_ids: list[int] = []
        self.counter_started = False
        self.last_arty_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        dcps = api.intel.my_side_cps()
        hq = api.intel.my_hq()
        use_razor = api.intel.has_tech(tech_levels.RAZORWIRE_TECH)
        for cp in dcps:
            ft = api.dig_trench(cp.x, cp.y + 500.0)
            api.deploy_company("regular", cp.x, cp.y + 500.0, trench_id=ft)
        r1_y, r2_y = hq.y + 2600.0, hq.y + 1200.0
        for off in (-3200.0, -1600.0, 0.0, 1600.0, 3200.0):
            if (tid := api.dig_trench(hq.x + off, r1_y, improved=True)) is not None:
                self.inner_trench_ids.append(tid)
            api.dig_wire(hq.x + off - 350.0, r1_y + 950.0, razor=use_razor)
            api.dig_wire(hq.x + off + 350.0, r1_y + 950.0, razor=use_razor)
        for off in (-2200.0, 0.0, 2200.0):
            if (tid := api.dig_trench(hq.x + off, r2_y, improved=True)) is not None:
                self.inner_trench_ids.append(tid)
        api.dig_mg(hq.x - 2400.0, r1_y - 300.0, fire_bearing_deg=70.0)
        api.dig_mg(hq.x + 2400.0, r1_y - 300.0, fire_bearing_deg=110.0)
        api.dig_mg(hq.x, r2_y + 300.0, fire_bearing_deg=90.0)
        api.dig_mortar(hq.x, r2_y - 400.0)
        deploy_in_trenches_two_per(api, self.inner_trench_ids, 15, fallback_xy=(hq.x, r2_y))
        _garrison_hq_and_connect(api, hq)

    def step(self, api: OpponentAPI, t: float) -> None:
        dcps, vis, cos = _defender_snapshot(api)
        hq = api.intel.my_hq()
        close = [e for e in vis if dist(e.x, e.y, hq.x, hq.y) <= FORT_CLOSE_DIST]
        if close and t - self.last_arty_t >= ARTY_CD_STD:
            tgt = min(close, key=lambda e: dist(e.x, e.y, hq.x, hq.y))
            if safe_fire_suppression(api, tgt.x, tgt.y) or safe_fire_heavy(api, tgt.x, tgt.y):
                self.last_arty_t = t
        lost = [c for c in dcps if c.capture_team != api.intel.team_id()]
        if t >= FORT_COUNTER_S and not close and lost:
            self.counter_started = True
        if self.counter_started and lost:
            tgt_cp = lost[0]
            if t - self.last_arty_t >= ARTY_CD_HEAVY and safe_fire_suppression(api, tgt_cp.x, tgt_cp.y):
                self.last_arty_t = t
            for c in [c for c in cos if not c.in_melee and c.trench_id != hq.id and c.hp_frac >= FORT_MIN_HP][:8]:
                api.order_attack_pos(c.id, tgt_cp.x, tgt_cp.y)
        reinforce_if_needed(api, hq.x, hq.y + 1200.0, desired_pop=22, min_supply=100.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        return len(
            self.inner_trench_ids
        ) >= MIN_FIVE, f"inner_trenches={len(self.inner_trench_ids)}, late_counter={self.counter_started}"


class ForestPinStallOpponent(BaseOpponent):
    name = "forest_pin_stall"
    display_name = "forest pin stall"
    role: Role = "defender"
    source = "red_team"
    red_team_ids = (4,)

    def __init__(self) -> None:
        self.skirmisher_ids: set[int] = set()
        self.screen_woods: list[tuple[float, float]] = []
        self.peek_cycles = 0
        self.last_arty_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        dcps = api.intel.my_side_cps()
        hq = api.intel.my_hq()
        fwd_woods = sorted(
            [w for w in api.intel.woods() if SCREEN_WOOD_Y_MIN <= w.y <= SCREEN_WOOD_Y_MAX],
            key=lambda w: (-w.y, 0 if w.blocking else 1),
        )
        self.screen_woods = [(w.x, w.y) for w in fwd_woods[:3]]
        all_trs: list[int] = []
        for cp in dcps:
            for ox, oy in ((-1100.0, 500.0), (1100.0, 500.0), (0.0, -900.0)):
                if (tid := api.dig_trench(cp.x + ox, cp.y + oy, improved=True)) is not None:
                    all_trs.append(tid)
            api.dig_wire(cp.x - 450.0, cp.y + 1350.0)
            api.dig_wire(cp.x + 450.0, cp.y + 1350.0)
            api.dig_mg(cp.x, cp.y - 300.0, fire_bearing_deg=90.0)
            api.dig_mortar(cp.x, cp.y - 1300.0)
        api.auto_connect_nearby_trenches(max_dist=2200.0)
        for i in range(MIN_TWO):
            if i < len(self.screen_woods):
                wx, wy = self.screen_woods[i]
            else:
                cp = dcps[i % len(dcps)] if dcps else hq
                wx, wy = cp.x + (1200.0 if i == 0 else -1200.0), cp.y + 1800.0
            if (cid := api.deploy_company("regular", wx, wy)) is not None:
                self.skirmisher_ids.add(cid)
        deploy_in_trenches_two_per(api, all_trs, 14, fallback_xy=(hq.x, hq.y + 2000.0))
        api.deploy_company("regular", hq.x, hq.y, trench_id=hq.id)

    def step(self, api: OpponentAPI, t: float) -> None:
        dcps, vis, cos = _defender_snapshot(api)
        for idx, c in enumerate([c for c in cos if c.id in self.skirmisher_ids]):
            if c.in_melee:
                continue
            bx, by = (
                self.screen_woods[idx % len(self.screen_woods)]
                if self.screen_woods
                else (dcps[idx % len(dcps)].x, dcps[idx % len(dcps)].y + 1500.0)
            )
            near_en = [e for e in vis if dist(e.x, e.y, c.x, c.y) <= SKIRMISH_DIST]
            if near_en and (c.in_combat or c.suppressed or int(t // PEEK_PERIOD) % 2 == 1):
                api.order_move(c.id, bx, by - 350.0)
                self.peek_cycles += 1
            elif near_en:
                api.order_move(c.id, bx, by + 250.0)
                self.peek_cycles += 1
            else:
                api.order_move(c.id, bx, by)
        non_skirm = [c for c in cos if c.id not in self.skirmisher_ids]
        self.last_arty_t = _retake_and_reinforce_rear(api, vis, non_skirm, dcps, (t, self.last_arty_t, ARTY_CD_STD))

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        return len(
            self.skirmisher_ids
        ) >= 1, f"skirmishers={len(self.skirmisher_ids)}, woods={len(self.screen_woods)}, peeks={self.peek_cycles}"


class GhostEmptyWingOpponent(BaseOpponent):
    name = "ghost_empty_wing"
    display_name = "ghost empty wing"
    role: Role = "defender"
    source = "red_team"
    red_team_ids = (6,)

    def __init__(self) -> None:
        self.ghost_idx = 0
        self.ambush_ids: set[int] = set()
        self.ambush_xy: tuple[float, float] = (0.0, -5500.0)
        self.ambush_sprung = False
        self.last_arty_t = -999.0

    def _ambush_kind(self, api: OpponentAPI, i: int) -> str:
        if i < MIN_TWO and api.intel.tech_tier() == "late":
            return "storm"
        return "elite" if api.intel.tech_tier() != "early" else "regular"

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        dcps = api.intel.my_side_cps()
        hq = api.intel.my_hq()
        self.ghost_idx = rng.randrange(max(1, len(dcps)))
        for idx, cp in enumerate(dcps):
            if idx == self.ghost_idx:
                api.dig_trench(cp.x, cp.y + 800.0)
                wood = pick_wood_near(api, cp.x, cp.y - 1200.0, y_bounds=(cp.y - 3600.0, cp.y - 200.0), max_dist=3800.0)
                bunk = api.dig_bunker(cp.x, cp.y - 1600.0)
                if wood is not None:
                    self.ambush_xy = (wood.x, wood.y)
                    for i in range(MIN_FIVE):
                        cid = api.deploy_company(self._ambush_kind(api, i), wood.x + (i - 2) * 140.0, wood.y)
                        if cid is None:
                            cid = api.deploy_company("regular", wood.x + (i - 2) * 140.0, wood.y)
                        if cid is not None:
                            self.ambush_ids.add(cid)
                else:
                    rt = bunk if bunk is not None else api.dig_trench(cp.x, cp.y - 1600.0, improved=True)
                    self.ambush_xy = (cp.x, cp.y - 1600.0)
                    self.ambush_ids.update(
                        deploy_in_trenches_two_per(
                            api,
                            [rt] if rt is not None else [],
                            MIN_FIVE,
                            fallback_xy=self.ambush_xy,
                            kind_fn=lambda i: self._ambush_kind(api, i),
                        )
                    )
            else:
                trs = [
                    t
                    for t in (
                        api.dig_trench(cp.x - 1000.0, cp.y + 700.0, improved=True),
                        api.dig_trench(cp.x + 1000.0, cp.y + 700.0, improved=True),
                        api.dig_trench(cp.x, cp.y - 900.0, improved=True),
                    )
                    if t is not None
                ]
                api.dig_wire(cp.x - 450.0, cp.y + 1500.0)
                api.dig_wire(cp.x + 450.0, cp.y + 1500.0)
                api.dig_mg(cp.x, cp.y - 200.0, fire_bearing_deg=90.0)
                deploy_in_trenches_two_per(api, trs, 8, fallback_xy=(cp.x, cp.y))
        _garrison_hq_and_connect(api, hq)

    def step(self, api: OpponentAPI, t: float) -> None:
        dcps, vis, cos = _defender_snapshot(api)
        if not dcps:
            return
        ghost_cp = dcps[self.ghost_idx % len(dcps)]
        intruders = [e for e in vis if dist(e.x, e.y, ghost_cp.x, ghost_cp.y) <= BAIT_NEAR_DIST]
        if intruders or ghost_cp.capture_team != api.intel.team_id():
            self.ambush_sprung = True
        ambushers = [c for c in cos if c.id in self.ambush_ids]
        if self.ambush_sprung:
            if (
                intruders
                and t - self.last_arty_t >= ARTY_CD_STD
                and (
                    safe_fire_heavy(api, intruders[0].x, intruders[0].y)
                    or safe_fire_suppression(api, intruders[0].x, intruders[0].y)
                )
            ):
                self.last_arty_t = t
            tx, ty = (intruders[0].x, intruders[0].y) if intruders else (ghost_cp.x, ghost_cp.y)
            for c in ambushers:
                if not c.in_melee:
                    api.order_attack_pos(c.id, tx, ty)
        else:
            for c in ambushers:
                if not c.in_melee and c.trench_id is None and dist(c.x, c.y, *self.ambush_xy) > AMBUSH_HOLD_DIST:
                    api.order_move(c.id, self.ambush_xy[0], self.ambush_xy[1])
        self.last_arty_t = defender_shell_open_and_retake(api, vis, [], [], timing=(t, self.last_arty_t, ARTY_CD_SLOW))
        reinforce_if_needed(api, ghost_cp.x, ghost_cp.y - 1600.0, desired_pop=22, min_supply=90.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        return len(self.ambush_ids) >= MIN_FOUR, f"ambush_cos={len(self.ambush_ids)}, sprung={self.ambush_sprung}"


class DoubleStallPingPongOpponent(BaseOpponent):
    name = "double_stall_ping_pong"
    display_name = "double-stall ping-pong"
    role: Role = "defender"
    source = "red_team"
    red_team_ids = (8,)

    def __init__(self) -> None:
        self.wing_trs: dict[int, list[int]] = {}
        self.central_res_tid: int | None = None
        self.active_wing: int | None = None
        self.wing_switches = 0
        self.last_arty_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        dcps = api.intel.my_side_cps()
        hq = api.intel.my_hq()
        apex_ids: list[int] = []
        for idx, cp in enumerate(dcps):
            self.wing_trs[idx] = [
                tid
                for ox, oy in ((-1000.0, 750.0), (1000.0, 750.0), (0.0, -800.0))
                if (tid := api.dig_trench(cp.x + ox, cp.y + oy, improved=True)) is not None
            ]
            if self.wing_trs[idx]:
                apex_ids.append(self.wing_trs[idx][-1])
            api.dig_wire(cp.x - 450.0, cp.y + 1500.0)
            api.dig_wire(cp.x + 450.0, cp.y + 1500.0)
            api.dig_mg(cp.x, cp.y - 200.0, fire_bearing_deg=90.0)
            api.dig_mortar(cp.x - 600.0, cp.y - 1100.0)
            api.dig_mortar(cp.x + 600.0, cp.y - 1100.0)
        mid_x = sum(c.x for c in dcps) / max(1, len(dcps))
        mid_y = sum(c.y for c in dcps) / max(1, len(dcps)) - 1900.0
        self.central_res_tid = api.dig_trench(mid_x, mid_y, improved=True)
        for aid in apex_ids:
            if (wa := api.intel.work_by_id(aid)) is not None and self.central_res_tid is not None:
                c1 = api.dig_comm((wa.x + mid_x) * 0.5, (wa.y + mid_y) * 0.5)
                api.connect_trenches(aid, c1)
                api.connect_trenches(c1, self.central_res_tid)
        api.auto_connect_nearby_trenches(max_dist=2000.0)
        all_wing = [tid for trs in self.wing_trs.values() for tid in trs]
        deploy_in_trenches_two_per(api, all_wing, 12, fallback_xy=(mid_x, mid_y))
        if self.central_res_tid is not None:
            deploy_in_trenches_two_per(api, [self.central_res_tid], MIN_TWO, fallback_xy=(mid_x, mid_y))
        api.deploy_company("regular", hq.x, hq.y, trench_id=hq.id)

    def step(self, api: OpponentAPI, t: float) -> None:
        dcps, vis, cos = _defender_snapshot(api)
        if not dcps:
            return
        pressures = [sum(1 for e in vis if dist(e.x, e.y, cp.x, cp.y) <= HOT_PRESSURE_DIST) for cp in dcps]
        hot_idx = max(range(len(dcps)), key=lambda i: pressures[i])
        if pressures[hot_idx] >= MIN_TWO:
            if self.active_wing is not None and self.active_wing != hot_idx:
                self.wing_switches += 1
            self.active_wing = hot_idx
            hot_cp = dcps[hot_idx]
            near_en = [e for e in vis if dist(e.x, e.y, hot_cp.x, hot_cp.y) <= PING_PONG_ARTY_DIST]
            if near_en and t - self.last_arty_t >= ARTY_CD_FAST:
                tgt = min(near_en, key=lambda e: dist(e.x, e.y, hot_cp.x, hot_cp.y))
                if safe_fire_suppression(api, tgt.x, tgt.y) or safe_fire_heavy(api, tgt.x, tgt.y):
                    self.last_arty_t = t
            open_hot = [
                w
                for tid in self.wing_trs.get(hot_idx, [])
                if (w := api.intel.work_by_id(tid)) is not None and w.my_occupants < w.max_occupation
            ]
            if open_hot:
                quiet_trs = {
                    tid for i, trs in self.wing_trs.items() if i != hot_idx and pressures[i] == 0 for tid in trs[2:]
                }
                if self.central_res_tid is not None:
                    quiet_trs.add(self.central_res_tid)
                movers = [c for c in cos if c.trench_id in quiet_trs and not c.in_melee and c.hp_frac > FIT_HP]
                for m, dst in zip(movers[:3], open_hot, strict=False):
                    api.order_garrison(m.id, dst.id)
        defender_shell_open_and_retake(api, [], cos, dcps, timing=(t, t, ARTY_CD_STD))
        reinforce_if_needed(api, dcps[hot_idx].x, dcps[hot_idx].y - 1200.0, desired_pop=22, min_supply=90.0)

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        mortars = stats["action_log"].get("mortars_dug", 0)
        ok = (mortars >= MIN_TWO or stats["defender_tech"] == "early") and self.central_res_tid is not None
        return (
            ok,
            f"mortars_dug={mortars}, central_junction={self.central_res_tid is not None}, "
            f"switches={self.wing_switches}",
        )


class TankInfantrySplitOpponent(BaseOpponent):
    name = "tank_infantry_split"
    display_name = "tank-infantry split"
    role: Role = "defender"
    source = "red_team"
    red_team_ids = (9,)

    def __init__(self) -> None:
        self.split_barrages = 0
        self.heavy_tank_shots = 0
        self.last_sup_t = -999.0
        self.last_heavy_t = -999.0

    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        dcps = api.intel.my_side_cps()
        hq = api.intel.my_hq()
        all_trs = [
            tid
            for cp in dcps
            for ox, oy in ((-1100.0, 650.0), (1100.0, 650.0), (0.0, -900.0))
            if (tid := api.dig_trench(cp.x + ox, cp.y + oy, improved=True)) is not None
        ]
        for cp in dcps:
            api.dig_mg(cp.x - 1300.0, cp.y - 250.0, fire_bearing_deg=70.0)
            api.dig_mg(cp.x + 1300.0, cp.y - 250.0, fire_bearing_deg=110.0)
        api.dig_light_arty(hq.x - 2200.0, max(api.intel.map_bounds()[0][1] + 1500.0, hq.y + 1200.0))
        deploy_in_trenches_two_per(api, all_trs, 16, fallback_xy=(hq.x, hq.y + 2000.0))
        _garrison_hq_and_connect(api, hq)

    def step(self, api: OpponentAPI, t: float) -> None:
        dcps, vis, cos = _defender_snapshot(api)
        tanks = [e for e in vis if e.is_tank and e.y < TANK_MAX_Y]
        inf = [e for e in vis if not e.is_tank and e.trench_id is None and e.y < INF_SPLIT_MAX_Y]
        if tanks:
            lead_tk = min(tanks, key=lambda e: e.y)
            if t - self.last_heavy_t >= ARTY_CD_HEAVY and safe_fire_heavy(api, lead_tk.x, lead_tk.y):
                self.last_heavy_t = t
                self.heavy_tank_shots += 1
            escorts = [e for e in inf if e.y > lead_tk.y + 250.0 and abs(e.x - lead_tk.x) <= ESCORT_DX_U]
            pin_xy = (
                (min(escorts, key=lambda e: e.y).x, min(escorts, key=lambda e: e.y).y)
                if escorts
                else (lead_tk.x, lead_tk.y + 900.0)
            )
            if t - self.last_sup_t >= ARTY_CD_FAST and safe_fire_suppression(api, pin_xy[0], pin_xy[1]):
                self.last_sup_t = t
                self.split_barrages += 1
        elif inf and t - self.last_sup_t >= ARTY_CD_FAST:
            sorted_inf = sorted(inf, key=lambda e: e.y)
            mid = sorted_inf[len(sorted_inf) // 2]
            if safe_fire_suppression(api, mid.x, mid.y):
                self.last_sup_t = t
                self.split_barrages += 1
            elif t - self.last_heavy_t >= ARTY_CD_HEAVY_INF and safe_fire_heavy(api, sorted_inf[0].x, sorted_inf[0].y):
                self.last_heavy_t = t
        _retake_and_reinforce_rear(api, [], cos, dcps, (t, t, ARTY_CD_STD))

    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        return (
            self.split_barrages + self.heavy_tank_shots
        ) >= 1, f"split_sup={self.split_barrages}, heavy_tank={self.heavy_tank_shots}"


DEFENDER_CLASSES: tuple[type[BaseOpponent], ...] = (
    VAndDepthOpponent,
    DrawThemIntoMGsOpponent,
    NoFrontCommWireRiflesOpponent,
    CommandTrenchFortressOpponent,
    ForestPinStallOpponent,
    GhostEmptyWingOpponent,
    DoubleStallPingPongOpponent,
    TankInfantrySplitOpponent,
)
