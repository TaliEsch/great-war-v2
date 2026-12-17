"""Pinned editor receipts and movement-class evidence. Never discover a drop."""

import hashlib
import json
import os
import re
import stat
from dataclasses import dataclass
from io import BytesIO
from pathlib import Path

import numpy as np
from PIL import Image

from tools.maps import mapio, screen
from tools.maps.mapio import ROOT, directory, require, targets
from tools.twwf.validation import integer, unique

RUN_COUNT = 2
PAIRED = {"before", "frame", "window", "counts", "targets", "neck", "commands", "elevations", "peak"}


@dataclass(frozen=True)
class Handoff:
    """A reviewed set of inputs, not permission to stage them."""

    stem: str
    directory: str
    sparse: bool
    receipt: tuple[int, str]
    views: dict[str, tuple[int, str]]


def _card(card):
    require(isinstance(card, dict) and card.keys() == {"caption", "reserves", "checks", "scope"}, "card fields")
    for key, length in (("caption", 3), ("reserves", 4)):
        require(isinstance(card[key], list) and len(card[key]) == length, "card rows")
    lines = [*card["caption"], *card["reserves"], card["checks"]]
    require(all(isinstance(v, str) and v.strip() for v in lines) and isinstance(card["scope"], str), "card text")


def _paired(spec):
    integer(spec["peak"], 1)
    mapio.record(1, spec["elevations"])
    commands = spec["commands"]
    require(isinstance(commands, dict) and list(commands) == list("SN"), "command order")
    for point in commands.values():
        _point(point)
    integer(spec["frame"], 0, screen.MOVE_WIDTH * screen.MOVE_HEIGHT)
    box = spec["window"]
    require(isinstance(box, list) and mapio.numbers(box, 4, mapio.TALL_SIZE + 1), "detail bounds")
    left, top, right, bottom = box
    require(left < right and top < bottom, "empty detail")
    counts = spec["counts"]
    require(isinstance(counts, dict) and counts.keys() == {"before", "selected"}, "detail phases")
    for row in counts.values():
        require(isinstance(row, dict) and row.keys() == spec["labels"].keys(), "detail classes")
        for count in row.values():
            integer(count, 0, (right - left) * (bottom - top))
    targets_by_name = spec["targets"]
    require(isinstance(targets_by_name, dict) and list(targets_by_name) == ["north", "south"], "target order")
    _point(spec["neck"])
    for target in targets_by_name.values():
        require(isinstance(target, dict) and target.keys() == {"box", "claim", "chip", "context"}, "target fields")
        chip = target["chip"]
        require(isinstance(chip, list) and mapio.numbers(chip, 3, 256), "target chip")
        require(target["claim"] in ("A", "B", "X", "Y"), "target claim")
        integer(target["context"], 1, screen.STAND_BOXES)
        rect = target["box"]
        require(isinstance(rect, list) and len(rect) == len(box), "target rectangle")
        _point(rect[:2])
        _point(rect[2:])
        require(rect[0] < rect[2] and rect[1] < rect[3], "empty target")


