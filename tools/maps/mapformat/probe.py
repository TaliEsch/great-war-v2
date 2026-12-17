"""Repeatable offline layout hypotheses. No implicit repairs."""

import zlib
from collections import Counter

from tools.maps.editor import parse_sob

from . import identity
from .ch import HEADER, first_part


def survey(path, data):
    """Collect format clues without claiming a verified parse."""
    if path.suffix.lower() == ".sob":
        root, doc = parse_sob(path, data)
        raw = (node.text or "" for node in root.findall(".//Raw"))
        return dict(
            first=doc["objects"][:3],
            grid=doc["region_grid"],
            names=doc["regions"],
            raw=Counter((len(r), r.isupper()) for r in raw).most_common(5),
            positions=Counter(f.tag for f in root.findall('.//MicroChunk[@Name="POSITION_DATAPACK_CHUNK"]/*')),
        )
    fields, part, payload = first_part(data)
    check = fields[2]
    end = HEADER.size + len(part)
    probes = dict(
        payload=payload,
        part=part,
        file=data[12:],
        body=data[36:],
        header=data[:8] + data[12:36],
        zero=data[:8] + bytes(4) + data[12:],
    )
    return dict(
        start=list(fields),
        tail=part[-10:].hex(),
        next=data[end : end + HEADER.size].hex(),
        decoded=identity(payload),
        head=payload[:120].hex(),
        match=[(k, fn.__name__) for k, v in probes.items() for fn in (zlib.crc32, zlib.adler32) if fn(v) == check],
        repack=zlib.compress(payload) == part,
    )
