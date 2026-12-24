"""Plan a Deep Front road join before painting; emit only after terrain heights are final.

Use .roads for new splines (gravel then rut, or one track) and .captured only
for masks. Re-evaluate curves from knots_xy in both lists. Pass only new TED
nodes, in that order, to .splines(nodes, elevation). .sources follows the final
node order; parent indices refer to the actual previous TED, not a layout.
"""

from dataclasses import dataclass, field
from math import dist

import numpy as np

from tools.twwf.validation import integer, label, number, require, unique

from . import bends, road_strip, scene
from .cpd import CELL_SIZE

MAX_CHORDS = 2  # Beyond the immediate turn the old track is not evidence of a straight continuation.
ENDS = {"start": 0, "end": -1}


@dataclass
class _Mouth:
    copy: road_strip.Copy
    side: int
    rut_width: float | None
    users: list = field(default_factory=list)
    aligned: bool = False

    @property
    def tip(self):
        return self.copy.points[self.side]

    @property
    def tangent(self):
        prev = self.copy.points[1 if self.side == 0 else -2]
        return (np.array(self.tip[:2]) - prev[:2]) / dist(self.tip[:2], prev[:2])


def _mouths(copies, seam):
    marks = {}
    for c in copies:
        if c.surface == road_strip.RUT and c.partner is not None:
            for p in (c.points[0], c.points[-1]):
                marks[c.parent, p[:2]] = p[3]
    return [
        _Mouth(c, k, marks.get((c.partner, c.points[k][:2])))
        for c in copies
        if not c.overlay
        for k in ENDS.values()
        if c.points[k][1] == seam
    ]


def _match(plan, point, road, side, parent=None):
    mouths, looks = plan._mouths, plan.looks
    # Never infer a distant connection. A surveyed correction specifies the
    # parent spline, not just an x coordinate that might hit a second visit.
    if parent is not None:
        options = [m for m in mouths if m.copy.parent == integer(parent) and m.copy.kind == road["kind"]]
        require(len(options) == 1 and dist(point, options[0].tip[:2]) <= 10 * bends.MIN_TANGENT, "wrong surveyed mouth")
        options[0].users.append((road["id"], side))
        return options[0]
    # A same-class centre must land inside the old road, not merely be nearest.
    options = [m for m in mouths if m.copy.kind == road["kind"] and dist(point, m.tip[:2]) <= m.tip[3] / 2]
    if not options:
        return None
    chosen = min(options, key=lambda m: dist(point, m.tip[:2]))
    if len(options) > 1:
        looks.append(f"{road['id']}: ambiguous parents {[m.copy.parent for m in options]}")
    chosen.users.append((road["id"], side))
    if len(chosen.users) > 1:
        looks.append(f"parent {chosen.copy.parent}: fork {chosen.users}")
    return chosen


def _align(line, mouth):
    # Use the incoming chord for the first step, then ease back onto the
    # survey. Do not send a second fork arm back down the same centreline.
    tip = np.asarray(mouth.tip[:2])
    while len(line) > road_strip.MIN_POINTS and dist(tip, line[1]) < dist(line[1], line[2]) / 2:
        line.pop(1)
    lengths = bends._length(line)
    shift = tip - line[0]
    # Ease from the *first chord*, not just the analytic tangent at t=0:
    # the editor extrapolates a phantom knot from this chord. Allow up to
    # 20% more space on the outside of a bend. Leave the far end fixed.
    direction = (np.asarray(line[1]) - line[0]) / lengths[1]
    stretch = min(0.2, dist(mouth.tangent, direction))
    slope = (1 + stretch) * mouth.tangent - direction
    # Ten nominal knot intervals spread the turn without shifting a distant junction.
    reach = min(10 * bends.MIN_TANGENT, lengths[-1])
    for i, s in enumerate(lengths):
        if s >= reach:
            break
        t = (s - lengths[1]) / (reach - lengths[1]) if i else 0
        delta = shift * (1 + 2 * t) * (1 - t) ** 2
        if not mouth.aligned:
            delta += s * slope * (1 - t) ** 2
        line[i] = tuple(line[i] + delta)
    line[0] = tuple(tip)
    mouth.aligned = True


def _fade(line, distance):
    lengths = bends._length(line)
    require(lengths[-1] + road_strip.MIN_CHORD >= distance, "fade exceeds road length")
    # Insert the exact full-width station without cutting across a bend.
    if distance < lengths[-1] and min(abs(s - distance) for s in lengths) >= road_strip.MIN_CHORD:
        i = next(i for i, s in enumerate(lengths) if s > distance)
        line.insert(i, bends._station(line, lengths, distance))


