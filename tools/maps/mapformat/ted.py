"""Lossless TED terrain rasters indexed [y,x] with y increasing northward."""

import struct
from collections import Counter
from collections.abc import Mapping
from types import MappingProxyType

import numpy as np

from tools.twwf.validation import integer, require

from . import identity, ted_container, ted_content
from .cpd import CELL_SIZE

STEP = 0.048828125
BASE = 36
HEIGHT = 820
COLOR = 822
MATERIAL = 823
SURFACE = 824
HEADER = 819
PLANES = {
    BASE: (HEIGHT, 821, COLOR, MATERIAL, SURFACE, 825),
    37: (HEIGHT, 821, SURFACE),
    38: (HEIGHT, 821),
    39: (HEIGHT, 821),
}
LAYOUT = struct.Struct("<HIHIHIHfHf")


def _shape(blocks, slots):
    require((0,) in blocks, "missing TED grid")
    info = ted_content.fields(blocks[0,][1])
    require(
        all(k in info and len(info[k]) == struct.calcsize("<I") for k in (0, 1, 4, 5, 49)), "missing TED dimensions"
    )
    w, h, count, materials = (int.from_bytes(info[k], "little") for k in (0, 1, 4, 5))
    require(
        w * h == count > 0 and struct.unpack("<f", info[49])[0] == CELL_SIZE and slots == materials,
        "invalid TED dimensions",
    )
    meta = LAYOUT.pack(1024, 1, 1025, w, 1026, h, 1027, CELL_SIZE, 1028, STEP)
    for plane in PLANES:
        require(blocks.get((plane, HEADER), (None, None))[1] == meta, "inconsistent TED grid")
    return h, w


def _read(blocks, shape):
    result = {}
    for plane, columns in PLANES.items():
        for tag in columns:
            key = plane, tag
            require(key in blocks, "missing TED layer")
            raw = blocks[key][1]
            dtype = np.dtype("<i2" if tag == HEIGHT else "u1")
            dims = (*shape, 4) if tag == COLOR else shape
            require(len(raw) == shape[0] * shape[1] * dtype.itemsize * (4 if tag == COLOR else 1), "bad TED layer size")
            result[key] = np.frombuffer(raw, dtype).reshape(dims)
    return result


