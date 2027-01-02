"""Offline paid firing positions for numbered campaign sectors."""

import json
import re
from collections import Counter
from math import ceil, hypot

import numpy as np

from tools.maps import fort_grid, grid, mapio, skirmish
from tools.maps.fields import deploy
from tools.twwf import package
from tools.twwf.validation import integer, label, number, require, text, unique

from . import (
    approach,
    command_grade,
    cpd,
    farmstead,
    finish,
    front,
    frontage,
    gpd,
    hamlet,
    occupancy,
    production,
    route,
    scene,
    scenery,
    sob,
    street,
    ted,
    waist,
    zones,
)
from .river import level as _water
from .ted_content import _name, fields

SIDES = ("SOUTH", "NORTH")
ARMIES = {"Allied", "German"}
EXITS = 4
AXES = 2
LAYERS = (".ted", "_CTRL.sob", "_SHARED.sob", "_SHARED.cpd")
# Only these passive models have a measured bound including stock visual scale.
# (clean radius - one cell) / max(instance scale) < 267 and 357 respectively.
BOUNDED = {"P_FARMS_HOUSE_04", "P_FARMS_BARM_00"}
# In the editor format both marker headings snap to the same diamond grid;
# a spawner sits 75 units northeast of the flag or magnet it creates.
HQ_YAW = 45.010986
SPAWNER_OFFSET = 75
# Protect the whole snapped span plus the deployment edge allowance on all sides.
# This also covers the Basic's 250-unit passability half-width and small facing error.
BANK = deploy.EDGE_MARGIN
# Engine GPD meshes that exclude the outer reserve ring (meshes 1, 2, 15, 17, 20 cover
# the reserve strip and can detour around an interior OUTSIDE row through the flanks).
IN_PLAY_MESHES = (0, 3, 13, 14, 16, 18, 19, 21)
# An interior row with more than half its playable columns marked OUTSIDE forms a wall.
OUTSIDE_ROW_LIMIT = 0.5
# Full-width river rule: >=4-cell wide channel spanning >=80% of interior width needs 3 crossings.
RIVER_MIN_WIDTH = 4
MIN_RIVER_CROSSINGS = 3
FULL_WIDTH_FRAC = 0.8
# Ignore tiny puddles (<30 cells); close crossing gaps up to 48 cells (1,920 u) with a 5-cell seal.
MIN_REACH_AREA = 30
MAX_BRIDGE_GAP = 48.0
BRIDGE_HALF_WIDTH = 2
# Crossings closer than 32 cells (1,280 u, matching 2 * approach.SPREAD) count as a single crossing.
MIN_CROSSING_GAP = 32.0
# Cap per-segment boundary samples for pairwise distance checks, and set minimum wide-river / bank sizes.
MAX_BOUNDARY_SAMPLES = 300
MIN_WIDE_FLOOR = 4
WIDE_WIDTH_DIVISOR = 8
MIN_BANK_FLOOR = 20
MIN_BANK_CAP = 200
BANK_WIDTH_DIVISOR = 3
SPLIT_SIDES = 2


def _side(point):
    require(point[1] != 0, "ambiguous side on centre line")
    return "NORTH" if point[1] > 0 else "SOUTH"


def _layers(folder, meta):
    leaf = label(meta["leaf"])
    require(re.fullmatch(r"V2_[A-Z0-9_]+", leaf), "invalid defence leaf")
    layers = _decode(folder, leaf, finish.members(folder, leaf))
    require(layers[-1].shape == tuple(meta["shape"]), "different defence shape")
    return layers


def _decode(folder, leaf, data):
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
        and shared.cells.shape == plane.movement.T.shape == terrain.shape
        and np.array_equal(plane.elevations, terrain.heights[ted.BASE] * ted.STEP),
        "different defence frames or elevations",
    )
    return control, shared, plane, terrain


def _saved_radius(kind, item):
    if kind not in BOUNDED or kind not in farmstead.MODELS:
        return frontage.COMMAND
    header = fields(scene._child(item, scenery.HEADER))
    require(set(header) == {3, 30, 32} and _name(header[32]) == "HUMANPLAYER", "unverified decoration")
    scenery.uid(item)
    # _instance rejects non-positive or non-finite scales and returns
    # the largest component. A tilted or offset model has no proven XY bound.
    scale = farmstead._instance(item)
    require(scale is not None, "unverified decoration transform")
    actor, name, _ = scenery.components(item)
    require(fields(actor)[6] == fields(name)[4], "inconsistent saved scales")
    return max(BANK, frontage.COMMAND * scale + cpd.CELL_SIZE)


