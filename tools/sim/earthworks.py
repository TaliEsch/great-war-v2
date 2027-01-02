"""Prebattle purchase bridge for the optional tactical recording only."""

from __future__ import annotations

import random
from collections import defaultdict
from itertools import combinations, pairwise

if __package__:
    from . import deployment, firing_arcs, sim_truth, tech_levels
else:
    import deployment
    import firing_arcs
    import sim_truth
    import tech_levels

RETURN_STEP = 3
# The nearer HQ is 8000 from midfield. Even the furthest wire must
# stay on its own half: (6 + 2 salient rows) * 800 + 1250 = 7650.
FRONT = 6
SUPPORT = 4
RESERVE = 2
WIRE_DEFAULT_HP = sim_truth.WIRE_MAX_HEALTH
WIRE_STATES = frozenset({"Structure", "AR_TYPE_DEF_WIRE", "DefensiveWire", "BombardmentTarget"})
TURRET_TOKENS = firing_arcs.TURRET_TOKENS
CONCRETE_TOKENS = ("CONCRETE", "FORT")


def _edge_suffix(kind, y0, y1, direction):
    if kind.startswith("FIRING_TRENCH_"):
        if direction < 0:
            return "00" if y0 == y1 else "01" if y1 > y0 else "05"
        return "03" if y0 == y1 else "04" if y1 > y0 else "02"
    return "00" if y0 == y1 else "01" if y1 > y0 else "02"


def site(kind, x, y, facing):
    return {"ObjectType": kind, "Position": {"X": x, "Y": y}, "Facing": facing}


def layout(hq_position, side, seed, *, template=None):
    """Prefer the supplied map layout, including a deliberately empty one.

    Only synthetic fields without authored sites need this grid. Side identifies
    faction; the HQ's half of the field determines direction of advance.
    """
    if template is not None:
        return list(template)
    x, y = hq_position
    direction = -1 if y > 0 else 1
    facing = 270 if direction < 0 else 90
    rng = random.Random(seed)
    sites = []
    edges = set()

    def point(col, row):
        return x - 960 + col * 480, y + direction * row * 800

    def edge(kind, a, b):
        left, right = sorted((point(*a), point(*b)))
        key = kind, left, right
        if key in edges:
            return
        edges.add(key)
        (x0, y0), (x1, y1) = left, right
        suffix = _edge_suffix(kind, y0, y1, direction)
        sites.append(site(kind + suffix, (x0 + x1) / 2, (y0 + y1) / 2, facing))

    for row, width in ((FRONT, 14), (SUPPORT, 12), (RESERVE, 8)):
        points = firing_line(row, width, rng)
        for a, b in pairwise(points):
            edge("FIRING_TRENCH_BASIC_", a, b)
            (ax, ay), (bx, by) = point(*a), point(*b)
            sites.extend(accessories((ax + bx) / 2, (ay + by) / 2, row, side, direction))
        if row != FRONT:
            for a in points:
                climb(a, FRONT if row == SUPPORT else SUPPORT, edge, rng)
        for col in range(-12, 17, 2):
            start = col + row % 2
            edge("COMMUNICATION_TRENCH_", (start, row), (start + 2, row))
    for col in (0, 4):
        climb((col, 0), RESERVE, edge, rng)
    army = "BRITISH" if side == "Faction1" else "GERMAN"
    light_gun = (
        "TRENCH_ARTILLERY_COMPANY_FRENCH_75_00" if side == "Faction1" else "TRENCH_LIGHT_FIELD_GUN_COMPANY_GERMAN_00"
    )
    for i in range(-2, 3):
        gun_type = light_gun if abs(i) == 1 else f"TRENCH_ARTILLERY_COMPANY_{army}_00"
        sites.append(site(gun_type, x + i * 2200, y + direction * 700, facing))
    return sites


