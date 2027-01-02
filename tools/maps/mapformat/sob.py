"""Lossless SOB object coordinates, destructible props and declared region bits."""

import re
from binascii import unhexlify
from hashlib import sha256

import numpy as np

from tools.maps.editor import parse_sob
from tools.twwf.validation import integer, number, one, require, text, unique

AXES = "xyz"
VECTOR = re.compile(rb"<Vector3>([^<]*)</Vector3>")
WORD = np.dtype("<u8")
CHUNK_140_RE = re.compile(rb'<Chunk\s+Name="140"[^>]*>')
CHUNK_TAG_RE = re.compile(rb"<(/?)Chunk\b[^>]*?(/?)>")
# Petroglyph component chunk IDs observed across stock _SHARED.SOB files:
# PositionComponent (-280295719), ActorAnimationComponent (806420605),
# NameComponent (2053167279), StructureComponent (-376668946).
# Stock DestructibleProps in _SHARED.SOB use ENEMYPLAYER faction, marker 33, team -1.
SOB_POS_ID = "-280295719"
SOB_ACTOR_ID = "806420605"
SOB_NAME_ID = "2053167279"
SOB_STRUCT_ID = "-376668946"
DEFAULT_SOB_FACTION = "ENEMYPLAYER"
DEFAULT_CAMPAIGN_MARKER = 33
DEFAULT_CAMPAIGN_TEAM = -1


def declarations(root):
    """Map unique region names to declared bit positions."""
    pairs = []
    for node in root.findall('.//Chunk[@Name="TERRAIN_REGION_INSTANCE_CHUNK"]'):
        name = text(node, 'Chunk[@Name="TERRAIN_REGION_INSTANCE_NAME"]/String')
        bit = int(text(node, './/MicroChunk[@Name="TERRAIN_REGION_INSTANCE_BITINDEX_MC"]/Int32'))
        pairs.append((name, integer(bit, 0, WORD.itemsize * 8 - 1)))
    require(len(set(dict(pairs).values())) == len(pairs), "duplicate region name or bit")
    return unique(pairs)


def _locations(root):
    for item in root.findall('.//Chunk[@Name="125"]'):
        key = int(text(item, 'Chunk[@Name="126"]/MicroChunk[@Name="GameModeClass::MAP_OBJECT_EDITOR_ID_MICROCHUNK"]/*'))
        field = one(item, 'Chunk[@Name="141"]/Chunk/MicroChunk[@Name="POSITION_DATAPACK_CHUNK"]/Vector3')
        yield key, field


def _chunk_140_close(raw):
    match = CHUNK_140_RE.search(raw)
    require(match is not None, "missing Chunk 140 in SOB")
    depth = 1
    for tag in CHUNK_TAG_RE.finditer(raw, match.end()):
        if tag.group(2):
            continue
        depth += -1 if tag.group(1) else 1
        if depth == 0:
            return tag.start()
    raise ValueError("unclosed Chunk 140 in SOB")