def _point(point):
    require(isinstance(point, list), "world point")
    for value, size in zip(point, mapio.MODEL["world"], strict=True):
        integer(value, -size // 2, size // 2)


def recipe(policy):
    """Bind one registered handoff policy to its independent reopen receipts."""
    field = mapio.MODEL["handoffs"][policy]["field"]
    stem = mapio.MODEL["files"][field]
    path = ROOT / "maps" / field / "editor/reopens.json"
    require(path.resolve() == path, "nonlocal reopens")
    spec = json.loads(path.read_text(), object_pairs_hook=unique)
    paired = policy == "sealed"
    keys = PAIRED if paired else set()
    require(spec.keys() == {"labels", "selected", "card", "runs"} | keys, "reopen fields")
    names = set(mapio.SPARSE["views"]) | ({"height", "ground"} if paired else set())
    require(spec["labels"].keys() == {"ground" if paired else "movement", "vehicle"}, "class labels")
    _card(spec["card"])
    runs = spec["runs"]
    require(isinstance(runs, dict) and list(runs) == list("ABXY"), "deployment wings")
    for pair in runs.values():
        require(isinstance(pair, list) and len(pair) == RUN_COUNT, "deployment count")
        for run in pair:
            require(isinstance(run, list) and run, "empty run")
            _point(run[:-1])
            require(integer(run[-1], -1, 1) in (-1, 1), "deployment bend")
    if paired:
        _paired(spec)
    for digest in spec["labels"].values():
        mapio.record(1, digest)
    for key in ("before", "selected") if paired else ("selected",):
        row = spec[key]
        require(row.keys() == {"directory", "receipt", "views"}, "receipt fields")
        require(re.fullmatch(re.escape(stem) + "-[a-z0-9_]{8}", row["directory"]), "receipt directory")
        require(row["views"].keys() == names, "incomplete field evidence")
        for pin in [row["receipt"], *row["views"].values()]:
            mapio.record(*pin)
        views = {name: tuple(pin) for name, pin in row["views"].items()}
        spec[key] = Handoff(stem, row["directory"], True, tuple(row["receipt"]), views)
    return spec


def fetch(root, path, size, digest):
    """Authenticate one independent file without following any link."""
    path = Path(path)
    require(path.is_relative_to(root) and ".." not in path.parts, "outside authorized drop")
    mapio.record(size, digest)
    with directory(path.parent) as folder:
        flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK
        with os.fdopen(os.open(path.name, flags, dir_fd=folder), "rb") as f:
            s = os.fstat(f.fileno())
            require(
                stat.S_ISREG(s.st_mode) and s.st_uid == os.getuid() and s.st_nlink == 1 and s.st_size == size,
                "not a private single file of expected size",
            )
            data = f.read(size + 1)
    require(len(data) == size and hashlib.sha256(data).hexdigest() == digest, "content drift")
    return data


def collect(stem, root, manifest, size, digest):
    """Require every field member exactly once, under the authenticated drop."""
    with directory(root) as folder:
        s = os.fstat(folder)
        require(s.st_uid == os.getuid() and not s.st_mode & 0o077, "need private parent")
    doc = json.loads(fetch(root, manifest, size, digest))
    pending = targets(stem)
    files = {}
    for row in doc["files"]:
        name = row["target"]
        require(name in pending and Path(row["source"]).name == Path(name).name, "unexpected field file")
        pending.remove(name)
        files[name] = fetch(root, row["source"], row["bytes"], row["sha256"])
    require(not pending, "missing field files")
    return files


def read(stem, root, receipt, views):
    """Read all named images alongside the receipt-bound native files."""
    require(all(isinstance(k, str) and re.fullmatch("[a-z]+", k) for k in views), "invalid view name")
    files = collect(stem, root, root / "receipt.json", *receipt)
    return files, {k: fetch(root, root / (k + ".png"), *v) for k, v in views.items()}


def tall(data):
    """Decode only a full-size RGB editor frame."""
    with Image.open(BytesIO(data)) as im:
        require(
            im.format == "PNG" and im.size == (mapio.TALL_SIZE, mapio.TALL_SIZE) and im.mode == "RGB",
            "need tall editor view",
        )
        return np.array(im)


def classes(spec, raw, moves, phase="selected", *, residual=None):
    """Verify each label before comparing its full pane or measured frame and detail."""
    for tag, digest in spec["labels"].items():
        image = tall(raw[tag])
        label = image[794:817, 100:206].tobytes()
        require(hashlib.sha256(label).hexdigest() == digest, "wrong movement label " + tag)
        pane = screen.crop(image, screen.MOVE)
        if "before" not in spec:
            require(np.array_equal(moves, pane), "class mismatch " + tag)
            continue
        require(screen.same_movement(moves, pane).sum() == spec["frame"], "class frame drift")
        green, blue, _ = screen.classify(screen.crop(image, spec["window"]))
        require(green.sum() == spec["counts"][phase][tag], "detail changed")
        if residual is not None:
            residual(green, blue)
