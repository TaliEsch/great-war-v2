"""Duplicate only the authenticated skirmish map; never work on the control."""

if __name__ == "__main__" and not __package__:
    from _cli import as_module

    as_module(__file__)

import io
import json
import os
from pathlib import Path

import numpy as np
from PIL import Image

from tools.maps.mapformat.paint import layers
from tools.maps.studio.cross_bundle import (
    CTRL,
    PRIVATE,
    ROLES,
    SECTORS,
    TARGETS,
    alignment,
    compare,
    digest,
    field,
    inventory,
    movement,
    pixels,
    regions,
    require,
    screen,
)
from tools.maps.studio.crossing import create


def prepare():
    os.umask(0o077)
    files = inventory()
    work = PRIVATE / "visual"
    require(work.resolve() == work, "link")
    work.mkdir()
    for f in files:
        path = Path(f["source"])
        if path.suffix == ".tga":
            continue
        blob = path.read_bytes()
        require(digest(blob) == f["sha256"], "changed source")
        create(work / path.name, blob)


def paint_files(write=False):
    os.umask(0o077)
    folder = PRIVATE / "harvest"
    require(folder.resolve() == folder, "unsafe harvest path")
    if write:
        folder.mkdir()
    require(folder.is_dir() and not folder.stat().st_mode & 0o077, "unsafe harvest directory")
    results = {}
    for name, layer in layers(field, "harvest"):
        buf = io.BytesIO()
        layer.save(buf, format="TGA")
        blob = buf.getvalue()
        path = folder / name
        if write:
            create(path, blob)
        require(
            path.resolve() == path and path.is_file() and path.stat().st_nlink == 1 and path.read_bytes() == blob,
            "changed paint " + name,
        )
        results[name] = path
    return results


def visual_files(paint=None):
    files = inventory()
    work = PRIVATE / "visual"
    require(work.resolve() == work and not work.stat().st_mode & 0o077, "unsafe scenery directory")
    for item in files:
        base = Path(item["source"])
        if base.suffix == ".tga" and not paint:
            continue
        actual = paint[base.name] if base.suffix == ".tga" else work / base.name
        require(actual.resolve() == actual and actual.is_file() and actual.stat().st_nlink == 1, base.name)
        blob = actual.read_bytes()
        sha = digest(blob)
        if base.suffix in (".ted", ".tga"):
            require(blob and sha != item["sha256"], "no new scenery")
        else:
            require(sha == item["sha256"], "movement or gameplay list changed: " + base.name)
        item.update(source=str(actual), bytes=len(blob), sha256=sha)
    return files


def paint_roundtrip(source, output):
    """Compare RGB at full resolution, not the preview or toolbar thumbnail."""

    def pixels(path):
        with Image.open(path) as im:
            require(
                im.format == "TGA" and im.size == (683, 838) and im.mode in ("RGB", "RGBA"), "need native colour export"
            )
            return np.asarray(im.convert("RGB"), dtype=np.int16)

    diff = np.abs(pixels(source) - pixels(output))
    print("Vertex colours, mean/max channel error:", float(diff.mean()), int(diff.max()))
    require(not diff.any(), "colour mismatch")


def survey(saved, colour, grid, shared, height):
    os.umask(0o077)
    paint = paint_files()
    files = visual_files(paint)
    ted = next(f["sha256"] for f in files if f["target"].endswith(".ted"))
    evidence = {}
    for tag, recipe in [
        (saved, "dress"),
        (colour, "artcheck"),
        (grid, "crosscheck"),
        (shared, "crossground"),
        (height, "crossheight"),
    ]:
        run = screen(tag, recipe, PRIVATE)
        require((run / "overlay").read_text() == "visual\n", "wrong map overlay")
        expected = ted if tag != saved else next(f["sha256"] for f in inventory() if f["target"].endswith(".ted"))
        require((run / "terrain.sha256").read_text().strip() == expected, "wrong terrain")
        evidence[recipe] = run
    require(
        (evidence["dress"] / "paint.sha256").read_text().strip() == digest(paint["Harvest.tga"].read_bytes()),
        "wrong import",
    )
    paint_roundtrip(paint["Harvest.tga"], evidence["artcheck"] / "again.tga")
    alignment(evidence["crosscheck"] / "grid.png", TARGETS)
    original = field.encode(field.relief())
    compare(original, pixels(evidence["crossheight"] / "out.png"))
    ground = evidence["crossground"]
    regions(
        ground / "regions.png",
        {CTRL: TARGETS, "SHARED": ROLES["SHARED"]},
        {CTRL: [6, 7, 0, 3, 4], "SHARED": SECTORS["SHARED"]},
    )
    movement(ground / "movement.png", original, TARGETS)
    receipt = dict(status="scenery trial only", files=files, evidence={k: str(v) for k, v in evidence.items()})
    return receipt


def reviewed():
    """Re-run each visual check against its original evidence before staging."""
    path = PRIVATE / "visual.json"
    require(path.resolve() == path and path.stat().st_nlink == 1, "not a private receipt")
    record = json.loads(path.read_bytes())
    recipes = ("dress", "artcheck", "crosscheck", "crossground", "crossheight")
    tags = [Path(record["evidence"][key]).name for key in recipes]
    require(survey(*tags) == record, "invalid visual receipt")
    return record["files"], Path(record["evidence"]["crossground"])


if __name__ == "__main__":
    import sys

    if len(sys.argv) == 1:
        prepare()
    elif sys.argv[1:] == ["paint"]:
        paint_files(write=True)
    else:
        receipt = survey(*sys.argv[1:])
        create(PRIVATE / "visual.json", (json.dumps(receipt, indent=2) + "\n").encode())
