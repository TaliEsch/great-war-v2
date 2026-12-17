"""Compare actual square minimap terrain with a tall overhead editor reopen.

This measures correspondence, not native minimap unit positioning. World-up
is north and X positive right. Compare in the full skirt frame, *not* by
stretching a crop of the bright part to fit the texture.
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

from tools.maps.screen import project

MESH_X = 6400
MESH_Y = 5500


def chroma(image):
    # Use low-frequency paint boundaries. Normalize blue vs red to reduce
    # sensitivity to summer lighting, speculars, shadows and hill shade.
    rgb = np.asarray(image.convert("RGB").filter(ImageFilter.GaussianBlur(3)), dtype=float)
    red, _, blue = rgb.transpose(2, 0, 1)
    return (blue - red) / (blue + red + 1)


def light(image):
    # Compare light/dark shapes as well: the sepia overhead can lose nearly
    # all the colour signal on land. Keep the two results separate.
    return np.array(image.convert("L").filter(ImageFilter.GaussianBlur(3)), float)


def compare(preview, grid, signal=light):
    if grid.size != (1600, 1600) or preview.size != (1024, 1024):
        raise ValueError("expected square texture and tall editor view")
    # Common playable interior only, with the large UI stamps and shadowed
    # outer bands excluded. Do not search for a best scale or translation.
    x, y = np.meshgrid(np.arange(-10800, 10801, 100), np.arange(-13800, 13801, 100))
    off_mesh = (np.abs(x) > MESH_X) | (np.abs(y) > MESH_Y)
    x, y = x[off_mesh], y[off_mesh]

    def sample(channel, x, y):
        return channel[np.rint(y).astype(int), np.rint(x).astype(int)]

    observed = sample(signal(grid), *project(x, y))
    channel = signal(preview)

    def score(w, h):
        predicted = sample(channel, 511.5 + 512 * x / w, 511.5 - 512 * y / h)
        if not observed.std() or not predicted.std():
            raise ValueError("no visible comparison signal")
        return round(float(np.corrcoef(observed.ravel(), predicted.ravel())[0, 1]), 4)

    return {
        k: score(w, h)
        for k, w, h in [
            ("full", 13660, 16760),
            ("mirrored", -13660, 16760),
            ("inverted", 13660, -16760),
            ("cropped", 12440, 15540),
        ]
    }


if __name__ == "__main__":
    import argparse

    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("minimap", type=Path)
    p.add_argument("grid", type=Path)
    args = p.parse_args()
    with Image.open(args.minimap) as texture, Image.open(args.grid) as screen:
        for signal in light, chroma:
            print(signal.__name__, compare(texture, screen, signal))