def _blocked(terrain, plane, water, meta=None, *, structure_floor=frontage.COMMAND):
    # CPD is column-major. Brush context can persist independently of movement.
    blocked = plane.primary[:, :, 1:4].any(axis=2).T
    blocked |= plane.elevations <= water
    for layer in (ted.BASE, ted.BASE + 1):
        blocked |= terrain.layers[layer, ted.SURFACE] != production.SURFACE
    props = unique((uid, (xyz, item)) for uid, xyz, item, _ in scene._props(terrain))
    buildings = {}
    if meta is not None:
        require(len(props) == meta["n_props_written"], "different scenery inventory")
        buildings = unique((r["uid"], r) for group in meta.get("settlements", []) for r in group["placed"])
        require(buildings.keys() <= props.keys(), "missing building")
    for uid, (xyz, item) in props.items():
        kind = _name(fields(scene._child(item, scenery.HEADER))[3])
        # Buffer individual props even outside blocked woods. A clean build
        # has exact placement records; exports have only the pinned TED.
        if uid in buildings:
            record = buildings[uid]
            require(tuple(record["xyz"]) == xyz and record["object"] == kind, "different building")
            radius = max(BANK, number(record["radius"]))
        elif kind.startswith(("P_TREE_", "FX_", "P_ROCK_ROCK_", "P_TELEPHONE_POLE_")):
            radius = BANK
        else:
            radius = max(structure_floor, _saved_radius(kind, item)) if meta is None else frontage.COMMAND
        hamlet.reserve(blocked, xyz[:2], radius)
    return blocked


def _check_anchor(shared, plane, xy, region):
    (left, bottom), (right, top) = shared.doc["bounds"]
    require(left <= xy[0] < right and bottom <= xy[1] < top, "anchor outside playable bounds")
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
    return armies, {armies[_side(xy)]: xy for xy in markers.values()}


def _anchors(control, shared, plane, count, expected_hqs=None):
    bits, ownership = waist._claims(shared)
    armies, hqs = _commands(control, shared, plane, bits)
    if expected_hqs is not None:
        require(hqs == expected_hqs, "wrong command position or army")
    obstacles = [(xy, deploy.COMMAND_MARGIN) for xy in hqs.values()]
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
    return order, hqs, flags, obstacles + _entrances(shared, plane, bits, armies)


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
    _check_outside_rows(plane)
    order, hqs, flags, obstacles = _anchors(control, shared, plane, south)
    _check_river_crossings(terrain, plane, [*hqs.values(), *flags.values()])
    order = {side: keys if side in wanted else [] for side, keys in order.items()}
    needed = [key for keys in order.values() for key in keys]
    candidates = {1 << shared.slots[key]: [] for key in needed}
    blocked = _blocked(terrain, plane, number(meta["water_plane_u"], -1e7), meta)
    open_cells = np.where(blocked, 0, shared.cells)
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
    return _templates(leaf, lines, size)


def _templates(leaf, lines, size):
    result = {}
    for side, runs in lines.items():
        records = []
        for run in runs:
            require(grid.lattice(*run[:2]), "off-grid Basic")
            ((kind, angle, centre, _),) = route.pieces(size, side[0], run)
            suffix, heading = deploy.FACING[side[0]][0]
            require((kind, centre, angle) == (fort_grid.BASE + suffix, run[:2], heading), "wrong Basic heading")
            records.append((kind, centre, angle))
        data = deploy.template(records)
        for suffix in ("", "_PLAYER"):
            result[f"{package.LUA}TrenchTemplates/{leaf}_TMP_{side}_000{suffix}.lua"] = data
    return result


def _point(pair):
    require(isinstance(pair, list) and len(pair) == AXES, "expected [x,y]")
    return tuple(integer(v, -10_000_000, 10_000_000) for v in pair)


