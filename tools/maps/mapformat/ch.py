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


MAGIC = 0x01024843
PACKED = 0xFFFFFF21
STORED = 0xFFFFFF00
SOB = 0xFFFFFF01
DIRECTORY = struct.Struct("<4I")


def encode(plain, flags):
    """Construct a single-part CH with a body-first, directory-last CRC32."""
    require(flags in (PACKED, STORED, SOB) and 0 < len(plain) <= MAX_PLAIN, "unsupported CH output")
    part = zlib.compress(plain) if flags & 1 else plain
    directory = DIRECTORY.pack(8, len(part), 0, 0)
    check = zlib.crc32(directory, zlib.crc32(part))
    return struct.pack("<3I", MAGIC, flags, check) + directory + bytes(8) + part


def decode(data, flags):
    """Accept only a complete canonical single-part stream with a valid directory and CRC."""
    require(len(data) >= HEADER.size, "short CH header")
    magic, mode, check, offset, size, *reserved = HEADER.unpack_from(data)
    require(magic == MAGIC and mode == flags and offset == PAIR.size and not any(reserved), "unexpected CH header")
    require(size == len(data) - HEADER.size and 0 < size <= MAX_PLAIN + 65536, "unexpected CH length")
    require(zlib.crc32(data[12:28], zlib.crc32(memoryview(data)[HEADER.size :])) == check, "CH checksum mismatch")
    plain = first_part(data)[2]
    require(encode(plain, flags) == data, "noncanonical CH stream")
    return plain
