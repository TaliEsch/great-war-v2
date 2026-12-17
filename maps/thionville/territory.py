"""Replace only capturable bits in an authenticated Belleau SHARED editor tree."""

import re
from binascii import unhexlify
from bisect import bisect_left, bisect_right
from functools import lru_cache
from itertools import combinations

import numpy as np

from tools.maps.skirmish import REGIONS, scalar
from tools.twwf import mapio
from tools.twwf.validation import number, one, require

STEM = mapio.MODEL["files"]["belleau"]
BITS = {"Capturable_Region_" + mapio.SECTORS[key]: 1 << bit for bit, key in enumerate(mapio.ROWS[STEM], 20)}
OWNERS = {bit: name for name, bit in BITS.items()}
MASK = sum(BITS.values())
CELL = 40
WIDTH, HEIGHT = mapio.RASTER_COLS, mapio.RASTER_ROWS
X, Y = WIDTH * CELL // 2, HEIGHT * CELL // 2
BOX_SIZE = 4
WORD = np.dtype("<u8")


def _chunk(parent, name, code):
    node = one(parent, f'Chunk[@Name="{name}"]')
    require(node.get("Id") == str(code) and one(parent, f'Chunk[@Id="{code}"]') is node, f"wrong id for {name}")
    return node


def _grid_header(root, grid):
    expected = (("WIDTH", "Int32", str(WIDTH)), ("HEIGHT", "Int32", str(HEIGHT)), ("CELLSIZE", "Float", f"{CELL:.6f}"))
    for code, (key, kind, value) in enumerate(expected):
        name = f"TERRAIN_REGION_{key}_MC"
        entry = one(root, f'.//MicroChunk[@Name="{name}"]')
        require(entry in grid and entry.get("Id") == str(code) and len(entry) == 1, f"wrong header for {name}")
        require(entry[0].tag == kind and not len(entry[0]) and entry[0].text == value, f"wrong value for {name}")
    require(len(grid) == len(expected), "unexpected grid entry")


def _declarations(root, rows):
    require(BITS.keys() == REGIONS, "unexpected Belleau territory set")
    mapio.territory_rows(STEM, root)
    require(len(rows) == len(BITS), "incomplete territory list")
    for row in rows:
        require(
            row.tag == "Chunk" and row.get("Name") == "TERRAIN_REGION_INSTANCE_CHUNK" and row.get("Id") == "8032015",
            "unexpected territory row",
        )
        name = _chunk(row, "TERRAIN_REGION_INSTANCE_NAME", 8032112)
        variables = _chunk(row, "TERRAIN_REGION_INSTANCE_VARIABLES_CHUNK", 8032111)
        slot = one(variables, 'MicroChunk[@Id="0"]')
        require(
            slot.get("Name") == "TERRAIN_REGION_INSTANCE_BITINDEX_MC"
            and len(slot) == len(name) == 1
            and not len(slot[0])
            and not len(name[0]),
            "unexpected territory declaration",
        )


def _grid(root):
    require(root.tag == "ChunkFile", "expected editor XML")
    name = scalar(root, "SOB_INSTANCE_DATA_SOB_NAME_MICROCHUNK")
    require(
        name
        and re.fullmatch(r"[A-Za-z0-9_]+_SHARED\.sob", name)
        and scalar(root, "GameModeClass::MAP_AI_PLAYER_LIST_ENTRY_MICROCHUNK") == "ENVIRONMENTPLAYER",
        "expected SHARED layer",
    )
    for key, size in (("WIDTH", WIDTH), ("HEIGHT", HEIGHT)):
        require(scalar(root, f"GameModeClass::MAP_{key}_CHUNK") == f"{size * CELL:.6f}", "world size changed")

    group = _chunk(root, "6000", 6000)
    main = _chunk(group, "TERRAIN_REGION_MAIN_CHUNK", 8032011)
    grid = _chunk(main, "TERRAIN_REGION_VARS_CHUNK", 8032012)
    data = _chunk(main, "TERRAIN_REGION_BITS_DATA_64_CHUNK", 8032016)
    rows = _chunk(main, "TERRAIN_REGION_INSTANCE_LIST_CHUNK", 8032014)
    require(list(group) == [main] and list(main) == [grid, data, rows], "unexpected territory layout")
    for node in (group, main, grid, data, rows):
        require(
            one(root, f'.//*[@Id="{node.get("Id")}"]') is node
            and one(root, f'.//*[@Name="{node.get("Name")}"]') is node,
            "ambiguous terrain chunk",
        )
    _grid_header(root, grid)
    _declarations(root, rows)
    raw = one(data, "Raw")
    require(
        len(data) == 1
        and not len(raw)
        and not raw.attrib
        and not (data.text or "").strip()
        and not (raw.tail or "").strip(),
        "expected one plain Raw payload",
    )
    return raw


@lru_cache(maxsize=2)
def _decode(text):
    # Cache immutable text, never a mutable tree. Recheck declarations on every lookup.
    require(type(text) is str and len(text) == WIDTH * HEIGHT * WORD.itemsize * 2, "wrong region payload size")
    cells = np.frombuffer(unhexlify(text), dtype=WORD).reshape(HEIGHT, WIDTH)
    owners = cells & MASK
    require(not np.any(owners & (owners - 1)), "multiple owners in one cell")
    return cells


def _span(low, high, extent):
    number(low, -extent, extent)
    number(high, -extent, extent)
    centres = range(-extent + CELL // 2, extent, CELL)
    start, end = bisect_left(centres, low), bisect_left(centres, high)
    require(start < end, "territory must contain cell centres")
    return slice(start, end)


def _rectangles(zones):
    require(isinstance(zones, dict) and zones.keys() == BITS.keys(), "expected all six territory labels")
    result = {}
    for name, box in zones.items():
        require(isinstance(box, (tuple, list)) and len(box) == BOX_SIZE, "expected rectangle")
        left, bottom, right, top = box
        result[name] = _span(bottom, top, Y), _span(left, right, X)
    # Reject even a sliver of world overlap that contains no cell centre.
    for a, b in combinations(zones.values(), 2):
        require(a[2] <= b[0] or b[2] <= a[0] or a[3] <= b[1] or b[3] <= a[1], "overlapping territories")
    return result


def paint(root, zones):
    """Paint half-open world rectangles by cell centre, clearing old claims and homes elsewhere."""
    rectangles = _rectangles(zones)
    raw = _grid(root)
    cells = _decode(raw.text) & ~np.uint64(MASK)
    for name, area in rectangles.items():
        cells[area] |= BITS[name]
    raw.text = cells.astype(WORD, copy=False).tobytes().hex().upper()


def _index(point, extent):
    require(number(point, -extent, extent) < extent, "outside territory grid")
    return bisect_right(range(-extent, extent, CELL), point) - 1


def at(root, x, y):
    """Look up a world point in its half-open cell. Raw starts southwest, unlike a height image."""
    col, row = _index(x, X), _index(y, Y)
    cells = _decode(_grid(root).text)
    return OWNERS.get(int(cells[row, col]) & MASK)
