"""Fair fog-honest opponent API, forest hiding, and shared tactical helpers."""

from __future__ import annotations

import importlib
import math
import random
from abc import ABC, abstractmethod
from collections import defaultdict
from dataclasses import dataclass
from typing import Any, Literal

from .. import attack_ab, earthworks, real_maps, sim_truth, tech_levels

Role = Literal["attacker", "defender"]

REAL_MAPS: tuple[str, ...] = (
    "provins-d2",
    "arras-d0",
    "amiens-d2",
    "bastogne-d0",
    "aachen-d0",
    "villers-bretonneux-d0",
)
TECH_LEVELS: tuple[str, ...] = tech_levels.VALID_TECH_LEVELS
LEVEL_SUPPLY: dict[str, float] = {
    "early": 750.0,
    "middle": 850.0,
    "late": 950.0,
    "uneven_atk": 850.0,
    "uneven_def": 850.0,
}
DAILY_FIVE: tuple[str, ...] = (
    "edge_and_forest",
    "head_on_then_flank",
    "false_quiet_blitz",
    "v_and_depth",
    "ghost_empty_wing",
)

FOREST_SPOT_RADIUS = 750.0
FOREST_FIRE_REVEAL_RADIUS = 900.0
AIRCRAFT_SPOT_RADIUS = sim_truth.REVEAL_RECON_AIRCRAFT
BUNKER_OCC_HIGH = 5
BUNKER_OCC_LOW = 2
MIN_TWO_CO = 2
DEPLOY_MARGIN_X = 500.0
DEPLOY_MARGIN_Y = 600.0
DEPLOY_FRONT_Y = 1800.0
ORDER_MARGIN_U = 300.0
MEMORY_MAX_AGE_S = 90.0
DEFAULT_MEM_AGE_S = 45.0
SUP_SAFE_DIST_U = 850.0
SUP_MG_SAFE_DIST_U = 800.0
HEAVY_SAFE_DIST_U = 1050.0
HEAVY_MG_SAFE_DIST_U = 950.0
REAR_TRENCH_OFFSET_SUP = 600.0
REAR_TRENCH_OFFSET_HEAVY = 700.0
REAR_TRENCH_RADIUS_SUP = 3800.0
REAR_TRENCH_RADIUS_HEAVY = 4200.0
ASSAULT_WORK_RADIUS_U = 2800.0
ASSAULT_VIS_RADIUS_U = 700.0
ASSAULT_MY_NEAR_U = 800.0
GARRISON_FLAG_RADIUS_U = 2200.0
SPREAD_LANES = 3
SPREAD_ROW_STEP_U = 280.0
SPREAD_EDGE_MARGIN_U = 500.0
REINF_STORM_SUPPLY = 260.0
OPEN_ENEMY_MAX_Y = 1400.0
CLUSTER_RADIUS_U = 1300.0
RETAKE_MIN_HP = 0.45
DEFAULT_TRENCH_CAP = 2
NORTH_FACING_DEG = 90.0
SOUTH_FACING_DEG = 270.0
MG_FLIP_DEG = 180.0
FULL_DEG = 360.0
EPS = 1e-6


def dist(ax: float, ay: float, bx: float, by: float) -> float:
    return math.hypot(ax - bx, ay - by)


def clamp(val: float, lo: float, hi: float) -> float:
    return max(lo, min(hi, val))


def is_light_arty(obj_type: str) -> bool:
    u = obj_type.upper()
    return any(k in u for k in ("LIGHT_FIELD_GUN", "FRENCH_75", "FIELD_GUN", "75"))


def is_firing_trench_type(obj_type: str) -> bool:
    u = obj_type.upper()
    if "COMMUNICATION_TRENCH" in u:
        return False
    return "FIRING_TRENCH" in u or "TRENCH_FIRING" in u or "TRENCH_TRIANGLE_TEST" in u


def is_bunker_type(obj_type: str) -> bool:
    return "BUNKER" in obj_type.upper()


def is_revealed_work(obj: Any) -> bool:
    """Static enemy works matching StartsPreviouslyRevealed (never hidden troops)."""
    if not obj.valid or obj.classification != "Building":
        return False
    if "HQ" in obj.states or "CapturePoint" in obj.states:
        return True
    if obj.is_wire or obj.is_comm_trench or obj.is_turret or obj.is_mortar_spur:
        return True
    u = obj.obj_type.upper()
    return any(
        k in u
        for k in (
            "FIRING_TRENCH",
            "TRENCH_FIRING",
            "TRENCH_TRIANGLE_TEST",
            "COMMUNICATION_TRENCH",
            "TRENCH_SPUR_MG",
            "TRENCH_SPUR_MORTAR",
            "BARBWIRE",
            "RAZORWIRE",
            "BUNKER",
        )
    )


def apply_trench_capacity(obj: Any, trench_max_occupation: int) -> None:
    """Apply real game XML occupation capacity (2 per firing trench/HQ, 5 per bunker)."""
    if not obj.valid or obj.classification != "Building":
        return
    u = obj.obj_type.upper()
    if "HQ" in obj.states or is_firing_trench_type(u):
        obj.max_occupation = max(1, int(trench_max_occupation))
        obj.states.add("CanGarrison")
    elif is_bunker_type(u):
        obj.max_occupation = BUNKER_OCC_HIGH if trench_max_occupation >= MIN_TWO_CO else BUNKER_OCC_LOW
        obj.states.add("CanGarrison")


def wrap_request_create_with_capacity(world: Any, raw_request: Any, *, trench_max_occupation: int = 2) -> Any:
    """Wrap Request_Create_Structure with earthworks physics and XML trench capacity."""
    wrapped = earthworks.wrap_request_create(world, raw_request)
    objects = world.objects

    def create(*args: Any) -> Any:
        before = set(objects)
        ref, err = wrapped(*args)
        if ref is not None:
            for oid in set(objects) - before:
                obj = objects[oid]
                if obj.valid:
                    apply_trench_capacity(obj, trench_max_occupation)
        return ref, err

    return create


