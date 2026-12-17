"""Measure auxiliary TED planes from stored base elevations. No terrain writes."""

from pathlib import Path

import numpy as np

from tools.twwf.validation import require

from . import identity
from .design import design
from .elevation import pinned
from .ted import BASE, PLANES, STEP, Terrain
from .zones import footprint

BYTE = 821
DIMENSIONS, KERNEL_WIDTH = 2, 3
PASSES = 300
# SW, SE, NW, NE, east and north relative to the stored sample.
STENCIL = ((-1, -1), (-1, 1), (1, -1), (1, 1), (0, 1), (1, 0))


def _step(grid):
    vertical = grid[:-2] + 2 * grid[1:-1] + grid[2:]
    mean = (vertical[:, :-2] + 2 * vertical[:, 1:-1] + vertical[:, 2:] + 8) // 16
    interior = grid[1:-1, 1:-1]
    np.maximum(interior, mean, out=interior)


def envelope(base, passes=PASSES):
    """Predict plane 38 from encoded dry heights, preserving borders. Not a native replacement."""
    require(
        isinstance(base, np.ndarray)
        and base.dtype == np.dtype("<i2")
        and base.ndim == DIMENSIONS
        and base.size
        and base.min() > 0,
        "expected dry TED heights",
    )
    require(type(passes) is int and passes >= 0, "invalid pass count")
    grid = base.astype(np.int32)
    for _ in range(passes):
        _step(grid)
    return grid.astype("<i2")


def _classes(base):
    grid = base.astype(np.int32)
    padded = np.pad(grid, 1, mode="edge")
    classes = np.zeros_like(grid)
    for y, x in STENCIL:
        shifted = padded[1 + y : 1 + y + grid.shape[0], 1 + x : 1 + x + grid.shape[1]]
        classes = classes * 3 + np.sign(shifted - grid) + 1
    return classes


def _fit(classes, values):
    histogram = np.bincount((classes * 256 + values).ravel(), minlength=256 * 3 ** len(STENCIL)).reshape(-1, 256)
    return np.where(histogram.any(axis=1), histogram.argmax(axis=1), -1)


def _bytes(terrain, table):
    masks = {p: terrain.layers[p, BYTE] for p in PLANES}
    # Keep the last two rows and columns out of the fit and report their disagreements separately.
    interior = np.s_[:-2, :-2]
    classes = _classes(terrain.heights[BASE])[interior]
    observed = masks[BASE][interior]
    if table is None:
        table = _fit(classes, observed)
    predicted = table[classes]
    special = np.zeros(terrain.shape, dtype=bool)
    special[-2, :-1] = special[:-1, -2] = True
    different = masks[BASE] != masks[37]
    return dict(
        trained=int(np.count_nonzero(table >= 0)),
        cells=int(classes.size),
        unseen=int(np.count_nonzero(predicted < 0)),
        wrong_known=int(np.count_nonzero((predicted >= 0) & (predicted != observed))),
        unequal_36_37=int(np.count_nonzero(different)),
        special=int(np.count_nonzero(special)),
        off_band=int(np.count_nonzero(different ^ special)),
        unequal_37_38=int(np.count_nonzero(masks[37] != masks[38])),
        values={p: np.unique(masks[p]).tolist() for p in PLANES},
    ), table


def _selective(prediction, target):
    # Oracle control only: freeze exact cells, without clipping any individual step.
    grid = prediction.copy()
    step = PASSES
    while step < 2 * PASSES and np.any(grid != target) and not np.any(grid > target):
        step += 1
        previous = grid.copy()
        _step(grid)
        np.copyto(grid, previous, where=previous == target)
        if np.array_equal(previous, grid):
            break
    return dict(at=step, wrong=int(np.count_nonzero(grid != target)), over=int(np.count_nonzero(grid > target)))


def _extend(prediction, target, missed):
    # A rising cell may skip the target or reach it and then overshoot.
    selective = _selective(prediction, target)
    # Any common pass for a column must lie between the last undershoot and first overshoot.
    lo = np.full(target.shape[1], PASSES)
    hi = np.full_like(lo, PASSES * 2)
    lo[(prediction < target).any(axis=0)] = PASSES + 1
    hi[(prediction > target).any(axis=0)] = PASSES - 1
    reached = np.zeros_like(missed)
    best, peak = (int(missed.sum()), PASSES), (0, PASSES, 0)
    for step in range(PASSES + 1, 2 * PASSES + 1):
        previous = prediction.copy()
        _step(prediction)
        fixed = np.array_equal(previous, prediction)
        hit = prediction == target
        reached |= hit
        lo[(prediction < target).any(axis=0)] = step + 1
        hi[(prediction > target).any(axis=0) & (hi >= step)] = step - 1
        wrong = int(hit.size - hit.sum())
        if step == PASSES + 1:
            following = wrong
        best = min(best, (wrong, step))
        recovered = int(np.count_nonzero(hit & missed))
        if recovered > peak[0]:
            peak = recovered, step, int(np.count_nonzero(~hit & ~missed))
        if fixed:
            break
    # A fixed point before the horizon cannot later recover any misses.
    lo[(prediction < target).any(axis=0)] = 2 * PASSES + 1
    x = int(np.argmax(lo - hi))
    return dict(
        next_pass=following,
        extension=dict(
            through=step,
            columns=dict(incompatible=int((lo > hi).sum()), tightest=[x, int(lo[x]), int(hi[x])]),
            fixed=fixed,
            best=best,
            peak=peak,
            selective=selective,
            never=int(np.count_nonzero(missed & ~reached)),
            still_low=int(np.count_nonzero(prediction < target)),
        ),
    )


