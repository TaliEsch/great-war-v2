"""Shared 22 by 27 patch workspace and relief checks. No map designs loaded."""

import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image

from .fort_grid import PERIOD, PHASES
from .mapio import DOCS, MODEL, RASTER_COLS, RASTER_ROWS, ROOT, require

WORK = ROOT / "work"
MAPS = WORK / DOCS
NAME = MODEL["files"]["portal"]
MEAN_ERROR = 0.5
HEIGHT_ERROR = 1.7
CORE_COVERAGE = 0.99
CTRL = "ALLIED_CTRL"
SHARED = "SHARED"


def pixel(x, y):
    """Nearest authoring sample, not an ownership-cell lookup."""
    return round(RASTER_COLS // 2 + x / 40), round(RASTER_ROWS // 2 - y / 40)


def lattice(x, y):
    """Check a proposed start against known field lattice phases."""
    return (x % PERIOD[0], y % PERIOD[1]) in PHASES


def pixels(path):
    """Read a full neutral RGB height image as one channel."""
    with Image.open(path) as image:
        require(image.mode == "RGB" and image.size == (RASTER_COLS, RASTER_ROWS), "unexpected image")
        a = np.asarray(image)
        require(np.all(a == a[:, :, :1]), "expected neutral height")
        return a[:, :, 0]


def check_sob(path):
    """Require an unoccupied base at the default native dimensions."""
    tree = ET.parse(path)
    require(tree.getroot().tag == "ChunkFile", "unexpected object format")
    for name, expected in [
        ("MAP_WIDTH_CHUNK", [27320]),
        ("MAP_HEIGHT_CHUNK", [33520]),
        ("MAP_MIN_BOUNDS_CHUNK", [-12440, -15540, 0]),
        ("MAP_MAX_BOUNDS_CHUNK", [12440, 15540, 0]),
    ]:
        value = tree.findtext(f'.//MicroChunk[@Name="GameModeClass::{name}"]/*')
        require(value and list(map(float, value.split())) == expected, "wrong dimensions: " + name)
    require(not tree.findall('.//String[.="MARKER_PLAYER_START"]'), "stray control markers")