def _friendly_spots_wood(world: Any, player_id: int, x: float, y: float) -> bool:
    r_spot2 = FOREST_SPOT_RADIUS * FOREST_SPOT_RADIUS
    r_air2 = AIRCRAFT_SPOT_RADIUS * AIRCRAFT_SPOT_RADIUS
    for obj in world.objects.values():
        if not obj.valid or obj.owner_id != player_id or obj.classification != "Company" or obj.is_artillery:
            continue
        d2 = (obj.x - x) ** 2 + (obj.y - y) ** 2
        if obj.is_aircraft:
            if sim_truth.is_recon_aircraft(obj.obj_type) and d2 <= r_air2:
                return True
        elif d2 <= r_spot2:
            return True
    return False


def install_forest_hiding(world: Any, bmap: real_maps.BattlefieldMap, *, enabled: bool = True) -> None:
    """Enforce symmetric forest hiding (IsInBrush) on top of real_maps.install_terrain_physics."""
    if not enabled:

        def _strip_brush(w: Any, _dt: float) -> None:
            for obj in w.objects.values():
                if obj.valid and "IsInBrush" in obj.states:
                    obj.states.discard("IsInBrush")

        world.add_physics_hook(_strip_brush)
        return

    base_can_see = world.can_see_position

    def brush_can_see(player_id: int, x: float, y: float) -> bool:
        if not base_can_see(player_id, x, y):
            return False
        if world.always_visible or not bmap.in_woods(x, y):
            return True
        return _friendly_spots_wood(world, player_id, x, y)

    world.can_see_position = brush_can_see
    base_los_block = world.is_los_blocked_by_smoke
    r_fire2 = FOREST_FIRE_REVEAL_RADIUS * FOREST_FIRE_REVEAL_RADIUS

    def brush_los_blocked(x0: float, y0: float, x1: float, y1: float, is_aircraft_observer: bool = False) -> bool:
        if base_los_block(x0, y0, x1, y1, is_aircraft_observer=is_aircraft_observer):
            return True
        if is_aircraft_observer:
            return False
        return bool((x1 - x0) ** 2 + (y1 - y0) ** 2 > r_fire2 and bmap.in_woods(x1, y1) and not bmap.in_woods(x0, y0))

    world.is_los_blocked_by_smoke = brush_los_blocked


def make_fair_host(rt: Any, world: Any, *, trench_max_occupation: int = 2, **kwargs: Any) -> Any:
    """Build a SimulationHost subclass with symmetric Is_Player_Human, level-0 prices, and trench capacity."""
    cap = max(1, int(trench_max_occupation))

    class _FairHost(rt.host_cls):
        def _build_pggame_lib(self) -> Any:
            lib = super()._build_pggame_lib()

            def is_human(ref: Any) -> bool:
                o = self.obj(ref)
                return bool(o is not None and o.classification == "Player" and o.id != self.world.local_ai_player_id)

            orig_get = lib["Get_Default_Attribute_Value"]
            lib["Is_Player_Human"] = is_human
            lib["Get_Default_Attribute_Value"] = lambda tn, at, lvl=None: orig_get(tn, at) if lvl in (None, 0) else None
            return lib

        def _build_pgserver_lib(self) -> Any:
            lib = super()._build_pgserver_lib()
            lib["Request_Create_Structure"] = wrap_request_create_with_capacity(
                self.world, lib["Request_Create_Structure"], trench_max_occupation=cap
            )
            return lib

    host = _FairHost(world, **kwargs)
    sim_truth.wrap_host_truth(host)
    return host


@dataclass(frozen=True)
class UnitView:
    """Immutable fog-legal snapshot of one company or balloon."""

    id: int
    x: float
    y: float
    hp_frac: float
    trench_id: int | None
    is_tank: bool
    is_artillery: bool
    is_balloon: bool
    in_brush: bool
    suppressed: bool
    in_melee: bool
    in_combat: bool
    has_order: bool


@dataclass(frozen=True)
class WorkView:
    """Immutable fog-legal snapshot of one static work or flag."""

    id: int
    capture_team: int
    x: float
    y: float
    is_cp: bool
    is_firing_trench: bool
    is_bunker: bool
    is_wire: bool
    is_mg: bool
    is_mortar: bool
    max_occupation: int
    my_occupants: int
    connected_ids: tuple[int, ...]


@dataclass(frozen=True)
class ArtilleryView:
    """Immutable snapshot of one friendly artillery battery."""

    id: int
    x: float
    y: float
    is_light: bool
    ready: bool


@dataclass(frozen=True)
class WoodView:
    """Immutable view of one woodland copse."""

    x: float
    y: float
    blocking: bool


def _to_unit_view(obj: Any, now: float) -> UnitView:
    return UnitView(
        id=obj.id,
        x=float(obj.x),
        y=float(obj.y),
        hp_frac=float(obj.health) / max(1.0, float(obj.max_health)),
        trench_id=obj.occupied_trench_id,
        is_tank=bool(obj.is_tank),
        is_artillery=bool(obj.is_artillery),
        is_balloon=bool(obj.is_balloon),
        in_brush=("IsInBrush" in obj.states),
        suppressed=(obj.suppressed_until > now or "UnderSuppression" in obj.states),
        in_melee=("InMeleeCombat" in obj.states),
        in_combat=("InCombat" in obj.states or "UnderFire" in obj.states),
        has_order=(obj.order is not None),
    )


def _to_work_view(obj: Any, my_id: int, world: Any) -> WorkView:
    u = obj.obj_type.upper()
    is_hq = "HQ" in obj.states
    is_cp = "CapturePoint" in obj.states
    my_occ = sum(
        1
        for cid in obj.occupants
        if cid in world.objects and world.objects[cid].valid and world.objects[cid].owner_id == my_id
    )
    return WorkView(
        id=obj.id,
        capture_team=obj.capture_owning_team,
        x=float(obj.x),
        y=float(obj.y),
        is_cp=is_cp,
        is_firing_trench=(is_firing_trench_type(u) and not is_hq and not is_cp),
        is_bunker=is_bunker_type(u),
        is_wire=bool(obj.is_wire),
        is_mg=bool(obj.is_turret or "SPUR_MG" in u),
        is_mortar=bool(obj.is_mortar_spur or "SPUR_MORTAR" in u),
        max_occupation=int(obj.max_occupation),
        my_occupants=my_occ,
        connected_ids=tuple(sorted(obj.connected_trenches)),
    )


