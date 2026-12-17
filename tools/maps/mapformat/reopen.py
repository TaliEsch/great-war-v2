"""Rehearse pinned sample changes on a private read-only editor overlay."""

import argparse
import os
import stat
from importlib import import_module
from pathlib import Path

from tools.maps import isolate, mapio
from tools.maps.mapio import require

from . import identity

STEM = "PUB_20x25_MAP_01_00"
VARIANTS = ("combined", "shared")
SHARED = "_SHARED.sob"
SHARED_PIN = "e8fec514db4e76ad8322710b918f0e38aff355dab8cde1c85225955829fb8181"
MOVE = "3c8c0f8704732344110026964bf874304c2314c58fe8933562a9dcf66c32f8b5"
PINS = {
    ".ted": "2d50b25d44329344d404a2ca8cae2299c0523349cd8e64a5d53fcf6bd4dad49f",
    "_ALLIED_CTRL.cpd": "2026fee1dd6f0fee5880b1c09b276e773c92d3f1afa1f8000fabbafd76aaa712",
    "_ALLIED_CTRL.gpd": "e0c7f03cdb483266f4ca42bbed195136874b373142aa757040615d602807c685",
    "_ALLIED_CTRL.sob": "a76dbe7524ef039ac4db416b103f755b831afd5037027396e3cdc6f7dd1a2fd7",
}


def member(path, pin):
    """Read a single independent sample member with the exact pinned identity."""
    require(path.is_absolute(), "unsafe sample root")
    require(path.parent.resolve(strict=True) == path.parent, "linked sample directory")
    info = path.lstat()
    require(
        path.resolve(strict=True) == path
        and stat.S_ISREG(info.st_mode)
        and info.st_uid == os.getuid()
        and info.st_nlink == 1,
        "unsafe sample",
    )
    data = path.read_bytes()
    require(identity(data)["sha256"] == pin, "not the stock sample: sample drift")
    return data


def pins(version, *, edited):
    """The unchanged SHARED objects must accompany the two new navigation inputs."""
    require(version is None or version in VARIANTS, "bad sample overlay")
    if version is None:
        return {k: MOVE if edited and k.endswith(".sob") else v for k, v in PINS.items()}
    quartet = import_module("tools.maps.mapformat.quartet")
    if version == "shared":
        return quartet.pins("shared" if edited else "shared-stock") | {SHARED: SHARED_PIN}
    return quartet.pins(version) if edited else PINS


def marker(sample, version=None):
    """Rename a pinned sample; edit the marker alone, CTRL quartet or both navigation pairs."""
    require(sample == isolate.DATA.parent, "not the private sample root")
    mapio.private(sample, exact=True)
    folder = sample / "SampleMods/SkirmishTestMap/Data/Art/Maps"
    result = {}
    for suffix, pin in pins(version, edited=False).items():
        sub = {".ted": "", ".sob": "ServerObjects"}.get(Path(STEM + suffix).suffix, "Passability")
        path = folder / sub / (STEM + suffix)
        data = member(path, pin)
        if version is None and suffix.endswith(".sob"):
            data = import_module("tools.maps.mapformat.sob").Objects(path, data).move(3, "x", -8591.274414)
            require(identity(data)["sha256"] == MOVE, "unexpected edit")
        result[suffix] = data
    if version is not None:
        result = edits(version, result)
    return {mapio.MODEL["files"]["sample"] + suffix: data for suffix, data in result.items()}


def edits(version, result):
    """Apply the pinned layer transforms, passing SHARED objects through untouched."""
    require(version in VARIANTS, "bad sample overlay")
    parts = dict(result)
    fixed = {SHARED: parts.pop(SHARED)} if version == "shared" else {}
    return import_module("tools.maps.mapformat.quartet").build(version, parts) | fixed


def directory(work, version):
    """Keep the marker, CTRL and SHARED input sets separate."""
    require(version is None or version in VARIANTS, "bad sample overlay")
    return work / ("sample" if version is None else "sample-" + version)


def inspect(folder, version=None):
    """Authenticate *every* overlay input independently of the staging process."""
    mapio.private(folder, exact=True)
    stem = mapio.MODEL["files"]["sample"]
    files = {stem + suffix: pin for suffix, pin in pins(version, edited=True).items()}
    require({p.name for p in folder.iterdir()} == files.keys(), "different input set")
    for name, pin in files.items():
        path = folder / name
        mapio.private(path, False, exact=True)
        require(mapio.digest(path) == pin, "different sample bytes")
    return "".join(f"{digest}  {name}\n" for name, digest in sorted(files.items()))


def verify(work, tag, version=None):
    """Require matching recipe, unbroken title evidence, mount, temperature and closure."""
    run = mapio.readback(work, "sample", tag, "shared" if version == "shared" else "marker", verify_images=True)
    lines = (run / "console").read_text(errors="replace").splitlines()
    require("read-only Data and Custom_Maps, cpu0 nice19 lp1" in lines, "missing mount")
    mapio.private(run / "overlay", False, exact=True)
    require((run / "overlay").read_text() == inspect(directory(work, version), version), "incorrect input receipt")
    print("peak mC", max(mapio.temperatures(lines)))


def main():
    """Stage once, or check the same input bytes after a guarded reopen."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sample", type=Path, help="absolute private work/game copy")
    parser.add_argument("--verify", metavar="TAG")
    parser.add_argument("--variant", choices=VARIANTS)
    args = parser.parse_args()
    os.umask(0o077)
    files = marker(args.sample, args.variant)
    work = mapio.ROOT / "work"
    mapio.private(work, exact=True)
    folder = directory(work, args.variant)
    if args.verify is None:
        folder.mkdir(mode=0o700)
        for name, data in files.items():
            with (folder / name).open("xb") as out:
                out.write(data)
    inspect(folder, args.variant)
    if args.verify is not None:
        verify(work, args.verify, args.variant)
    for name, data in files.items():
        print(name, identity(data))


if __name__ == "__main__":
    main()