def climb(start, end, edge, rng):
    col, row = start
    step = rng.choice((-1, 1))
    while row < end:
        edge("COMMUNICATION_TRENCH_", (col, row), (col + step, row + 1))
        col, row, step = col + step, row + 1, -step


def accessories(x, y, row, side, direction):
    facing = 270 if direction < 0 else 90
    # Match stock Trench_Spur_MG_*.xml convention: connector faces back into the trench (opposite enemy)
    spur_facing = (facing + 180) % 360
    if row != RESERVE:
        suffix = "_VICKERS_01" if side == "Faction1" else "_GERMAN_04"
        yield site("TRENCH_SPUR_MG" + suffix, x + 330, y + direction * 330, (spur_facing + 30) % 360)
    if row == SUPPORT:
        mortar = "TRENCH_SPUR_MORTAR_STOKES" if side == "Faction1" else "TRENCH_SPUR_MORTAR_GERMAN"
        yield site(mortar, x - 330, y - direction * 260, facing)
    if row == FRONT:
        for offset in (-480, 480):
            yield site("GRID_PLACE_BARBWIRE_00", x + offset, y + direction * 1250, facing)


def firing_line(row, width, rng):
    col = 2 - width + row % 2
    points = [(col, row)]
    step = rng.randrange(3)
    while col < width + 2:
        depth = points[-1][1]
        if row == FRONT and step % 4 == 1:
            col += 2
            depth = row + 2 if depth == row else row
        elif row == FRONT and step % 4 == RETURN_STEP and depth != row:
            col += 2
            depth = row
        else:
            col += 4
        points.append((col, depth))
        step += 1
    return points


def _classify_mobile_or_work(obj, kind):
    label = "structure"
    if getattr(obj, "is_balloon", False) or "BALLOON" in kind:
        label = "balloon"
    elif getattr(obj, "is_artillery", False) or "ARTILLERY" in kind or "FIELD_GUN" in kind:
        label = "gun"
    elif getattr(obj, "is_aircraft", False):
        label = "plane"
    elif getattr(obj, "is_tank", False):
        label = "tank"
    elif getattr(obj, "classification", "") == "Company":
        label = "company"
    elif "TRENCH" in kind or "BUNKER" in kind:
        label = "trench"
    return label


def classify_object(obj):
    """Classify a tactical simulator object into its canonical viewer/observation category."""
    kind = str(getattr(obj, "obj_type", "")).upper()
    states = getattr(obj, "states", ())
    label = None
    if deployment.is_hq_object(obj):
        label = "HQ"
    elif deployment.is_cp_object(obj):
        label = "flag"
    elif "ReinforcementSpawnMagnet" in states or "REINFORCEMENT_SPAWN_POINT" in kind:
        label = "entrance"
    elif getattr(obj, "is_wire", False) or "BARBWIRE" in kind or "RAZORWIRE" in kind:
        label = "wire"
    elif getattr(obj, "is_mortar_spur", False) or "SPUR_MORTAR" in kind:
        label = "mortar"
    elif getattr(obj, "is_turret", False) or any(tok in kind for tok in TURRET_TOKENS):
        label = "trench_gun" if (getattr(obj, "is_at_turret", False) or "CANNON" in kind) else "mg"
    return label if label is not None else _classify_mobile_or_work(obj, kind)


endpoints = firing_arcs.trench_endpoints


def _apply_xml_hp(obj, xml_hp):
    if xml_hp is not None:
        obj.health = xml_hp
        obj.max_health = xml_hp