@dataclass(frozen=True)
class SideContext:
    """Per-side world, role, tech profile, map, and visibility settings for an opponent."""

    world: Any
    player_id: int
    role: Role
    profile: tech_levels.SideTechProfile
    bmap: real_maps.BattlefieldMap
    forest_hiding: bool = True


class FogIntel:
    """Strict fog-of-war + IsInBrush view for an opponent script. Never leaks hidden enemies."""

    def __init__(self, ctx: SideContext) -> None:
        self.__world = ctx.world
        self.__pid = ctx.player_id
        self.__role = ctx.role
        self.__profile = ctx.profile
        self.__bmap = ctx.bmap
        self.__forest_hiding = ctx.forest_hiding
        self._memory: dict[int, tuple[float, UnitView]] = {}
        self.fog_checks: int = 0

    def _player(self) -> Any:
        return self.__world.objects[self.__pid]

    def tech_tier(self) -> str:
        return self.__profile.name

    def trench_level(self) -> int:
        return self.__profile.trench_level

    def team_id(self) -> int:
        return int(self._player().team_id)

    def supply(self) -> float:
        return float(self._player().currency)

    def population(self) -> int:
        return int(self._player().population)

    def max_population(self) -> int:
        return int(self._player().max_population)

    def has_tech(self, tech: str) -> bool:
        return tech in self._player().states

    def map_bounds(self) -> tuple[tuple[float, float], tuple[float, float]]:
        return self.__bmap.bounds_xy

    def woods(self) -> list[WoodView]:
        return [WoodView(w.x, w.y, w.blocking) for w in self.__bmap.woods]

    def can_see(self, x: float, y: float) -> bool:
        self.fog_checks += 1
        return bool(self.__world.can_see_position(self.__pid, float(x), float(y)))

    def my_companies(self) -> list[UnitView]:
        now = self.__world.now
        return [
            _to_unit_view(o, now)
            for o in self.__world.objects.values()
            if o.valid
            and o.classification == "Company"
            and o.owner_id == self.__pid
            and not o.is_artillery
            and not o.is_aircraft
        ]

    def my_artillery(self) -> list[ArtilleryView]:
        now = self.__world.now
        out: list[ArtilleryView] = []
        for o in self.__world.objects.values():
            if o.valid and o.classification == "Company" and o.owner_id == self.__pid and o.is_artillery:
                ready = (
                    "BarrageInProgress" not in o.states
                    and "CombatAbilityInUse" not in o.states
                    and o.ability_ready_at <= now + EPS
                )
                out.append(ArtilleryView(o.id, float(o.x), float(o.y), is_light_arty(o.obj_type), ready))
        return out

    def my_hq(self) -> WorkView:
        for o in self.__world.objects.values():
            if o.valid and "HQ" in o.states and o.owner_id == self.__pid:
                return _to_work_view(o, self.__pid, self.__world)
        msg = "Own HQ not found"
        raise RuntimeError(msg)

    def enemy_hq(self) -> WorkView:
        my_team = self.team_id()
        for o in self.__world.objects.values():
            if o.valid and "HQ" in o.states and o.team_id != my_team:
                return _to_work_view(o, self.__pid, self.__world)
        msg = "Enemy HQ not found"
        raise RuntimeError(msg)

    def all_cps(self) -> list[WorkView]:
        return [
            _to_work_view(o, self.__pid, self.__world)
            for o in self.__world.objects.values()
            if o.valid and "CapturePoint" in o.states
        ]

    def enemy_side_cps(self) -> list[WorkView]:
        cps = self.all_cps()
        picked = [c for c in cps if (c.y < 0.0 if self.__role == "attacker" else c.y >= 0.0)]
        return sorted(picked, key=lambda c: c.x)

    def my_side_cps(self) -> list[WorkView]:
        cps = self.all_cps()
        picked = [c for c in cps if (c.y >= 0.0 if self.__role == "attacker" else c.y < 0.0)]
        return sorted(picked, key=lambda c: c.x)

    def my_trenches(self) -> list[WorkView]:
        return [
            _to_work_view(o, self.__pid, self.__world)
            for o in self.__world.objects.values()
            if o.valid
            and o.classification == "Building"
            and o.owner_id == self.__pid
            and (is_firing_trench_type(o.obj_type) or is_bunker_type(o.obj_type))
            and "HQ" not in o.states
        ]

    def revealed_works(self) -> list[WorkView]:
        """Static enemy works matching StartsPreviouslyRevealed (never hidden troops)."""
        my_team = self.team_id()
        return [
            _to_work_view(o, self.__pid, self.__world)
            for o in self.__world.objects.values()
            if o.valid and o.team_id != my_team and is_revealed_work(o)
        ]

    def enemy_concealed_in_brush(self, obj: Any) -> bool:
        if not self.__forest_hiding or "IsInBrush" not in obj.states or "InMeleeCombat" in obj.states:
            return False
        return not _friendly_spots_wood(self.__world, self.__pid, obj.x, obj.y)

    def refresh_vision(self) -> list[UnitView]:
        """Poll visible enemy companies/balloons through real fog + IsInBrush stealth."""
        my_team = self.team_id()
        now = self.__world.now
        seen: list[UnitView] = []
        for o in self.__world.objects.values():
            if not o.valid or o.team_id == my_team or o.is_aircraft:
                continue
            if not (o.classification == "Company" or o.is_balloon):
                continue
            self.fog_checks += 1
            if self.enemy_concealed_in_brush(o):
                continue
            if self.__world.can_see_position(self.__pid, o.x, o.y):
                uv = _to_unit_view(o, now)
                seen.append(uv)
                self._memory[o.id] = (now, uv)
        for oid in [k for k, (ts, _u) in self._memory.items() if now - ts > MEMORY_MAX_AGE_S]:
            del self._memory[oid]
        return seen

    def visible_enemies(self) -> list[UnitView]:
        return self.refresh_vision()

    def visible_enemy_artillery(self) -> list[UnitView]:
        return [e for e in self.refresh_vision() if e.is_artillery]

    def remembered_enemies(self, max_age_s: float = DEFAULT_MEM_AGE_S) -> list[tuple[float, UnitView]]:
        now = self.__world.now
        return [(now - ts, uv) for ts, uv in self._memory.values() if now - ts <= max_age_s]

    def work_by_id(self, wid: int) -> WorkView | None:
        o = self.__world.objects.get(wid)
        if o is None or not o.valid or o.classification != "Building":
            return None
        if o.owner_id != self.__pid and not is_revealed_work(o):
            return None
        return _to_work_view(o, self.__pid, self.__world)


