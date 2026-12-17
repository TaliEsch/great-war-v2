"""Private V2_BOURLON_01 source kit only; no game paths or native files."""

import platform
import sys

import numpy as np
import PIL
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from tools.twwf.sim import write

from .control import digest, directory, sums
from .terrain import OPTIONS, ROOT, SCENARIOS, SIZE, SPEC, TITLE, D, Z, box, check, layers, pixel, plan, require, routes

FURROW_WIDTH = 1.6


NAME = "saddles"


# W12 paint conventions with canopy clipped to the four actual groups.
def earth():
    # Warped, staggered field strips. No placement, trees or movement input.
    rng = np.random.default_rng(19171123)
    y, x = np.indices(SIZE[::-1])
    u = x - 0.21 * y + 3 * np.sin(y / 36)
    v = y + 0.17 * x + 5 * np.sin(u / 72)
    row = np.floor(v / 34).astype(int)
    col = np.floor((u + 53 * (row % 3)) / 124).astype(int) + 2
    soil = np.array(
        [
            (201, 180, 143),
            (224, 210, 167),
            (215, 196, 153),
            (174, 178, 136),
            (198, 192, 149),
            (192, 165, 136),
            (187, 181, 139),
            (217, 211, 172),
        ]
    )
    tint = soil[rng.integers(0, len(soil), (32, 10))[row, col]]
    light = 4 * np.sin(v * 1.53) + 3 * np.sin(u * 0.12) + rng.normal(0, 6, x.shape)
    light -= np.where(v % 34 < FURROW_WIDTH, 17, 0)
    light -= 19 * np.exp(-(((y - 417) / 125) ** 2) - ((x - 344) / 134) ** 2)
    im = Image.fromarray(np.clip(tint + light[..., None], 0, 255).astype("uint8"))
    d = ImageDraw.Draw(im)
    # Rail bed, village yards and chalk lanes read as ground, never flags.
    track = list(map(pixel, D["rail"]))
    for width, ink in [(8, "#917e67"), (5, "#5c5551"), (2, "#bea68c")]:
        d.line(track, ink, width, joint="curve")
    for rect in D["village"]:
        (left, t), (r, b) = box(rect)
        d.rectangle((left, t, r, b), "#b99372")
        for a in range(left + 2, r - 3, 8):
            d.rectangle((a, t + 2, a + 4, b - 2), "#8c6250")
            d.rectangle((a, t + 2, a + 1, b - 2), "#cf9272")
    routes(d, [7, 4], ["#997758", "#fae7bb"])
    return im.filter(ImageFilter.GaussianBlur(0.7))


