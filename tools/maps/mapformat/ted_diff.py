"""Compare the stored grids and all remaining payload leaves, including repeats."""

import numpy as np

from tools.twwf.validation import require

from . import identity
from .ted import Terrain
from .ted_container import leaves
from .ted_content import GRID


def _delta(a, b):
    changed = a != b
    changed = changed.reshape(*a.shape[:2], -1).any(axis=-1)
    y, x = changed.nonzero()
    return dict(
        count=len(y),
        bounds=[int(x.min()), int(y.min()), int(x.max() + 1), int(y.max() + 1)],
        old=np.unique(a[changed], axis=0)[:16].tolist(),
        new=np.unique(b[changed], axis=0)[:16].tolist(),
    )


def compare_ted(before, after):
    """Check for raster changes and separately report other content on matching tree layouts."""
    a, b = before.read_bytes(), after.read_bytes()
    first, last = Terrain(a), Terrain(b)
    require(first.shape == last.shape, "different TED dimensions")
    other = []
    directories = [
        i for i, ((_, a_toc), (_, b_toc)) in enumerate(zip(first.groups, last.groups, strict=True)) if a_toc != b_toc
    ]
    for i, ((p, _, old), (q, _, new)) in enumerate(zip(leaves(first.groups), leaves(last.groups), strict=True)):
        require(p == q, "different TED tree layouts")
        if old != new and not (p[:2] == GRID and p[2:] in first.layers):
            other.append(dict(leaf=i, tags=p, before=identity(old), after=identity(new)))
    grids = {
        f"{p}:{k}": _delta(layer, last.layers[p, k])
        for (p, k), layer in first.layers.items()
        if not np.array_equal(layer, last.layers[p, k])
    }
    return dict(before=identity(a), after=identity(b), grids=grids, other=other, directories=directories)