class OpponentAPI:
    """Fair command API for opponent scripts; routes every purchase/shot through PGServer."""

    def __init__(self, ctx: SideContext, host: Any, *, paths: Any = None) -> None:
        self.__world = ctx.world
        self.__host = host
        self.__pid = ctx.player_id
        self.__role = ctx.role
        self.__bmap = ctx.bmap
        self.__paths = paths
        self.intel = FogIntel(ctx)
        pgserver = host._pglua_cache["Libs.PGServer"]
        self.__req_struct = pgserver["Request_Create_Structure"]
        self.__create_reinf = pgserver["Create_Reinforcement"]
        self.__use_ability = pgserver["Use_Ability_Item_With_Target_Position"]
        self.action_log: dict[str, int] = defaultdict(int)

    def _is_allies(self) -> bool:
        return self.__world.objects[self.__pid].faction == "Faction1"

    def _side_facing(self) -> float:
        return SOUTH_FACING_DEG if self.__role == "attacker" else NORTH_FACING_DEG

    def _infantry_type(self, kind: str) -> str:
        allies = self._is_allies()
        k = kind.lower()
        if k == "elite":
            return "COMPANY_INFANTRY_FRENCH_ELITE" if allies else "COMPANY_INFANTRY_GERMAN_ELITE"
        if k == "storm":
            if allies:
                return "COMPANY_INFANTRY_FRENCH_ELITE"
            return (
                "COMPANY_INFANTRY_GERMAN_STORMTROOPER"
                if self.intel.has_tech("TECH_INFCOM_FlameWarfare")
                else "COMPANY_INFANTRY_GERMAN_ELITE"
            )
        if k == "tank":
            return "COMPANY_TANK_BRITISH_M4_F" if allies else "COMPANY_TANK_GERMAN_M4_F"
        return "COMPANY_INFANTRY_FRENCH" if allies else "COMPANY_INFANTRY_GERMAN"

    def _clamp_deploy_xy(self, x: float, y: float) -> tuple[float, float]:
        (xmin, ymin), (xmax, ymax) = self.__bmap.bounds_xy
        fx = clamp(float(x), xmin + DEPLOY_MARGIN_X, xmax - DEPLOY_MARGIN_X)
        if self.__role == "attacker":
            fy = clamp(float(y), DEPLOY_FRONT_Y, ymax - DEPLOY_MARGIN_Y)
        else:
            fy = clamp(float(y), ymin + DEPLOY_MARGIN_Y, -DEPLOY_FRONT_Y)
        return fx, fy

    def _dig(self, obj_type: str, x: float, y: float, facing: float = NORTH_FACING_DEG) -> int | None:
        if self.__world.game_phase == "GAME_PHASE_TACTICAL_BATTLE":
            return None
        fx, fy = self._clamp_deploy_xy(x, y)
        ref, _err = self.__req_struct(
            self.__host.ref(self.__pid), obj_type, fx, fy, float(facing) % FULL_DEG, True, False
        )
        oid = self.__host.obj_id(ref)
        if oid is not None:
            self.action_log["dug"] += 1
        return oid

    def dig_trench(self, x: float, y: float, suffix: str = "00", improved: bool = False) -> int | None:
        fac = self._side_facing()
        if improved and self.intel.has_tech(tech_levels.TRENCH_TECH_L2):
            ot = tech_levels.firing_trench_type_for_level(f"FIRING_TRENCH_BASIC_{suffix}", self.intel.trench_level())
            oid = self._dig(ot, x, y, fac)
            if oid is not None:
                return oid
        return self._dig(f"FIRING_TRENCH_BASIC_{suffix}", x, y, fac)

    def dig_bunker(self, x: float, y: float) -> int | None:
        if not self.intel.has_tech(tech_levels.BUNKER_TECH):
            return None
        oid = self._dig("TRENCH_RESERVE_BUNKER_00", x, y, self._side_facing())
        if oid is not None:
            self.action_log["bunkers_dug"] += 1
        return oid

    def dig_comm(self, x: float, y: float, suffix: str = "00") -> int | None:
        return self._dig(f"COMMUNICATION_TRENCH_{suffix}", x, y, self._side_facing())

    def dig_wire(self, x: float, y: float, razor: bool = False) -> int | None:
        fac = self._side_facing()
        if razor and self.intel.has_tech(tech_levels.RAZORWIRE_TECH):
            oid = self._dig("GRID_PLACE_RAZORWIRE_00", x, y, fac)
            if oid is not None:
                self.action_log["wires_dug"] += 1
                return oid
        if not self.intel.has_tech(tech_levels.WIRE_TECH):
            return None
        oid = self._dig("GRID_PLACE_BARBWIRE_00", x, y, fac)
        if oid is not None:
            self.action_log["wires_dug"] += 1
        return oid

    def dig_mg(self, x: float, y: float, fire_bearing_deg: float | None = None) -> int | None:
        fire_dir = self._side_facing() if fire_bearing_deg is None else float(fire_bearing_deg)
        spur_facing = (fire_dir + MG_FLIP_DEG) % FULL_DEG
        ot = "TRENCH_SPUR_MG_VICKERS_01" if self._is_allies() else "TRENCH_SPUR_MG_GERMAN_04"
        oid = self._dig(ot, x, y, spur_facing)
        if oid is not None:
            self.action_log["mgs_dug"] += 1
        return oid

    def dig_mortar(self, x: float, y: float) -> int | None:
        if not self.intel.has_tech(tech_levels.MORTAR_TECH):
            return None
        ot = "TRENCH_SPUR_MORTAR_STOKES" if self._is_allies() else "TRENCH_SPUR_MORTAR_GERMAN"
        oid = self._dig(ot, x, y, self._side_facing())
        if oid is not None:
            self.action_log["mortars_dug"] += 1
        return oid

    def dig_light_arty(self, x: float, y: float) -> int | None:
        ot = (
            "TRENCH_ARTILLERY_COMPANY_FRENCH_75_00" if self._is_allies() else "TRENCH_LIGHT_FIELD_GUN_COMPANY_GERMAN_00"
        )
        oid = self._dig(ot, x, y, self._side_facing())
        if oid is not None:
            self.action_log["light_arty_dug"] += 1
        return oid

    def dig_heavy_arty(self, x: float, y: float) -> int | None:
        ot = "TRENCH_ARTILLERY_COMPANY_BRITISH_00" if self._is_allies() else "TRENCH_ARTILLERY_COMPANY_GERMAN_00"
        oid = self._dig(ot, x, y, self._side_facing())
        if oid is not None:
            self.action_log["heavy_arty_dug"] += 1
        return oid

    def connect_trenches(self, a_id: int | None, b_id: int | None) -> None:
        if a_id is None or b_id is None or a_id == b_id:
            return
        a = self.__world.objects.get(a_id)
        b = self.__world.objects.get(b_id)
        if a and b and a.valid and b.valid and a.owner_id == self.__pid and b.owner_id == self.__pid:
            self.__world.connect_trenches(a_id, b_id)

    def auto_connect_nearby_trenches(self, max_dist: float = 2200.0) -> None:
        objs = [
            o
            for o in self.__world.objects.values()
            if o.valid
            and o.owner_id == self.__pid
            and o.classification == "Building"
            and (
                is_firing_trench_type(o.obj_type)
                or is_bunker_type(o.obj_type)
                or "COMMUNICATION" in o.obj_type.upper()
                or "HQ" in o.states
            )
        ]
        for i, a in enumerate(objs):
            for b in objs[i + 1 :]:
                if math.hypot(a.x - b.x, a.y - b.y) <= max_dist:
                    self.__world.connect_trenches(a.id, b.id)

    def forfeit_starting_artillery(self) -> None:
        """Remove own pre-placed artillery batteries with ZERO Supply refund."""
        if self.__world.game_phase == "GAME_PHASE_TACTICAL_BATTLE":
            return
        for o in list(self.__world.objects.values()):
            if o.valid and o.owner_id == self.__pid and o.is_artillery:
                self.__world.kill_object(o.id, count_as_loss=False)
                self.action_log["arty_forfeited"] += 1

    def deploy_company(
        self, kind: str = "regular", x: float = 0.0, y: float = 0.0, trench_id: int | None = None
    ) -> int | None:
        """Buy and deploy a company during pre-battle using exact XML price, pool, and pop cap."""
        if self.__world.game_phase == "GAME_PHASE_TACTICAL_BATTLE":
            return None
        owner = self.__world.objects[self.__pid]
        if owner.population >= owner.max_population:
            return None
        ot = self._infantry_type(kind)
        if kind == "tank" and not self.intel.has_tech("TECH_MECH_MechWarfare_1"):
            return None
        xml_mod = importlib.import_module("sim.core.xml_data")
        rules_mod = importlib.import_module("sim.core.combat_rules")
        xml_root = getattr(self.__paths, "modtools_xml", None)
        cost = xml_mod.lookup_company_price(ot, pre_battle=True, default_cost=5.0, xml_root=xml_root)
        if owner.currency < cost:
            return None
        ok, _reason, _wk = rules_mod.check_and_consume_unit_pool(owner.attributes, ot, owner.faction, consume=True)
        if not ok:
            return None
        owner.currency -= cost
        px, py = self._clamp_deploy_xy(x, y)
        tid = None
        if trench_id is not None:
            tr = self.__world.objects.get(trench_id)
            if (
                tr is not None
                and tr.valid
                and tr.owner_id == self.__pid
                and tr.max_occupation > 0
                and self.__world.get_trench_occupation(tr.id, self.__pid) < tr.max_occupation
            ):
                tid = tr.id
                px, py = tr.x, tr.y
        comp = self.__world.add_company(
            obj_type=ot, owner_id=self.__pid, x=px, y=py, trench_id=tid, add_population=True
        )
        self.__world.record(
            "opponent_prebattle_deploy",
            company_id=comp.id,
            obj_type=ot,
            owner_id=self.__pid,
            cost=cost,
            x=round(px, 1),
            y=round(py, 1),
        )
        self.__host.emit_global_signal(
            "ServerObjectCreationEvent", {"ObjectID": comp.id, "Object": self.__host.ref(comp.id)}
        )
        self.__world.sync_terrain_regions([comp.id])
        self.action_log["deployed"] += 1
        if kind == "tank":
            self.action_log["tanks_deployed"] += 1
        return comp.id

    def reinforce(self, kind: str, target_x: float, target_y: float) -> int | None:
        ot = self._infantry_type(kind)
        if kind == "tank" and not self.intel.has_tech("TECH_MECH_MechWarfare_1"):
            return None
        ref = self.__create_reinf(self.__host.ref(self.__pid), ot, float(target_x), float(target_y))
        oid = self.__host.obj_id(ref)
        if oid is not None:
            self.action_log["reinforced"] += 1
        return oid

    def launch_air(self, role: str, target_x: float, target_y: float) -> int | None:
        allies = self._is_allies()
        r = role.lower()
        table = {
            "balloon_bust": (
                "COMPANY_AIRCRAFT_FRENCH_BALLOON_BUSTING",
                "COMPANY_AIRCRAFT_GERMAN_BALLOON_BUSTING",
            ),
            "air_sup": (
                "COMPANY_AIRCRAFT_FRENCH_AIR_SUPERIORITY",
                "COMPANY_AIRCRAFT_GERMAN_AIR_SUPERIORITY",
            ),
        }
        allied_ot, ger_ot = table.get(r, ("COMPANY_AIRCRAFT_FRENCH_RECON", "COMPANY_AIRCRAFT_GERMAN_RECON"))
        ot = allied_ot if allies else ger_ot
        ref = self.__create_reinf(self.__host.ref(self.__pid), ot, float(target_x), float(target_y))
        oid = self.__host.obj_id(ref)
        if oid is not None:
            self.action_log["air_sorties"] += 1
        return oid

    def _fire_ability(self, item_name: str, x: float, y: float, *, want_light: bool, facing: float = 0.0) -> bool:
        for bat in sorted(self.intel.my_artillery(), key=lambda b: dist(b.x, b.y, x, y)):
            if not bat.ready or (bat.is_light != want_light):
                continue
            if self.__use_ability(self.__host.ref(bat.id), item_name, float(x), float(y), float(facing)):
                return True
        return False

    def fire_suppression(self, x: float, y: float) -> bool:
        ok = self._fire_ability("UNIVERSAL_LIGHT_ARTILLERY_SUPPRESSION_BARRAGE_ABILITY_ITEM", x, y, want_light=True)
        if ok:
            self.action_log["fire_suppression"] += 1
        return ok

    def fire_heavy(self, x: float, y: float) -> bool:
        ok = self._fire_ability("UNIVERSAL_ARTILLERY_AREA_BARRAGE_ABILITY_ITEM", x, y, want_light=False)
        if ok:
            self.action_log["fire_heavy"] += 1
        return ok

    def fire_smoke(self, x: float, y: float) -> bool:
        if not self.intel.has_tech("TECH_MECH_OrdersSmokeRounds"):
            return False
        ok = self._fire_ability("UNIVERSAL_LIGHT_ARTILLERY_SMOKE_BARRAGE_ABILITY_ITEM", x, y, want_light=True)
        if ok:
            self.action_log["fire_smoke"] += 1
        return ok

    def fire_rolling(self, x: float, y: float, facing_deg: float = SOUTH_FACING_DEG) -> bool:
        if not self.intel.has_tech("TECH_MECH_OrdersRollingBarrage"):
            return False
        ok = self._fire_ability(
            "UNIVERSAL_LIGHT_ARTILLERY_ROLLING_BARRAGE_ABILITY_ITEM", x, y, want_light=True, facing=facing_deg
        )
        if ok:
            self.action_log["fire_rolling"] += 1
        return ok

    def _my_comp(self, cid: int) -> Any | None:
        o = self.__world.objects.get(cid)
        if o is None or not o.valid or o.owner_id != self.__pid or o.classification != "Company":
            return None
        return o

    def _set_pos_order(self, cid: int, kind: str, x: float, y: float, *, column: bool = False) -> bool:
        o = self._my_comp(cid)
        if o is None or "InMeleeCombat" in o.states:
            return False
        (xmin, ymin), (xmax, ymax) = self.__bmap.bounds_xy
        o.formation = "Column" if column else "Skirmish"
        order_cls = attack_ab.load_sim_runtime().company_order_cls
        o.order = order_cls(
            kind=kind,
            target_x=clamp(float(x), xmin + ORDER_MARGIN_U, xmax - ORDER_MARGIN_U),
            target_y=clamp(float(y), ymin + ORDER_MARGIN_U, ymax - ORDER_MARGIN_U),
        )
        return True

    def order_move(self, cid: int, x: float, y: float, column: bool = False) -> bool:
        return self._set_pos_order(cid, "move", x, y, column=column)

    def order_attack_pos(self, cid: int, x: float, y: float) -> bool:
        return self._set_pos_order(cid, "attack", x, y, column=False)

    def order_attack_obj(self, cid: int, target_id: int) -> bool:
        o = self._my_comp(cid)
        t = self.__world.objects.get(target_id)
        if o is None or t is None or not t.valid or "InMeleeCombat" in o.states:
            return False
        if t.classification == "Company" and (
            self.intel.enemy_concealed_in_brush(t) or not self.intel.can_see(t.x, t.y)
        ):
            return False
        o.formation = "Skirmish"
        order_cls = attack_ab.load_sim_runtime().company_order_cls
        o.order = order_cls(kind="attack", target_id=t.id, target_x=t.x, target_y=t.y)
        return True

    def order_garrison(self, cid: int, trench_id: int) -> bool:
        o = self._my_comp(cid)
        tr = self.__world.objects.get(trench_id)
        if o is None or tr is None or not tr.valid or "InMeleeCombat" in o.states:
            return False
        if o.occupied_trench_id == trench_id:
            o.order = None
            return True
        o.formation = "Skirmish"
        order_cls = attack_ab.load_sim_runtime().company_order_cls
        o.order = order_cls(kind="garrison", target_id=tr.id, target_x=tr.x, target_y=tr.y)
        return True


