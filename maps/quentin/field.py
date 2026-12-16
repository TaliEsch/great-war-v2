"""Bellicourt-Riqueval blockout; original geometry in editor units, not GIS."""

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "work" / "inputs"
STEP = 40
WIDTH, HEIGHT = 683, 838
LOW, HIGH = -570, 540
# Proposed control centres and nearby route separation (not capture radii).
CLAIMS = [("Station", -280, 8600, 1950), ("Village", 320, 400, 1950), ("Bridge", 0, -9220, 1250)]


def preview_image(tint, shade):
    """Bake light at vertex resolution before resizing to the square RGBA preview."""
    rgb = np.asarray(tint) * shade[..., None]
    return (
        Image.fromarray(rgb.clip(0, 255).astype("uint8")).resize((1024, 1024), Image.Resampling.LANCZOS).convert("RGBA")
    )


def grid():
    row, col = np.indices((HEIGHT, WIDTH))
    return (col - WIDTH // 2) * STEP, (HEIGHT // 2 - row) * STEP


def pixel(x, y):
    return round(WIDTH // 2 + x / STEP), round(HEIGHT // 2 - y / STEP)


def bell(t):
    return np.exp(-t * t)


def fade(t):
    u = np.clip(t, 0, 1)
    return u * u * (3 - 2 * u)


def relief():
    x, y = grid()
    # Low rounded shoulders, two branching hollows, tapering spoil ridge.
    z = 248 + 77 * bell((x - 7200) / 3800) * bell((y + 5400) / 6900)
    z += 71 * bell((x + 7500) / 3900) * bell((y - 5100) / 7100)
    z -= 67 * bell((y - 2400 + 0.28 * x) / 1200) * bell((x + 6000) / 4400)
    z -= 73 * bell((y + 4400 - 0.52 * x) / 1400) * bell((x - 4550) / 3900)
    z += 43 * bell((x - 1080) / 490) * bell((y - 4950) / 5200)
    # Almost straight, open only south of the mouth. Keep a wide raised
    # land connection on the road alignment; no overlapping terrain layers.
    channel = x - 0.045 * (y + 9220)
    cut = fade((-3400 - y) / 1850) * fade((abs(y + 9220) - 1650) / 1750)
    bed = -330 + 565 * fade((abs(channel) - 470) / 1550)
    inset = cut * fade((2350 - abs(channel)) / 330)
    return z + (bed - z) * inset


def encode(z):
    return np.rint(255 * (z - LOW) / (HIGH - LOW)).astype("uint8")


def graph(raster):
    nodes, edges = [], []

    def add(name, x, y, **roles):
        col, row = pixel(x, y)
        height = LOW + int(raster[row, col]) * (HIGH - LOW) / 255
        nodes.append(dict(id=name, x=x, y=y, height=round(height, 2), **roles))
        return name

    def join(a, b):
        edges.append(dict(a=a, b=b))

    for claim, x, y, _ in CLAIMS:
        add(claim, x, y, objective="V2_QC_" + claim.upper())
    for flank, sign, side in [("W", -1, "allied"), ("E", 1, "central")]:
        last = None
        for claim, _, y, span in CLAIMS:
            source = add(flank + "_" + claim, sign * 10500, y, spawn=side)
            for i, d in [("N", 1), ("S", -1)]:
                key = flank + "_" + claim + "_" + i
                branch = add(key, sign * 5420, y + d * span)
                rim = add(key + "_lip", sign * 2200, y + d * span)
                join(source, branch)
                join(branch, rim)
                join(rim, claim)
                if last:
                    join(last, branch)
                last = branch
    return dict(
        version=1,
        name="V2_QC_PORTAL",
        units="editor world units",
        notes="Proposed dry routes, +x east, +y north. Staging anchors, not spawn markers. "
        "Height from quantized design PNG. No cover measurement. Planar costs.",
        sources=["docs/research/quentin.md", "maps/quentin/field.py"],
        nodes=nodes,
        edges=edges,
    )


def guide(z):
    """Vertex colour tracing aid, never a passability or texture import."""
    image = Image.new("RGB", (WIDTH, HEIGHT), (246, 242, 222))
    draw = ImageDraw.Draw(image)

    def line(path, colour="#b58e56", width=6):
        draw.line([pixel(x, y) for x, y in path], fill=colour, width=width)

    # Station siding and curved rail, village and road out towards Nauroy.
    line([(-9000, 10500), (-3500, 9000), (700, 9000), (3800, 10400), (6000, 13400)], "#655565", 4)
    line([(-3200, 9000), (-1700, 8450), (500, 8450)], "#655565", 3)
    line([(-600, 14200), (-280, 8600), (320, 400), (5100, -4200), (9200, -5350)])
    line([(-9600, -740), (-3200, 400), (1600, 400), (5800, 1780), (9300, 3120)])
    line([(-9800, -10300), (0, -9220), (9600, -8140)])
    for x, y in [(-950, 7980), (-1750, 1000), (-500, 1320), (850, 1300), (-1310, -380), (0, -540), (1580, -240)]:
        draw.rectangle([pixel(x - 400, y + 250), pixel(x + 400, y - 250)], "#aa6756")
    for x, y, r in [(-4860, -5250, 670), (6000, 5300, 590), (-7650, 7810, 350)]:
        draw.ellipse([pixel(x - r, y + r), pixel(x + r, y - r)], "#54765a")
    # Dashes for underground alignment only. Open water wins over all marks.
    for y in range(-4200, 15000, 680):
        line([(0, y), (0, y + 270)], "#74a0af", 3)
    image.paste("#3d778e", mask=Image.fromarray(z < 0))
    return image


if __name__ == "__main__":
    if (ROOT / "work").resolve() != ROOT / "work" or OUT.resolve() != OUT:
        raise SystemExit("use a private local work directory")
    OUT.mkdir(parents=True, exist_ok=True)
    z = relief()
    raster = encode(z)
    Image.fromarray(raster).convert("RGB").save(OUT / "V2_QC_PORTAL.png")
    guide(z).save(OUT / "V2_QC_GUIDE.tga")
    Path(__file__).with_name("portal.json").write_text(json.dumps(graph(raster), indent=2) + "\n")
