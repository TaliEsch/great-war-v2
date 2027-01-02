"""Record an isolated tactical simulation, never a benchmark arm or game session."""

from __future__ import annotations

import json
from dataclasses import replace
from pathlib import Path

if __package__:
    from . import (
        deployment,
        earthworks,
        exam_hooks,
        inherited_networks,
        real_maps,
        sim_truth,
        stock_ai,
        tech_levels,
        weapons,
    )
else:
    import deployment
    import earthworks
    import exam_hooks
    import inherited_networks
    import real_maps
    import sim_truth
    import stock_ai
    import tech_levels
    import weapons

NEUTRAL = 2

LOCAL = {"timers", "global_signals", "object_signals", "local_ai_player_id", "is_human_attacker"}
SIGNALS = {
    "on_object_killed",
    "on_health_changed",
    "on_capture_event",
    "on_state_changed",
    "on_combat_changed",
    "on_terrain_region_changed",
}
HOOKS = SIGNALS | {"has_terrain_region_listener", "invoke_ability_pos"}


def defender_view(world, player_id):
    """Keep host-local callbacks, signals and time apart; share objects and physics."""

    class View(type(world)):
        def __init__(self):
            self.__dict__.update(
                real=world,
                hooks={},
                timers=type(world.timers)(),
                global_signals={},
                object_signals={},
                local_ai_player_id=player_id,
                is_human_attacker=True,
            )
            self.timers.now = world.now

        def __getattr__(self, name):
            return getattr(world, name)

        def __setattr__(self, name, value):
            if name in LOCAL:
                self.__dict__[name] = value
            elif name in HOOKS:
                self.hooks[name] = value
            else:
                setattr(world, name, value)

    return View()


def join_hosts(world, view, defender_id):
    first = {key: getattr(world, key) for key in HOOKS}
    second = view.hooks

    def broadcast(key):
        def notify(*args):
            for hooks in (first, second):
                if hooks.get(key):
                    hooks[key](*args)

        return notify

    def invoke(source, *args):
        hooks = second if world.objects[source].owner_id == defender_id else first
        return hooks["invoke_ability_pos"](source, *args)

    for key in SIGNALS:
        setattr(world, key, broadcast(key))
    world.has_terrain_region_listener = lambda: any(h["has_terrain_region_listener"]() for h in (first, second))
    world.invoke_ability_pos = invoke


def reverse_assets(h):
    return replace(
        h,
        ai_player=h.human_player,
        human_player=h.ai_player,
        ai_hq=h.enemy_hq,
        enemy_hq=h.ai_hq,
        ai_cps=h.enemy_cps,
        enemy_cps=h.ai_cps,
        ai_heavy_arty=h.human_arty[1:],
        ai_light_arty=h.human_arty[:1],
        enemy_wires=[],
        enemy_turrets=[],
        ai_balloon=h.enemy_balloon,
        enemy_balloon=h.ai_balloon,
    )


# Observe returned values, not a second invocation with possibly changed inputs.
# Lua varargs preserve nil holes, multiple results and the original table identities.
OBSERVE = """function(fn, observe)
    local function forward(...)
        observe((...))
        return ...
    end
    return function(...) return forward(fn(...)) end
end"""


def observe_decisions(host, name, module):
    if name == "V2.Mechanics.enemy_commander":
        method, fields = "decide_defense", ("action", "reason", "pressure", "willingness", "fire_arty", "stop_feeding")
    elif name == "V2.Mechanics.enemy_commander_attack":
        method, fields = (
            "step",
            ("last_order", "phase", "axis_id", "axis_kind", "last_target_id", "last_support", "call_off_reason"),
        )
    elif name == "AI.Commander.V2_BattleCmd_Defence":
        method, fields = ("step_defence", ("action", "reason", "issued", "clock_hold"))
    elif name == "AI.Commander.V2_BattleCmd_Attack":
        method, fields = ("step_attack", ("action", "reason", "phase", "axis_id", "issued"))
    else:
        return

    def capture(result):
        if result is None:
            return
        decision = {k: result[k] for k in fields if k in result and isinstance(result[k], (str, int, float, bool))}
        if "last_order" in decision:
            decision["action"] = decision.pop("last_order")
        if "action" in decision:
            host.decision = decision

    module[method] = host.lua.eval(OBSERVE)(module[method], capture)


classify_object = earthworks.classify_object


