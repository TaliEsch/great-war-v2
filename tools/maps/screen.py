"""Whole-frame editor overview checks. Coordinates relative to (101,369)."""

import argparse
import re
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from PIL import Image

from .mapio import MODEL, ROOT, numbers, private
from .mapio import require as need

CONTROL_BOXES = 2
MIN_PATCH = 6
RGB_CHANNELS = 3
FULL_CHANNEL = 255
MOVE_WIDTH = 312
MOVE_HEIGHT = 385
MIN_EXTENT = 8
MAX_INSET = 20
STAND_BOXES = 2
PAINT_TOP = 250
PAINT_BOTTOM = 1410
PAINT_LEFT = 650
PAINT_RIGHT = 1460
MIN_DRAG = 28
MIN_STANDS = 2
MASK_DIMENSIONS = 2
MAX_RESIDUAL = 43
MIN_BLUE = 981
MIN_LEGEND_HITS = 40
MIN_COVERAGE = 0.75
BLUE_ADVANTAGE = 35
MIN_BLUE_CHANNEL = 135
MIN_MARKS = 2
BAND_THRESHOLD = 34
MAX_WIDTH_DRIFT = 6
MIN_ZOOM = 0.97
MAX_ZOOM = 1.03
EDGE_THRESHOLD = 100
INTERIOR_LIMIT = 50
GREEN_LEVEL = 200


MOVE = tuple(MODEL["movement"])
TERRITORY = tuple(MODEL["territory"])
PALETTE = tuple(map(tuple, MODEL["palette"]))
CAMERA_X, CAMERA_Y, SCALE = MODEL["camera"]
GREEN = (0, 255, 0)
BLUE = (0, 0, 255)


def panel(path, box, *, tall=False):
    """Read a fixed editor pane from disk, closing the image immediately."""
    with Image.open(path) as im:
        if tall:
            need(im.size == tuple(MODEL["display"][::2]), "expected private tall view")
        return np.asarray(im.convert("RGB").crop(box))


def crop(array, box):
    """Apply the same half-open PIL coordinates to an in-memory RGB frame."""
    left, t, r, b = box
    need(0 <= left < r <= array.shape[1] and 0 <= t < b <= array.shape[0], "outside frame")
    return array[t:b, left:r]


def overview(path):
    """Read the unmodified movement pane of a tall W18 RGB capture."""
    with Image.open(path) as im:
        need(im.mode == "RGB" and im.size == (1600, 1600), "expected private tall RGB")
        return np.asarray(im.crop(MOVE))


def delta(before, after):
    """Locate all changed pixels, including frame and blended edges."""
    need(before.shape == after.shape == (385, 312, 3), "wrong frame")
    return (before != after).any(axis=-1)


def runs(before, after):
    """Exploration: print separate non-touching spans and dominant colours."""
    changed = delta(before, after)
    print("changed", changed.sum())

    def spans(mask):
        """Return disjoint half-open intervals of set pixels."""
        p = np.pad(mask, (1, 1))
        return np.flatnonzero(p[1:] != p[:-1]).reshape(-1, 2)

    for t, b in spans(changed.any(axis=1)):
        for left, r in spans(changed[t:b].any(axis=0)):
            region = after[t:b, left:r][changed[t:b, left:r]]
            colors, ns = np.unique(region, axis=0, return_counts=True)
            print(
                (int(left), int(t), int(r), int(b)),
                len(region),
                "of",
                (b - t) * (r - left),
                [(colors[k].tolist(), int(ns[k])) for k in ns.argsort()[::-1][:5]],
            )


def blend(pixels, rgb, message):
    """Require one interpolation toward green across all channels, up to rounding."""
    edge = pixels.astype(float) - GREEN
    direction = np.subtract(rgb, GREEN, dtype=float)
    need((direction != 0).any(), "clear as paint")
    weight = (edge @ direction) / (direction @ direction)
    need(((weight > 0) & (weight < 1)).all() and (abs(edge - weight[:, None] * direction) <= 1).all(), message)


