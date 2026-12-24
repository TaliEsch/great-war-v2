"""Offline paid firing positions for clean, numbered campaign sectors."""

import json
import re
from collections import Counter
from math import ceil, hypot

import numpy as np

from tools.maps import fort_grid, grid, skirmish
from tools.maps.fields import deploy
from tools.twwf import package
from tools.twwf.validation import integer, label, number, require, unique

from . import command_grade, cpd, finish, frontage, hamlet, production, route, scene, scenery, sob, ted, waist, zones
from .ted_content import _name, fields

SIDES = ("SOUTH", "NORTH")
ARMIES = {"Allied", "German"}
EXITS = 4
# Protect the whole snapped span plus the deployment edge allowance on all sides.
# This also covers the Basic's 250-unit passability half-width and small facing error.
BANK = deploy.EDGE_MARGIN


def _side(point):
    require(point[1] != 0, "ambiguous side on centre line")
    return "NORTH" if point[1] > 0 else "SOUTH"


def _layers(folder, meta):
    leaf = label(meta["leaf"])
    require(re.fullmatch(r"V2_[A-Z0-9_]+", leaf), "invalid defence leaf")
    data = finish.members(folder, leaf)

    def objects(suffix):
        name = leaf + suffix + ".sob"
        return sob.Objects(folder / name, data[name])

    control, shared = objects("_CTRL"), objects("_SHARED")
    plane = cpd.Passability(data[leaf + "_SHARED.cpd"])
    terrain = ted.Terrain(data[leaf + ".ted"])
    require(not control.slots and not control.cells.any(), "unexpected CTRL claims")
    require(
        all(control.doc[key] == shared.doc[key] for key in ("bounds", "region_grid"))
        and shared.doc["region_grid"]["cell"] == cpd.CELL_SIZE
        and shared.cells.shape == plane.movement.T.shape == terrain.shape == tuple(meta["shape"])
        and np.array_equal(plane.elevations, terrain.heights[ted.BASE] * ted.STEP),
        "different defence frames or elevations",
    )
    return control, shared, plane, terrain


def _blocked(meta, terrain, plane):
    # CPD is column-major. Brush context can persist independently of movement.
    blocked = plane.primary[:, :, 1:4].any(axis=2).T
    blocked |= plane.elevations <= number(meta["water_plane_u"], -1e7)
    for layer in (ted.BASE, ted.BASE + 1):
        blocked |= terrain.layers[layer, ted.SURFACE] != production.SURFACE
    props = unique((uid, (xyz, item)) for uid, xyz, item, _ in scene._props(terrain))
    require(len(props) == meta["n_props_written"], "different scenery inventory")
    buildings = unique((r["uid"], r) for group in meta.get("settlements", []) for r in group["placed"])
    require(buildings.keys() <= props.keys(), "missing building")
    for uid, (xyz, item) in props.items():
        kind = _name(fields(scene._child(item, scenery.HEADER))[3])
        # Buffer isolated props as well as blocked woods. Only trust a recorded
        # building radius at the verified instance; protect unknowns like frontage.
        radius = BANK if kind.startswith(("P_TREE_", "FX_", "P_ROCK_ROCK_", "P_TELEPHONE_POLE_")) else frontage.COMMAND
        if uid in buildings:
            record = buildings[uid]
            require(tuple(record["xyz"]) == xyz and record["object"] == kind, "different building")
            radius = max(BANK, number(record["radius"]))
        hamlet._reserve(blocked, xyz[:2], radius)
    return blocked


def _check_anchor(shared, plane, xy, region):
    route.clear(shared, plane, xy, region)
    i, j = zones.cell(plane.movement.shape, xy)
    require(int(shared.cells[j, i]) == 1 << shared.slots[region] and not plane.primary[i, j, 3], "mixed anchor")