def _copies(field, base, error):
    pixels = field.encode(field.relief())
    z = field.LOW + pixels.astype(float) * (field.HIGH - field.LOW) / 255
    require(np.array_equal(base, (z[::-1] / STEP).astype("<i2")), "wrong imported heights")
    graph = field.graph(pixels)
    require("radius" in graph and len(graph["nodes"]) > 1, "expected copy recipe")
    rx, ry = graph["radius"]
    rim = base.max()
    outside = np.ones_like(base, dtype=bool)
    scores = {}
    patches = {}
    for node in graph["nodes"]:
        require(node["id"] not in scores, "duplicate copy")
        x, row = field.pixel(node["x"], node["y"])
        y = len(base) - 1 - row
        quarter = node.get("quarter", False)
        require(type(quarter) is bool, "invalid quarter flag")
        turn = int(quarter)
        a, b = (ry, rx) if turn else (rx, ry)
        require(a <= x < base.shape[1] - a and b <= y < base.shape[0] - b, "copy outside raster")
        region = np.s_[y - b : y + b + 1, x - a : x + a + 1]
        patch = np.rot90(base[region], turn)
        residual = np.rot90(error[region], turn)
        require(patch.shape == (2 * ry + 1, 2 * rx + 1) and outside[region].all(), "invalid copy window")
        outside[region] = False
        if not scores:
            reference, first = patch, residual
        require(np.array_equal(patch, reference), "unequal copies")
        require((patch[[0, -1]] == rim).all() and (patch[:, [0, -1]] == rim).all(), "unbounded copy")
        scores[node["id"]] = dict(
            xflip=int(np.count_nonzero(residual != residual[:, ::-1])),
            yflip=int(np.count_nonzero(residual != residual[::-1])),
            mass=int(residual.sum()),
            mirror=[k for k, v in patches.items() if np.array_equal(v, residual[:, ::-1])],
            centre=[x, y],
            misses=int(np.count_nonzero(residual)),
            different=int(np.count_nonzero(residual != first)),
        )
        patches[node["id"]] = residual
    require((base[outside] == rim).all() and rim > base.min(), "expected a flat surround")
    return dict(scores=scores, outside=int(np.count_nonzero(error[outside])))


def _peaks(error):
    # Report both lateral halves separately to distinguish two edges from a broad central error.
    results = []
    split = (error.shape[1] + 1) // 2
    for edge, side in (("west", error[:, :split]), ("east", error[:, split:][:, ::-1])):
        if side.any():
            y, d = np.unravel_index(abs(side).argmax(), side.shape)
            results.append(dict(edge=edge, row=int(y), inset=int(d), error=int(side[y, d])))
    return results


def _heights(terrain, copies):
    base = terrain.heights[BASE]
    target = terrain.heights[38].astype(np.int32)
    delta = target - base
    prediction = envelope(base, PASSES - 1).astype(np.int32)
    before = int(np.count_nonzero(prediction != target))
    _step(prediction)
    error = prediction - target
    missed = error != 0
    return dict(
        delta=[int(delta.min()), int(delta.max())],
        raised=int(np.count_nonzero(delta > 0)),
        prior=before,
        **_extend(prediction, target, missed),
        error=[int(error.min()), int(error.max())],
        missing=footprint(missed.T),
        peaks=_peaks(error),
        **(_copies(design(copies), base, error) if copies else {}),
    )


def _study(pair, table=None, copies=None):
    name, pin = pair
    data = pinned(Path(name).resolve(strict=True), pin)
    terrain = Terrain(data)
    require(min(terrain.shape) >= KERNEL_WIDTH, "expected TED interior")
    require(
        all(np.array_equal(terrain.heights[BASE], terrain.heights[p]) for p in (37, 39)), "different direct heights"
    )
    masks, table = _bytes(terrain, table)
    return dict(**identity(data), shape=terrain.shape, heights=_heights(terrain, copies), masks=masks), table


def contours(source, holdout=None, copies=None):
    """Fit relative-height classes once; score any held-out TED without refitting."""
    train, table = _study(source, copies=copies)
    result = dict(train=train)
    if holdout:
        require(source[1] != holdout[1], "same holdout")
        result["holdout"], _ = _study(holdout, table)
    return result
