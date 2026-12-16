"""Local support for a projected lattice on tall editor frames; not placement."""

from math import hypot
from pathlib import Path

import numpy as np
from PIL import Image

from tools.fields.deploy import BOURLON, WAIST, RUNS, pair, positions
from tools.maps.fort_grid import PHASES
from tools.twwf.screen import project


def bright(im):
    assert im.size == (1600, 1600) and im.mode == "RGB"
    rgb = np.asarray(im)
    lo = rgb.min(axis=-1)
    return (lo >= 112) & ((rgb.max(axis=-1) - lo) <= 45)


def support(mask, xy):
    """White near the centre and at least two hits on each of six rays."""
    u, v = project(*xy)

    def hit(x, y):
        c, r = round(x), round(y)
        patch = mask[r - 2 : r + 3, c - 2 : c + 3]
        return bool(patch.shape == (5, 5) and patch.any())

    c, r = round(u), round(v)
    area = mask[r - 16 : r + 17, c - 16 : c + 17]
    if area.shape != (33, 33) or area.mean() > 0.4:
        return False
    if not hit(u, v):
        return False
    for dx, dy in [(1, 0), (480, 800), (480, -800)]:
        for sign in (-1, 1):
            factor = sign / hypot(dx, dy)
            if sum(hit(u + k * factor * dx, v + k * factor * dy) for k in (7, 11, 15)) < 2:
                return False
    return True


def block():
    return sorted(
        (x + i * 960, y + j * 1600)
        for x, y in PHASES
        for i in range(-4, 4)
        for j in range(-3, 3)
        if abs(x + i * 960) < 3000 and abs(y + j * 1600) < 2600
    )


def sites(stem):
    centres, tips = [], []
    if stem in (WAIST, BOURLON):
        marks = positions(stem)
        commands = [tuple(marks[k]) for k in "SN"]
        for wing, runs in RUNS[stem].items():
            for run in runs:
                rows = list(pair(960, "S" if wing in "AB" else "N", run))
                centres.extend(row[2] for row in rows)
                assert rows[0][3][0] == rows[1][3][0]
                tips.append(rows[0][3][0])
    else:
        assert stem == "Bellicourt"
        commands = [(-8620, -380), (8180, 420)]
        for x, dx in ((-4780, 480), (4820, -480)):
            for y in (8420, -1180, -9180):
                centres.extend([(x, y - 800), (x, y + 800)])
                tips.append((x + dx, y))
    return {"commands": commands, "centres": centres, "tips": tips}


def measure(path, stem):
    with Image.open(path) as im:
        mask = bright(im)
    for label, points in {"central": block(), "shift": [(x + 480, y) for x, y in block()], **sites(stem)}.items():
        visible = [p for p in points if support(mask, p)]
        print(label, len(visible), "/", len(points), visible if label not in ("central", "shift") else "")


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stem", choices=["Bellicourt", WAIST, BOURLON])
    parser.add_argument("frame", type=Path)
    args = parser.parse_args()
    measure(args.frame, args.stem)
