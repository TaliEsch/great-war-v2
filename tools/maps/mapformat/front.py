"""Paint measured, terrain-following claims and four edge reserves for an advance."""

from math import dist

import numpy as np

from tools.maps.fort_grid import PERIOD, PHASES, span
from tools.maps.grid import lattice
from tools.twwf.validation import integer, require

from . import approach, zones
from .cpd import BRUSH, CELL_SIZE

# Keep the original magnets' directions, removing the middle back pair.
LANES = {
    "000": ("S", 0, 1),
    "002": ("S", 0, 1),
    "003": ("N", 0, -1),
    "005": ("N", 0, -1),
    "006": ("A", 1, 0),
    "007": ("B", -1, 0),
    "008": ("X", 1, 0),
    "009": ("Y", -1, 0),
}
GAP = (5480, 6080)
EDGE = 800
SIDE = 3300
DEPTH = (1540, 5540)
REACH = 9700
NEAR = 7600
FAR = 12400
SPACING = (21600, 30100)
SIDE_GAP = 80
STOCK_MARGIN = 1040
MIDDLE = 5000
MAX_BLOCKED = 0.17
MAX_CENTRE = 0.28
MAX_RATIO = 1.1


def ring(shape, spec):
    """Derive all four continuous strips. No unprotected gap at a corner."""
    result = np.zeros(shape, bool)
    (west, low), (east, high) = spec["bounds"]
    require(west == -east and low == -high, "off-centre field")
    thickness = integer(spec["edge"], 1)
    left, bottom = zones.cell(shape[::-1], (west, low))
    right, top = zones.cell(shape[::-1], (east, high))
    back = STOCK_MARGIN // CELL_SIZE
    require(left + thickness < right - thickness and bottom + back < top - back, "no interior")
    result[bottom:top, left:right] = True
    result[bottom + back : top - back, left + thickness : right - thickness] = False
    return result


def geometry(shape, spec):
    """Return territory edges at every X cell centre; measure the actual snapped neutral band."""
    (west, low), (east, high) = spec["bounds"]
    rows, columns = shape
    x = (np.arange(columns) + 0.5 - columns / 2) * CELL_SIZE
    y = (np.arange(rows) + 0.5 - rows / 2) * CELL_SIZE
    points = np.array(
        [[integer(u, west, east), integer(a, low, high), integer(b, low, high)] for u, a, b in spec["lines"]]
    )
    require(
        points.size and points[0, 0] == west and points[-1, 0] == east and (np.diff(points[:, 0]) > 0).all(),
        "incomplete front",
    )
    lines = [np.rint(np.interp(x, points[:, 0], p) / CELL_SIZE) * CELL_SIZE for p in points.T[1:]]
    a, b = lines
    require(np.all((b - a >= GAP[0]) & (b - a <= GAP[1])) and np.ptp(a) and np.ptp(b), "front gap or straight line")
    return x, y[:, None], a, b


def claims(layer, spec, seam, sectors):
    """Replace only the six capturable bits. Keep both rear bands whole, not neutral slivers."""
    x, y, a, b = geometry(layer.cells.shape, spec)
    (west, low), (east, high) = spec["bounds"]
    north = integer(spec["rear"], 1, high)
    require(np.all(a > seam) and np.all(b < north), "empty flank")
    playable = (x >= west) & (x < east) & (y >= low) & (y < high)
    bits = {k: np.uint64(1 << layer.slots[name]) for k, name in sectors.items()}
    require(
        {name for name in layer.slots if name.startswith("Capturable_Region_")} == set(sectors.values()), "claim labels"
    )
    cuts = {"S": y < seam, "N": y >= north}
    for pair, region in [("AB", (y >= seam) & (y < a)), ("XY", (y >= b) & (y < north))]:
        split = integer(spec["split"][pair], west + 1, east - 1)
        cuts[pair[0]] = region & (x < split)
        cuts[pair[1]] = region & (x >= split)
    cells = layer.cells & ~np.bitwise_or.reduce(list(bits.values()))
    for key, mask in cuts.items():
        cells[playable & mask] |= bits[key]
    return cells


def _flags(sites, x, a, b, east):
    setbacks = {}
    for flank, line, sign in [("AB", a, 1), ("XY", b, -1)]:
        first, last = [sites[k] for k in flank]
        require(first[0] < 0 < last[0] and first[1] != last[1], "unstaggered flags")
        depths = sorted(abs(p[1]) for p in [first, last])
        require(depths[0] <= NEAR and depths[1] <= FAR, "flag too deep")
        values = []
        for u, v in [first, last]:
            require(abs(u) <= east - SIDE and v * sign < 0, "flag range")
            values.append((line[np.argmin(abs(x - u))] - v) * sign)
        require(min(values) > 0, "flag beyond front")
        setbacks[flank] = min(values)
    require(setbacks["AB"] < setbacks["XY"], "attacker not forward")


