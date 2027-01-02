"""Finish a generated field before editor review, never an editor save or a live file."""

import argparse
import json
import math
import re
import struct
import zlib
from hashlib import sha256
from pathlib import Path

import numpy as np

from tools.twwf.validation import integer, require

from . import ch, cpd, scene, ted, ted_content

# The template retains tag 821 on each plane even where the generator imported
# the predecessor's heights and ground. No other layer may need repairing.
MASK = 821
LIQUID = 4
META = "generation_meta.json"
HASHES = "SHA256SUMS.txt"
RULES = "RULES-USED.txt"


# Packed single-stream scene: chunk 0 is the version and cell scales;
# chunk 2 contains lower and upper Vector3 values (microtags 145 and 146).
BOUNDS = struct.Struct("<BB3fBB3f")
SOB_MODE = 0xFFFFFF01


def stock_end(data):
    """Read the actual upper Y of the shared stock scene, not its generic template."""
    header, stored, raw = ch.first_part(data)
    tag, flags, crc, offset, size, *extra = header
    require((tag, flags, offset) == (ch.MAGIC, SOB_MODE, 8) and not any(extra), "unsupported stock scene")
    require(size + ch.HEADER.size == len(data) and crc == zlib.crc32(data[12:28], zlib.crc32(stored)), "scene CRC")
    require(len(raw) >= ch.PAIR.size, "short scene header")
    key, first = ch.PAIR.unpack_from(raw)
    at = ch.PAIR.size + first
    require(key == 0 and at + ch.PAIR.size + BOUNDS.size <= len(raw), "scene header")
    require(ch.PAIR.unpack_from(raw, at) == (2, BOUNDS.size), "unknown stock bounds")
    a, n, x, y, z, b, m, east, north, height = BOUNDS.unpack_from(raw, at + ch.PAIR.size)
    require((a, n, b, m, z, height) == (145, 12, 146, 12, 0, 0), "invalid stock vectors")
    require(math.isfinite(east) and x == -east < 0 and y == -north < 0 and north.is_integer(), "invalid play rectangle")
    return int(north)