@dataclass
class _End:
    mouth: _Mouth | None = None
    fade: tuple | None = None

    def apply(self, points, rut, opposite):
        lengths = bends._length(points)
        if self.mouth:
            width = self.mouth.rut_width if rut else self.mouth.tip[3]
            points[0] = (*self.mouth.tip[:3], points[0][3])
            if width is None:
                return
            # Even a short approach may not have room to reach nominal width.
            # Leave headroom for TED single-precision rounding at the step limit.
            require(width > 0, "nonpositive inherited width")
            step = width * scene.MAX_WIDTH_STEP * 0.99
            run = lengths[1] * abs(points[0][3] - width) / step
            length = max(scene.TAPER, run)
            if opposite.mouth or opposite.fade:
                length = min(length, lengths[-1])
        elif self.fade:
            length, width = self.fade
            require(width < points[0][3], "not a narrowing fade")
        else:
            return
        for i, s in enumerate(lengths):
            if s >= length:
                break
            x, y, z, w = points[i]
            points[i] = (x, y, z, width + (w - width) * s / length)


@dataclass
class _Branch:
    road: dict
    points: list
    ends: dict = field(default_factory=dict)

    def connect(self, side, plan, fades):
        name = self.road["id"]
        k = ENDS[side]
        step = 1 if k == 0 else -1
        line = self.points[::step]
        # A layout may terminate at the centre of the first new raster cell.
        near = abs(line[0][1] - plan._strip.seam) <= CELL_SIZE
        parent, fork = plan.matches.pop((name, side), (None, None)) if near else (None, None)
        mouth = _match(plan, line[0], self.road, side, parent) if near else None
        fade = fades.pop((name, side), None) if line[0] == tuple(self.road["knots_xy"][k]) else None
        require(not (mouth and fade), f"{name}: fade at inherited mouth")
        if fork is not None:
            # A fork leaves across the incoming tangent rather than following
            # the lane through the wood. Tie its first station to the old tip.
            skip, stations = fork
            require(stations and mouth, "missing fork")
            approach = [(number(x, -1e6), number(y, -1e6)) for x, y in stations]
            line[: integer(skip, 1, len(line) - 2)] = [mouth.tip[:2], *approach]
        elif mouth:
            _align(line, mouth)
        elif fade:
            distance, width = fade
            _fade(line, number(distance, 1))
            number(width, 1)
        elif near:
            plan.looks.append(f"{name} {side}: no inherited mouth at {line[0][0]:.1f}")
        self.ends[side] = _End(mouth, fade)
        self.points = line[::step]

    def emit(self, node, elevation, rut):
        expected = road_strip.RUT if rut or self.road["kind"] == "track" else road_strip.GRAVEL
        require(road_strip.texture(node) == expected, "wrong new road layer")
        points = scene.knots(node)
        xy = np.asarray(self.points, dtype=np.float32)
        require(np.array_equal(np.asarray(points)[:, :2], xy), "new road order or geometry changed")
        points = [(x, y, elevation(x, y), w) for x, y, _, w in points]
        self.ends["start"].apply(points, rut, self.ends["end"])
        points.reverse()
        self.ends["end"].apply(points, rut, self.ends["start"])
        return scene._spline(node, points[::-1])


def _reach(copies, strip, record):
    """Bridge a short dead end on its surveyed last chord, retaining all prior knots."""
    found = [(c, side) for c in copies for side in ENDS.values() if c.xy[side] == tuple(record["end_xy"])]
    require(len(found) == 1, "missing or ambiguous stock trail")
    copy, side = found[0]
    require(copy.partner is None and copy.kind == record.get("surface", "track"), "wrong trail surface")
    x, y, z, width = copy.points[side]
    px, py = copy.xy[1 if side == 0 else -2]
    dx, dy = x - px, y - py
    require((dx, dy) == tuple(record["delta_xy"]) and width == record["width_u"] and dy, "wrong trail chord")
    ratio = (strip.seam - y) / dy
    require(
        0 < ratio <= MAX_CHORDS and dist((x, y), (x + dx * ratio, strip.seam)) <= 2 * scene.TAPER,
        "trail extension too long",
    )
    point = (x + dx * ratio, strip.seam, z, width)
    copy.points.insert(0 if side == 0 else len(copy.points), point)
    return id(copy), side


