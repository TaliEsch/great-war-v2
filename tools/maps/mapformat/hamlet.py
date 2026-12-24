"""Fit complete stock rows beside roads without changing terrain or any gameplay layer."""

from collections import Counter
from math import floor

import numpy as np

from tools.twwf.validation import label, require, unique

from . import scene, scenery, zones
from .cpd import CELL_SIZE
from .farmstead import stock
from .ted_content import _name, fields

__all__ = ["place", "stock"]
DIMENSIONS = 2
FOUNDATION = 5.0  # Limit both exposed foundations and buried walls, not average slope.
SEARCH = 30  # cells about the junction
FRONTAGE = 8  # maximum gap from a buffered footprint to road paint


def _height(z, x, y):
    col = x / CELL_SIZE + z.shape[1] / 2 - 0.5
    row = y / CELL_SIZE + z.shape[0] / 2 - 0.5
    i, j = np.floor(col).astype(int), np.floor(row).astype(int)
    low = z[j, i] * (i + 1 - col) + z[j, i + 1] * (col - i)
    high = z[j + 1, i] * (i + 1 - col) + z[j + 1, i + 1] * (col - i)
    return np.float32(low * (j + 1 - row) + high * (row - j))


def _deviation(z, prop, x, y):
    # A height sample can affect any point within one cell on BOTH axes. Include it if
    # that square touches the unbuffered disc. Bilinear interpolation is a convex blend.
    h, w = z.shape
    n = _span(prop.radius)
    offsets = np.arange(-n, n + 1)
    columns = np.floor(x / CELL_SIZE + w / 2).astype(int)[:, None] + offsets
    rows = np.floor(y / CELL_SIZE + h / 2).astype(int)[:, None] + offsets
    dx = np.abs((columns + 0.5 - w / 2) * CELL_SIZE - x[:, None])
    dy = np.abs((rows + 0.5 - h / 2) * CELL_SIZE - y[:, None])
    near = np.hypot(np.maximum(dx - CELL_SIZE, 0)[:, None, :], np.maximum(dy - CELL_SIZE, 0)[:, :, None])
    error = np.abs(z[rows[:, :, None], columns[:, None, :]] - _height(z, x, y)[:, None, None])
    return np.where(near <= prop.radius - CELL_SIZE, error, 0).max(axis=(1, 2))


def _span(radius):
    return floor(radius / CELL_SIZE) + 1


def _reserve(mask, xy, radius):
    x, y = zones.cell(mask.shape[::-1], xy)
    n = _span(radius) if radius else 0
    mask[max(0, y - n) : y + n + 1, max(0, x - n) : x + n + 1] = True


def _same(original, node):
    # A carried instance can have a different ID and origin but never a different scale or facing.
    pos = scenery.components(original)[-1]
    xyz = scene.XYZ.unpack(fields(pos)[0])
    restored = scene._move(node, node[1][-1], xyz)
    return scenery.with_uid(restored, scenery.uid(original)) == original


def _occupied(nodes, groups, shape):
    taken = np.zeros(shape, bool)
    examples = [p for group in groups for p in group]
    for node in nodes:
        kind = _name(fields(scene._child(node, scenery.HEADER))[3])
        _, _, pos = scenery.components(node)
        xy = scene.XYZ.unpack(fields(pos)[0])[:2]
        radius = 0
        if not kind.startswith("P_TREE_"):
            radius = max((p.radius for p in examples if p.kind == kind and _same(p.item, node)), default=0)
            require(radius, "unknown existing footprint")
        _reserve(taken, xy, radius)
    return taken


def _sum(mask):
    return np.pad(mask.cumsum(0, dtype=np.int32).cumsum(1, dtype=np.int32), ((1, 0), (1, 0)))


def _any(table, x, y, n):
    # A square superset of all touched cells, including fractional centres.
    h, w = table.shape
    left, r = np.clip(x - n, 0, w - 1), np.clip(x + n + 1, 0, w - 1)
    b, t = np.clip(y - n, 0, h - 1), np.clip(y + n + 1, 0, h - 1)
    return table[t, r] - table[t, left] - table[b, r] + table[b, left] > 0


