"""Clear the mouths of the eight arrival lanes and test cumulative roadside obstructions."""

from itertools import combinations, pairwise
from math import atan2, ceil, cos, degrees, dist, hypot, radians, sin

import numpy as np

from tools.twwf.validation import label, require

from . import approach, hamlet, road_strip, scene, scenery, ted, zones
from .cpd import CELL_SIZE
from .farmstead import PAIR_RANGE

INWARD = {"south": (1, 0), "north": (-1, 0), "west": (0, 1), "east": (0, -1)}
MIN_SPLINE_SEG = 1e-3
EPS = 1e-12


def _cell(mask, site):
    return zones.cell(mask.shape[::-1], site.xy)[::-1]


def arrivals(spec, play, ring):
    """Keep each straight arrival from edge through its magnet to ordinary ground."""
    lanes = np.zeros_like(ring)
    h, w = play.shape

    def inside(y, x):
        return 0 <= y < h and 0 <= x < w and play[y, x]

    def reserved(y, x):
        return ring[y, x]

    for gate in spec.entrances_south + spec.entrances_north:
        start = _cell(play, gate)
        require(inside(*start) and reserved(*start), "unreserved gate")
        for y, x, _ in zones.lane(start, INWARD[gate.edge], inside, reserved):
            lanes[y, x] = True
    return lanes


def linked(nd, clear, points):
    """Only orthogonal neighbours: a diagonal crack is not a route."""
    labels, _ = nd.label(clear)
    owners = {int(labels[p]) for p in points}
    return len(owners) == 1 and 0 not in owners


def erode(mask, radius):
    """Exact (2*radius+1) box erosion with False borders, without SciPy."""
    h, w = mask.shape
    out = np.zeros((h, w), dtype=bool)
    win = 2 * radius + 1
    if h < win or w < win:
        return out
    sat = np.pad(mask.astype(np.int32), ((1, 0), (1, 0))).cumsum(0).cumsum(1)
    total = sat[win:, win:] - sat[:-win, win:] - sat[win:, :-win] + sat[:-win, :-win]
    out[radius : h - radius, radius : w - radius] = total == win * win
    return out


def dilate(mask, radius):
    """Exact (2*radius+1) box dilation, without SciPy."""
    if radius <= 0:
        return mask.copy()
    padded = np.pad(mask.astype(np.int32), ((radius, radius), (radius, radius)))
    sat = np.pad(padded, ((1, 0), (1, 0))).cumsum(0).cumsum(1)
    win = 2 * radius + 1
    return (sat[win:, win:] - sat[:-win, win:] - sat[win:, :-win] + sat[:-win, :-win]) > 0


def _uf_find(parent, idx):
    while parent[idx] != idx:
        parent[idx] = parent[parent[idx]]
        idx = parent[idx]
    return idx


def _run_components(mask, *, eight=False):
    h, w = mask.shape
    padded = np.zeros((h, w + 2), dtype=np.int8)
    padded[:, 1:-1] = mask
    diff = np.diff(padded, axis=1)
    start_r, start_c = np.nonzero(diff == 1)
    _, end_c = np.nonzero(diff == -1)
    row_runs = [[] for _ in range(h)]
    for run_id, (r, s, e) in enumerate(zip(start_r.tolist(), start_c.tolist(), end_c.tolist(), strict=True)):
        row_runs[r].append((s, e, run_id))
    parent = list(range(len(start_r)))
    for r in range(h - 1):
        upper, lower = row_runs[r], row_runs[r + 1]
        i = j = 0
        while i < len(upper) and j < len(lower):
            s0, e0, id0 = upper[i]
            s1, e1, id1 = lower[j]
            touch = (s0 <= e1 and s1 <= e0) if eight else (s0 < e1 and s1 < e0)
            if touch:
                r0, r1 = _uf_find(parent, id0), _uf_find(parent, id1)
                if r0 != r1:
                    parent[r1] = r0
            if e0 <= e1:
                i += 1
            else:
                j += 1
    return row_runs, parent


def label_components(mask, *, eight=False):
    """Label connected True components without SciPy; return (labels, [(area, r0, r1, c0, c1), ...])."""
    h, w = mask.shape
    labels = np.zeros((h, w), dtype=np.int32)
    row_runs, parent = _run_components(mask, eight=eight)
    roots, info = {}, []
    for r, runs in enumerate(row_runs):
        for s, e, rid in runs:
            root = _uf_find(parent, rid)
            cid = roots.get(root)
            if cid is None:
                cid = len(roots) + 1
                roots[root] = cid
                info.append([0, h, -1, w, -1])
            labels[r, s:e] = cid
            st = info[cid - 1]
            st[0] += e - s
            st[1], st[2] = min(st[1], r), max(st[2], r)
            st[3], st[4] = min(st[3], s), max(st[4], e - 1)
    return labels, info


