"""Lossless CPD movement raster. Isolated movement and MapSpawnZone transitions."""

import struct

import numpy as np

from tools.twwf.validation import require

from . import ch, identity

META = struct.Struct("<9IfIf")
MOVEMENT = 4
BRUSH = 32
PIT = 64
OUTSIDE = 8
RESERVE = 2
RESERVE_LANE = 2
CELL_SIZE = 40
LEGACY_TAG = 2
PRIMARY = 9
SECONDARY = 5


def _metadata(columns, rows):
    return META.pack(
        0, 0x80000003, 1, 32, 0x22050033, rows, 0x22050133, columns, 0x24050233, CELL_SIZE, 0x24050333, CELL_SIZE
    )


def _section(raw, offset, tag, shape):
    size = shape[0] * shape[1] * shape[2]
    require(ch.PAIR.unpack_from(raw, offset) == (tag, size), "unexpected CPD section")
    start = offset + ch.PAIR.size
    return np.frombuffer(raw, "u1", size, start).reshape(shape), start + size


def inherited(data, shape):
    """Read the legacy five-byte stock grid for movement and context only; never repack it."""
    raw = ch.decode(data, ch.PACKED)
    require(raw[: META.size] == _metadata(*shape), "inherited CPD metadata")
    primary, offset = _section(raw, META.size, LEGACY_TAG, (*shape, 5))
    _, end = _section(raw, offset, 3, (*shape, SECONDARY))
    require(end == len(raw), "extra inherited CPD data")
    return primary


def stock_grid(data, shape):
    """Read a shared stock CPD in either known primary format, without converting it."""
    raw = ch.decode(data, ch.PACKED)
    require(len(raw) >= META.size + ch.PAIR.size, "short CPD section")
    tag, _ = ch.PAIR.unpack_from(raw, META.size)
    if tag == LEGACY_TAG:
        return inherited(data, shape)
    grid = Passability(data).primary
    require(grid.shape[:2] == shape, "stock CPD dimensions")
    return grid