def configure_structure(obj, obj_type, facing, *, trench_max_occupation=None):
    """Set real structure physics flags, XML capacities, XML HP, and facing after spawn."""
    kind = str(obj_type).upper()
    obj.facing = float(facing) % 360.0
    if hasattr(obj, "facing_explicit"):
        obj.facing_explicit = True
    xml_hp = sim_truth.xml_structure_max_health(kind)
    if "BARBWIRE" in kind or "RAZORWIRE" in kind:
        obj.is_wire = True
        obj.is_razorwire = "RAZOR" in kind
        obj.damage_group = "Armor_Wire"
        obj.max_occupation = 0
        obj.health = min(float(getattr(obj, "health", WIRE_DEFAULT_HP)), WIRE_DEFAULT_HP)
        obj.max_health = min(float(getattr(obj, "max_health", WIRE_DEFAULT_HP)), WIRE_DEFAULT_HP)
        obj.states.clear()
        obj.states.update(WIRE_STATES)
        return
    if any(token in kind for token in TURRET_TOKENS):
        obj.is_turret = True
        obj.is_at_turret = "CANNON" in kind or "SPUR_AT" in kind
        obj.max_occupation = 0
        obj.states.discard("CanGarrison")
        _apply_xml_hp(obj, xml_hp)
        if any(token in kind for token in CONCRETE_TOKENS):
            obj.damage_group = "Armor_Fort" if "FORT" in kind else "Armor_Concrete"
            obj.states.add("SuppressionImmune")
        return
    if "SPUR_MORTAR" in kind or "TURRET_MORTAR" in kind:
        obj.is_mortar_spur = True
        obj.max_occupation = 0
        obj.states.discard("CanGarrison")
        _apply_xml_hp(obj, xml_hp)
        if any(token in kind for token in CONCRETE_TOKENS):
            obj.damage_group = "Armor_Concrete"
            obj.states.add("SuppressionImmune")
        return
    if "BALLOON" in kind:
        obj.is_balloon = True
        obj.max_occupation = 0
        obj.damage_group = "Armor_Aircraft"
        _apply_xml_hp(obj, xml_hp)
        obj.states.discard("CanGarrison")
        obj.states.add("IsDeployed")
        return
    if "ARTILLERY" in kind or "FIELD_GUN" in kind:
        obj.is_artillery = True
        return
    _apply_xml_hp(obj, xml_hp)
    if "COMMUNICATION_TRENCH" in kind:
        obj.is_comm_trench = True
        obj.damage_group = "Armor_Neutral"
        obj.max_occupation = 0
        obj.states.discard("CanGarrison")
        return
    if "FIRING_TRENCH" in kind or "TRENCH_TRIANGLE_TEST" in kind or "RESERVE_BUNKER" in kind:
        obj.damage_group = "Armor_Trench"
    apply_trench_capacity(obj, trench_max_occupation=trench_max_occupation)


BUNKER_REDUCED_OCC = 2


def apply_trench_capacity(obj, *, trench_max_occupation=None):
    """Apply real XML MaxFriendlyOccupation (2 per firing trench/HQ, 5 per reserve bunker) or an explicit cap."""
    kind = str(getattr(obj, "obj_type", "")).upper()
    occ = sim_truth.xml_structure_max_occupation(kind)
    if occ is None and deployment.is_hq_object(obj):
        occ = sim_truth.FIRING_TRENCH_MAX_OCCUPATION
    if occ is not None and occ > 0:
        if trench_max_occupation is not None:
            cap = max(1, int(trench_max_occupation))
            if occ == sim_truth.RESERVE_BUNKER_MAX_OCCUPATION:
                obj.max_occupation = occ if cap >= sim_truth.FIRING_TRENCH_MAX_OCCUPATION else BUNKER_REDUCED_OCC
            else:
                obj.max_occupation = cap
        else:
            obj.max_occupation = max(occ, int(getattr(obj, "max_occupation", 0) or 0))
        obj.states.add("CanGarrison")
    elif occ == 0:
        obj.max_occupation = 0
        obj.states.discard("CanGarrison")


def apply_trench_capacities(world, *, trench_max_occupation=None):
    """Apply real XML garrison capacities across all valid buildings in `world`."""
    for obj in world.objects.values():
        if obj.valid and obj.classification == "Building":
            apply_trench_capacity(obj, trench_max_occupation=trench_max_occupation)


