"""Central field contract. Pins are for the private W5 candidate, not the editor export."""

import xml.etree.ElementTree as ET
from pathlib import PurePosixPath

WEST_MAGNETS = 5


STEM = "V2_BELLICOURT_00"
CTRL = STEM + "_CENTRAL_CTRL"
SHARED = STEM + "_SHARED"
TEXTURES = "Data/Art/Textures/SRGB/"
OBJECTS = "Data/Art/Maps/ServerObjects/"
MASKS = "Data/Art/Maps/Passability/"
PINS = {
    "Data/Art/Maps/" + STEM + ".ted": (1031515, "46c23f83e79385a56d23bb57215adbfb6f6f265ac1756d021c37ba3191b56aca"),
    OBJECTS + CTRL + ".sob": (9200606, "35fdf22b789a49fb9c5a78882dd5cd82e936d5aab0af4bbc0115acea378d1c00"),
    MASKS + CTRL + ".cpd": (58681, "e5bcd427c8745f00da93dc83275e223cd6005db24543c4d45351982518cc4b66"),
    MASKS + CTRL + ".gpd": (3341505, "71a02ebd2aa4ecf37afe76eb0a652dac16e7feac57139a3111a31c3149198a93"),
    OBJECTS + SHARED + ".sob": (9282353, "2a6d69778a11caa849678b576c01d6c0b410af9325fcce6d1e7c52c57768bb34"),
    MASKS + SHARED + ".cpd": (61104, "99218e75d3a6d6d7ae3c19834099216d4ea989b01c7b217565166165fb385d10"),
    MASKS + SHARED + ".gpd": (3084513, "cfbb8be4bd197a1da114eed795c7f543fa45ca465e4f4f3fa6f7ea36a16536e4"),
    TEXTURES + STEM + ".tga": (4194348, "4545943ae1312fada1b056685e5681f4a6c9947ac8ce4ef1262347a2198f6260"),
}
REGIONS = [
    "Capturable_Region_" + r
    for r in (
        "Allied_01",
        "Allied_02",
        "Allied_03",
        "German_01",
        "German_02",
        "German_03",
        "Allied_Home",
        "German_Home",
    )
]
# Editor IDs are local to each SOB. Never pass them to Lua.
ROLES = {
    CTRL: {
        3: ("MARKER_PLAYER_START_000", 8660, -380),
        5: ("MARKER_PLAYER_START_001", -8620, -380),
        7: ("CAPTURE_POINT_ALLIED_01_000", -280, 8600),
        14: ("CAPTURE_POINT_GERMAN_01_000", 320, 400),
        17: ("CAPTURE_POINT_GERMAN_02_000", 0, -9220),
    },
    SHARED: {
        12 + 3 * i: (
            f"REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT_{i:03d}",
            -11920 if i < WEST_MAGNETS else 11920,
            (11760, 8600, 400, -9220, -12300)[i % 5],
        )
        for i in range(10)
    },
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def check_roles(files):
    for path, blob in files.items():
        if path.endswith(".sob"):
            check_layer(PurePosixPath(path).stem, blob)


def check_layer(layer, raw):
    """Parse only role-bearing XML, after authenticating the entire field."""
    require(b"<!DOCTYPE" not in raw and b"\0" not in raw, "unexpected SOB encoding")
    root = ET.fromstring(raw.decode("utf-8-sig"))
    require(root.tag == "ChunkFile", "SOB root")
    regions = [node.text for node in root.findall('.//Chunk[@Name="TERRAIN_REGION_INSTANCE_NAME"]/String')]
    require(regions == (REGIONS if layer == SHARED else []), "wrong region declarations")

    def value(node, path, name):
        matches = node.findall(path + f'MicroChunk[@Name="{name}"]/*')
        require(len(matches) == 1 and matches[0].text, "ambiguous or absent " + name)
        return matches[0].text.strip()

    found = {}

    def record(obj, parent=None):
        if parent is None:
            meta, prefix = './Chunk[@Name="126"]/', "GameModeClass::MAP_OBJECT_"
            component = './Chunk[@Name="141"]/Chunk/'
        else:
            meta, prefix = './Chunk[@Name="SPAWNER_OBJECT_VARIABLES_CHUNK"]/', "SPAWNER_OBJECT_"
            component = './Chunk[@Name="SPAWNER_OBJECT_COMPONENT_CHUNK"]/Chunk/'
        idx = int(value(obj, meta, prefix + "EDITOR_ID_MICROCHUNK"))
        require(idx not in found, "duplicate editor ID")
        kind = value(obj, meta, prefix + "TYPE_NAME_MICROCHUNK")
        xy = list(map(float, value(obj, component, "POSITION_DATAPACK_CHUNK").split()))[:2]
        if kind == "SPAWNER":
            faction = value(obj, meta, prefix + "FACTION_NAME_MICROCHUNK")
            expected = "ENEMYPLAYER" if layer == CTRL else "ENVIRONMENTPLAYER"
            require(parent is None and faction == expected, "wrong spawner")
        else:
            name = value(obj, component, "NAME_DATAPACK_MICROCHUNK")
            require((name, *xy) == ROLES[layer].get(idx) and kind == name[:-4], "wrong role " + str(idx))
            if kind == "MARKER_PLAYER_START":
                facing = value(obj, component, "FACING_DATAPACK_CHUNK")
                require(
                    parent is None
                    and list(map(float, facing.split())) == [0, 0, 45.010986]
                    and value(obj, meta, prefix + "FACTION_NAME_MICROCHUNK") == "HUMANPLAYER",
                    "start role",
                )
            else:
                require(parent == idx + 1 and found[parent] == ("SPAWNER", [n + 75 for n in xy]), "detached spawner")
        found[idx] = kind, xy
        return idx

    for obj in root.findall('.//Chunk[@Name="125"]'):
        parent = record(obj)
        for child in obj.findall('.//Chunk[@Name="SPAWNER_OBJECT_CHUNK"]'):
            record(child, parent)
    targets = {idx for idx, (kind, _) in found.items() if kind != "SPAWNER"}
    require(
        targets == ROLES[layer].keys() and len(found) == (8 if layer == CTRL else 20), "wrong target or spawner count"
    )
