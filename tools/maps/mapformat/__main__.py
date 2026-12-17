"""Print private map diagnostics as JSON lines. Never open the editor."""

import argparse
import json
import os
import tempfile
from pathlib import Path

import numpy as np

from tools.maps import mapio
from tools.twwf.validation import require

from . import BINARY, OBJECTS, SUFFIXES, files, identity
from .calibration import compare, compare_records
from .ch import trace
from .cpd import Passability, inspect_cpd
from .gpd import Navigation, inspect_gpd
from .integrity import ranges, residuals
from .mesh_diff import compare_gpd
from .probe import survey
from .sob import AXES, Objects
from .zones import zones


def inventory(path, layout):
    """Fingerprint one map layer and optionally report header hypotheses."""
    data = path.read_bytes()
    return {
        "file": str(path),
        **identity(data),
        "xml": data.startswith((b"<?xml", b"<ChunkFile", b"\xef\xbb\xbf<")),
        "prefix": data[:48].hex(),
        **(survey(path, data) if layout else {}),
    }


def difference(before, after):
    """Report mismatched byte positions without realigning insertions."""
    size = min(len(before), len(after))
    delta = np.flatnonzero(np.frombuffer(before, "u1", size) != np.frombuffer(after, "u1", size))
    return dict(
        before=identity(before),
        after=identity(after),
        changed_offsets=int(delta.size) + abs(len(before) - len(after)),
        first=int(delta[0]) if delta.size else (size if len(before) != len(after) else None),
    )


def emit(name, data, output=None):
    """Create and verify a new private output without replacing any file."""
    require(name and name == Path(name).name and name not in (".", ".."), "expected basename")
    if output is None:
        folder = Path(tempfile.mkdtemp(dir=mapio.DROPS, prefix="mapformat-"))
    else:
        folder, name = output.parent, output.name
        require(
            folder.is_relative_to(mapio.DROPS) and folder != mapio.DROPS and name not in ("", ".."),
            "private scratch only",
        )
    mapio.private(folder, exact=True)
    with (
        mapio.directory(folder) as fd,
        os.fdopen(os.open(name, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600, dir_fd=fd), "wb") as out,
    ):
        out.write(data)
    dest = folder / name
    mapio.verify_file(dest, len(data), identity(data)["sha256"], exact=True)
    return str(dest)


def inspect(path):
    """Verify SOB reconstruction and describe its bit plane."""
    data = path.read_bytes()
    layer = Objects(path, data)
    require(layer.serialize() == data, "stock byte mismatch")
    return dict(
        file=str(path),
        **identity(data),
        roundtrip=True,
        objects=len(layer.doc["objects"]),
        slots=layer.slots,
        shape=layer.cells.shape,
        combined=int(np.bitwise_or.reduce(layer.cells.ravel())),
    )


def run(args):
    """Yield one JSON-compatible record per action or layer."""
    comparisons = {"cpd-diff": compare_records, "mesh-diff": compare_gpd}
    if args.verb in comparisons:
        yield comparisons[args.verb](args.before, args.after)
        return
    if args.verb == "zones":
        yield zones(args.sob, args.cpd)
        return
    if args.verb in ("ranges", "residuals"):
        for path in files(args.paths, BINARY):
            yield ranges(path) if args.verb == "ranges" else residuals(path)
    elif args.verb == "calibrate":
        require(args.patch.suffix.lower() == ".cpd", "expected .cpd file")
        yield compare(args.patch)
    elif args.verb == "diff":
        yield difference(args.before.read_bytes(), args.after.read_bytes())
    elif args.verb == "unflag":
        require(args.source.suffix.lower() == ".gpd", "expected .gpd file")
        data = args.source.read_bytes()
        changed = Navigation(data).clear(args.mesh, tuple(args.tile), args.index)
        yield dict(**difference(data, changed), output=emit(args.source.name, changed, args.output))
    elif args.verb in ("paint", "reserve"):
        require(args.source.suffix.lower() == ".cpd", "expected .cpd file")
        data = args.source.read_bytes()
        plane = Passability(data)
        change = plane.reserve if args.verb == "reserve" else plane.paint
        changed = change(*args.bounds)
        yield dict(**difference(data, changed), output=emit(args.source.name, changed, args.output))
    elif args.verb in ("move", "clear"):
        require(args.source.suffix.lower() in OBJECTS, "expected .sob file")
        data = args.source.read_bytes()
        layer = Objects(args.source, data)
        if args.verb == "move":
            changed = layer.move(args.key, args.axis, args.value)
        else:
            changed = layer.clear(args.name, args.column, args.row)
        yield dict(**difference(data, changed), output=emit(args.source.name, changed, args.output))
    else:
        yield from scan_files(args)


