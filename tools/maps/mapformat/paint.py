"""Seeded strip fields, ordered world-space marks and shaded loading images."""

import math
from itertools import pairwise
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from tools.maps.mapio import require

from .design import bell, coordinates, cut, hills


def strips(x, y, rng, style):
    """Draw regular or warped field strips and their underlying shade."""
    colors = np.array(style["palette"])
    if "regular" in style:
        skew, wave, period, depth, stagger, width, rows, cols = style["regular"]
        u, v = x + skew * y, y - skew * x
        row = np.floor((v - wave * np.sin(u / period)) / depth).astype(int)
        col = np.floor((u + stagger * (row % 2)) / width).astype(int)
        plot = rng.integers(len(colors), size=(rows, cols))[row, col]
        strength, frequency, grain = style["wash"]
        light = strength * np.cos(u / frequency) + rng.normal(0, grain, u.shape)
    else:
        u, v = warp(x, y, *style["warp"])
        lo, hi, count, origin = style["rows"]
        bounds = np.cumsum(rng.uniform(lo, hi, count)) - origin
        row = np.searchsorted(bounds, v)
        lo, hi, drift, shift, cols = style["columns"]
        widths = rng.uniform(lo, hi, count + 1)[row]
        offset = (u + rng.uniform(0, drift, count + 1)[row]) / widths
        col = np.floor(offset).astype(int) + shift
        plot = rng.integers(len(colors), size=(count + 1, cols))[row, col]
        furrows = np.where(plot % 2 == 0, v, u)
        light = sum(a * np.sin(furrows / b) for a, b in style["furrows"])
        a, b, c, d = style["seams"]
        light -= a * bell((v - bounds[row - 1]) / b)
        light -= c * bell((offset - np.round(offset)) * widths / d)
    for delta in hills(x, y, style["shade"]):
        light += delta
    return colors[plot] + light[..., None]


def warp(x, y, turn, sway, skew):
    """Turn and undulate a world grid before parcel division."""
    a, b, c, d = turn
    angle = a * np.tanh(y / b) + c * np.sin(x / d)
    u = x + angle * y + sway[0] * np.sin(y / sway[1])
    return u, y - skew[0] * x + skew[1] * np.sin(u / skew[2])


def bank(rgb, coordinates, z, channel, style):
    """Blend interpolated bank tones and submerged heights into the field."""
    x, y = coordinates
    _, edge = cut(x, y, channel, style["edges"])
    tones = np.stack([np.interp(z, style["levels"], c) for c in style["tones"]], axis=-1)
    rgb += edge[..., None] * (tones - rgb)
    color, base, slope = style["water"]
    rgb[z < 0] = np.array(color) + (z[z < 0, None] + base) * slope


def ties(path, spacing, reach):
    """Yield perpendicular cross strokes along a polyline."""
    for (a, b), (c, e) in pairwise(path):
        length = math.hypot(c - a, e - b)
        dx, dy = (c - a) / length, (e - b) / length
        for t in range(0, int(length), spacing):
            p, q = a + t * dx, b + t * dy
            yield [(p - reach * dy, q + reach * dx), (p + reach * dy, q - reach * dx)]


def paths(draw, pixel, layer):
    """Stroke world paths in order, including any repeated ties."""

    def stroke(path, passes):
        for width, ink in passes:
            draw.line([pixel(*p) for p in path], fill=ink, width=width, joint=layer.get("joint"))

    for path in layer.get("paths", []):
        stroke(path, layer["passes"])
        if "ties" in layer:
            spacing, reach, passes = layer["ties"]
            for segment in ties(path, spacing, reach):
                stroke(segment, passes)


def marks(draw, pixel, rng, layer):
    """Fill shapes and draw seeded clusters about their world centres."""

    def spot(center, w, h, color, slope=0):
        x, y = center
        if layer.get("polygon"):
            draw.polygon(
                [
                    pixel(x + i * w - j * h * slope, y + i * w * slope + j * h)
                    for i, j in [(-1, -1), (-1, 1), (1, 1), (1, -1)]
                ],
                color,
            )
        else:
            shape = draw.rectangle if layer.get("box") else draw.ellipse
            shape([pixel(x - w, y + h), pixel(x + w, y - h)], color)

    for x, y, w, h, slope in layer.get("groups", []):
        for mx, my, ink in layer.get("fill", []):
            spot((x, y), w + mx, h + my, ink, slope)
        if "scatter" in layer:
            count, scale, size, inks = layer["scatter"]
            for _ in range(count):
                dx, dy = rng.uniform(-scale, scale, 2)
                # Keep seeded draw order: polygons choose ink before two radii, other shapes after sizing.
                if layer.get("polygon"):
                    ink = rng.choice(inks)
                    spot((x + w * dx, y + h * dy), rng.uniform(*size[0]), rng.uniform(*size[1]), ink, slope)
                else:
                    rx, ry = size
                    if isinstance(rx, list):
                        rx = rng.uniform(*rx)
                        ry *= rx
                    spot((x + dx * w, y + dy * h), rx, ry, rng.choice(inks))
        if "normal" in layer:
            count, spread, rx, ry, ink = layer["normal"]
            for dx, dy in rng.normal(0, w * spread, (count, 2)):
                spot((x + dx, y + dy), rx, ry, ink)


def image8(rgb):
    """Clip additive lighting before converting to eight-bit RGB."""
    return Image.fromarray(rgb.clip(0, 255).astype("uint8"))


def paint(field, style, z):
    """Composite seeded strips or a plain background, marks, washes and grain."""
    rng = np.random.default_rng(style["seed"])
    if "palette" in style:
        x, y = coordinates()
        rgb = strips(x, y, rng, style)
        if "bank" in style:
            bank(rgb, (x, y), z, field.recipe["channel"], style["bank"])
        out = image8(rgb)
    else:
        out = Image.new("RGB", z.shape[::-1], style["background"])
    draw = ImageDraw.Draw(out)
    for layer in style["layers"]:
        paths(draw, field.pixel, layer)
        marks(draw, field.pixel, rng, layer)
    for threshold, ink in style.get("below", []):
        out.paste(ink, mask=Image.fromarray(z < threshold))
    if "grain" in style:
        strength, contrast, wet, octaves = style["grain"]
        grain = rng.normal(0, strength, z.shape)
        for n, weight in octaves:
            patch = Image.fromarray(rng.normal(128, contrast, (n, n)).astype("uint8"))
            grain += weight * (np.asarray(patch.resize(out.size, Image.Resampling.BICUBIC), float) - 128)
        grain[z < 0] *= wet
        out = image8(np.asarray(out) + grain[..., None])
    return out.filter(ImageFilter.GaussianBlur(style["blur"])) if "blur" in style else out


def preview(image, z, step, lighting):
    """Light dry ground at source resolution and fit the full square."""
    base, contrast, scale = lighting
    gy, gx = np.gradient(z, step)
    shade = base + contrast * np.tanh(scale * (gx + gy))
    shade[z < 0] = 1
    return image8(np.asarray(image) * shade[..., None]).resize((1024, 1024), Image.Resampling.LANCZOS).convert("RGBA")


def layers(field, name):
    """Yield the named colour layer and optional preview with safe basenames."""
    style = field.recipe["paint"][name]
    for key in ("output", "preview"):
        if key in style:
            path = Path(style[key])
            require(path.name == style[key] and path.suffix == ".tga", "colour basename")
    z = field.relief()
    tint = paint(field, style, z)
    yield style["output"], tint
    if "preview" in style:
        yield style["preview"], preview(tint, z, field.STEP, style["light"])