def _request(spec, size):
    require(integer(size) == fort_grid.PERIOD[0], "unexpected Basic span")
    require(isinstance(spec, dict) and spec.keys() == {"leaf", "home", "away", "starts"}, "defence specification")
    require(re.fullmatch(r"V2_[A-Z0-9_]+", label(spec["leaf"])), "invalid defence leaf")
    hqs = {"Allied": _point(spec["home"]), "German": _point(spec["away"])}
    starts = spec["starts"]
    require(isinstance(starts, dict) and starts.keys() == set(SIDES), "defence directions")
    require(all(isinstance(line, list) and len(line) in (0, 2, 3) for line in starts.values()), "defence count")
    lines = {side: [_point(p) for p in starts[side]] for side in SIDES}
    counts = {len(line) for line in lines.values() if line}
    require(len(counts) == 1, "need at least one complete direction")
    return hqs, lines, counts.pop()


def _art(folder, raw, leaf):
    pins = json.loads(raw, object_pairs_hook=unique)
    inventory = {leaf + suffix for suffix in (*LAYERS, ".tga", "_SHARED.gpd")}
    require(isinstance(pins, dict) and pins.keys() == inventory, "defence layers")
    require(all(re.fullmatch("[a-f0-9]{64}", label(pin)) for pin in pins.values()), "layer digest")
    return route.art(folder, pins)


def _headings(layer):
    # Follow parse_sob's parent-then-child order; the XML stores child transforms
    # inside the spawner before the spawner's own transform.
    objects = layer.doc["objects"]
    parents = {o["id"]: o for o in objects if o["type"] == "SPAWNER"}
    nodes = layer.root.findall('.//Chunk[@Name="125"]')
    ordered = [node for obj in nodes for node in (obj, *obj.findall('.//Chunk[@Name="SPAWNER_OBJECT_CHUNK"]'))]
    for obj, node in zip(objects, ordered, strict=True):
        child = obj["parent"] is not None
        tag = "SPAWNER_OBJECT_COMPONENT_CHUNK" if child else "141"
        facing = text(node, f'Chunk[@Name="{tag}"]/Chunk/MicroChunk[@Name="FACING_DATAPACK_CHUNK"]/Facing')
        hq = obj["type"] == skirmish.MARKER
        require(skirmish.vector(facing) == [0, 0, HQ_YAW if hq else 0], "wrong anchor heading")
        if hq:
            require(obj["faction"] == "HUMANPLAYER", "wrong marker faction")
        if child:
            if obj["type"] != skirmish.MAGNET:
                require(obj["name"] == obj["type"] + "_000", "inconsistent flag name")
            parent = parents[obj["parent"]]
            faction = "ENVIRONMENTPLAYER" if obj["type"] == skirmish.MAGNET else "ENEMYPLAYER"
            require(parent["faction"] == faction and obj["faction"] is None, "wrong spawner faction")
            require(tuple(parent["xyz"][:2]) == tuple(v + SPAWNER_OFFSET for v in obj["xyz"][:2]), "moved spawner")


def _lane(shared, plane, start, lane, water):
    dx, dy, bit = lane
    (left, bottom), (right, top) = shared.doc["bounds"]
    x, y = start
    require(left <= x < right and bottom <= y < top, "entrance outside playable bounds")

    def inside(x, y):
        return left <= x < right and bottom <= y < top

    def reserved(x, y):
        i, j = zones.cell(plane.movement.shape, (x, y))
        value = plane.primary[i, j, cpd.RESERVE_LANE]
        require(value in (0, cpd.RESERVE), "invalid arrival reserve")
        return value

    step = dx * cpd.CELL_SIZE, dy * cpd.CELL_SIZE
    for x, y, inward in zones.lane(start, step, inside, reserved):
        if not inward:
            require(reserved(x, y), "disconnected reserve")
            continue
        i, j = zones.cell(plane.movement.shape, (x, y))
        require(shared.cells[j, i] == bit and plane.elevations[j, i] > water, "wrong arrival territory or water")
        require(not plane.movement[i, j] and not plane.primary[i, j, 3], "blocked arrival lane")
        yield (x, y), BANK


def _lanes(shared, plane, order, water):
    magnets = unique((o["name"], tuple(o["xyz"][:2])) for o in shared.doc["objects"] if o["type"] == skirmish.MAGNET)
    for code, (role, dx, dy) in front.LANES.items():
        name = f"{skirmish.MAGNET}_{code}"
        require(name in magnets, "missing named entrance")
        x, y = magnets[name]
        side = "SOUTH" if role in "SAB" else "NORTH"
        west = code in {"000", "003", "006", "008"}
        require(_side((x, y)) == side and (x < 0 if west else x > 0), "wrong entrance side")
        region = order[side][0 if west else -1]
        if dy:
            region = region[:-2] + "Home"
        yield from _lane(shared, plane, (x, y), (dx, dy, 1 << shared.slots[region]), water)


