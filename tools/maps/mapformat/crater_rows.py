"""Distinguish a clipped stock rear from a new straight band of shell holes."""

import argparse
import json
from importlib import import_module
from pathlib import Path

import numpy as np

from tools.twwf.validation import integer, require

from . import command_grade, finish, ted

STRIDE, LIMIT, HOLLOW = 16, 2.8, -3.0
# Round 4 crops before filtering. Reflect at the *new* field edge on both
# measurements. Gaussian support 4 sigma, local minima, density window.
SIGMA, MIN_RADIUS, BAND = 5, 2, 12
HALO = 4 * SIGMA + MIN_RADIUS + BAND


def _steps(heights, rim, nd):
    z = heights[rim:-rim, rim:-rim].astype(np.float64) * ted.STEP
    residual = z - nd.gaussian_filter(z, SIGMA)
    low = nd.minimum_filter(residual, size=2 * MIN_RADIUS + 1)
    holes = ((residual == low) & (residual < HOLLOW)).astype(np.float64)
    width = 2 * BAND + 1
    density = (nd.uniform_filter(holes, size=width) * width**2).mean(axis=1)
    return np.abs(density[STRIDE:] - density[:-STRIDE])


def _report(heights, stock, span, nd):
    rim, stop, shift = span
    require(heights.shape == stock.shape, "wrong stock shape")
    require(
        0 < rim < stop <= len(heights) - rim and 2 * rim < heights.shape[1] and 2 * rim + STRIDE < len(heights),
        "bad playable crop",
    )
    require(shift > 0 and stop + shift <= len(stock), "stock extent")
    # Pad the unseen end to keep both filters the same shape. No eligible
    # footprint touches padding, even where the parent has a shorter rim.
    aligned = np.zeros_like(stock)
    aligned[:stop] = stock[shift : shift + stop]
    steps = _steps(heights, rim, nd)
    prior = _steps(aligned, rim, nd)
    uncut = _steps(stock, rim, nd)
    inherited = []
    fresh_peak = 0.0
    for index, value in enumerate(steps):
        row = index + rim
        begin = max(rim, row - HALO)
        end = row + STRIDE + HALO + 1
        if end > stop or not np.array_equal(heights[begin:end], aligned[begin:end]):
            fresh_peak = max(fresh_peak, float(value))
        elif value > LIMIT:
            require(np.isclose(value, prior[index], rtol=0, atol=1e-10), "stock measurement mismatch")
            inherited.append(dict(row=row, stock_row=row + shift, peak=float(value), stock=float(prior[index])))
    return dict(
        raw_peak=float(steps.max()),
        uncut_stock_peak=float(uncut.max()),
        copied_over_limit=inherited,
        other_peak=fresh_peak,
        failed=fresh_peak > LIMIT,
    )


def check(stock, root, nd):
    """Compare a direct stock advance with its authenticated, equally cropped predecessor."""
    folder = root / "clean"
    meta = json.loads((folder / finish.META).read_bytes())
    spec = json.loads((root / "input" / (root.name + ".json")).read_bytes())
    require(all(meta[k] == spec[k] for k in ("map_id", "leaf", "depth")), "wrong field")
    require(root.name == spec["map_id"], "wrong field directory")
    integer(spec["depth"], 1, 1)
    integer(meta["depth"], 1, 1)
    require(isinstance(spec.get("previous_map"), str), "not a stock advance")
    name = meta["leaf"] + ".ted"
    data = finish.members(folder, meta["leaf"])[name]
    field = ted.Terrain(data)
    parent = stock / (spec["previous_map"] + "_1916.TED")
    files = command_grade._inventory(stock)
    require(parent.parent == stock and parent.name in files, "unknown parent")
    require(finish.join(spec, meta, field, parent) == data, "changed masks")
    span = finish.span(spec, meta, field.shape[0])
    old = ted.Terrain(files[parent.name])
    forward = meta["attack_direction"] == "north"
    current, original = (finish.seen(src.heights[ted.BASE], forward) for src in (field, old))
    return _report(current, original, span, nd)


def main():
    """Report the legacy peak and every above-limit copied window. Never edit a height."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stock", type=Path)
    parser.add_argument("field", type=Path)
    args = parser.parse_args()
    report = check(args.stock, args.field, import_module("scipy.ndimage"))
    print(json.dumps(report, allow_nan=False))
    require(not report["failed"], "new crater band")


if __name__ == "__main__":
    main()