def _commands(control, shared, plane, bits):
    markers = unique((o["name"], tuple(o["xyz"][:2])) for o in control.doc["objects"] if o["type"] == skirmish.MARKER)
    require(markers.keys() == skirmish.STARTS.keys(), "missing command marker")
    armies = {}
    for name, xy in markers.items():
        side = _side(xy)
        i, j = zones.cell(plane.movement.shape, xy)
        region = bits.get(int(shared.cells[j, i]), "")
        require(side[0] == skirmish.STARTS[name] and region.endswith("_Home"), "wrong command side or home")
        armies[side] = region.split("_")[2]
        for point in (xy, *fort_grid.span(xy)):
            _check_anchor(shared, plane, point, region)
    require(set(armies.values()) == ARMIES, "mixed command ownership")
    y = np.arange(shared.cells.shape[0]) + 0.5 - shared.cells.shape[0] / 2
    for side, army in armies.items():
        mask = sum(bit for bit, name in bits.items() if name.startswith(f"Capturable_Region_{army}_"))
        wrong = y <= 0 if side == "NORTH" else y >= 0
        require(not (shared.cells[wrong] & mask).any(), "claim crosses sides")
    return armies, [(xy, deploy.COMMAND_MARGIN) for xy in markers.values()]


def _anchors(control, shared, plane, count):
    bits, ownership = waist._claims(shared)
    armies, obstacles = _commands(control, shared, plane, bits)
    flags = {}
    for kind, xy in command_grade._actual(control.doc):
        if kind == skirmish.MARKER:
            continue
        match = command_grade.FLAG.fullmatch(kind)
        require(match and match[1].title() == armies[_side(xy)], "unexpected or mixed flag side")
        region = f"Capturable_Region_{armies[_side(xy)]}_{kind[-2:]}"
        require(region not in flags, "duplicate flag")
        _check_anchor(shared, plane, xy, region)
        flags[region] = xy
        obstacles.append((xy, deploy.FLAG_MARGIN))
    order = {side: [f"Capturable_Region_{armies[side]}_{n:02}" for n in range(1, count + 1)] for side in SIDES}
    expected = {name for names in order.values() for name in names}
    active = {name for bit, name in bits.items() if not name.endswith("_Home") and (ownership == bit).any()}
    require(active == flags.keys() == expected, "missing or extra numbered claim")
    return order, flags, obstacles + _entrances(shared, plane, bits, armies)


def _entrances(shared, plane, bits, armies):
    exits = {}
    for kind, xy in command_grade._actual(shared.doc):
        i, j = zones.cell(plane.movement.shape, xy)
        side = _side(xy)
        require(
            kind == skirmish.MAGNET
            and xy not in exits
            and bits.get(int(shared.cells[j, i]), "").startswith(f"Capturable_Region_{armies[side]}_")
            and tuple(plane.primary[i, j, 1:4]) == (0, cpd.RESERVE, 0),
            "unexpected, duplicate or unreserved entrance",
        )
        exits[xy] = side
    require(Counter(exits.values()) == dict.fromkeys(SIDES, EXITS), "missing entrance")
    return [(xy, deploy.EXIT_MARGIN) for xy in exits]


def _axis(low, high, phase, period):
    start = ceil(low)
    return range(start + (phase - start) % period, ceil(high), period)


def _sites(shared, open_cells, obstacles, size):
    (left, bottom), (right, top) = shared.doc["bounds"]
    # Include both cells on a seam, even on frames with odd row counts.
    rx, ry = hamlet._span(size + BANK), hamlet._span(BANK)
    h, w = open_cells.shape
    for dx, dy in sorted(fort_grid.PHASES):
        xs = _axis(left + size + BANK, right - size - BANK, dx, fort_grid.PERIOD[0])
        ys = _axis(bottom + BANK, top - BANK, dy, fort_grid.PERIOD[1])
        for y in ys:
            for x in xs:
                i, j = zones.cell((w, h), (x, y))
                if not (rx <= i < w - rx and ry <= j < h - ry):
                    continue
                bit = int(open_cells[j, i])
                if not bit or not (open_cells[j - ry : j + ry + 1, i - rx : i + rx + 1] == bit).all():
                    continue
                # Route margins are from the connector line. Use its closest
                # point, including between the 17 samples, not just the centre.
                if all(hypot(max(abs(x - u) - size, 0), y - v) >= margin for (u, v), margin in obstacles):
                    yield bit, (x, y)


