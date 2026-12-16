"""Original Belleau blockout. Local design axes only; no game or scan input."""

import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

MAX_STEP = 6
MAX_SLOPE = 0.18
SITE_COUNT = 6
MIN_SPACING = 4000


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "maps/belleau/design.json"
D = json.loads(SOURCE.read_text())
F = D["frame"]
W, H = F["pixels"]
CX, CY = F["origin_pixel"]
UNIT = F["step"]
LO, HI = F["height_range"]
OUTER = tuple(a - F["skirt"] for a in F["half_extent"])
INNER = tuple(a - F["reserve_depth"] for a in OUTER)


def pixel(x, y):
    return round(CX + x / UNIT), round(CY - y / UNIT)


def world(col, row):
    return (col - CX) * UNIT, (CY - row) * UNIT


def surface():
    x, y = world(*np.meshgrid(np.arange(W), np.arange(H)))

    def mound(cx, cy, sx, sy):
        return np.exp(-(((x - cx) / sx) ** 2) - ((y - cy) / sy) ** 2)

    # Broad plateau falling towards the north, two lobes on a common spur.
    z = 207 - 86 * np.tanh((y - 7800) / 3850)
    z += 100 * mound(-800, 4240, 4820, 4980) + 134 * mound(920, -6280, 5940, 5150)
    z += 115 * mound(-13200, -6720, 4110, 8150) + 89 * mound(13400, 2040, 3320, 6740)
    # The east hollow bends towards Belleau. A short lateral fold continues
    # below Bouresches. Lucy is lower than the open ground north of it.
    east = 6420 - 0.29 * y
    z -= 138 * np.exp(-(((x - east) / 2690) ** 2) - ((y - 200) / 12900) ** 2)
    z -= 95 * mound(9110, -9770, 4570, 2220) + 104 * mound(-8340, -12760, 3610, 3400)
    z -= 82 * mound(-5620, 1740, 2010, 6350) + 58 * mound(-420, 13740, 4270, 3610)
    # Broken surface, not individual rocks or depressions from a survey.
    z += 13 * np.sin(x / 910 + y / 1280) * np.cos(y / 800) * mound(30, 0, 5500, 9140)
    return z


def encode(z):
    if z.shape != (H, W) or not np.isfinite(z).all() or not LO < z.min() <= z.max() < HI:
        raise ValueError("invalid surface, do not clip or wrap")
    return np.rint((z - LO) * 255 / (HI - LO)).astype("uint8")


def decode(gray):
    return LO + gray.astype(float) * (HI - LO) / 255


def inside(pt, extent):
    return all(abs(a) < b for a, b in zip(pt, extent, strict=True))


def zone(pt):
    x, y = pt
    for name, item in D["zones"].items():
        left, b, r, t = item["box"]
        if left <= x < r and b <= y < t:
            return name
    return None


def sample(z, pt):
    col, row = pixel(*pt)
    return round(float(z[row, col]), 3)


