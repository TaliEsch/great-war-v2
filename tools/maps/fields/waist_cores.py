"""Four target rectangles on the W9 tall view. No editor input or native writes."""

from math import hypot

import numpy as np
from PIL import Image, ImageDraw

from tools.maps.screen import brush as colours
from tools.maps.screen import movement, project
from tools.maps.screen import rim as border
from tools.maps.woodland.terrain import D, H, W, pixel

from .deploy import WAIST, positions
from .survey import CLEAR, require, review

SAMPLE_COUNT = 272
ANCHOR_COUNT = 30
OBJECT_GAP = 1250
LAYOUT_GAP = 1000
MAX_DISPARITY = 160


# W7 axes. The first rectangle is deliberately wider. Preserve the continuous
# light gap through the central pinch and approach both flags on clear ground.
OUTER = {"north": (-3200, 3680, 1760, 5920), "south": (1440, -6280, 4520, -3640)}
CONTEXT = {"north": 1, "south": 2}
# Overview colours from the independent wood08 control; still require correct
# Current Context readout on each side and NA in between after reopening.
CHIPS = ((37, 235, 140), (168, 15, 237))


def inset(rect, d):
    x_min, b, r, t = rect
    require(x_min + 2 * d < r and b + 2 * d < t, "no interior")
    return x_min + d, b + d, r - d, t - d


def corners(rect, projection):
    x_min, b, r, t = rect
    return tuple(round(v) for v in (*projection(x_min, t), *projection(r, b)))


def mini(x, y):
    # Continuous edges in the 312 x 385 overview, so the box is half-open.
    return 156 + x * 312 / 27320, 192.5 - y * 385 / 33520


def boxes(brush):
    return [corners(inset(rect, 720 if brush else 0), mini) for rect in OUTER.values()]


def screen():
    for brush in (False, True):
        for key, (left, top, right, bottom) in zip(OUTER, boxes(brush), strict=True):
            rect = inset(OUTER[key], 720 if brush else 0)
            x_min, b, r, t = rect
            print(
                key,
                "Brush " + str(CONTEXT[key]) if brush else "Movement",
                "drag",
                corners(rect, project),
                "overview",
                (left, top, right, bottom),
                "confirm",
                (101 + (left + right) // 2, 369 + (top + bottom) // 2),
                "hover",
                tuple(round(v) for v in project((x_min + r) / 2, (b + t) / 2)),
            )
    print("clear at neck", tuple(map(round, project(840, 0))))


def design_check(moves, anchors, samples):
    require(moves.shape == (385, 312, 3) and len(samples) == SAMPLE_COUNT, "missing placement survey")
    require(len(anchors) == ANCHOR_COUNT, "incomplete marker check")
    distances = []
    for name, rect in OUTER.items():
        mask = Image.new("1", (W, H))
        ImageDraw.Draw(mask).polygon([pixel(*p) for p in D["woods"][name]], 1)
        x_min, t, r, b = corners(inset(rect, -200), pixel)
        require(np.asarray(mask)[t : b + 1, x_min : r + 1].all(), "outside " + name + " canopy")
        x_min, t, r, b = corners(rect, mini)
        require((moves[t - 2 : b + 2, x_min - 2 : r + 2] == CLEAR).all(), "unclear " + name + " movement")

        def gap(x, y, bounds=rect):
            x_min, b, r, t = bounds
            return hypot(max(x_min - x, x - r, 0), max(b - y, y - t, 0))

        require(min(gap(*p["xyz"][:2]) for p in anchors) > OBJECT_GAP, "near object")
        require(min(gap(*p) for p in samples) > LAYOUT_GAP, "near layout")
        distances.append(round(gap(*positions(WAIST)["X" if name == "north" else "B"])))
    require(abs(distances[0] - distances[1]) < MAX_DISPARITY, "inner claim disparity")
    return distances


def target(files, views):
    anchors, samples = [], []
    review(WAIST, files, views, objects=anchors, samples=samples)
    return design_check(views[2], anchors, samples)


def compare(before, after, bare, brush):
    """One matched framing per view. No ignoring cursor, border or fringe."""

    for pane in (before, after, bare, brush):
        require(pane.shape == (385, 312, 3) and pane.dtype == np.uint8, "wrong pane")
    blue = movement(before, after, boxes(False))
    tinted = colours(bare, brush, boxes(True), CHIPS)
    border(blue, tinted, 5)
    return int(blue.sum()), int(tinted.sum())


if __name__ == "__main__":
    screen()
