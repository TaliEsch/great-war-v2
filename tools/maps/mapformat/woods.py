"""Real tree stands, kept off roads and previous ground. South-first TED cells throughout."""

import json
from math import ceil

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from tools.twwf.validation import integer, number, require, unique

from . import front, scene
from .cpd import BRUSH, CELL_SIZE, MOVEMENT, PIT, Passability, inherited

RIM = 5  # two cells on each side


def corridors(field):
    """Road/rail strokes including the widest knot and at least 160 units to either side."""
    rows, columns = field.shape
    image = Image.new("L", (columns, rows))
    draw = ImageDraw.Draw(image)
    for path in scene.splines(field):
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


def _label(brush, core, previous, minimum=1):
    context = int(previous.max())
    for y, x in _stands(core):
        if len(y) >= minimum:
            context += 1
            require(context <= np.iinfo("u1").max, "brush contexts exhausted")
            brush[y, x] = context


def paint(mask, previous, minimum, inset):
    """Label connected cores, then restore just their two-cell Dense Woods (no stealth) margins."""
    count = integer(minimum, 1)
    clearance = integer(inset, 0, 32)
    core = Image.fromarray(mask.astype("uint8")).filter(ImageFilter.MinFilter(RIM + 2 * clearance))
    brush = np.zeros(mask.shape, dtype="u1")
    _label(brush, np.asarray(core, bool), previous, count)
    trim = np.asarray(Image.fromarray(brush).filter(ImageFilter.MaxFilter(RIM))) != 0
    require(not (trim & ~mask).any(), "woods outside canopy")
    return (trim.astype("u1") * MOVEMENT) | ((brush != 0).astype("u1") * BRUSH), brush


WATER = "Region_Water_00"


def _pools(raw, offset, shape):
    # Lines are shallow. Require an area trace as well as the authored water mask.
    rows, columns = shape
    image = Image.new("L", (columns, rows))
    draw = ImageDraw.Draw(image)
    for entry in json.loads(raw, object_pairs_hook=unique)["features"]:
        if entry["category"] == "water" and (entry["geom"] == "polygon" or entry["tags"].get("natural") == "water"):
            draw.polygon(
                [
                    (
                        number(x, -1e7) / CELL_SIZE + (columns - 1) / 2,
                        (number(y, -1e7) - offset) / CELL_SIZE + (rows - 1) / 2,
                    )
                    for x, y in entry["world_xy"]
                ],
                fill=1,
            )
    return np.asarray(image, dtype=bool)


def _combine(old, new, rim, shift):
    # The same integer projection as the terrain, across the playable width only.
    require(new is None or old.shape == new.shape, "different movement frames")
    seam = old.shape[1] - rim - shift
    mask = np.zeros(old.shape[:2][::-1], bool)
    mask[seam:-rim, rim:-rim] = True

    def plane(lane):
        result = np.zeros_like(mask, dtype="u1") if new is None else np.where(mask, new[:, :, lane].T, 0)
        result[rim:seam, rim:-rim] = old[rim:-rim, rim + shift : -rim, lane].T
        return result

    movement, context = plane(1), plane(3)
    require(np.array_equal((movement & BRUSH) != 0, context != 0), "authored brush context mismatch")
    require(np.isin(movement, [0, MOVEMENT, BRUSH, BRUSH | MOVEMENT, PIT]).all(), "unexpected ground")
    return movement, context, mask


def extend(field, parts, spec, reserve, water):
    """Preserve old woods and their contexts; derive new ones from material or authored movement."""
    plan, ground = spec["scene"], spec["woods"]
    src = parts["opening.cpd"]
    old = inherited(src, field.shape[::-1]) if water is None else Passability(src).primary
    new = None if water is None else Passability(parts["SHARED.cpd"]).primary
    require(reserve.shape == field.shape == old.shape[:2][::-1], "woods grid mismatch")
    movement, brush, fresh = _combine(old, new, plan["rim"], plan["shift"])
    require(not (movement[reserve] & PIT).any(), "pond in reserve")
    tinted = None
    if water is None:
        require(ground.keys() == {"slots", "minimum", "inset"}, "woods recipe")
        slots = [integer(i, 0, len(field.palette) - 1) for i in ground["slots"]]
        require(slots and len(set(slots)) == len(slots), "wood slots")
        mask = np.isin(field.material, slots) & fresh & ~reserve & ~corridors(field)
        woods, cores = paint(mask, brush, ground["minimum"], ground["inset"])
        movement[fresh], brush[fresh] = woods[fresh], cores[fresh]
    else:
        require(ground.keys() == {"minimum", "wet"} and water.shape == field.shape, "shore recipe")
        ponds = _pools(parts["paths.json"], plan["routes"]["offset"], field.shape)
        require(not ((movement == PIT) & (fresh | ~water)).any(), "unexpected pond")
        _banks(movement, brush, fresh, water)
        wet = ponds & fresh & water & ~reserve & (movement == 0) & ~corridors(field)
        tinted = _ponds(field, spec, movement, wet)
    # Stock Brush can remain in the arrival strips, Dense Forest cannot.
    movement[reserve] &= BRUSH
    return movement, brush, tinted


def _banks(movement, context, fresh, water):
    # Streams stay open; on the two-cell bank preserve only the dense rim.
    # Relabel severed cores instead of giving two banks shared vision.
    movement[fresh & water] = 0
    bank = np.asarray(Image.fromarray(water.astype("u1")).filter(ImageFilter.MaxFilter(RIM)), dtype=bool)
    movement[fresh & bank] &= MOVEMENT
    context[fresh] = 0
    _label(context, fresh & (movement & BRUSH != 0), context)


def _ponds(field, spec, movement, wet):
    ground = spec["woods"]
    minimum = integer(ground["minimum"], 1)
    for y, x in _stands(wet):
        if len(x) >= minimum:
            movement[y, x] = PIT
    require((movement[wet] == PIT).any(), "no new pond")
    deep = movement == PIT
    _, y, a, b = front.geometry(field.shape, spec)
    require(
        deep.any() and np.all(field.material[deep] == integer(ground["wet"], 0, len(field.palette) - 1)),
        "unmarked pond",
    )
    require((np.minimum(abs(y - a), abs(y - b))[deep] >= CELL_SIZE).all(), "front crosses pond")
    colours = field.bgra[:, :, 2::-1].copy()
    colours[deep & wet] = (75, 107, 120)
    return field.colour(colours)