def copied(layout, height, shift, rim):
    """A deeper stock rear may include cells touched only by the end of the playable area."""
    regular = height - rim - shift
    settings = layout.get("shift", {})
    require("stock_bank_rows" not in settings or "stock_frame_rows" in settings, "bank without frame")
    if "previous_playable_max_y" not in settings:
        require("stock_frame_rows" not in settings, "unbounded stock frame")
        return regular
    require(layout["previous_map"].startswith("FAR_") and integer(layout["depth"], 1, 1), "not a stock edge")
    maximum = integer(settings["previous_playable_max_y"], 1, height * cpd.CELL_SIZE // 2)
    sign = 1 if layout.get("attack_direction", "north") == "north" else -1
    # Stock CPDs include row j iff |j - height // 2| <= maximum // CELL_SIZE.
    # Never round a fractional stock edge up into an OUTSIDE rim row.
    end = min(height, height // 2 + maximum // cpd.CELL_SIZE + (1 if sign == 1 or height % 2 else 0))
    stop = max(regular, end - shift)
    if "stock_frame_rows" in settings:
        trim = integer(settings["stock_frame_rows"], 1, rim)
        require(end == height - rim and maximum == (height - 2 * rim) * cpd.CELL_SIZE // 2, "inexact frame edge")
        if "stock_bank_rows" in settings:
            trim += integer(settings["stock_bank_rows"], 1, rim)
        stop -= trim
        require(
            stop > rim
            and settings.get("overlap_playable_rows") == stop - rim
            and settings.get("overlap_units") == (stop - rim) * cpd.CELL_SIZE,
            "wrong retained stock strip",
        )
    require(
        settings["copy_rows"] == stop and settings["captured_seam_y"] == sign * (stop - height / 2) * cpd.CELL_SIZE,
        "wrong stock edge",
    )
    return stop


def span(layout, meta, height):
    """Return rim, seam and axial shift for this exact predecessor."""
    require(
        layout.get("attack_direction", "north") == meta["attack_direction"] in ("north", "south"), "attack direction"
    )
    grid = layout.get("grid", {})
    playable = integer(grid.get("playable_rows", height - 2 * layout.get("rim_cells", 0)), 1, height - 2)
    rim = (height - playable) // 2
    shift = integer(layout.get("shift_rows", layout.get("shift", {}).get("rows")), 1, playable - 1)
    stop = copied(layout, height, shift, rim)
    require(height == playable + 2 * rim and meta["seam_row"] == stop, "missing or wrong overlap")
    return rim, stop, shift


def seen(grid, forward):
    """View the raster from the captured end."""
    return grid if forward else grid[::-1]


def shared(family, layout):
    """Match the campaign variant rather than another battlefield with the same TED."""
    region = layout.get("region")
    variant = (
        region.get("stock_variant", "") if isinstance(region, dict) and region.get("stock_map_family") == family else ""
    )
    require(re.fullmatch(r"(?:V[1-9][0-9]*)?", variant), "unknown shared variant")
    return "_".join(part for part in (family, variant, "SHARED") if part)


def _frame(heights, black, water, rim, widths):
    """A stock wall continues the exterior. Keep the bank beyond its paint dry."""
    trim, bank = widths
    edge = slice(rim, -rim)
    require(np.array_equal(heights[rim, edge], heights[rim - 1, edge]), "not an extruded edge")
    end = rim + trim
    require(np.array_equal(water[rim], water[rim - 1]) and not water[rim + 1 : end + bank + 1].any(), "interior liquid")
    band = black[rim:end, edge]
    require(band[-1].any() and not black[end : end + bank + 1, edge].any(), "wrong frame width")
    reached = np.zeros_like(band)
    reached[0] = band[0] & black[rim - 1, edge]
    while True:
        vicinity = np.lib.stride_tricks.sliding_window_view(np.pad(reached, 1), (3, 3))
        grown = band & vicinity.any(axis=(2, 3))
        if np.array_equal(reached, grown):
            break
        reached = grown
    require(np.array_equal(reached, band), "detached stock paint")


def _stock_frame(parent, layout, prior, geometry, forward):
    rim, stop, shift = geometry
    trim = layout["shift"]["stock_frame_rows"]
    bank = layout["shift"].get("stock_bank_rows", 0)
    require(parent.name.startswith("FAR_") and shift + stop + trim + bank + rim == prior.shape[0], "not a stock frame")
    family = shared(layout["previous_map"], layout)
    for path in {parent.with_suffix(".CPD"), parent.with_name(family + ".CPD")}:
        old = cpd.stock_grid(path.read_bytes(), prior.shape[::-1]).swapaxes(0, 1)
        rows = seen(old, not forward)[:, rim:-rim]
        require((rows[rim - 1, :, 1] & cpd.OUTSIDE).all(), "missing outside edge")
        require(
            (rows[rim : rim + trim + max(1, bank), :, cpd.RESERVE_LANE] == cpd.RESERVE).all(), "exposed stock frame"
        )
    # Material microtag 10 holds three float32 colour components: 12 zero bytes mark the black frame.
    zero = [
        ted_content.fields(block).get(10) == bytes(12)
        for tags, _, block in ted_content.leaves(prior.groups)
        if tags == ted_content.MATERIAL
    ]
    _frame(
        seen(prior.heights[ted.BASE], not forward),
        seen(np.array(zero)[prior.material], not forward),
        seen(prior.layers[37, ted.SURFACE] == LIQUID, not forward),
        rim,
        (trim, bank),
    )


def _limits(parent, meta, span, layout=None):
    rim, stop, shift = span
    paint = integer(meta["border_frame_paint_lock_row"], rim + 1, stop)
    relief = integer(meta["wall_foot_safe_start"] if meta["wall_foot_safe_start"] is not None else stop, rim + 1, stop)
    # A stock wall may be eased only outside the last legal trench. Verify on
    # the old field, not on a freshly generated reserve or movement layer.
    start = min(paint, relief)
    if start < stop:
        require(parent.suffix == ".TED" and parent.name.startswith("FAR_"), "not a stock wall")
        leaf = shared(parent.stem.removesuffix("_1916"), layout or {}) + ".CPD"
        old = cpd.stock_grid((parent.parent / leaf).read_bytes(), tuple(reversed(meta["shape"])))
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
        require(
            parent.name == layout["previous_map"] + "_1916.TED" and integer(meta["depth"], 1, 1), "wrong stock parent"
        )
        end = layout.get("shift", {}).get("previous_playable_max_y")
        if end is not None:
            scene_file = parent.parent / (shared(layout["previous_map"], layout) + ".SOB")
            require(end == stock_end(scene_file.read_bytes()), "stock rear mismatch")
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
    forward = meta["attack_direction"] == "north"
    limits = _limits(parent, meta, geometry, layout)
    if "stock_frame_rows" in layout.get("shift", {}):
        _stock_frame(parent, layout, prior, geometry, forward)
        require(set(limits.values()) == {geometry[1]}, "retained frame changed")
    return _capture(field, prior, geometry, forward, limits)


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