def _pads(shared, plane, water, hqs, flags):
    for xy in flags.values():
        i, j = zones.cell(plane.movement.shape, xy)
        require(plane.elevations[j, i] > water, "submerged flag")
    for army, (x, y) in hqs.items():
        for dx in range(-fort_grid.PERIOD[0], fort_grid.PERIOD[0] + 1, cpd.CELL_SIZE):
            _check_anchor(shared, plane, (x + dx, y), f"Capturable_Region_{army}_Home")
            i, j = zones.cell(plane.movement.shape, (x + dx, y))
            require(plane.elevations[j, i] > water, "submerged command")


def _offers(lines, order, slots, sites, size):
    selected = []
    runs = {}
    for side, line in lines.items():
        runs[side] = []
        if not line:
            continue
        for point, region in zip(line, order[side], strict=True):
            require((1 << slots[region], point) in sites, f"unsafe or misplaced Basic for {region}")
            require(all(_separate(point, other, size) for other in selected), "overlapping defence")
            selected.append(point)
            runs[side].append((*point, 0))
    return runs


def _check_outside_rows(plane):
    out = (plane.movement.T & cpd.OUTSIDE) != 0
    ys, xs = np.nonzero(~out)
    require(ys.size > 0, "no playable cells")
    y0, y1, x0, x1 = int(ys.min()), int(ys.max()), int(xs.min()), int(xs.max())
    bad = np.flatnonzero(out[y0 : y1 + 1, x0 : x1 + 1].mean(axis=1) > OUTSIDE_ROW_LIMIT)
    if bad.size:
        raise ValueError(f"interior OUTSIDE row across play area: {int(bad[0]) + y0}")


def _check_navigation_meshes(nav_bytes, shape, sites):
    nav = gpd.Navigation(nav_bytes)
    cells = [zones.cell(shape, xy) for xy in sites]
    for mesh_id in IN_PLAY_MESHES:
        require(mesh_id in nav.meshes, f"missing in-play mesh {mesh_id}")
        mask = occupancy.coverage(nav.meshes[mesh_id], shape)
        require(street.connected(mask, cells), f"in-play mesh {mesh_id} disconnects HQs or flags")


def _line_samples(p0, p1):
    steps = max(1, int(hypot(p1[0] - p0[0], p1[1] - p0[1]) * 2))
    rs = np.rint(np.linspace(p0[0], p1[0], steps + 1)).astype(int)
    cs = np.rint(np.linspace(p0[1], p1[1], steps + 1)).astype(int)
    return rs, cs


def _draw_bridge(mask, p0, p1):
    rows, cols = mask.shape
    rs, cs = _line_samples(p0, p1)
    span = range(-BRIDGE_HALF_WIDTH, BRIDGE_HALF_WIDTH + 1)
    for dr in span:
        for dc in span:
            mask[np.clip(rs + dr, 0, rows - 1), np.clip(cs + dc, 0, cols - 1)] = True


def _chord_clear(wlbl, p0, p1, ci, cj):
    rs, cs = _line_samples(p0, p1)
    vals = wlbl[rs, cs]
    return bool(np.all((vals == 0) | (vals == ci) | (vals == cj)))


