"""Move a shared strip's TED props and splines without importing the old field's new end."""

import struct
from dataclasses import dataclass
from itertools import pairwise
from math import dist, isfinite

from tools.twwf.validation import integer, require, unique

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
OBJECT, COMPONENT = 125, 141


def _child(node, key):
    matches = [child for child in node[1] if child[0] == key]
    require(len(matches) == 1, f"expected one TED child {key}")
    return matches[0][1]


def _replace(node, key, replacement):
    _child(node, key)
    return node[0], [(k, replacement if k == key else v) for k, v in node[1]]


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


def _roads(old, new, join, links, elevation):
    copied = []
    tips = {}
    for i, node in enumerate(old):
        run = clip(knots(node), join.south + join.shift, join.stop)
        if run:
            shifted = [(x, y - join.shift, z, w) for x, y, z, w in run]
            copied.append(_spline(node, shifted))
            tips[i] = shifted[-1][:3]
    require(copied, "missing inherited roads")
    extras = []
    require(links.keys() <= set(range(len(new))), "unknown approach")
    edge = join.start + join.offset
    for i, node in enumerate(new):
        points = knots(node)
        low, high = min(p[1] for p in points), max(p[1] for p in points)
        if i in links:
            require(links[i] in tips, "missing inherited road mouth")
            tip = tips[links[i]]
            require(dist(tip[:2], (points[0][0], points[0][1] - join.offset)) < CELL_SIZE, "road mouth mismatch")
            require(high == points[-1][1] == join.resume, "approach must end at the join")
            points = clip(points, edge, join.resume)
            require(points and points[0][1] == edge, "short approach")
            moved = [(*tip, points[0][-1])]
            for x, y, _z, w in points[1:]:
                north = join.move(y)
                moved.append((x, north, elevation(x, north), w))
            extras.append(_spline(node, moved))
        elif high > edge:
            # Only roads wholly on the old side of the seam can be replaced by the donor.
            require(low >= join.resume, "unpaired crossing")
            extras.append(node)
    require(extras, "missing new roads")
    return copied + extras


def _paths(terrain):
    grid = chunks.tree(*terrain.groups[1])
    return grid, _child((257, _child(grid, 257)), 9)


def advance(old, base, spec):
    """Advance farther than the nominal join while keeping all shared samples and authored north."""
    rows = old.shape[0]
    require(base.shape == old.shape and base.palette == old.palette, "incompatible ground")
    require(isinstance(spec, dict) and spec.keys() == {"rim", "shift", "resume", "extra_rows", "roads"}, "scene recipe")
    rim = integer(spec["rim"], 1, rows // 2)
    shift = integer(spec["shift"], rim + 1, rows - 2 * rim - 1)
    stop = rows - rim - shift
    resume = integer(spec["resume"], stop + 1, rows - rim - 1)
    # Find the original join from the length of the common suffix supplied by the recipe.
    offset = integer(spec["extra_rows"], 1, shift - 1)
    delta = shift - offset
    for key, grid in old.layers.items():
        require(
            grid[rim + delta : rows - rim].tobytes() == base.layers[key][rim : stop + offset].tobytes(),
            "wrong shared end",
        )
    field = Terrain(base.reframe(offset=offset, seam=stop, resume=resume))

    join = Join.for_grid(rows, spec)

    def altitude(x, y):
        i, j = cell(field.shape[::-1], (x, y))
        return float(field.heights[BASE][j, i]) * STEP

    grid, roads = _paths(field)
    paths = _roads(_paths(old)[1], roads, join, unique((integer(n), integer(m)) for n, m in spec["roads"]), altitude)
    groups = list(field.groups)
    groups[1] = chunks.streams(_replace(grid, 257, _replace((257, _child(grid, 257)), 9, paths)[1]))
    groups[2] = _scenery(old, field, join, altitude)
    data = chunks.encode(groups)
    require(Terrain(data).groups == tuple(groups), "scene readback")
    return data
