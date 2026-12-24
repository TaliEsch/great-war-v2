"""Cut TED polylines at raster edges; never join separate visits to the strip."""

from dataclasses import dataclass
from itertools import pairwise
from math import dist

import numpy as np

from tools.twwf.validation import require

from . import scene, ted_content
from .cpd import CELL_SIZE

GRAVEL = "sp_gravelroad_00.tga"
RUT = "sp_gravelroad_01.tga"
# TED stores float32 coordinates. At 16,760 units a step is ~0.002.
# Leave room for subdivision and storing a midpoint between both ends.
MIN_CHORD = 0.02
MIN_POINTS = 3  # the new-layer builder skips shorter splines
TWO_ENDS = 2
MAX_RATIO = 4  # gravel and wheel-rut adjacent spacing limit in the bend survey


def _material(node):
    # Path material container → slot zero → material record. Child 12
    # carries instance id 17; 13 maps sampler 22 (diffuse 0) to texture 23.
    for key in (267, 0, 11):
        node = key, scene._child(node, key)
    return node


def texture(node):
    """Use the diffuse slot, not the editor preset name (which may be arbitrary)."""
    for _, raw in scene._child(_material(node), 13):
        entry = ted_content.fields(raw)
        if scene.UINT.unpack(entry[22]) == (0,):
            return ted_content._name(entry[23]).lower()
    raise ValueError("missing road texture")


def _identifier(node):
    return scene.UINT.unpack(ted_content.fields(scene._child(_material(node), 12))[17])[0]


def distinct(nodes):
    """Preserve the first use of each identifier. Splits and generated clones may collide."""
    ids = [_identifier(n) for n in nodes]
    fresh = max(ids, default=0)
    seen = set()
    for key, node in zip(ids, nodes, strict=True):
        if key not in seen:
            seen.add(key)
            yield node
            continue
        fresh += 1
        outer = (267, scene._child(node, 267))
        inner = (0, scene._child(outer, 0))
        mat = _material(node)
        data = scene._field(scene._child(mat, 12), 17, scene.UINT.pack(fresh))
        updated = scene._replace(inner, 11, scene._replace(mat, 12, data)[1])
        yield scene._replace(node, 267, scene._replace(outer, 0, updated[1])[1])


def _cut(a, b, low, high):
    # Reversed overlays must interpolate X at exactly the same station.
    if a[1] > b[1]:
        return scene.clip((b, a), low, high)[::-1]
    return scene.clip((a, b), low, high)


def _trim(run):
    # Preserve the intersection, not an indistinguishable neighbour inside
    # the strip. A tangency with no representable length is not a road.
    if len(run) > TWO_ENDS and dist(run[0][:2], run[1][:2]) < MIN_CHORD:
        run.pop(1)
    if len(run) > TWO_ENDS and dist(run[-1][:2], run[-2][:2]) < MIN_CHORD:
        run.pop(-2)
    if len(run) > TWO_ENDS or (run and dist(run[0][:2], run[-1][:2]) >= MIN_CHORD):
        yield run


def sections(points, bounds):
    """Yield all non-zero runs, interpolating every channel and pinning the exact cut Y."""
    low, high = sorted(bounds)
    run = []
    for a, b in pairwise(points):
        part = _cut(a, b, low, high)
        if run and not low <= a[1] <= high:
            yield from _trim(run)
            run = []
        if not part or part[0][:2] == part[1][:2]:
            continue
        for p, q in zip((a, b), part, strict=True):
            point = (q[0], max(low, min(high, p[1])), *q[2:])
            if not run or run[-1] != point:
                run.append(point)
    yield from _trim(run)


