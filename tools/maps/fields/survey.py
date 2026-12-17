"""Veto a proposed ordinary layout using the actual two tall-view reopens.

No registration, terrain inference or binary editing. Caller must review the
receipt, evidence provenance and separate height survey before using a result.
"""

import hashlib
from io import BytesIO
from pathlib import Path

import numpy as np
from PIL import Image

from tools.maps import mapio, screen
from tools.maps.bourlon2 import terrain
from tools.maps.mapformat.evidence import classes, read, recipe, tall
from tools.maps.mapio import ROOT, ROWS, inspect, require
from tools.maps.screen import MOVE, PALETTE, SCALE, TERRITORY, check_grid, crop, legend, patch, scale
from tools.maps.skirmish import parse_sob

from . import relief
from .deploy import BOURLON, PHASES, WAIST, D, plan, positions, scripts

SPARSE = recipe("sparse")
SEALED = recipe("sealed")

MAGNET_COUNT = 10
ANCHOR_COUNT = 16


REGION = dict(zip(ROWS[BOURLON], PALETTE, strict=True))
WAIST_REGION = dict(zip(ROWS[WAIST], PALETTE[:6], strict=True))
ZONE, CLEAR, SKIRT = (18, 52, 86), (0, 255, 0), (188, 0, 188)


def border(stem, moves):
    edge = (moves == SKIRT).all(axis=-1)
    if stem == BOURLON:
        require(edge[[0, -1]].all() and edge[:, [0, -1]].all(), "wrong movement pane")
        return
    # W9 places the viewport outline over the outermost three pixels.
    require(stem == WAIST, "unknown movement pane")
    border_ok = edge | (moves == 0).all(axis=-1) | (moves == screen.FULL_CHANNEL).all(axis=-1)
    for ok, purple in ((border_ok, edge), (border_ok.T, edge.T)):
        require(ok[:3].all() and ok[-3:].all(), "wrong viewport frame")
        require(purple[3:10, 14:-14].all() and purple[-10:-3, 14:-14].all(), "missing skirt")


def panes(grid, regions, movement, *, stem):
    top, paint, travel = map(tall, (grid, regions, movement))
    legend(paint, len(ROWS[stem]), veto_extra=True)
    moves = crop(travel, MOVE)
    border(stem, moves)
    return top, crop(paint, TERRITORY), moves


def sample(pane, xy, c, r, what):
    square = patch(pane, *xy, r)
    require(square.shape == (2 * r + 1, 2 * r + 1, 3) and (square == c).all(), f"{what} at {xy}")


def approaches(stem):
    if stem == BOURLON:
        for key, x, y, a, b in plan("saddles")["exits"]:
            yield key, (x, y), (a, b)
    else:
        require(stem == WAIST, "unknown design")
        for key, start, end in D["exits"]:
            yield {"south": "S", "north": "N"}.get(key, key), tuple(start), tuple(end)


def placements(stem, anchors, parents, views, *, samples=None):
    top, paint, travel = views
    zoom = scale(top) if stem == WAIST else SCALE
    require(stem in ROWS, "unknown territory layout")
    legend = WAIST_REGION if stem == WAIST else REGION
    for role in "CZ":
        if role in legend:
            require(not (paint == legend[role]).all(axis=-1).any(), "unused sector " + role)

    def ground(role, xy, r=2, kind=CLEAR):
        sample(paint, xy, legend[role], r, "territory " + role)
        sample(travel, xy, kind, r, "movement " + role)

    def flag(name, xy):
        parent = parents.pop(name)
        require(tuple(parent) == tuple(k + 75 for k in xy), "flag offset " + name)
        return parent

    parents = parents.copy()
    marks = positions(stem)
    for role, xy in marks.items():
        require(list(xy) == anchors[role]["xy"], "review saved placement " + role)
        check_grid(top, role, xy, zoom)
        ground(role, xy)
        if role in ("S", "N"):
            x, y = xy
            require((x % 960, y % 1600) in PHASES, "review command lattice " + role)
            for dx in (-960, 960):
                ground(role, (x + dx, y))
        else:
            ground(role, flag(role, xy))
    magnets = {tuple(row["xy"]): name for name, row in anchors.items() if name.startswith("M")}
    require(len(magnets) == MAGNET_COUNT and len(anchors) == ANCHOR_COUNT, "unexpected reserve count")
    for i, (role, start, exit_xy) in enumerate(approaches(stem)):
        require(start in magnets, "unmatched magnet " + str(start))
        name = magnets.pop(start)
        require(name == f"M{i:03}", "reserve alias at " + str(start))
        ground(role, start, 2, ZONE)
        ground(role, flag(name, start), 2, ZONE)
        ground(role, exit_xy)
    require(not magnets and not parents, "unmatched approach or flag")

    def offer(wing, xy):
        ground(wing, xy)
        if samples is not None:
            samples.append(xy)

    return scripts(stem, offer)


