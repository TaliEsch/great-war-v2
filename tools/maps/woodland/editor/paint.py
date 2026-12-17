"""Original June field colours. No alignment guide, unit, terrain mask or cover."""

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from tools.maps.woodland.terrain import ROOT, UNIT, D, H, W, pixel, surface, world

FOLD_DEPTH = 8300
SCATTER_RATE = 0.16


TITLE = "V2_WAIST_00"


def colors():
    rng = np.random.default_rng(191806)
    x, y = world(*np.meshgrid(np.arange(W), np.arange(H)))
    # Patchwork turns from long western strips to shorter fields in the fold.
    bearing = np.where(x < -4500 + 0.18 * y, 0.85, np.where(y < -FOLD_DEPTH, -0.34, 0.25))
    u = x * np.cos(bearing) + y * np.sin(bearing)
    v = y * np.cos(bearing) - x * np.sin(bearing) + 120 * np.sin(u / 2600)
    strip = np.floor(v / 1040).astype(int)
    block = np.floor((u + 1430 * (strip % 3)) / 4600).astype(int)
    palette = np.array(["#dfcd93", "#d7c788", "#c8c990", "#c4bd85", "#ded599", "#d0be91", "#bbc692"])
    plots = rng.choice(palette, size=(52, 16))[strip, block]
    field = Image.new("RGB", (W, H))
    for color in palette:
        field.paste(str(color), mask=Image.fromarray(plots == color))
    lines = ImageDraw.Draw(field)
    for seam in D["field_seams"]:
        lines.line([pixel(*p) for p in seam], "#918a5c", 3)
    # Mark two lobes with small breaks and irregular clumps. No Brush context.
    mask = Image.new("1", field.size)
    for shape in D["woods"].values():
        ImageDraw.Draw(mask).polygon([pixel(*p) for p in shape], 1)
    field.paste("#64774e", mask=mask)
    for _ in range(14500):
        c, r = rng.integers([W, H]).tolist()
        if mask.getpixel((c, r)):
            a, b = rng.integers(2, 10, size=2).tolist()
            lines.ellipse(
                (c - a, r - b, c + a, r + b),
                str(rng.choice(["#465c43", "#53633e", "#667944", "#7d884e", "#869059", "#556940"])),
            )
            lines.arc((c - a, r - b, c + a, r + b), 195, 283, "#a0a06b", 1)
    for road in D["lanes"]:
        path = [pixel(*p) for p in road]
        lines.line(path, "#9d8059", 9, joint="curve")
        lines.line(path, "#f6e2b3", 5, joint="curve")
    for place, angle in [("Belleau fringe", -0.69), ("Lucy-le-Bocage", 0.18), ("Bouresches", 0.43)]:
        cx, cy = D["landmarks"][place]
        for i in range(-3, 4):
            for side in (-1, 1):
                if rng.random() < SCATTER_RATE:
                    continue
                dx, dy = 320 * i, side * rng.integers(290, 550)
                px = cx + dx * np.cos(angle) - dy * np.sin(angle)
                py = cy + dx * np.sin(angle) + dy * np.cos(angle)
                end = pixel(px + 130 * np.sin(angle), py - 130 * np.cos(angle))
                start = pixel(px - 170 * np.sin(angle), py + 170 * np.cos(angle))
                lines.line([start, end], "#f6e3b7", 9)
                lines.line([start, end], "#a35c3d", 6)
                lines.line([start, end], "#763c32", 2)
    wash = np.where(np.asarray(mask), 0, 5 * np.sin(v / 16)) + rng.normal(0, 7, x.shape)
    rgb = np.asarray(field) + wash[..., None]
    return Image.fromarray(rgb.clip(0, 255).astype("uint8")).filter(ImageFilter.GaussianBlur(0.75))


def preview():
    # Simulate raking light from NW in the full, uncropped registration frame.
    gy, gx = np.gradient(surface(), UNIT)
    relief = 0.94 + 0.36 * np.tanh(7 * (gx + gy))
    rgb = np.asarray(colors()) * relief[..., None]
    return (
        Image.fromarray(rgb.clip(0, 255).astype("uint8")).resize((1024, 1024), Image.Resampling.LANCZOS).convert("RGBA")
    )


if __name__ == "__main__":
    folder = ROOT / "work/inputs"
    if folder.resolve() != folder or folder.parent.stat().st_mode & 0o077:
        raise SystemExit("private inputs required")
    for name, draw in [("June", colors), (TITLE, preview)]:
        with (folder / (name + ".tga")).open("xb") as f:
            draw().save(f, format="TGA")