def paired(base, painted, rgb, boxes):
    """The editor snaps to whole cells. Allow the rims to vary by one pixel."""
    need(base.shape == painted.shape and len(boxes) == CONTROL_BOXES, "unexpected control")
    changed = (base != painted).any(axis=2)
    need((painted[changed] == rgb).all(), "unexpected changed colour")
    permitted = np.zeros_like(changed)
    for left, top, right, bottom in boxes:  # half-open, overview-local XY
        need(0 < left < right < changed.shape[1] and 0 < top < bottom < changed.shape[0], "off overview")
        need(right - left >= MIN_PATCH and bottom - top >= MIN_PATCH, "small patch")
        rim = permitted[top - 1 : bottom + 1, left - 1 : right + 1]
        need(not rim.any(), "overlapping patches")
        rim[:] = True
        need(changed[top + 1 : bottom - 1, left + 1 : right - 1].all(), "incomplete paint")
    need(not changed[~permitted].any(), "edited outside patches")
    return changed


def movement(base, painted, boxes):
    """Two blue Movement patches on otherwise clear ground (not vehicle proof).

    The overview can blend a boundary with the background. Accept only
    green/blue interpolation there. Don't credit that fringe as blue.
    """
    need(base.shape == painted.shape and base.shape[-1] == RGB_CHANNELS, "wrong overview")
    changed = (painted != base).any(axis=2)
    need((base[changed] == GREEN).all(), "not clear ground")
    faded = changed & (painted != BLUE).any(axis=2)
    rgb = painted[faded]
    need((rgb[:, 0] == 0).all() and (rgb.sum(axis=1) == FULL_CHANNEL).all(), "unexpected blend")
    full, core = painted.copy(), painted.copy()
    full[faded] = BLUE
    core[faded] = base[faded]
    paired(base, full, BLUE, boxes)  # no new mark, even blended, outside the margin
    return paired(base, core, BLUE, boxes)


def brush(base, painted, boxes, palette):
    """Validate two different Brush colours, preserving the full fringe.

    Palette must be read back from a reviewed control, not inferred from
    these same pixels. A changed pixel outside the two margins is a veto.
    The colour check does not replace reading Current Context Value.
    """
    need(base.shape == painted.shape and base.shape[-1] == RGB_CHANNELS, "wrong overview")
    need(len(palette) == len(boxes) == CONTROL_BOXES and palette[0] != palette[1], "distinct brush expected")
    changed = (painted != base).any(axis=-1)
    need((base[changed] == GREEN).all(), "not clear ground")
    full, core = base.copy(), base.copy()
    for (left, top, right, bottom), rgb in zip(boxes, palette, strict=True):
        need(tuple(rgb) not in (GREEN, BLUE), "not a brush colour")
        region = np.zeros_like(changed)
        region[top - 1 : bottom + 1, left - 1 : right + 1] = True
        region &= changed
        exact = region & (painted == rgb).all(axis=-1)
        blend(painted[region & ~exact], rgb, "unknown brush colour")
        full[region] = BLUE
        core[exact] = BLUE
    need(((full != base).any(axis=-1) == changed).all(), "changed outside brush")
    paired(base, core, BLUE, boxes)
    return paired(base, full, BLUE, boxes)


def rectangles(before, after, boxes, colors):
    """Full changed footprint + exact solid cores. No unknown fringe pixels.

    Unlike the snap-tolerant paired check, use fixed calibrated half-open GUI boxes,
    no slack, including a veto on an isolated cursor mark anywhere in-frame.
    """
    changed = delta(before, after)
    need((before[changed] == GREEN).all(), "not originally clear")
    full = np.zeros_like(changed)
    solid = np.zeros_like(changed)
    for (left, t, r, b), rgb in zip(boxes, colors, strict=True):
        need(0 < left < r < MOVE_WIDTH and 0 < t < b < MOVE_HEIGHT and min(r - left, b - t) >= MIN_EXTENT, "bad extent")
        need(not full[t - 1 : b + 1, left - 1 : r + 1].any(), "touching stands")
        region = after[t:b, left:r]
        exact = (region == rgb).all(axis=2)
        need(exact[1:-1, 1:-1].all(), "hole in solid core")
        blend(region[~exact], rgb, "unexpected edge colour")
        full[t:b, left:r] = True
        solid[t:b, left:r] = exact
    need(np.array_equal(full, changed), "missing or excess change")
    return solid, full