def scan_files(args):
    """Apply the selected probe or canonical reader to matching layers."""
    suffixes = {"gpd": {".gpd"}, "inventory": SUFFIXES, "trace": BINARY, "sob": OBJECTS, "cpd": {".cpd"}}
    for path in files(args.paths, suffixes[args.verb]):
        if args.verb == "inventory":
            yield inventory(path, args.layout)
        elif args.verb == "gpd":
            yield inspect_gpd(path)
        elif args.verb == "trace":
            yield trace(path)
        else:
            yield inspect_cpd(path) if args.verb == "cpd" else inspect(path)


def main():
    """Dispatch offline map commands."""
    parser = argparse.ArgumentParser(description=__doc__)
    verbs = parser.add_subparsers(required=True, dest="verb")
    verbs.add_parser("calibrate").add_argument("patch", type=Path)
    verbs.add_parser("residuals").add_argument("paths", type=Path, nargs="+")
    verbs.add_parser("ranges").add_argument("paths", type=Path, nargs="+")
    scan = verbs.add_parser("inventory")
    scan.add_argument("paths", type=Path, nargs="*")
    scan.add_argument("--layout", action="store_true")
    verbs.add_parser("gpd").add_argument("paths", type=Path, nargs="*")
    zone = verbs.add_parser("zones")
    zone.add_argument("sob", type=Path)
    zone.add_argument("cpd", type=Path)
    verbs.add_parser("sob").add_argument("paths", type=Path, nargs="*")
    verbs.add_parser("trace").add_argument("paths", type=Path, nargs="*")
    for name in ("diff", "mesh-diff", "cpd-diff"):
        diff = verbs.add_parser(name)
        diff.add_argument("before", type=Path)
        diff.add_argument("after", type=Path)
    move = verbs.add_parser("move")
    move.add_argument("source", type=Path)
    move.add_argument("key", type=int)
    move.add_argument("axis", choices=AXES)
    move.add_argument("value", type=float)
    clear = verbs.add_parser("clear")
    clear.add_argument("source", type=Path)
    clear.add_argument("name")
    clear.add_argument("column", type=int)
    clear.add_argument("row", type=int)
    verbs.add_parser("cpd").add_argument("paths", type=Path, nargs="*")
    paint = verbs.add_parser("paint")
    reserve = verbs.add_parser("reserve")
    for command in (paint, reserve):
        command.add_argument("source", type=Path)
        command.add_argument("bounds", type=int, nargs=4, metavar="BOUND", help="X0 Y0 X1 Y1")
    unflag = verbs.add_parser("unflag")
    unflag.add_argument("source", type=Path)
    unflag.add_argument("mesh", type=int)
    unflag.add_argument("tile", type=int, nargs=3, metavar="COORD", help="tile X Y layer")
    unflag.add_argument("index", type=int)
    for action in (move, clear, paint, reserve, unflag):
        action.add_argument("--output", type=Path)
    for result in run(parser.parse_args()):
        print(json.dumps(result))


if __name__ == "__main__":
    main()
