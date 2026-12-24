"""Identity of a single passive, three-component TED scenery record."""

from tools.twwf.validation import integer, require

from . import scene
from .ted_content import _name, fields

HEADER, LABEL = 126, 142
ACTOR, NAME = 806420605, 2053167279
COMPONENTS = ((ACTOR, "ActorAnimationComponent"), (NAME, "NameComponent"), (scene.TRANSFORM, "PositionComponent"))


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
