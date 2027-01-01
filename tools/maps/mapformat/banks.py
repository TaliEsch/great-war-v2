"""Rounded river centrelines and road-width causeways on the movement grid."""

import numpy as np

from tools.twwf.validation import require

from . import cpd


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