FACING_ARG_INDEX = 4
PERSISTED_ARG_INDEX = 6
REPAIR_MATCH_RADIUS_SQ = 100.0
TX_MIN_ARGS = 4


def _resolve_owner(world, ref, host):
    oid = None
    if host is not None and hasattr(host, "obj_id"):
        oid = host.obj_id(ref)
    if oid is None:
        if isinstance(ref, int):
            oid = ref
        elif hasattr(ref, "id"):
            oid = getattr(ref, "id", None)
    return world.objects.get(oid) if oid is not None else None


def _owner_side(world, owner_id):
    pid_map = getattr(world, "_prebattle_pid_sides", None)
    if isinstance(pid_map, dict) and owner_id in pid_map:
        return int(pid_map[owner_id])
    return 0


def _find_colocated_building(world, owner_id, fx, fy):
    for obj in world.objects.values():
        if (
            not getattr(obj, "valid", False)
            or getattr(obj, "classification", None) != "Building"
            or getattr(obj, "owner_id", None) != owner_id
            or deployment.is_cp_object(obj)
            or deployment.is_hq_object(obj)
        ):
            continue
        if (float(getattr(obj, "x", 0.0)) - fx) ** 2 + (
            float(getattr(obj, "y", 0.0)) - fy
        ) ** 2 <= REPAIR_MATCH_RADIUS_SQ:
            return obj
    return None


def _tx_kind_for_create(obj_type, replaced_existing):
    if replaced_existing:
        return "upgrade"
    up = str(obj_type).upper()
    if "COMMUNICATION_TRENCH" in up:
        return "link"
    if up.startswith(("FIRING_TRENCH_", "TRENCH_TRIANGLE_TEST", "TRENCH_RESERVE_BUNKER")):
        return "dig"
    return "accessory"


def _log_prebattle_tx(world, entry):
    tx_log = getattr(world, "_prebattle_tx", None)
    if not isinstance(tx_log, list):
        return
    tx = dict(entry)
    tx["seq"] = len(tx_log) + 1
    tx["t"] = round(float(getattr(world, "now", 0.0)), 3)
    tx_log.append(tx)


def _find_duplicate_useful_id(world, side, fx, fy):
    ledger = getattr(world, "_pre_plan_ledger", None)
    if not isinstance(ledger, dict):
        return None
    best_id = None
    best_d2 = 1100.0 * 1100.0
    for row in ledger.get("works") or ():
        if row.get("side") != side or row.get("classification") not in ("useful", "repairable"):
            continue
        d2 = (float(row["x"]) - fx) ** 2 + (float(row["y"]) - fy) ** 2
        if d2 <= best_d2:
            best_d2 = d2
            best_id = int(row["id"])
    return best_id