class Terrain:
    """Read-only terrain layers, palette and scene inventory. Edits return independent files."""

    def __init__(self, data):
        """Validate the container, terrain geometry and every material index."""
        self._groups = ted_container.decode(data)
        self._blocks, self.palette, self.names = ted_content.index(self._groups)
        self.shape = _shape(self._blocks, len(self.palette))
        self.layers = MappingProxyType(_read(self._blocks, self.shape))
        self.heights = MappingProxyType({plane: self.layers[plane, HEIGHT] for plane in PLANES})
        self.bgra = self.layers[BASE, COLOR]
        self.material = self.layers[BASE, MATERIAL]
        require(int(self.material.max()) < len(self.palette), "bad TED material index")

    @property
    def groups(self):
        """Read-only payload and directory pairs in file order."""
        return tuple(self._groups)

    def serialize(self):
        """Rebuild all parsed rasters and compress both streams."""
        return self._build({})

    def _build(self, edits):
        groups = self._groups.copy()
        raw, toc = groups[1]
        payload = bytearray(raw)
        for key, layer in self.layers.items():
            pos, original = self._blocks[key]
            block = edits.get(key, layer).tobytes()
            require(len(block) == len(original), "TED raster resize")
            payload[pos : pos + len(block)] = block
        groups[1] = (bytes(payload), toc)
        data = ted_container.encode(groups)
        if edits:
            require(Terrain(data)._groups == groups, "TED edit drift")
        return data

    def _bounds(self, x, y):
        h, w = self.shape
        require(type(x) is int and type(y) is int and 0 <= x < w and 0 <= y < h, "bad TED cell")

    def bump(self, plane, x, y):
        """Increase one signed height by one encoded unit, without propagating to derived grids."""
        self._bounds(x, y)
        require(type(plane) is int and plane in PLANES, "unknown TED plane")
        z = self.heights[plane].copy()
        require(z[y, x] < np.iinfo(z.dtype).max, "TED height overflow")
        z[y, x] += 1
        return self._build({(plane, HEIGHT): z})

    def with_elevation_grids(self, grids):
        """Encode selected world-height grids in stored row order; never infer other planes."""
        require(isinstance(grids, Mapping) and grids, "expected TED elevation grids")
        changes = {}
        limits = np.iinfo("<i2")
        for plane, z in grids.items():
            require(type(plane) is int and plane in PLANES, "unknown TED plane")
            require(
                type(z) is np.ndarray and z.shape == self.shape and z.dtype.kind in "iuf",
                "invalid TED elevation grid",
            )
            require(
                np.isfinite(z).all() and float(z.min()) >= limits.min * STEP and float(z.max()) <= limits.max * STEP,
                "invalid TED elevation grid",
            )
            changes[plane, HEIGHT] = np.trunc(z.astype(np.float64) / STEP).astype("<i2")
        return self._build(changes)

    def with_heights(self, donor):
        """Copy only the four 820 grids from another same-sized TED. No derived updates."""
        require(isinstance(donor, Terrain) and donor.shape == self.shape, "different TED shapes")
        return self._build({(p, HEIGHT): z for p, z in donor.heights.items()})

    def with_masks(self, masks):
        """Replace only complete tag 821 rasters on the four terrain planes."""
        require(set(masks) == set(PLANES), "missing terrain mask")
        for plane, mask in masks.items():
            layer = self.layers[plane, 821]
            require(mask.shape == layer.shape and mask.dtype == layer.dtype, "invalid terrain mask")
        return self._build({(plane, 821): mask for plane, mask in masks.items()})

    def with_shared_end(self, donor, *, rim, shift, resume):
        """Copy the full northern overlap south; taper the height correction only on new ground."""
        require(isinstance(donor, Terrain) and donor.shape == self.shape, "different TED shapes")
        require(donor.palette == self.palette, "different TED palettes")
        rows = self.shape[0]
        integer(rim, 0, rows // 2)
        integer(shift, 1, rows - 2 * rim - 1)
        stop = rows - rim - shift
        integer(resume, stop + 1, rows - rim - 1)
        # Keep the authored relief at resume. Copying the last row without a runout
        # leaves a cliff where the old blend began inside the playable defender strip.
        weight = np.arange(resume - stop, 0, -1)[:, None]
        changes = {}
        for key, old in donor.layers.items():
            base = self.layers[key]
            new = base.copy()
            new[rim:stop] = old[rim + shift : rows - rim]
            if key[1] == HEIGHT:
                delta = new[stop - 1].astype(np.int64) - base[stop - 1]
                adjusted = base[stop:resume] + np.rint(delta * weight / (resume - stop + 1))
                limits = np.iinfo(new.dtype)
                require(adjusted.min() >= limits.min and adjusted.max() <= limits.max, "join height overflow")
                new[stop:resume] = adjusted
            changes[key] = new
        return self._build(changes)

    def reframe(self, *, offset, seam, resume):
        """Advance a complete end in whole cells; resample only the joining slope beyond it."""
        rows = self.shape[0]
        integer(seam, 1, rows - 2)
        integer(resume, seam + 1, rows - 1)
        integer(offset, 1, resume - seam - 1)
        # Destination rows up to the seam map to exact source cells. Far landmarks
        # keep their world coordinates. Never interpolate a palette index or a mask.
        source = np.arange(rows) + np.interp(np.arange(rows), [seam, resume], [offset, 0])
        near = np.rint(source).astype(int)
        lower = np.floor(source).astype(int)
        weight = (source - lower)[:, None]
        edits = {}
        for key, layer in self.layers.items():
            if key[1] == HEIGHT:
                upper = np.ceil(source).astype(int)
                edges = layer[lower] * (1 - weight) + layer[upper] * weight
                edits[key] = np.rint(edges).astype(layer.dtype)
            else:
                edits[key] = layer[near]
        return self._build(edits)

    def texture(self, x, y, index):
        """Set a single palette index without changing the observed surface type."""
        self._bounds(x, y)
        require(
            type(index) is int and 0 <= index < len(self.palette) and index <= np.iinfo(np.uint8).max,
            "bad TED palette index",
        )
        raster = self.material.copy()
        raster[y, x] = index
        return self.textures(raster)

    def textures(self, raster):
        """Repaint a uint8 material grid only where palette and surface rasters agree."""
        require(
            isinstance(raster, np.ndarray) and raster.dtype == np.uint8 and raster.shape == self.shape,
            "bad TED texture grid",
        )
        require(int(raster.max()) < len(self.palette), "bad TED palette index")
        changed = raster != self.material
        surfaces = np.array([m.surface for m in self.palette])
        expected = surfaces[raster[changed]]
        require(np.array_equal(expected, surfaces[self.material[changed]]), "different TED surface type")
        for (_, tag), grid in self.layers.items():
            if tag == SURFACE:
                require(np.array_equal(expected, grid[changed]), "ambiguous TED surface")
        return self._build({(BASE, MATERIAL): raster})

    def tint(self, x, y, r, g, b):
        """Set one RGB vertex colour, preserving alpha."""
        self._bounds(x, y)
        require(all(type(c) is int and 0 <= c <= np.iinfo(np.uint8).max for c in (r, g, b)), "bad TED colour")
        rgb = self.bgra[:, :, 2::-1].copy()
        rgb[y, x] = (r, g, b)
        return self.colour(rgb)

    def colour(self, rgb):
        """Set the RGB raster in stored row order, leaving alpha and all other fields alone."""
        require(
            isinstance(rgb, np.ndarray) and rgb.dtype == np.uint8 and rgb.shape == (*self.shape, 3), "bad TED RGB grid"
        )
        bgra = self.bgra.copy()
        bgra[:, :, 2::-1] = rgb
        return self._build({(BASE, COLOR): bgra})


def probe_ted(path):
    """Verify exact recovery; report rasters and texture references, never raw assets."""
    data = path.read_bytes()
    layer = Terrain(data)
    require(layer.serialize() == data, "TED round-trip mismatch")
    return dict(
        file=str(path),
        **identity(data),
        shape=layer.shape,
        roundtrip=True,
        groups=[(len(a), len(b)) for a, b in layer.groups],
        layers={
            f"{p}:{k}": dict(**identity(a.tobytes()), low=int(a.min()), high=int(a.max()))
            for (p, k), a in layer.layers.items()
        },
        palette=[dict(diffuse=m.diffuse, bump=m.bump, specular=m.specular, surface=m.surface) for m in layer.palette],
        usage=dict(Counter(layer.material.tobytes())),
        surface_mismatch=surface_mismatch(layer),
        names={k: dict(Counter(v)) for k, v in layer.names.items()},
    )


def surface_mismatch(layer):
    """Count disagreements between the palette field and candidate surface rasters."""
    expected = np.array([m.surface for m in layer.palette])[layer.material]
    return {p: int(np.count_nonzero(grid != expected)) for (p, t), grid in layer.layers.items() if t == SURFACE}
