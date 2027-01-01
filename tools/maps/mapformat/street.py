"""Clear the mouths of the eight arrival lanes and test cumulative roadside obstructions."""

from itertools import combinations
from math import atan2, degrees, dist

import numpy as np

from tools.twwf.validation import label, require

from . import approach, hamlet, road_strip, scene, scenery, ted, zones
from .cpd import CELL_SIZE
from .farmstead import PAIR_RANGE

INWARD = {"south": (1, 0), "north": (-1, 0), "west": (0, 1), "east": (0, -1)}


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
