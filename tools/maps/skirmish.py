"""Read-only intake for a four-claim sample-size pair, not activation or balance."""

import argparse
import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path

PLAYABLE_X = 12440
PLAYABLE_Y = 15540
SHARED_BAND = 1043
ANCHOR_COUNT = 16


if __package__:
    from .editor import parse_sob, vector
    from .topology import require
else:  # direct script
    from editor import parse_sob, vector
    from topology import require

MARKER = "MARKER_PLAYER_START"
MAGNET = "REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT"
STARTS = {MARKER + "_000": "S", MARKER + "_001": "N"}
CLAIMS = {
    f"CAPTURE_POINT_{side}_0{i}": role
    for side, roles in [("ALLIED", "AB"), ("GERMAN", "XY")]
    for i, role in enumerate(roles, 1)
}
REGIONS = {f"Capturable_Region_{side}_{label}" for side in ("Allied", "German") for label in ("01", "02", "Home")}
# The flags are not a timing guarantee. Flag differences need separate review.
SPAWNER = {
    "INITIALLY_ACTIVE_MICROCHUNK": "true",
    "MAX_RESPAWN_COUNT_MICROCHUNK": "1",
    "ACTIVATION_SPAWN_DELAY_MICROCHUNK": "0.000000",
    "SPAWN_DELAY_MICROCHUNK": "0.000000",
    "TRIGGER_DISTANCE_MICROCHUNK": "0.000000",
    "DONT_SPAWN_PERCENT_MICROCHUNK": "0",
    "OBJECT_INITIALLY_ACTIVE_SPAWN_DELAY_WAITS_FOR_MATCH_PREPARATION_FINISH": "true",
    "OBJECT_FILTER_BASED_ON_DIFFICULTY_MICRO_CHUNK": "false",
}


def scalar(node, name, prefix=".//"):
    fields = node.findall(prefix + f'MicroChunk[@Name="{name}"]')
    require(len(fields) == 1 and len(fields[0]) == 1 and not len(fields[0][0]), "missing or ambiguous " + name)
    return fields[0][0].text


def records(root, doc, shared, review):
    """Join the existing reader's parent-qualified IDs with their source controls."""
    rows = {o["id"]: o for o in doc["objects"]}
    seen = set()

    def fetch(node, child=False):
        if child:
            meta = './Chunk[@Name="SPAWNER_OBJECT_VARIABLES_CHUNK"]/'
            prefix = "SPAWNER_OBJECT_"
            data = './Chunk[@Name="SPAWNER_OBJECT_COMPONENT_CHUNK"]/Chunk/'
        else:
            meta = './Chunk[@Name="126"]/'
            prefix = "GameModeClass::MAP_OBJECT_"
            data = './Chunk[@Name="141"]/Chunk/'
        idx = scalar(node, prefix + "EDITOR_ID_MICROCHUNK", meta)
        require(idx and idx.isdecimal(), "invalid editor ID")
        key = doc["file"] + "#" + idx
        require(
            key in rows and key not in seen and idx == scalar(node, "EDITOR_ID_DATAPACK_MICROCHUNK", data),
            "inconsistent editor ID: " + key,
        )
        seen.add(key)
        o = rows[key]
        require(
            o["name"]
            and scalar(node, "NAME_DATAPACK_MICROCHUNK", data) == o["name"]
            and scalar(node, "HIDE_DATAPACK_CHUNK", data) == "false"
            and scalar(node, "IS_CAMPAIGN_START_MARKER_MICROCHUNK", data) == "false",
            "object flags " + key,
        )
        return o

    for obj in root.findall('./Chunk[@Name="140"]/Chunk[@Name="125"]'):
        parent = fetch(obj)
        children = obj.findall(
            './Chunk[@Name="141"]/Chunk/Chunk[@Name="SPAWNER_OBJECT_LIST_CHUNK"]/Chunk[@Name="SPAWNER_OBJECT_CHUNK"]'
        )
        if parent["type"] != "SPAWNER":
            if not shared and not parent["faction"]:
                review.append(parent["name"] + ": empty marker allegiance")
            else:
                require(parent["faction"] == "HUMANPLAYER", "direct object or start allegiance")
            require(not children, "unexpected spawner")
            if shared:
                require(
                    parent["type"] in ("MARKER_GENERIC_BLUE", "MARKER_GENERIC_GREEN")
                    and parent["name"].startswith("MARKER_")
                    and parent["name"] not in STARTS,
                    "unexpected shared marker",
                )
                continue
            require(
                parent["type"] == MARKER
                and parent["name"] in STARTS
                and vector(scalar(obj, "FACING_DATAPACK_CHUNK")) == [0, 0, 45.010986],
                "start type, name or facing",
            )
            yield STARTS[parent["name"]], parent
            continue
        require(
            len(children) == 1 and parent["faction"] == ("ENVIRONMENTPLAYER" if shared else "ENEMYPLAYER"),
            "spawner child count or allegiance",
        )
        for name, value in SPAWNER.items():
            require(
                scalar(obj, "SPAWNER_" + name, './/Chunk[@Name="SPAWNER_VARIABLES_CHUNK"]/') == value,
                "changed spawner " + name,
            )
        node = children[0]
        child = fetch(node, True)
        require(child["parent"] == parent["id"], "wrong spawner join")
        for name, value in [
            ("SPAWN_CHANCE", "100"),
            ("ROLLOUT", "false"),
            ("IS_FACTORY", "false"),
            ("TARGETABLE", "true"),
            ("INVINCIBLE", "false"),
        ]:
            require(
                scalar(
                    node, "SPAWNER_OBJECT_" + name + "_MICROCHUNK", './Chunk[@Name="SPAWNER_OBJECT_VARIABLES_CHUNK"]/'
                )
                == value,
                "changed " + name,
            )
        if shared:
            require(child["type"] == MAGNET and re.fullmatch(MAGNET + r"_[0-9]{3}", child["name"]), "wrong magnet")
            yield "M" + child["name"][-3:], child
        else:
            require(child["type"] in CLAIMS and child["name"] == child["type"] + "_000", "wrong Lua claim")
            yield CLAIMS[child["type"]], child
    require(seen == rows.keys(), "unbound objects")


