"""Read-only historical starts gate. No exporter, installer or game entry point."""

import argparse
import json
import os
import re
import stat
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.maps.historical.bellicourt import field, stage
from tools.maps.historical.bellicourt.field import require

PRIVATE_MODE = 0o700
ROOT_CHUNKS = 9
TOP_LEVEL_OBJECTS = 2
HEIGHT_TOLERANCE = 0.05
OFFSET_TOLERANCE = 0.02
FLAG_HEIGHT_LIMIT = 20
LOCAL_IDS = 3


HERE = Path(__file__).parent
PRIVATE = HERE / ".private"
SEATS = {
    field.STEM + "_StartObjects_CP_001.sob": (3, 2, "GERMAN_COMMAND_TRNCH"),
    field.STEM + "_StartObjects_ALLY_001.sob": (5, 1, "PLAYER_COMMAND_TRENCH"),
}
W10 = "0bf17a97d3537b8a66182ec7a55bd86277822f39272e3f5d0ad3ffabc3d60a54"
# Normalized signatures of unchanged editor structure and constants. See tests.
SIGNATURES = (
    "106331e35ea2b26a3625e491406d6fdca97c5168cedd1323aa2895bcbbdc3191",
    "f8fdbbebe7ee1aa22cb78b45ddfdfd98d9d3136506ebf0c7cc289ee785045cc8",
    "4294141aa1d2e8b11c2e018ef04f7e513008c776076aeceeacfa3cfc44bda466",
)


def private_root():
    with stage.directory(PRIVATE) as fd:
        info = os.fstat(fd)
        require(
            info.st_uid == os.getuid() and stat.S_IMODE(info.st_mode) == PRIVATE_MODE,
            "expected owned private root mode 0700",
        )


def read_at(folder, name, limit=12_000_000):
    info = os.stat(name, dir_fd=folder, follow_symlinks=False)
    require(
        stat.S_ISREG(info.st_mode) and info.st_nlink == 1 and 0 < info.st_size <= limit,
        "wrong size, alias or special file: " + name,
    )
    flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK
    with os.fdopen(os.open(name, flags, dir_fd=folder), "rb") as stream:
        data = stream.read(info.st_size + 1)
        end = os.fstat(stream.fileno())
        require(
            os.path.samestat(info, end)
            and end.st_nlink == 1
            and end.st_ctime_ns == info.st_ctime_ns
            and len(data) == info.st_size,
            "changed file: " + name,
        )
        return data


def read(path, limit=12_000_000):
    with stage.directory(path.parent) as fd:
        return read_at(fd, path.name, limit)


def parse(data):
    text = data.decode("utf-8-sig")
    require(
        "<!" not in text and "\0" not in text and "<?" not in text.removeprefix("<?xml "),
        "no comments, declarations or embedded instructions",
    )
    return ET.fromstring(text)


def normalized(node, dynamic=None):
    """Canonical structural snapshot, including order, scalar tags, IDs and defaults."""
    require(not (node.tail or "").strip(), "unexpected trailing text")
    value = (node.text or "").strip()
    if len(node):
        require(not value, "mixed content")
    if dynamic is not None and node in dynamic:
        value = None
    return node.tag, sorted(node.attrib.items()), value, [normalized(n, dynamic) for n in node]


def settings(data):
    root = parse(data)
    wanted = ET.Element("TacticalSkirmishMPStartingPlayerStatesByFaction")
    for i, nation in enumerate(("British", "German"), 1):
        entry = ET.SubElement(wanted, "entry")
        ET.SubElement(entry, "key").text = f"Faction{i}"
        values = ET.SubElement(entry, "value")
        for key in nation, "TECH_TWAR_TrenchEngineer_1":
            ET.SubElement(values, "entry").text = key
    require(normalized(root) == normalized(wanted), "unexpected states, cost or limit change")
    return root


def expected(with_states):
    w10 = read(stage.HERE / stage.FIELD, 8192)
    require(stage.digest(w10) == W10, "W10 contract drift")
    root = ET.fromstring(w10)
    for seat, name in zip(root[0].find("StartMarkerTypes"), SEATS, strict=True):
        join = ET.Element("StartingObjectsSOB")
        join.text = name
        seat.insert(2, join)
    if with_states:
        root[0].append(settings(read(HERE / "states.xml", 2048)))
    return root