def verify(z):
    """Offline design tolerances. Never a passability threshold."""
    if z.shape != (838, 683) or not np.isfinite(z).all() or z.min() <= F["water"] or z.max() >= HI:
        raise ValueError("unexpected bounds or wet terrain")
    if (world(0, 0), world(W - 1, H - 1)) != ((-13640, 16760), (13640, -16720)):
        raise ValueError("registration")
    labels = {k: sample(z, p) for k, p in D["landmarks"].items()}
    if not (
        labels["south shoulder"] > labels["north lobe"] > labels["east fold"] > labels["Belleau fringe"]
        and labels["north lobe"] > max(labels["Lucy-le-Bocage"], labels["Bouresches"])
    ):
        raise ValueError("landmark order or orientation")
    # Maximum per-cell gradient at a common corner of the two forward differences.
    dx, dy = np.diff(z, axis=1), np.diff(z, axis=0)
    slopes = np.hypot(dx[:-1], dy[:, :-1]) / UNIT
    max_step = float(max(abs(dx).max(), abs(dy).max()))
    if max_step > MAX_STEP or slopes.max() > MAX_SLOPE:
        raise ValueError("unexpected terrace")
    for name, flag, exit_pt in D["exits"]:
        if not (
            inside(flag, OUTER)
            and not inside(flag, INNER)
            and inside(exit_pt, INNER)
            and zone(flag) == zone(exit_pt) == name
        ):
            raise ValueError("reserve band/region")
    commands = {k: v["command"] for k, v in D["zones"].items() if "command" in v}
    for sites in D["layouts"].values():
        all_sites = commands | sites
        if set(sites) != set("ABXY") or len(all_sites) != SITE_COUNT:
            raise ValueError("roles")
        for key, pt in all_sites.items():
            if not (zone(pt) == key and inside(pt, INNER) and list(world(*pixel(*pt))) == pt):
                raise ValueError("placement or region")
            if any(math.dist(pt, q) < MIN_SPACING for k, q in all_sites.items() if k != key):
                raise ValueError("crowded site")
    return dict(
        min=float(z.min()),
        max=float(z.max()),
        max_axis_step=max_step,
        max_gradient=float(slopes.max()),
        p99_gradient=float(np.percentile(slopes, 99)),
        landmarks=labels,
        inner=INNER,
        outer=OUTER,
    )


def letter(draw, name, pt):
    # Letterforms as strokes, independent of installed fonts.
    glyph = {
        "A": ["010", "101", "111", "101", "101"],
        "B": ["110", "101", "110", "101", "110"],
        "X": ["101", "101", "010", "101", "101"],
        "Y": ["101", "101", "010", "010", "010"],
    }[name]
    u, v = pixel(*pt)
    for j, row in enumerate(glyph):
        for i, bit in enumerate(row):
            if bit == "1":
                x, y = u + 3 * (i - 1), v + 3 * (j - 2)
                draw.rectangle((x - 1, y - 1, x + 1, y + 1), "white")


def draw_landmarks(draw, points, box):
    for poly in D["woods"].values():
        draw.polygon(points(poly), "#77966e", "#476646", width=2)
    for track in D["field_seams"]:
        draw.line(points(track), "#bdab72", width=2)
    for track in D["lanes"]:
        draw.line(points(track), "#b97640", width=4)
    for name in ("Lucy-le-Bocage", "Belleau fringe", "Bouresches"):
        x, y = D["landmarks"][name]
        for dx, dy in [(-480, 280), (160, 480), (440, -240), (-240, -400)]:
            draw.rectangle(box(x + dx, y + dy, 160), "#994d39")


def guide(sites):
    """RGB TGA: removable visual trace, not movement, ownership or preview."""
    img = Image.new("RGB", (W, H), "#eee4c4")
    draw = ImageDraw.Draw(img)

    def points(path):
        return [pixel(*p) for p in path]

    def box(x, y, radius):
        return [pixel(x - radius, y + radius), pixel(x + radius, y - radius)]

    draw_landmarks(draw, points, box)
    for region in D["zones"].values():
        left, b, r, t = region["box"]
        draw.rectangle(points([(left, t), (r, b)]), outline="#766983", width=2)
        if "command" in region:
            draw.rectangle(box(*region["command"], 400), "#faf9ef", "#303441", 3)
    for extent, color in [(OUTER, "#2a2f39"), (INNER, "#977031")]:
        x, y = extent
        draw.rectangle(points([(-x, y), (x, -y)]), outline=color, width=2)
    for _, flag, exit_pt in D["exits"]:
        draw.ellipse(box(*flag, 200), "#fcac35", "#302922", 2)
        draw.ellipse(box(*exit_pt, 120), "#302922")
    for name, pt in sites.items():
        draw.ellipse(box(*pt, 480), "#135d81" if name in "AB" else "#8e3d59", "white", 2)
        letter(draw, name, pt)
    draw.polygon([(58, 72), (68, 44), (78, 72), (68, 65)], "#242833")
    return img