def _entrances(spec, sites, x, a, b):
    require(spec["exits"].keys() == LANES.keys(), "eight entrances")
    for name, (role, dx, dy) in LANES.items():
        u, v = spec["exits"][name]
        if dy:
            require(v * dy < 0, "wrong back")
            continue
        sign = 1 if role in "AB" else -1
        front = a if sign > 0 else b
        behind = sign * (front - v)
        # Require clearance to the kink as well as to the same-column boundary.
        require(u * dx < 0 and sign * (v - sites[role][1]) > 0, "wrong flank or behind flag")
        require(np.all(behind[abs(x - u) < EDGE + CELL_SIZE] >= EDGE), "entrance too close to front")


def verify(shape, spec, sites):
    """Screen all sites against the final raster, not the curves before snapping."""
    x, _, a, b = geometry(shape, spec)
    east, high = spec["bounds"][1]
    for key in "SN":
        u, v = sites[key]
        require(lattice(u, v) and abs(u) <= REACH and DEPTH[0] <= high - abs(v) <= DEPTH[1], "command range")
    require(SPACING[0] <= dist(sites["S"], sites["N"]) <= SPACING[1], "command separation")
    _flags(sites, x, a, b, east)
    _entrances(spec, sites, x, a, b)


def measure(shared, plane, spec, sites, sectors):
    """Check balance, cover and edges across the *delivered* shared layers."""
    cell = shared.cells
    x, y, _, _ = geometry(cell.shape, spec)
    (west, low), (east, high) = spec["bounds"]
    area = (x >= west) & (x < east) & (y >= low) & (y < high)
    reserve = ring(cell.shape, spec)
    blocked = plane.movement.T != 0
    require(not np.any(reserve & (plane.movement.T != BRUSH) & blocked), "blocked strip")
    for key, (u, v) in sites.items():
        hq = key in "SN"
        for px, py in [(u, v), *span((u, v))] if hq else [(u, v)]:
            near = (x - px) ** 2 + (y - py) ** 2 < (EDGE + CELL_SIZE if hq else 200 + CELL_SIZE) ** 2
            require(not (near & blocked).any(), "blocked near " + key)
    middle = area & (abs(y) < MIDDLE)
    require(blocked[area].mean() <= MAX_BLOCKED and blocked[middle].mean() <= MAX_CENTRE, "too much marked ground")
    approach.approaches(area & ~blocked & ~reserve, sites)
    counts = []
    for keys in ["SAB", "NXY"]:
        bits = sum(1 << shared.slots[sectors[k]] for k in keys)
        counts.append(int(((cell & bits != 0) & area & ~blocked & ~reserve).sum()))
    require(max(counts) <= MAX_RATIO * min(counts) and min(counts) > 0, "uneven buildable ground")
    return counts


def sites(spec):
    """Derive the captured command from the old coordinates, never a hand-fitted replacement."""
    x, y = spec["home"]
    shift = integer(spec["scene"]["shift"], 1) * CELL_SIZE
    require("S" not in spec["sites"], "override captured command")
    return {"S": [x, y - shift], **spec["sites"]}


def _edges(east, width):
    # Furthest endpoint of a horizontal trench within the default side margin.
    # Endpoints differ by one whole X period from their centres.
    limit = east - STOCK_MARGIN
    inner = east - integer(width, 1) * CELL_SIZE
    for sign in (-1, 1):
        gap = min((limit - sign * phase) % PERIOD[0] for phase, _ in PHASES)
        require(0 <= inner - (limit - gap) <= SIDE_GAP, "side strip loses a site or leaves a gap")


def validate(spec):
    """Only an explicit new layout uses 4v4. The old comparison keeps its own pinned recipe."""
    (west, low), (east, high) = spec["bounds"]
    require(spec["sites"].keys() == set("NABXY") and spec["split"].keys() == {"AB", "XY"}, "field sites")
    require(spec["exits"].keys() == LANES.keys() and spec["north"].keys() == {"X", "Y"}, "field lanes")
    if "magnets" in spec:
        names = spec["magnets"]
        require(
            isinstance(names, dict)
            and len(names) == len(LANES)
            and set(names.values()) == LANES.keys()
            and all(len(k) == len("000") and k.isascii() and k.isdigit() for k in names),
            "magnet names",
        )
    positions = list(sites(spec).values()) + list(spec["exits"].values())
    require(len(set(map(tuple, positions))) == len(positions), "coincident sites")
    for x, y in positions:
        integer(x, west, east - 1)
        integer(y, low, high - 1)
    for x, y, bend in spec["north"].values():
        require(
            lattice(integer(x, west, east - 1), integer(y, 1, high - 1)) and integer(bend, -1, 1) != 0, "bad template"
        )
    shift = spec["scene"]["shift"] * CELL_SIZE
    require(isinstance(spec.get("survey"), dict) and isinstance(spec["scene"].get("routes"), dict), "survey plan")
    require(west == -east and low == -high and shift % PERIOD[1] == 0, "unaligned strip")
    _edges(east, spec["edge"])
    require(high - shift <= 0 < spec["home"][1] < high, "captured command")
