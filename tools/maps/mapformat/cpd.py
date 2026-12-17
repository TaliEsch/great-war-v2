"""Lossless CPD movement raster. Isolated movement and MapSpawnZone transitions."""

import struct

import numpy as np

from tools.twwf.validation import require

from . import ch, identity

META = struct.Struct("<9IfIf")
MOVEMENT = 4
RESERVE = 2
RESERVE_LANE = 2
CELL_SIZE = 40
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

    def _build(self, records):
        a = ch.PAIR.pack(4, records.nbytes) + records.tobytes()
        b = ch.PAIR.pack(3, self.secondary.nbytes) + self.secondary.tobytes()
        return ch.encode(_metadata(*self.movement.shape) + a + b, ch.PACKED)

    def serialize(self):
        """Reconstruct the directory, metadata, records and compression from decoded fields."""
        return self._build(self.primary)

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
        changed = self._build(records)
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
