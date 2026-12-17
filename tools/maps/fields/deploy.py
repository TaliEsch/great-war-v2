"""Ordinary north/south deployment. Original paid starts, never borrowed tables."""

import re
from math import dist
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from tools.maps.bourlon2.terrain import TITLE as BOURLON
from tools.maps.bourlon2.terrain import layers, plan
from tools.maps.fort_grid import BASE, SRC, dimensions, endpoints
from tools.maps.grid import lattice
from tools.maps.mapformat.evidence import recipe
from tools.maps.woodland.terrain import D, H, W, pixel

EDGE_MARGIN = 360
COMMAND_MARGIN = 2700
FLAG_MARGIN = 1350
EXIT_MARGIN = 1200
STEM_REFERENCES = 2
CENTRE_GAP = 1500
PIECE_GAP = 1000
LAYOUT_SIZE = 8


SEALED = recipe("sealed")
SPARSE = recipe("sparse")
WAIST = SEALED["selected"].stem
RUNS = {WAIST: SEALED["runs"], BOURLON: SPARSE["runs"]}
FACING = {
    "S": {0: ("_03", 90.022003173828), -1: ("_04", 149.0110168457), 1: ("_02", 30.945068359375)},
    "N": {0: ("", 269.97802734375), -1: ("_05", 210.98901367188), 1: ("_01", 329.05499267578)},
}


def reference(src=SRC):
    root = src / "lua/lua/TrenchTemplates"
    for side, direction in [("S", "SOUTH"), ("N", "NORTH")]:
        text = (root / f"FAR_20x25_MAP_01_TMP_{direction}_000_PLAYER.lua").read_text()
        for suffix, angle in FACING[side].values():
            assert re.search(
                r'\["Facing"\] = ' + re.escape(str(angle)) + r',\s*\["ObjectType"\] = "' + BASE + suffix + '"', text
            )
    return dimensions(src)[BASE]


def ground(stem):
    if stem == BOURLON:
        source = plan("saddles")
        boxes = {k: v[1:] for k, v in source["regions"].items()}
        commands = {k: v[-2:] for k, v in source["commands"].items()}
        flags = {k: v[-2:] for k, v in source["claims"].items()}
        exits = [v[-2:] for v in source["exits"]]
        trees, _, town = layers("saddles")
        return boxes, commands, flags, exits, trees | town
    assert stem == WAIST
    boxes = {k: v["box"] for k, v in D["zones"].items()}
    # W9 ALLIED_CTRL, not W7's diagram. Require these again on each handoff.
    commands = {k: v.copy() for k, v in SEALED["commands"].items()}
    flags = D["layouts"]["waist"]
    exits = [v[-1] for v in D["exits"]]
    mask = Image.new("L", (W, H))
    draw = ImageDraw.Draw(mask)
    for path in D["woods"].values():
        draw.polygon([pixel(*p) for p in path], fill=1)
    for key in ("Lucy-le-Bocage", "Belleau fringe", "Bouresches"):
        x, y = D["landmarks"][key]
        draw.rectangle((pixel(x - 690, y + 690), pixel(x + 690, y - 690)), fill=1)
    return boxes, commands, flags, exits, np.asarray(mask, bool)


def pair(size, side, run):
    x, y, k = run
    assert k in (-1, 1)
    tip = x + 960 * k, y
    bend = x + 1440 * k, y + (-800 if side == "S" else 800)
    for turn, centre in ((0, (x, y)), (k, bend)):
        suffix, angle = FACING[side][turn]
        assert lattice(*centre)
        a, b = endpoints(centre, angle, size, "grid")
        assert tip in (a, b)
        other = b if a == tip else a
        samples = [(tip[0] + (other[0] - tip[0]) * i // 16, tip[1] + (other[1] - tip[1]) * i // 16) for i in range(17)]
        yield BASE + suffix, angle, centre, samples


def clear(ground_data, wing, p):
    boxes, commands, flags, exits, obstacles = ground_data
    x, y = p
    left, b, r, t = boxes[wing]
    if min(x - left, y - b, r - x, t - y, 11400 - abs(x), 14500 - abs(y)) < EDGE_MARGIN:
        return False
    if any(dist(p, q) < COMMAND_MARGIN for q in commands.values()):
        return False
    if any(dist(p, q) < FLAG_MARGIN for q in flags.values()):
        return False
    if any(dist(p, q) < EXIT_MARGIN for q in exits):
        return False
    col, row = pixel(x, y)
    return not obstacles[row - 8 : row + 9, col - 8 : col + 9].any()


def map_script(stem):
    """Use the same local stock handoff with two Allied and two German claims."""
    assert stem in RUNS
    source = Path("tools/maps/studio/V2_BELLICOURT_00.lua").read_text()
    # Change only the claim count; preserve the surrounding bytes for the sealed kit.
    text, count = re.subn(r"('ALLIED'\s*,\s*)1(?=\s*\))", r"\g<1>2", source)
    if count != 1 or source.count("V2_BELLICOURT_00") != STEM_REFERENCES:
        raise ValueError("expected exactly one Allied single-claim binding")
    return text.replace("V2_BELLICOURT_00", stem).replace("Bellicourt:", stem + ":").encode("ascii")


def positions(stem):
    _, commands, flags, _, _ = ground(stem)
    return {**commands, **flags}


def template(records):
    """Encode ordered (object type, centre, facing) offers as one Lua table."""
    lines = [
        f'    {{ObjectType="{kind}", Position={{X={centre[0]:d}, Y={centre[1]:d}}}, Facing={angle!s}}},'
        for kind, centre, angle in records
    ]
    return ("return {\n" + "\n".join(lines) + "\n}\n").encode("ascii")


def layout(stem, check=None):
    size = reference()
    ground_data = ground(stem)
    occupied, centres = [], []
    for side, direction, wings in [("S", "SOUTH", "AB"), ("N", "NORTH", "XY")]:
        records = []
        for wing in wings:
            for run in RUNS[stem][wing]:
                current = []
                for kind, angle, centre, samples in pair(size, side, run):
                    assert all(dist(centre, c) > CENTRE_GAP for c in centres), centre
                    centres.append(centre)
                    for p in samples:
                        assert clear(ground_data, wing, p), (wing, p)
                        assert all(dist(p, prior) > PIECE_GAP for prior in occupied), (wing, p)
                        if check is not None:
                            check(wing, p)
                    current.extend(samples)
                    records.append((kind, centre, angle))
                occupied.extend(current)
        assert len(records) == LAYOUT_SIZE
        data = template(records)
        for suffix in ("", "_PLAYER"):
            yield "TrenchTemplates/" + stem + "_TMP_" + direction + "_000" + suffix + ".lua", data


def scripts(stem, check=None):
    return dict(layout(stem, check)) | {"MapScripts/" + stem + ".lua": map_script(stem)}
