"""One private Home boundary trial. Never emit a game file or a field receipt."""

if __name__ == "__main__" and not __package__:
    from _cli import as_module

    as_module(__file__)

import argparse

import numpy as np

from tools.maps.screen import MOVE, TERRITORY, panel
from tools.maps.studio.cross_bundle import CTRL, PRIVATE, ROLES, SECTORS, TARGETS, regions, require, screen
from tools.maps.studio.forest import TED, scratch
from tools.maps.studio.pockets import AXES, STARTS, reviewed, turns

LEFT_MIN = 222
LEFT_MAX = 227
RIGHT_MIN = 261
RIGHT_MAX = 268
TOP_MIN = 172
TOP_MAX = 174
BOTTOM_ROW = 175
ORIGINAL_MIDPOINTS = 3


HOME = (0, 121, 121)


def territory(path):
    regions(path, {CTRL: TARGETS, "SHARED": ROLES["SHARED"]}, {CTRL: [6, 7, 0, 3, 4], "SHARED": SECTORS["SHARED"]})
    return panel(path, TERRITORY, tall=True)


def extension(old, new):
    require(old.shape == new.shape == (377, 306, 3), "wrong overview crop")
    changed = (new != old).any(axis=2)
    rows, cols = np.where(changed)
    require(rows.size and not old[changed].any() and (new[changed] == HOME).all(), "not clear to Home")
    require(
        LEFT_MIN <= cols.min() <= LEFT_MAX
        and RIGHT_MIN <= cols.max() <= RIGHT_MAX
        and TOP_MIN <= rows.min() <= TOP_MAX
        and rows.max() == BOTTOM_ROW,
        "outside seam",
    )
    x = slice(cols.min(), cols.max() + 1)
    require(changed[rows.min() : 176, x].all() and (new[176, x] == HOME).all(), "incomplete strip")
    require(not new[171, x].any() and (new[170, x] == (136, 0, 21)).all(), "need gap before Village")
    return int(rows.size), (int(cols.min()), int(rows.min()), int(cols.max()), int(rows.max()))


def compare(before, after, clear):
    print("Overview pixels added and inclusive box:", extension(before, after))
    for bank, color in enumerate([(18, 92, 40), HOME]):
        command = STARTS[f"MARKER_PLAYER_START_{bank:03}"]
        for axis in AXES:
            for sign in (-1, 1):
                direction = tuple(sign * d for d in axis)
                old, new = [
                    np.array(list(turns((m == color).all(axis=2), clear, command, direction).values()))
                    for m in (before, after)
                ]
                require((new >= old).all(), "loss of turn")
                if bank == 0:
                    require(np.array_equal(old, new), "west changed")
                if bank == 1 and axis == AXES[0]:
                    require(old[:, 0].sum() == ORIGINAL_MIDPOINTS and new[:, 0].all(), "missing east midpoint")
                if axis == AXES[0] or (new != old).any():
                    print("WE"[bank], direction, old.sum(axis=0), "->", new.sum(axis=0))


def capture(tag, step):
    run = screen(tag, step, PRIVATE)
    require(
        (run / "overlay").read_text().strip() == "pocket" and (run / "terrain.sha256").read_text().strip() == TED,
        "wrong map",
    )
    return run


def check(tag):
    scratch(label="pocket")
    _, control = reviewed()
    before = territory(control / "regions.png")
    moves = panel(control / "movement.png", MOVE, tall=True)
    clear = (moves == (0, 255, 0)).all(axis=2)
    trial = capture(tag, "pocket")
    require(np.array_equal(territory(trial / "before.png"), before), "wrong source terrain")
    after = territory(trial / "pocket.png")
    compare(before, after, clear)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("tag")
    check(parser.parse_args().tag)