def review(stem, files, views, *, objects=None, samples=None):
    result = inspect(stem, files)
    require(not result["review"], str(result["review"]))

    objs = {}
    for name, data in files.items():
        if name.endswith(".sob"):
            _, doc = parse_sob(Path(name), data)
            objs.update((row["id"], row) for row in doc["objects"])
        elif name.endswith(".tga"):
            with Image.open(BytesIO(data)) as im:
                require(im.size == (1024, 1024) and im.mode == "RGBA" and im.format == "TGA", "preview")
                im.load()
    anchors = result["anchors"]
    parents = {}
    for key, row in anchors.items():
        p = objs[row["anchor"]]["parent"]
        if p is not None:
            parents[key] = objs[p]["xyz"][:2]
    if objects is not None:
        objects.extend(objs.values())
    return placements(stem, anchors, parents, views, samples=samples)


def survey(stem, root, receipt, views):
    # Paths and expected hashes must come from the reviewed handoff, never
    # discovered from sibling working trees. Use private local copies only.
    required = {tag: views[tag] for tag in ("grid", "regions", "movement")}
    files, images = read(stem, root, receipt, required)
    layout = review(stem, files, panes(*images.values(), stem=stem))
    return {name: hashlib.sha256(data).hexdigest() for name, data in layout.items()}


def sparse_ground(regions, moves):
    for colour in REGION.values():
        painted = (regions == colour).all(axis=-1)
        require(not painted[185:192].any() and not painted[85:290, 152:154].any(), "paint across gap")
    zone = (moves == ZONE).all(axis=-1)
    for band in zone, zone.T:
        require(band[16:-16, 17:23].all() and band[16:-16, -23:-17].all(), "broken reserve ring")
    require(not zone[29:-29, 29:-29].any(), "reserve zone beyond rim")
    for i, (_, _, end) in enumerate(approaches(BOURLON)):
        sample(moves, end, CLEAR, 5, "arrival shoulder e" + str(i))


def surveyed(stem, files, raw):
    views = panes(raw["grid"], raw["regions"], raw["movement"], stem=stem)
    if stem == BOURLON:
        require("vehicle" in raw, "need second movement class")
        classes(SPARSE, raw, views[2])
        sparse_ground(*views[1:])
    samples = []
    objects = []
    layout = review(stem, files, views, objects=objects, samples=samples)
    return layout, objects, samples


def verified(stem, root, receipt, views):
    """For reviewed final reopens only. Return the bytes actually surveyed."""

    spec = {WAIST: SEALED, BOURLON: SPARSE}[stem]
    require(views.keys() == spec["selected"].views.keys() | {"height"}, "incomplete field evidence")
    files, raw = read(stem, root, receipt, views)
    result = surveyed(stem, files, raw)
    layout, objects, samples = result
    heights = relief.check(stem, raw["height"], objects, samples)
    if "before" in spec:
        require(compare(spec, root.parent, files, raw, result) == heights, "W19 relief mismatch")
    return files, layout, heights


def compare(spec, work, files, raw, result):
    before = spec["before"]
    stem = before.stem
    old, prior = read(stem, work / before.directory, before.receipt, before.views)
    require(
        old.keys() == files.keys()
        and {k for k in old if old[k] != files[k]} == {mapio.asset(name) for name in mapio.COMPANIONS},
        "expected only SHARED companions to change",
    )

    def view(data):
        return panes(data["grid"], data["regions"], data["movement"], stem=stem)

    _, r, m = view(prior)
    _, region, moves = view(raw)
    require(np.array_equal(r, region) and prior["height"] == raw["height"], "terrain or region drift")
    screen.extension(m, moves)
    classes(spec, prior, m, "before")
    classes(spec, raw, moves, residual=screen.fit_residual)
    baseline = surveyed(stem, old, prior)
    require(baseline == result, "deployment drift")
    return relief.check(stem, prior["height"], *baseline[1:])


def bank(work, tag):
    """Bank a W20 height reopen only against the original Bourlon design."""
    mapio.bank(work, tag, relief.transfer, terrain.check("saddles")[0])


def clearances(mask):
    """Reject W18 village, lane, pad and road encroachment on a measured mask."""
    wood = screen.mask_raster(mask, terrain.SIZE)
    points = terrain.clearances("saddles", wood, preserve_village=True)
    mapio.require(points.keys() == terrain.check("saddles")[0].keys(), "roster")
    return wood


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument("policy", choices=mapio.MODEL["handoffs"])
    record = {"sealed": SEALED, "sparse": SPARSE}[parser.parse_args().policy]["selected"]
    base = ROOT / "work" / record.directory
    if "height" in record.views:
        print(verified(record.stem, base, record.receipt, record.views)[2])
    else:
        result = surveyed(record.stem, *read(record.stem, base, record.receipt, record.views))
        print("Bourlon sparse: scripts, objects, samples", *map(len, result))