def nearest_work(works: list[WorkView], x: float, y: float) -> WorkView | None:
    return min(works, key=lambda w: dist(w.x, w.y, x, y)) if works else None


def nearest_enemy_mg(api: OpponentAPI, x: float, y: float, radius: float = 4800.0) -> WorkView | None:
    mgs = [w for w in api.intel.revealed_works() if (w.is_mg or w.is_mortar) and dist(w.x, w.y, x, y) <= radius]
    return nearest_work(mgs, x, y)


def nearest_enemy_wire(api: OpponentAPI, x: float, y: float, radius: float = 3400.0) -> WorkView | None:
    wires = [w for w in api.intel.revealed_works() if w.is_wire and dist(w.x, w.y, x, y) <= radius]
    return nearest_work(wires, x, y)


def visible_enemy_balloon(api: OpponentAPI) -> UnitView | None:
    for e in api.intel.visible_enemies():
        if e.is_balloon:
            return e
    for _age, e in api.intel.remembered_enemies(max_age_s=60.0):
        if e.is_balloon:
            return e
    return None


def _friendly_too_close(api: OpponentAPI, x: float, y: float, min_dist: float) -> bool:
    return any(not c.is_tank and dist(c.x, c.y, x, y) < min_dist for c in api.intel.my_companies())


