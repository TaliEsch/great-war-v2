"""Prepare a private pair for the native editor. Not an installer or playable package."""

import argparse
import os
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image

from tools.maps import mapio
from tools.maps.grid import (
    CORE_COVERAGE,
    CTRL,
    HEIGHT_ERROR,
    MAPS,
    MEAN_ERROR,
    NAME,
    SHARED,
    WORK,
    check_sob,
    lattice,
    pixel,
    pixels,
)
from tools.maps.mapio import require
from tools.maps.screen import travel as overview
from tools.twwf import package

from .plan import windows
from .relief import HIGH, LOW, height
from .reserve import band
from .territory import BITS, paint

NAMES = list(BITS)
TITLE = mapio.MODEL["files"]["thionville"]
INPUT = WORK / "inputs" / (NAME + ".png")
DRY = MAPS / (NAME + "_SHARED.sob")


def image():
    """Use the pinned portal import range on the full world, with no per-slice resize."""
    src = height()
    require((LOW, HIGH) == (-570, 540) and src.shape == (838, 683) and src.dtype == np.uint8, "wrong frame")
    z = LOW + src.astype(float) * (HIGH - LOW) / 255
    require(z.min() > 0, "wet terrain")
    return src, z


def dry():
    """Require all three editor sessions and an independent reopen of the dry layer."""
    mapio.readback(WORK, "thionville", "df-heights", "create", verify_images=True)
    mapio.readback(WORK, "quentin", "df-init", "init", verify_images=True)
    mapio.readback(WORK, "thionville", "df-generate", "generate", verify_images=True)
    run = mapio.readback(WORK, "thionville", "df-reopen", "reopen", verify_images=True)
    mapio.private(DRY, False)
    mapio.private(INPUT, False)
    check_sob(DRY)
    src, z = image()
    require(np.array_equal(src, pixels(INPUT)), "input drift")
    observed = pixels(run / "out.png").astype(float)
    error = np.abs(observed - z * 255 / z.max())
    require(
        error.max() <= 1 and error.mean() <= MEAN_ERROR and error.max() * z.max() / 255 < HEIGHT_ERROR,
        "height transfer",
    )
    core = overview(run / "movement.png")[16:-16, 16:-16]
    require((core == 1).mean() > CORE_COVERAGE and not (core == -1).any(), "dry approach")
    return z


def relocate(root, window, z, shared):
    """Change only bounds, anchor locations and (on shared) declared territory cells."""
    for edge, (x, y) in zip(("MIN", "MAX"), window["bounds"], strict=True):
        field = mapio.prop(root, "GameModeClass::MAP_" + edge + "_BOUNDS_CHUNK")
        field.text = f"{x:.6f} {y:.6f} 0.000000"
    roles = {}
    for name, item in mapio.objects(root):
        xy = window["anchors"][name]
        mapio.position(item, name, xy, lambda x, y: z[pixel(x, y)[::-1]])
        roles[name] = xy
    if shared:
        paint(root, window["zones"])
    return roles


def seed(label, window, layer, raw, z):
    """Copy independent dry companions; never patch TED, CPD or GPD."""
    root = ET.fromstring(raw)
    shared = layer == SHARED
    roles = relocate(root, window, z, shared)
    suffix = SHARED if shared else "CTRL"
    path = MAPS / f"{TITLE}_{label}_SRC_{suffix}.sob"
    for suffix, new in (
        ("NAME", path.stem),
        ("DESC", path.stem),
        ("SOB_NAME", path.name),
        ("TED_NAME", TITLE + ".ted"),
    ):
        mapio.prop(root, "SOB_INSTANCE_DATA_" + suffix + "_MICROCHUNK").text = new
    with path.open("xb") as out:
        ET.ElementTree(root).write(out, encoding="UTF-8", xml_declaration=True, short_empty_elements=False)
    mapio.inventory(path, roles, NAMES if shared else [], lattice=lattice, bounds=window["bounds"])
    for ext in (".gpd", ".cpd"):
        mapio.copy(DRY.with_suffix(ext), path.with_suffix(ext))
    return set(roles)


def layers():
    """Only original, independently authenticated anchor records are editable."""
    mapio.private(MAPS)
    require(not any(p.name.upper().startswith(TITLE) for p in MAPS.iterdir()), "existing field")
    z = dry()
    stem, *pin = package.KITS["belleau"]
    control = package.original(pin, stem=stem)
    mapio.copy(MAPS / (NAME + ".ted"), MAPS / (TITLE + ".ted"))
    for label, window in zip(("RIDGE", "VALE"), windows(), strict=True):
        names = set()
        for layer in (CTRL, SHARED):
            source = control[f"Data/Art/Maps/ServerObjects/{stem}_{layer}.sob"]
            names.update(seed(label, window, layer, source, z))
        require(names == set(window["anchors"]), "missing role")


def reserves():
    """Replace only verified dry SHARED source CPDs. Final outputs must not exist yet."""
    mapio.private(MAPS)
    original = DRY.with_suffix(".cpd")
    mapio.private(original, False)
    data = original.read_bytes()
    outputs = {}
    for label, window in zip(("RIDGE", "VALE"), windows(), strict=True):
        mapio.selections(mapio.recipe("thionville/" + label.lower() + "ground"), [p.name for p in MAPS.iterdir()])
        path = MAPS / f"{TITLE}_{label}_SRC_SHARED.cpd"
        mapio.private(path, False)
        require(path.read_bytes() == data, "expected a fresh dry layer")
        outputs[path] = band(data, window["bounds"])
    for path, changed in outputs.items():
        pending = path.with_suffix(".new")
        with pending.open("xb") as out:
            out.write(changed)
        pending.replace(path)
        print(path.name, mapio.digest(path))


def main():
    """Write only to this checkout's private editor scratch."""
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", choices=("height", "layers", "reserve"))
    args = parser.parse_args()
    mapio.private(WORK)
    if args.stage == "height":
        mapio.private(INPUT.parent)
        with INPUT.open("xb") as out:
            Image.fromarray(image()[0]).convert("RGB").save(out, format="PNG")
    elif args.stage == "reserve":
        reserves()
    else:
        layers()


if __name__ == "__main__":
    main()