def _destructible_xml(rec, editor_id, seq, defaults, nl):
    cfg = defaults or {}
    faction = str(cfg.get("faction", DEFAULT_SOB_FACTION))
    marker = int(cfg.get("campaign_start_marker_id", DEFAULT_CAMPAIGN_MARKER))
    team = int(cfg.get("campaign_team_id", DEFAULT_CAMPAIGN_TEAM))
    col = " ".join(f"{float(v):.6f}" for v in cfg.get("color", (1.0, 1.0, 1.0)))
    ptype = str(rec["prop_type"])
    label_name = f"{ptype}_{seq:03d}"
    x, y, z, yaw = float(rec["x"]), float(rec["y"]), float(rec["z"]), float(rec["yaw_deg"])
    lines = [
        '\t\t<Chunk Name="125" Id="125">',
        '\t\t\t<Chunk Name="126" Id="126">',
        '\t\t\t\t<MicroChunk Name="GameModeClass::MAP_OBJECT_TYPE_NAME_MICROCHUNK" Id="3">',
        f"\t\t\t\t\t<String>{ptype}</String>",
        "\t\t\t\t</MicroChunk>",
        '\t\t\t\t<MicroChunk Name="GameModeClass::MAP_OBJECT_EDITOR_ID_MICROCHUNK" Id="30">',
        f"\t\t\t\t\t<Int32>{editor_id}</Int32>",
        "\t\t\t\t</MicroChunk>",
        '\t\t\t\t<MicroChunk Name="GameModeClass::MAP_OBJECT_FACTION_NAME_MICROCHUNK" Id="32">',
        f"\t\t\t\t\t<String>{faction}</String>",
        "\t\t\t\t</MicroChunk>",
        "\t\t\t</Chunk>",
        '\t\t\t<Chunk Name="141" Id="141">',
        '\t\t\t\t<Chunk Name="142" Id="142"><String>PositionComponent</String></Chunk>',
        f'\t\t\t\t<Chunk Name="{SOB_POS_ID}" Id="{SOB_POS_ID}">',
        '\t\t\t\t\t<MicroChunk Name="POSITION_DATAPACK_CHUNK" Id="0">',
        f"\t\t\t\t\t\t<Vector3>{x:.6f} {y:.6f} {z:.6f}</Vector3>",
        "\t\t\t\t\t</MicroChunk>",
        '\t\t\t\t\t<MicroChunk Name="FACING_DATAPACK_CHUNK" Id="1">',
        f"\t\t\t\t\t\t<Facing>0.000000 0.000000 {yaw:.6f}</Facing>",
        "\t\t\t\t\t</MicroChunk>",
        '\t\t\t\t\t<MicroChunk Name="HIDE_DATAPACK_CHUNK" Id="2"><Bool>false</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="Z_OFFSET_DATAPACK_CHUNK" Id="3"><Float>0.000000</Float></MicroChunk>',
        "\t\t\t\t</Chunk>",
        "\t\t\t</Chunk>",
        '\t\t\t<Chunk Name="141" Id="141">',
        '\t\t\t\t<Chunk Name="142" Id="142"><String>ActorAnimationComponent</String></Chunk>',
        f'\t\t\t\t<Chunk Name="{SOB_ACTOR_ID}" Id="{SOB_ACTOR_ID}">',
        '\t\t\t\t\t<MicroChunk Name="REFLECTS_DATAPACK_CHUNK" Id="0"><Bool>false</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="REFRACTS_DATAPACK_CHUNK" Id="1"><Bool>false</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="LOD_CUTOFF_DATAPACK_CHUNK" Id="2"><Int32>0</Int32></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="USE_ALTERNATE_MODEL_DATAPACK_CHUNK" Id="3"><Bool>false</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="ADD_TO_SCENE_DATAPACK_CHUNK" Id="7"><Bool>true</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="NEAR_CAMERA_FADE_CHUNK" Id="5"><Bool>false</Bool></MicroChunk>',
        f'\t\t\t\t\t<MicroChunk Name="MODEL_COLORIZATION_VALUE_CHUNK" Id="6"><Vector3>{col}</Vector3></MicroChunk>',
        "\t\t\t\t</Chunk>",
        "\t\t\t</Chunk>",
        '\t\t\t<Chunk Name="141" Id="141">',
        '\t\t\t\t<Chunk Name="142" Id="142"><String>NameComponent</String></Chunk>',
        f'\t\t\t\t<Chunk Name="{SOB_NAME_ID}" Id="{SOB_NAME_ID}">',
        f'\t\t\t\t\t<MicroChunk Name="NAME_DATAPACK_MICROCHUNK" Id="0"><String>{label_name}</String></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="GROUP_NAME_DATAPACK_MICROCHUNK" Id="1"><String></String></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="HINT_NAME_DATAPACK_MICROCHUNK" Id="2"><String></String></MicroChunk>',
        f'\t\t\t\t\t<MicroChunk Name="EDITOR_ID_DATAPACK_MICROCHUNK" Id="3"><Int32>{editor_id}</Int32></MicroChunk>',
        f'\t\t\t\t\t<MicroChunk Name="SOB_OBJ_COLOR_DATAPACK_MICROCHUNK" Id="4"><Vector3>{col}</Vector3></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="CAMPAIGN_START_MARKER_ID_MICROCHUNK" Id="5">',
        f"\t\t\t\t\t\t<Int32>{marker}</Int32>",
        "\t\t\t\t\t</MicroChunk>",
        '\t\t\t\t\t<MicroChunk Name="IS_CAMPAIGN_START_MARKER_MICROCHUNK" Id="6"><Bool>false</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="CAMPAIGN_TEAM_ID_MICROCHUNK" Id="7">',
        f"\t\t\t\t\t\t<Int32>{team}</Int32>",
        "\t\t\t\t\t</MicroChunk>",
        "\t\t\t\t</Chunk>",
        "\t\t\t</Chunk>",
        '\t\t\t<Chunk Name="141" Id="141">',
        '\t\t\t\t<Chunk Name="142" Id="142"><String>StructureComponent</String></Chunk>',
        f'\t\t\t\t<Chunk Name="{SOB_STRUCT_ID}" Id="{SOB_STRUCT_ID}">',
        '\t\t\t\t\t<MicroChunk Name="NAME_DATAPACK_CHUNK" Id="0"><String></String></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="SKIP_PLACEMENT_CHECKS_CHUNK" Id="1"><Bool>false</Bool></MicroChunk>',
        '\t\t\t\t\t<MicroChunk Name="SKIP_FRIENDLY_REGION_CHECK_CHUNK" Id="2"><Bool>false</Bool></MicroChunk>',
        "\t\t\t\t</Chunk>",
        "\t\t\t</Chunk>",
        "\t\t</Chunk>",
    ]
    return nl.join(lines) + nl