def inspect(stem, control, shared):
    anchors, hashes, locations = {}, {}, set()
    review = []
    for is_shared, (root, doc) in enumerate((control, shared)):
        name = stem + ("_SHARED.sob" if is_shared else "_ALLIED_CTRL.sob")
        require(doc["file"] == name, "wrong file " + name)
        hashes[name] = doc["sha256"]
        expected_ai = "ENVIRONMENTPLAYER" if is_shared else "ENEMYPLAYER"
        require(scalar(root, "GameModeClass::MAP_AI_PLAYER_LIST_ENTRY_MICROCHUNK") == expected_ai, "layer allegiance")
        for kind, expected in [("SOB", name), ("TED", stem + ".ted")]:
            if scalar(root, "SOB_INSTANCE_DATA_" + kind + "_NAME_MICROCHUNK") != expected:
                review.append(name + ": stale " + kind + " name")
        require(
            scalar(root, "GameModeClass::IS_CAMPAIGN_MAP_MICRO_CHUNK") == "false"
            and doc["size"] == [27320, 33520]
            and doc["bounds"] == [[-12440, -15540], [12440, 15540]]
            and doc["region_grid"] == dict(columns=683, rows=838, cell=40),
            "unexpected frame",
        )
        regions = doc["regions"]
        if regions and not is_shared:
            review.append(name + ": regions on control")
        require(
            (not is_shared or set(regions) >= REGIONS) and len(set(regions)) == len(regions),
            "wrong region declarations",
        )
        names = [o["name"] for o in doc["objects"]]
        require(all(names) and len(set(names)) == len(names), "missing or duplicate object name")
        for obj in doc["objects"]:
            if obj["type"] == "SPAWNER":
                require(re.fullmatch(r"SPAWNER_[0-9]{3}", obj["name"]), "unexpected spawner alias")
        for role, o in records(root, doc, is_shared, review):
            x, y, _ = o["xyz"]
            require((x, y) not in locations and role not in anchors, "duplicate placement or role")
            locations.add((x, y))
            require(abs(x) < PLAYABLE_X and abs(y) < PLAYABLE_Y, "outside playable bounds " + role)
            # Manual p.69: ~1043 units, not the actual painted edge.
            if (min(12440 - abs(x), 15540 - abs(y)) <= SHARED_BAND) != is_shared:
                review.append(role + ": recheck reserve band")
            if not is_shared:
                require(y < 0 if role in "SAB" else y > 0, "wrong half " + role)
            anchors[role] = dict(anchor=o["id"], name=o["name"], xy=[x, y])
    require(
        set("SNABXY") <= anchors.keys() and len(anchors) == ANCHOR_COUNT, "need two starts, four claims, ten magnets"
    )
    return dict(files=hashes, anchors=anchors, review=review, activation="unverified", balance="unverified")


def check(folder, stem):
    require(re.fullmatch(r"[a-zA-Z0-9_]+", stem), "expected simple field stem")

    def load(suffix):
        path = folder / (stem + suffix + ".sob")
        return parse_sob(path, path.read_bytes())

    return inspect(stem, load("_ALLIED_CTRL"), load("_SHARED"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("stem")
    args = parser.parse_args()
    try:
        result = check(args.folder, args.stem)
    except (OSError, ValueError, ET.ParseError) as exc:
        parser.error(str(exc))
    print(json.dumps(result, indent=2, sort_keys=True))
    raise SystemExit(1 if result["review"] else 0)
