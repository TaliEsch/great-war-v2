"""Apply surveyed additions and close only the junctions named by the layout."""

from graphlib import TopologicalSorter

import numpy as np

from tools.twwf.validation import integer, label, number, require, unique

from . import road_strip

# No more than two nominal gravel knot intervals. A more distant road needs
# a new survey decision, not an automatic extension through the intervening land.
REACH = 600
BLEND = 1800
ENDS = {"start": 1, "end": -1}


def _point(point):
    x, y = point
    return [number(x, -1e6), number(y, -1e6)]


def _addition(row):
    name, kind = label(row["id"]), row["kind"]
    widths = {"track": (120, 150), "gravel": (240, 400)}
    require(kind in widths, f"{name}: unknown road surface")
    points = [_point(p) for p in row["points"]]
    require(len(points) >= road_strip.MIN_POINTS, f"{name}: short addition")
    return dict(
        id=name, name=label(row["name"]), surface=kind, width=number(row["width"], *widths[kind]), points=points
    )


def _trim(road, side, count, anchor):
    key = "pts_xy" if road.get("pts_xy") else "points"
    step = ENDS[side]
    line = road[key][::step]
    line = [_point(anchor), *line[integer(count, 1, len(line) - 1) :]]
    require(line[0] != line[1], "duplicate junction anchor")
    road[key] = line[::step]


def apply(layout, changes):
    """Normalize raw points before the same smoothing pass as all other roads."""
    require(set(changes) <= {"add", "trim", "meet"}, "unknown road instruction")
    layout["roads"].extend(map(_addition, changes.get("add", [])))
    roads = unique((road["id"], road) for road in layout["roads"])
    trims = unique(((name, side), (n, p)) for name, side, n, p in changes.get("trim", []))
    for (name, side), (count, anchor) in trims.items():
        _trim(roads[name], side, count, anchor)
    return changes.get("meet", [])


def _project(point, curve):
    first = curve[:-1]
    v = np.diff(curve, axis=0)
    vv = (v * v).sum(axis=1)
    require(len(vv) and np.all(vv > 0), "invalid trunk")
    t = np.clip(((point - first) * v).sum(axis=1) / vv, 0, 1)
    delta = first + t[:, None] * v - point
    return delta[np.argmin((delta * delta).sum(axis=1))]


def _meet(branch, side, trunk, seam):
    line = branch["knots_xy"][:: ENDS[side]]
    delta = _project(line[0], trunk["curve_xy"])
    require(np.linalg.norm(delta) <= REACH, f"{branch['id']}: distant trunk")
    # Keep the centre of the junction and the far end fixed. Ease the approach
    # instead of adding a short, near-right-angle dogleg to the existing tip.
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    require(s[-1] > 0, "empty approach")
    reach = min(BLEND, s[-1])
    if seam:
        edge, sign = seam
        captured = np.flatnonzero(line[:, 1] * sign <= edge * sign)
        if captured.size:
            # Keep both ends of the segment clipped by the seam. A short arm
            # must finish its turn earlier; never bend a captured chord.
            require(captured[0] > 1, f"{branch['id']}: junction moves captured road")
            reach = min(reach, s[captured[0] - 1])
    require(reach > 0, "no approach before captured chord")
    t = np.minimum(1, s / reach)
    shifted = line + ((1 - t) ** 2 * (1 + 2 * t))[:, None] * delta
    if seam:
        edge, sign = seam
        near = np.minimum(shifted[:, 1] * sign, line[:, 1] * sign) <= edge * sign
        require(np.array_equal(line[near], shifted[near]), "junction moves captured road")
    line[:] = shifted


def connect(roads, links, seam, evaluate):
    """Fit branches after their trunks. Recompute the raster curve for each changed road."""
    by_id = unique((r["id"], r) for r in roads)
    edges = unique(((name, side), trunk) for name, side, trunk in links)
    graph = TopologicalSorter()
    for (name, side), trunk in edges.items():
        require(side in ENDS and {name, trunk} <= by_id.keys(), "unknown junction")
        graph.add(name, trunk)
    for name in graph.static_order():
        branch = by_id[name]
        for side in ENDS:
            if trunk := edges.get((name, side)):
                _meet(branch, side, by_id[trunk], seam)
                branch["curve_xy"] = evaluate(branch["knots_xy"])