def _safe_fire(api: OpponentAPI, x: float, y: float, fallback_cp: WorkView | None, *, heavy: bool) -> bool:
    min_d = HEAVY_SAFE_DIST_U if heavy else SUP_SAFE_DIST_U
    mg_d = HEAVY_MG_SAFE_DIST_U if heavy else SUP_MG_SAFE_DIST_U
    fire = api.fire_heavy if heavy else api.fire_suppression
    if not _friendly_too_close(api, x, y, min_d):
        return fire(x, y)
    if fallback_cp is None:
        return False
    mg_rad = 4800.0 if heavy else 4400.0
    mg = nearest_enemy_mg(api, fallback_cp.x, fallback_cp.y, mg_rad)
    if mg and not _friendly_too_close(api, mg.x, mg.y, mg_d):
        return fire(mg.x, mg.y)
    y_off = REAR_TRENCH_OFFSET_HEAVY if heavy else REAR_TRENCH_OFFSET_SUP
    rad = REAR_TRENCH_RADIUS_HEAVY if heavy else REAR_TRENCH_RADIUS_SUP
    rear_trs = sorted(
        [
            w
            for w in api.intel.revealed_works()
            if w.is_firing_trench
            and w.my_occupants == 0
            and w.y < y - y_off
            and dist(w.x, w.y, fallback_cp.x, fallback_cp.y) <= rad
            and not _friendly_too_close(api, w.x, w.y, min_d)
        ],
        key=lambda w: dist(w.x, w.y, x, y),
    )
    return fire(rear_trs[0].x, rear_trs[0].y) if rear_trs else False


