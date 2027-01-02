"""Standing sparse-trench and Sedan D0 (P313d) simulator scenarios.

Reproduces the Sedan D0 north defence geometry (`maps/sedan/sedan-d0.json`, North German
defender with 12,000 Supply and 20 companies vs 2 South Allied companies marching onto Y)
in three explicitly separated modes:
  1. `template_purchase`: exact 2-trench north template `[(-7180, 3620), (7220, 3620)]`
     facing 269.98 deg supplied ONLY as purchase candidates (never pre-spawned).
  2. `zero_spawn`: empty template (`[]`), zero forward trenches (HQ only) to exercise
     no-template / sparse-trench defence and non-trench ground combat.
  3. `preexisting_two_trenches`: exact 2 forward trenches already constructed before start.

Supports both `early` and `middle` tech profiles (matching P313d's actual Middle research
mask as well as the Early-war preset) and stock Lua AI (`TGWAI.lua`) as control.
"""

from __future__ import annotations

import math
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from . import attack_ab, earthworks, real_maps, replay, sim_truth, stock_ai, tech_levels, weapons

SEDAN_MAP_ID = "sedan-d0"
P313D_DEFENDER_SUPPLY = 12000.0
P313D_ATTACKER_SUPPLY = 6000.0
P313D_DEFENDER_COMPANIES = 20
P313D_ATTACKER_COMPANIES = 2
P313D_NORTH_FACING_DEG = 269.97802734375
P313D_NORTH_TRENCH_XY: tuple[tuple[float, float], ...] = ((-7180.0, 3620.0), (7220.0, 3620.0))
P313D_TECH_LEVELS: tuple[str, ...] = ("early", "middle")
VALID_MODES: tuple[str, ...] = ("template_purchase", "zero_spawn", "preexisting_two_trenches")
VALID_DEFENDERS: tuple[str, ...] = ("passive_hq", "active_y", "stock", "v2_old", "v2_new")
FIRING_TRENCH_PREFIXES: tuple[str, ...] = ("FIRING_TRENCH", "TRENCH_TRIANGLE_TEST")

ATK_START_OFFSET_Y = -10680.0
ATK_SPACING_X = 240.0
DEF_HQ_ROW_LEN = 5
DEF_HQ_STEP_X = 260.0
DEF_HQ_STEP_Y = 220.0
FLAG_NEAR_RADIUS_U = 2400.0
FORWARD_TRENCH_MAX_Y = 8500.0
DEFAULT_DURATION_S = 220.0
STEP_DT_S = 0.5
PREBATTLE_SETTLE_S = 7.0
GARRISON_COUNT_Y = 4
DEFAULT_STRUCTURE_PRICE = 2.0


@dataclass(frozen=True)
class P313dConfig:
    """Configuration for one Sedan D0 sparse-trench standing run."""

    mode: str = "template_purchase"
    tech_level: str = "middle"
    defender: str = "passive_hq"
    duration_s: float = DEFAULT_DURATION_S
    seed: int = 19160501
    maps_dir: Path = real_maps.MAPS_DIR


def north_template_rows() -> list[dict[str, Any]]:
    """Return fresh copies of Sedan D0's exact two-trench north template candidates."""
    return [earthworks.site("FIRING_TRENCH_BASIC_00", x, y, P313D_NORTH_FACING_DEG) for x, y in P313D_NORTH_TRENCH_XY]


def _validate_config(cfg: P313dConfig) -> None:
    if cfg.mode not in VALID_MODES:
        msg = f"Unknown P313d mode {cfg.mode!r}; expected one of {VALID_MODES}"
        raise ValueError(msg)
    if cfg.tech_level not in P313D_TECH_LEVELS:
        msg = f"Unknown P313d tech_level {cfg.tech_level!r}; expected one of {P313D_TECH_LEVELS}"
        raise ValueError(msg)
    if cfg.defender not in VALID_DEFENDERS:
        msg = f"Unknown P313d defender {cfg.defender!r}; expected one of {VALID_DEFENDERS}"
        raise ValueError(msg)


def _forward_trenches(world: Any, owner_id: int) -> list[Any]:
    return [
        o
        for o in world.objects.values()
        if o.valid
        and o.owner_id == owner_id
        and o.classification == "Building"
        and "HQ" not in o.states
        and o.obj_type.upper().startswith(FIRING_TRENCH_PREFIXES)
        and o.y < FORWARD_TRENCH_MAX_Y
    ]


