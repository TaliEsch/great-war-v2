"""Inspect sampled editor XML. Never invent routes, terrain or active seats."""

import hashlib
import re
import struct
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

VECTOR_AXES = 3
OFFSET_AXES = 2
DIRECTORY_HEADER = 24
MAX_FILES = 10000
MAX_DIRECTORY_BYTES = 2_000_000


if __package__:
    from .topology import analyse, array, gate, number, require, text
else:  # direct script
    from topology import analyse, array, gate, number, require, text


def vector(value):
    parts = text(value).split()
    require(len(parts) == VECTOR_AXES, "expected Vector3")
    return [number(float(s)) for s in parts]


def read_sob(file):
    path = Path(file)
    return parse_sob(path, path.read_bytes())[1]


def parse_sob(path, raw):
    require(b"<!DOCTYPE" not in raw and b"\0" not in raw, "expected UTF-8 SOB, no DTD")
    root = ET.fromstring(raw.decode("utf-8-sig"))
    require(root.tag == "ChunkFile", "not a ChunkFile")

    def field(obj, prefix, name, required=True):
        matches = obj.findall(prefix + f'MicroChunk[@Name="{name}"]/*')
        if not required and not matches:
            return None
        require(len(matches) == 1, "missing or ambiguous " + name)
        return matches[0].text

    def header(name):
        return text(field(root, "./Chunk/", "GameModeClass::MAP_" + name + "_CHUNK"))

    size = [number(float(header(k))) for k in ("WIDTH", "HEIGHT")]
    lo, hi = [vector(header(b + "_BOUNDS"))[:2] for b in ("MIN", "MAX")]
    require(all(0 < b - a <= limit for a, b, limit in zip(lo, hi, size, strict=False)), "invalid map bounds")
    region = root.find('.//Chunk[@Name="TERRAIN_REGION_VARS_CHUNK"]')
    grid = None
    if region is not None:
        w, h, cell = [
            number(float(text(field(region, "", "TERRAIN_REGION_" + k + "_MC"))))
            for k in ("WIDTH", "HEIGHT", "CELLSIZE")
        ]
        require(
            min(w, h, cell) > 0 and w.is_integer() and h.is_integer() and [w * cell, h * cell] == size,
            "region grid / map size mismatch",
        )
        grid = dict(columns=int(w), rows=int(h), cell=cell)
    regions = [m.text for m in root.findall('.//Chunk[@Name="TERRAIN_REGION_INSTANCE_NAME"]/String')]
    entries = []

    def unpack(obj, parent=None):
        if parent is None:
            meta = './Chunk[@Name="126"]/'
            kind = "GameModeClass::MAP_OBJECT_"
            component = './Chunk[@Name="141"]/Chunk/'
        else:
            meta = './Chunk[@Name="SPAWNER_OBJECT_VARIABLES_CHUNK"]/'
            kind = "SPAWNER_OBJECT_"
            component = './Chunk[@Name="SPAWNER_OBJECT_COMPONENT_CHUNK"]/Chunk/'
        idx = int(text(field(obj, meta, kind + "EDITOR_ID_MICROCHUNK")))
        entry = dict(
            id=f"{path.name}#{idx}",
            parent=parent,
            type=text(field(obj, meta, kind + "TYPE_NAME_MICROCHUNK")),
            faction=field(obj, meta, kind + "FACTION_NAME_MICROCHUNK", False),
            name=field(obj, component, "NAME_DATAPACK_MICROCHUNK", False),
            xyz=vector(field(obj, component, "POSITION_DATAPACK_CHUNK")),
        )
        entries.append(entry)
        return entry["id"]

    for obj in root.findall('.//Chunk[@Name="125"]'):
        parent = unpack(obj)
        for child in obj.findall('.//Chunk[@Name="SPAWNER_OBJECT_CHUNK"]'):
            unpack(child, parent)
    require(len({o["id"] for o in entries}) == len(entries), "duplicate SOB editor ID")
    require(
        len(entries)
        == len(root.findall('.//MicroChunk[@Name="GameModeClass::MAP_OBJECT_TYPE_NAME_MICROCHUNK"]'))
        + len(root.findall('.//MicroChunk[@Name="SPAWNER_OBJECT_TYPE_NAME_MICROCHUNK"]')),
        "unsupported SOB object nesting",
    )
    return root, dict(
        file=path.name,
        sha256=hashlib.sha256(raw).hexdigest(),
        size=size,
        bounds=[lo, hi],
        region_grid=grid,
        regions=regions,
        objects=entries,
        counts=dict(Counter(o["type"] for o in entries)),
    )