def strips(stands, inset=0):
    """Generate named drag + retry gates at W18 zoom 60, not measured masks.

    Probe the first rectangle, then only the new lower part of the second
    at the calibrated overview projection. Positive inset selects one smaller
    rectangle in the common span. Never trust the probe instead of a full reopen.
    """
    need(type(inset) is int and 0 <= inset <= MAX_INSET, "bad inset")
    for name, boxes in stands.items():
        need(name.isascii() and name.isalpha() and len(boxes) == STAND_BOXES, "bad stand")
        need(all(numbers(box, 4, 1600) for box in boxes), "bad drag")
        (x, y, u, v), (a, b, c, d) = boxes
        need(
            PAINT_TOP <= y < b < v < d <= PAINT_BOTTOM
            and min(x, a) >= PAINT_LEFT
            and max(u, c) <= PAINT_RIGHT
            and max(x, a) + 2 * inset < min(u, c),
            "detached steps",
        )
        drags = [(max(x, a) + inset, y + inset, min(u, c) - inset, d - inset)] if inset else boxes

        def project_y(row):
            return 561.5 + 0.302 * (row - 828)

        actions = []
        for i, (left, t, r, bot) in enumerate(drags):
            need(min(r - left, bot - t) >= MIN_DRAG, "short strip")
            # Keep the entire 5x5 retry gate inside new paint, allowing one
            # extra pixel for the blended edge of the preceding rectangle.
            top = v if i else t
            py = round(project_y((top + bot) / 2))
            need(project_y(top) + 1 < py - 2 and py + 2 < project_y(bot), "short probe span")
            probe = (round(257 + 0.301 * ((left + r) / 2 - 1067)), py)
            op, tail = ("inset", ()) if inset else ("paint", BLUE)
            actions.append(" ".join(map(str, (op, left, t, r, bot, *probe, *tail))))
            actions.append(f"snap {name}{i + 1}")
        yield name, "\n".join(actions) + "\n"


def stepped(before, after, stands, colors):
    """Match the full overview against calibrated unions of overlapping strips.

    Each stand has one swatch and an ordered list of half-open overview boxes.
    A new strip must overlap the previous footprint and add visible area. Only
    the outer one-pixel boundary may blend. No inter-stand contact, even diagonal.
    """
    changed = delta(before, after)
    need((before[changed] == GREEN).all() and MIN_STANDS <= len(stands) == len(colors), "bad control")
    solid, full = np.zeros_like(changed), np.zeros_like(changed)
    for boxes, rgb in zip(stands, colors, strict=True):
        need(boxes and tuple(rgb) != GREEN and len(rgb) == RGB_CHANNELS, "empty stand")
        region = np.zeros_like(changed)
        for index, (left, t, r, b) in enumerate(boxes):
            need(
                0 < left < r < MOVE_WIDTH and 0 < t < b < MOVE_HEIGHT and min(r - left, b - t) >= MIN_PATCH, "bad strip"
            )
            need(not full[t - 1 : b + 1, left - 1 : r + 1].any(), "touching stands")
            area = region[t:b, left:r]
            need(not area.all() and (index == 0 or area.any()), "isolated or hidden strip")
            area[:] = True
        exact = region & (after == rgb).all(axis=2)
        interior = np.logical_and.reduce(
            [np.roll(region, (dy, dx), axis=(0, 1)) for dy in (-1, 0, 1) for dx in (-1, 0, 1)]
        )
        need(exact[interior].all(), "hole in solid stand")
        blend(after[region & ~exact], rgb, "unexpected stand edge")
        solid |= exact
        full |= region
    need(np.array_equal(full, changed), "missing or excess change")
    return solid, full


def rim(solid, brush, margin):
    """Require a complete movement exclusion rim around the full brush."""
    need(
        solid.ndim == MASK_DIMENSIONS
        and brush.dtype == solid.dtype == bool
        and brush.shape == solid.shape
        and margin > 0
        and brush.any(),
        "invalid masks",
    )
    h, w = brush.shape
    padded = np.pad(solid, margin)
    for j in range(2 * margin + 1):
        for i in range(2 * margin + 1):
            need(padded[j : j + h, i : i + w][brush].all(), "not enough outer movement")


def same_movement(move, saved):
    """Allow only known viewport colours to change at the outer frame."""
    changed = delta(move, saved)
    print("movement delta inc frame", changed.sum(), "/", changed.size)
    need(not changed[3:-3, 3:-3].any(), "movement changed")
    for im in (move, saved):
        need({tuple(rgb) for rgb in im[changed]} <= {(0, 0, 0), (255, 255, 255), (188, 0, 188)}, "movement in frame")
    return changed


