"""Check reinforcement magnet alignment under the centred, southwest CPD hypothesis."""

from itertools import groupby
from math import floor

import numpy as np

from tools.maps.skirmish import MAGNET
from tools.twwf.validation import require

from . import identity
from .cpd import CELL_SIZE, RESERVE, RESERVE_LANE, Passability
from .sob import Objects
from .ted import STEP, Terrain

SKIRT = 8


def runs(line):
    """Describe contiguous runs of integer values in scan order."""
    return [(int(k), sum(1 for _ in g)) for k, g in groupby(line)]


def footprint(mask):
    """Count cells and report half-open bounds on an X-major mask."""
    x, y = mask.nonzero()
    if not len(x):
        return dict(count=0)
    left, bottom, right, top = int(x.min()), int(y.min()), int(x.max()) + 1, int(y.max()) + 1
    bounds = [left, bottom, right, top]
    w, h = mask.shape
    edges = [(i - n / 2) * CELL_SIZE for i, n in zip(bounds, (w, h, w, h), strict=True)]
    return dict(count=len(x), bounds=bounds, world=edges)


def _ring(plane, objects):
    mask = plane.primary[:, :, RESERVE_LANE] == RESERVE
    bounds = footprint(mask)
    overlaps = {}
    for k, v in objects.slots.items():
        region = (objects.cells.T & (1 << v)) != 0
        overlaps[k] = dict(full=footprint(region), reserve=footprint(mask & region))
    return dict(footprint=bounds, regions=overlaps)


def pair(sob, cpd):
    """Read co-sized southwest SOB and CPD rasters and return the CPD identity."""
    source = cpd.read_bytes()
    plane = Passability(source)
    objects = Objects(sob, sob.read_bytes())
    w, h = plane.movement.shape
    require(objects.cells.shape == (h, w) and objects.doc["region_grid"]["cell"] == CELL_SIZE, "grid mismatch")
    return objects, plane, identity(source)


def cell(shape, point):
    """Project a world coordinate into its centred half-open raster cell."""
    index = tuple(floor(a / CELL_SIZE + n / 2) for a, n in zip(point, shape, strict=True))
    require(all(0 <= i < n for i, n in zip(index, shape, strict=True)), "magnet outside grid")
    return index


def lane(start, step, inside, reserved):
    """Walk by one cell, outward to the edge and inward through the first field cell.

    The caller projects the points: retain sub-cell offsets for signed world sites.
    A missing reserve behind the magnet invalidates a saved lane, but generation
    must keep that whole approach clear even before the reserve has been verified.
    """
    x, y = start
    dx, dy = step
    require(bool(dx) != bool(dy), "arrival direction")
    while inside(x, y):
        yield x, y, False
        x -= dx
        y -= dy
    x, y = start
    while inside(x, y):
        yield x, y, True
        if not reserved(x, y):
            return
        x += dx
        y += dy
    raise ValueError("arrival does not reach the field")


def zones(sob, cpd):
    """Compare X-major primary records and SOB region bits at child locations."""
    objects, plane, source = pair(sob, cpd)
    w, h = plane.movement.shape
    points = []
    for obj in objects.doc["objects"]:
        if obj["type"] != MAGNET:
            continue
        x, y = cell((w, h), obj["xyz"][:2])
        points.append(
            dict(
                id=obj["id"],
                cell=[x, y],
                xy=obj["xyz"][:2],
                centre=[(x + 0.5 - w / 2) * CELL_SIZE, (y + 0.5 - h / 2) * CELL_SIZE],
                primary=plane.primary[x, y].tolist(),
                secondary=plane.secondary[x, y].tolist(),
                regions=[k for k, v in objects.slots.items() if int(objects.cells[y, x]) & (1 << v)],
            )
        )
    records = np.concatenate([plane.primary, plane.secondary], axis=2)
    lanes = []
    for lane in records.transpose(2, 0, 1):
        values, counts = np.unique(lane, return_counts=True)
        lanes.append(dict(zip(values.tolist(), counts.tolist(), strict=True)))
    return dict(
        sob=identity(objects.data),
        cpd=source,
        shape=(w, h),
        bounds=objects.doc["bounds"],
        points=points,
        ring=_ring(plane, objects),
        lanes=lanes,
        mid={i: [runs(records[:, h // 2, i]), runs(records[w // 2, :, i])] for i in (1, 2)},
    )


def _offsets(z, layer):
    a = layer * STEP
    return dict(
        unequal=int((z != a).sum()),
        mae=float(np.abs(z - a).mean()),
        offsets=[[int((z != np.roll(a, (dy, dx), axis=(0, 1))).sum()) for dx in (-1, 0, 1)] for dy in (-1, 0, 1)],
    )


def _axes(a):
    h, w = a.shape
    return [runs(a[h // 2]), runs(a[:, w // 2])]


def registration(sob, cpd, ted):
    """Check CPD against TED elevations and the SOB capturable mask on the same grid."""
    objects, plane, source = pair(sob, cpd)
    raw = ted.read_bytes()
    terrain = Terrain(raw)
    require(terrain.shape == objects.cells.shape, "registration shape mismatch")
    z = plane.elevations
    require(np.isfinite(z).all(), "invalid CPD elevation")
    ring = plane.primary[:, :, RESERVE_LANE].T == RESERVE
    regions = objects.cells & sum(1 << v for k, v in objects.slots.items() if k.startswith("Capturable_Region_"))
    return dict(
        ted=identity(raw),
        sob=identity(objects.data),
        cpd=source,
        deltas={p: _offsets(z, layer) for p, layer in terrain.heights.items()},
        edge=_axes(ring),
        skirt=_axes(plane.movement.T == SKIRT),
        ambiguous=footprint(((regions & (regions - 1)) != 0).T),
        blank=footprint(((regions == 0) & ring).T),
        axes=_axes(regions),
        height_range=[float(z.min()), float(z.max())],
    )