def snapshot(world, players, hosts, elapsed, objects):
    rows = []
    for obj in world.objects.values():
        if not obj.valid or obj.classification == "Player":
            continue
        kind = classify_object(obj)
        if kind == "entrance":
            continue
        if obj.id not in objects:
            objects[obj.id] = [kind, obj.obj_type, obj.name]
        order = obj.order
        side = next((i for i, p in enumerate(players) if p.id == obj.owner_id), 2)
        if objects[obj.id][0] == "flag":
            side = next((i for i, p in enumerate(players) if p.team_id == obj.capture_owning_team), 2)
        visible = 3
        if side < NEUTRAL and obj.classification == "Company":
            # Visibility probes normally append diagnostics. Don't put our own queries in the trace.
            start = len(world.trace)
            if not world.can_see_position(players[1 - side].id, obj.x, obj.y):
                visible = 1 << side
            del world.trace[start:]
        rows.append(
            [
                obj.id,
                round(obj.x),
                round(obj.y),
                side,
                obj.occupied_trench_id,
                round(100 * obj.health / max(1, obj.max_health)),
                visible,
                [order.kind, order.target_id, order.target_x, order.target_y] if order else None,
            ]
        )
    return dict(
        t=round(elapsed, 2),
        units=rows,
        supply=[round(p.currency) for p in players],
        smoke=[[z["x"], z["y"], z["radius"]] for z in world._smoke_zones if z["expires_at"] > world.now],
        decisions=[host.decision or {} for host in hosts],
    )


def _empty_order_counts():
    return {
        0: {"attack": 0, "move": 0, "garrison": 0, "retreat": 0},
        1: {"attack": 0, "move": 0, "garrison": 0, "retreat": 0},
    }


def _accumulate_order_counts(world, players, counts):
    for obj in world.objects.values():
        if not obj.valid or obj.classification == "Player":
            continue
        if classify_object(obj) == "entrance":
            continue
        order = getattr(obj, "order", None)
        if order is None:
            continue
        side = next((i for i, p in enumerate(players) if p.id == obj.owner_id), NEUTRAL)
        kind = getattr(order, "kind", None)
        if side in counts and kind in counts[side]:
            counts[side][kind] += 1


def battle_summary(world, players, start, events, order_counts=None):
    """Deterministic end-of-battle state and order-kind counts for bit-identical checks."""
    live_units = [
        [
            obj.id,
            round(obj.x, 2),
            round(obj.y, 2),
            round(obj.health, 2),
            round(obj.morale, 2),
            obj.occupied_trench_id,
            obj.owner_id,
        ]
        for obj in sorted(world.objects.values(), key=lambda o: o.id)
        if obj.valid and obj.classification == "Company"
    ]
    flags = [
        [obj.id, obj.capture_owning_team]
        for obj in sorted(world.objects.values(), key=lambda o: o.id)
        if obj.valid and deployment.is_cp_object(obj)
    ]
    counts = order_counts if order_counts is not None else _empty_order_counts()
    return {
        "elapsed": round(world.now - start, 2),
        "supply": [round(p.currency, 2) for p in players],
        "flags": flags,
        "live_units": live_units,
        "event_count": len(events),
        "order_counts": counts,
    }


def _apply_tech_profiles(world, h, players, level_name):
    atk_prof, def_prof = tech_levels.resolve_pair(level_name)
    tech_levels.apply_side_techs(players[0], atk_prof)
    tech_levels.apply_side_techs(players[1], def_prof)
    if not atk_prof.has_balloon and h.ai_balloon is not None and h.ai_balloon.valid:
        world.kill_object(h.ai_balloon.id, count_as_loss=False)
    if not def_prof.has_balloon and h.enemy_balloon is not None and h.enemy_balloon.valid:
        world.kill_object(h.enemy_balloon.id, count_as_loss=False)
    return atk_prof, def_prof


def _apply_spec_techs(spec, atk_prof, def_prof, *, duel):
    if duel:
        spec = replace(spec, enemy_air_missions=False, enemy_arty_interval_s=1e9, defender_corps_strength=0.0)
    return replace(
        spec,
        ai_tank_stock=atk_prof.tanks,
        ai_stormtrooper_stock=atk_prof.stormtroopers,
        ai_air_wings=atk_prof.air_wings,
        has_ai_balloon=atk_prof.has_balloon,
        ai_siege_artillery_count=atk_prof.siege_arty,
        ai_researched_techs=atk_prof.techs,
        enemy_researched_techs=def_prof.techs,
        human_air_wings=def_prof.air_wings,
        has_late_war_tech=(atk_prof.name == "late"),
        use_razorwire=(def_prof.name == "late"),
        concrete_turrets=(def_prof.name == "late"),
        has_at_turret=(def_prof.name != "early"),
    )


