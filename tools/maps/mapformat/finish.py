"""Finish a generated field before editor review, never an editor save or a live file."""

import argparse
import json
import re
from hashlib import sha256
from pathlib import Path

import numpy as np

from tools.twwf.validation import integer, require

from . import cpd, scene, ted

# The template retains tag 821 on each plane even where the generator imported
# the predecessor's heights and ground. No other layer may need repairing.
MASK = 821
META = "generation_meta.json"
HASHES = "SHA256SUMS.txt"
RULES = "RULES-USED.txt"


def span(layout, meta, height):
    """Return rim, seam and axial shift for this exact predecessor."""
    require(
        layout.get("attack_direction", "north") == meta["attack_direction"] in ("north", "south"), "attack direction"
    )
    grid = layout.get("grid", {})
    playable = integer(grid.get("playable_rows", height - 2 * layout.get("rim_cells", 0)), 1, height - 2)
    rim = (height - playable) // 2
    shift = integer(layout.get("shift_rows", layout.get("shift", {}).get("rows")), 1, playable - 1)
    stop = height - rim - shift
    require(height == playable + 2 * rim and meta["seam_row"] == stop, "missing or wrong overlap")
    return rim, stop, shift


def seen(grid, forward):
    """View the raster from the captured end."""
    return grid if forward else grid[::-1]


def _limits(parent, meta, span):
    rim, stop, shift = span
    paint = integer(meta["border_frame_paint_lock_row"], rim + 1, stop)
    relief = integer(meta["wall_foot_safe_start"] if meta["wall_foot_safe_start"] is not None else stop, rim + 1, stop)
    # A stock wall may be eased only outside the last legal trench. Verify on
    # the old field, not on a freshly generated reserve or movement layer.
    start = min(paint, relief)
    if start < stop:
        require(parent.suffix == ".TED" and parent.name.startswith("FAR_"), "not a stock wall")
        shared = parent.stem.removesuffix("_1916") + "_SHARED.CPD"
        old = cpd.stock_grid((parent.parent / shared).read_bytes(), tuple(reversed(meta["shape"])))
        blocked = old[:, :, 1].T & (cpd.MOVEMENT | cpd.OUTSIDE | cpd.BRUSH | cpd.PIT)
        reserve = old[:, :, cpd.RESERVE_LANE].T
        cells = seen((blocked != 0) | (reserve != 0), meta["attack_direction"] == "north")
        require(
            cells.shape == tuple(meta["shape"])
            and cells.shape[1] > 2 * rim
            and cells[shift + start : shift + stop, rim:-rim].all(),
            "buildable border",
        )
    return {ted.COLOR: paint, ted.MATERIAL: paint, ted.HEIGHT: relief}


def _capture(field, prior, span, forward, limits):
    """Complete opaque masks and require every captured raster to agree at its actual end."""
    require(
        field.shape == prior.shape and field.palette == prior.palette, "different captured field geometry or palette"
    )
    rim, stop, shift = span
    edits = {}
    for key, layer in field.layers.items():
        end = limits.get(key[1], stop)
        source = seen(prior.layers[key], forward)[shift + rim : shift + end]
        if key[1] == MASK:
            edits[key] = layer.copy()
            seen(edits[key], forward)[rim:end] = source
        require(np.array_equal(seen(edits.get(key, layer), forward)[rim:end], source), f"captured layer changed {key}")
    return field.with_masks({plane: edits[plane, MASK] for plane in ted.PLANES})


def members(source, leaf):
    """Read the authenticated members of one untouched backend result or finished field."""
    expected = {leaf + ext for ext in (".ted", ".tga", "_minimap.png", "_SHARED.cpd", "_CTRL.sob", "_SHARED.sob")} | {
        RULES
    }
    files = {}
    for row in (source / HASHES).read_text().splitlines():
        digest, name = row.split("  ")
        require(name in expected and name not in files and not (source / name).is_symlink(), "unexpected source file")
        files[name] = (source / name).read_bytes()
        require(digest == sha256(files[name]).hexdigest(), f"changed input {name}")
    require(files.keys() == expected, "incomplete source")
    rules = Path(__file__).resolve().parents[3] / "docs/designs/map-layout.md"
    require(files[RULES].split()[0].decode() == sha256(rules.read_bytes()).hexdigest(), "stale map rules")
    return files


def join(layout, meta, field, parent):
    """Verify the overlap and return the field with the captured masks."""
    require(parent is not None and Path(meta["parent_ted_path"] or "") == parent.resolve(), "wrong predecessor")
    parent = parent.resolve()
    if parent.name.startswith("FAR_"):
        require(parent.name == layout["previous_map"] + "_1916.TED" and meta["depth"] == 1, "wrong stock parent")
    else:
        old = json.loads((parent.parent / META).read_bytes())
        require(
            old["map_id"] == layout["previous_map"]
            and old["depth"] + 1 == meta["depth"]
            and old["region_id"] == meta["region_id"]
            and parent.name == old["leaf"] + ".ted",
            "wrong parent layout",
        )
    prior = ted.Terrain(parent.read_bytes())
    geometry = span(layout, meta, field.shape[0])
    return _capture(field, prior, geometry, meta["attack_direction"] == "north", _limits(parent, meta, geometry))


def finish(source, layout_path, stock, destination, parent):
    """Check the layout, template and parent against the actual output before writing a new private set."""
    layout = json.loads(layout_path.read_bytes())
    raw = (source / META).read_bytes()
    meta = json.loads(raw)
    leaf = meta["leaf"]
    require(all(meta[k] == layout[k] for k in ("map_id", "depth", "leaf")), "layout mismatch")
    require(
        re.fullmatch(r"V2_[A-Za-z0-9_]+", leaf) and re.fullmatch(r"FAR_[A-Za-z0-9_]+", meta["style_parent"]),
        "field names",
    )
    files = members(source, leaf)
    style = ted.Terrain((stock / (meta["style_parent"] + ".TED")).read_bytes())
    name = leaf + ".ted"
    field = ted.Terrain(files[name])
    require(list(field.shape) == meta["shape"], "wrong shape")
    if integer(meta["depth"]):
        field = ted.Terrain(join(layout, meta, field, parent))
    else:
        require(parent is None and meta["parent_ted_path"] is None and meta["seam_row"] == 0, "unexpected predecessor")
    files[name] = scene.without_parent_decals(field, style)
    files[HASHES] = "".join(f"{sha256(v).hexdigest()}  {k}\n" for k, v in files.items()).encode()
    files[META] = raw
    destination.mkdir(mode=0o700)
    for key, value in files.items():
        with (destination / key).open("xb") as out:
            out.write(value)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    for param in ("source", "layout", "stock", "destination", "--parent"):
        cli.add_argument(param, type=Path)
    args = cli.parse_args()
    finish(args.source, args.layout, args.stock, args.destination, args.parent)
