"""Identify candidate CH coverage and checksum families without emitting edits."""

import ctypes
import hashlib
import zlib

import numpy as np

from .ch import ALL, HEADER, PAIR, first_part
from .cpd import META

RECORDS_START = META.size + PAIR.size


def _crc(data, polynomial):
    table = np.arange(256, dtype="u4")
    for _ in range(8):
        table = (table >> 1) ^ ((table & 1) * np.uint32(polynomial))
    lut = table.tolist()
    value = ALL
    for byte in data:
        value = (value >> 8) ^ lut[(byte ^ value) & 255]
    return value ^ ALL


def _hashes(data):
    yield "crc", zlib.crc32(data)
    yield "adler", zlib.adler32(data)
    yield "crc32c", _crc(data, 0x82F63B78)
    reverse = bytes(int(f"{v:08b}"[::-1], 2) for v in range(256))
    big = zlib.crc32(data.translate(reverse))
    yield "bzip", int(f"{big:032b}"[::-1], 2)
    lib = ctypes.CDLL("libxxhash.so.0")
    for name in ("XXH32", "XXH64", "XXH3_64bits"):
        fn = getattr(lib, name)
        fn.restype = ctypes.c_uint32 if name == "XXH32" else ctypes.c_uint64
        seed = [] if name == "XXH3_64bits" else [fn.restype]
        fn.argtypes = [ctypes.c_char_p, ctypes.c_size_t, *seed]
        val = fn(data, len(data), *([0] if seed else []))
        yield name, val & ALL
        if name != "XXH32":
            yield name + "hi", val >> 32
    for name in ["md5", "sha1", "sha256"]:
        digest = hashlib.new(name, data).digest()
        for index, word in enumerate(np.frombuffer(digest, "<u4")):
            yield name + str(index), int(word)


def residuals(path):
    """A repeated residual at equal sizes suggests a missing fixed prefix or seed."""
    data = path.read_bytes()
    head, stored, plain = first_part(data)
    value = head[2]
    results = {}
    for name, source in [("raw", plain), ("stored", stored)]:
        if name == "stored" and plain == stored:
            continue
        for key, answer in _hashes(source):
            diff = answer ^ value
            if key in ("crc", "adler", "crc32c", "bzip", "XXH32") or diff in (0, ALL):
                results[name + "_" + key] = f"{diff:08x}"
    return dict(file=path.name, head=head, plain=len(plain), residuals=results)


def _slices(head):
    for start in range(0, len(head), 4):
        for end in range(start + 4, len(head) + 1, 4):
            yield (start, end), head[start:end]


def _prefixes(head):
    for filler in (b"", bytes(4), b"\xff" * 4):
        yield from _slices(head[:8] + filler + head[12:])
        yield from _slices(head[:8] + filler + head[12:16] + bytes(20))
    yield (0, 0), b""


def _coverage(fields, part, plain):
    yield "plain", plain
    yield "stored", part
    if fields[1] & 1:
        yield "deflate", part[2:-4]
        yield "stream", part[:-4]
    if len(plain) < RECORDS_START or not plain.startswith(PAIR.pack(0, 0x80000003)):
        return
    end = RECORDS_START + PAIR.unpack_from(plain, META.size)[1]
    if end + PAIR.size > len(plain):
        return
    p = plain[RECORDS_START:end]
    q = plain[end + PAIR.size :]
    for h in [plain[META.size : RECORDS_START], PAIR.pack(4, 0), b""]:
        for t in [plain[end : end + PAIR.size], PAIR.pack(3, 0), b""]:
            for meta in [plain[: META.size], plain[8 : META.size], plain[16 : META.size], b""]:
                yield f"{len(meta)}-{h.hex()}-{t.hex()}", meta + h + p + t + q
    yield "first", p
    yield "second", q


def ranges(path):
    """Test CRC of body with appended section directory slices."""
    data = path.read_bytes()
    fields, part, plain = first_part(data)
    value = fields[2]
    head = data[: HEADER.size]
    matches = []
    for name, body in _coverage(fields, part, plain):
        for init in (0, ALL):
            crc = zlib.crc32(body, init)
            for bounds, suffix in _prefixes(head):
                answer = zlib.crc32(suffix, crc)
                if answer in (value, value ^ ALL):
                    matches.append([name, init, bounds, suffix.hex(), answer ^ value])
    return dict(file=path.name, matches=matches[:8])
