"""Analytic north-up relief and sample-height corridors, not native navigation."""

import json
from copy import deepcopy
from functools import cache

import numpy as np

from tools.maps import grid, mapio
from tools.maps.mapio import RASTER_COLS as COLS
from tools.maps.mapio import RASTER_ROWS as ROWS

from .cpd import CELL_SIZE

LOW, HIGH = -570, 540


def coordinates():
    """Return east/north world coordinates in raster order."""
    row, col = np.indices((ROWS, COLS))
    return (col - COLS // 2) * CELL_SIZE, (ROWS // 2 - row) * CELL_SIZE


def pixel(x, y):
    """Offset-first rounding (not interchangeable with grid.pixel at half steps)."""
    return COLS // 2 + round(x / CELL_SIZE), ROWS // 2 - round(y / CELL_SIZE)


def encode(z):
    """Quantize a bounded world-height surface without wrapping."""
    mapio.require(z.shape == (ROWS, COLS) and LOW <= z.min() <= z.max() <= HIGH, "height range")
    return np.rint(255 * (z - LOW) / (HIGH - LOW)).astype("uint8")


def bell(t):
    """Unit Gaussian bump in normalized coordinates."""
    return np.exp(-t * t)


def hills(x, y, features):
    """Signed Gaussian swells and hollows, optionally skewed in y."""
    for amplitude, cx, cy, width, depth, slope in features:
        a, b = bell((x - cx) / width), bell((y - cy - slope * x) / depth)
        # Preserve floating-point association: skewed swells historically applied the y factor first.
        yield amplitude * b * a if slope else amplitude * a * b


def fade(t):
    """Saturate a linear ramp with smooth endpoints."""
    u = np.clip(t, 0, 1)
    return u * u * (3 - 2 * u)


def cut(x, y, channel, edges):
    """Distance to a slanted centreline and smooth mask with a dry crossing."""
    slope, crossing = channel
    start, taper, span, ramp, width, lip = edges
    distance = abs(x - slope * (y - crossing))
    weight = fade((start - y) / taper) * fade((abs(y - crossing) - span) / ramp)
    return distance, weight * fade((width - distance) / lip)


class Design:
    """A fixed-frame relief recipe with ordered graph anchors."""

    STEP, LOW, HIGH = CELL_SIZE, LOW, HIGH
    encode = staticmethod(encode)

    def __init__(self, recipe):
        """Select the recipe's world-to-sample rounding convention."""
        self.recipe = recipe
        self.pixel = {"offset": pixel, "absolute": grid.pixel}[recipe["round"]]

    def relief(self):
        """Build the unquantized surface, cutting the bed last."""
        data = self.recipe
        x, y = coordinates()
        y += data.get("shift", 0)
        z = np.full(x.shape, data["level"], float)
        for rise, cx, cy, width, south, north, bend, phase, period in data.get("ridges", []):
            axis = cy + bend * np.cos((x - phase) / period)
            z += rise * np.exp(-(((x - cx) / width) ** 2) - ((y - axis) / np.where(y < axis, south, north)) ** 2)
        for delta in hills(x, y, data["hills"]):
            z += delta
        for rise, cy, slope, width in data.get("benches", []):
            z += rise * bell((y - cy - slope * x) / width)
        if "channel" in data:
            base, rise, flat, width = data["bed"]
            distance, mask = cut(x, y, data["channel"], data["inset"])
            z += (base + rise * fade((distance - flat) / width) - z) * mask
        return z

    def graph(self, raster):
        """Sample the encoded heights into a fresh v1 corridor graph."""
        mapio.require(raster.shape == (ROWS, COLS) and raster.dtype == np.uint8, "expected uint8 height raster")
        nodes = []
        for name, x, y, roles in self.recipe["anchors"]:
            col, row = self.pixel(x, y)
            mapio.require(0 <= col < COLS and 0 <= row < ROWS, "anchor outside raster")
            height = LOW + int(raster[row, col]) * (HIGH - LOW) / 255
            nodes.append(dict(id=name, x=x, y=y, height=round(height, 2), **roles))
        edges = [dict(a=a, b=b) for a, b in self.recipe["links"]]
        return dict(deepcopy(self.recipe["graph"]), nodes=nodes, edges=edges)


@cache
def design(name):
    """Read a named relief recipe once per process."""
    mapio.require(name.isalnum(), "field name")
    return Design(json.loads((mapio.ROOT / "maps" / name / "relief.json").read_text()))
