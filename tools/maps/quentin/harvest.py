"""Early autumn over the southern portal. Only visual layers, never game masks."""

import io
import math
from itertools import pairwise

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

if __package__:
    from . import field
else:  # direct script
    import field

ROAD = [(-600, 16800), (-280, 8600), (320, 400), (5100, -4200), (9200, -5350), (13700, -7300)]
STREET = [(-13700, -1450), (-3200, 400), (1600, 400), (5800, 1780), (13700, 4710)]
DECK = [(-13700, -10740), (0, -9220), (13700, -7680)]
LINE = [(-13700, 11760), (-3500, 9000), (700, 9000), (3800, 10400), (6600, 14500), (8200, 16800)]
SIDING = [(-3200, 9000), (-1700, 8450), (500, 8450)]


def fields(x, y, rng):
    # Broken strips at regional scale. Keep the harvest texture subordinate to
    # the principal routes; don't draw hard boundaries like game territories.
    angle = 0.15 * np.tanh(y / 1500) + 0.04 * np.sin(x / 4200)
    u = x + angle * y + 160 * np.sin(y / 2300)
    v = y - 0.15 * x + 180 * np.sin(u / 3300)
    swatches = np.array(
        [
            (222, 198, 141),
            (223, 212, 171),
            (181, 186, 143),
            (193, 168, 130),
            (213, 203, 156),
            (180, 166, 136),
            (191, 195, 147),
        ]
    )
    bounds = np.cumsum(rng.uniform(870, 2350, 36)) - 26000
    row = np.searchsorted(bounds, v)
    widths = rng.uniform(2700, 6900, len(bounds) + 1)[row]
    phase = rng.uniform(0, 4200, len(bounds) + 1)[row]
    offset = (u + phase) / widths
    col = np.floor(offset).astype(int) + 10
    plots = rng.integers(len(swatches), size=(len(bounds) + 1, 24))[row, col]
    earth = swatches[plots].astype(float)
    across = plots % 2 == 0
    furrows = np.where(across, v, u)
    light = 5 * np.sin(furrows / 29) + 3 * np.sin(furrows / 98)
    light -= 22 * field.bell((v - bounds[row - 1]) / 90)
    light -= 18 * field.bell((offset - np.round(offset)) * widths / 75)
    light -= 32 * field.bell((x - 1130) / 420) * field.bell((y - 4850) / 5100)
    light -= 33 * field.bell((y - 2400 + 0.28 * x) / 1150) * field.bell((x + 6000) / 4600)
    light -= 21 * field.bell((y + 4400 - 0.52 * x) / 1400) * field.bell((x - 4550) / 3900)
    return earth + light[..., None]


def towpath_and_woods(line, stain, rng):
    # Continue the towpath and the exposed rim beyond each wet reach to
    # either side of the dry causeway, not across the street at the portal.
    for a, b in [(-4150, -8360), (-10080, -16800)]:
        for side in (-1, 1):
            rim = [(0.045 * (v + 9220) + side * 1600, v) for v in (a, b)]
            line(rim, (9, "#928468"), (5, "#dfcea7"), (2, "#f5e8c0"))
            line([(u + side * 165, v) for u, v in rim], (2, "#807557"))
    line([(-1350, -4160), (1820, -4160)], (4, "#786650"), (2, "#e2cda3"))

    for cx, cy, r in [(-4860, -5250, 690), (6000, 5300, 550), (-7650, 7810, 400)]:
        for _k in range(62):
            dx, dy = rng.uniform(-1, 1, 2) * r
            radius = rng.uniform(70, 235)
            stain(
                cx + dx,
                cy + dy,
                radius,
                radius * 0.78,
                rng.choice(["#787955", "#657051", "#969555", "#475c42", "#898b56"]),
            )
    for _ in range(18):
        dx, dy = rng.uniform(-1, 1, 2)
        stain(2900 + dx * 430, -6630 + dy * 270, 330, 205, rng.choice(["#ebd6ab", "#fff0d2", "#c1ac84"]))


def road_and_rail(line):
    for path in [ROAD, STREET, DECK]:
        line(path, (12, "#826f59"), (9, "#d5b68b"), (6, "#fae7bc"), (2, "#ead2a9"))
    for path in [SIDING, LINE]:
        line(path, (10, "#a9947c"), (7, "#625d58"), (3, "#bfb29f"))
        for (a, b), (c, e) in pairwise(path):
            length = math.hypot(c - a, e - b)
            dx, dy = (c - a) / length, (e - b) / length
            for t in range(0, int(length), 176):
                p, q = a + t * dx, b + t * dy
                line([(p - 120 * dy, q + 120 * dx), (p + 120 * dy, q - 120 * dx)], (1, "#575451"))


