"""Connect short splines to measured tracks. Coordinates here are south first, in game units."""

import json
from collections import Counter
from itertools import accumulate, pairwise
from math import atan2, degrees, dist

from tools.twwf.validation import integer, number, require, unique

FADE = 880
LOOK = 250
LIMIT = 50
MAX_GAP = 1
MIN_TANGENT = 300


def _length(points):
    lengths = [dist(a[:2], b[:2]) for a, b in pairwise(points)]
    require(lengths and min(lengths) > 0, "zero road segment")
    return list(accumulate(lengths, initial=0))


def _station(points, lengths, position):
    for i in range(1, len(points)):
        if lengths[i] >= position:
            t = (position - lengths[i - 1]) / (lengths[i] - lengths[i - 1])
            return tuple(a + (b - a) * t for a, b in zip(points[i - 1], points[i], strict=True))
    raise ValueError("outside spline")


def _tail(line, origin, side, elevation):
    # Source order has the same heading as the line. Walk outwards from the old knot.
    if not side:
        line = line[::-1]
    path = [origin[:2], *line]
    lengths = _length(path)
    finish = lengths[-1]
    require(finish >= FADE, "short road fade")
    stations = sorted(set(lengths[1:]) | {finish - FADE * t / 4 for t in range(1, 5) if finish > FADE * t / 4})
    result = []
    for s in stations:
        x, y = _station(path, lengths, s)
        width = origin[-1] * max(0.05, min(1, (finish - s) / FADE))
        result.append((x, y, elevation(x, y), width))
    return result if side else result[::-1]


def _arc(a, corner, b, elevation):
    # Control hull stays on the new side. Preserve both outside tangents and
    # the exact shared midpoint even when two different path materials meet.
    radius = min(460, dist(a[:2], corner[:2]) * 0.9, dist(b[:2], corner[:2]) * 0.9)
    require(radius >= MIN_TANGENT, "short easing arc")

    def end(p):
        k = radius / dist(p[:2], corner[:2])
        return [(1 - k) * x + k * y for x, y in zip(corner[:2], p[:2], strict=True)]

    left, right = end(a), end(b)
    result = []
    for i in range(9):
        t = i / 8
        x, y = [
            (1 - t) ** 2 * u + 2 * t * (1 - t) * v + t * t * w for u, v, w in zip(left, corner[:2], right, strict=True)
        ]
        result.append((x, y, elevation(x, y)))
    return result


def _ease(lines, pairs, elevation):
    for src, dst in pairs:
        u = lines[integer(src)]
        v = lines[integer(dst)]
        require(u[-1][:2] == v[-1][:2], "disconnected road pair")
        curve = _arc(u[-2], u[-1], v[-2], elevation)
        u[-1:] = [(*p, u[-1][-1]) for p in curve[:5]]
        v[-1:] = [(*p, v[-1][-1]) for p in curve[:3:-1]]


def _source(raw, offset):
    data = json.loads(raw, object_pairs_hook=unique)
    return {
        f["osm_id"]: [(number(x, -1e7), number(y, -1e7) - offset) for x, y in f["world_xy"]]
        for f in data["features"]
        if f["category"] in ("track", "road") and f["geom"] == "line"
    }


def _trace(paths, recipe, alignment, elevation):
    for i, start, end, way, first, last in recipe:
        p = paths[integer(i)]
        points = alignment[way][integer(first) : integer(last) + 1]
        section = p[integer(start) : integer(end) + 1]
        require(
            section and points and max(dist(points[k], section[k][:2]) for k in (0, -1)) <= MAX_GAP, "wrong road trace"
        )
        require(p[0][3] == p[-1][3], "varying trace width")
        p[start + 1 : end] = [(x, y, elevation(x, y), p[0][3]) for x, y in points[1:-1]]


def _tips(lines, spec, alignment, elevation):
    for i, side, way, first, last, fade in spec:
        p = lines[integer(i)]
        k = -integer(side, 0, 1)
        points = alignment[way][integer(first) : integer(last) + 1]
        require(points and type(fade) is bool, "empty road extension")
        tail = _tail(points, p[k], side, elevation) if fade else [(x, y, elevation(x, y), p[k][3]) for x, y in points]
        if side:
            p.extend(tail)
        else:
            p[:0] = tail


def _knot(point, width, elevation):
    # Surveyed tracks may narrow towards a bank before they disappear.
    require(len(point) in (2, 3), "road knot")
    x, y, *narrow = point
    return x, y, elevation(x, y), number(narrow[0], 1, width) if narrow else width


def _redraw(lines, spec, elevation):
    # Pre-war streets and rounded tracks, indexed before dropping later additions.
    for i, start, end, points in spec["redraw"]:
        path = lines[integer(i)]
        head = integer(start, 0, len(path) - 1)
        tail = integer(end, -1, len(path) - 1)
        stop = tail + 1 if tail >= 0 else len(path)
        require(points and head < stop and path[head][3] == path[stop - 1][3], "bad redraw")
        path[head:stop] = [_knot(point, path[head][3], elevation) for point in points]
    omit = {integer(i, 0, len(lines) - 1) for i in spec["omit"]}
    require(len(omit) == len(spec["omit"]) < len(lines), "bad path exclusions")
    return [i for i in range(len(lines)) if i not in omit]


def finish(lines, spec, raw, elevation, *, mouths=()):
    """Recipes address new splines only. Never renumber the captured roads or move a stock knot."""
    require(spec.keys() == {"offset", "trace", "extend", "ease", "real", "omit", "redraw"}, "road plan")
    alignment = _source(raw, number(spec["offset"], -1e7))
    _trace(lines, spec["trace"], alignment, elevation)
    _tips(lines, spec["extend"], alignment, elevation)
    _ease(lines, spec["ease"], elevation)
    keep = _redraw(lines, spec, elevation)
    allowed = {integer(i) for i in spec["real"]}
    require(allowed.issubset(keep), "unknown real bend")
    audit([lines[i] for i in keep], [k for k, i in enumerate(keep) if i in allowed], mouths=mouths)
    return keep


def audit(lines, real, *, mouths=()):
    """Flag turns over 250 units either side; only unpaired tips count as free endings."""
    visits = Counter(tuple(round(n, 2) for n in p[:2]) for line in lines for p in line)
    for tip in mouths:
        key = tuple(round(n, 2) for n in tip[:2])
        require(visits[key] == 1, "lost or ambiguous continuation")
        visits[key] += 1
    ends = set()
    turns = []
    for i, line in enumerate(lines):
        for pt in (line[0], line[-1]):
            key = tuple(round(n, 2) for n in pt[:2])
            if visits[key] == 1:
                for axis, value in enumerate(key):
                    require((axis, value) not in ends, f"common road cut {key}")
                    ends.add((axis, value))
        lengths = _length(line)
        for p, s in zip(line[1:-1], lengths[1:-1], strict=True):
            a, b = (_station(line, lengths, t) for t in (max(0, s - LOOK), min(lengths[-1], s + LOOK)))
            x, y = p[0] - a[0], p[1] - a[1]
            u, v = b[0] - p[0], b[1] - p[1]
            angle = degrees(atan2(abs(x * v - y * u), x * u + y * v))
            if angle >= LIMIT:
                require(i in real, f"unreviewed bend {i} at {p[:2]}")
                turns.append((i, round(p[0]), round(p[1]), round(angle), "real"))
    return turns