def editor(files, layers=None):
    docs = [read_sob(f) for f in files]
    hashes = {d["file"]: d["sha256"] for d in docs}
    require(len(hashes) == len(docs) > 0, "need distinct SOB basenames")
    require(
        all(d["size"] == docs[0]["size"] and d["bounds"] == docs[0]["bounds"] for d in docs),
        "incompatible SOB coordinate frames",
    )
    gaps = [f"region_grid:{d['file']}" for d in docs if not d["region_grid"]]
    if layers is None:
        return dict(
            version=1,
            units="game",
            files=hashes,
            editor=docs,
            gate=gate(
                [],
                [
                    *gaps,
                    "movement",
                    "spawn_assignments",
                    "objective_assignments",
                    "height",
                    "cover",
                    "visible",
                    "artillery",
                ],
                [],
            ),
        )
    require(
        isinstance(layers, dict) and layers.get("files") == hashes,
        "bind layers.files to exact SOB basename:sha256 pairs",
    )
    require(layers.get("units") == "game", "SOB coordinates require game units")
    objects = {o["id"]: o for d in docs for o in d["objects"]}
    unbound = {k for k, o in objects.items() if o["type"].startswith("CAPTURE_POINT_")}
    magnets = {k for k, o in objects.items() if o["type"] == "REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT"}
    inactive = layers.get("inactive", {})
    require(
        isinstance(inactive, dict) and set(inactive) <= magnets | unbound,
        "inactive must map known capture/magnet IDs to reasons",
    )
    for reason in inactive.values():
        text(reason)
    nodes = []
    lo, hi = docs[0]["bounds"]
    bindings = {}
    for value in array(layers.get("nodes")):
        require(isinstance(value, dict), "expected node")
        n = value.copy()
        if "anchor" in n:
            ref = text(n.pop("anchor"))
            require(ref in objects and "x" not in n and "y" not in n, f"bad SOB anchor {ref}")
            x, y, _ = objects[ref]["xyz"]
            offset = array(n.pop("offset", [0, 0]))
            require(len(offset) == OFFSET_AXES, "expected XY offset")
            n["x"], n["y"] = x + number(offset[0]), y + number(offset[1])
            bindings[text(n.get("id"))] = dict(anchor=ref, offset=offset, x=n["x"], y=n["y"])
            require(ref not in inactive, "inactive anchor " + ref)
            if "objective" in n:
                unbound.discard(ref)
            if "spawn" in n:
                if ref not in magnets:
                    gaps.append("spawn_magnet:" + ref)
                magnets.discard(ref)
        if "spawn" in n and not ("anchor" in value and "offset" in value):
            gaps.append("verified_exit:" + text(n.get("id")))
        if "objective" in n and "anchor" not in value:
            gaps.append("objective_anchor:" + text(n.get("id")))
        for i, axis in enumerate(("x", "y")):
            require(lo[i] <= number(n.get(axis)) <= hi[i], f"outside SOB bounds: {n.get('id')}")
        nodes.append(n)
    gaps.extend("unbound:" + ref for ref in (unbound | magnets) - inactive.keys())
    data = dict(layers, nodes=nodes)
    del data["files"]
    data.pop("inactive", None)
    report = analyse(data, expected="game", gaps=gaps)
    report.update(files=hashes, editor=docs, bindings=bindings, inactive=inactive)
    return report


def template(file):
    """Narrow static survey of exported SM03 point lists. Do not run Lua."""
    src = file.read_text(encoding="utf-8-sig")
    coord = re.compile(r'\["([XY])"\]\s*=\s*([-+eE.\d]+)\s*,')
    matches = re.findall(r'\["Position"\]\s*=\s*\{([^{}]*)\}', src)
    require(
        matches and len(matches) == src.count('["Position"]') == src.count('["ObjectType"]'),
        f"unsupported template layout {file.name}",
    )
    points = []
    for m in matches:
        axes = coord.findall(m)
        require(sorted(a for a, _ in axes) == ["X", "Y"], "bad template coordinate")
        points.append([number(float(s)) for _, s in sorted(axes)])
    return dict(
        file=file.name,
        count=len(points),
        distinct=len(set(map(tuple, points))),
        extent=[[min(axis), max(axis)] for axis in zip(*points, strict=False)],
    )


def woods(game):
    """Inventory only the loose files, template coordinates and plain MAPS name table."""

    root = Path(game)
    stem = "FAR_20x22_MAP_04"
    folder = root / "ModTools/src/lua/lua/TrenchTemplates"
    templates = [template(f) for f in sorted(folder.glob(stem + "_TMP_*.lua"))]
    loose = sorted(
        str(f.relative_to(root)) for f in root.rglob("*") if f.name.upper().startswith(stem.upper()) and f.is_file()
    )
    with (root / "Data/MAPS.MEG").open("rb") as f:
        header = f.read(24)
        require(len(header) == DIRECTORY_HEADER and header[:4] == b"\xff" * 4, "not plain MAPS directory")
        count, size = struct.unpack_from("<II", header, 16)
        require(0 < count <= MAX_FILES and size <= MAX_DIRECTORY_BYTES, "unsupported MAPS directory")
        buf = f.read(size)
        require(len(buf) == size, "truncated MAPS directory")
    names = []
    pos = 0
    for _ in range(count):
        length = int.from_bytes(buf[pos : pos + 2], "little")
        require(length and pos + 2 + length <= size, "bad MAPS entry")
        name = buf[pos + 2 : pos + 2 + length].decode("ascii")
        if stem.upper() in name.upper():
            names.append(name)
        pos += length + 2
    require(pos == size, "bad MAPS name count")
    return dict(
        version=1,
        name=stem,
        units="game",
        templates=templates,
        loose=loose,
        directory_entries=count,
        maps_names=names,
        gate=gate(
            [], ["verified_frame", "spawns", "objectives", "movement", "height", "cover", "visible", "artillery"], []
        ),
    )
