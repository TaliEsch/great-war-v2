"""Verdun end of the Thionville axis. One continuous field; see terrain.md."""

import numpy as np

from tools.maps import mapio

# Preserve the editor import range: zero remains the waterline, not the lowest hill.
LOW, HIGH = -570, 540


def height():
    """Return the full north-up height input, never a scaled or cropped window."""
    rows, cols = mapio.RASTER_ROWS, mapio.RASTER_COLS
    world_width, depth = mapio.MODEL["world"]
    # Use the centre sample, not the midpoint between rows 418 and 419.
    south, east = np.ogrid[:rows, :cols]
    x = (east - cols // 2) * (world_width / cols)
    y = (rows // 2 - south) * (depth / rows)

    def fold(dx, dy, width, length):
        return np.exp(-((dx / width) ** 2 + (dy / length) ** 2))

    # Broken high ground to the west falls into a lower northern fan.
    z = 228 - 42 * np.tanh((x + 1300) / 4700) - 36 * np.tanh((y - 5700) / 3400)
    z += 114 * fold(x + 5640 + 0.40 * y, y - 480, 3900, 4650)
    z -= 75 * fold(x + 9040 - 0.24 * y, y - 2200, 1830, 4100)
    z -= 94 * fold(x + 2580 - 0.38 * y, y - 9860, 2950, 6540)
    z += 76 * fold(x - 6980 + 0.21 * y, y - 9440, 4480, 3550)

    # South-east re-entrant below the crown, curving past an eastern tongue.
    z -= 124 * fold(x + 920 + 0.71 * y, y + 2040, 2810, 4960)
    z += 90 * fold(x - 6780 + 0.54 * y, y + 440, 3340, 3720)
    z -= 102 * fold(x - 9820, y + 4240 - 0.18 * x, 5030, 2280)

    # A long southern back with two ways around its nose.
    z += 147 * fold(x + 440 + 0.42 * (y + 10240), y + 10240, 4960, 4210)
    z -= 96 * fold(x + 7180 + 0.22 * (y + 9520), y + 9520, 2800, 5350)
    z -= 62 * fold(x - 8800, y + 11640, 3440, 4890)

    mapio.require(z.shape == (mapio.RASTER_ROWS, mapio.RASTER_COLS), "Thionville frame")
    mapio.require(0 < z.min() <= z.max() < HIGH, "wet or clipped Thionville surface")
    return np.rint(np.interp(z, (LOW, HIGH), (0, 255))).astype(np.uint8)