def _close_water_gaps(water, pit):
    wlbl, winfo = street.label_components(water, eight=True)
    segs = [
        (cid, r0, r1, c0, c1)
        for cid, (area, r0, r1, c0, c1) in enumerate(winfo, 1)
        if area >= MIN_REACH_AREA and (pit[r0 : r1 + 1, c0 : c1 + 1] & (wlbl[r0 : r1 + 1, c0 : c1 + 1] == cid)).any()
    ]
    boundary = water & ~(
        np.pad(water[1:, :], ((0, 1), (0, 0)))
        & np.pad(water[:-1, :], ((1, 0), (0, 0)))
        & np.pad(water[:, 1:], ((0, 0), (0, 1)))
        & np.pad(water[:, :-1], ((0, 0), (1, 0)))
    )
    points = {}
    for cid, r0, r1, c0, c1 in segs:
        cy, cx = np.nonzero((wlbl[r0 : r1 + 1, c0 : c1 + 1] == cid) & boundary[r0 : r1 + 1, c0 : c1 + 1])
        cy, cx = cy + r0, cx + c0
        if len(cy) > MAX_BOUNDARY_SAMPLES:
            step = len(cy) // MAX_BOUNDARY_SAMPLES
            cy, cx = cy[::step], cx[::step]
        points[cid] = (cy, cx)
    closed = np.zeros_like(water)
    for cid, *_ in segs:
        closed |= wlbl == cid
    for i, seg_i in enumerate(segs):
        ci = seg_i[0]
        yi, xi = points[ci]
        for seg_j in segs[i + 1 :]:
            cj = seg_j[0]
            yj, xj = points[cj]
            d2 = (yi[:, None] - yj[None, :]) ** 2 + (xi[:, None] - xj[None, :]) ** 2
            idx = int(np.argmin(d2))
            if float(d2.flat[idx]) <= MAX_BRIDGE_GAP * MAX_BRIDGE_GAP:
                ia, ib = divmod(idx, len(yj))
                p0, p1 = (int(yi[ia]), int(xi[ia])), (int(yj[ib]), int(xj[ib]))
                if _chord_clear(wlbl, p0, p1, ci, cj):
                    _draw_bridge(closed, p0, p1)
    return closed


def _adjacent_banks(gap_lbl, walk_lbl, gid, box, valid_banks):
    rows, cols = walk_lbl.shape
    r0, r1, c0, c1 = box
    rs0, rs1 = max(0, r0 - 1), min(rows, r1 + 2)
    cs0, cs1 = max(0, c0 - 1), min(cols, c1 + 2)
    sub = gap_lbl[rs0:rs1, cs0:cs1] == gid
    nbr = np.zeros_like(sub)
    nbr[1:, :] |= sub[:-1, :]
    nbr[:-1, :] |= sub[1:, :]
    nbr[:, 1:] |= sub[:, :-1]
    nbr[:, :-1] |= sub[:, 1:]
    nbr &= ~sub
    return {int(v) for v in np.unique(walk_lbl[rs0:rs1, cs0:cs1][nbr]) if int(v) in valid_banks}


def _separate_crossings(points):
    clusters = []
    for mr, mc in sorted(points, key=lambda pt: pt[1]):
        group = next((cl for cl in clusters if any(hypot(mr - r, mc - c) < MIN_CROSSING_GAP for r, c in cl)), None)
        if group is None:
            clusters.append([(mr, mc)])
        else:
            group.append((mr, mc))
    return len(clusters)


def _count_passable_crossings(gap_passable, walk_lbl, valid_banks):
    gap_lbl, gap_info = street.label_components(gap_passable, eight=False)
    crossings = []
    for gid, (_, r0, r1, c0, c1) in enumerate(gap_info, 1):
        if len(_adjacent_banks(gap_lbl, walk_lbl, gid, (r0, r1, c0, c1), valid_banks)) >= SPLIT_SIDES:
            gy, gx = np.nonzero(gap_lbl[r0 : r1 + 1, c0 : c1 + 1] == gid)
            crossings.append((r0 + float(gy.mean()), c0 + float(gx.mean())))
    return _separate_crossings(crossings)


MIN_TANK_BANK_FLOOR = 4
TANK_BANK_DIVISOR = 4


