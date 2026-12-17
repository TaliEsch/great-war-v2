"""Test dry elevation transfer in a new private room. No game outputs."""

import argparse
import json
import os
import re
from pathlib import Path

from tools.maps import mapio
from tools.twwf.validation import require

from . import edge, elevation, mesh_diff

OUTPUT = elevation.TRIAL + "_SHARED"
NATIVE = elevation.STEM + "_VALE_SHARED.gpd"


def verify_inputs(folder, *, saved=False):
    """Demand the precise four independent originals, plus only the expected three outputs after save."""
    mapio.private(folder)
    expected = set(elevation.PINS)
    if saved:
        expected.update(OUTPUT + suffix for suffix in (".cpd", ".sob", ".gpd"))
    names = {p.name for p in folder.iterdir()}
    backup = folder / "Backup"
    if saved and backup.name in names:
        names.remove(backup.name)
        mapio.private(backup)
        copies = list(backup.iterdir())
        pattern = re.escape(OUTPUT) + r"![0-9]{4}(?:_[0-9]{2}){2}-[0-9]{2}(?:;[0-9]{2}){2}\.sob"
        require(len(copies) == 1 and re.fullmatch(pattern, copies[0].name), "unexpected backup")
        original = folder / (OUTPUT + ".sob")
        mapio.private(original, False)
        mapio.verify_file(copies[0], original.stat().st_size, mapio.digest(original))
    require(names == expected, "unexpected relief files")
    for name in expected:
        mapio.private(folder / name, False)
    elevation.verify({k: (folder / k).read_bytes() for k in elevation.PINS})


def stage(work, slices, checkpoint):
    """Populate the empty private Documents map folder once, only after init."""
    mapio.readback(work, "quentin", "relief-init", "init", verify_images=True)
    folder = work / mapio.DOCS
    mapio.private(folder.parent)
    folder.mkdir(mode=0o700, exist_ok=True)
    mapio.private(folder)
    require(not any(folder.iterdir()), "not empty")
    parts = elevation.candidate(slices, checkpoint)
    elevation.verify(parts)
    for name, body in parts.items():
        flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW
        with os.fdopen(os.open(folder / name, flags, 0o600), "wb") as out:
            out.write(body)
    verify_inputs(folder)


def compare(work, slices):
    """Check native readback by tile, never infer travel or engine safety."""
    run = mapio.readback(work, "elevation", "relief-save", "save", verify_images=True)
    peak = max(mapio.temperatures((run / "console").read_text(errors="replace").splitlines()))
    folder = work / mapio.DOCS
    verify_inputs(folder, saved=True)
    original = slices / NATIVE
    mapio.private(original, False)
    require(mapio.digest(original) == edge.PINS[NATIVE], "wrong native reference")
    output = folder / (OUTPUT + ".cpd")
    require(
        mapio.digest(output) == elevation.PINS[elevation.TRIAL + elevation.SOURCE + ".cpd"],
        "different elevation or mask",
    )
    result = mesh_diff.compare_gpd(original, folder / (OUTPUT + ".gpd"))
    print(json.dumps({"peak": peak, "navigation": result}))
    require(
        result["meshes"]
        and all(
            not any(row[key] for key in ("metadata", "removed", "added", "nonlink"))
            for row in result["meshes"].values()
        ),
        "different navigation",
    )


def main():
    """Stage an isolated input set or check the resulting native save."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("slices", type=Path)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--stage", type=Path, metavar="CHECKPOINT")
    mode.add_argument("--compare", action="store_true")
    args = parser.parse_args()
    os.umask(0o077)
    work = mapio.ROOT / "work"
    mapio.private(work, exact=True)
    if args.compare:
        compare(work, args.slices)
    else:
        stage(work, args.slices, args.stage)


if __name__ == "__main__":
    main()