class Objects:
    """Rebuild literal vectors and region bytes between immutable unknown spans."""

    def __init__(self, path, data):
        """Associate parsed objects and region cells with literal source spans."""
        self.path = path
        self.data = data
        self.root, self.doc = parse_sob(path, data)
        self.slots = declarations(self.root)
        require(list(self.slots) == self.doc["regions"], "unexpected region declarations")
        self.locations = unique(_locations(self.root))
        self.spans = {}
        for node, m in zip(self.root.iter("Vector3"), VECTOR.finditer(data), strict=True):
            require(not len(node) and node.text == m[1].decode("ascii"), "unsupported vector encoding")
            self.spans[node] = m.span(1)
        grid = self.doc["region_grid"]
        require(grid is not None, "expected region grid")
        raw = one(self.root, './/Chunk[@Name="TERRAIN_REGION_BITS_DATA_64_CHUNK"]/Raw')
        require(not len(raw) and raw.text is not None, "expected region bytes")
        start = data.index(b"<Raw>") + len(b"<Raw>")
        end = start + len(raw.text)
        require(data.count(b"<Raw>") == 1 and data[start:end] == raw.text.encode(), "unsupported Raw layout")
        self.cells = np.frombuffer(unhexlify(raw.text), dtype=WORD).reshape(grid["rows"], grid["columns"])
        self.raw = raw
        self.spans[raw] = (start, end)

    def serialize(self):
        """Copy unknown chunks literally. Check that decoded bytes use a single hex case."""
        parts = []
        cursor = 0
        for node, (start, end) in sorted(self.spans.items(), key=lambda item: item[1]):
            parts.append(self.data[cursor:start])
            if node is self.raw:
                value = self.cells.tobytes().hex()
                if self.raw.text.isupper():
                    value = value.upper()
            else:
                value = node.text
            require(value.encode() == self.data[start:end], "unsupported mixed encoding or changed tree")
            parts.append(value.encode())
            cursor = end
        return b"".join([*parts, self.data[cursor:]])

    def bounds(self, bounds):
        """Reframe using exactly two literal vectors. Reparse and check all other fields."""
        raw = self.serialize()
        changes = []
        for key, (x, y) in zip(("MIN", "MAX"), bounds, strict=True):
            node = one(self.root, f'./Chunk/MicroChunk[@Name="GameModeClass::MAP_{key}_BOUNDS_CHUNK"]/Vector3')
            require(node.text.split()[-1] == "0.000000", "unexpected bounds height")
            left, right = self.spans[node]
            changes.append((left, right, f"{x:.6f} {y:.6f} 0.000000".encode()))
        for left, right, new in sorted(changes, reverse=True):
            raw = raw[:left] + new + raw[right:]
        updated = Objects(self.path, raw)
        require(
            updated.doc == {**self.doc, "sha256": sha256(raw).hexdigest(), "bounds": [list(pair) for pair in bounds]},
            "changed objects",
        )
        return updated.serialize()

    def move(self, key, axis, value):
        """Change one world coordinate on a leaf. Never detach a child from a spawner."""
        require(integer(key, 0, 2**31 - 1) in self.locations, "unknown top-level object")
        require(axis in tuple(AXES), "expected x, y or z")
        target = f"{self.path.name}#{key}"
        require(all(item["parent"] != target for item in self.doc["objects"]), "spawner has children")
        pos = AXES.index(axis)
        old = self.locations[key]
        tokens = list(re.finditer(r"\S+", old.text))
        require(len(tokens) == len(AXES), "invalid coordinate vector")
        token = tokens[pos]
        new = f"{number(value, -1e9, 1e9):.6f}"
        require(float(new) != float(token[0]), "coordinate unchanged")
        if axis != "z":
            low, high = self.doc["bounds"]
            number(float(new), low[pos], high[pos])
        left = self.spans[old][0]
        blob = self.serialize()
        result = blob[: left + token.start()] + new.encode() + blob[left + token.end() :]
        updated = Objects(self.path, result)
        require(
            updated.serialize() == result and updated.locations[key].text.split()[pos] == new, "coordinate readback"
        )
        return result

    def clear(self, name, column, row):
        """Erase one declared swatch at a raster address; never assign overlapping territory."""
        height, width = self.cells.shape
        y = integer(row, 0, height - 1)
        x = integer(column, 0, width - 1)
        require(name in self.slots, "unknown region")
        mask = 1 << self.slots[name]
        original = int(self.cells[y, x])
        require(original & mask, "region not present")
        cells = self.cells.copy()
        cells[y, x] = original ^ mask
        return self.regions(cells)

    def regions(self, cells):
        """Serialize bit removals only, without changing any undeclared field."""
        require(
            isinstance(cells, np.ndarray) and cells.dtype == WORD and cells.shape == self.cells.shape, "bad region grid"
        )
        edits = self.cells ^ cells
        mask = np.uint64(sum(1 << bit for bit in self.slots.values()))
        require(not (edits & ~mask).any() and not (edits & cells).any(), "only declared bit removals")
        raw = cells.tobytes().hex()
        if self.raw.text.isupper():
            raw = raw.upper()
        start, end = self.spans[self.raw]
        data = self.serialize()
        result = data[:start] + raw.encode() + data[end:]
        updated = Objects(self.path, result)
        require(updated.serialize() == result and np.array_equal(updated.cells, cells), "region readback")
        return result

    def destructibles(self, allowed_types=None):
        """Read top-level SOB objects with positions and FACING yaw (filtered by allowed_types if given)."""
        allowed = None if allowed_types is None else set(allowed_types)
        found = []
        for item in self.root.findall('.//Chunk[@Name="140"]/Chunk[@Name="125"]'):
            otype = item.findtext(
                'Chunk[@Name="126"]/MicroChunk[@Name="GameModeClass::MAP_OBJECT_TYPE_NAME_MICROCHUNK"]/String'
            )
            if not otype or (allowed is not None and otype not in allowed):
                continue
            pos = item.findtext('Chunk[@Name="141"]/Chunk/MicroChunk[@Name="POSITION_DATAPACK_CHUNK"]/Vector3')
            if pos is None:
                require(allowed is None, "missing destructible position")
                continue
            face = item.findtext('Chunk[@Name="141"]/Chunk/MicroChunk[@Name="FACING_DATAPACK_CHUNK"]/Facing')
            px, py, pz = (float(v) for v in pos.split())
            yaw = float(face.split()[-1]) if face else 0.0
            found.append({"type": otype, "x": px, "y": py, "z": pz, "yaw_deg": yaw})
        return found

    def append_destructibles(self, records, defaults=None):
        """Append verified four-component DestructibleProp chunks and confirm round-trip decode."""
        raw = self.serialize()
        if not records:
            return raw
        used_ids = [int(obj["id"].rsplit("#", 1)[1]) for obj in self.doc["objects"]]
        next_id = max(used_ids, default=0) + 1
        nl = "\r\n" if b"\r\n" in raw else "\n"
        insert_at = _chunk_140_close(raw)
        xml = "".join(_destructible_xml(rec, next_id + i, i + 1, defaults, nl) for i, rec in enumerate(records))
        prefix = b"" if raw[:insert_at].endswith((b"\n", b"\r")) else nl.encode("ascii")
        updated_raw = raw[:insert_at] + prefix + xml.encode("utf-8") + raw[insert_at:]
        updated = Objects(self.path, updated_raw)
        require(updated.serialize() == updated_raw, "sob round-trip mismatch")
        require(updated.doc["bounds"] == self.doc["bounds"], "sob bounds changed")
        require(updated.doc["regions"] == self.doc["regions"], "sob regions changed")
        require(np.array_equal(updated.cells, self.cells), "sob region grid changed")
        require(len(updated.doc["objects"]) == len(self.doc["objects"]) + len(records), "sob object count mismatch")
        return updated_raw
