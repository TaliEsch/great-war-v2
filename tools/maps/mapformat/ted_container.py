"""The TED CH variant interleaves two continuous streams of payloads and chunk descriptors."""

import struct
import zlib

from tools.twwf.validation import require

from . import ch

PREFIX = ch.PAIR.pack(ch.MAGIC, 0xFFFFFF11)
ROOTS = (0, 1, 140, 7000, 8000)
GROUPS = len(ROOTS)
RECORD = struct.Struct("<5I")
TAIL = 6
LIMIT = 64 << 20


def _record(i, a, b):
    pad = bytes(8 if not i else 0)
    directory = ch.DIRECTORY.pack(len(pad), len(a), len(pad) + len(a), len(b))
    crc = zlib.crc32(directory, zlib.crc32(b, zlib.crc32(a)))
    return struct.pack("<I", crc) + directory + pad + a + b


def encode(groups):
    """Full flush, not sync flush: each nonempty segment resets the compression dictionary."""
    require(len(groups) == GROUPS, "expected five TED groups")
    require(any(raw for raw, _ in groups) and all(toc for _, toc in groups), "empty TED stream or directory")
    streams = [zlib.compressobj(), zlib.compressobj()]
    result = bytearray(PREFIX)
    for i, group in enumerate(groups):
        pair = [
            s.compress(raw) + s.flush(zlib.Z_FULL_FLUSH) if raw else b"" for s, raw in zip(streams, group, strict=True)
        ]
        result.extend(_record(i, *pair))
    result.extend(bytes(RECORD.size))
    for stream in streams:
        result.extend(stream.flush())
    return bytes(result)


def _inflate(stream, data):
    try:
        out = stream.decompress(data, LIMIT + 1)
    except zlib.error as e:
        raise ValueError("invalid TED stream") from e
    require(
        len(out) <= LIMIT and not stream.unconsumed_tail and not stream.unused_data, "TED expansion or trailing data"
    )
    return out


def decode(data):
    """Check every pair and both Adler trailers, refusing noncanonical re-compression."""
    require(data.startswith(PREFIX), "unsupported TED signature")
    pos = len(PREFIX)
    streams = [zlib.decompressobj(), zlib.decompressobj()]
    groups = []
    for i in range(GROUPS):
        require(pos + RECORD.size <= len(data), "short TED group")
        _, offset, n, second, m = RECORD.unpack_from(data, pos)
        start = pos + RECORD.size
        end = start + second + m
        require(m and end <= len(data) and second == offset + n, "invalid TED directory")
        parts = (data[start + offset : start + second], data[start + second : end])
        require(data[pos:end] == _record(i, *parts), "TED checksum or layout mismatch")
        groups.append(tuple(_inflate(s, part) for s, part in zip(streams, parts, strict=True)))
        pos = end
    require(data[pos : pos + RECORD.size] == bytes(RECORD.size), "bad TED terminator")
    pos += RECORD.size
    for stream in streams:
        require(not _inflate(stream, data[pos : pos + TAIL]) and stream.eof, "invalid TED trailer")
        pos += TAIL
    require(pos == len(data) and encode(groups) == data, "noncanonical TED")
    return groups


DEPTH = 32
BRANCH = 1 << 31


def leaves(groups):
    """Walk every descriptor tree in order, checking direct child counts and byte coverage."""
    for root, (raw, toc) in zip(ROOTS, groups, strict=True):
        require(toc and len(toc) % ch.PAIR.size == 0 and ch.PAIR.unpack_from(toc)[0] == root, "bad TED root")
        yield from _tree(raw, toc)


def _tree(raw, toc):
    def walk(node, path, pos):
        tag, value = node
        if isinstance(value, bytes):
            yield (*path, tag), pos, value
            return pos + len(value)
        for child in value:
            pos = yield from walk(child, (*path, tag), pos)
        return pos

    yield from walk(tree(raw, toc), (), 0)


def tree(raw, toc):
    """Retain repeated sibling tags in file order, including empty lists and empty blocks."""
    entries = iter(ch.PAIR.iter_unpack(toc))
    pos = 0

    def visit(depth):
        nonlocal pos
        entry = next(entries, None)
        require(entry is not None and depth < DEPTH, "bad TED tree")
        tag, size = entry
        if size < BRANCH:
            require(pos + size <= len(raw), "short TED payload")
            pos += size
            return tag, raw[pos - size : pos]
        return tag, [visit(depth + 1) for _ in range(size - BRANCH)]

    root = visit(0)
    require(next(entries, None) is None and len(raw) == pos, "unconsumed TED data")
    return root


def streams(node):
    """Serialize an edited tree as the payload and its flat preorder directory."""
    raw, toc = bytearray(), bytearray()

    def append(tag, value):
        if isinstance(value, bytes):
            toc.extend(ch.PAIR.pack(tag, len(value)))
            raw.extend(value)
        else:
            toc.extend(ch.PAIR.pack(tag, BRANCH + len(value)))
            for child in value:
                append(*child)

    append(*node)
    return bytes(raw), bytes(toc)
