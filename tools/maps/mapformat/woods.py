"""Real tree stands, kept off roads and previous ground. South-first TED cells throughout."""

from math import ceil

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from tools.twwf.validation import integer, require

from . import scene
from .cpd import BRUSH, CELL_SIZE, MOVEMENT, inherited

RIM = 5  # two cells on each side


def corridors(field):
    """Road/rail strokes including the widest knot and at least 160 units to either side."""
    rows, columns = field.shape
    image = Image.new("L", (columns, rows))
    draw = ImageDraw.Draw(image)
    for path in scene._paths(field)[1]:
        points = scene.knots(path)
        radius = 5 + ceil(max(abs(p[3]) for p in points) / (2 * CELL_SIZE))
        line = [
            (round(x / CELL_SIZE + (columns - 1) / 2), round(y / CELL_SIZE + (rows - 1) / 2)) for x, y, _, _ in points
        ]
        draw.line(line, fill=1, width=2 * radius + 1, joint="curve")
        for x, y in line:
            draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=1)
    return np.asarray(image, dtype=bool)


def _stands(mask):
    # A bridge only one cell wide at the Dense Woods edge must not give two Brush cores shared vision.
    rest = np.pad(mask, 1)
    for first in zip(*np.nonzero(rest), strict=True):
        if rest[first]:
            rest[first] = False
            stand = [first]
            for y, x in stand:
                for pt in ((y, x - 1), (y, x + 1), (y - 1, x), (y + 1, x)):
                    if rest[pt]:
                        stand.append(pt)
                        rest[pt] = False
            yield np.asarray(stand).T - 1


def paint(mask, previous, minimum, inset):
    """Label connected cores, then restore just their two-cell Dense Woods (no stealth) margins."""
    count = integer(minimum, 1)
    clearance = integer(inset, 0, 32)
    core = Image.fromarray(mask.astype("uint8")).filter(ImageFilter.MinFilter(RIM + 2 * clearance))
    brush = np.zeros(mask.shape, dtype="u1")
    context = int(previous.max())
    for y, x in _stands(np.asarray(core, bool)):
        if len(y) >= count:
            context += 1
            require(context <= np.iinfo("u1").max, "brush contexts exhausted")
            brush[y, x] = context
    trim = np.asarray(Image.fromarray(brush).filter(ImageFilter.MaxFilter(RIM))) != 0
    require(not (trim & ~mask).any(), "woods outside canopy")
    return (trim.astype("u1") * MOVEMENT) | ((brush != 0).astype("u1") * BRUSH), brush


def extend(field, opening, reserve, spec):
    """Project prior movement and Brush values exactly; derive new stands from pinned wood materials."""
    rim = spec["scene"]["rim"]
    shift = spec["scene"]["shift"]
    seam = field.shape[0] - rim - shift
    require(reserve.shape == field.shape, "woods grid mismatch")
    source = inherited(opening, field.shape[::-1])[rim:-rim, rim + shift : -rim]
    previous = source[:, :, 3].T
    woodland = spec["woods"]
    require(woodland.keys() == {"slots", "minimum", "inset"}, "woods recipe")
    slots = [integer(i, 0, len(field.palette) - 1) for i in woodland["slots"]]
    require(slots and len(set(slots)) == len(slots), "wood slots")
    raw = np.isin(field.material, slots)
    mask = np.zeros_like(raw)
    mask[seam:-rim, rim:-rim] = True
    movement, brush = paint(raw & mask & ~reserve & ~corridors(field), previous, woodland["minimum"], woodland["inset"])
    movement[rim:seam, rim:-rim] = source[:, :, 1].T
    brush[rim:seam, rim:-rim] = previous
    # Inside the four continuous arrival reserves only, match the stock
    # Brush exception: keep its context, never the Dense Forest block.
    require(np.isin(movement[reserve], [0, MOVEMENT, BRUSH, BRUSH | MOVEMENT]).all(), "unknown strip movement")
    movement[reserve] &= BRUSH
    return movement, brush
