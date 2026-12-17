"""Prepare a distinct ordinary Bellicourt control seed from authenticated copies."""

if __name__ == "__main__" and not __package__:
    from _cli import as_module

    as_module(__file__)

import os
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.maps.historical.bellicourt.stage import digest, snapshot
from tools.maps.studio.bellicourt import CTRL, ROLES, TITLE, objects, prop
from tools.maps.studio.verify import MAPS, WORK, field, require

PRIVATE = WORK / "lead-editor"
FOLDER = PRIVATE / MAPS.relative_to(WORK)
SEED = TITLE + "_SWNE"
OUTPUT = TITLE + "_ALLIED_CTRL"
STARTS = {"MARKER_PLAYER_START_000": (-8620, -380), "MARKER_PLAYER_START_001": (8180, 420)}
TARGETS = dict(ROLES[CTRL], **STARTS)


def create(path, blob):
    require(path.resolve() == path, "unexpected link")
    with path.open("xb") as handle:
        handle.write(blob)
    require(digest(path.read_bytes()) == digest(blob), "short write")
    print(digest(blob), path.name)


def seed(blob):
    tree = ET.fromstring(blob)
    rows = dict(objects(tree))
    require(rows.keys() == TARGETS.keys(), "unexpected roles")
    z = field.LOW + field.encode(field.relief()).astype(float) * (field.HIGH - field.LOW) / 255
    for name, (x, y) in STARTS.items():
        require((x % 960, y % 1600) in {(20, 1220), (500, 420)}, "off proposed grid")
        pos = prop(rows[name], "POSITION_DATAPACK_CHUNK")
        require(list(map(float, pos.text.split()))[:2] == list(ROLES[CTRL][name]), "not a W5 start")
        c, r = field.pixel(x, y)
        pos.text = f"{x:.6f} {y:.6f} {z[r, c] + 0.01:.6f}"
        prop(rows[name], "Z_OFFSET_DATAPACK_CHUNK").text = "0.010000"
    return ET.tostring(tree, encoding="UTF-8", xml_declaration=True, short_empty_elements=False)


def prepare(source):
    os.umask(0o077)
    require(
        FOLDER.resolve() == FOLDER and PRIVATE.is_dir() and not PRIVATE.stat().st_mode & 0o077,
        "need real private directory",
    )
    files = snapshot(source)
    FOLDER.mkdir(parents=True)
    for rel, original in files.items():
        blob = original
        path = Path(rel)
        name = path.name
        if path.stem == TITLE + "_" + CTRL:
            name = SEED + path.suffix
            if path.suffix == ".sob":
                blob = seed(blob)
        create((PRIVATE / "inputs" if path.suffix == ".tga" else FOLDER) / name, blob)


if __name__ == "__main__":
    prepare(*sys.argv[1:])