def signature(node, variable, skip=None):
    # Only mask leaf values checked separately. Never alter or emit source records.
    dynamic = {leaf for n in node.iter("MicroChunk") if n.get("Name") in variable for leaf in n}
    if node.tag == "ChunkFile":
        dynamic.update(node.iter("Raw"))
        # Hash the envelope separately from its variable-length object list.
        require(skip is node[4], "unexpected object list")
        shell = ET.Element(node.tag, node.attrib)
        shell.text = node.text
        for child in node:
            if child is not skip:
                shell.append(child)
            else:
                stub = ET.SubElement(shell, skip.tag, skip.attrib)
                stub.text, stub.tail = skip.text, skip.tail
        node = shell
    return stage.digest(json.dumps(normalized(node, dynamic), separators=(",", ":")).encode())


GAME = "GameModeClass::MAP_"
META = "SOB_INSTANCE_DATA_"
POSITION = "POSITION_DATAPACK_CHUNK"
OFFSET = "Z_OFFSET_DATAPACK_CHUNK"
EDITOR = "EDITOR_ID_MICROCHUNK"
NAME = "NAME_DATAPACK_MICROCHUNK"
OBJECT_FIELDS = {
    POSITION,
    OFFSET,
    NAME,
    "EDITOR_ID_DATAPACK_MICROCHUNK",
    GAME + "OBJECT_" + EDITOR,
    "SPAWNER_OBJECT_" + EDITOR,
    "SPAWNER_OBJECT_TYPE_NAME_MICROCHUNK",
}
MAP_FIELDS = (
    {GAME + n + "_CHUNK" for n in ("WIDTH", "HEIGHT", "MIN_BOUNDS", "MAX_BOUNDS")}
    | {META + n + "_MICROCHUNK" for n in ("NAME", "DESC", "STARTING_GOLD", "VTOL_SEA_LEVEL", "SOB_NAME", "TED_NAME")}
    | {"TERRAIN_REGION_WIDTH_MC", "TERRAIN_REGION_HEIGHT_MC"}
)


def signatures(root):
    return (
        signature(root, MAP_FIELDS, root[4]),
        signature(root[4][0], OBJECT_FIELDS),
        signature(root[4][1], OBJECT_FIELDS),
    )


def scalar(parent, key, path=".//"):
    nodes = parent.findall(path + f'MicroChunk[@Name="{key}"]')
    require(len(nodes) == 1 and len(nodes[0]) == 1 and not len(nodes[0][0]), "missing/duplicate " + key)
    return nodes[0][0].text or ""


def numbers(text):
    values = text.split()
    require(values and all(re.fullmatch(r"-?[0-9]{1,8}(?:\.[0-9]{1,8})?", n) for n in values), "bad number")
    return tuple(map(float, values))


def ground(ctrl):
    # Authenticated CTRL is the same terrain and already includes both direct starts.
    root = ET.fromstring(ctrl)
    z = {}
    for obj in root.findall('.//Chunk[@Name="125"]'):
        if scalar(obj, GAME + "OBJECT_TYPE_NAME_MICROCHUNK") == "MARKER_PLAYER_START":
            idx = int(scalar(obj, GAME + "OBJECT_" + EDITOR))
            z[idx] = numbers(scalar(obj, POSITION))[2] - float(scalar(obj, OFFSET))
    require(z.keys() == {3, 5}, "CTRL heights")
    return z


def record(obj, child=False):
    if child:
        meta = './Chunk[@Name="SPAWNER_OBJECT_VARIABLES_CHUNK"]/'
        prefix = "SPAWNER_OBJECT_"
        component = './Chunk[@Name="SPAWNER_OBJECT_COMPONENT_CHUNK"]/Chunk/'
    else:
        meta = './Chunk[@Name="126"]/'
        prefix = GAME + "OBJECT_"
        component = './Chunk[@Name="141"]/Chunk/'
        require(scalar(obj, prefix + "FACTION_NAME_MICROCHUNK", meta) == "HUMANPLAYER", "allegiance")
    idx = scalar(obj, prefix + EDITOR, meta)
    require(
        re.fullmatch("[1-9][0-9]{0,8}", idx) and idx == scalar(obj, "EDITOR_ID_DATAPACK_MICROCHUNK", component),
        "editor ID mismatch",
    )
    kind = scalar(obj, prefix + "TYPE_NAME_MICROCHUNK", meta)
    name = scalar(obj, NAME, component)
    x, y, z = numbers(scalar(obj, POSITION, component))
    (offset,) = numbers(scalar(obj, OFFSET, component))
    facing = numbers(scalar(obj, "FACING_DATAPACK_CHUNK", component))
    return idx, kind, name, (x, y), z, offset, facing


