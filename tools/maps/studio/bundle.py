"""Check Bellicourt against the final private editor evidence. No binary decoding."""

if __name__ == "__main__" and not __package__:
    from _cli import as_module

    as_module(__file__)

import argparse
import json

import numpy as np
from PIL import Image

from tools.maps import mapio
from tools.maps import screen as readback
from tools.maps.mapformat.paint import layers
from tools.maps.screen import patch
from tools.maps.studio.bellicourt import CTRL, ROLES, TITLE
from tools.maps.studio.verify import MAPS, WORK, compare, field, pixels, require, routes

CORE_COVERAGE = 0.99
PATCH_COVERAGE = 0.95


NAMES = [
    f"Capturable_Region_{name}"
    for name in [
        "Allied_01",
        "Allied_02",
        "Allied_03",
        "German_01",
        "German_02",
        "German_03",
        "Allied_Home",
        "German_Home",
    ]
]
SECTORS = {CTRL: [7, 6, 0, 3, 4], "SHARED": [6, 0, 6, 6, 6, 7, 7, 3, 4, 7]}


def inputs():
    return mapio.native_files(MAPS, WORK / "inputs", TITLE, ROLES)


def check_objects(layer):
    path = MAPS / f"{TITLE}_{layer}.sob"
    return mapio.inventory(
        path,
        ROLES[layer],
        NAMES if layer == "SHARED" else [],
        lattice=lambda x, y: (x % 960, y % 1600) == (20, 1220),
    )


def screen(tag, step, work=WORK):
    return mapio.readback(work, "quentin", tag, step)


def alignment(grid, controls=ROLES[CTRL]):
    readback.alignment(grid, controls)


def regions(path, roles=ROLES, sectors=SECTORS):
    im = Image.open(path).convert("RGB")
    a = np.asarray(im.crop(readback.TERRITORY))
    colors = readback.PALETTE
    readback.legend(np.asarray(im), len(colors))
    for layer, names in roles.items():
        for name, region in zip(names, sectors[layer], strict=True):
            x, y = names[name]
            for offset in [0, 75]:
                readback.region_at(a, x + offset, y + offset, colors, region, name)
    # Guard the connecting runs as well as the anchor patches. A dot at each
    # end would verify the anchors but silently leave the wrong trench area.
    # Coordinates within the 306x377 overview; leave blended borders out.
    for region, rects in {
        0: [(17, 73, 165, 111)],
        3: [(142, 161, 182, 206), (142, 159, 289, 168), (279, 161, 289, 206)],
        4: [(142, 278, 289, 312)],
        6: [(17, 17, 119, 60), (17, 125, 119, 359)],
        7: [(187, 17, 288, 146), (195, 181, 266, 220), (187, 220, 288, 263), (187, 326, 288, 359)],
    }.items():
        for x, y, right, bottom in rects:
            core = a[y:bottom, x:right]
            require((core == colors[region]).all(axis=-1).mean() > CORE_COVERAGE, "missing sector " + str(region))
    for i in (1, 2, 5):
        require(not (a == colors[i]).all(axis=-1).any(), "unexpected painted region")
    print("region pixels:", [(a == color).all(axis=-1).sum().item() for color in colors])


def manifest():
    records = mapio.file_records(inputs())
    return dict(
        battle="St Quentin Canal",
        date="1918-09-29",
        player="Faction2",
        status="editor candidate; no deployment, registration or game verification",
        MapFileName=TITLE + ".ted",
        PreviewLoadingTextureName=TITLE + ".tga",
        ServerObjectFileName=TITLE + "_" + CTRL + ".sob",
        ArtServerObjectFileName=TITLE + "_SHARED.sob",
        PassabilityFilePrefix=TITLE + "_SHARED",
        files=records,
    )


def movement(path, raster, controls=ROLES[CTRL]):
    im = Image.open(path).convert("RGB")
    a = np.asarray(im.crop(readback.MOVE))
    zone, pit, clear, skirt = [
        (a == color).all(axis=-1) for color in [(18, 52, 86), (2, 232, 148), (0, 255, 0), (188, 0, 188)]
    ]
    require(skirt[0].all() and skirt[-1].all() and skirt[:, 0].all() and skirt[:, -1].all(), "skirt")
    require(not skirt[15:-15, 15:-15].any(), "interior Impassable")
    # Check both the child and its parent. The overview can't prove a valid exit.
    for x, y in ROLES["SHARED"].values():
        for d in (0, 75):
            require(patch(zone, x + d, y + d).mean() > PATCH_COVERAGE, f"magnet off band {x} {y}")
        require(patch(clear, np.sign(x) * 10300, y).all(), "blocked adjacent shoulder")
    for x, y in controls.values():
        require(patch(clear, x, y).mean() > PATCH_COVERAGE, "blocked start or point")
    require(
        zone[45:-45, 17:23].all() and zone[45:-45, 290:296].all() and zone[16:22, 40:-40].all(),
        "missing west/east/north band",
    )
    for span in (slice(40, 128), slice(181, 272)):
        require(zone[363:369, span].all(), "south band")
    # Trace both banks, continuous dry crossing, and no shortcut around
    # the southern cap. Unknown boundary pixels are not evidence either way.
    require(clear[235:351, 114:123].all() and clear[235:351, 189:198].all(), "banks")
    require(clear[283:311, 44:268].all(), "deck")
    require(pit[247:263, 148:166].all() and pit[331:371, 145:163].all(), "cut")
    tunnel = np.s_[60:228, 129:173]
    # The viewport icon obscures up to 65 pixels in the short layout.
    require(clear[tunnel].mean() > CORE_COVERAGE and not (pit | zone | skirt)[tunnel].any(), "tunnel")
    print("zone, pit, clear, skirt:", *(int(x.sum()) for x in (zone, pit, clear, skirt)))
    preview = np.zeros(zone.shape, dtype="int8")
    preview[clear] = 1
    preview[pit | zone | skirt] = -1
    routes(field.graph(raster), raster, preview)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("grid")
    parser.add_argument("recheck")
    parser.add_argument("heightcheck")
    args = parser.parse_args()
    require(WORK.resolve() == WORK and not WORK.stat().st_mode & 0o077, "private work required")
    alignment(screen(args.grid, "grid") / "grid.png")
    run = screen(args.recheck, "finalcheck")
    original = field.encode(field.relief())
    compare(original, pixels(screen(args.heightcheck, "heightcheck") / "out.png"))
    for layer in ROLES:
        check_objects(layer)
    regions(run / "regions.png")
    movement(run / "movement.png", original)
    result = manifest()
    (_, _), (_, preview) = layers(field, "tint")
    tga = Image.open(result["files"][-1]["source"])
    require(
        tga.size == (1024, 1024) and tga.mode == "RGBA" and np.array_equal(np.asarray(tga), np.asarray(preview)),
        "preview drift",
    )
    print(json.dumps(result, indent=2))
    with (WORK / "bellicourt.json").open("x") as f:
        json.dump(result, f, indent=2)
        f.write("\n")


if __name__ == "__main__":
    main()
