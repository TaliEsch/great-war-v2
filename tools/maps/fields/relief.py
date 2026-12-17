"""Validate a native height re-export and positions; never extract from a TED."""

import hashlib
from io import BytesIO

import numpy as np
from PIL import Image

from tools.maps.bourlon2.terrain import Z
from tools.maps.bourlon2.terrain import pixel as bourlon_pixel
from tools.maps.mapio import RASTER_COLS, RASTER_ROWS, require
from tools.maps.woodland.terrain import decode, encode, surface
from tools.maps.woodland.terrain import pixel as waist_pixel

from .deploy import BOURLON, WAIST

OBJECT_COUNT = 30
SAMPLE_COUNT = 272
HEIGHT_TOLERANCE = 6


def design(stem):
    # Same import range for both maps; W9's peak is the UI reading, W16's
    # is the decoded maximum. Never fit against the test export.
    if stem == WAIST:
        return decode(encode(surface())), 432, waist_pixel
    require(stem == BOURLON, "unknown terrain")
    ground = Z.astype(float) * 1110 / 255 - 570
    return ground, float(ground.max()), lambda x, y: bourlon_pixel((x, y))


def transfer(stem, data):
    with Image.open(BytesIO(data)) as image:
        require(
            image.size == (RASTER_COLS, RASTER_ROWS) and image.mode == "RGB" and image.format == "PNG", "height format"
        )
        pixels = np.asarray(image)
    require((pixels == pixels[:, :, :1]).all(), "not neutral height")
    z, peak, pixel = design(stem)
    actual = pixels[:, :, 0].astype(float)
    diff = np.abs(actual - z * 255 / peak)
    limit, mean = (1.0, 0.5) if stem == WAIST else (1.01, 1.0)
    require(diff.max() <= limit and diff.mean() <= mean, "height drift")
    return z, actual * peak / 255, pixel, (float(diff.mean()), float(diff.max()))


def check(stem, data, objects, samples):
    z, actual, pixel, delta = transfer(stem, data)
    if stem == WAIST:
        # Compare samples, not PNG container metadata, against the original
        # W9 dry reopen. Don't fit an independent tolerance to the final map.
        with Image.open(BytesIO(data)) as image:
            require(
                hashlib.sha256(image.tobytes()).hexdigest()
                == "d9ef0b51adf664ad312980049c298ddf3fc21eeb9edafdd8b9d26bebcf4b58a5",
                "not identical to W9 dry elevations",
            )

    def read(x, y):
        c, r = pixel(x, y)
        require(0 <= r < RASTER_ROWS and 0 <= c < RASTER_COLS, "outside raster")
        return z[r, c], actual[r, c]

    require(len(objects) == OBJECT_COUNT and len(samples) == SAMPLE_COUNT, "incomplete elevation survey")
    offsets = []
    for row in objects:
        x, y, h = row["xyz"]
        target, _ = read(x, y)
        require(abs(h - target) < HEIGHT_TOLERANCE, "object height " + row["name"])
        offsets.append(abs(h - target))
    pairs = np.array([read(*xy) for xy in samples])
    return dict(
        byte_errors=delta, object_max=float(max(offsets)), layout_max=float(np.abs(pairs[:, 0] - pairs[:, 1]).max())
    )