def start(root, filename, height, inherited):
    require(
        root.tag == "ChunkFile" and len(root) == ROOT_CHUNKS and len(root[4]) == TOP_LEVEL_OBJECTS,
        "expected exactly anchor and flag",
    )
    require(signatures(root) == SIGNATURES, "unrecognized structure, defaults, facing or extra records")
    for key, value in [
        ("WIDTH", (27320,)),
        ("HEIGHT", (33520,)),
        ("MIN_BOUNDS", (-12440, -15540, 0)),
        ("MAX_BOUNDS", (12440, 15540, 0)),
    ]:
        require(numbers(scalar(root, GAME + key + "_CHUNK")) == value, "wrong " + key)
    require(
        scalar(root, "TERRAIN_REGION_WIDTH_MC") == "683" and scalar(root, "TERRAIN_REGION_HEIGHT_MC") == "838",
        "wrong raster",
    )
    raw = root.find(".//Raw").text or ""
    require(len(raw) == 16 * 683 * 838 and raw.count("0") == len(raw), "nonempty/invalid region data")
    for key, value in [("SOB_NAME", filename), ("TED_NAME", field.STEM + ".ted")]:
        require(scalar(root, META + key + "_MICROCHUNK") == value, "stale " + key)
    for key in "NAME", "DESC":
        label = scalar(root, META + key + "_MICROCHUNK")
        require(not label or label.upper() == filename[:-4].upper(), "stale " + key)
    require(metadata(root) == inherited, "changed editor economy/sea level metadata")
    role, faction, command = SEATS[filename]
    anchor, x, y = field.ROLES[field.CTRL][role]
    marker, flag = root[4]
    mid, kind, name, xy, z, dz, angles = record(marker)
    require(
        (kind, name, xy, angles) == ("MARKER_PLAYER_START", anchor, (x, y), (0, 0, 45.010986))
        and abs(z - dz - height) <= HEIGHT_TOLERANCE
        and (z == 0 or abs(dz) <= OFFSET_TOLERANCE),
        "wrong anchor",
    )
    fid, kind, name, xy, z, dz, angles = record(flag)
    require(
        kind == "SPAWNER"
        and re.fullmatch("SPAWNER_[0-9]{3}", name)
        and xy == (x + 75, y + 75)
        and angles == (0, 0, 0)
        and abs(dz) <= OFFSET_TOLERANCE
        and abs(z - height) < FLAG_HEIGHT_LIMIT,
        "detached flag",
    )
    (child,) = flag.findall('.//Chunk[@Name="SPAWNER_OBJECT_CHUNK"]')
    cid, kind, name, xy, z, dz, angles = record(child, True)
    require(len({mid, fid, cid}) == LOCAL_IDS, "duplicate local ID")
    require(
        kind == f"STRUCTURE_FACTION{faction}_HQ_00_SPAWN_OBJECT"
        and name == command
        and xy == (x, y)
        and angles == (0, 0, 90.022003)
        and abs(dz) <= OFFSET_TOLERANCE
        and abs(z - dz - height) <= HEIGHT_TOLERANCE,
        "wrong command",
    )


def metadata(root):
    return tuple(numbers(scalar(root, META + k + "_MICROCHUNK")) for k in ("STARTING_GOLD", "VTOL_SEA_LEVEL"))


def candidate(folder):
    required = {*SEATS, stage.FIELD}
    with stage.directory(folder) as fd:
        require(set(os.listdir(fd)) == required, "missing/foreign candidate files")
        return {n: read_at(fd, n, 8192 if n == stage.FIELD else 12_000_000) for n in sorted(required)}


def check(with_states):
    private_root()
    w5 = stage.snapshot(PRIVATE / "field")
    ctrl = w5[field.OBJECTS + field.CTRL + ".sob"]
    files = candidate(PRIVATE / "candidate")
    require(normalized(parse(files[stage.FIELD])) == normalized(expected(with_states)), "wrong XML joins")
    heights, inherited = ground(ctrl), metadata(ET.fromstring(ctrl))
    for filename, (role, _, _) in SEATS.items():
        start(parse(files[filename]), filename, heights[role], inherited)
    for name, data in files.items():
        print(stage.digest(data), name)
    print("Offline shape only. BLOCKED: reopen, live joins, AI timing, exits and cost unverified.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--states", action="store_true", help="require exact optional diagnostic states")
    try:
        check(parser.parse_args().states)
    except (OSError, ValueError, ET.ParseError) as exc:
        raise SystemExit(f"rejected: {exc}") from exc