def _collect_events(world, start):
    kept = {
        "object_killed",
        "cp_captured",
        "area_strike_resolved",
        "mortar_volley",
        "sniper_shot",
        "mg_fire",
        "trench_gun_fire",
        "trench_fire",
        "spawn_reinforcement",
    }
    return [[round(e.t - start, 2), e.kind, e.data] for e in world.trace if e.kind in kept]


def _collect_entrances(world, players):
    out = []
    for obj in world.objects.values():
        if not obj.valid or classify_object(obj) != "entrance":
            continue
        side = next((i for i, p in enumerate(players) if p.id == obj.owner_id), NEUTRAL)
        out.append([obj.id, round(obj.x), round(obj.y), side, str(getattr(obj, "entrance_edge", "edge"))])
    return out


def _run_prebattle_purchases(h, hosts, templates, observer):
    world = h.world
    players = (h.ai_player, h.human_player)
    hqs = (h.ai_hq, h.enemy_hq)
    inherited_sides = getattr(world, "_inherited_sides", frozenset())
    for side_idx, (host, player, hq) in enumerate(zip(hosts, players, hqs, strict=False)):
        before_ids = set(world.objects)
        before_supply = float(player.currency)
        earthworks.purchase(host, player, hq, h.seed, templates.get(player.id))
        if side_idx not in inherited_sides:
            tech_levels.upgrade_starting_works(world, player)
        if observer is not None:
            observer.record_prebattle_purchase(world, side_idx, before_ids, before_supply)
    for side_idx, player in enumerate(players[len(hosts) :], start=len(hosts)):
        if side_idx not in inherited_sides:
            tech_levels.upgrade_starting_works(world, player)


def _step_battle_loop(h, hosts, args, observer, fixture):
    world = h.world
    players = [h.ai_player, h.human_player]
    record_frames = bool(getattr(args, "record", None))
    start = world.now
    objects = {}
    frames = []
    order_counts = _empty_order_counts()
    scheduled = list(fixture.scheduled_events) if fixture is not None else []
    fired: set[int] = set()
    advance = make_clock(hosts)
    while True:
        elapsed = world.now - start
        if scheduled:
            exam_hooks.run_scheduled_events(scheduled, fired, elapsed, world, h)
        if observer is not None:
            observer.sample(world, hosts, elapsed)
        _accumulate_order_counts(world, players, order_counts)
        if record_frames:
            frames.append(snapshot(world, players, hosts, elapsed, objects))
        if world.now >= start + args.duration - 1e-9:
            break
        advance(min(start + args.duration, world.now + 1))
    return start, objects, frames, order_counts


def _prepare_world(args, opts, rt, make_suite, configure_paths):
    level_name = getattr(args, "tech_level", None) or args.era_list[0]
    atk_prof, def_prof = tech_levels.resolve_pair(level_name)
    base_era = "mid" if atk_prof.name == "middle" else atk_prof.name
    spec = make_suite(base_era, args.battle_index + 1, args.record_seed, args.duration, runtime=rt)[-1]
    duel = args.defender == "ai"
    spec = _apply_spec_techs(spec, atk_prof, def_prof, duel=duel)
    paths = configure_paths(rt.paths_cls, opts.v2_lua_dir, opts.stock_root)
    h = rt.scen_mod.build_attack_world(
        spec, difficulty=2, apply_stock_difficulty_cheats=False, enable_reserve_shift=not duel
    )
    h.seed = spec.seed
    map_id = getattr(args, "map_id", None) or real_maps.DEFAULT_MAP_ID
    bmap = None if map_id == "synthetic" else real_maps.load_battlefield_map(map_id)
    templates = dict(getattr(h, "trench_templates", {}))
    if bmap is not None:
        templates.update(
            real_maps.apply_real_map(
                h,
                bmap,
                modtools_lua=getattr(paths, "modtools_lua", None),
                duel=duel,
                variant=args.battle_index % 3,
            )
        )
    else:
        deployment.spawn_map_entrances(h.world, h.ai_player, h.human_player, None)
    return h, paths, spec, bmap, templates, level_name, duel