def _try_inplace_repair(world, host, owner, existing, req):
    obj_type, facing, persisted = req
    old_hp = float(getattr(existing, "health", 0.0) or 0.0)
    max_hp = float(getattr(existing, "max_health", 0.0) or 0.0)
    if max_hp <= 0.0 or old_hp >= max_hp - 1e-6 or str(existing.obj_type).upper() != str(obj_type).upper():
        return None
    base_price = float(sim_truth.xml_structure_price(str(obj_type)) or 0.0)
    missing_frac = max(0.0, min(1.0, (max_hp - old_hp) / max_hp))
    cost = 0.0 if persisted else (max(1.0, round(base_price * missing_frac, 1)) if base_price > 0.0 else 0.0)
    sup_before = round(float(owner.currency), 2)
    side = _owner_side(world, owner.id)
    tier = firing_arcs.trench_tier(str(existing.obj_type))
    base_tx = {
        "kind": "repair",
        "owner_id": owner.id,
        "side": side,
        "old_id": existing.id,
        "obj_type": str(obj_type),
        "x": round(float(existing.x), 1),
        "y": round(float(existing.y), 1),
        "facing": round(float(facing), 2),
        "supply_before": sup_before,
        "health_before": round(old_hp, 2),
        "level_before": tier,
        "level_after": tier,
        "near_old_useful_id": None,
    }
    if not persisted and owner.currency < cost:
        _log_prebattle_tx(
            world,
            {
                **base_tx,
                "accepted": False,
                "new_id": None,
                "cost": 0.0,
                "supply_after": sup_before,
                "health_after": round(old_hp, 2),
                "reject_reason": "insufficient currency",
            },
        )
        return (None, "insufficient currency")
    if not persisted and cost > 0.0:
        owner.currency = max(0.0, float(owner.currency) - cost)
    existing.health = max_hp
    sup_after = round(float(owner.currency), 2)
    if hasattr(world, "record"):
        world.record(
            "structure_repaired",
            object_id=existing.id,
            obj_type=str(obj_type),
            owner_id=owner.id,
            x=round(float(existing.x), 2),
            y=round(float(existing.y), 2),
            cost=cost,
            health_before=round(old_hp, 2),
            health_after=round(max_hp, 2),
        )
    _log_prebattle_tx(
        world,
        {
            **base_tx,
            "accepted": True,
            "new_id": existing.id,
            "cost": round(max(0.0, sup_before - sup_after), 2),
            "supply_after": sup_after,
            "health_after": round(max_hp, 2),
            "reject_reason": None,
        },
    )
    ref = host.ref(existing.id) if (host is not None and hasattr(host, "ref")) else existing
    return (ref, None)


def wrap_request_create(world, raw_request, *, trench_max_occupation=None, host=None):
    """Ensure purchased works receive true physics/facing, support in-place repair, and log pre-battle transactions."""
    objects = world.objects

    def create(*args):
        owner = _resolve_owner(world, args[0], host) if args else None
        obj_type = str(args[1]) if len(args) > 1 else ""
        fx = float(args[2]) if len(args) >= TX_MIN_ARGS else 0.0
        fy = float(args[3]) if len(args) >= TX_MIN_ARGS else 0.0
        facing = float(args[FACING_ARG_INDEX]) if len(args) > FACING_ARG_INDEX else 0.0
        persisted = bool(args[PERSISTED_ARG_INDEX]) if len(args) > PERSISTED_ARG_INDEX else False
        existing = (
            _find_colocated_building(world, owner.id, fx, fy)
            if (owner is not None and len(args) >= TX_MIN_ARGS)
            else None
        )
        if owner is not None and existing is not None and hasattr(owner, "currency"):
            repaired = _try_inplace_repair(world, host, owner, existing, (obj_type, facing, persisted))
            if repaired is not None:
                return repaired

        cur_before = getattr(owner, "currency", None)
        sup_before = round(float(cur_before), 2) if cur_before is not None else None
        old_hp = round(float(getattr(existing, "health", 0.0) or 0.0), 2) if existing is not None else None
        old_lvl = firing_arcs.trench_tier(str(existing.obj_type)) if existing is not None else 0
        before = set(objects)
        ref, err = raw_request(*args)
        new_obj = None
        if ref is not None:
            for oid in set(objects) - before:
                obj = objects[oid]
                if obj.valid:
                    configure_structure(obj, obj_type, facing, trench_max_occupation=trench_max_occupation)
                    new_obj = obj
        if isinstance(getattr(world, "_prebattle_tx", None), list):
            cur_after = getattr(owner, "currency", None)
            sup_after = round(float(cur_after), 2) if cur_after is not None else None
            replaced = bool(ref is not None and existing is not None and not existing.valid)
            side = _owner_side(world, owner.id) if owner is not None else 0
            tx_kind = _tx_kind_for_create(obj_type, replaced)
            near_dup = (
                _find_duplicate_useful_id(world, side, fx, fy) if (ref is not None and tx_kind == "dig") else None
            )
            cost = (
                round(max(0.0, sup_before - sup_after), 2)
                if (ref is not None and sup_before is not None and sup_after is not None)
                else 0.0
            )
            _log_prebattle_tx(
                world,
                {
                    "accepted": ref is not None,
                    "kind": tx_kind,
                    "owner_id": owner.id if owner is not None else None,
                    "side": side,
                    "old_id": existing.id if replaced else None,
                    "new_id": new_obj.id if new_obj is not None else None,
                    "obj_type": obj_type,
                    "x": round(fx, 1),
                    "y": round(fy, 1),
                    "facing": round(facing, 2),
                    "cost": cost,
                    "supply_before": sup_before,
                    "supply_after": sup_after,
                    "health_before": old_hp if replaced else None,
                    "health_after": round(float(getattr(new_obj, "health", 0.0) or 0.0), 2)
                    if new_obj is not None
                    else None,
                    "level_before": old_lvl if replaced else 0,
                    "level_after": firing_arcs.trench_tier(obj_type) if ref is not None else 0,
                    "near_old_useful_id": near_dup,
                    "reject_reason": None if ref is not None else str(err or "rejected"),
                },
            )
        return ref, err

    return create