def safe_fire_suppression(api: OpponentAPI, x: float, y: float, fallback_cp: WorkView | None = None) -> bool:
    return _safe_fire(api, x, y, fallback_cp, heavy=False)


def safe_fire_heavy(api: OpponentAPI, x: float, y: float, fallback_cp: WorkView | None = None) -> bool:
    return _safe_fire(api, x, y, fallback_cp, heavy=True)


def fire_priority_support(
    api: OpponentAPI, target_cp: WorkView, aim_xy: tuple[float, float], *, mg_radius: float = 4200.0
) -> bool:
    """Fire priority support on nearby enemy MG or fallback to the assault aim point."""
    mg = nearest_enemy_mg(api, target_cp.x, target_cp.y, mg_radius)
    if mg and (safe_fire_heavy(api, mg.x, mg.y, target_cp) or safe_fire_suppression(api, mg.x, mg.y, target_cp)):
        return True
    tx, ty = aim_xy
    return safe_fire_suppression(api, tx, ty, target_cp) or safe_fire_heavy(api, tx, ty, target_cp)


def pick_assault_target_work(api: OpponentAPI, cp: WorkView) -> tuple[float, float, int | None]:
    trs = [
        w
        for w in api.intel.revealed_works()
        if w.is_firing_trench and w.my_occupants == 0 and dist(w.x, w.y, cp.x, cp.y) <= ASSAULT_WORK_RADIUS_U
    ]
    if not trs:
        return cp.x, cp.y, None
    front = max(trs, key=lambda w: w.y)
    vis = api.intel.visible_enemies()
    has_vis = any(dist(e.x, e.y, front.x, front.y) <= ASSAULT_VIS_RADIUS_U for e in vis if not e.is_balloon)
    my_near = sum(1 for c in api.intel.my_companies() if dist(c.x, c.y, front.x, front.y) <= ASSAULT_MY_NEAR_U)
    if not has_vis and my_near >= MIN_TWO_CO:
        return cp.x, cp.y, None
    return front.x, front.y, front.id


def garrison_near_flag(api: OpponentAPI, comps: list[UnitView], cp: WorkView, claimed_slots: dict[int, int]) -> None:
    """Place flag-holding companies into nearby trenches using full 2-company capacity."""
    avail_trs = sorted(
        [
            w
            for w in api.intel.revealed_works() + api.intel.my_trenches()
            if (w.is_firing_trench or w.is_bunker)
            and w.max_occupation > 0
            and dist(w.x, w.y, cp.x, cp.y) <= GARRISON_FLAG_RADIUS_U
        ],
        key=lambda w: dist(w.x, w.y, cp.x, cp.y),
    )
    for idx, c in enumerate(comps):
        if c.in_melee or c.is_tank:
            continue
        if c.trench_id is not None:
            tr = api.intel.work_by_id(c.trench_id)
            if tr is not None and dist(tr.x, tr.y, cp.x, cp.y) <= GARRISON_FLAG_RADIUS_U:
                continue
        picked = next(
            (tr for tr in avail_trs if tr.my_occupants + claimed_slots.get(tr.id, 0) < tr.max_occupation), None
        )
        if picked is not None:
            claimed_slots[picked.id] = claimed_slots.get(picked.id, 0) + 1
            api.order_garrison(c.id, picked.id)
        else:
            api.order_move(c.id, cp.x + (idx - 0.5) * 450.0, cp.y)


def split_flag_holders(
    api: OpponentAPI, cos: list[UnitView], owned_cps: list[WorkView], *, per_flag: int = 2
) -> list[UnitView]:
    """Assign up to `per_flag` nearest companies to hold each owned CP and return remaining pushers."""
    hold_ids: set[int] = set()
    claimed: dict[int, int] = {}
    for oc in owned_cps:
        holders = sorted([c for c in cos if c.id not in hold_ids], key=lambda c: dist(c.x, c.y, oc.x, oc.y))[:per_flag]
        hold_ids.update(h.id for h in holders)
        garrison_near_flag(api, holders, oc, claimed)
    return [c for c in cos if c.id not in hold_ids]


