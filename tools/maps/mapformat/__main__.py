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
from .border import border
from .calibration import compare, compare_records, scratch
from .ch import trace
from .contours import contours
from .cpd import Passability, inspect_cpd
from .elevation import candidate, elevation
from .gpd import Navigation, inspect_gpd
from .integrity import ranges, residuals
from .mesh_diff import compare_gpd
from .occupancy import occupancy
from .probe import survey
from .quartet import MODES, audit
from .sob import AXES, Objects
from .sob_pack import pack_sob
from .ted import Terrain, probe_ted
from .ted_diff import compare_ted
from .transfer import transfer
from .waist import waist
from .zones import registration, zones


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
    root = scratch()
    if output is None:
        folder = Path(tempfile.mkdtemp(dir=root, prefix="mapformat-"))
    else:
        folder, name = output.parent, output.name
        require(
            folder.is_relative_to(root) and folder != root and name not in ("", ".."),
            "private scratch only",
        )
    mapio.private(folder, exact=True)
    require(folder.stat().st_dev == root.stat().st_dev, "foreign output volume")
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
    comparisons = {"terrain-diff": compare_ted, "cpd-diff": compare_records, "mesh-diff": compare_gpd}
    if args.verb in comparisons:
        yield comparisons[args.verb](args.before, args.after)
        return
    if hasattr(args, "sob") or hasattr(args, "slices"):
        yield _ground(args)
        return
    if args.verb == "contours":
        yield contours(args.training, args.holdout, args.copies)
        return
    if args.verb == "quartet":
        yield audit(args.sample, args.mode)
        return
    if args.verb == "border":
        yield border(args.cpd, args.gpd, args.visit)
        return
    if args.verb == "occupancy":
        yield occupancy(args.cpd, args.gpd, args.before, args.reference)
        return
    if args.verb in ("ranges", "residuals"):
        for path in files(args.paths, BINARY):
            yield ranges(path) if args.verb == "ranges" else residuals(path)
    elif args.verb == "calibrate":
        require(args.patch.suffix.lower() == ".cpd", "expected .cpd file")
        yield compare(args.patch)
    elif args.verb == "diff":
        yield difference(args.before.read_bytes(), args.after.read_bytes())
    elif hasattr(args, "source"):
        require(args.source.suffix.lower() == args.ext, f"expected {args.ext} file")
        data = args.source.read_bytes()
        changed = _edit(args, data)
        yield dict(**difference(data, changed), output=emit(args.source.name, changed, args.output))
    else:
        yield from scan_files(args)


def _ground(args):
    if args.verb == "transfer":
        return transfer(args.slices)
    if args.verb == "elevation":
        if args.candidate:
            return {name: identity(raw) for name, raw in candidate(args.slices, args.checkpoint).items()}
        return elevation(args.slices, args.checkpoint)
    if args.verb == "registration":
        return registration(args.sob, args.cpd, args.ted)
    if args.verb == "zones":
        return zones(args.sob, args.cpd)
    report, changed = waist(args.sob, args.cpd, args.south, args.north, args.cut)
    if changed is not None:
        report["output"] = emit(args.sob.name, changed)
    return report


def _terrain_edit(args, terrain):
    if args.verb == "texture":
        return terrain.texture(args.x, args.y, args.index)
    if args.verb == "tint":
        return terrain.tint(args.x, args.y, *args.rgb)
    return terrain.bump(args.plane, args.x, args.y)


def _edit(args, data):
    if args.ext == ".ted":
        return _terrain_edit(args, Terrain(data))
    elif args.verb == "unflag":
        return Navigation(data).clear(args.mesh, tuple(args.tile), args.index)
    elif args.verb in ("paint", "reserve"):
        plane = Passability(data)
        change = plane.reserve if args.verb == "reserve" else plane.paint
        return change(*args.bounds)
    elif args.verb == "pack-sob":
        return pack_sob(data, compact_empty_grid=not args.keep_grid64, verify=True)
    else:
        layer = Objects(args.source, data)
        if args.verb == "move":
            return layer.move(args.key, args.axis, args.value)
        else:
            return layer.clear(args.name, args.column, args.row)


