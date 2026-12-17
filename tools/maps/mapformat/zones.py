"""Check reinforcement magnet alignment under the centred, southwest CPD hypothesis."""

from itertools import groupby
from math import floor

import numpy as np

from tools.maps.skirmish import MAGNET
from tools.twwf.validation import require

from . import identity
from .cpd import CELL_SIZE, Passability
from .sob import Objects


def _runs(line):
    return [(int(k), sum(1 for _ in g)) for k, g in groupby(line)]


def zones(sob, cpd):
    """Compare X-major primary records and SOB region bits at child locations."""
    source = cpd.read_bytes()
    plane = Passability(source)
    objects = Objects(sob, sob.read_bytes())
    w, h = plane.movement.shape
    require(objects.cells.shape == (h, w) and objects.doc["region_grid"]["cell"] == CELL_SIZE, "grid mismatch")
    points = []
    for obj in objects.doc["objects"]:
        if obj["type"] != MAGNET:
            continue
        x, y = (floor(a / CELL_SIZE + b / 2) for a, b in zip(obj["xyz"][:2], (w, h), strict=True))
        require(0 <= x < w and 0 <= y < h, "magnet outside grid")
        points.append(
            dict(
                id=obj["id"],
                cell=[x, y],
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
        cpd=identity(source),
        shape=(w, h),
        bounds=objects.doc["bounds"],
        points=points,
        lanes=lanes,
        mid={i: [_runs(records[:, h // 2, i]), _runs(records[w // 2, :, i])] for i in (1, 2)},
    )
