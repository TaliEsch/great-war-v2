"""Trace streams on the play rectangle, including both sides of the captured bank."""

from collections import defaultdict
from itertools import pairwise
from math import dist

from tools.twwf.validation import number, require, unique

from .cpd import CELL_SIZE

# Survey knots and clipped exits are rounded independently to tenths of a unit.
ROUNDING = 0.15
EPSILON = 1e-6


def _xy(point):
    x, y = point
    return number(x, -1e5, 1e5), number(y, -1e5, 1e5)


def _source(item):
    require(item.keys() == {"xy", "kind", "evidence"}, "water source fields")
    require(item["kind"] in ("spring", "pond", "marsh"), "water source kind")
    require(isinstance(item["evidence"], str) and item["evidence"].strip(), "water source needs evidence")
    return _xy(item["xy"]), item["kind"]


def _bed(reach):
    mode = reach.get("movement", "open")
    require(mode in ("open", "Pit"), "unknown water movement")
    width = reach["width_u"] if mode == "Pit" else reach.get("width_u", CELL_SIZE)
    return mode, number(width, CELL_SIZE)


def _knots(reach):
    points = [_xy(p) for p in reach["pts_xy"]]
    require(len(points) > 1 and all(a != b for a, b in pairwise(points)), "empty stream segment")
    return points


def replace(layout, recipe):
    """Keep channel identities, bridges and measured widths. Allow a first open-water survey."""
    require(recipe.keys() == {"streams", "sources"}, "water recipe fields")
    old, new = layout["streams"], recipe["streams"]
    require(isinstance(new, list) and new and isinstance(recipe["sources"], list), "water lists")
    require(len(new) >= len(old), "missing watercourse")
    unique(_source(item) for item in recipe["sources"])
    for reach in new:
        _knots(reach)
        _bed(reach)
    for a, b in zip(old, new[: len(old)], strict=True):
        identity = dict(a, pts_xy=None)
        if "width_u" not in a and "width_u" in b and _bed(b)[0] == "open":
            identity["width_u"] = b["width_u"]
        require(identity == {**b, "pts_xy": None}, "changed stream identity or crossings")
    for extra in new[len(old) :]:
        require(_bed(extra)[0] == "open" and not extra.get("crossings"), "unexpected additional channel")
    layout.update(streams=new, water_sources=recipe["sources"])


def _ends(lines, sources, bounds):
    # A branch has to reach a real knot of the other line. Two copies of
    # the same reach going back up the valley do not make a confluence.
    neighbours = defaultdict(set)
    for line in lines:
        for a, b in pairwise(_knots(line)):
            neighbours[a].add(b)
            neighbours[b].add(a)
    w, h = bounds
    ends = [p for p, links in neighbours.items() if len(links) == 1 and abs(p[0]) < w and abs(p[1]) < h]
    return sorted(set(ends) - sources.keys()), sorted(sources.keys() - set(ends))


def _clip(a, b, rectangle):
    lo, hi = 0, 1
    for start, end, (left, right) in zip(a, b, rectangle, strict=True):
        delta = end - start
        if delta == 0:
            if not left <= start <= right:
                return None
            continue
        first, last = sorted(((left - start) / delta, (right - start) / delta))
        lo, hi = max(lo, first), min(hi, last)
    if lo >= hi:
        return None
    return tuple(tuple(x + t * (y - x) for x, y in zip(a, b, strict=True)) for t in (lo, hi))


def _parts(lines, frame, limits, slide=0):
    w, sign = frame
    for line in lines:
        points = [(x, sign * y - slide) for x, y in _knots(line)]
        for a, b in pairwise(points):
            span = _clip(a, b, ((-w, w), limits))
            if span:
                yield _bed(line), span


def _distance(p, a, b):
    x, y = p[0] - a[0], p[1] - a[1]
    dx, dy = b[0] - a[0], b[1] - a[1]
    denominator = dx * dx + dy * dy
    t = min(1, max(0, (dx * x + dy * y) / denominator)) if denominator else 0
    return dist((x, y), (t * dx, t * dy))


def _differences(origin, copy):
    # Use both directions. A mouth-only test misses a shifted bend, omitted
    # branch or shortcut across a meander with the same two end points.
    for bed, (a, b) in origin:
        if not any(bed == other and max(_distance(a, c, d), _distance(b, c, d)) <= ROUNDING for other, (c, d) in copy):
            yield a, b


def _mouths(parts, bank, width):
    mouths = []
    for bed, span in parts:
        hits = [x for x, y in span if abs(y - bank) < EPSILON and abs(x) < width]
        require(len(hits) <= 1, "stream along captured edge")
        mouths.extend((bed, x) for x in hits)
    return sorted(mouths)


def _matches(a, b):
    return len(a) == len(b) and all(u == v and abs(x - y) <= ROUNDING for (u, x), (v, y) in zip(a, b, strict=True))


def trace(layout, meta, prior):
    """Compare translated reaches, checking every tip even on a first field."""
    bounds = layout.get("bounds") or layout["grid"]["playable_bounds_xy"]
    (left, bottom), (w, h) = map(_xy, bounds)
    require(-left == w > 0 and -bottom == h > 0, "water play rectangle")
    lines = layout.get("streams", [])
    sources = unique(_source(item) for item in layout.get("water_sources", []))
    ends, unused = _ends(lines, sources, (w, h))
    report = dict(reaches=len(lines), sources=len(sources), ends=ends, unused=unused, failed=bool(ends or unused))
    for line in lines:
        _bed(line)
    if meta["seam_row"]:
        _bank(report, (w, h), layout, meta, prior)
    return report


def _bank(report, size, layout, meta, prior):
    w, h = size
    frame = w, 1 if meta["attack_direction"] == "north" else -1
    bank = (meta["seam_row"] - meta["shape"][0] / 2) * CELL_SIZE
    require(-h < bank < h, "join outside water survey")
    lines = layout.get("streams", [])
    new = list(_parts(lines, frame, (bank, h)))
    old = list(_parts(lines, frame, (-h, bank)))
    start, end = _mouths(old, bank, w), _mouths(new, bank, w)
    report.update(captured=start, fresh=end)
    report["failed"] |= not _matches(start, end)
    if prior is not None:
        shift = layout.get("shift_rows") or layout["shift"]["rows"]
        expected = list(_parts(prior.get("streams", []), frame, (-h, bank), shift * CELL_SIZE))
        gaps = list(_differences(expected, old)) + list(_differences(old, expected))
        report.update(differences=gaps)
        report["failed"] |= bool(gaps)
