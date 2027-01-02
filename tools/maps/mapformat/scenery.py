"""Identity and construction of passive, three-component TED scenery records."""

import struct

from tools.twwf.validation import integer, require, unique

from . import scene, ted
from . import ted_container as chunks
from .ted_content import SHORT, _name, fields

HEADER, LABEL = 126, 142
ACTOR, NAME = 806420605, 2053167279
COMPONENTS = ((ACTOR, "ActorAnimationComponent"), (NAME, "NameComponent"), (scene.TRANSFORM, "PositionComponent"))
# Engine defaults: passive TED decorations belong to HUMANPLAYER with campaign marker slot 33 and team -1.
DEFAULT_FACTION = "HUMANPLAYER"
DEFAULT_CAMPAIGN_MARKER = 33
DEFAULT_CAMPAIGN_TEAM = -1


def components(item):
    """Return the actor, name and position blocks in the observed decoration layout."""
    require(
        item[0] == scene.OBJECT and [k for k, _ in item[1]] == [HEADER, *([scene.COMPONENT] * len(COMPONENTS))],
        "unexpected scenery layout",
    )
    blocks = []
    for node, (tag, label) in zip(item[1][1:], COMPONENTS, strict=True):
        require(
            [k for k, _ in node[1]] == [LABEL, tag] and _name(scene._child(node, LABEL)) == label,
            "unexpected scenery component",
        )
        blocks.append(scene._child(node, tag))
    return blocks


def _id(block, key):
    raw = fields(block).get(key, b"")
    require(len(raw) == scene.UINT.size, "bad scenery identifier")
    return scene.UINT.unpack(raw)[0]


def uid(item):
    """Read a verified UID, never silently taking the header over the name component."""
    _, name, _ = components(item)
    value = _id(scene._child(item, HEADER), 30)
    require(value == _id(name, 3), "inconsistent scenery identifiers")
    return value


def with_uid(item, uid):
    """Assign both copies on fresh scenery; leave the non-unique display name intact."""
    _, name, _ = components(item)
    packed = scene.UINT.pack(integer(uid, high=0xFFFFFFFF))
    header = scene._field(scene._child(item, HEADER), 30, packed)
    _, actor, identity, position = item[1]
    updated = scene._replace(identity, NAME, scene._field(name, 3, packed))
    return scene.OBJECT, [(HEADER, header), actor, updated, position]


def _len_str(value):
    raw = value.encode("ascii")
    return SHORT.pack(len(raw)) + raw


def _field(key, payload):
    return bytes((key, len(payload))) + payload


def build(prop_type, pose, item_uid, *, display_name=None, defaults=None):
    """Construct a verified passive three-component TED decoration record from (x, y, z, yaw_deg)."""
    x, y, z, yaw_deg = pose
    cfg = defaults or {}
    faction = str(cfg.get("faction", DEFAULT_FACTION))
    marker = int(cfg.get("campaign_start_marker_id", DEFAULT_CAMPAIGN_MARKER))
    team = int(cfg.get("campaign_team_id", DEFAULT_CAMPAIGN_TEAM))
    color = scene.XYZ.pack(*(float(v) for v in cfg.get("color", (1.0, 1.0, 1.0))))
    packed_uid = scene.UINT.pack(integer(item_uid, high=0xFFFFFFFF))
    label_name = display_name or f"{prop_type}_{item_uid}"
    header = _field(3, _len_str(prop_type)) + _field(30, packed_uid) + _field(32, _len_str(faction))
    actor = (
        _field(0, b"\x00")
        + _field(1, b"\x00")
        + _field(2, scene.UINT.pack(0))
        + _field(3, b"\x00")
        + _field(7, b"\x01")
        + _field(5, b"\x00")
        + _field(6, color)
    )
    name = (
        _field(0, _len_str(label_name))
        + _field(1, SHORT.pack(0))
        + _field(2, SHORT.pack(0))
        + _field(3, packed_uid)
        + _field(4, color)
        + _field(5, scene.UINT.pack(marker))
        + _field(6, b"\x00")
        + _field(7, struct.pack("<i", team))
    )
    pos = (
        _field(0, scene.XYZ.pack(float(x), float(y), float(z)))
        + _field(1, scene.XYZ.pack(0.0, 0.0, float(yaw_deg)))
        + _field(2, b"\x00")
        + _field(3, struct.pack("<f", 0.0))
    )
    node = (
        scene.OBJECT,
        [
            (HEADER, header),
            *(
                (scene.COMPONENT, [(LABEL, _len_str(comp_label)), (tag, block)])
                for (tag, comp_label), block in zip(COMPONENTS, (actor, name, pos), strict=True)
            ),
        ],
    )
    return with_uid(node, item_uid)


def append(terrain, additions):
    """Append verified scenery records to TED group 2 and confirm round-trip decode."""
    existing = [item for _, _, item, _ in scene._props(terrain)]
    last = max((uid(item) for item in existing), default=0)
    added = [
        build(
            rec["prop_type"],
            (rec["x"], rec["y"], rec["z"], rec["yaw_deg"]),
            last + idx,
            display_name=f"{rec['prop_type']}_{idx:03d}",
            defaults=rec.get("defaults"),
        )
        for idx, rec in enumerate(additions, 1)
    ]
    all_nodes = existing + added
    groups = list(terrain.groups)
    groups[2] = chunks.streams((140, all_nodes))
    data = chunks.encode(groups)
    verify = ted.Terrain(data)
    placed = [item for _, _, item, _ in scene._props(verify)]
    unique((uid(item), item) for item in placed)
    require(len(placed) == len(all_nodes), "ted scenery count mismatch")
    return data