def supported(line):
    """Retain every knot. Subdivide lone chords and long neighbours of cut slivers.

    Without this, the uniform Catmull tangent of a tiny last chord can reverse.
    """
    lengths = np.array([dist(a[:2], b[:2]) for a, b in pairwise(line)])
    require(lengths.size and min(lengths) >= MIN_CHORD / 2, "unrepresentable road chord")
    if len(line) >= MIN_POINTS and np.all(
        np.maximum(lengths[1:], lengths[:-1]) <= MAX_RATIO * np.minimum(lengths[1:], lengths[:-1])
    ):
        return line
    result = [line[0]]
    for i, (a, b) in enumerate(pairwise(line)):
        shortest = min(lengths[max(0, i - 1) : i + 2])
        if len(line) < MIN_POINTS or lengths[i] > MAX_RATIO * shortest:
            result.append(tuple((x + y) / 2 for x, y in zip(a, b, strict=True)))
        result.append(b)
    # The two halves of a single chord already have matching lengths. At the
    # map rim rounding the midpoint can put one just below the half-chord floor.
    return result if len(line) == TWO_ENDS else supported(result)


@dataclass
class Strip:
    """Row counts include the rear skirt. Coordinates are in the child's frame."""

    rim: float
    seam: float
    shift: float

    @property
    def old(self):
        """Captured bounds, from the rear edge to the front of the copy."""
        return self.rim, self.seam

    @property
    def new(self):
        """Uncaptured part, with the cut itself available to both sides."""
        return self.seam, -self.rim


@dataclass
class Copy:
    """One real strip visit; parent and partner are source indices, not output indices."""

    parent: int
    node: tuple
    surface: str
    points: list
    partner: int | None = None

    @property
    def overlay(self):
        """Only a paired rut is represented by its road in the mask."""
        return self.surface == RUT and self.partner is not None

    @property
    def kind(self):
        """Return the mask class, retaining the actual texture for emission."""
        return "gravel" if self.surface == GRAVEL else "track"

    @property
    def xy(self):
        """Centres in storage order, without elevation or width."""
        return tuple(p[:2] for p in self.points)


def capture(parent, strip):
    """Keep authentic layers in draw order, pairing only coincident wheel marks."""
    copies = []
    roads = {}
    for index, node in enumerate(scene.splines(parent)):
        moved = [(x, y - strip.shift, z, w) for x, y, z, w in scene.knots(node)]
        for run in sections(moved, strip.old):
            line = supported(run) if run != moved or len(run) < MIN_POINTS else run
            copy = Copy(index, node, texture(node), line)
            copies.append(copy)
            if copy.surface == GRAVEL:
                roads[copy.xy] = copy
    for copy in copies:
        if copy.surface == RUT and (road := roads.get(copy.xy) or roads.get(copy.xy[::-1])):
            copy.partner = road.parent
            road.partner = copy.parent
    return copies


def deviation(line, copies):
    """Worst layout knot distance to inherited centre lines; never restore missing ink."""
    segments = [(a, b) for copy in copies for a, b in pairwise(copy.xy)]
    if not segments:
        return float("inf")
    a, b = np.asarray(segments).transpose(1, 0, 2)
    v = b - a
    delta = np.asarray(line)[:, None, :] - a
    t = np.clip((delta * v).sum(axis=2) / (v * v).sum(axis=1), 0, 1)
    return float(np.linalg.norm(delta - t[:, :, None] * v, axis=2).min(axis=1).max())


def loose_ends(copies, strip, edge):
    """Flag single-ended clips without road contact. Keep real parent ink even in the skirt."""
    looks = []
    for c in copies:
        ends = (c.points[0], c.points[-1])
        if c.overlay or sum(p[1] in strip.old for p in ends) != 1:
            continue
        x, y, _, w = next(p for p in ends if p[1] not in strip.old)
        if edge - abs(x) <= CELL_SIZE:
            continue
        others = (o for o in copies if o.parent != c.parent and not o.overlay)
        if not any(deviation([(x, y)], [o]) <= (w + max(p[3] for p in o.points)) / 2 for o in others):
            looks.append(f"parent {c.parent}: check single end at {x:.1f},{y:.1f}")
    return looks