def _point_roots(clear, points):
    """Map each (row, col) point to its 4-connected component root, or None if blocked."""
    if not points:
        return []
    row_runs, parent = _run_components(clear, eight=False)
    roots = []
    for r, c in points:
        if not clear[r, c]:
            roots.append(None)
            continue
        hit = next((rid for s, e, rid in row_runs[r] if s <= c < e), -1)
        roots.append(_uf_find(parent, hit) if hit >= 0 else None)
    return roots


def _pairs_from_roots(roots):
    """Return sorted index pairs (i, j) whose component roots match and are not None."""
    return frozenset(
        (i, j) for i, j in combinations(range(len(roots)), 2) if roots[i] is not None and roots[i] == roots[j]
    )


def connected(clear, points):
    """Verify all (row, col) points lie in one 4-connected True component without SciPy."""
    if not points:
        return True
    roots = _point_roots(clear, points)
    return None not in roots and len(set(roots)) == 1


def check_routes(play_free, reserve, occupied, objectives, gates):
    """Verify 5-cell foot access, 11-cell interior armour access, and paired approaches."""
    foot = erode(play_free & ~occupied, approach.FOOT)
    foot_pts = objectives + gates
    foot_roots = _point_roots(foot, foot_pts)
    foot_ok = not foot_pts or (None not in foot_roots and len(set(foot_roots)) == 1)
    foot_pairs = _pairs_from_roots(foot_roots)
    interior = play_free & ~reserve & ~occupied
    foot_int = erode(interior, approach.FOOT)
    tank_int = erode(interior, approach.ARMOUR)
    tank_roots = _point_roots(tank_int, objectives)
    tank_ok = not objectives or (None not in tank_roots and len(set(tank_roots)) == 1)
    tank_pairs = _pairs_from_roots(tank_roots)
    paired_failures = [
        idx for idx, (r, c) in enumerate(objectives) if approach.paired(tank_int, foot_int, (c, r)) is None
    ]
    return {
        "foot_5cell_connected": foot_ok,
        "tank_11cell_connected": tank_ok,
        "foot_connected_pairs": foot_pairs,
        "tank_connected_pairs": tank_pairs,
        "paired_approaches_ok": len(paired_failures) == 0,
        "paired_failures": paired_failures,
        "all_pass": foot_ok and tank_ok and len(paired_failures) == 0,
    }


def _sample_spline(knots, step_u):
    pts, tangs, widths = [], [], []
    last_t = None
    for i in range(len(knots) - 1):
        x0, y0, _, w0 = knots[i]
        x1, y1, _, w1 = knots[i + 1]
        seg = hypot(x1 - x0, y1 - y0)
        if seg < MIN_SPLINE_SEG:
            continue
        tx, ty = (x1 - x0) / seg, (y1 - y0) / seg
        last_t = (tx, ty)
        steps = max(1, ceil(seg / step_u))
        for s in range(steps):
            t = s / steps
            pts.append((x0 + t * (x1 - x0), y0 + t * (y1 - y0)))
            tangs.append((tx, ty))
            widths.append(w0 + t * (w1 - w0))
    if pts and last_t is not None:
        pts.append((knots[-1][0], knots[-1][1]))
        tangs.append(last_t)
        widths.append(knots[-1][3])
    return pts, tangs, widths


def _seg_dist_to_box(p0, p1, hx, hy):
    """Exact Euclidean distance from segment (p0, p1) to axis-aligned box [-hx, hx] x [-hy, hy]."""
    x0, y0 = p0
    x1, y1 = p1
    dx, dy = x1 - x0, y1 - y0
    t0, t1 = 0.0, 1.0
    hit = True
    for start, delta, half in ((x0, dx, hx), (y0, dy, hy)):
        if abs(delta) < EPS:
            if start < -half or start > half:
                hit = False
                break
        else:
            ta, tb = (-half - start) / delta, (half - start) / delta
            t0 = max(t0, min(ta, tb))
            t1 = min(t1, max(ta, tb))
            if t0 > t1:
                hit = False
                break
    if hit:
        return 0.0
    best = min(
        hypot(max(0.0, abs(x0) - hx), max(0.0, abs(y0) - hy)),
        hypot(max(0.0, abs(x1) - hx), max(0.0, abs(y1) - hy)),
    )
    l2 = dx * dx + dy * dy
    if l2 < EPS:
        return best
    for cx in (-hx, hx):
        for cy in (-hy, hy):
            t = max(0.0, min(1.0, ((cx - x0) * dx + (cy - y0) * dy) / l2))
            best = min(best, hypot(cx - (x0 + t * dx), cy - (y0 + t * dy)))
    return best


