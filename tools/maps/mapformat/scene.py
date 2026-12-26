"""Move a shared strip's TED props and splines without importing the old field's new end."""

import struct
from dataclasses import dataclass
from itertools import pairwise
from math import dist, isfinite

from tools.twwf.validation import integer, require, unique

from . import bends, transition
from . import ted_container as chunks
from .cpd import CELL_SIZE
from .ted import BASE, STEP, Terrain
from .ted_content import fields
from .zones import cell

XYZ = struct.Struct("<3f")
POINT = struct.Struct("<BBfff")
WIDTH = struct.Struct("<BBf")
UINT = struct.Struct("<I")
# In a TED object component, tag 4014671577 contains the editor transform.
TRANSFORM = 4014671577
MIN_KNOTS = 2
TAPER = 1800
MAX_WIDTH_STEP = 0.05
DECAL = 256
OBJECT, COMPONENT = 125, 141


def _child(node, key):
    matches = [child for child in node[1] if child[0] == key]
    require(len(matches) == 1, f"expected one TED child {key}")
    return matches[0][1]


def _replace(node, key, replacement):
    _child(node, key)
    return node[0], [(k, replacement if k == key else v) for k, v in node[1]]


def play_rectangle(grid, bounds):
    """Keep stock rounding, but never let the editor restore a longer rear."""
    # The editor takes its rectangle from TED 1/259, even when both SOBs
    # prescribe a shorter field. Tags 5 and 6 are opposite XYZ corners.
    raw = _child(grid, 259)
    require(isinstance(raw, bytes), "expected a TED play rectangle")
    parts = fields(raw)
    require(list(parts) == [5, 6, 7] and all(len(v) == XYZ.size for v in parts.values()), "unknown TED rectangle")
    low, high = (XYZ.unpack(parts[k]) for k in (5, 6))
    x, y, z = high
    require(x > 0 and y > 0 and isfinite(x + y) and z == 0 and low == (-x, -y, 0), "invalid TED corners")
    (left, bottom), (right, top) = bounds
    require(right > 0 and top > 0 and (left, bottom) == (-right, -top), "invalid play rectangle")
    if max(abs(right - x), abs(top - y)) <= CELL_SIZE / 2:
        return grid
    require(right == x and top < y, "cannot widen or move the TED play rectangle")
    for key, edge in ((5, bottom), (6, top)):
        parts[key] = parts[key][:4] + struct.pack("<f", edge) + parts[key][8:]
    return _replace(grid, 259, b"".join(bytes((tag, len(v))) + v for tag, v in parts.items()))


def without_parent_decals(repainted, style):
    """Remove only an unchanged template decal layer from a freshly generated battlefield."""
    require(repainted.shape == style.shape, "different terrain shapes")
    groups = list(repainted.groups)
    grid = chunks.tree(*groups[1])
    block = (257, _child(grid, 257))
    parent = (257, _child(chunks.tree(*style.groups[1]), 257))
    # Generation imports only ground rasters at a join. Tag 16 still holds the
    # style donor's old decal meshes in donor coordinates, not the copied end.
    placements = _child(block, 16)
    require(placements == _child(parent, 16), "unexpected decal changes")
    require(
        placements == b"" or (isinstance(placements, list) and all(k == DECAL for k, _ in placements)),
        "unknown decal format",
    )
    # Use the stock empty leaf (20x25 maps 04-06); retain the tag 15 palette.
    groups[1] = chunks.streams(_replace(grid, 257, _replace(block, 16, b"")[1]))
    data = chunks.encode(groups)
    require(Terrain(data).groups == tuple(groups), "decal readback")
    return data


def _field(data, key, value):
    table = fields(data)
    require(key in table and len(table[key]) == len(value), "bad scene field")
    table[key] = value
    return b"".join(bytes([k, len(v)]) + v for k, v in table.items())


