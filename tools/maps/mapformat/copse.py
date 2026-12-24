"""Read one staff-map sheet, choose the woods once, then cut the three advances."""

import argparse
import json
import re
from importlib import import_module
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace

import numpy as np

from tools.maps import mapio
from tools.twwf.validation import require, unique

from . import field_recipe

# Four metres per sample. The renderer will reserve approaches, copy the
# inherited strip and enforce its stricter 11.5% blocking and 23.2 ha caps.
DEPTHS = 3
MID = 125
SHIFT = 560
HEIGHT, WIDTHS = 838, (683, 745)
RIM, FRINGE, METRES = 31, 5, 4
STAND = 14000


def window(patch, offset, height=HEIGHT - 2 * RIM):
    """Playable rows are centred inside each 838-row terrain raster."""
    i = offset + (HEIGHT - height) // 2
    return patch[i : i + height, RIM:-RIM]


def _thin(patch, candidates, score, limit):
    # Resolve an exact tie by raster position. A threshold alone could keep
    # the entire stand for a flat, uniformly coloured grove.
    indexes = np.flatnonzero(candidates)
    if indexes.size > limit:
        remove = indexes[np.argsort(score.flat[indexes], kind="stable")[:-limit]]
        patch.flat[remove] = False


def select(raw, nd):
    """Score one corridor and thin it in place by depth, midfield and stand."""
    rows, cols = raw.shape
    require(rows == HEIGHT + (DEPTHS - 1) * SHIFT and cols in WIDTHS, "staff map extent")
    # The non-playable collar cannot connect stands or spend their area
    # allowance. Internal overlaps are playable on the neighbouring depth.
    raw = np.asarray(raw, dtype=bool).copy()
    raw[:RIM] = raw[-RIM:] = False
    raw[:, :RIM] = raw[:, -RIM:] = False
    flank = np.abs(np.linspace(-1, 1, cols))
    # Mid-sized, irregular clearings in continuous forest. The same survey
    # pixels always score identically, regardless of the direction of play.
    noise = nd.gaussian_filter(np.random.default_rng(1916).normal(size=raw.shape), 17)
    score = nd.gaussian_filter(raw.astype(float), 10) + 0.55 * flank + 22 * noise
    keep = raw.copy()
    for i in range(DEPTHS):
        for extent, cap in ((HEIGHT - 2 * RIM, 0.115), (2 * MID, 0.22)):
            view = window(keep, i * SHIFT, extent)
            limit = int(view.size * cap)
            _thin(view, view, window(score, i * SHIFT, extent), limit)
    # Leave oversized stands as open canopy at their weaker edges. Label in
    # corridor space: a stand straddling two maps gets only one allowance.
    labels, _ = nd.label(keep)
    for index, area in enumerate(nd.find_objects(labels), 1):
        stand = labels[area] == index
        _thin(keep[area], stand, score[area], STAND)
    edge = raw & ~keep & (nd.distance_transform_edt(~keep) <= FRINGE) if keep.any() else keep.copy()
    return keep, edge


def corridor(records):
    """Reject drift in origin, direction, depth or pitch before any sampling."""
    require(len(records) == DEPTHS, "incomplete corridor")
    region = records[0]["region"]
    key = region["slug"]
    require(re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", key), "unsafe survey slug")
    first = records[0]["calibration_and_footprint"]
    center = first["playable_footprint"]["corridor_y_center"]
    width = first["raster_shape_rows_cols"][1]
    require(width in WIDTHS, "wrong width")
    for depth, record in enumerate(records):
        grid = record["calibration_and_footprint"]
        y = grid["playable_footprint"]["corridor_y_center"]
        require(
            record["map_id"] == f"{key}-d{depth + 1}"
            and record["region"]["depth"] == depth + 1
            and all(record["region"][k] == region[k] for k in ("region_id", "slug", "stock_map_family")),
            "wrong chain",
        )
        require(grid["crs"] == "EPSG:2154" and grid["metres_per_cell"] == METRES, "wrong survey units")
        require(
            tuple(grid["raster_shape_rows_cols"]) == (HEIGHT, width)
            and tuple(grid["playable_shape_rows_cols"]) == (HEIGHT - 2 * RIM, width - 2 * RIM),
            "wrong grid",
        )
        require(grid["shift_rows"] == SHIFT and y == center + depth * SHIFT * 40, "depth drift")
        for field in ("origin_en", "bearing_deg_clockwise_from_north"):
            require(grid[field] == first[field], "projection drift")
    return SimpleNamespace(
        region_slug=key,
        region_id=region["region_id"],
        center_en=None,
        origin_en=first["origin_en"],
        plus_y_bearing_deg=first["bearing_deg_clockwise_from_north"],
        corridor_y_center=center + SHIFT * 40,
        raster_rows=HEIGHT + (DEPTHS - 1) * SHIFT,
        raster_cols=width,
    )


def period(spec, work, geodata):
    """Use the survey classifier and the same projection as the terrain maker."""
    cfg = {}
    field_recipe.valley(cfg, spec, work, geodata)
    folder = Path(cfg["survey_root"]) / (spec.region_slug + "_stock_chain")
    sheet = json.loads((folder / "manifest.json").read_bytes())["hist_map"]
    layout = import_module("layout_io")
    survey = import_module("survey_lib")
    with survey.Image.open(folder / field_recipe.SHEETS["hist_map"]) as image:
        rgb = np.asarray(image.convert("RGB"))
    samples, valid = layout._sample_raster_en(rgb, sheet["en_bbox"], *layout.compute_en_grids(spec))
    require(valid.all(), "partial staff sheet")
    return survey.extract_etatmajor_wood_mask(samples), sheet["sha256"]


def main():
    """Publish only the private, per-depth forest inputs and a coverage report."""
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("geodata", type=Path)
    cli.add_argument("output", type=Path)
    cli.add_argument("surveys", nargs=DEPTHS, type=Path)
    args = cli.parse_args()
    mapio.private(args.output.parent, exact=True)
    require(args.output.name not in ("", ".", ".."), "invalid output")
    records = [json.loads(path.read_bytes(), object_pairs_hook=unique) for path in args.surveys]
    spec = corridor(records)
    with TemporaryDirectory(dir=args.output.parent) as work:
        raw, source = period(spec, Path(work), args.geodata)
    raw = np.asarray(raw, dtype=bool)
    keep, edge = select(raw, import_module("scipy.ndimage"))
    args.output.mkdir(mode=0o700)
    for i, record in enumerate(records):
        offset = i * SHIFT
        section = slice(offset, offset + HEIGHT)
        name = record["map_id"]
        np.savez_compressed(
            args.output / (name + ".npz"),
            blocking_wood=keep[section],
            brush_ctx=np.zeros(keep[section].shape, dtype=np.uint8),
            open_trees=edge[section],
            source=source,
        )
        print(
            name, "percent real / kept / open", *(round(100 * window(a, offset).mean(), 2) for a in (raw, keep, edge))
        )


if __name__ == "__main__":
    main()
