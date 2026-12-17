"""Lossless SOB object coordinates and declared region bits, not build permissions."""

import re
from binascii import unhexlify
from hashlib import sha256

import numpy as np

from tools.maps.editor import parse_sob
from tools.twwf.validation import integer, number, one, require, text, unique

AXES = "xyz"
VECTOR = re.compile(rb"<Vector3>([^<]*)</Vector3>")
WORD = np.dtype("<u8")


def declarations(root):
    """Map unique region names to declared bit positions."""
    pairs = []
    for node in root.findall('.//Chunk[@Name="TERRAIN_REGION_INSTANCE_CHUNK"]'):
        name = text(node, 'Chunk[@Name="TERRAIN_REGION_INSTANCE_NAME"]/String')
        bit = int(text(node, './/MicroChunk[@Name="TERRAIN_REGION_INSTANCE_BITINDEX_MC"]/Int32'))
        pairs.append((name, integer(bit, 0, WORD.itemsize * 8 - 1)))
    require(len(set(dict(pairs).values())) == len(pairs), "duplicate region name or bit")
    return unique(pairs)


def _locations(root):
    for item in root.findall('.//Chunk[@Name="125"]'):
        key = int(text(item, 'Chunk[@Name="126"]/MicroChunk[@Name="GameModeClass::MAP_OBJECT_EDITOR_ID_MICROCHUNK"]/*'))
        field = one(item, 'Chunk[@Name="141"]/Chunk/MicroChunk[@Name="POSITION_DATAPACK_CHUNK"]/Vector3')
        yield key, field


class Objects:
    """Rebuild literal vectors and region bytes between immutable unknown spans."""

    def __init__(self, path, data):
        """Associate parsed objects and region cells with literal source spans."""
        self.path = path
        self.data = data
        self.root, self.doc = parse_sob(path, data)
        self.slots = declarations(self.root)
        require(list(self.slots) == self.doc["regions"], "unexpected region declarations")
        self.locations = unique(_locations(self.root))
        self.spans = {}
        for node, m in zip(self.root.iter("Vector3"), VECTOR.finditer(data), strict=True):
            require(not len(node) and node.text == m[1].decode("ascii"), "unsupported vector encoding")
            self.spans[node] = m.span(1)
        grid = self.doc["region_grid"]
        require(grid is not None, "expected region grid")
        raw = one(self.root, './/Chunk[@Name="TERRAIN_REGION_BITS_DATA_64_CHUNK"]/Raw')
        require(not len(raw) and raw.text is not None, "expected region bytes")
        start = data.index(b"<Raw>") + len(b"<Raw>")
        end = start + len(raw.text)
        require(data.count(b"<Raw>") == 1 and data[start:end] == raw.text.encode(), "unsupported Raw layout")
        self.cells = np.frombuffer(unhexlify(raw.text), dtype=WORD).reshape(grid["rows"], grid["columns"])
        self.raw = raw
        self.spans[raw] = (start, end)

    def serialize(self):
        """Copy unknown chunks literally. Check that decoded bytes use a single hex case."""
        parts = []
        cursor = 0
        for node, (start, end) in sorted(self.spans.items(), key=lambda item: item[1]):
            parts.append(self.data[cursor:start])
            if node is self.raw:
                value = self.cells.tobytes().hex()
                if self.raw.text.isupper():
                    value = value.upper()
            else:
                value = node.text
            require(value.encode() == self.data[start:end], "unsupported mixed encoding or changed tree")
            parts.append(value.encode())
            cursor = end
        return b"".join([*parts, self.data[cursor:]])

    def bounds(self, bounds):
        """Reframe using exactly two literal vectors. Reparse and check all other fields."""
        raw = self.serialize()
        changes = []
        for key, (x, y) in zip(("MIN", "MAX"), bounds, strict=True):
            node = one(self.root, f'./Chunk/MicroChunk[@Name="GameModeClass::MAP_{key}_BOUNDS_CHUNK"]/Vector3')
            require(node.text.split()[-1] == "0.000000", "unexpected bounds height")
            left, right = self.spans[node]
            changes.append((left, right, f"{x:.6f} {y:.6f} 0.000000".encode()))
        for left, right, new in sorted(changes, reverse=True):
            raw = raw[:left] + new + raw[right:]
        updated = Objects(self.path, raw)
        require(
            updated.doc == {**self.doc, "sha256": sha256(raw).hexdigest(), "bounds": [list(pair) for pair in bounds]},
            "changed objects",
        )
        return updated.serialize()

    def move(self, key, axis, value):
        """Change one world coordinate on a leaf. Never detach a child from a spawner."""
        require(integer(key, 0, 2**31 - 1) in self.locations, "unknown top-level object")
        require(axis in tuple(AXES), "expected x, y or z")
        target = f"{self.path.name}#{key}"
        require(all(item["parent"] != target for item in self.doc["objects"]), "spawner has children")
        pos = AXES.index(axis)
        old = self.locations[key]
        tokens = list(re.finditer(r"\S+", old.text))
        require(len(tokens) == len(AXES), "invalid coordinate vector")
        token = tokens[pos]
        new = f"{number(value, -1e9, 1e9):.6f}"
        require(float(new) != float(token[0]), "coordinate unchanged")
        if axis != "z":
            low, high = self.doc["bounds"]
            number(float(new), low[pos], high[pos])
        left = self.spans[old][0]
        blob = self.serialize()
        result = blob[: left + token.start()] + new.encode() + blob[left + token.end() :]
        updated = Objects(self.path, result)
        require(
            updated.serialize() == result and updated.locations[key].text.split()[pos] == new, "coordinate readback"
        )
        return result

    def clear(self, name, column, row):
        """Erase one declared swatch at a raster address; never assign overlapping territory."""
        height, width = self.cells.shape
        y = integer(row, 0, height - 1)
        x = integer(column, 0, width - 1)
        require(name in self.slots, "unknown region")
        mask = 1 << self.slots[name]
        original = int(self.cells[y, x])
        require(original & mask, "region not present")
        cells = self.cells.copy()
        cells[y, x] = original ^ mask
        return self.regions(cells)

    def regions(self, cells):
        """Serialize bit removals only, without changing any undeclared field."""
        require(
            isinstance(cells, np.ndarray) and cells.dtype == WORD and cells.shape == self.cells.shape, "bad region grid"
        )
        edits = self.cells ^ cells
        mask = np.uint64(sum(1 << bit for bit in self.slots.values()))
        require(not (edits & ~mask).any() and not (edits & cells).any(), "only declared bit removals")
        raw = cells.tobytes().hex()
        if self.raw.text.isupper():
            raw = raw.upper()
        start, end = self.spans[self.raw]
        data = self.serialize()
        result = data[:start] + raw.encode() + data[end:]
        updated = Objects(self.path, result)
        require(updated.serialize() == result and np.array_equal(updated.cells, cells), "region readback")
        return result
