"""MapSpawnZone in a playable window, separate from ownership and navigation."""

from tools.maps.mapformat.cpd import CELL_SIZE, Passability
from tools.twwf.validation import require

from .plan import RING
from .territory import CELL, HEIGHT, WIDTH, extent


def band(data, bounds):
    """Reserve the four inboard strips of a dry CPD, counting each corner once."""
    base = Passability(data)
    require(base.movement.shape == (WIDTH, HEIGHT) and CELL == CELL_SIZE, "CPD frame")
    cols, rows = extent(bounds)
    left, right = cols.start, cols.stop
    low, high = rows.start, rows.stop
    size, extra = divmod(RING, CELL)
    require(not extra and min(high - low, right - left) > 2 * size, "reserve width")
    for rect in (
        (left, low, right, low + size),
        (left, high - size, right, high),
        (left, low + size, left + size, high - size),
        (right - size, low + size, right, high - size),
    ):
        data = base.reserve(*rect)
        base = Passability(data)
    return data