def _spawn_sedan_forces(world: Any, bmap: real_maps.BattlefieldMap, def_pl: Any, atk_pl: Any) -> dict[str, Any]:
    nhq = world.add_trench(
        name="GERMAN_COMMAND_TRNCH",
        obj_type="STRUCTURE_FACTION2_HQ_00_SPAWN_OBJECT",
        owner_id=def_pl.id,
        x=bmap.north_hq[0],
        y=bmap.north_hq[1],
        max_occupation=sim_truth.FIRING_TRENCH_MAX_OCCUPATION,
        is_hq=True,
    )
    nhq.facing = 270.0
    shq = world.add_trench(
        name="PLAYER_COMMAND_TRENCH",
        obj_type="STRUCTURE_FACTION1_HQ_00_SPAWN_OBJECT",
        owner_id=atk_pl.id,
        x=bmap.south_hq[0],
        y=bmap.south_hq[1],
        max_occupation=sim_truth.FIRING_TRENCH_MAX_OCCUPATION,
        is_hq=True,
    )
    shq.facing = 90.0

    north_cps = [
        world.add_trench(
            name=f"CP_NORTH_{lbl}",
            obj_type="CAPTURE_POINT_GERMAN_01",
            owner_id=def_pl.id,
            x=fx,
            y=fy,
            max_occupation=0,
            is_capture_point=True,
        )
        for lbl, fx, fy in bmap.north_flags
    ]
    south_cps = [
        world.add_trench(
            name=f"CP_SOUTH_{lbl}",
            obj_type="CAPTURE_POINT_ALLIED_01",
            owner_id=atk_pl.id,
            x=fx,
            y=fy,
            max_occupation=0,
            is_capture_point=True,
        )
        for lbl, fx, fy in bmap.south_flags
    ]
    y_flag = north_cps[1]

    def_cos = []
    for idx in range(P313D_DEFENDER_COMPANIES):
        col = idx % DEF_HQ_ROW_LEN - 2
        row = idx // DEF_HQ_ROW_LEN
        comp = world.add_company(
            obj_type="COMPANY_INFANTRY_GERMAN",
            owner_id=def_pl.id,
            x=bmap.north_hq[0] + col * DEF_HQ_STEP_X,
            y=bmap.north_hq[1] - (row + 1) * DEF_HQ_STEP_Y,
        )
        def_cos.append(comp)

    atk_cos = []
    for idx in range(P313D_ATTACKER_COMPANIES):
        comp = world.add_company(
            obj_type="COMPANY_INFANTRY_BRITISH",
            owner_id=atk_pl.id,
            x=y_flag.x + (idx - 0.5) * ATK_SPACING_X,
            y=y_flag.y + ATK_START_OFFSET_Y,
        )
        atk_cos.append(comp)

    return {
        "north_hq": nhq,
        "south_hq": shq,
        "north_cps": north_cps,
        "south_cps": south_cps,
        "def_companies": def_cos,
        "atk_companies": atk_cos,
    }


def build_p313d_world(world_mod: Any, cfg: P313dConfig | None = None) -> dict[str, Any]:
    """Build Sedan D0 P313d battlefield world in the requested trench mode and tech level."""
    cfg = cfg or P313dConfig()
    _validate_config(cfg)
    bmap = real_maps.load_battlefield_map(SEDAN_MAP_ID, maps_dir=cfg.maps_dir)
    world_cls = getattr(world_mod, "BattlefieldWorld", world_mod)
    world = world_cls(
        enable_combat=True,
        always_visible=False,
        is_campaign=False,
        is_human_attacker=True,
    )
    atk_pl = world.add_player(
        name="ALLIED_ATK", team_id=0, faction="Faction1", is_human=True, currency=P313D_ATTACKER_SUPPLY
    )
    def_pl = world.add_player(
        name="GERMAN_DEF", team_id=1, faction="Faction2", is_human=False, currency=P313D_DEFENDER_SUPPLY
    )
    world.local_ai_player_id = def_pl.id
    world.spawn_points = {
        def_pl.id: (bmap.north_hq[0], min(bmap.bounds_xy[1][1] - 300.0, bmap.north_hq[1] + 500.0)),
        atk_pl.id: (bmap.south_hq[0], max(bmap.bounds_xy[0][1] + 300.0, bmap.south_hq[1] - 500.0)),
    }
    atk_prof, def_prof = tech_levels.resolve_pair(cfg.tech_level)
    tech_levels.apply_side_techs(atk_pl, atk_prof)
    tech_levels.apply_side_techs(def_pl, def_prof)

    forces = _spawn_sedan_forces(world, bmap, def_pl, atk_pl)
    template: list[dict[str, Any]] = []
    if cfg.mode == "template_purchase":
        template = north_template_rows()
    elif cfg.mode == "preexisting_two_trenches":
        for idx, (tx, ty) in enumerate(P313D_NORTH_TRENCH_XY):
            tr = world.add_trench(
                name=f"NORTH_FLAG_TRENCH_{idx}",
                obj_type="FIRING_TRENCH_BASIC_00",
                owner_id=def_pl.id,
                x=tx,
                y=ty,
                max_occupation=sim_truth.FIRING_TRENCH_MAX_OCCUPATION,
            )
            earthworks.configure_structure(tr, "FIRING_TRENCH_BASIC_00", P313D_NORTH_FACING_DEG)

    earthworks.apply_trench_capacities(world)
    real_maps.install_terrain_physics(world, bmap)
    weapons.install_weapons(world, los_fn=bmap.has_los)
    sim_truth.install_world_truth(world)

    return {
        "world": world,
        "bmap": bmap,
        "atk_player": atk_pl,
        "def_player": def_pl,
        "template": template,
        **forces,
    }


