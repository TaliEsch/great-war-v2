"""Survey or cut an unclaimed east-west belt. Ownership is not placement approval."""

from collections import Counter
from math import ceil

import numpy as np

from tools.maps import skirmish
from tools.maps.fort_grid import PERIOD, PHASES
from tools.maps.thionville import territory
from tools.twwf.validation import integer, require

from . import identity
from .cpd import RESERVE_LANE
from .sob import Objects
from .zones import cell, pair

OPTIONAL = {f"Capturable_Region_{side}_03" for side in ("Allied", "German")}


def _claims(objects):
    names = {key for key in objects.slots if key.startswith("Capturable_Region_")}
    require(skirmish.REGIONS <= names <= skirmish.REGIONS | OPTIONAL, "unexpected capturable regions")
    bits = {1 << objects.slots[name]: name for name in names}
    ownership = objects.cells & sum(bits)
    require(not np.any(ownership & (ownership - 1)), "overlapping claims")
    return bits, ownership


def _band(objects, south, north):
    require(objects.cells.shape == (territory.HEIGHT, territory.WIDTH), "expected sample frame")
    (left, bottom), (right, top) = objects.doc["bounds"]
    for edge in (south, north):
        require(integer(edge, bottom, top) % territory.CELL == 0, "align gap to row edges")
    _, rows = territory.extent(((left, south), (right, north)))
    return rows


def _protect(objects, control, rows):
    require(all(objects.doc[k] == control.doc[k] for k in ("bounds", "region_grid")), "different CTRL frame")
    prefix, suffix = objects.path.stem.removesuffix("_SHARED"), control.path.stem
    require(
        objects.path.stem != prefix and suffix in (prefix + "_ALLIED_CTRL", prefix + "_CTRL"), "different CTRL stem"
    )
    require(not control.slots and not control.cells.any(), "claims on CTRL")
    shared = [o for o in objects.doc["objects"] if o["type"] == skirmish.MAGNET]
    controls = [
        o for o in control.doc["objects"] if o["type"].startswith("CAPTURE_POINT_") or o["type"] == skirmish.MARKER
    ]
    require(
        len(shared) + len(controls) == skirmish.ANCHOR_COUNT
        and Counter(o["type"] for o in controls) == Counter({**dict.fromkeys(skirmish.CLAIMS, 1), skirmish.MARKER: 2}),
        "unexpected anchors",
    )
    for obj in shared + controls:
        _, y = cell(objects.cells.T.shape, obj["xyz"][:2])
        require(not rows.start <= y < rows.stop, f"anchor in gap: {obj['id']}")


def _midpoints(shape, bounds, south, north):
    # On this frame Basic centres sit on X seams, but in the middle of Y rows.
    (left, _), (right, _) = bounds
    for dx, dy in sorted(PHASES):
        for y in range(south + (dy - south) % PERIOD[1], north, PERIOD[1]):
            for x in range(ceil(left) + (dx - ceil(left)) % PERIOD[0], ceil(right), PERIOD[0]):
                east, j = cell(shape, (x, y))
                west, _ = cell(shape, (x - 1, y))
                require(west + 1 == east, "expected X boundary")
                yield x, y, west, east, j


def _survey(plane, bits, ownership, rows, points):
    counts = dict.fromkeys(("claim_seam", "cpd_seam", "claimed", "clear_pair"), 0)
    rows_y = Counter()
    witnesses = {}
    for x, y, i, k, j in points:
        rows_y[y] += 1
        west, east = (bits.get(int(ownership[j, u])) for u in (i, k))
        flags = plane.primary[[i, k], j, 1 : RESERVE_LANE + 1]
        counts["claim_seam"] += west != east
        counts["cpd_seam"] += not np.array_equal(*flags)
        counts["claimed"] += east is not None
        if east == west and not flags.any():
            name = east or "neutral"
            counts["clear_pair"] += 1
            witnesses.setdefault(name, [x, y])
    band = ownership[rows]
    return dict(
        rows=[rows.start, rows.stop],
        claims={label: int((band == bit).sum()) for bit, label in sorted(bits.items())},
        midpoints=rows_y,
        counts=counts,
        witnesses=witnesses,
    )


def waist(sob, cpd, south, north, control=None):
    """Report a half-open world Y strip; with a CTRL path also return edited SOB bytes."""
    require(sob.suffix == ".sob" and cpd.name == sob.with_suffix(".cpd").name, "different SHARED stem")
    objects, plane, source = pair(sob, cpd)
    rows = _band(objects, south, north)
    bits, ownership = _claims(objects)
    points = _midpoints(plane.movement.shape, objects.doc["bounds"], south, north)
    report = dict(sob=identity(objects.data), cpd=source, **_survey(plane, bits, ownership, rows, points))
    if control is None:
        return report, None
    ctrl = Objects(control, control.read_bytes())
    _protect(objects, ctrl, rows)
    require(ownership[rows].any(), "already neutral")
    cells = objects.cells.copy()
    cells[rows] ^= ownership[rows]
    changed = objects.regions(cells)
    report.update(control=identity(ctrl.data), changed=int(np.count_nonzero(ownership[rows])), after=identity(changed))
    return report, changed
