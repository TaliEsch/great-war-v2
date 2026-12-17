"""Inspect the CH container and compare possible checks across stock layers."""

import struct
import zlib
from itertools import islice

from tools.twwf.validation import require

from . import identity

HEADER = struct.Struct("<9I")
PAIR = struct.Struct("<2I")
ALL = 0xFFFFFFFF
MAX_PLAIN = 32 << 20


def first_part(data):
    """Bound the first stored part and distinguish a sync flush from an entire stream."""
    require(len(data) >= HEADER.size, "short CH header")
    fields = HEADER.unpack_from(data)
    size = fields[4]
    require(0 < size <= len(data) - HEADER.size, "invalid first CH part size")
    part = data[HEADER.size : HEADER.size + size]
    if not fields[1] & 1:
        return fields, part, part
    stream = zlib.decompressobj()
    try:
        plain = stream.decompress(part, MAX_PLAIN + 1)
    except zlib.error as error:
        raise ValueError("invalid CH zlib stream") from error
    require(len(plain) <= MAX_PLAIN and not stream.unconsumed_tail, "CH probe expansion limit")
    require(
        not stream.unused_data and (stream.eof or part.endswith(b"\x00\x00\xff\xff")), "unexpected CH stream boundary"
    )
    return fields, part, plain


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
        if size > len(data) - offset - PAIR.size:
            return  # Only report complete candidate sections in this part.
        yield tag, size, data[offset + 8 : offset + 8 + min(32, size)].hex()
        offset += 8 + size


def trace(path):
    """Test candidate checksums and inspect apparent binary chunk boundaries."""
    data = path.read_bytes()
    fields, first, payload = first_part(data)
    return dict(
        name=path.name,
        **identity(data),
        stored=len(first),
        plain=len(payload),
        check=hex(fields[2]),
        matches=list(_checks(data, payload)),
        chunks=list(islice(_sections(payload), 8)),
        end=payload[-16:].hex(),
    )
