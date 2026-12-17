"""Lossless stored CH navigation meshes, restricted to the observed v7 triangle layout."""

import struct
from collections import Counter
from dataclasses import dataclass, replace
from math import ceil, isfinite

from tools.twwf.validation import require, unique

from . import ch, identity

META = struct.Struct("<HIH3fH3fHfHfHB")
SLOT = struct.Struct("<HI")
HEADER = struct.Struct("<15I10f")
VERTEX = struct.Struct("<3f")
POLY = struct.Struct("<I7HBBII")  # firstLink, vertices[3], neighbours[3], flags, count, area/type, two extra words
KEY_LENGTH = 3
FLAGS = 7
TRIANGLE = 3
AUX = dict(links=12, details=12, extra_vertices=12, triangles=4, bounds=16, connections=36)


def _chunk(data, offset, tag, pair=ch.PAIR):
    require(offset + pair.size <= len(data), "short GPD section header")
    actual, n = pair.unpack_from(data, offset)
    start = offset + pair.size
    require(actual == tag and n <= len(data) - start, "unexpected GPD section")
    return data[start : start + n], start + n


def _pack(tag, body, pair=ch.PAIR):
    return pair.pack(tag, len(body)) + body


@dataclass(frozen=True)
class Tile:
    """One occupied slot. Retain section bytes where the game-specific layout is uncertain."""

    header: tuple
    vertices: tuple
    polygons: tuple
    auxiliary: tuple

    @property
    def key(self):
        """Integer tile X, Y and layer, independent of allocation order."""
        return self.header[2:5]

    @classmethod
    def read(cls, data):
        """Check section boundaries before interpreting indices."""
        require(len(data) >= HEADER.size, "short GPD tile")
        h = HEADER.unpack_from(data)
        require(h[:2] == (0x444E4156, 7) and all(map(isfinite, h[15:])), "unsupported navigation tile")
        end = HEADER.size + h[7] * VERTEX.size
        start = end + h[6] * POLY.size
        sizes = [n * stride for n, stride in zip(h[8:14], AUX.values(), strict=True)]
        require(h[6] and start + sum(sizes) == len(data), "wrong navigation tile size")
        vertices = tuple(VERTEX.iter_unpack(data[HEADER.size : end]))
        require(all(isfinite(v) for point in vertices for v in point), "invalid vertex")
        polygons = tuple(POLY.iter_unpack(data[end:start]))
        for poly in polygons:
            require(poly[8] == TRIANGLE and max(poly[1:4]) < len(vertices), "invalid GPD triangle")
        parts = []
        for size in sizes:
            parts.append(data[start : start + size])
            start += size
        return cls(h, vertices, polygons, tuple(parts))

    def serialize(self):
        """Rebuild the header, vertices and polygon records; retain auxiliary sections."""
        return b"".join(
            [
                HEADER.pack(*self.header),
                *(VERTEX.pack(*point) for point in self.vertices),
                *(POLY.pack(*poly) for poly in self.polygons),
                *self.auxiliary,
            ]
        )

    def signed_zero(self, index):
        """Mark a positive-zero elevation without changing its numeric value."""
        require(type(index) is int and 0 <= index < len(self.vertices), "bad vertex index")
        vertices = list(self.vertices)
        x, z, y = vertices[index]
        require(struct.pack("<f", z) == bytes(4), "expected positive zero")
        vertices[index] = (x, -0.0, y)
        return replace(self, vertices=tuple(vertices))

    def clear(self, index):
        """Clear flag 1 on a single triangle; make no change to connectivity."""
        require(type(index) is int and 0 <= index < len(self.polygons), "bad triangle index")
        records = list(self.polygons)
        fields = list(records[index])
        require(fields[FLAGS] == 1, "expected flag 1")
        fields[FLAGS] = 0
        records[index] = tuple(fields)
        return replace(self, polygons=tuple(records))