def spread_assault(api: OpponentAPI, comps: list[UnitView], tx: float, ty: float, spread_x: float = 540.0) -> None:
    (xmin, _), (xmax, _) = api.intel.map_bounds()
    for idx, c in enumerate(comps):
        if c.in_melee:
            continue
        lane = (idx % SPREAD_LANES) - 1
        ox = clamp(tx + lane * spread_x, xmin + SPREAD_EDGE_MARGIN_U, xmax - SPREAD_EDGE_MARGIN_U)
        oy = ty + (idx // SPREAD_LANES % 2) * SPREAD_ROW_STEP_U
        api.order_attack_pos(c.id, ox, oy)


def reinforce_if_needed(
    api: OpponentAPI, target_x: float, target_y: float, desired_pop: int = 20, min_supply: float = 110.0
) -> None:
    if api.intel.population() >= min(desired_pop, api.intel.max_population()) or api.intel.supply() < min_supply:
        return
    kind = "storm" if api.intel.tech_tier() == "late" and api.intel.supply() > REINF_STORM_SUPPLY else "regular"
    if api.reinforce(kind, target_x, target_y) is None and kind != "regular":
        api.reinforce("regular", target_x, target_y)


def pick_wood_near(
    api: OpponentAPI, x: float, y: float, *, y_bounds: tuple[float, float], max_dist: float = 5500.0
) -> WoodView | None:
    y_min, y_max = y_bounds
    cands = [w for w in api.intel.woods() if y_min <= w.y <= y_max and dist(w.x, w.y, x, y) <= max_dist]
    return min(cands, key=lambda w: (0 if w.blocking else 1, dist(w.x, w.y, x, y))) if cands else None


def ordered_enemy_cps(api: OpponentAPI, wing: int) -> list[WorkView]:
    cps = api.intel.enemy_side_cps()
    return cps if wing < 0 else list(reversed(cps))


def select_attacker_target(
    api: OpponentAPI, ordered_cps: list[WorkView], primary_idx: int = 0
) -> tuple[WorkView, bool, WorkView, float, float, int | None]:
    """Return `(primary_cp, primary_owned, active_target_cp, aim_x, aim_y, aim_trench_id)`."""
    primary = ordered_cps[primary_idx]
    prim_owned = primary.capture_team == api.intel.team_id()
    other = [c for c in ordered_cps if c.id != primary.id and c.capture_team != api.intel.team_id()]
    ehq = api.intel.enemy_hq()
    target_cp = primary if not prim_owned else (other[0] if other else ehq)
    tx, ty, tid = pick_assault_target_work(api, target_cp) if target_cp.is_cp else (ehq.x, ehq.y, None)
    return primary, prim_owned, target_cp, tx, ty, tid


def deploy_in_trenches_two_per(
    api: OpponentAPI,
    trench_ids: list[int],
    total: int,
    *,
    fallback_xy: tuple[float, float],
    kind_fn: Any = None,
) -> list[int]:
    """Deploy `total` companies filling 1 per trench first, then 2nd company per trench."""
    ids: list[int] = []
    valid_trs = [tid for tid in trench_ids if tid is not None]
    slots: list[int | None] = [*valid_trs, *valid_trs]
    for i in range(total):
        kind = kind_fn(i) if callable(kind_fn) else "regular"
        tid = slots[i] if i < len(slots) else None
        w = api.intel.work_by_id(tid) if tid is not None else None
        px = w.x if w else fallback_xy[0] + (i % 4 - 1.5) * 520.0
        py = w.y if w else fallback_xy[1] + (i // 4) * 450.0
        cid = api.deploy_company(kind, px, py, trench_id=tid)
        if cid is None and kind != "regular":
            cid = api.deploy_company("regular", px, py, trench_id=tid)
        if cid is not None:
            ids.append(cid)
    return ids


def deploy_standard_corps(
    api: OpponentAPI,
    trench_ids: list[int],
    total: int,
    *,
    fallback_xy: tuple[float, float],
    spec: tuple[int, int, int] = (4, 5, 0),
) -> list[int]:
    """Deploy infantry corps `(storm_n, elite_n, tank_n)` into `trench_ids` with fair Supply."""
    storm_n, elite_n, tank_n = spec

    def _kind(i: int) -> str:
        if i < storm_n and api.intel.tech_tier() == "late":
            return "storm"
        if i < elite_n and api.intel.tech_tier() != "early":
            return "elite"
        return "regular"

    ids = deploy_in_trenches_two_per(api, trench_ids, total, fallback_xy=fallback_xy, kind_fn=_kind)
    if tank_n > 0 and api.intel.has_tech("TECH_MECH_MechWarfare_1"):
        for i in range(tank_n):
            tid = api.deploy_company("tank", fallback_xy[0] + (i - 0.5) * 700.0, fallback_xy[1] + 200.0)
            if tid is not None:
                ids.append(tid)
    return ids


def defender_shell_open_and_retake(
    api: OpponentAPI,
    vis: list[UnitView],
    cos: list[UnitView],
    dcps: list[WorkView],
    *,
    timing: tuple[float, float, float],
) -> float:
    """Shell clustered open-ground enemies and launch counter-attacks on any lost flag."""
    t, last_arty_t, arty_cd = timing
    open_en = [e for e in vis if e.trench_id is None and e.y < OPEN_ENEMY_MAX_Y]
    if open_en and t - last_arty_t >= arty_cd:
        best = max(open_en, key=lambda e: sum(1 for o in open_en if dist(e.x, e.y, o.x, o.y) <= CLUSTER_RADIUS_U))
        if safe_fire_suppression(api, best.x, best.y) or safe_fire_heavy(api, best.x, best.y):
            last_arty_t = t
    lost = [c for c in dcps if c.capture_team != api.intel.team_id()]
    if lost:
        lcp = lost[0]
        avail = sorted(
            [c for c in cos if not c.in_melee and c.hp_frac > RETAKE_MIN_HP],
            key=lambda c: dist(c.x, c.y, lcp.x, lcp.y),
        )
        for c in avail[:3]:
            api.order_attack_pos(c.id, lcp.x, lcp.y)
    return last_arty_t


class BaseOpponent(ABC):
    """Plain interface for every scripted practice opponent."""

    name: str
    display_name: str
    role: Role
    source: str
    red_team_ids: tuple[int, ...] = ()

    @abstractmethod
    def prebattle(self, api: OpponentAPI, rng: random.Random) -> None:
        """Dig trenches/accessories and deploy opening companies using fair Supply."""

    @abstractmethod
    def step(self, api: OpponentAPI, t: float) -> None:
        """Issue tactical orders at battle elapsed time `t` seconds."""

    @abstractmethod
    def behavior_proof(self, stats: dict[str, Any]) -> tuple[bool, str]:
        """Prove from battle telemetry that this script executed its signature behaviour."""
