"""W19 differential editor gates. Images are measures, not traversal proofs."""

import hashlib
import os

import numpy as np

from tools.maps import mapio
from tools.maps.screen import classify, densest, extension, fit_residual, same_movement

from .audit import WORK, bank, height, image, need, overview, w
from .intake import private, sealed
from .paired import compare

PRIOR_GREEN = 640
MAX_GREEN = 10
FULL_PATCH = 400
MAX_PATCH = 100
MIN_HITS = 105
MIN_BASELINE = 950


def local(tag, recipe, edited):
    run = mapio.readback(WORK, "belleau", tag, recipe)
    source = run / "source"
    private(source, False)
    need(source.read_text() == ("sealed" if edited else "field"), "wrong bind")
    return run


def aligned_pair(before, after, name):
    f, g = [image(run / (name + ".png")) for run in (before, after)]
    # Ground and Vehicle labels are the fixed UI anchors for both zoom levels.
    label = (104, 798, 191, 811)
    need(np.array_equal(w.panel(f, label), w.panel(g, label)), "class selector changed")
    return f, g


def magnified(before, after, names):
    for name in names:
        f, g = aligned_pair(before, after, name)
        area = (536, 390, 1598, 1000)
        prior = classify(w.panel(f, area))[0]
        green, blue, skirt = classify(w.panel(g, area))
        y = 700 - area[1]
        print(
            name,
            "green",
            prior.sum(),
            green.sum(),
            "y700 green before/after, blue, skirt",
            prior[y].sum(),
            green[y].sum(),
            blue[y].sum(),
            skirt[y].sum(),
            "densest 5,20",
            densest(green, 5),
            densest(green, 20),
        )
        need(prior[y].sum() >= PRIOR_GREEN and green[y].sum() < MAX_GREEN, "gap persists")
        need(densest(prior, 20) == FULL_PATCH and densest(green, 20) < MAX_PATCH, "substantial green patch")


def fitted(before, after):
    for name in ("ground", "vehicle"):
        f, g = aligned_pair(before, after, name)
        extension(w.panel(f, w.MOVE), w.panel(g, w.MOVE))
        # Independent approximate 11x11 windows, including likely glyphs.
        for p in (f, g):
            for x in (754, 1067, 1374):

                def count(i, j, k, p=p):
                    return classify(w.panel(p, (i - 5, j - 5, i + 6, j + 6)))[k].sum()

                hits = [count(x, 1418, 1), count(x + 3, 1415, 1), count(x, 1370, 0), count(x, 1360, 0)]
                print(p.parent.name, name, x, "child/flag/patch/exit", *hits)
                need(min(hits) > MIN_HITS, "southern window drift")
        # Steady no-wheel top-down camera; inspect entire southern width.
        patch = (536, 1428, 1598, 1450)
        old = classify(w.panel(f, patch))[0]
        new, blue, _ = classify(w.panel(g, patch))
        print(
            name,
            "green at south",
            old.sum(),
            new.sum(),
            "affected cols",
            old.any(0).sum(),
            new.any(0).sum(),
            "densest 3",
            densest(old, 3),
            densest(new, 3),
        )
        need(old.any(0).sum() > MIN_BASELINE, "baseline missing")
        fit_residual(new, blue)


def main():
    os.umask(0o077)
    w.MAPS = sealed()
    save = local("extend", "extend", False)
    a, b, c = [w.panel(image(save / (s + ".png")), w.MOVE) for s in ["before", "after", "complete"]]
    same_movement(a, w.panel(WORK / "runs/shared/movement.png", w.MOVE))
    extension(a, b)
    same_movement(c, b)
    for tag in ("ring", "mesh", "relief"):
        need((WORK / "runs" / tag / "source").read_text() == "sealed", "wrong field")
    extension(w.panel(WORK / "runs/shared/movement.png", w.MOVE), w.panel(WORK / "runs/ring/movement.png", w.MOVE))
    height("relief")
    overview("mesh", "ring", b)
    fitted(local("south", "south", False), local("full", "south", True))
    magnified(local("stripe", "stripe", False), local("rim", "stripe", True), ["ground", "vehicle"])
    magnified(local("corners", "corners", False), local("tips", "corners", True), ["west", "east", "vWest", "vEast"])
    for tag in ["comp.txt", "paired.txt", "skirmish.json", "skirmish-sealed.json"]:
        f = WORK / tag
        private(f, False)
        print(tag, hashlib.sha256(f.read_bytes()).hexdigest())
    need((WORK / "comp.txt").read_bytes() == (WORK / "paired.txt").read_bytes(), "W2 changed")
    compare()
    bank(revised=True)


if __name__ == "__main__":
    main()
