"""Draw a private, north-up site plan directly from measured receiving layers."""

from math import dist
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from . import advance, front, scene, zones
from .cpd import BRUSH, CELL_SIZE, PIT, Passability
from .sob import Objects
from .ted import BASE, STEP, Terrain

INK = "#102f39"
PAPER = "#faf6ec"
SOUTH = "#a7dfef"
NORTH = "#ffca83"
COVER = "#255a44"
WATER = "#386fa3"
STRIP = "#414454"
NEUTRAL = "#ded8c9"


def _ground(shared, plane, spec, z):
    """Tint buildable claims; keep the strip visible even where Brush survives."""
    x, y, _, _ = front.geometry(z.shape, spec)
    base = Image.new("RGB", z.shape[::-1], NEUTRAL)
    for side, hue in [("SAB", SOUTH), ("NXY", NORTH)]:
        bits = sum(1 << shared.slots[advance.SECTORS[k]] for k in side)
        base.paste(hue, mask=Image.fromarray(shared.cells & bits != 0))
    base.paste(COVER, mask=Image.fromarray(plane.movement.T != 0))
    base.paste(WATER, mask=Image.fromarray(plane.movement.T == PIT))
    reserve = front.ring(z.shape, spec)
    base.paste(STRIP, mask=Image.fromarray(reserve))
    base.paste("#4f7466", mask=Image.fromarray(reserve & (plane.movement.T == BRUSH)))
    seam = spec["bounds"][1][1] - spec["scene"]["shift"] * CELL_SIZE
    gy, gx = np.gradient(z, CELL_SIZE)
    shade = 0.94 + 0.24 * np.tanh(6 * (gy - gx))
    width_of_stripe = 60
    shade[(y < seam) & ((x - y) % 480 < width_of_stripe)] *= 0.78
    rgb = (np.asarray(base) * shade[..., None]).clip(0, 255).astype("uint8")
    return Image.fromarray(rgb[::-1]), seam


def _lines(sheet, point, field, spec, seam):
    # Spline control points extend beyond the playable frame.
    annotated = sheet.copy()
    draw = ImageDraw.Draw(annotated)
    (west, _), (east, _) = spec["bounds"]
    for path in scene.splines(field):
        knots = scene.knots(path)
        draw.line([point(x, y) for x, y, _, _ in knots], fill="#a88062", width=2)
    for i in (1, 2):
        line = [point(row[0], row[i]) for row in spec["lines"]]
        draw.line(line, INK, 4)
        draw.line(line, PAPER, 2)
    draw.line([point(west, seam), point(east, seam)], INK, 2)
    left, top = point(west, spec["bounds"][1][1])
    sheet.paste(annotated.crop((left, top, *point(east, spec["bounds"][0][1]))), (left, top))


def overview(spec, layers, caption):
    """Return one image, never write the layers or include a stock minimap."""
    shared = Objects(Path(spec["leaf"] + "_SHARED.sob"), layers["SHARED.sob"])
    plane = Passability(layers["SHARED.cpd"])
    field = Terrain(layers["next.ted"])
    sites = front.sites(spec)
    counts = front.measure(shared, plane, spec, sites, advance.SECTORS)
    z = field.heights[BASE].astype(float) * STEP
    image, seam = _ground(shared, plane, spec, z)
    (west, bottom), (east, top) = spec["bounds"]
    rim = spec["scene"]["rim"]
    width, height = (east - west) // CELL_SIZE, (top - bottom) // CELL_SIZE
    sheet = Image.new("RGB", (width + 366, height + 134), PAPER)
    sheet.paste(image.crop((rim, rim, rim + width, rim + height)), (24, 88))
    draw = ImageDraw.Draw(sheet)
    panel = width + 50

    def point(x, y):
        return (24 + round((x - west) / CELL_SIZE), 88 + round((top - y) / CELL_SIZE))

    def label(x, y, text, size=18, ink=INK):
        draw.text(
            (x, y),
            text,
            fill=ink,
            anchor="lm" if ink == INK else "mm",
            font=ImageFont.load_default(size),
        )

    _lines(sheet, point, field, spec, seam)
    for name, p in sites.items():
        u, v = point(*p)
        bounds = (u - 17, v - 17, u + 17, v + 17)
        icon = draw.rectangle if name in "SN" else draw.ellipse
        icon(bounds, INK, PAPER, 2)
        label(u, v, "HQ" if name in "SN" else name, 17, SOUTH if name in "SAB" else NORTH)
    for name, p in spec["exits"].items():
        u, v = point(*p)
        side, dx, dy = front.LANES[name]
        tri = [
            (u + 14 * dx, v - 14 * dy),
            (u - 9 * dx + 10 * dy, v + 9 * dy + 10 * dx),
            (u - 9 * dx - 10 * dy, v + 9 * dy - 10 * dx),
        ]
        draw.polygon(tri, SOUTH if side in "SAB" else NORTH, INK, 2)
    label(24, 46, caption, 31)
    label(panel, 46, "NORTH UP   /   DRAFT", 17)
    for i, (hue, title) in enumerate(
        [
            (NORTH, "German build area"),
            (SOUTH, "Allied build area"),
            (NEUTRAL, "Neutral ground"),
            (COVER, "Wood cover"),
            (STRIP, "Arrival strip"),
            ("#4f7466", "Brush in strip"),
            ("#a88062", "Road / rail"),
        ]
    ):
        v = 103 + i * 35
        draw.rectangle((panel, v - 11, panel + 23, v + 11), hue)
        label(panel + 36, v, title)
    for i, t in enumerate(
        ["Entry: triangle    Flag: circle", "HQ: square    Front: white line", "Hatched: captured land"]
    ):
        label(panel, 381 + i * 33, t)
    if (plane.movement == PIT).any():
        draw.rectangle((panel, 337, panel + 23, 359), WATER)
        label(panel + 36, 348, "Pond floor")
    label(panel, 476, "Routes share a start before splitting", 15)
    label(panel, 514, "BUILDABLE CELLS", 16)
    for i, title in enumerate(["Allied", "German"]):
        label(panel, 549 + i * 32, f"{title}    {counts[i]:,}")
    label(panel, 639, f"HQ span   {dist(sites['S'], sites['N']):,.0f}")
    label(panel, 687, "HEIGHT   /   GAME UNITS", 16)
    for i, keys in enumerate(("NXY", "SAB")):
        values = []
        for k in keys:
            col, row = zones.cell(z.shape[::-1], sites[k])
            values.append(f"{k} {z[row, col]:.0f}")
        label(panel, 728 + i * 32, "    ".join(values))
    label(panel, 825, "5,000 units", 15)
    draw.line((panel, 846, panel + 5000 // CELL_SIZE, 846), INK, 4)
    label(24, height + 111, "Source layers only   /   Not a path, construction or visibility test", 16)
    return sheet