def scan_files(args):
    """Apply the selected probe or canonical reader to matching layers."""
    suffixes = {"gpd": {".gpd"}, "inventory": SUFFIXES, "trace": BINARY, "sob": OBJECTS, "cpd": {".cpd"}}
    suffixes["terrain"] = {".ted"}
    for path in files(args.paths, suffixes[args.verb]):
        if args.verb == "inventory":
            yield inventory(path, args.layout)
        elif args.verb == "terrain":
            yield probe_ted(path)
        elif args.verb == "gpd":
            yield inspect_gpd(path)
        elif args.verb == "trace":
            yield trace(path)
        else:
            yield inspect_cpd(path) if args.verb == "cpd" else inspect(path)


def _edits(verbs):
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
    bump = verbs.add_parser("bump")
    tint = verbs.add_parser("tint")
    texture = verbs.add_parser("texture")
    for action in (bump, tint, texture):
        action.add_argument("source", type=Path)
        if action is bump:
            action.add_argument("plane", type=int)
        action.add_argument("x", type=int)
        action.add_argument("y", type=int)
    tint.add_argument("rgb", type=int, nargs=3)
    texture.add_argument("index", type=int)
    pack_cmd = verbs.add_parser("pack-sob")
    pack_cmd.add_argument("source", type=Path)
    pack_cmd.add_argument("--keep-grid64", action="store_true")
    for ext, commands in (
        (".sob", (move, clear, pack_cmd)),
        (".cpd", (paint, reserve)),
        (".gpd", (unflag,)),
        (".ted", (bump, tint, texture)),
    ):
        for action in commands:
            action.set_defaults(ext=ext)
            action.add_argument("--output", type=Path)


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
    for name in ("terrain", "gpd", "sob", "cpd", "trace"):
        verbs.add_parser(name).add_argument("paths", type=Path, nargs="*")
    verbs.add_parser("transfer").add_argument("slices", type=Path)
    contour = verbs.add_parser("contours")
    contour.add_argument("training", nargs=2, metavar="TED_SHA")
    study = contour.add_mutually_exclusive_group()
    study.add_argument("--copies", metavar="FIELD")
    study.add_argument("--holdout", nargs=2, metavar=("TED", "SHA"))
    cross = verbs.add_parser("elevation")
    cross.add_argument("slices", type=Path)
    cross.add_argument("checkpoint", type=Path)
    cross.add_argument("--candidate", action="store_true")
    trial = verbs.add_parser("quartet")
    trial.add_argument("sample", type=Path)
    trial.add_argument("mode", choices=MODES)
    edge = verbs.add_parser("border")
    edge.add_argument("visit", choices=("VALE", "RIDGE"))
    edge.add_argument("cpd", type=Path)
    edge.add_argument("gpd", type=Path)
    occ = verbs.add_parser("occupancy")
    occ.add_argument("cpd", type=Path)
    occ.add_argument("gpd", type=Path)
    for option in ("--before", "--reference"):
        occ.add_argument(option, type=Path, nargs=2, metavar=("CPD", "GPD"))
    reg = verbs.add_parser("registration")
    for name in ("sob", "cpd", "ted"):
        reg.add_argument(name, type=Path)
    belt = verbs.add_parser("waist")
    for zone in (verbs.add_parser("zones"), belt):
        zone.add_argument("sob", type=Path)
        zone.add_argument("cpd", type=Path)
    belt.add_argument("south", type=int)
    belt.add_argument("north", type=int)
    belt.add_argument("--cut", type=Path, metavar="CTRL")
    for name in ("diff", "mesh-diff", "cpd-diff", "terrain-diff"):
        diff = verbs.add_parser(name)
        diff.add_argument("before", type=Path)
        diff.add_argument("after", type=Path)
    _edits(verbs)
    for result in run(parser.parse_args()):
        print(json.dumps(result))


if __name__ == "__main__":
    main()