def _apply_inherited_setup(world, players, bmap, args):
    inh_state = getattr(args, "inherited_state", "none") or "none"
    if inh_state == "none":
        return
    inh_side = int(getattr(args, "inherited_side", 0) or 0)
    world._inherited_sides = {0, 1} if inh_state == "both_inherited" else {inh_side}
    inherited_networks.apply_inherited_state(world, players, inh_state, bmap=bmap, subject_side=inh_side)
    world._pre_plan_ledger = inherited_networks.freeze_pre_plan_ledger(
        world, players, bmap=bmap, state_name=inh_state, subject_side=inh_side
    )
    world._prebattle_tx = []
    world._prebattle_pid_sides = {p.id: idx for idx, p in enumerate(players)}


def setup_prebattle_world(args, opts, rt, make_suite, configure_paths):
    """Build world, install physics/weapons/truth, run pre-battle purchases, and optionally enter battle."""
    fixture = getattr(args, "fixture", None)
    observe_opt = getattr(args, "observe", None)
    record_frames = bool(getattr(args, "record", None))
    observe_on = bool(record_frames or fixture is not None) if observe_opt is None else bool(observe_opt)
    h, paths, spec, bmap, templates, level_name, duel = _prepare_world(args, opts, rt, make_suite, configure_paths)
    world = h.world
    players = [h.ai_player, h.human_player]
    _apply_tech_profiles(world, h, players, level_name)
    if fixture is not None:
        exam_hooks.apply_fixture_constraints(h, fixture, templates, bmap=bmap)
    promoted_counts: dict[int, int] = {}
    weapons.ensure_sniper_elites(world, players, promoted_counts=promoted_counts)
    weapons.install_weapons(world, los_fn=(bmap.has_los if bmap is not None else None), promoted_counts=promoted_counts)
    sim_truth.install_world_truth(world)
    world.local_ai_player_id = h.ai_player.id

    observer = exam_hooks.BattleObserver(players, markers=fixture.markers if fixture else ()) if observe_on else None
    _apply_inherited_setup(world, players, bmap, args)
    world._prebattle_supply = [round(float(p.currency), 1) for p in players]
    atk_cmd = getattr(args, "attacker_cmd", "old") or "old"
    def_cmd = getattr(args, "defender_cmd", "old") or "old"
    cmd_kinds = (atk_cmd, def_cmd) if duel else (atk_cmd,)
    hosts = boot_hosts(rt, h, paths, spec, cmd_kinds)
    advance = make_clock(hosts)
    advance(2.0)
    _run_prebattle_purchases(h, hosts, templates, observer)
    advance(5.5)
    if not getattr(hosts[0], "is_stock_ai", False):
        rt.runner_mod.register_preplaced_attack_assets(hosts[0], h)
    if duel and not getattr(hosts[1], "is_stock_ai", False):
        rt.runner_mod.register_preplaced_attack_assets(hosts[1], reverse_assets(h))
    advance(7 + spec.prebattle_offset_s)
    if fixture is not None and fixture.post_purchase_fn is not None:
        fixture.post_purchase_fn(world, h, players)
    if getattr(args, "start_battle", True):
        started_any = False
        for host in hosts:
            if not getattr(host, "is_stock_ai", False):
                host.start_battle_phase()
                started_any = True
        if not started_any and hasattr(world, "begin_battle_phase"):
            world.begin_battle_phase()
        weapons.ensure_sniper_elites(world, players, promoted_counts=promoted_counts)
        if observer is not None:
            observer.snapshot_initial_state(world)
    return h, spec, bmap, hosts, observer, level_name


