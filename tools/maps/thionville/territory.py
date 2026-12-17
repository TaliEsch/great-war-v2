"""Replace only capturable bits in an authenticated Belleau SHARED editor tree."""

from binascii import unhexlify
from bisect import bisect_left, bisect_right
from functools import lru_cache
from itertools import combinations

import numpy as np

from tools.maps import mapio
from tools.maps.skirmish import REGIONS
from tools.twwf.validation import number, require

STEM = mapio.MODEL["files"]["belleau"]
BITS = {"Capturable_Region_" + mapio.SECTORS[key]: 1 << bit for bit, key in enumerate(mapio.ROWS[STEM], 20)}
OWNERS = {bit: name for name, bit in BITS.items()}
MASK = sum(BITS.values())
CELL = 40
WIDTH, HEIGHT = mapio.RASTER_COLS, mapio.RASTER_ROWS
X, Y = WIDTH * CELL // 2, HEIGHT * CELL // 2
BOX_SIZE = 4
WORD = np.dtype("<u8")


def _grid(root):
    require(BITS.keys() == REGIONS, "unexpected Belleau territory set")
    return mapio.territory_payload(root, STEM, CELL)


@lru_cache(maxsize=2)
def _decode(text):
    # Cache immutable text, never a mutable tree. Recheck declarations on every lookup.
    require(type(text) is str and len(text) == WIDTH * HEIGHT * WORD.itemsize * 2, "wrong region payload size")
    cells = np.frombuffer(unhexlify(text), dtype=WORD).reshape(HEIGHT, WIDTH)
    owners = cells & MASK
    require(not np.any(owners & (owners - 1)), "multiple owners in one cell")
    return cells


def _span(low, high, extent):
    number(low, -extent, extent)
    number(high, -extent, extent)
    centres = range(-extent + CELL // 2, extent, CELL)
    start, end = bisect_left(centres, low), bisect_left(centres, high)
    require(start < end, "territory must contain cell centres")
    return slice(start, end)


def extent(bounds):
    """Half-open cell-centre spans, in CPD (x,y) order, shared with the SOB claims."""
    (left, bottom), (right, top) = bounds
    return _span(left, right, X), _span(bottom, top, Y)


def _rectangles(zones):
    require(isinstance(zones, dict) and zones.keys() == BITS.keys(), "expected all six territory labels")
    result = {}
    for name, box in zones.items():
        require(isinstance(box, (tuple, list)) and len(box) == BOX_SIZE, "expected rectangle")
        left, bottom, right, top = box
        result[name] = extent(((left, bottom), (right, top)))[::-1]
    # Reject even a sliver of world overlap that contains no cell centre.
    for a, b in combinations(zones.values(), 2):
        require(a[2] <= b[0] or b[2] <= a[0] or a[3] <= b[1] or b[3] <= a[1], "overlapping territories")
    return result


def paint(root, zones):
    """Paint half-open world rectangles by cell centre, clearing old claims and homes elsewhere."""
    rectangles = _rectangles(zones)
    raw = _grid(root)
    cells = _decode(raw.text) & ~np.uint64(MASK)
    for name, area in rectangles.items():
        cells[area] |= BITS[name]
    raw.text = cells.astype(WORD, copy=False).tobytes().hex().upper()


def _index(point, extent):
    require(number(point, -extent, extent) < extent, "outside territory grid")
    return bisect_right(range(-extent, extent, CELL), point) - 1


def at(root, x, y):
    """Look up a world point in its half-open cell. Raw starts southwest, unlike a height image."""
    col, row = _index(x, X), _index(y, Y)
    cells = _decode(_grid(root).text)
    return OWNERS.get(int(cells[row, col]) & MASK)