PURCHASE = """function(purchase, request, player, supply, layout)
    local manager = {}
    function manager:SpawnAsset(p, a, persisted)
        local obj, err = request(p, a.ObjectType, a.Position.X, a.Position.Y, a.Facing, true, persisted or false)
        return obj, err, 0
    end
    return purchase(manager, player, supply, layout)
end"""

PBM_PURCHASE = "function(pbm, player, supply, layout) return pbm:PurchaseTrenches(player, supply, layout) end"


def _collect_pgserver_tables(host):
    tables = []
    seen = set()
    for candidate in (
        (getattr(host, "_pglua_cache", None) or {}).get("Libs.PGServer"),
        (getattr(host, "_public_libs", None) or {}).get("Libs.PGServer"),
        host.get_user_global("PGServer") if hasattr(host, "get_user_global") else None,
    ):
        if candidate is not None and id(candidate) not in seen:
            seen.add(id(candidate))
            tables.append(candidate)
    return tables


def _run_pbm_purchase(host, pbm, request, player, rows):
    wrapped_req = host._wrap_py_fn(request) if hasattr(host, "_wrap_py_fn") else request
    tables = _collect_pgserver_tables(host)
    # Snapshot every table's original before mutating any of them so distinct Lua wrapper objects
    # aliasing the same underlying table never capture `wrapped_req`, then restore in reverse order.
    originals = []
    for tbl in tables:
        try:
            prev = tbl["Request_Create_Structure"]
        except (KeyError, TypeError):
            continue
        originals.append((tbl, prev))
    for tbl, _prev in originals:
        tbl["Request_Create_Structure"] = wrapped_req
    try:
        host.lua.eval(PBM_PURCHASE)(
            pbm,
            host.ref(player.id),
            player.currency,
            host.lua.table_from(rows, recursive=True),
        )
    finally:
        for tbl, prev in reversed(originals):
            tbl["Request_Create_Structure"] = prev


# Match typical stock prebattle earthworks spend (~350-450 Supply, reserving >50% for battle).
STOCK_PREBATTLE_BUDGET_FRAC = 0.45
STOCK_PREBATTLE_BUDGET_CAP = 450.0
BALLOON_TECH = "TECH_AIRSUP_MissionBalloon"

_STRUCTURE_TECH_GATES: tuple[tuple[str, str], ...] = (
    ("RAZORWIRE", tech_levels.RAZORWIRE_TECH),
    ("BARBWIRE", tech_levels.WIRE_TECH),
    ("BARB_WIRE", tech_levels.WIRE_TECH),
    ("MORTAR_CONCRETE", tech_levels.CONCRETE_MORTAR_TECH),
    ("MORTAR", tech_levels.MORTAR_TECH),
    ("MG_CONCRETE", tech_levels.CONCRETE_MG_TECH),
    ("RESERVE_BUNKER", tech_levels.BUNKER_TECH),
    ("BALLOON", BALLOON_TECH),
    ("FIRING_TRENCH_ADVANCED", tech_levels.TRENCH_TECH_L3),
    ("FIRING_TRENCH_IMPROVED", tech_levels.TRENCH_TECH_L2),
    ("TRENCH_TRIANGLE_TEST", tech_levels.TRENCH_TECH_L2),
)


