"""Read back opaque season sets and measure the reopened movement overview."""

if __name__ == "__main__" and not __package__:
    from _cli import as_module

    as_module(__file__)

import sys

import numpy as np
from PIL import Image

from tools.maps.screen import MOVE, panel
from tools.maps.studio.cross_bundle import PRIVATE, ROLES, TARGETS, digest, require, screen
from tools.maps.studio.scenery import reviewed

BLUE_ADVANTAGE = 150


SET = "7cdff8cbcb578b0e9e34d41beb9b9062fc6e30650b885d9243fd9e84c88b52c7"


def lateral(picture, anchors):
    # Overview is at a much lower resolution than the 683x838 design grid.
    # Report pixel centres, never an exact world-space border.
    height, width, _ = picture.shape
    require((width, height) == (312, 385), "unexpected overview")
    for x, y in anchors:
        line = picture[round((height - 1) / 2 - y * height / 33520)]
        if x > 0:
            line = line[::-1]
        band = (line[:36] == (18, 52, 86)).all(axis=1)
        clear = (line[:36] == (0, 255, 0)).all(axis=1)
        at = round((width - 1) / 2 - abs(x) * width / 27320)
        require(band[at] and clear.any(), "missing band or shoulder")
        start, stop = np.where(band)[0][[0, -1]]
        first = np.argmax(clear)
        require(band[start : stop + 1].all() and stop < first <= stop + 2, "split band or missing transition")
        yield (x, y), tuple(round(13660 - (i + 0.5) * 27320 / width) for i in (start, stop, first))


def confirm_panels(run):
    # The labels and numeric settings are human-reviewed. Reject three
    # captures of the same active row or a changed MapEdge panel.
    panel = None
    for stem, row in [("summer", 163), ("rain", 150), ("winter", 178)]:
        with Image.open(run / (stem + ".png")) as im:
            require(im.size == (1600, 1050), "different screen")
            selected = [
                y for y in (150, 163, 178) if im.getpixel((200, y))[2] - im.getpixel((200, y))[0] > BLUE_ADVANTAGE
            ]
            require(selected == [row], "wrong chain " + stem)
            actual = im.crop((22, 557, 410, 846)).tobytes()
            require(panel is None or panel == actual, "different MapEdge panel " + stem)
            panel = actual


def check(tag):
    files, ground = reviewed()
    ted = next(f["sha256"] for f in files if f["target"].endswith(".ted"))
    run = screen(tag, "seasons", PRIVATE)
    require(
        (run / "overlay").read_text() == "visual\n" and (run / "terrain.sha256").read_text().strip() == ted,
        "different terrain",
    )
    confirm_panels(run)
    source = PRIVATE / "game/TerrainEditorData/MapFXChain_22x27.pcs"
    for path in (source, run / "reopened.pcs"):
        require(path.resolve() == path and digest(path.read_bytes()) == SET, "season set mismatch: " + path.name)
    picture = panel(ground / "movement.png", MOVE)
    for position, band in lateral(picture, ROLES["SHARED"].values()):
        print(position, "absolute X for outside, inside, first clear:", band)
    print("Cross-check the MapEdge controls against:", TARGETS)


if __name__ == "__main__":
    check(sys.argv[1])
