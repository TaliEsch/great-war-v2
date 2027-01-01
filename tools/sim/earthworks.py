"""Prebattle purchase bridge for the optional tactical recording only."""

from __future__ import annotations

import random
from collections import defaultdict
from itertools import combinations, pairwise

RETURN_STEP = 3
# The nearer HQ is 8000 from midfield. Even the furthest wire must
# stay on its own half: (6 + 2 salient rows) * 800 + 1250 = 7650.
FRONT = 6
SUPPORT = 4
RESERVE = 2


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
        suffix = "00" if y0 == y1 else "01" if y1 > y0 else "02"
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
    for i in range(-2, 3):
        sites.append(site(f"TRENCH_ARTILLERY_COMPANY_{army}_00", x + i * 2200, y + direction * 700, facing))
    return sites


def climb(start, end, edge, rng):
    col, row = start
    step = rng.choice((-1, 1))
    while row < end:
        edge("COMMUNICATION_TRENCH_", (col, row), (col + step, row + 1))
        col, row, step = col + step, row + 1, -step


def accessories(x, y, row, side, direction):
    facing = 270 if direction < 0 else 90
    if row != RESERVE:
        suffix = "" if side == "Faction1" else "_GERMAN"
        yield site("TRENCH_SPUR_MG" + suffix, x + 330, y + direction * 330, facing)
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


def endpoints(obj):
    """Grid endpoints, not a cosmetic width based on the current zoom."""
    kind = obj.obj_type.upper()
    if not kind.startswith(("FIRING_TRENCH_", "COMMUNICATION_TRENCH_")) and "HQ" not in obj.states:
        return None
    scale = 0.5 if kind.startswith("COMMUNICATION_") else 1
    if kind.endswith(("_01", "_04")):
        dx, dy = 480, 800
    elif kind.endswith(("_02", "_05")):
        dx, dy = 480, -800
    else:
        dx, dy = 960, 0
    return [(round(obj.x + sign * dx * scale), round(obj.y + sign * dy * scale)) for sign in (-1, 1)]


PURCHASE = """function(purchase, request, player, supply, layout)
    local manager = {}
    function manager:SpawnAsset(p, a, persisted)
        local obj, err = request(p, a.ObjectType, a.Position.X, a.Position.Y, a.Facing, true, persisted or false)
        return obj, err, 0
    end
    return purchase(manager, player, supply, layout)
end"""


def purchase(host, player, hq, seed, template=None):
    world = host.world
    rows = layout((hq.x, hq.y), hq.faction, seed, template=template)
    before = set(world.objects)
    request = host._build_pgserver_lib()["Request_Create_Structure"]
    # _call_fn forwards only three arguments. Use an in-memory table in this
    # host's Lua runtime so the fourth purchase argument reaches the commander.
    host.lua.eval(PURCHASE)(
        host.get_user_global("V2_BestAI_PurchaseTrenches"),
        request,
        host.ref(player.id),
        player.currency,
        host.lua.table_from(rows, recursive=True),
    )
    junctions = defaultdict(list)
    new = set(world.objects) - before
    for oid in sorted(world.objects):
        obj = world.objects[oid]
        if not obj.valid or obj.owner_id != player.id:
            continue
        points = endpoints(obj)
        if not points:
            continue
        if obj.obj_type.upper().startswith("FIRING_TRENCH_"):
            points.append((round(obj.x), round(obj.y)))
        for point in points:
            junctions[point].append(oid)
    for ids in junctions.values():
        for a, b in combinations(ids, 2):
            if a in new or b in new:
                world.connect_trenches(a, b)
