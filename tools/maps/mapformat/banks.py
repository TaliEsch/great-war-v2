"""Rounded river centrelines and road-width causeways on the movement grid."""

import numpy as np

from tools.twwf.validation import require

from . import cpd

MIN_REACH = 12
FORK_ARMS = 2


def bends(points):
    """Use an eight-cell tangent on either side, shortened at close survey knots."""
    result = [points[0]]
    for index, p in enumerate(points[1:-1], 1):
        arms = points[[index - 1, index + 1]] - p
        lengths = np.linalg.norm(arms, axis=1)
        require(np.all(lengths > 0), "duplicate water knot")
        radius = min(8 * cpd.CELL_SIZE, 0.49 * lengths.min())
        a, b = arms * (radius / lengths[:, None])
        if np.linalg.norm(a + b) < 0.1 * cpd.CELL_SIZE:
            result.append(p)
        else:
            for t in np.linspace(0, 1, 6):
                result.append(p + a * (1 - t) ** 2 + b * t**2)
    return np.asarray([*result, points[-1]])


def reaches(layout):
    """Use one centreline for terrain, crossings and collision. Keep canal alignments."""
    streams = layout.get("streams", ())
    if "river" not in layout:
        return streams
    return [
        dict(s, pts_xy=bends(np.asarray(s["pts_xy"], dtype=float)))
        if s.get("movement") == "Pit" and s.get("kind") != "canal"
        else s
        for s in streams
    ]


def shoulders(render):
    """The normal surface already includes one cell of shoulder. Add another 1 to 1.4."""
    if "river" not in render.spec.raw_json:
        return None
    return render.engine.nd.binary_dilation(render.roads.surface(), structure=np.ones((3, 3)))


def _pocket(patch, banks, editable):
    """Require two separate dry crossings, not a source, map edge or captured bank."""
    if not editable.all():
        return False
    y, x = np.nonzero(patch)
    if not len(y) or np.hypot(np.ptp(y), np.ptp(x)) + 1 >= MIN_REACH:
        return False
    # The crop includes a one-cell border. Only count gaps that actually touch.
    neighbours = np.concatenate([banks[y + dy, x + dx] for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0))])
    return np.unique(neighbours[neighbours > 0]).size >= FORK_ARMS


def _slivers(wet, dry, editable):
    """Keep every two-cell shelf; dry only narrow tails beside a causeway."""
    wider = np.zeros_like(wet)
    square = wet[:-1, :-1] & wet[1:, :-1] & wet[:-1, 1:] & wet[1:, 1:]
    for y in (0, 1):
        for x in (0, 1):
            wider[y : y + len(square), x : x + square.shape[1]] |= square
    near = dry[2:, 1:-1] | dry[:-2, 1:-1] | dry[1:-1, 2:] | dry[1:-1, :-2]
    tails = wet & ~wider & editable
    inside = np.zeros_like(wet)
    inside[1:-1, 1:-1] = near
    return tails & inside


def join_forks(nd, wet, dry, editable):
    """Fill tiny scraps of water between the two arms of a road fork."""
    if not dry.any():
        return
    fill = _slivers(wet, dry, editable)
    wet[fill] = False
    dry[fill] = True
    neighbours = np.ones((3, 3), bool)
    water, _ = nd.label(wet, neighbours)
    crossings, count = nd.label(dry, neighbours)
    if count < FORK_ARMS:
        return
    for tag, box in enumerate(nd.find_objects(water), 1):
        if any(
            s.start == 0 or s.stop == size or s.stop - s.start >= MIN_REACH
            for s, size in zip(box, wet.shape, strict=True)
        ):
            continue
        window = tuple(slice(s.start - 1, s.stop + 1) for s in box)
        patch = water[window] == tag
        if _pocket(patch, crossings[window], editable[window]):
            wet[window][patch] = False
            dry[window][patch] = True
