"""Inspect the CH container and compare possible checks across stock layers."""

import struct
import zlib

from . import identity

HEADER = struct.Struct("<9I")
PAIR = struct.Struct("<2I")
ALL = 0xFFFFFFFF


def _checks(data, payload):
    check = HEADER.unpack_from(data)[2]
    for name, source in [("raw", payload), ("stored", data[36:])]:
        for start in [0, 4, 8, 12, 16, 20, 24, 28, 32, 36]:
            for filler in [b"", bytes(4), b"\xff" * 4] if start <= PAIR.size else [b""]:
                prefix = data[start:8] + filler + data[max(start, 12) : 36]
                for init in [0, ALL]:
                    pre = zlib.crc32(prefix, init)
                    crc = zlib.crc32(source, pre)
                    if crc in (check, check ^ ALL):
                        yield name, start, filler.hex(), init, crc ^ check


def _sections(data):
    offset = 0
    while offset + 8 <= len(data):
        tag, size = PAIR.unpack_from(data, offset)
        if size >> 31:
            size &= 0x7FFFFFFF
        yield tag, size, data[offset + 8 : offset + 8 + min(32, size)].hex()
        offset += 8 + size


def trace(path):
    """Test candidate checksums and inspect apparent binary chunk boundaries."""
    data = path.read_bytes()
    fields = HEADER.unpack_from(data)
    first = data[36 : 36 + fields[4]]
    payload = zlib.decompressobj().decompress(first, 32 << 20) if fields[1] & 1 else first
    return dict(
        name=path.name,
        **identity(data),
        stored=len(first),
        plain=len(payload),
        check=hex(fields[2]),
        matches=list(_checks(data, payload)),
        chunks=list(_sections(payload))[:8],
        end=payload[-16:].hex(),
    )