class Plan:
    """The mask inputs, unresolved LOOKs and ordered provenance of one join."""

    def __init__(self, parent, strip, trails):
        """Read the real strip once; never use a layout as a surrogate parent."""
        self._strip = strip
        self._copies = road_strip.capture(parent, strip)
        self.reached = unique(
            (_reach(self._copies, strip, entry), (label(entry["id"]), entry.get("side"))) for entry in trails
        )
        self._mouths = _mouths(self._copies, strip.seam)
        self._branches = []
        self.roads = []
        self.captured = []
        self.looks = road_strip.loose_ends(self._copies, strip, parent.shape[1] * CELL_SIZE / 2)
        self.sources = []
        for c in self._copies:
            self.sources.append(dict(parent=c.parent, partner=c.partner))
            if not c.overlay:
                self.captured.append(dict(parent=c.parent, kind=c.kind, knots_xy=np.array(c.xy)))

    def _add(self, road, fades):
        points = [tuple(map(float, p)) for p in road["knots_xy"]]
        require(
            road["kind"] in ("gravel", "track") and len(points) >= scene.MIN_KNOTS and np.isfinite(points).all(),
            "invalid road",
        )
        for run in road_strip.sections(points, self._strip.old):
            bank = [c for c in self._copies if c.kind == road["kind"] and not c.overlay]
            gap = road_strip.deviation(run, bank)
            if gap > road["width_u"] / 2:
                self.looks.append(f"{road['id']}: ignored captured redraw up to {gap:.1f} from parent")
        visits = [
            run for run in road_strip.sections(points, self._strip.new) if any(y != self._strip.seam for _, y in run)
        ]
        for side, k in ENDS.items():
            if (road["id"], side) in self.matches:
                count = sum(abs(run[k][1] - self._strip.seam) <= CELL_SIZE for run in visits)
                require(count <= 1, "ambiguous surveyed visit")
        for run in visits:
            branch = _Branch(road, run)
            for side in ENDS:
                branch.connect(side, self, fades)
            low, high = sorted(self._strip.new)
            require(all(low <= y <= high for _, y in branch.points), f"{road['id']}: join leaves new ground")
            branch.points = road_strip.supported(branch.points)
            self._branches.append(branch)
            new = dict(road, knots_xy=np.array(branch.points))
            new.pop("curve_xy", None)
            self.roads.append(new)
            joins = {k: e.mouth.copy.parent for k, e in branch.ends.items() if e.mouth}
            for layer in _layers(road):
                self.sources.append(dict(layout=road["id"], layer=layer, joins=joins))

    def splines(self, nodes, elevation):
        """Return copies followed by the new layers. elevation(x,y) supplies final world Z."""
        for mouth in self._mouths:
            key = id(mouth.copy), mouth.side
            if key in self.reached:
                x, y, _, width = mouth.tip
                mouth.copy.points[mouth.side] = (x, y, elevation(x, y), width)
        output = [scene._spline(c.node, c.points) for c in self._copies]
        layers = ((b, layer) for b in self._branches for layer in _layers(b.road))
        output.extend(b.emit(n, elevation, layer == "rut") for n, (b, layer) in zip(nodes, layers, strict=True))
        return list(road_strip.distinct(output))


def _layers(road):
    return ("gravel", "rut") if road["kind"] == "gravel" else ("track",)


def _strip(rows, *, shift_rows, seam_row, copied_is_south):
    integer(shift_rows, 1, rows - 1)
    integer(seam_row, 1, rows - shift_rows)
    require(type(copied_is_south) is bool, "unknown advance direction")
    scale = CELL_SIZE if copied_is_south else -CELL_SIZE
    rim = -rows * scale / 2
    return road_strip.Strip(rim, rim + seam_row * scale, shift_rows * scale)


def plan(parent, roads, *, fades=(), trails=(), matches=(), **geometry):
    """Pass shift_rows (positive), seam_row and copied_is_south as keywords.

    Count seam_row from the copied edge, including skirt.

    Explicit fades map (layout id, 'start'|'end') to (length, tip width) in
    game units. Never infer that a missing road is permission to fade one.
    """
    result = Plan(parent, _strip(parent.shape[0], **geometry), trails)
    pending = dict(fades)
    result.matches = unique(((label(name), side), (integer(index), fork)) for name, side, index, fork in matches)
    for road in unique((road["id"], road) for road in roads).values():
        result._add(road, pending)
    require(not pending, f"unknown or captured fade {list(pending)}")
    require(not result.matches, "missing surveyed approach")
    for mouth in result._mouths:
        target = result.reached.get((id(mouth.copy), mouth.side))
        if target is not None:
            name, side = target
            require(
                len(mouth.users) == 1 and mouth.users[0][0] == name and side in (None, mouth.users[0][1]),
                "extension does not meet its own trail",
            )
        if not mouth.users:
            result.looks.append(f"parent {mouth.copy.parent}: no approach at {mouth.tip[0]:.1f}")
    return result