def road_segments(roads):
    """Precompute straight polyline road/track segments for exact rotated-footprint checks."""
    starts, ends, half_ws = [], [], []
    for road in roads:
        knots = road.get("knots")
        if knots is not None:
            pairs = [((k0[0], k0[1]), (k1[0], k1[1]), max(k0[3], k1[3]) / 2.0) for k0, k1 in pairwise(knots)]
        else:
            pts, ws = road["pts"], road["widths"]
            pairs = [
                (
                    (float(pts[i, 0]), float(pts[i, 1])),
                    (float(pts[i + 1, 0]), float(pts[i + 1, 1])),
                    max(float(ws[i]), float(ws[i + 1])) / 2.0,
                )
                for i in range(len(pts) - 1)
            ]
        for a, b, hw in pairs:
            if hypot(b[0] - a[0], b[1] - a[1]) >= MIN_SPLINE_SEG:
                starts.append(a)
                ends.append(b)
                half_ws.append(hw)
    if not starts:
        empty = np.zeros((0, 2), dtype=float)
        return {"a": empty, "b": empty, "mid": empty, "half_len": np.zeros(0), "half_w": np.zeros(0)}
    a_arr = np.asarray(starts, dtype=float)
    b_arr = np.asarray(ends, dtype=float)
    return {
        "a": a_arr,
        "b": b_arr,
        "mid": (a_arr + b_arr) * 0.5,
        "half_len": np.linalg.norm(b_arr - a_arr, axis=1) * 0.5,
        "half_w": np.asarray(half_ws, dtype=float),
    }


def obb_hits_roads(segments, pose, extent_xy, extra_clear_u=0.0):
    """Return True if the rotated rectangle comes within half_width + extra_clear_u of any road or track."""
    a_arr = segments["a"]
    if len(a_arr) == 0:
        return False
    cx, cy, yaw_deg = pose
    hx, hy = extent_xy[0] * 0.5, extent_xy[1] * 0.5
    r_obb = hypot(hx, hy)
    d_mid = np.hypot(segments["mid"][:, 0] - cx, segments["mid"][:, 1] - cy)
    limit = r_obb + segments["half_len"] + segments["half_w"] + extra_clear_u
    cand = np.flatnonzero(d_mid <= limit)
    if cand.size == 0:
        return False
    th = radians(yaw_deg)
    ct, st = cos(th), sin(th)
    b_arr = segments["b"]
    half_w = segments["half_w"]
    for idx in cand.tolist():
        ax, ay = float(a_arr[idx, 0] - cx), float(a_arr[idx, 1] - cy)
        bx, by = float(b_arr[idx, 0] - cx), float(b_arr[idx, 1] - cy)
        p0 = (ax * ct + ay * st, -ax * st + ay * ct)
        p1 = (bx * ct + by * st, -bx * st + by * ct)
        if _seg_dist_to_box(p0, p1, hx, hy) < float(half_w[idx]) + extra_clear_u:
            return True
    return False


def ted_roads(terrain, step_u, extra_clear_u):
    """Extract gravel, dirt-path and standalone wheel-track splines and rasterize their surface."""
    h, w = terrain.shape
    roads = []
    surface = np.zeros((h, w), dtype=bool)
    parsed = []
    gravel_xy = set()
    for node in scene.splines(terrain):
        tex = road_strip.texture(node)
        knots = scene.knots(node)
        xy = tuple((p[0], p[1]) for p in knots)
        parsed.append((tex, knots, xy))
        if tex == road_strip.GRAVEL:
            gravel_xy.add(xy)
            gravel_xy.add(xy[::-1])
    for tex, knots, xy in parsed:
        if tex == road_strip.GRAVEL:
            kind = "gravel"
        elif tex.startswith("sp_dirtpath_") or (tex == road_strip.RUT and xy not in gravel_xy):
            kind = "track"
        else:
            continue
        pts, tangs, widths = _sample_spline(knots, step_u)
        if not pts:
            continue
        arr_pts = np.array(pts, dtype=float)
        arr_tangs = np.array(tangs, dtype=float)
        arr_widths = np.array(widths, dtype=float)
        roads.append({"kind": kind, "pts": arr_pts, "tangs": arr_tangs, "widths": arr_widths, "knots": knots})
        for (px, py), rw in zip(pts, widths, strict=True):
            cc = max(0, min(w - 1, round(px / CELL_SIZE + (w - 1) / 2)))
            rr = max(0, min(h - 1, round(py / CELL_SIZE + (h - 1) / 2)))
            rad_c = ceil((rw / 2 + extra_clear_u) / CELL_SIZE)
            surface[max(0, rr - rad_c) : min(h, rr + rad_c + 1), max(0, cc - rad_c) : min(w, cc + rad_c + 1)] = True
    roadside = Roadside([(i, float(np.median(r["widths"])), r["pts"]) for i, r in enumerate(roads)]) if roads else None
    return roads, roadside, surface


