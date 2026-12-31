"""Read private seasonal TED decorations. Nothing is inferred from a mesh name prefix."""

import struct
from collections import Counter
from dataclasses import dataclass
from itertools import combinations
from math import dist, hypot, isfinite
from xml.etree import ElementTree

from tools.twwf.validation import require, unique

from . import cpd, scene, scenery, ted, zones
from .cpd import CELL_SIZE
from .ted_content import _name, fields

# Exact object -> visual links only. No templates, ruins, scripts or destruction meshes.
HOUSES = {
    "House_01": "House_01A",
    "House_03": "House_03A",
    "House_04": "House_04A",
    "House_04C": "House_04C",
    "House_06": "House_06_Old",
}
WALLS = {"RockFence": "RockFenceA_00", "RockFenceB_00": "RockFenceB_00", "RockFenceEnd_00": "RockFenceEnd_00"}
MODELS = {
    f"P_FARMS_{k}".upper(): f"P_FARMS_{v}.ALO".upper() for k, v in {**HOUSES, **WALLS, "Barm_00": "Barm_00"}.items()
}
PAIR_RANGE = 1200  # Keep neighbours within one junction search radius together.


@dataclass(frozen=True)
class Prop:
    """One qualified instance; the radius includes one extra cell around the visual."""

    kind: str
    xy: tuple
    item: tuple
    radius: float
    sheet: str = ""


def _xy(node):
    require(all(len(node.findall(k)) == 1 for k in "XY"), "missing or ambiguous axis")
    x, y = (float(node.findtext(k)) for k in "XY")
    require(isfinite(x) and isfinite(y), "nonfinite model bounds")
    return x, y


def _radius(obj, bounds):
    require(
        obj.attrib == {"Name": obj.attrib["Name"], "Classification": "Decoration"}
        and [c.tag for c in obj] == ["ActorAnimationComponent"],
        "not a passive decoration",
    )
    actor = obj[0]
    require(
        not actor.attrib
        and [c.tag for c in actor] == ["AssetName", "Scale"]
        and not any(len(c) or c.attrib for c in actor),
        "unexpected visual behaviour",
    )
    asset = MODELS[obj.attrib["Name"].upper()]
    require(actor.findtext("AssetName").upper() == asset and asset in bounds, "missing or changed visual")
    scale = float(actor.findtext("Scale"))
    model = bounds[asset]
    require(len(model.findall("Extent")) == 1 and len(model.findall("Center")) <= 1, "ambiguous model bounds")
    x, y = _xy(model.find("Extent"))
    require(x > 0 and y > 0 and isfinite(scale) and scale > 0, "unknown extent or scale")
    offset = _xy(model.find("Center")) if model.find("Center") is not None else (0, 0)
    return (hypot(x, y) + hypot(*offset)) * scale


def _index(path, tag, keys):
    root = ElementTree.parse(path).getroot()
    return unique((o.attrib["Name"].upper(), o) for o in root.findall(tag) if o.get("Name", "").upper() in keys)


def radii(props_xml, bounds_xml):
    """Resolve exact Decoration links and yaw-independent horizontal extents before instance scaling."""
    props = _index(props_xml, "ObjectTypeClass", MODELS)
    models = _index(bounds_xml, "ModelBoundsTypeClass", MODELS.values())
    return {k: _radius(o, models) for k, o in props.items()}


def _instance(item):
    actor, name, pos = map(fields, scenery.components(item))
    require(
        set(actor) == set(range(8)) - {4} and set(name) == set(range(8)) and set(pos) == set(range(4)),
        "unverified scenery fields",
    )
    # Admit only the observed passive flags and null references, not arbitrary component payloads.
    require(
        _name(name[0])
        and name[1] == name[2] == bytes(2)
        and name[5] == scene.UINT.pack(33)
        and name[6] == bytes(1)
        and name[7] == bytes([255]) * 4,
        "unexpected scenery references",
    )
    require(
        all(actor[k] in (b"\x00", b"\x01") for k in (0, 1))
        and actor[2] == bytes(4)
        and actor[3] == actor[5] == pos[2] == bytes(1)
        and actor[7] == b"\x01",
        "unexpected scenery flags",
    )
    pitch, roll, yaw = scene.XYZ.unpack(pos[1])
    scale = scene.XYZ.unpack(name[4])
    require(all(isfinite(v) and v > 0 for v in scale) and actor[6] in (name[4], bytes(12)), "ambiguous scenery scale")
    if pitch or roll or not isfinite(yaw) or struct.unpack("<f", pos[3])[0]:
        return None
    return max(scale)


def _clear(grids, xy, radius):
    w, h = grids[0].shape[:2]
    i, j = zones.cell((w, h), xy)
    n = int(radius // CELL_SIZE) + 1
    if min(i, j, w - i - 1, h - j - 1) < n:
        return False
    return not any(g[i - n : i + n + 1, j - n : j + n + 1, 1].any() for g in grids)


def _groups(qualified):
    # Connect only the playable, level members of a stock row. Never split a pair to make it fit.
    while qualified:
        group = [qualified.pop(0)]
        for prop in group:
            near = [q for q in qualified if dist(prop.xy, q.xy) <= PAIR_RANGE]
            group.extend(near)
            qualified = [q for q in qualified if q not in near]
        require(
            all(dist(a.xy, b.xy) > a.radius + b.radius for a, b in combinations(group, 2)),
            "overlapping donor footprints",
        )
        yield tuple(group)


def _read(path, sizes, counts):
    terrain = ted.Terrain(path.read_bytes())
    items = list(scene._props(terrain))
    ids = Counter(scenery.uid(o) for _, _, o, _ in items)
    counts["objects"] += len(items)
    counts["repeated_ids"] += len(items) - len(ids)
    grids = []
    qualified = []
    for uid, xyz, item, _ in items:
        head = fields(scene._child(item, scenery.HEADER))
        kind = _name(head[3])
        if kind not in MODELS:
            continue
        counts[kind] += 1
        require(
            set(head) == {3, 30, 32} and _name(head[32]) == "HUMANPLAYER" and kind in sizes,
            "unverified scenery header or visual",
        )
        scale = _instance(item)
        if not scale or ids[uid] != 1 or "FENCE" in kind:
            counts["offset_or_ambiguous_or_wall"] += 1
            continue
        radius = sizes[kind] * scale + CELL_SIZE
        if not grids:
            paths = path.with_suffix(".CPD"), path.with_name(path.stem.removesuffix("_1916") + "_SHARED.CPD")
            grids = [cpd.stock_grid(p.read_bytes(), terrain.shape[::-1]) for p in paths]
        if _clear(grids, xyz[:2], radius):
            qualified.append(Prop(kind, xyz[:2], item, radius, path.name))
        else:
            counts["unclear_ground"] += 1
    return list(_groups(qualified))


def stock(stock_dir, props_xml, bounds_xml):
    """Return eligible groups from 1916 stock; require dated and shared CPD clearance."""
    sizes = radii(props_xml, bounds_xml)
    counts = Counter()
    groups = []
    for path in sorted(stock_dir.glob("*_1916.TED")):
        counts["sheets"] += 1
        groups.extend(_read(path, sizes, counts))
    require(groups, "no eligible farmsteads")
    return groups, dict(counts)