@dataclass(frozen=True)
class Mesh:
    """One metadata record followed by its slot table, including empty slots."""

    meta: tuple
    slots: tuple

    @classmethod
    def read(cls, metadata, body):
        """Validate the grid and reject duplicate tiles."""
        require(len(metadata) == META.size, "wrong GPD metadata size")
        m = META.unpack(metadata)
        require(
            (m[0], m[2], m[6], m[10], m[12], m[14]) == (1045, 3095, 3096, 1049, 1050, 283) and all(map(isfinite, m)),
            "unsupported GPD metadata",
        )
        require(min(m[7], m[9], m[11], m[13]) > 0, "invalid GPD extent")
        nx, ny = ceil(m[7] / m[11]), ceil(m[9] / m[13])
        require(nx * ny <= len(body) // SLOT.size, "short GPD table")
        slots = []
        offset = 0
        seen = set()
        for _ in range(nx * ny):
            data, offset = _chunk(body, offset, 0x41D, SLOT)
            tile = Tile.read(data) if data else None
            if tile:
                x, y, _ = tile.key
                require(x < nx and y < ny and tile.key not in seen, "invalid GPD tile key")
                seen.add(tile.key)
            slots.append(tile)
        require(offset == len(body), "trailing GPD slots")
        return cls(m, tuple(slots))

    def serialize(self):
        """Reconstruct both sections in original order."""
        body = b"".join(_pack(0x41D, tile.serialize() if tile else b"", SLOT) for tile in self.slots)
        return _pack(22, META.pack(*self.meta)) + _pack(28, body)


def _meshes(data):
    offset = 0
    while offset < len(data):
        meta, offset = _chunk(data, offset, 22)
        body, offset = _chunk(data, offset, 28)
        mesh = Mesh.read(meta, body)
        yield mesh.meta[1], mesh


class Navigation:
    """Decode every occupied tile and validate the inverse before allowing edits."""

    def __init__(self, data):
        """Require the stored CH variant and distinct mesh IDs."""
        self.meshes = unique(_meshes(ch.decode(data, ch.STORED)))
        require(self.serialize() == data, "GPD byte mismatch")

    def serialize(self):
        """Rebuild all meshes and CH integrity."""
        return ch.encode(b"".join(mesh.serialize() for mesh in self.meshes.values()), ch.STORED)

    def clear(self, mesh_id, key, index):
        """Return a new GPD for a single triangle-flag experiment, not a CPD rebake."""
        return self._edit(mesh_id, key, Tile.clear, index)

    def signed_zero(self, mesh_id, key, index):
        """Mark one vertex for a carriage test, checking stored bits rather than float equality."""
        return self._edit(mesh_id, key, Tile.signed_zero, index)

    def _edit(self, mesh_id, key, edit, index):
        require(type(mesh_id) is int and mesh_id in self.meshes, "unknown mesh")
        mesh = self.meshes[mesh_id]
        require(
            isinstance(key, tuple) and len(key) == KEY_LENGTH and all(type(i) is int for i in key), "invalid tile key"
        )
        slots = list(mesh.slots)
        position = next((i for i, tile in enumerate(slots) if tile and tile.key == key), None)
        require(position is not None, "unknown tile")
        slots[position] = edit(slots[position], index)
        edited = replace(mesh, slots=tuple(slots))
        body = b"".join((edited if original is mesh else original).serialize() for original in self.meshes.values())
        changed = ch.encode(body, ch.STORED)
        check = Navigation(changed).meshes
        require(
            check == {**self.meshes, mesh_id: edited}
            and check[mesh_id].slots[position].serialize() == slots[position].serialize(),
            "GPD readback",
        )
        return changed


def _summary(mesh):
    tiles = list(filter(None, mesh.slots))
    polygons = Counter(p[FLAGS:] for tile in tiles for p in tile.polygons)
    return dict(
        slots=len(mesh.slots),
        occupied=len(tiles),
        polygons=polygons.most_common(),
        origin=mesh.meta[3:6],
        extent=mesh.meta[7:10],
        spacing=mesh.meta[11:14:2],
    )


def inspect_gpd(path):
    """Summarize each mesh, including flag, vertex count, area/type and trailing words."""
    data = path.read_bytes()
    layer = Navigation(data)
    return dict(
        file=str(path), **identity(data), roundtrip=True, meshes={i: _summary(m) for i, m in layer.meshes.items()}
    )
