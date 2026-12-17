"""Measure auxiliary TED planes from stored base elevations. No terrain writes."""

from pathlib import Path

import numpy as np

from tools.twwf.validation import require

from . import identity
from .elevation import pinned
from .ted import BASE, PLANES, Terrain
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


def _heights(terrain):
    base = terrain.heights[BASE]
    target = terrain.heights[38].astype(np.int32)
    delta = target - base
    prediction = envelope(base, PASSES - 1).astype(np.int32)
    before = int(np.count_nonzero(prediction != target))
    _step(prediction)
    error = prediction - target
    _step(prediction)
    return dict(
        delta=[int(delta.min()), int(delta.max())],
        raised=int(np.count_nonzero(delta > 0)),
        prior=before,
        next_pass=int(np.count_nonzero(prediction != target)),
        error=[int(error.min()), int(error.max())],
        missing=footprint((error != 0).T),
    )


def _study(pair, table=None):
    name, pin = pair
    data = pinned(Path(name).resolve(strict=True), pin)
    terrain = Terrain(data)
    require(min(terrain.shape) >= KERNEL_WIDTH, "expected TED interior")
    require(
        all(np.array_equal(terrain.heights[BASE], terrain.heights[p]) for p in (37, 39)), "different direct heights"
    )
    masks, table = _bytes(terrain, table)
    return dict(**identity(data), shape=terrain.shape, heights=_heights(terrain), masks=masks), table


def contours(source, holdout=None):
    """Fit relative-height classes once; score any held-out TED without refitting."""
    train, table = _study(source)
    result = dict(train=train)
    if holdout:
        require(source[1] != holdout[1], "same holdout")
        result["holdout"], _ = _study(holdout, table)
    return result
