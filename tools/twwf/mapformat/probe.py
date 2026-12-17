"""Repeatable offline layout hypotheses. No implicit repairs."""

import struct
import zlib
from collections import Counter

from tools.maps.editor import parse_sob

from . import identity


def survey(path, data):
    """Collect format clues without claiming a verified parse."""
    if path.suffix.lower() == ".sob":
        root, doc = parse_sob(path, data)
        raw = root.findall(".//Raw")
        return dict(
            first=doc["objects"][:3],
            grid=doc["region_grid"],
            names=doc["regions"],
            raw=Counter((len(r.text), r.text.isupper()) for r in raw).most_common(5),
            positions=Counter(f.tag for f in root.findall('.//MicroChunk[@Name="POSITION_DATAPACK_CHUNK"]/*')),
        )
    size = struct.unpack_from("<I", data, 16)[0]
    part = data[36 : 36 + size]
    check = struct.unpack_from("<I", data, 8)[0]
    payload = zlib.decompressobj().decompress(part, 32 << 20) if part.startswith(b"\x78\x9c") else part
    probes = dict(
        payload=payload,
        part=part,
        file=data[12:],
        body=data[36:],
        header=data[:8] + data[12:36],
        zero=data[:8] + bytes(4) + data[12:],
    )
    return dict(
        start=list(struct.unpack("<9I", data[:36])),
        tail=part[-10:].hex(),
        next=data[36 + size : 72 + size].hex(),
        decoded=identity(payload),
        head=payload[:120].hex(),
        match=[(k, fn.__name__) for k, v in probes.items() for fn in (zlib.crc32, zlib.adler32) if fn(v) == check],
        repack=zlib.compress(payload) == part,
    )