def river_crossings(terrain, plane, sites, occ=None):
    """Detect full-width rivers and measure passable and 11-wide tank crossings."""
    mv = plane.movement.T
    res = plane.primary[:, :, cpd.RESERVE_LANE].T != 0
    in_play = ((mv & cpd.OUTSIDE) == 0) & ~res
    pit = (mv & cpd.PIT) != 0
    empty_mask = np.zeros_like(in_play)
    if not (pit & in_play).any() or min(mv.shape) < RIVER_MIN_WIDTH:
        return {"has_full_width_river": False, "crossings": 0, "tank_crossings": 0, "crossing_mask": empty_mask}
    water = (pit | (terrain.layers[37, ted.SURFACE] == production.WATER)) & in_play
    w4_core = np.lib.stride_tricks.sliding_window_view(water, (RIVER_MIN_WIDTH, RIVER_MIN_WIDTH)).all(axis=(2, 3))
    if not w4_core.any():
        return {"has_full_width_river": False, "crossings": 0, "tank_crossings": 0, "crossing_mask": empty_mask}
    w4_mask = np.zeros_like(water)
    w4_mask[: -(RIVER_MIN_WIDTH - 1), : -(RIVER_MIN_WIDTH - 1)] = w4_core
    row_widths = in_play.sum(axis=1)
    interior_w = int(np.median(row_widths[row_widths > 0])) if (row_widths > 0).any() else 0
    closed = _close_water_gaps(water, pit)
    cl_lbl, cl_info = street.label_components(closed, eight=True)
    site_rcs = [zones.cell(plane.movement.shape, xy)[::-1] for xy in sites]
    passable = in_play & ((mv & cpd.MOVEMENT) == 0)
    if occ is not None:
        passable = passable & ~occ
    tank_passable = street.erode(passable, approach.ARMOUR)
    min_wide = max(MIN_WIDE_FLOOR, interior_w // WIDE_WIDTH_DIVISOR)
    min_bank = min(MIN_BANK_CAP, max(MIN_BANK_FLOOR, interior_w // BANK_WIDTH_DIVISOR))

    has_river = False
    min_crossings = None
    min_tank = None
    crossing_mask = np.zeros_like(in_play)
    for rcid, (_, _, _, c0, c1) in enumerate(cl_info, 1):
        comp_mask = cl_lbl == rcid
        if (c1 - c0 + 1) < FULL_WIDTH_FRAC * interior_w or int((comp_mask & w4_mask).sum()) < min_wide:
            continue
        walk_lbl, walk_info = street.label_components(passable & ~comp_mask, eight=False)
        if len({int(walk_lbl[r, c]) for r, c in site_rcs} - {0}) < SPLIT_SIDES:
            continue
        has_river = True
        valid_banks = {cid for cid, st in enumerate(walk_info, 1) if st[0] >= min_bank}
        gap_pass = comp_mask & ~water & passable
        crossing_mask |= gap_pass
        cnt = _count_passable_crossings(gap_pass, walk_lbl, valid_banks)
        t_lbl, t_info = street.label_components(tank_passable & ~comp_mask, eight=False)
        t_valid = {
            cid for cid, st in enumerate(t_info, 1) if st[0] >= max(MIN_TANK_BANK_FLOOR, min_bank // TANK_BANK_DIVISOR)
        }
        t_cnt = _count_passable_crossings(comp_mask & ~water & tank_passable, t_lbl, t_valid)
        min_crossings = cnt if min_crossings is None else min(min_crossings, cnt)
        min_tank = t_cnt if min_tank is None else min(min_tank, t_cnt)
    return {
        "has_full_width_river": has_river,
        "crossings": 0 if min_crossings is None else min_crossings,
        "tank_crossings": 0 if min_tank is None else min_tank,
        "crossing_mask": crossing_mask,
    }


def _check_river_crossings(terrain, plane, sites):
    info = river_crossings(terrain, plane, sites)
    if info["has_full_width_river"]:
        require(
            info["crossings"] >= MIN_RIVER_CROSSINGS,
            f"full-width river has only {info['crossings']} separate crossings",
        )


def baked(folder, raw, spec, size):
    """Check a pinned campaign export and return its six assets and four paid template files."""
    hqs, lines, count = _request(spec, size)
    leaf = spec["leaf"]
    assets = _art(folder, raw, leaf)
    data = {leaf + suffix: assets[mapio.asset(leaf + suffix)] for suffix in LAYERS}
    control, shared, plane, terrain = _decode(folder, leaf, data)
    _check_outside_rows(plane)
    order, hqs, flags, obstacles = _anchors(control, shared, plane, count, hqs)
    sites_xy = [*hqs.values(), *flags.values()]
    _check_navigation_meshes(assets[mapio.asset(leaf + "_SHARED.gpd")], plane.movement.shape, sites_xy)
    _check_river_crossings(terrain, plane, sites_xy)
    _headings(control)
    _headings(shared)
    water = _water(terrain)
    _pads(shared, plane, water, hqs, flags)
    obstacles.extend(_lanes(shared, plane, order, water))
    # Only a new tile has no inherited buildings. On advances the TED cannot
    # distinguish them from fresh placements, so keep the clean fallback too.
    floor = BANK if re.findall(r"_D([0-9]+)(?=_)", leaf) == ["0"] else frontage.COMMAND
    blocked = _blocked(terrain, plane, water, structure_floor=floor)
    ground = np.where(blocked, 0, shared.cells)
    sites = set(_sites(shared, ground, obstacles, size))
    return assets | _templates(leaf, _offers(lines, order, shared.slots, sites, size), size)
