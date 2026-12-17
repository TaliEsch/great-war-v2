"""Project stored Detour triangles on CPD cell centres; geometry, not path finding."""

from dataclasses import dataclass

import numpy as np

from tools.twwf.validation import require

from . import identity
from .cpd import CELL_SIZE, RESERVE_LANE, Passability
from .gpd import META, Navigation
from .mesh_diff import compare_mesh


def _span(axis, a, b, c):
    return slice(axis.searchsorted(min(a, b, c)), axis.searchsorted(max(a, b, c), side="right"))


def _triangle(mask, x, y, points):
    a, b, c = points
    ax, _, ay = a
    bx, _, by = b
    cx, _, cy = c
    area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
    require(area != 0, "degenerate GPD triangle")
    i = _span(x, ax, bx, cx)
    j = _span(y, ay, by, cy)
    u = x[i, None]
    v = y[None, j]
    turn = np.greater_equal if area > 0 else np.less_equal
    mask[i, j] |= (
        turn((bx - ax) * (v - ay) - (by - ay) * (u - ax), 0)
        & turn((cx - bx) * (v - by) - (cy - by) * (u - bx), 0)
        & turn((ax - cx) * (v - cy) - (ay - cy) * (u - cx), 0)
    )


def triangles_at(tile, point):
    """Return polygon index and vertex indices for each triangle covering one horizontal point."""
    x, y = (np.array([a]) for a in point)
    hits = {}
    for index, polygon in enumerate(tile.polygons):
        mask = np.zeros((1, 1), dtype=bool)
        _triangle(mask, x, y, (tile.vertices[i] for i in polygon[1:4]))
        if mask.item():
            hits[index] = polygon[1:4]
    return hits


def coverage(mesh, shape):
    """Return an X-major CPD mask of centres on or inside at least one triangle."""
    occupied = np.zeros(shape, dtype=bool)
    x, y = ((np.arange(n) + 0.5 - n / 2) * CELL_SIZE for n in shape)
    for tile in mesh.slots:
        if tile:
            for polygon in tile.polygons:
                _triangle(occupied, x, y, (tile.vertices[i] for i in polygon[1:4]))
    return occupied


@dataclass(frozen=True)
class _Pair:
    pins: dict
    flags: np.ndarray
    meshes: dict


def _read(cpd, gpd):
    a, b = cpd.read_bytes(), gpd.read_bytes()
    plane = Passability(a)
    meshes = Navigation(b).meshes
    require(meshes, "no GPD meshes")
    flags = plane.movement.astype(np.uint16) + 256 * plane.primary[:, :, RESERVE_LANE].astype(np.uint16)
    return _Pair(dict(cpd=identity(a), gpd=identity(b)), flags, meshes)


def _compatible(old, new):
    require(old.flags.shape == new.flags.shape, "different CPD shapes")
    require(old.meshes.keys() == new.meshes.keys(), "different GPD mesh sets")
    require(
        all(META.pack(*a.meta) == META.pack(*new.meshes[k].meta) for k, a in old.meshes.items()),
        "different GPD metadata",
    )


def _verify(pair, reference):
    _compatible(reference, pair)
    require(pair.pins["cpd"] == reference.pins["cpd"], "different reference CPD")
    for k, mesh in pair.meshes.items():
        comparison = compare_mesh(reference.meshes[k], mesh)
        require(
            not any(comparison[key] for key in ("added", "removed", "nonlink")),
            f"different non-link GPD data on mesh {k}",
        )


def _transition(old, new, changed):
    return dict(
        lost=int((old & ~new).sum()),
        gained=int((new & ~old).sum()),
        before_inside=int((old & changed).sum()),
        after_inside=int((new & changed).sum()),
        lost_outside=int((old & ~new & ~changed).sum()),
        gained_outside=int((new & ~old & ~changed).sum()),
    )


def occupancy(cpd, gpd, before=None, reference=None):
    """Compare geometric coverage with movement and reserve; optionally require reference equivalence."""
    pair = _read(cpd, gpd)
    results = {}
    report = dict(**pair.pins, shape=pair.flags.shape, meshes=results)
    if reference:
        control = _read(*reference)
        _verify(pair, control)
        report["reference"] = control.pins
    if before:
        previous = _read(*before)
        _compatible(previous, pair)
        changed = previous.flags != pair.flags
        report.update(before=previous.pins, changed=int(changed.sum()))
    values, counts = np.unique(pair.flags, return_counts=True)
    for k, mesh in pair.meshes.items():
        mask = coverage(mesh, pair.flags.shape)
        covered = np.bincount(pair.flags[mask], minlength=int(values[-1]) + 1)
        overlap = {int(v): [int(covered[v]), int(n)] for v, n in zip(values, counts, strict=True)}
        results[k] = dict(count=int(mask.sum()), digest=identity(mask.tobytes())["sha256"], overlap=overlap)
        if before:
            old = coverage(previous.meshes[k], pair.flags.shape)
            results[k]["transition"] = _transition(old, mask, changed)
    return report
