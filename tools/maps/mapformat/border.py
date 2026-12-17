"""Test the dry Thionville border and straight magnet lanes against projected triangle coverage."""

import numpy as np

from tools.maps.skirmish import MAGNET
from tools.maps.thionville import plan, territory
from tools.twwf.validation import require

from . import identity
from .cpd import CELL_SIZE, RESERVE, RESERVE_LANE, Passability
from .gpd import Navigation
from .occupancy import coverage
from .zones import cell, footprint, runs


def _line(mask, start, end):
    x, y = cell(mask.shape, start)
    i, j = cell(mask.shape, end)
    require((x == i) != (y == j), "expected one axis")
    stripe = mask[min(x, i) : max(x, i) + 1, min(y, j) : max(y, j) + 1].ravel()
    return runs(stripe if i >= x and j >= y else stripe[::-1])


def _lanes(mask, window):
    return [_line(mask, window["anchors"][f"{MAGNET}_{i:03}"], end) for i, end in enumerate(window["exits"])]


def _frame(shape, window):
    (left, bottom), (right, top) = window["bounds"]
    x, y = ((np.arange(n) + 0.5 - n / 2) * CELL_SIZE for n in shape)

    def area(inset):
        return ((left + inset <= x) & (x < right - inset))[:, None] & ((bottom + inset <= y) & (y < top - inset))[
            None, :
        ]

    return area(0), area(plan.RING)


def _profile(mask, window, inside, core):
    border = inside & ~core
    columns = np.flatnonzero(inside.any(axis=1))
    rows = inside.any(axis=0)
    return dict(
        outside=int((mask & ~inside).sum()),
        border=footprint(mask & border),
        core_missing=footprint(core & ~mask),
        lanes=_lanes(mask, window),
        west=int(mask[columns[0], rows].sum()),
        east=int(mask[columns[-1] + 1, rows].sum()),
    )


def border(cpd, gpd, visit):
    """Report the visit frame, edge coverage and ordered lane samples for each mesh."""
    window = dict(zip(("RIDGE", "VALE"), plan.windows(), strict=True))[visit]
    a, b = cpd.read_bytes(), gpd.read_bytes()
    plane = Passability(a)
    shape = plane.movement.shape
    require(shape == (territory.WIDTH, territory.HEIGHT), "unexpected Thionville shape")
    inside, core = _frame(shape, window)
    ring = inside & ~core
    require(np.array_equal(plane.primary[:, :, RESERVE_LANE], ring * RESERVE), "different reserve frame")
    require(not plane.movement[inside].any(), "unexpected movement inside visit")
    meshes = {}
    for key, mesh in Navigation(b).meshes.items():
        meshes[key] = _profile(coverage(mesh, shape), window, inside, core)
    require(meshes, "no GPD meshes")
    return dict(
        cpd=identity(a), gpd=identity(b), visit=visit, ring=footprint(ring), lanes=_lanes(ring, window), meshes=meshes
    )