def preview(ground, wood):
    dy, dx = np.gradient(Z.astype(float))
    shade = Image.fromarray(np.clip(148 + 130 * (dx + dy), 0, 255).astype("uint8"))
    diffuse = np.asarray(shade.filter(ImageFilter.GaussianBlur(5))) / 155
    im = Image.fromarray(np.clip(np.asarray(ground) * diffuse[..., None], 0, 255).astype("uint8"))
    rng = np.random.default_rng(19171124)
    trees = im.copy()
    d = ImageDraw.Draw(trees)
    yy, xx = np.nonzero(wood)
    for i in rng.choice(len(xx), len(xx) // 15, replace=False):
        x, y = int(xx[i]), int(yy[i])
        d.ellipse((x - 2, y - 1, x + 3, y + 4), "#514933")
        d.ellipse((x - 3, y - 3, x + 2, y + 2), rng.choice(["#566140", "#75673c", "#8d804c", "#657147"]))
    im.paste(trees, mask=Image.fromarray(wood))
    return im.resize((1024, 1024), Image.Resampling.LANCZOS).convert("RGBA")


def guide(ground, wood, town, data, points):
    im = Image.blend(ground, Image.new("RGB", SIZE, "#f7f1de"), 0.44)
    for mask, colour in [(wood, "#627449"), (town, "#954e32")]:
        im.paste(colour, mask=Image.fromarray(mask))
    dark = "#20282c"
    d = ImageDraw.Draw(im)
    for _, *rect in data["regions"].values():
        d.rectangle(box(rect), outline="#794c86", width=2)
    for x, y, ink in [(12440, 15540, dark), (11400, 14500, "#af6a0a")]:
        d.rectangle(box((-x, -y, x, y)), outline=ink, width=2)
    for i in range(10):
        d.line((points["m" + str(i)]["pixel"], points["e" + str(i)]["pixel"]), dark, 2)
    for key, item in points.items():
        x, y = item["pixel"]
        r = item["pad"] // 40
        if key.startswith("e"):
            d.ellipse((x - 5, y - 5, x + 5, y + 5), dark)
            continue
        rect = (x - r, y - r, x + r, y + r)
        if key.startswith("m"):
            d.ellipse(rect, "#e79015", dark, 2)
            label = key[1:]
        else:
            label = data["commands"][key][0] if key in "SN" else key
            d.rectangle(rect, outline=dark, width=2)
            d.ellipse((x - 16, y - 16, x + 16, y + 16), "#21557e" if key in "ABS" else "#903340", dark, 2)
        d.text(
            (x, y), label, dark if key.startswith("m") else "white", font=ImageFont.load_default(size=13), anchor="mm"
        )
    d.polygon([(15, 5), (7, 24), (15, 19), (23, 24)], dark)
    d.text((15, 33), "N", dark, font=ImageFont.load_default(size=14), anchor="mm")
    return im


def build(out):
    data = plan(NAME)
    wood, _, town = layers(NAME)
    points, stats = check(NAME)
    ground = earth()
    images = {
        "_height.png": (Image.fromarray(Z).convert("RGB"), "W5 relief", "Height / Load Ht Map"),
        "_ground.tga": (ground, "W12 ground", "Color / import vertex colour"),
        "_guide.tga": (guide(ground, wood, town, data, points), "W14 placement", "reference only"),
        ".tga": (
            preview(ground, wood),
            "W14 suggested canopy over shaded W12 ground",
            "Data/Art/Textures/SRGB/" + TITLE + ".tga after registration only",
        ),
    }
    sources = {}
    for suffix, (im, origin, dest) in images.items():
        path = out / (TITLE + suffix)
        im.save(path)
        with Image.open(path) as disk:
            size, mode = ((1024, 1024), "RGBA") if suffix == ".tga" else (SIZE, "RGB")
            require(disk.size == size and disk.mode == mode and disk.tobytes() == im.tobytes(), "image round trip")
        sources[path.name] = dict(
            origin=origin,
            destination=dest,
            sha256=digest(path),
            mode=im.mode,
            dimensions=im.size,
            bytes=path.stat().st_size,
        )
    inputs = [
        SPEC,
        OPTIONS,
        ROOT / "maps/cambrai/relief.json",
        ROOT / "tools/maps/mapformat/design.py",
        ROOT / "tools/maps/mapformat/cpd.py",
        ROOT / "tools/maps/mapio.py",
        ROOT / "tools/maps/topology.py",
        SCENARIOS,
        ROOT / "tools/twwf/sim.py",
        *(ROOT / "tools/maps/bourlon2" / (n + ".py") for n in ("build", "control", "terrain")),
    ]
    write(
        out / "manifest.json",
        dict(
            version=3,
            variant=NAME,
            plan=data,
            points=points,
            relief=stats,
            sources=sources,
            scope="source kit only; no engine survey",
            frame="top left, east right, north up. Preview scales entire raster to square.",
            inputs={str(f.relative_to(ROOT)): digest(f) for f in inputs},
            versions=[platform.python_version(), np.__version__, PIL.__version__],
        ),
    )
    sums(out)


if __name__ == "__main__":
    build(directory(sys.argv[1]))