class Routes:
    """Reject scenery that would isolate a gate, command post or capture child."""

    def __init__(self, render):
        """Use movement in the same south-first frame as the rendered ground."""
        spec = render.spec
        self.nd = render.engine.nd
        self.free = (render.movement == 0) & render.engine.compute_territory_masks(spec)[0]
        self.main = self.free & ~render.reserve
        self.objectives = [_cell(self.free, p) for p in [*spec.hqs.values(), *spec.flags_south, *spec.flags_north]]
        self.gates = [_cell(self.free, p) for p in spec.entrances_south + spec.entrances_north]

    def permits(self, occupied):
        """Treat the cumulative building footprints as solid, including at the capture point."""
        foot = self.nd.minimum_filter(self.free & ~occupied, size=2 * approach.FOOT + 1, mode="constant")
        if not linked(self.nd, foot, self.objectives + self.gates):
            return False
        # A spawn zone cannot serve as a shortcut to the second midfield exit.
        interior = self.main & ~occupied
        foot = self.nd.minimum_filter(interior, size=2 * approach.FOOT + 1, mode="constant")
        tank = self.nd.minimum_filter(interior, size=2 * approach.ARMOUR + 1, mode="constant")
        return linked(self.nd, tank, self.objectives) and all(
            approach.paired(tank, foot, point[::-1]) is not None for point in self.objectives
        )


class Roadside:
    """Sample a road centre, local tangent and offset from its verge in world units."""

    def __init__(self, roads):
        """Use the same half-cell sampling for the TED and the surveyed road network."""
        require(roads, "no street references")
        self.centres = np.concatenate([r[2] for r in roads])
        self.tangents = np.concatenate([np.gradient(r[2], axis=0) for r in roads])
        self.labels = [name for name, _, curve in roads for _ in curve]
        self.radii = np.repeat([width / 2 for _, width, _ in roads], [len(curve) for _, _, curve in roads])

    def nearest(self, xy):
        """Compare sides independently of the direction of the spline's control points."""
        delta = self.centres - xy
        i = int(np.argmin(np.einsum("ij,ij->i", delta, delta)))
        distance = float(np.linalg.norm(delta[i]))
        axis = self.tangents[i]
        length = np.linalg.norm(axis)
        require(distance > 0 and length > 0, "ambiguous street direction")
        verge = delta[i] - (delta[i] / distance) * self.radii[i]
        return self.labels[i], distance, verge, axis / length


def _stock(path, roads):
    field = ted.Terrain(path.read_bytes())
    samples = []
    surfaces = {}
    for index, node in enumerate(scene.splines(field)):
        texture = road_strip.texture(node)
        if texture == road_strip.GRAVEL or texture.startswith("sp_dirtpath_"):
            surfaces[index] = "gravel" if texture == road_strip.GRAVEL else "track"
            knots = scene.knots(node)
            curve = roads._curve([p[:2] for p in knots])
            samples.append((index, max(p[3] for p in knots), curve))
    return Roadside(samples), surfaces


def _difference(before, after, radius):
    # The actor never turns. Preserve its side of the street and distance from
    # the verge, then compare the road bearings over one building radius.
    _, _, offset, axis = before
    _, _, new_offset, new_axis = after
    angle = min(np.linalg.norm(axis - new_axis), np.linalg.norm(axis + new_axis))
    return float(np.linalg.norm(offset - new_offset) + radius * angle)


def _along(samples, distance):
    steps = np.linalg.norm(np.diff(samples, axis=0), axis=1).cumsum()
    if steps.size and steps[-1] >= distance:
        yield samples[1 + np.argmin(abs(steps - distance))]


def _fork(a, b, point):
    near = np.flatnonzero(np.linalg.norm(b - point, axis=1) <= PAIR_RANGE)
    ties = []
    for j in near:
        offsets = np.linalg.norm(a - b[j], axis=1)
        i = offsets.argmin()
        ties.append((offsets[i], i, j))
    if not ties:
        return None
    gap, i, j = min(ties)
    # Half-cell samples can miss the actual intersection. Do not bridge two
    # parallel streets separated by more than a cell or follow a distant fork.
    if gap > CELL_SIZE or dist(point, (a[i] + b[j]) / 2) > PAIR_RANGE:
        return None
    return i, j