def _rank(centre, flag):
    # Aim straight ahead of the flag, one bank beyond its exclusion circle.
    # A close flank beats a remote site; penalise falling back behind the flag.
    dx = centre[0] - flag[0]
    advance = (centre[1] - flag[1]) * (1 if flag[1] < 0 else -1)
    return hypot(dx, advance - deploy.FLAG_MARGIN - 2 * BANK) + max(0, -advance), centre


def _separate(a, b, size):
    dx, dy = abs(a[0] - b[0]), abs(a[1] - b[1])
    gap = hypot(max(dx - 2 * (size + BANK), 0), max(dy - 2 * BANK, 0))
    return hypot(dx, dy) > deploy.CENTRE_GAP and gap > deploy.PIECE_GAP


def _assign(choices, size, selected):
    if not choices:
        return selected
    # Detect an impossible pair before exploring combinations in unrelated sectors.
    for i, (_, sites) in enumerate(choices):
        for _, other in choices[i + 1 :]:
            if not any(_separate(a, b, size) for a in sites for b in other):
                return None
    region, candidates = choices[0]
    for point in candidates:
        remaining = [(key, [p for p in sites if _separate(point, p, size)]) for key, sites in choices[1:]]
        if all(sites for _, sites in remaining):
            result = _assign(remaining, size, {**selected, region: point})
            if result:
                return result
    return None


def _plan(folder, size, wanted):
    require(integer(size) == fort_grid.PERIOD[0], "unexpected Basic span")
    meta = json.loads((folder / finish.META).read_bytes(), object_pairs_hook=unique)
    south, north = meta["flags_per_side"]
    require(integer(south, 2, 3) == integer(north, 2, 3), "unequal flag counts")
    control, shared, plane, terrain = _layers(folder, meta)
    order, flags, obstacles = _anchors(control, shared, plane, south)
    order = {side: keys if side in wanted else [] for side, keys in order.items()}
    needed = [key for keys in order.values() for key in keys]
    candidates = {1 << shared.slots[key]: [] for key in needed}
    open_cells = np.where(_blocked(meta, terrain, plane), 0, shared.cells)
    for bit, centre in _sites(shared, open_cells, obstacles, size):
        if bit in candidates:
            candidates[bit].append(centre)
    missing = [key for key in needed if not candidates[1 << shared.slots[key]]]
    require(not missing, f"no safe defence for {', '.join(missing)}")
    choices = []
    for key in needed:
        flag = flags[key]
        sites = candidates[1 << shared.slots[key]]
        choices.append((key, sorted(sites, key=lambda p, flag=flag: _rank(p, flag))))
    selected = _assign(sorted(choices, key=lambda item: len(item[1])), size, {})
    require(selected is not None, "no mutually clear defence")
    return meta["leaf"], {side: [(*selected[key], 0) for key in keys] for side, keys in order.items()}


def starts(folder, size):
    """Return both complete lines as snapped (x, y, 0) runs in flag number order."""
    return _plan(folder, size, SIDES)[1]


def templates(folder, size, sides):
    """Return ordinary and player Lua offers; unrequested compass directions stay empty."""
    wanted = set(sides)
    require(wanted <= set(SIDES), "unknown template side")
    leaf, lines = _plan(folder, size, wanted)
    result = {}
    for side, runs in lines.items():
        records = []
        for run in runs:
            require(grid.lattice(*run[:2]), "off-grid Basic")
            ((kind, angle, centre, _),) = route.pieces(size, side[0], run)
            records.append((kind, centre, angle))
        data = deploy.template(records)
        for suffix in ("", "_PLAYER"):
            result[f"{package.LUA}TrenchTemplates/{leaf}_TMP_{side}_000{suffix}.lua"] = data
    return result
