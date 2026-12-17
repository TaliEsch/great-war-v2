"""Identify candidate CH coverage and checksum families without emitting edits."""

import ctypes
import hashlib
import zlib

import numpy as np

from .ch import ALL, HEADER, PAIR, first_part


RECORDS_START = 56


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
        fn.restype = ctypes.c_uint32 if name == 'XXH32' else ctypes.c_uint64
        seed = [] if name == 'XXH3_64bits' else [fn.restype]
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
    return dict(file=path.name, head=HEADER.unpack_from(data), plain=len(plain), residuals=results)


def _slices(head):
    for start in range(0, len(head), 4):
        for end in range(start + 4, len(head) + 1, 4):
            yield (start, end), head[start:end]


def _prefixes(head):
    for filler in (b"", bytes(4), b"\xff" * 4):
        yield from _slices(head[:8] + filler + head[12:])
        yield from _slices(head[:8] + filler + head[12:16] + bytes(20))
    yield (0, 0), b""


def _coverage(data):
    fields, part, plain = first_part(data)
    yield "plain", plain
    yield "stored", part
    if fields[1] & 1:
        yield "deflate", part[2:-4]
        yield "stream", part[:-4]
    if len(plain) < RECORDS_START or not plain.startswith(PAIR.pack(0, 0x80000003)):
        return
    end = 56 + PAIR.unpack_from(plain, 48)[1]
    p = plain[56:end]
    q = plain[end + 8 :]
    for h in [plain[48:56], PAIR.pack(4, 0), b""]:
        for t in [plain[end : end + 8], PAIR.pack(3, 0), b""]:
            for meta in [plain[:48], plain[8:48], plain[16:48], b""]:
                yield f"{len(meta)}-{h.hex()}-{t.hex()}", meta + h + p + t + q
    yield "first", p
    yield "second", q


def ranges(path):
    """Test CRC of body with appended section directory slices."""
    data = path.read_bytes()
    value = HEADER.unpack_from(data)[2]
    head = data[: HEADER.size]
    matches = []
    for name, body in _coverage(data):
        for init in (0, ALL):
            crc = zlib.crc32(body, init)
            for bounds, suffix in _prefixes(head):
                answer = zlib.crc32(suffix, crc)
                if answer in (value, value ^ ALL):
                    matches.append([name, init, bounds, suffix.hex(), answer ^ value])
    return dict(file=path.name, matches=matches[:8])