def _translations(group, xy):
    center = np.mean([p.xy for p in group], axis=0)
    step = np.arange(-SEARCH, SEARCH + 1) * CELL_SIZE
    dx, dy = np.meshgrid(step, step)
    distance = np.hypot(dx, dy)
    take = distance <= SEARCH * CELL_SIZE
    return dx[take] + xy[0] - center[0], dy[take] + xy[1] - center[1], distance[take]


def _origin(prop, shift):
    # Round exactly once to TED precision, then use double arithmetic for all geometry.
    return tuple(np.float32(v + d).astype(float) for v, d in zip(prop.xy, shift, strict=True))


def _fit(group, xy, site, counts):
    z, layers = site
    dx, dy, distance = _translations(group, xy)
    h, w = layers["road"].shape
    valid = np.ones(distance.shape, bool)
    for prop in group:
        a, b = _origin(prop, (dx, dy))
        x = np.floor(a / CELL_SIZE + (w - 1) / 2).astype(int)
        y = np.floor(b / CELL_SIZE + (h - 1) / 2).astype(int)
        n = _span(prop.radius)
        tests = {"edge": (x < n) | (y < n) | (x + n >= w - 1) | (y + n >= h - 1)}
        tests.update({k: _any(table, x, y, n) for k, table in layers.items()})
        tests["away"] = ~_any(layers["road"], x, y, n + FRONTAGE)
        for reason, mask in tests.items():
            counts[reason] += int((mask & valid).sum())
            valid &= ~mask
        eligible = np.flatnonzero(valid)
        rejected = _deviation(z, prop, a[eligible], b[eligible]) > FOUNDATION
        counts["foundation"] += int(rejected.sum())
        valid[eligible[rejected]] = False
    counts["safe"] += int(valid.sum())
    if valid.any():
        i = np.argmin(np.where(valid, distance, np.inf))
        return dx[i], dy[i]
    return None


def _move(prop, shift, z, uid):
    x, y = _origin(prop, shift)
    xyz = scene.XYZ.unpack(scene.XYZ.pack(x, y, _height(z, x, y)))
    node = scene._move(prop.item, prop.item[1][-1], xyz)
    node = scenery.with_uid(node, uid)
    require(_same(prop.item, node), "scenery changed in transit")
    return node, dict(object=prop.kind, uid=scenery.uid(node), xyz=xyz, radius=prop.radius)


def _choose(groups, xy, site, used, report):
    # Prefer a complete row. Rotate to a different stock group at the next junction.
    for group in sorted(groups, key=lambda g: (used[g[0].kind], -len(g), "BARM" in g[0].kind)):
        counts = Counter()
        shift = _fit(group, xy, site, counts)
        report["trials"].append(dict(group=[p.kind for p in group], counts=dict(counts)))
        if shift is not None:
            used[group[0].kind] += 1
            return group, shift
    return (), None


def place(donor, nodes, anchors, z, masks):
    """Return a new scene list and per-junction audit. All caller rasters are south first.

    Block all protected, occupied and uncertain ground including woods and their cushion.
    Roads must cover the full corridors. A skipped junction never relaxes a clearance.
    """
    blocked, roads = masks
    require(
        z.ndim == DIMENSIONS and z.shape == blocked.shape == roads.shape and blocked.dtype == roads.dtype == bool,
        "bad hamlet masks",
    )
    require(z.dtype.kind in "fiu" and np.isfinite(z).all(), "bad hamlet terrain")
    groups, _ = donor
    result = list(nodes)
    last = max(unique((scenery.uid(node), node) for node in result), default=0)
    taken = _occupied(result, groups, z.shape)
    z = z.astype(float, copy=False)
    layers = dict(road=_sum(roads), blocked=_sum(blocked))
    reports = []
    used = Counter()
    for anchor in anchors:
        xy = anchor["xy"]
        require(len(xy) == DIMENSIONS and all(type(a) in (int, float) and np.isfinite(a) for a in xy), "bad junction")
        zones.cell(z.shape[::-1], xy)
        report = dict(name=label(anchor["name"]), source=label(anchor["source"]), xy=xy, placed=[], trials=[])
        reports.append(report)
        layers["occupied"] = _sum(taken)
        group, shift = _choose(groups, xy, (z, layers), used, report)
        for prop in group:
            last += 1
            node, record = _move(prop, shift, z, last)
            result.append(node)
            _reserve(taken, record["xyz"][:2], prop.radius)
            report["placed"].append(record)
    return result, reports