def _structure_tech_unlocked(obj_type: str, player_states) -> bool:
    kind = str(obj_type).upper()
    if "COMMUNICATION_TRENCH" in kind:
        return True
    for token, req_tech in _STRUCTURE_TECH_GATES:
        if token in kind:
            return req_tech in player_states
    return True


def _purchase_template_directly(request, player_ref, player, rows):
    """Symmetric, tech-gated template earthworks purchase for commanders without a Lua purchase hook."""
    budget = min(float(player.currency) * STOCK_PREBATTLE_BUDGET_FRAC, STOCK_PREBATTLE_BUDGET_CAP)
    player_states = getattr(player, "states", ())
    spent = 0.0
    for row in rows:
        obj_type = str(row["ObjectType"])
        price = sim_truth.xml_structure_price(obj_type)
        if price is None or price <= 0.0 or spent + price > budget or player.currency < price:
            continue
        if not _structure_tech_unlocked(obj_type, player_states):
            continue
        pos = row["Position"]
        ref, _err = request(
            player_ref,
            obj_type,
            float(pos["X"]),
            float(pos["Y"]),
            float(row.get("Facing", 0.0)),
            True,
            False,
        )
        if ref is not None:
            spent += price


def _stock_lua_purchase_fn(host):
    if not hasattr(host, "get_user_global"):
        return None
    v2_fn = host.get_user_global("V2_BestAI_PurchaseTrenches")
    if v2_fn is not None:
        return ("v2", v2_fn)
    pbm = host.get_user_global("PreBattleManager")
    if pbm is not None:
        try:
            if pbm["GameplayData"] is not None and pbm["PurchaseTrenches"] is not None:
                return ("pbm", pbm)
        except (KeyError, TypeError):
            return None
    return None


def purchase(host, player, hq, seed, template=None):
    world = host.world
    rows = layout((hq.x, hq.y), hq.faction, seed, template=template)
    before = set(world.objects)
    request = wrap_request_create(world, host._build_pgserver_lib()["Request_Create_Structure"], host=host)
    purchase_hook = _stock_lua_purchase_fn(host)
    if purchase_hook is not None and purchase_hook[0] == "v2":
        # _call_fn forwards only three arguments. Use an in-memory table in this
        # host's Lua runtime so the fourth purchase argument reaches the commander.
        host.lua.eval(PURCHASE)(
            purchase_hook[1],
            request,
            host.ref(player.id),
            player.currency,
            host.lua.table_from(rows, recursive=True),
        )
    elif purchase_hook is not None and purchase_hook[0] == "pbm":
        _run_pbm_purchase(host, purchase_hook[1], request, player, rows)
    else:
        _purchase_template_directly(request, host.ref(player.id), player, rows)
    junctions = defaultdict(list)
    new = set(world.objects) - before
    for oid in sorted(world.objects):
        obj = world.objects[oid]
        if not obj.valid or obj.owner_id != player.id:
            continue
        points = endpoints(obj)
        if not points:
            continue
        if obj.obj_type.upper().startswith(("FIRING_TRENCH_", "TRENCH_RESERVE_BUNKER", "TRENCH_TRIANGLE_TEST")):
            points.append((round(obj.x), round(obj.y)))
        for point in points:
            junctions[point].append(oid)
    for ids in junctions.values():
        for a, b in combinations(ids, 2):
            if a in new or b in new:
                world.connect_trenches(a, b)