def paint():
    x, y = field.grid()
    z = field.relief()
    rng = np.random.default_rng(290918)
    rgb = fields(x, y, rng)
    # Chalk on the upper wall, damp soil below. The water never carries on
    # beneath the crossing or through the town, even in the loading preview.
    channel = x - 0.045 * (y + 9220)
    edge = field.fade((-3100 - y) / 1800) * field.fade((abs(y + 9220) - 1350) / 1350)
    edge *= field.fade((2380 - abs(channel)) / 570)
    bank = np.stack(
        [np.interp(z, [-70, 90, 210, 300], c) for c in [[94, 147, 235, 155], [87, 120, 221, 147], [67, 96, 185, 109]]],
        axis=-1,
    )
    rgb += edge[..., None] * (bank - rgb)
    water = z < 0
    rgb[water] = np.array([65, 103, 106]) + (z[water, None] + 310) * 0.09
    out = Image.fromarray(rgb.clip(0, 255).astype("uint8"))
    d = ImageDraw.Draw(out)

    def line(points, *passes):
        for width, ink in passes:
            d.line([field.pixel(*p) for p in points], fill=ink, width=width, joint="curve")

    def plot(centre, w, h, ink, slope=0):
        cx, cy = centre
        d.polygon(
            [
                field.pixel(cx + i * w - j * h * slope, cy + i * w * slope + j * h)
                for i, j in [(-1, -1), (-1, 1), (1, 1), (1, -1)]
            ],
            fill=ink,
        )

    def stain(cx, cy, w, h, ink):
        d.ellipse([field.pixel(cx - w, cy + h), field.pixel(cx + w, cy - h)], fill=ink)

    towpath_and_woods(line, stain, rng)
    # Unpaved lanes and paddocks leading to asymmetrical groups of earth,
    # rubble and brick yards. No roofs, shadows or solid vertical silhouettes.
    for path in [
        [(-3190, 400), (-1580, 1650), (200, 1810), (1560, 1590), (2700, 770)],
        [(-2440, 400), (-1960, -1020), (90, -1540), (1660, -900)],
        [(-1430, 400), (-890, 2610), (-520, 7070), (-280, 8600)],
        [(-4860, -5250), (-3910, -1750), (-3200, 400)],
        [(3210, -2410), (3460, -5390), (3010, -6540)],
        [(-1710, 8540), (-1840, 7690), (-230, 7540)],
    ]:
        line(path, (6, "#a59270"), (3, "#ddc8a0"))
    for cx, cy, w, h, slope in [
        (-1100, 7960, 680, 230, 0),
        (-1970, 820, 460, 190, 0.10),
        (-980, 1160, 340, 400, 0.15),
        (-10, 1300, 300, 260, 0.04),
        (1070, 1090, 435, 380, -0.15),
        (1960, 1210, 260, 360, 0.26),
        (-1380, -260, 500, 335, -0.09),
        (-430, -650, 260, 490, -0.12),
        (290, -350, 320, 345, -0.24),
        (1630, -100, 320, 300, 0.08),
    ]:
        plot((cx, cy), w + 80, h + 60, "#b19776", slope)
        plot((cx, cy), w, h, "#d1b399", slope)
        for _ in range(9):
            dx, dy = rng.uniform(-0.84, 0.84, 2)
            ink = rng.choice(["#ae7350", "#875e4d", "#ac795f", "#ce996f", "#766c5d", "#efd7b1"])
            plot((cx + w * dx, cy + h * dy), rng.uniform(48, 160), rng.uniform(48, 125), ink, slope)
    line([(-2060, -9450), (2060, -8990)], (30, "#87745d"), (26, "#e4d4b0"), (20, "#b99b73"))
    road_and_rail(line)
    # Underlying medium and fine variation also cross the edges of the
    # hand-painted marks. Keep file orientation compatible with W5's import.
    grain = rng.normal(0, 6, z.shape)
    for n, weight in [(42, 0.46), (118, 0.33)]:
        patch = Image.fromarray(rng.normal(128, 18, (n, n)).astype("uint8"))
        grain += weight * (np.asarray(patch.resize(out.size, Image.Resampling.BICUBIC), float) - 128)
    grain[water] *= 0.42
    pixels = np.asarray(out) + grain[..., None]
    return Image.fromarray(pixels.clip(0, 255).astype("uint8")).filter(ImageFilter.GaussianBlur(0.59))


def preview(tint):
    z = field.relief()
    gy, gx = np.gradient(z, field.STEP)
    shade = 0.96 + 0.27 * np.tanh(7 * (gx + gy))
    shade[z < 0] = 1
    return field.preview_image(tint, shade)


def outputs():
    tint = paint()
    for name, layer in [("Harvest", tint), ("V2_BELLICOURT_00", preview(tint))]:
        buf = io.BytesIO()
        layer.save(buf, format="TGA")
        yield name + ".tga", buf.getvalue()