def _props(layer):
    root = chunks.tree(*layer.groups[2])
    for item in root[1]:
        require(item[0] == OBJECT, "unexpected scene item")
        (uid,) = UINT.unpack(fields(_child(item, 126))[30])
        transforms = [
            child for child in item[1] if child[0] == COMPONENT and any(tag == TRANSFORM for tag, _ in child[1])
        ]
        require(len(transforms) == 1, "ambiguous transform")
        component = transforms[0]
        raw = _child(component, TRANSFORM)
        x, y, z = XYZ.unpack(fields(raw)[0])
        require(all(map(isfinite, (x, y, z))), "nonfinite prop")
        yield uid, (x, y, z), item, component


def _move(item, component, xyz):
    pos = _field(_child(component, TRANSFORM), 0, XYZ.pack(*xyz))
    change = _replace(component, TRANSFORM, pos)
    return item[0], [change if entry is component else entry for entry in item[1]]


@dataclass(frozen=True)
class Join:
    """World coordinates. No X shift. Positive advance goes north."""

    south: int
    start: int
    stop: int
    resume: int
    offset: int

    @classmethod
    def for_grid(cls, rows, spec):
        """Convert the shared interval and transition from raster edges to world coordinates."""

        def world(row):
            return (row - rows // 2) * CELL_SIZE

        stop = rows - spec["rim"]
        return cls(
            world(0), world(stop - spec["shift"]), world(stop), world(spec["resume"]), spec["extra_rows"] * CELL_SIZE
        )

    @property
    def shift(self):
        """Return the distance subtracted from surviving northings."""
        return self.stop - self.start

    def move(self, y):
        """Stretch the new approach only, leaving the far end in place."""
        if y >= self.resume:
            return y
        return self.start + (y - self.start - self.offset) * (self.resume - self.start) / (
            self.resume - self.start - self.offset
        )


def _scenery(old, new, join, elevation):
    items = []
    for uid, (x, y, z), item, component in _props(old):
        if join.south <= y - join.shift < join.start:
            items.append((uid, _move(item, component, (x, y - join.shift, z))))
    for uid, (x, y, _z), item, component in _props(new):
        if y >= join.start + join.offset:
            if y < join.resume:
                target = join.move(y)
                items.append((uid, _move(item, component, (x, target, elevation(x, target)))))
            else:
                items.append((uid, item))
    return chunks.streams((140, list(unique(items).values())))


def knots(path):
    """Read one width per path vertex; keep coincident vertices and reject corrupt counts."""
    (count,) = UINT.unpack(fields(_child(path, 257))[6])
    points = list(POINT.iter_unpack(_child(path, 258)))
    widths = list(WIDTH.iter_unpack(_child(path, 260)))
    require(len(widths) == len(points) == count >= MIN_KNOTS, "spline count mismatch")
    require(all((k, n) == (7, XYZ.size) for k, n, *_ in points), "bad spline vertex")
    require(all((k, n) == (8, UINT.size) for k, n, _ in widths), "bad spline width")
    result = [(*p[2:], w[-1]) for p, w in zip(points, widths, strict=True)]
    require(all(all(map(isfinite, r)) for r in result), "nonfinite spline")
    return result


def _spline(node, points):
    require(len(points) >= MIN_KNOTS, "short spline")
    header = _field(_child(node, 257), 6, UINT.pack(len(points)))
    result = _replace(node, 257, header)
    result = _replace(result, 258, b"".join(POINT.pack(7, XYZ.size, *p[:3]) for p in points))
    return _replace(result, 260, b"".join(WIDTH.pack(8, UINT.size, p[3]) for p in points))


def clip(points, low, high):
    """Clip line segments, interpolating width and Z at the two cuts. Never bridge a gap."""
    result = []
    for p, q in pairwise(points):
        if min(p[1], q[1]) > high or max(p[1], q[1]) < low:
            continue
        a, b = p, q
        if p[1] != q[1]:

            def at(r, p=p, q=q):
                y = max(low, min(r[1], high))
                if y == r[1]:
                    return r
                t = (y - p[1]) / (q[1] - p[1])
                return tuple(u + t * (v - u) for u, v in zip(p, q, strict=True))

            a, b = at(p), at(q)
        if a == b:
            continue
        require(not result or result[-1] == a, "disconnected spline")
        if not result:
            result.append(a)
        result.append(b)
    return result


def _continuation(path, join, tip, elevation, source):
    points = knots(path)
    edge = join.start + join.offset
    require(dist(tip[:2], (points[0][0], points[0][1] - join.offset)) < CELL_SIZE, "road mouth mismatch")
    require(max(p[1] for p in points) == points[-1][1] == join.resume, "approach must end at the join")
    points = clip(points, edge, join.resume)
    require(points and points[0][1] == edge, "short approach")
    width = points[0][-1] if source is None else tip[-1]
    if source is not None:
        require(fields(_child(source, 257))[19] == fields(_child(path, 257))[19], "different road texture")
        require(width > 0 and all(p[3] > 0 for p in points), "road width")
    moved = [(*tip[:3], width)]
    for x, y, _z, local_width in points[1:]:
        w = local_width
        north = join.move(y)
        if source is not None:
            w = width + (w - width) * min(1, (north - tip[1]) / TAPER)
        moved.append((x, north, elevation(x, north), w))
    if source is not None:
        require(abs(moved[1][3] - width) <= width * MAX_WIDTH_STEP, "road width step")
    return moved


def _extend(marks, road, join, elevation):
    # The stock wheel ruts face south. Keep their lateral separation and
    # continue them along the new bend, leaving every old knot untouched.
    x, y, _, w = marks[0]
    length = 1600  # one trench-grid period past the join, then the old wheel marks fade out
    tail = clip(road, y, y + length)
    require(tail and tail[-1][1] == y + length, "short track")
    dx = x - tail[0][0]
    require(y == join.start and abs(dx) <= tail[0][3] / 2 and 0 < w < tail[0][3], "track mouth")
    return [(u + dx, v, elevation(u + dx, v), w) for u, v, _, _ in reversed(tail[1:])] + marks


def _aligned(old, new, crossings, join, elevation):
    copied, links = crossings
    # A surveyed continuation is already in the correct frame. Either end
    # may touch the seam. Preserve the authored order (and texture direction).
    extras = []
    open_ends = {(i, k) for i, road in copied.items() for k in (0, -1) if road[k][1] == join.start}
    for i, node in enumerate(new):
        run = clip(knots(node), join.start, -join.south)
        if not run:
            require(i not in links, "missing continuation")
            continue
        for j, (x, y, _, w) in enumerate(run):
            if y < join.resume:
                run[j] = (x, y, elevation(x, y), w)
        ends = [k for k in (0, -1) if run[k][1] == join.start]
        require(len(ends) == int(i in links), "unpaired crossing")
        if ends:
            k = ends[0]
            target = links[i]
            choices = [(t, h) for t, h in open_ends if t == target]
            require(len(choices) == 1, "ambiguous inherited mouth")
            t, h = choices[0]
            open_ends.remove((t, h))
            tip = copied[t][h]
            require(dist(tip[:2], run[k][:2]) < CELL_SIZE and tip[-1] == run[k][-1] > 0, "road mouth mismatch")
            require(fields(_child(old[t], 257))[19] == fields(_child(node, 257))[19], "different road texture")
            run[k] = tip
        extras.append(_spline(node, run))
    require(not open_ends, "unfinished road")
    return extras


def _roads(old, new, join, recipe, elevation):
    spec, raw = recipe
    links = unique((integer(n), integer(m)) for n, m in spec["roads"])
    tracks = spec.get("tracks")
    copied = {}
    for i, node in enumerate(old):
        run = clip(knots(node), join.south + join.shift, join.stop)
        if run:
            copied[i] = [(x, y - join.shift, z, w) for x, y, z, w in run]
    require(copied, "missing inherited roads")
    extras = []
    require(links.keys() <= set(range(len(new))), "unknown approach")
    mouths = {}
    if not join.offset:
        require(not tracks, "unexpected track extension")
        extras = _aligned(old, new, (copied, links), join, elevation)
    else:
        for i, node in enumerate(new):
            if i in links:
                target = links[i]
                require(target in copied, "missing inherited road mouth")
                source = old[target] if tracks is not None else None
                mouths[i] = _continuation(node, join, copied[target][-1], elevation, source)
                extras.append(_spline(node, mouths[i]))
            else:
                ys = [p[1] for p in knots(node)]
                if max(ys) > join.start + join.offset:
                    require(min(ys) >= join.resume, "unpaired crossing")
                    extras.append(node)
    require(extras, "missing new roads")
    if tracks is not None:
        for i, k in unique((integer(n), integer(m)) for n, m in tracks).items():
            require(i in copied and k in mouths and i not in links.values(), "missing track")
            copied[i] = _extend(copied[i], mouths[k], join, elevation)
    if raw is not None:
        lines = [knots(node) for node in extras]
        ends = [road[k] for road in copied.values() for k in (0, -1) if not join.offset and road[k][1] == join.start]
        keep = bends.finish(lines, spec["routes"], raw, elevation, mouths=ends)
        extras = [_spline(extras[i], lines[i]) for i in keep]
    return [_spline(old[i], points) for i, points in copied.items()] + extras


def splines(terrain):
    """Read the ordered path nodes without rewriting the enclosing TED group."""
    return _paths(terrain)[1]


def _paths(terrain):
    grid = chunks.tree(*terrain.groups[1])
    return grid, _child((257, _child(grid, 257)), 9)


def reverse_paint(field):
    """Reflect the rasters and path network together for a north-only colour probe. Not a game file."""
    mirrored = Terrain(field._build({key: values[::-1] for key, values in field.layers.items()}))
    grid, roads = _paths(mirrored)
    paths = [_spline(node, [(x, -y, z, w) for x, y, z, w in knots(node)]) for node in roads]
    groups = list(mirrored.groups)
    groups[1] = chunks.streams(_replace(grid, 257, _replace((257, _child(grid, 257)), 9, paths)[1]))
    return chunks.encode(groups)


def advance(old, base, spec, survey=None):
    """Join a surveyed continuation directly or extend an earlier overlap by whole rows."""
    rows = old.shape[0]
    require(base.shape == old.shape and base.palette == old.palette, "incompatible ground")
    require(
        isinstance(spec, dict)
        and spec.keys() - {"tracks", "routes"} == {"rim", "shift", "resume", "extra_rows", "roads"},
        "scene recipe",
    )
    require(
        (survey is not None) == ("routes" in spec) and (survey is None or isinstance(spec["routes"], dict)),
        "survey road plan",
    )
    rim = integer(spec["rim"], 1, rows // 2)
    shift = integer(spec["shift"], rim + 1, rows - 2 * rim - 1)
    stop = rows - rim - shift
    resume = integer(spec["resume"], stop + 1, rows - rim - 1)
    # Find the original join from the length of the common suffix supplied by the recipe.
    offset = integer(spec["extra_rows"], 0, shift - 1)
    if offset == 0:
        field = Terrain(base.with_shared_end(old, rim=rim, shift=shift, resume=resume))
    else:
        delta = shift - offset
        for key, grid in old.layers.items():
            require(
                grid[rim + delta : rows - rim].tobytes() == base.layers[key][rim : stop + offset].tobytes(),
                "wrong shared end",
            )
        field = Terrain(base.reframe(offset=offset, seam=stop, resume=resume))

    if survey is not None:
        require(isinstance(spec.get("tracks"), list), "missing track plan")
        field = transition.join(field, *survey[:2], stop - 1, resume)
    join = Join.for_grid(rows, spec)

    def altitude(x, y):
        i, j = cell(field.shape[::-1], (x, y))
        return float(field.heights[BASE][j, i]) * STEP

    grid, roads = _paths(field)
    paths = _roads(
        splines(old),
        roads,
        join,
        (spec, survey[2] if survey is not None else None),
        altitude,
    )
    groups = list(field.groups)
    groups[1] = chunks.streams(_replace(grid, 257, _replace((257, _child(grid, 257)), 9, paths)[1]))
    groups[2] = _scenery(old, field, join, altitude)
    data = chunks.encode(groups)
    require(Terrain(data).groups == tuple(groups), "scene readback")
    return data
