"""Join a projected elevation survey to two fixed game-height rows, not to the layout."""

from io import BytesIO
from math import cos, radians, sin

import numpy as np
from PIL import Image

from tools.twwf.validation import number, require

from . import contours
from .ted import BASE, STEP, Terrain

ENVELOPE = 38


def _sample(raw, spec, shape):
    with Image.open(BytesIO(raw), formats=["TIFF"]) as image:
        require(image.mode == "F" and image.n_frames == 1, "expected single elevation plane")
        dem = np.array(image, dtype=np.float64)
    require(np.isfinite(dem).all() and np.min(dem) > 0, "incomplete dry survey")
    rows, cols = shape
    west, south, east, north = [number(n) for n in spec["extent"]]
    e, n = [number(v) for v in spec["centre"]]
    require(west < e < east and south < n < north, "missing survey centre")
    scale = number(spec["metres"], 0.01)
    theta = radians(number(spec["bearing"], 0, 360))
    x = (np.arange(cols) - cols // 2) * scale
    y = (np.arange(rows)[:, None] - rows // 2) * scale
    u = (e - west + x * cos(theta) + y * sin(theta)) * (dem.shape[1] - 1) / (east - west)
    v = (north - n + x * sin(theta) - y * cos(theta)) * (dem.shape[0] - 1) / (north - south)
    i, j = u.astype(int), v.astype(int)
    require(u.min() >= 0 and v.min() >= 0 and i.max() + 1 < dem.shape[1] and j.max() + 1 < dem.shape[0], "short survey")
    a, b = u - i, v - j
    values = (1 - b) * ((1 - a) * dem[j, i] + a * dem[j, i + 1]) + b * ((1 - a) * dem[j + 1, i] + a * dem[j + 1, i + 1])
    return (values - number(spec["datum"])) * number(spec["units"], 0.01) + number(spec["floor"])


def _offset(edge, depth):
    # Discrete Laplace equation with reflected sides. Along each horizontal
    # frequency the north/south recurrence has roots exp(+/-k). Use negative
    # exponents only; the mean (k=0) interpolates linearly.
    width = len(edge)
    spectrum = np.fft.rfft(np.concatenate([edge, edge[::-1]]))
    k = np.arccosh(2 - np.cos(np.pi * np.arange(1, width + 1) / width))
    y = np.arange(1, depth)[:, None]
    factor = np.empty((len(y), width + 1))
    factor[:, :1] = 1 - y / depth
    factor[:, 1:] = np.exp(-k * y) * np.expm1(-2 * k * (depth - y)) / np.expm1(-2 * k * depth)
    return np.fft.irfft(spectrum * factor, axis=1)[:, :width]


def join(terrain, profile, raw, start, stop):
    """Replace only the open belt between the last captured row and the authored north."""
    require(0 <= start < stop - 1 < terrain.shape[0] - 1, "invalid transition")
    source = _sample(raw, profile, terrain.shape)
    base = terrain.heights[BASE].copy()
    delta = base[[start, stop]] * STEP - source[[start, stop]]
    belt = slice(start + 1, stop)
    values = source[belt] + _offset(delta[0], stop - start) + _offset(delta[1], stop - start)[::-1]
    require(
        values.min() >= np.iinfo(base.dtype).min * STEP and values.max() <= np.iinfo(base.dtype).max * STEP,
        "invalid transition height",
    )
    base[belt] = np.trunc(values / STEP).astype(base.dtype)
    # This stock field has dry trenches below world zero. Adding an integer
    # commutes with every max and rounded stencil mean in the envelope.
    bias = max(0, 1 - int(base.min()))
    require(int(base.max()) + bias <= np.iinfo(base.dtype).max, "envelope range")
    canopy = contours.envelope((base.astype(np.int32) + bias).astype(base.dtype)).astype(np.int32) - bias
    grids = {}
    for plane, old in terrain.heights.items():
        z = old.copy()
        z[belt] = (canopy if plane == ENVELOPE else base)[belt]
        grids[plane] = z * STEP
    return Terrain(terrain.with_elevation_grids(grids))