def extension(before, after):
    """Require the exact W19 lip replacement in the saved movement pane."""
    # Fixed full-width footprint, not an allowance for arbitrary changes at the edge.
    expected = before.copy()
    need((before[369, 14:298] == (15, 88, 71)).all() and (before[370, 14:298] == (0, 255, 0)).all(), "unexpected lip")
    need((before[369:371, 298] == [[76, 57, 112], [66, 165, 66]]).all(), "unexpected corner")
    expected[369:371, 14:299] = before[368, 14:299]
    need(
        (expected[368:371, 14:298] == (18, 52, 86)).all() and (expected[368:371, 298] == (78, 34, 122)).all(),
        "blue reference",
    )
    print("required delta", (before != expected).any(2).sum())
    same_movement(after, expected)


def classify(a):
    """Return disjoint green, blue and skirt masks for the fitted view."""
    r, g, b = a.astype(int).transpose(2, 0, 1)
    return (g > r + 10) & (g > b + 10), (b > g + 5) & (b > r + 7), (r > g + 7) & (b > g + 7)


def densest(mask, size):
    """Count hits in the densest square using a summed-area table."""
    s = np.pad(mask.astype(int), ((1, 0), (1, 0))).cumsum(1).cumsum(0)
    return (s[size:, size:] + s[:-size, :-size] - s[size:, :-size] - s[:-size, size:]).max()


def fit_residual(green, blue):
    """Allow only the measured W19 southern outliers and retain blue coverage."""
    # Measured exception windows for *this* view, not a traversal threshold.
    # Keep even single outliers outside the reported windows fatal.
    j, i = np.where(green)
    x, y = i + 536, j + 1428

    def within(start, stop):
        return (x >= start) & (x <= stop)

    north_limit, west_top, west_bottom, row, last_row = 1433, 1435, 1437, 1441, 1442
    known = (
        within(1063, 1068) & (y <= north_limit)
        | within(573, 575) & (y >= west_top) & (y <= west_bottom)
        | (y == row) & (np.isin(x, [611, 646]) | within(1066, 1072) | within(1147, 1149))
        | (y == last_row) & within(1071, 1072)
    )
    need(known.all() and len(x) <= MAX_RESIDUAL, "new residual in south")
    print("strict blue under former strip", *blue[10:13].sum(1))
    need(blue[10:13].sum(1).min() >= MIN_BLUE, "lost blue at south")


def patch(a, x, y, radius=3):
    """Sample a square around a world position in an overview pane."""
    h, w = a.shape[:2]
    width, height = MODEL["world"]
    i, j = round((w - 1) / 2 + x * w / width), round((h - 1) / 2 - y * h / height)
    return a[j - radius : j + radius + 1, i - radius : i + radius + 1]


def legend(frame, count, *, veto_extra=False):
    """Count direct swatch hits, optionally vetoing unused palette rows."""
    need(0 < count <= len(PALETTE), "legend size")
    counts = []
    for i, c in enumerate(PALETTE if veto_extra else PALETTE[:count]):
        y = 137 + 17 * i
        hits = (crop(frame, (27, y - 6, 40, y + 6)) == c).all(axis=-1).sum()
        need(hits > MIN_LEGEND_HITS if i < count else hits == 0, "wrong region legend " + str(i))
        counts.append(hits)
    return counts


@dataclass(frozen=True, slots=True)
class RegionSample:
    """Expected region and legend colours for one overview sample."""

    palette: list
    index: int
    name: str


def region_at(pane, x, y, *args, **kwargs):
    """Allow a brighter viewport glyph on the rim, never another region or lost centre."""
    region = RegionSample(*args, **kwargs)
    tile = patch(pane, x, y)
    hit = (tile == region.palette[region.index]).all(axis=-1)
    need(
        hit.shape == (7, 7)
        and hit[3, 3]
        and hit.mean() >= MIN_COVERAGE
        and (tile[~hit] >= region.palette[region.index]).all()
        and not any((tile[~hit] == c).all(axis=-1).any() for c in region.palette),
        "region " + region.name,
    )


def project(x, y, scale=SCALE):
    """Map world coordinates to the measured tall-view camera, before rounding."""
    return CAMERA_X + scale * x, CAMERA_Y - scale * y


def check_grid(top, role, xy, scale):
    """Require a visible marker or control around the predicted anchor."""
    col, row = map(round, project(*xy, scale))
    area = top[row - 4 : row + 5, col - 4 : col + 5].astype(int)
    need(area.shape == (9, 9, 3), "out of view " + role)
    if role in ("S", "N") or role.startswith("MARKER_"):
        marked = (area[:, :, 2] - area[:, :, 0] > BLUE_ADVANTAGE) & (area[:, :, 2] > MIN_BLUE_CHANNEL)
    else:
        marked = (area == (0, 122, 0)).all(axis=-1)
    need(marked.sum() >= MIN_MARKS, "control not visible near " + role)