def _issue_attacker_push(company_order_cls: Any, atk_companies: list[Any], y_flag: Any) -> None:
    for comp in atk_companies:
        if comp.valid:
            comp.order = company_order_cls(kind="attack_move", target_x=y_flag.x, target_y=y_flag.y)


def _issue_active_y_defence(
    world: Any, company_order_cls: Any, def_pl: Any, def_companies: list[Any], y_flag: Any
) -> None:
    fwd = _forward_trenches(world, def_pl.id)
    y_trench = min(fwd, key=lambda t: math.hypot(t.x - y_flag.x, t.y - y_flag.y), default=None)
    for idx, comp in enumerate(def_companies[:GARRISON_COUNT_Y]):
        if not comp.valid:
            continue
        if y_trench is not None and idx < y_trench.max_occupation:
            comp.order = company_order_cls(
                kind="garrison", target_id=y_trench.id, target_x=y_trench.x, target_y=y_trench.y
            )
        else:
            comp.order = company_order_cls(
                kind="attack_move",
                target_x=y_flag.x + (idx - 1.5) * 180.0,
                target_y=y_flag.y - 300.0,
            )


class _DirectPurchaseHost:
    """Lightweight non-Lua purchase host routing `stock_python` template digs through `earthworks.purchase`."""

    def __init__(self, world: Any) -> None:
        self.world = world
        self._seq = 0

    def get_user_global(self, _name: str) -> Any:
        return None

    def ref(self, oid: int) -> int:
        return oid

    def _build_pgserver_lib(self) -> dict[str, Any]:
        def request_create(owner_id: int, obj_type: str, x: float, y: float, facing: float, *_rest: Any) -> Any:
            player = self.world.objects.get(owner_id)
            xml_price = sim_truth.xml_structure_price(str(obj_type))
            cost = float(DEFAULT_STRUCTURE_PRICE if xml_price is None else xml_price)
            if player is None or player.currency < cost:
                return None, "INSUFFICIENT_CURRENCY"
            player.currency -= cost
            self._seq += 1
            tr = self.world.add_trench(
                name=f"DIRECT_TRENCH_{self._seq}",
                obj_type=str(obj_type),
                owner_id=owner_id,
                x=float(x),
                y=float(y),
                max_occupation=sim_truth.FIRING_TRENCH_MAX_OCCUPATION,
            )
            tr.facing = float(facing)
            return tr.id, None

        return {"Request_Create_Structure": request_create}


def _boot_ai_defender(rt: Any, ctx: dict[str, Any], cfg: P313dConfig, paths: Any) -> tuple[Any | None, str]:
    world = ctx["world"]
    def_pl = ctx["def_player"]
    if cfg.defender in ("passive_hq", "active_y"):
        return None, cfg.defender
    strategy_router = getattr(getattr(rt, "runner_mod", None), "STRATEGY_ROUTER", None)
    use_lua_stock = bool(
        cfg.defender == "stock" and strategy_router is not None and getattr(paths, "modtools_lua", None) is not None
    )
    if cfg.defender == "stock" and not use_lua_stock:
        stock_ai.install_stock_ai(world, def_pl, role="defend", seed=cfg.seed)
        return None, "stock_python"
    commander_cls = replay.make_commander_host_class(rt)
    kwargs: dict[str, Any] = {"paths": paths, "seed": cfg.seed, "extra_user_paths": [paths.v2_lua]}
    if use_lua_stock:
        kwargs["virtual_user_modules"] = {"V2_ActiveStrategy": {"id": "stock", "params": {}}}
    host = commander_cls(world, **kwargs)
    world.set_external_creation_hook(
        lambda oid: host.emit_global_signal("ServerObjectCreationEvent", {"ObjectID": oid, "Object": host.ref(oid)})
    )
    sim_truth.wrap_host_truth(host)
    if use_lua_stock:
        host.boot_commander(strategy_router, ai_player_id=def_pl.id)
        return host, "stock_lua"
    entry = (
        paths.v2_lua / "AI/Commander/V2_BattleCmd_Entry.lua"
        if cfg.defender == "v2_new"
        else paths.v2_lua / "AI/V2_BestAI_Tactical.lua"
    )
    host.boot_commander(entry, ai_player_id=def_pl.id)
    return host, cfg.defender