class Passability:
    """Read-only X-major views of the two CPD record sets."""

    def __init__(self, data):
        """Validate CH integrity, dimensions, cell spacing and both exact strides."""
        raw = ch.decode(data, ch.PACKED)
        require(len(raw) >= META.size, "short CPD header")
        fields = META.unpack_from(raw)
        x, y = fields[7], fields[5]
        require(
            x and y and len(raw) == META.size + 2 * ch.PAIR.size + x * y * (PRIMARY + SECONDARY),
            "invalid CPD dimensions",
        )
        require(raw[: META.size] == _metadata(x, y), "unsupported CPD metadata")
        self.primary, offset = _section(raw, META.size, 4, (x, y, PRIMARY))
        self.secondary, _ = _section(raw, offset, 3, (x, y, SECONDARY))
        self.movement = self.primary[:, :, 1]

    def _build(self, records, secondary):
        a = ch.PAIR.pack(4, records.nbytes) + records.tobytes()
        b = ch.PAIR.pack(3, secondary.nbytes) + secondary.tobytes()
        return ch.encode(_metadata(*self.movement.shape) + a + b, ch.PACKED)

    def serialize(self):
        """Reconstruct the directory, metadata, records and compression from decoded fields."""
        return self._build(self.primary, self.secondary)

    @property
    def elevations(self):
        """Return secondary float32 elevations [y,x], aligned with TED rows."""
        return self.secondary[:, :, 1:].view("<f4")[:, :, 0].T

    def with_elevations(self, z):
        """Replace only the secondary float32s, preserving every other lane. No navigation update."""
        require(
            isinstance(z, np.ndarray)
            and z.dtype == np.dtype("<f4")
            and z.shape == self.elevations.shape
            and np.isfinite(z).all(),
            "invalid CPD elevation grid",
        )
        records = self.secondary.copy()
        records[:, :, 1:].view("<f4")[:, :, 0] = z.T
        return self._replace_secondary(records)

    def lower_ulp(self, x, y):
        """Mark one secondary elevation by a float32 step; do not touch movement or reserve."""
        w, h = self.movement.shape
        require(type(x) is int and type(y) is int and 0 <= x < w and 0 <= y < h, "bad CPD cell")
        records = self.secondary.copy()
        z = records[x, y, 1:].view("<f4")
        require(np.isfinite(z[0]) and z[0] > np.finfo("f4").min, "invalid CPD elevation")
        z[0] = np.nextafter(z[0], np.float32(-np.inf))
        return self._replace_secondary(records)

    def _replace_secondary(self, records):
        changed = self._build(self.primary, records)
        check = Passability(changed)
        require(
            np.array_equal(check.primary, self.primary) and np.array_equal(check.secondary, records),
            "CPD elevation readback",
        )
        return changed

    def paint(self, x0, y0, x1, y1):
        """Paint movement 0 to 4 on a half-open index rectangle without modifying this instance."""
        return self._paint((x0, y0, x1, y1), 1, MOVEMENT)

    def reserve(self, x0, y0, x1, y1):
        """Paint the observed MapSpawnZone transition on a clear half-open rectangle."""
        return self._paint((x0, y0, x1, y1), RESERVE_LANE, RESERVE)

    def _paint(self, bounds, lane, value):
        x0, y0, x1, y1 = bounds
        columns, rows = self.movement.shape
        require(
            all(type(i) is int for i in bounds) and 0 <= x0 < x1 <= columns and 0 <= y0 < y1 <= rows,
            "bad CPD rectangle",
        )
        require(not self.movement[x0:x1, y0:y1].any(), "expected zero movement")
        if lane == RESERVE_LANE:
            require(not self.primary[x0:x1, y0:y1, lane].any(), "expected clear reserve lane")
        records = self.primary.copy()
        records[x0:x1, y0:y1, lane] = value
        return self._primary(records)

    def blank(self):
        """Create a new empty map on this perimeter, with no donor obstacles or site flags."""
        records = self.primary.copy()
        records[:, :, 1] &= OUTSIDE
        records[:, :, 2:] = 0
        return self._primary(records)

    def shorter_rear(self, top):
        """Set the template wall before painting. The editor includes both boundary rows."""
        rows = self.movement.shape[1]
        end, remainder = divmod(top, CELL_SIZE)
        require(not remainder and rows % 2 == 0 and 0 < end < rows // 2, "unaligned rear")
        half = rows // 2
        inside = (self.movement & OUTSIDE) == 0
        x, y = inside.nonzero()
        require(len(y) and y.min() + y.max() == rows, "asymmetric rear")
        require(len(y) == (np.ptp(x) + 1) * (np.ptp(y) + 1), "irregular template")
        require(half + end < y.max(), "expected a shorter rear")
        records = self.primary.copy()
        records[:, np.abs(np.arange(rows) - half) > end, 1] = OUTSIDE
        return self._primary(records)

    def ground(self, movement, brush, ring):
        """Apply south-first movement, context and MapSpawnZone masks to a dry movement layer."""
        require(
            all(isinstance(a, np.ndarray) and a.shape == self.movement.T.shape for a in (movement, brush, ring)),
            "ground size",
        )
        require(movement.dtype == brush.dtype == np.uint8 and ring.dtype == bool, "ground type")
        require(
            not self.primary[:, :, 2:4].any() and np.isin(self.movement, [0, OUTSIDE]).all(), "expected clear ground"
        )
        require(not ((self.movement.T != 0) & (ring | (movement != 0))).any(), "ground outside boundary")
        require(
            not (movement[ring] & (MOVEMENT | PIT)).any()
            and np.isin(movement, [0, MOVEMENT, BRUSH, BRUSH | MOVEMENT, PIT]).all(),
            "invalid ground",
        )
        require(np.array_equal((movement & BRUSH) != 0, brush != 0), "brush context mismatch")
        records = self.primary.copy()
        records[:, :, 1] |= movement.T
        records[:, :, RESERVE_LANE] = ring.T * RESERVE
        records[:, :, 3] = brush.T
        return self._primary(records)

    def _primary(self, records):
        changed = self._build(records, self.secondary)
        check = Passability(changed)
        require(
            np.array_equal(check.primary, records) and np.array_equal(check.secondary, self.secondary), "CPD readback"
        )
        return changed


def inspect_cpd(path):
    """Check canonical reconstruction and summarize movement values by count."""
    data = path.read_bytes()
    layer = Passability(data)
    require(layer.serialize() == data, "CPD byte mismatch")
    values, counts = np.unique(layer.movement, return_counts=True)
    return dict(
        file=str(path),
        **identity(data),
        roundtrip=True,
        shape=layer.movement.shape,
        movement=dict(zip(values.tolist(), counts.tolist(), strict=True)),
    )