def alignment(grid, controls, scale=SCALE):
    """Compare the measured screen projection to the saved control anchors."""
    with Image.open(grid) as im:
        top = np.asarray(im.convert("RGB"))
    for role, xy in controls.items():
        check_grid(top, role, xy, scale)


def silhouette(top):
    """Measure terrain width independently of the locations of the flags."""
    band = top[810:850, 540:1590, 1] > BAND_THRESHOLD
    widths = band.shape[1] - band.argmax(axis=1) - band[:, ::-1].argmax(axis=1)
    need(band.any(axis=1).all() and np.ptp(widths) <= MAX_WIDTH_DRIFT, "unstable field silhouette")
    return float(np.median(widths))


def scale(top):
    """Only accept the reviewed widths of W19's tall reference views."""
    width = silhouette(top)
    widths = MODEL["widths"]
    need(width in widths, "unreviewed Waist silhouette")
    return SCALE * (width / widths[0])


def relative_scale(saved, current):
    """Fresh reopens: bound camera drift against the independent old grid."""

    def width(path):
        """Measure the camera width on one saved grid."""
        with Image.open(path) as im:
            return silhouette(np.asarray(im.convert("RGB")))

    old, new = width(saved), width(current)
    need(MIN_ZOOM < new / old < MAX_ZOOM, "unexpected zoom")
    return SCALE * new / old


def matches(image, rgb=None):
    """5x5 retry gate, not an assertion that a non-green brush is correct."""
    need(image.size in ((1, 1), (5, 5)), "unexpected sample size")
    threshold = 1 if image.width == 1 else 16
    return sum(n for n, c in image.getcolors() if (c[:3] != GREEN if rgb is None else c[:3] == rgb)) >= threshold


def rectangle_view(image):
    """Check all measured skirt, band, lip and inboard controls before a drag."""
    controls = MODEL["controls"]
    for x in controls["columns"]:
        for y, channel in controls["rows"]:
            r, g, b = image.getpixel((x, y))[:3]
            observed = (
                "b" if b > g + 5 and b > r + 7 else "g" if g > max(b, r) + 10 else "m" if min(r, b) > g + 7 else "?"
            )
            need(observed == channel, f"bad view {x},{y}: {observed}")


def sealed(image):
    """Veto partial coverage before saving the disposable copy."""
    band = np.asarray(image.crop(MODEL["controls"]["seal"]).convert("RGB"))
    need((band == (18, 52, 86)).all(), "not sealed")


def travel(path):
    """Classify W5 movement only, keeping blended pixels unknown."""
    # Pass pane coordinates on the fixed Xvfb layout. Colours describe the
    # rendered overview, NOT decoded movement flags. Keep cursor, blended
    # boundaries, icons and anything unclassified unknown.
    a = panel(path, MOVE)
    r, g, b = a.transpose(2, 0, 1)
    edge = (r > EDGE_THRESHOLD) & (g < EDGE_THRESHOLD) & (b > EDGE_THRESHOLD)
    interior = (r < INTERIOR_LIMIT) & (g > GREEN_LEVEL) & (b < INTERIOR_LIMIT)
    need(edge[0].all() and edge[:, 0].all(), "wrong overview frame")
    result = np.zeros(edge.shape, dtype="int8")
    result[interior] = 1
    result[edge] = -1
    return result


def mask_raster(mask, size):
    """Project a measured movement mask into a supplied design raster without blending."""
    need(mask.shape == (385, 312) and mask.dtype == bool, "wrong movement overview")
    return np.asarray(Image.fromarray(mask).resize(size, Image.Resampling.NEAREST))


def main():
    """Compare existing W18 run/tag views without moving or provisioning evidence."""

    parser = argparse.ArgumentParser(description=main.__doc__)
    parser.add_argument("--root", type=Path, default=ROOT / "work", help="physical private evidence root")
    parser.add_argument("views", nargs="+", metavar="run/view")
    args = parser.parse_args()
    root = args.root.absolute()
    private(root)
    base = None
    for name in args.views:
        need(re.fullmatch(r"[a-zA-Z0-9_-]+/[a-zA-Z0-9_-]+", name), "need run/view")
        path = root / "runs" / (name + ".png")
        private(path, False)
        if base is None:
            base = overview(path)
        else:
            print(path.relative_to(root))
            runs(base, overview(path))


if __name__ == "__main__":
    main()