def simulate(args, opts, rt, make_suite, configure_paths):
    fixture = getattr(args, "fixture", None)
    h, spec, bmap, hosts, observer, level_name = setup_prebattle_world(args, opts, rt, make_suite, configure_paths)
    world = h.world
    players = [h.ai_player, h.human_player]
    start, objects, frames, order_counts = _step_battle_loop(h, hosts, args, observer, fixture)
    if world.lua_errors:
        raise RuntimeError(world.lua_errors[:3])
    events = _collect_events(world, start)
    trenches = {obj.id: points for obj in world.objects.values() if (points := earthworks.endpoints(obj))}
    facings = {
        str(obj.id): round(float(obj.facing), 2)
        for obj in world.objects.values()
        if obj.classification == "Building" and getattr(obj, "facing", None) is not None
    }
    result = dict(
        trenches=trenches,
        facings=facings,
        entrances=_collect_entrances(world, players),
        player_sides={str(p.id): idx for idx, p in enumerate(players)},
        team_sides={str(p.team_id): idx for idx, p in enumerate(players)},
        prebattle_supply=list(getattr(world, "_prebattle_supply", [round(float(p.currency), 1) for p in players])),
        scenario=spec.scenario_id,
        tech_level=level_name,
        sim_limitations=list(tech_levels.SIM_LIMITATIONS),
        seed=spec.seed,
        defender=args.defender,
        boot_decisions=[dict(getattr(host, "boot_decision", None) or {}) for host in hosts],
        objects=objects,
        frames=frames,
        events=events,
        summary=battle_summary(world, players, start, events, order_counts=order_counts),
    )
    if observer is not None:
        result["observations"] = observer.to_dict(world, start, args.duration, fixture=fixture)
    if bmap is not None:
        result["map"] = bmap.to_viewer_dict()
    if getattr(world, "_pre_plan_ledger", None) is not None:
        result["pre_plan_ledger"] = world._pre_plan_ledger
        result["prebattle_transactions"] = list(getattr(world, "_prebattle_tx", ()))
    return result


def level_zero_lookup(lookup):
    """The siting API requests level 0; return XML-verified stock structure prices when queried."""

    def value(obj_type, attr, level=None):
        if level not in (None, 0):
            return None
        if str(attr).upper() == "TACTICALPRICE":
            xml_price = sim_truth.xml_structure_price(str(obj_type))
            if xml_price is not None:
                return xml_price
        return lookup(obj_type, attr)

    return value


def _commander_entry(paths, kind):
    if kind in ("new", "v2_new"):
        return paths.v2_lua / "AI/Commander/V2_BattleCmd_Entry.lua"
    return paths.v2_lua / "AI/V2_BestAI_Tactical.lua"


def attach_creation_hook(world, hosts):
    """Forward `ServerObjectCreationEvent` to every active Lua commander host on `world`."""

    def created(oid):
        for host in hosts:
            if not getattr(host, "is_stock_ai", False):
                host.emit_global_signal("ServerObjectCreationEvent", {"ObjectID": oid, "Object": host.ref(oid)})

    world.set_external_creation_hook(created)


def _boot_existing_host(world, host, player, boot_cfg):
    kind, role, seed, paths, strategy_router, use_lua_stock, wrap_truth = boot_cfg
    if wrap_truth:
        sim_truth.wrap_host_truth(host)
    if kind == "stock" and use_lua_stock:
        host.is_stock_ai = False
        host.boot_commander(strategy_router, ai_player_id=player.id)
        resolved = "stock_lua"
    elif kind == "stock":
        stock_ai.install_stock_ai(world, player, role=role, seed=seed)
        host.is_stock_ai = True
        resolved = "stock_python"
    else:
        host.is_stock_ai = False
        host.boot_commander(_commander_entry(paths, kind), ai_player_id=player.id)
        resolved = "v2_new" if kind in ("new", "v2_new") else "v2_old"
    if kind == "stock":
        host.decision = {"kind": resolved, "role": role}
    host.boot_decision = {"kind": resolved, "role": role, "requested": kind}
    return resolved


def boot_single_commander(rt, world, player, paths, spec_cfg):
    """Boot one commander host (`stock`, `old`/`v2_old`, or `new`/`v2_new`) with shared router and hook wiring."""
    kind, role, seed = spec_cfg["kind"], spec_cfg["role"], spec_cfg["seed"]
    strategy_router = getattr(getattr(rt, "runner_mod", None), "STRATEGY_ROUTER", None)
    use_lua_stock = bool(
        kind == "stock" and strategy_router is not None and getattr(paths, "modtools_lua", None) is not None
    )
    if kind == "stock" and not use_lua_stock and spec_cfg.get("skip_host_on_stock_python"):
        stock_ai.install_stock_ai(world, player, role=role, seed=seed)
        return None, "stock_python"
    kw = {"paths": paths, "seed": seed, "extra_user_paths": [paths.v2_lua], **(spec_cfg.get("extra_kwargs") or {})}
    if use_lua_stock:
        kw["virtual_user_modules"] = {"V2_ActiveStrategy": {"id": "stock", "params": {}}}
    factory = spec_cfg.get("host_factory")
    host = factory(world, **kw) if factory is not None else make_commander_host_class(rt)(world, **kw)
    attach_creation_hook(world, [host])
    resolved = _boot_existing_host(
        world, host, player, (kind, role, seed, paths, strategy_router, use_lua_stock, spec_cfg.get("wrap_truth", True))
    )
    return host, resolved