def follow(curves, point, spacing):
    """Try the rendered fork, then one measured neighbour along each named arm."""
    if len(curves) == 1:
        (curve,) = curves
        i = np.argmin(np.linalg.norm(curve - point, axis=1))
        if dist(curve[i], point) > PAIR_RANGE:
            return
        branches = [(curve, i)]
    else:
        a, b = curves
        meeting = _fork(a, b, point)
        if not meeting:
            return
        i, j = meeting
        yield (a[i] + b[j]) / 2
        branches = [(a, i), (b, j)]
    for curve, k in branches:
        yield from _along(curve[k:], spacing)
        yield from _along(curve[: k + 1][::-1], spacing)


def _angle(v):
    return degrees(atan2(v[1], v[0])) % 360


def _record(sample):
    road, centre, verge, axis = sample
    return dict(
        road=road, centre=centre, verge=float(np.linalg.norm(verge)), bearing=_angle(verge), axis=_angle(axis) % 180
    )


class Survey:
    """Compare candidate streets with the admitted donors, then check the actual routes."""

    def __init__(self, render, stock, groups):
        """Measure the original groups in their own terrain, not a generic building catalogue."""
        roads = render.roads
        final = roads.plan.roads if roads.plan else roads.inputs
        self.lines = {}
        for r in final:
            # Clipping can split one surveyed road into disjoint visits.
            self.lines.setdefault(r["id"], []).append(np.asarray(r["curve_xy"]))
        self.surfaces = {r["id"]: r["kind"] for r in final}
        self.local = Roadside([(r["id"], r["width_u"], r["curve_xy"]) for r in final])
        sheets = {prop.sheet for group in groups for prop in group}
        sources = {name: _stock(stock / name, roads) for name in sorted(sheets)}
        self.before = {}
        self.references = {}
        for group in groups:
            for p in group:
                network, surfaces = sources[p.sheet]
                sample = network.nearest(p.xy)
                self.before[p.sheet, p.xy] = sample
                self.references.setdefault(surfaces[sample[0]], []).append((p, sample))
        self.spacing = [dist(a.xy, b.xy) for group in groups for a, b in combinations(group, 2)]
        self.routes = Routes(render)
        self.buildings = np.zeros(render.shape, bool)
        self.access = self.routes.permits(self.buildings)

    def admit(self, plots):
        """Commit all new footprints together only if cumulative access survives."""
        trial = self.buildings.copy()
        for prop, xy in plots:
            hamlet.reserve(trial, xy, prop.radius)
        if not self.routes.permits(trial):
            return False
        self.buildings = trial
        return True

    def arms(self, anchor):
        """Follow only the named period roads; a missing arm cannot license a wider search."""
        names = anchor["roads"]
        require(isinstance(names, list) and len(names) in (1, 2), "expected one road or a junction")
        require(
            all(label(key) in self.lines for key in names) and len(set(names)) == len(names), "unknown or repeated road"
        )
        if not self.spacing:
            return []
        point = anchor["xy"]

        def nearest(curves):
            return min(curves, key=lambda c: np.linalg.norm(c - point, axis=1).min())

        return list(follow([nearest(self.lines[key]) for key in names], point, min(self.spacing)))

    def _reference(self, prop, after):
        before = self.before[prop.sheet, prop.xy]
        examples = self.references.get(self.surfaces[after[0]], [(prop, before)])
        # Match the street type as well as the unturned actor. Keep named samples for review.
        ref, street = min(examples, key=lambda case: _difference(case[1], after, prop.radius))
        score = _difference(before, after, prop.radius) + _difference(street, after, prop.radius)
        record = dict(
            sheet=prop.sheet,
            uid=scenery.uid(prop.item),
            donor=_record(before),
            local=_record(after),
            reference=dict(sheet=ref.sheet, uid=scenery.uid(ref.item), **_record(street)),
        )
        return score, record

    def match(self, plots, neighbours, names):
        """Prefer stock setbacks, unchanged facing and the observed distance between neighbours."""
        score = 0
        record = []
        for prop, xy in plots:
            after = self.local.nearest(xy)
            if names and after[0] not in names:
                return None
            delta, row = self._reference(prop, after)
            score += delta
            record.append(row)
            if neighbours:
                gap = min(dist(xy, other) for other in neighbours)
                if gap > PAIR_RANGE or not self.spacing:
                    return None
                score += min(abs(gap - expected) for expected in self.spacing)
        return score, record
