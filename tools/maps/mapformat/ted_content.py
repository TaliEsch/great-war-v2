"""Name-bearing editor records. Keep opaque fields and component order in the original payload."""

import struct
from collections import defaultdict
from typing import NamedTuple

from tools.twwf.validation import require

from .ted_container import leaves

GRID = (1, 257)
MATERIAL = (*GRID, 45, 2, 3)
TEXTURES = (12, 19, 73)
PROPS = (140, 125, 126)
NAMES = {
    PROPS: ("props", 3),
    (*GRID, 32, 33, 0, 0): ("grass", 0),
    (*GRID, 9, 256, 257): ("paths", 19),
    (*GRID, 18, 0, 11, 13, 14): ("spline_textures", 23),
    (*GRID, 15, 256, 256): ("decals", None),
}
SHORT = struct.Struct("<H")


def fields(block):
    """Read a flat set of distinct one-byte key/length fields."""
    result = {}
    while block:
        require(len(block) >= SHORT.size, "truncated TED field")
        key, n = block[:2]
        end = n + 2
        require(key not in result and end <= len(block), "duplicate or short TED field")
        result[key] = block[2:end]
        block = block[end:]
    return result


def _name(data):
    require(len(data) >= SHORT.size and SHORT.unpack_from(data)[0] == len(data) - SHORT.size, "bad TED name length")
    return data[SHORT.size :].decode("ascii")


class Material(NamedTuple):
    """Texture set references in stored order; the last map can be an MRA texture."""

    diffuse: str
    bump: str
    specular: str
    surface: int


def _material(data):
    record = fields(data)
    require(
        all(k in record for k in (*TEXTURES, 20)) and len(record[20]) == struct.calcsize("<I"), "invalid TED material"
    )
    return Material(*(_name(record[k]) for k in TEXTURES), int.from_bytes(record[20], "little"))


def index(groups):
    """Collect the terrain blocks, ordered palette and names while validating the five trees."""
    blocks = {}
    palette = []
    names = defaultdict(list)
    for tags, pos, block in leaves(groups):
        if tags == MATERIAL:
            palette.append(_material(block))
        elif tags in NAMES:
            category, key = NAMES[tags]
            names[category].append(_name(block if key is None else fields(block).get(key, b"")))
        elif tags == (*GRID, 0) or (tags[:2] == GRID and tags[2:3] in ((36,), (37,), (38,), (39,))):
            key = tags[2:]
            require(key not in blocks, "duplicate TED grid")
            blocks[key] = (pos, block)
    return blocks, tuple(palette), dict(names)
