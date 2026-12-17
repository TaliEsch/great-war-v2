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
from tools.twwf.validation import unique


@dataclass(frozen=True)
class Handoff:
    """A reviewed set of inputs, not permission to stage them."""

    stem: str
    directory: str
    sparse: bool
    receipt: tuple[int, str]
    views: dict[str, tuple[int, str]]


def recipe(policy):
    """Bind one registered handoff policy to its independent reopen receipts."""
    field = mapio.MODEL["handoffs"][policy]["field"]
    stem = mapio.MODEL["files"][field]
    path = ROOT / "maps" / field / "editor/reopens.json"
    require(path.resolve() == path, "nonlocal reopens")
    spec = json.loads(path.read_text(), object_pairs_hook=unique)
    paired = policy == "sealed"
    keys = {"before", "frame", "window", "counts", "targets", "neck"} if paired else set()
    require(spec.keys() == {"labels", "selected", "card"} | keys, "reopen fields")
    names = set(mapio.SPARSE["views"]) | ({"height", "ground"} if paired else set())
    require(spec["labels"].keys() == {"ground" if paired else "movement", "vehicle"}, "class labels")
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