def make_commander_host_class(rt):
    """Build the shared SimulationHost subclass with level-0 attr lookup, symmetric human check, and observation."""

    class Commander(rt.host_cls):
        decision = None

        def _user_require(self, name):
            fresh = name not in self._user_cache
            module = super()._user_require(name)
            if fresh:
                observe_decisions(self, name, module)
            return module

        def _build_pggame_lib(self):
            lib = super()._build_pggame_lib()

            def human(ref):
                obj = self.obj(ref)
                return bool(obj and obj.classification == "Player" and obj.id != self.world.local_ai_player_id)

            lib["Get_Default_Attribute_Value"] = level_zero_lookup(lib["Get_Default_Attribute_Value"])
            lib["Is_Player_Human"] = human
            return lib

    return Commander


def boot_hosts(rt, h, paths, spec, cmd_kinds=("old", "old")):
    world = h.world
    players = [h.ai_player, h.human_player]
    duel = len(cmd_kinds) > 1
    commander_cls = make_commander_host_class(rt)

    strategy_router = getattr(getattr(rt, "runner_mod", None), "STRATEGY_ROUTER", None)
    use_lua_stock = bool(strategy_router is not None and getattr(paths, "modtools_lua", None) is not None)

    def _host_kwargs(side_idx, host_seed):
        kw = {"paths": paths, "seed": host_seed, "extra_user_paths": [paths.v2_lua]}
        if side_idx < len(cmd_kinds) and cmd_kinds[side_idx] == "stock" and use_lua_stock:
            kw["virtual_user_modules"] = {"V2_ActiveStrategy": {"id": "stock", "params": {}}}
        return kw

    hosts = [commander_cls(world, **_host_kwargs(0, spec.seed))]
    if duel:
        world._physics_hooks[:] = [f for f in world._physics_hooks if f.__name__ != "defender_counterplay_hook"]
        non_tech_states = {s for s in h.ai_player.states if not str(s).startswith("TECH_")}
        h.human_player.states.update(non_tech_states)
        view = defender_view(world, h.human_player.id)
        hosts.append(commander_cls(view, **_host_kwargs(1, spec.seed + 1)))
        join_hosts(world, view, h.human_player.id)

    attach_creation_hook(world, hosts)
    for idx, (host, player, kind) in enumerate(zip(hosts, players, cmd_kinds, strict=False)):
        role = "attack" if idx == 0 else "defend"
        _boot_existing_host(
            world, host, player, (kind, role, spec.seed + idx, paths, strategy_router, use_lua_stock, True)
        )
    return hosts


def make_clock(hosts):
    world = hosts[0].world
    duel = len(hosts) > 1
    if duel:
        view = hosts[1].world

    def advance(target):
        while world.now < target - 1e-9:
            hosts[0].advance_to(min(target, world.now + 0.25), physics_dt=0.25)
            if duel:
                while (event := view.timers.pop_due(world.now)) is not None:
                    before_errs = len(world.lua_errors)
                    try:
                        hosts[1]._fire_timer(event)
                    except Exception as exc:
                        if len(world.lua_errors) == before_errs:
                            world.lua_errors.append(f"t={world.now:.2f} side1_timer: {exc}")
                view.timers.now = world.now

    return advance


def write_recording(path, data):
    is_html = path.suffix.lower() == ".html"
    body = {k: v for k, v in data.items() if k != "observations"} if is_html else data
    payload = json.dumps(body, separators=(",", ":"), allow_nan=False).replace("<", r"\u003c")
    if is_html:
        template = Path(__file__).with_name("replay.html").read_text(encoding="utf-8")
        payload = template.replace("/*RECORDING*/", payload)
    path.write_text(payload, encoding="utf-8")


def record(args, opts, runtime, make_suite, configure_paths):
    write_recording(args.record, simulate(args, opts, runtime, make_suite, configure_paths))
