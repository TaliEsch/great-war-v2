"""Independently recheck the W5 ground around the two new skirmish starts."""

if __name__ == "__main__" and not __package__:
    from _cli import as_module

    as_module(__file__)

import argparse
import json
import os
from pathlib import Path

from tools.maps.historical.bellicourt.field import PINS
from tools.maps.skirmish import parse_sob, records, scalar
from tools.maps.studio.bundle import SECTORS, alignment, compare, movement, pixels, regions, screen
from tools.maps.studio.crossing import CTRL, FOLDER, OUTPUT, PRIVATE, ROLES, TARGETS, TITLE, digest, field, require

# Freeze the actual Save As output for the planned smoke package, not a
# promise that an unrelated editor or later Save As will be byte-stable.
EXPORT = {
    ".cpd": (58681, "e5bcd427c8745f00da93dc83275e223cd6005db24543c4d45351982518cc4b66"),
    ".gpd": (3341505, "d6cf746e409fc5f1f938e9aa6962e6a86aa3425a6898793c47fcfd834ec97711"),
    ".sob": (9200604, "b66de7bde8c04a7d18319555db94167bb733c55942eff6d24581d8582626ea2d"),
}


def inventory():
    files = []
    for rel, (size, expected) in PINS.items():
        local = rel.replace(TITLE + "_" + CTRL, OUTPUT)
        path = (PRIVATE / "inputs" if rel.endswith(".tga") else FOLDER) / Path(local).name
        require(path.resolve() == path and path.is_file() and path.stat().st_nlink == 1, str(path))
        blob = path.read_bytes()
        pin = (size, expected) if rel == local else EXPORT[path.suffix]
        require((len(blob), digest(blob)) == pin, "export drift " + local)
        files.append(dict(source=str(path), target=local, bytes=len(blob), sha256=digest(blob)))
        if path.suffix != ".sob":
            continue
        shared = rel == local
        root, doc = parse_sob(path, blob)
        require(
            doc["size"] == [27320, 33520]
            and doc["bounds"] == [[-12440, -15540], [12440, 15540]]
            and doc["region_grid"] == dict(columns=683, rows=838, cell=40),
            "frame drift",
        )
        require(shared or not doc["regions"], "unexpected control territories")
        for kind, value in [("TED", TITLE + ".ted"), ("SOB", path.name)]:
            require(scalar(root, "SOB_INSTANCE_DATA_" + kind + "_NAME_MICROCHUNK") == value, kind + " mismatch")
        require(
            scalar(root, "GameModeClass::MAP_AI_PLAYER_LIST_ENTRY_MICROCHUNK")
            == ("ENVIRONMENTPLAYER" if shared else "ENEMYPLAYER"),
            "layer assignment",
        )
        review = []
        refs = list(records(root, doc, shared, review))
        require(not review, str(review))
        targets = ROLES["SHARED"] if shared else TARGETS
        require(len(refs) == len(targets) and {r["name"] for _, r in refs} == targets.keys(), "roles")
        objects = {r["id"]: r for r in doc["objects"]}
        for role, obj in refs:
            xy = targets[obj["name"]]
            require(list(xy) == obj["xyz"][:2], "moved " + role)
            if role in ("S", "N"):
                print(role, obj["xyz"])
            else:
                require(objects[obj["parent"]]["xyz"][:2] == [n + 75 for n in xy], "parent " + role)
    return files


def main():
    os.umask(0o077)
    p = argparse.ArgumentParser()
    for key in ["save", "grid", "shared", "height"]:
        p.add_argument(key)
    args = p.parse_args()
    files = inventory()
    views = {
        name: screen(tag, recipe, PRIVATE)
        for (name, tag), recipe in zip(
            vars(args).items(), ("crossing", "crosscheck", "crossground", "crossheight"), strict=True
        )
    }
    alignment(views["save"] / "middle.png", TARGETS)
    alignment(views["grid"] / "grid.png", TARGETS)
    original = field.encode(field.relief())
    compare(original, pixels(views["height"] / "out.png"))
    regions(
        views["shared"] / "regions.png",
        {CTRL: TARGETS, "SHARED": ROLES["SHARED"]},
        {CTRL: [6, 7, 0, 3, 4], "SHARED": SECTORS["SHARED"]},
    )
    movement(views["shared"] / "movement.png", original, TARGETS)
    result = dict(
        stem=TITLE,
        status="unverified skirmish, no historical starts",
        files=files,
        evidence={key: str(run) for key, run in views.items()},
    )
    output = PRIVATE / "crossing.json"
    with output.open("x") as handle:
        json.dump(result, handle, indent=2)
        handle.write("\n")
    print(output, digest(output.read_bytes()))


if __name__ == "__main__":
    main()