def _is_ground_company(obj: Any, owner_id: int) -> bool:
    return (
        obj.owner_id == owner_id
        and obj.classification == "Company"
        and not (getattr(obj, "is_artillery", False) or getattr(obj, "is_aircraft", False))
    )


def run_p313d_scenario(
    cfg: P313dConfig | None = None,
    *,
    runtime: Any | None = None,
    paths: Any | None = None,
) -> dict[str, Any]:
    """Run one Sedan D0 P313d scenario and return structured purchase/defence telemetry."""
    cfg = cfg or P313dConfig()
    rt = runtime if runtime is not None else attack_ab.load_sim_runtime()
    sim_paths = paths if paths is not None else attack_ab.configure_sim_paths(rt.paths_cls, attack_ab.REPO_LUA, None)
    ctx = build_p313d_world(rt.world_cls, cfg)
    world = ctx["world"]
    def_pl = ctx["def_player"]
    atk_pl = ctx["atk_player"]
    y_flag = ctx["north_cps"][1]
    x_flag = ctx["north_cps"][0]

    host, boot_kind = _boot_ai_defender(rt, ctx, cfg, sim_paths)
    if host is not None:
        host.advance_to(2.0, physics_dt=STEP_DT_S)
        if cfg.mode in ("template_purchase", "zero_spawn"):
            earthworks.purchase(host, def_pl, ctx["north_hq"], cfg.seed, ctx["template"])
        host.advance_to(PREBATTLE_SETTLE_S, physics_dt=STEP_DT_S)
        host.start_battle_phase()
    else:
        if cfg.mode in ("template_purchase", "zero_spawn") and boot_kind == "stock_python":
            earthworks.purchase(_DirectPurchaseHost(world), def_pl, ctx["north_hq"], cfg.seed, ctx["template"])
        world.begin_battle_phase()

    _issue_attacker_push(rt.company_order_cls, ctx["atk_companies"], y_flag)
    if cfg.defender == "active_y":
        _issue_active_y_defence(world, rt.company_order_cls, def_pl, ctx["def_companies"], y_flag)

    end_t = world.now + cfg.duration_s
    while world.now < end_t - 1e-9:
        nxt = min(end_t, world.now + STEP_DT_S)
        if host is not None:
            host.advance_to(nxt, physics_dt=STEP_DT_S)
        else:
            world.advance_physics(nxt - world.now, dt=STEP_DT_S)

    fwd = _forward_trenches(world, def_pl.id)
    def_alive = [o for o in world.objects.values() if o.valid and _is_ground_company(o, def_pl.id)]
    def_dead = sum(1 for o in world.objects.values() if not o.valid and _is_ground_company(o, def_pl.id))
    atk_dead = sum(1 for o in world.objects.values() if not o.valid and _is_ground_company(o, atk_pl.id))
    return {
        "map_id": SEDAN_MAP_ID,
        "mode": cfg.mode,
        "tech_level": cfg.tech_level,
        "defender": cfg.defender,
        "boot_kind": boot_kind,
        "forward_trenches_spawned": len(fwd),
        "forward_trench_coords": sorted((round(t.x, 1), round(t.y, 1)) for t in fwd),
        "x_flag_held": x_flag.capture_owning_team == def_pl.team_id,
        "y_flag_held": y_flag.capture_owning_team == def_pl.team_id,
        "defender_losses": def_dead,
        "attacker_losses": atk_dead,
        "defender_near_y_end": sum(
            1 for c in def_alive if math.hypot(c.x - y_flag.x, c.y - y_flag.y) <= FLAG_NEAR_RADIUS_U
        ),
        "defender_in_trench_end": sum(1 for c in def_alive if c.occupied_trench_id is not None),
        "lua_errors": list(world.lua_errors),
    }
