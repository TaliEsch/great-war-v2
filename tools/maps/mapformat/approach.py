"""Two separated CPD approaches per objective, before the native path bake."""

import numpy as np
from PIL import Image, ImageFilter

from tools.twwf.validation import require

from . import zones
from .cpd import CELL_SIZE

FOOT = 2  # 5 clear cells abreast
ARMOUR = 5  # 11 clear cells abreast
SPREAD = 16  # half the distance between the two exits to the centre line


def _clear(free, radius):
    image = Image.fromarray(free.astype("uint8"))
    return np.asarray(image.filter(ImageFilter.MinFilter(2 * radius + 1)), dtype=bool)


def _crossing(clear, start, side):
    """Project toward midfield, one row at a time. Widen only through orthogonal neighbours."""
    rows, columns = clear.shape
    x, y = start
    xs = (np.arange(columns) - x) * side
    reachable = (xs == 0) & clear[y]
    step = 1 if y < rows // 2 else -1
    for row in range(y, rows // 2, step):
        # Allow one lateral step, then one vertical step. No diagonal corner cutting.
        choices = reachable.copy()
        choices[1:] |= reachable[:-1]
        choices[:-1] |= reachable[1:]
        # A wood edge can keep an approach beside the other lane at first.
        # Stay on the assigned side; require full separation at midfield.
        reachable = choices & clear[row] & clear[row + step] & (xs >= 0)
        if not reachable.any():
            return None
    offsets = xs[reachable & (xs >= SPREAD)]
    if not offsets.size:
        return None
    return int((x + side * offsets.min() - columns // 2) * CELL_SIZE)


def paired(wide, narrow, start):
    """Find a tank crossing and a foot crossing on opposite sides of this site."""
    for side in (-1, 1):
        tank = _crossing(wide, start, side)
        foot = _crossing(narrow, start, -side)
        if tank is not None and foot is not None:
            return tank, foot
    return None


def approaches(free, sites):
    """Find opposed tank and foot corridors to Y=0. Return possible centre-line Xs, not paths."""
    wide = _clear(free, ARMOUR)
    narrow = _clear(free, FOOT)
    result = {}
    for name, point in sites.items():
        start = zones.cell(free.shape[::-1], point)
        result[name] = paired(wide, narrow, start)
        require(result[name] is not None, "no pair of approaches: " + name)
    return result
