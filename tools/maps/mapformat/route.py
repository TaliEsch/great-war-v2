"""A single offline four-claim field, paid trench templates and a private route reader."""

import json
import re
import subprocess
from math import dist
from pathlib import Path
from xml.etree import ElementTree as ET

from tools.maps import mapio, skirmish
from tools.maps.fields import deploy
from tools.twwf import package
from tools.twwf.validation import integer, label, one, require, text, unique

from . import reopen, zones
from .cpd import RESERVE_LANE, Passability
from .sob import Objects

POINT_SIZE = 2
RUN_SIZE = 3
CARD = "Data/XML/V2_Crossing.xml"
WORDS = "Data/Text/V2_Crossing.tsv"
COMPANIES = "tools/lua/V2_TESTCompanies.lua"
VISITOR = "tools/lua/V2_TESTArrival.lua"
READER = "tools/lua/V2_TESTRoute.lua"
TEMPLATE = "tools/maps/studio/V2_BELLICOURT_00.lua"
SCRIPTS = package.LUA + "MapScripts/"


def recipe(stem, data):
    """Require a closed inventory and numeric template and reader inputs, never free Lua."""
    require(re.fullmatch(r"V2_[A-Z0-9_]+", label(stem)), "bad field")
    doc = json.loads(data, object_pairs_hook=unique)
    require(isinstance(doc, dict) and doc.keys() == {"pins", "starts", "flag", "radius"}, "route fields")
    names = {f"{stem}_{part}.{suffix}" for part in ("CTRL", "SHARED") for suffix in ("sob", "gpd", "cpd")}
    pins = doc["pins"]
    require(isinstance(pins, dict) and pins.keys() == names | {stem + ".ted", stem + ".tga"}, "field layers")
    require(all(re.fullmatch("[a-f0-9]{64}", label(pin)) for pin in pins.values()), "layer digest")
    starts = doc["starts"]
    require(isinstance(starts, dict) and starts.keys() == set(skirmish.CLAIMS.values()), "expected four starts")
    runs(starts)
    require(isinstance(doc["flag"], list) and len(doc["flag"]) == POINT_SIZE, "flag position")
    u, v = doc["flag"]
    integer(u, -20000, 20000)
    integer(v, -20000, 20000)
    integer(doc["radius"], 1, 1000)
    return doc


def runs(starts):
    """Require fixed triples and valid firing trench lattice sites."""
    for run in starts.values():
        require(isinstance(run, list) and len(run) == RUN_SIZE, "run triple")
        x, y, bend = run
        integer(bend, -1, 1)
        require(
            deploy.lattice(integer(x, -20000, 20000), integer(y, -20000, 20000)),
            "trench lattice",
        )


def art(folder, pins):
    """Read only the reviewed independent flat copies from the private room."""
    mapio.private(folder, exact=True)
    require({p.name for p in folder.iterdir()} == pins.keys(), "unexpected staging inventory")
    assets = {}
    for name, pin in pins.items():
        key = "Data/Art/Textures/SRGB/" + name if name.endswith(".tga") else mapio.asset(name)
        path = folder / name
        mapio.private(path, False, exact=True)
        assets[key] = reopen.member(path, pin)
    return assets


def registration(stem, raw, card=CARD):
    """Bind one ordinary skirmish only; supply no campaigns, variants or selector."""
    root = ET.fromstring(raw)
    node = one(root, "Instance")
    require(
        root.tag == "Instances"
        and len(root) == 1
        and node.attrib == {"Name": stem, "Variant": "Base_SimpleRTS_Skirmish_Instance"},
        "unexpected registration",
    )
    expected = {
        "IsDeveloper": "false",
        "IsMultiplayerMap": "false",
        "MapFileName": stem + ".ted",
        "ServerObjectFileName": stem + "_CTRL.sob",
        "ArtServerObjectFileName": stem + "_SHARED.sob",
        "PassabilityFilePrefix": stem + "_SHARED",
        "PreviewLoadingTextureName": stem + ".tga",
        "LocationNameTextID": "TEXT_" + stem,
        "LocationDescriptionTextID": "TEXT_" + stem + "_DESC",
        "MPSkirmishAttackerFaction": "Faction1",
        "MPSkirmishDefenderFaction": "Faction2",
        "MPSkirmishTechLevel": "2",
    }
    require(all(text(node, k) == v for k, v in expected.items()), "field binding")
    extra = {"LoadingTextureNames", "RandomLoadingTextIDs", "MapFlagPosition"}
    require(unique((item.tag, item) for item in node).keys() == expected.keys() | extra, "unexpected field element")
    ET.SubElement(node, "LuaMapScriptName").text = rf"lua\MapScripts\{stem}.lua"
    config = ET.fromstring("<ModConfigs><ModConfig><AdditionalInstancesXMLFiles/></ModConfig></ModConfigs>")
    ET.SubElement(one(config, "ModConfig/AdditionalInstancesXMLFiles"), "Entry").text = Path(card).name
    return {card: package.xml_bytes(root), package.CONFIG: package.xml_bytes(config)}


def _anchor(assets, stem):
    def objects(suffix):
        name = stem + suffix + ".sob"
        return Objects(Path(name), assets[mapio.asset(name)])

    control, shared = objects("_CTRL"), objects("_SHARED")
    plane = Passability(assets[mapio.asset(stem + "_SHARED.cpd")])
    return anchors(control, shared, plane, skirmish.ANCHOR_COUNT)


def anchors(control, shared, plane, expected):
    """Read the six control sites and a declared population of reinforcement magnets."""
    require(
        control.doc["bounds"] == shared.doc["bounds"] and shared.cells.T.shape == plane.movement.shape,
        "different frames",
    )
    flags = unique(
        (skirmish.CLAIMS[o["type"]], o["xyz"][:2]) for o in control.doc["objects"] if o["type"] in skirmish.CLAIMS
    )
    require(flags.keys() == set(skirmish.CLAIMS.values()), "missing flag")
    starts = unique((o["name"], o["xyz"][:2]) for o in control.doc["objects"] if o["type"] == skirmish.MARKER)
    exits = [o["xyz"][:2] for o in shared.doc["objects"] if o["type"] == skirmish.MAGNET]
    require(
        starts.keys() == skirmish.STARTS.keys() and len(flags) + len(exits) + len(starts) == expected,
        "missing rear",
    )
    obstacles = [
        (q, limit)
        for points, limit in [
            (starts.values(), deploy.COMMAND_MARGIN),
            (exits, deploy.EXIT_MARGIN),
            (flags.values(), deploy.FLAG_MARGIN),
        ]
        for q in points
    ]
    return flags, shared, plane, obstacles


def clear(shared, plane, point, sector):
    """Require a passable, unreserved site with exactly the expected owner."""
    i, j = zones.cell(plane.movement.shape, point)
    bits = int(shared.cells[j, i])
    owners = {
        name for name, slot in shared.slots.items() if name.startswith("Capturable_Region_") and bits & (1 << slot)
    }
    require(
        owners == {sector} and not plane.primary[i, j, 1 : RESERVE_LANE + 1].any(),
        f"blocked or unowned {sector}: {point}",
    )


def pieces(size, side, run):
    """A zero bend offers just the firing trench, with no adjacent segment."""
    x, y, bend = run
    pair = deploy.pair(size, side, (x, y, bend or 1))
    yield next(pair)
    if bend:
        yield from pair


def layouts(spec, stem, layers, size):
    """Sample each offered basic and bend on owned ground clear of CPD path and reserve marks."""
    flags, shared, plane, obstacles = _anchor(layers, stem)
    require(tuple(spec["flag"]) == tuple(flags["B"]), "east flag mismatch")
    return templates(spec["starts"], stem, size, (shared, plane, obstacles))


def templates(starts, stem, size, field):
    """Campaign advances leave both southern tables empty. Only skirmishes provide four wings."""
    require(set(starts) in ({"X", "Y"}, set(skirmish.CLAIMS.values())), "incomplete wings")
    shared, plane, obstacles = field
    result = {}
    occupied, centres = [], []
    southern = "AB" if "A" in starts else ""
    for direction, wings, owner in [("SOUTH", southern, "Allied"), ("NORTH", "XY", "German")]:
        records = []
        for i, wing in enumerate(wings, 1):
            current = []
            for kind, angle, centre, points in pieces(size, direction[0], starts[wing]):
                require(all(dist(centre, c) > deploy.CENTRE_GAP for c in centres), "overlapping centres")
                centres.append(centre)
                for point in points:
                    require(all(dist(point, p) > deploy.PIECE_GAP for p in occupied), "overlapping offers")
                    require(
                        all(dist(point, q) >= limit for q, limit in obstacles), f"protected start or flag near {point}"
                    )
                    clear(shared, plane, point, f"Capturable_Region_{owner}_{i:02}")
                records.append((kind, centre, angle))
                current.extend(points)
            occupied.extend(current)
        template = deploy.template(records)
        for suffix in ("", "_PLAYER"):
            result[f"{package.LUA}TrenchTemplates/{stem}_TMP_{direction}_000{suffix}.lua"] = template
    return result


def assemble(rev, folder, src):
    """Snapshot the new registration and reuse the played four-claim entry and template format."""
    field = mapio.MODEL["route"]
    stem = mapio.MODEL["files"][field]
    path = f"maps/{field}/route.json"
    data = package.snapshot(rev, [path, READER, TEMPLATE, "mod/" + CARD, "mod/" + WORDS, "mod/" + package.META])
    spec = recipe(stem, data[path])
    layers = art(folder, spec["pins"])
    offers = layouts(spec, stem, layers, deploy.reference(src))
    args = [stem, *map(str, spec["starts"]["B"][:2]), str(spec["radius"])]
    return layers | offers | script(data, args, CARD, WORDS, ""), args


def script(data, args, card, words, lanes):
    """Attach an ordinary four-claim skirmish and its private objective rows."""
    stem = args[0]
    # Reuse the played four-claim generator but reject a stale working copy or drifted bindings.
    template = data[TEMPLATE]
    require(Path(TEMPLATE).read_bytes() == template, "uncommitted entry template")
    source = deploy.map_script(deploy.WAIST)
    references = template.count(b"Bellicourt:") + deploy.STEM_REFERENCES
    require(source.count(deploy.WAIST.encode()) == references, "unexpected field references")
    entry = source.replace(deploy.WAIST.encode(), stem.encode())
    if lanes:
        lanes += ", require('MapScripts.V2_TESTArrival'), require('MapScripts.V2_TESTCompanies')"
    hook = f"\nrequire('MapScripts.V2_TESTRoute')('{stem}', 'COMPANY_INFANTRY_BRITISH', {', '.join(args[1:])}{lanes})\n"
    labels = package.fallback_labels(data["mod/" + words])
    require(labels.keys() == {"TEXT_" + stem, "TEXT_" + stem + "_DESC"}, "field text IDs")
    blobs = {
        package.META: data["mod/" + package.META],
        package.CSV: package.english_table(labels),
        SCRIPTS + stem + ".lua": entry + hook.encode("ascii"),
        SCRIPTS + Path(READER).name: data[READER],
    }
    if lanes:
        blobs[SCRIPTS + Path(COMPANIES).name] = data[COMPANIES]
        blobs[SCRIPTS + Path(VISITOR).name] = data[VISITOR]
    return registration(stem, data["mod/" + card], card) | blobs


def replay(lua, root, src, args):
    """Run extracted entry, stock HUD builder and read-only fault cases."""
    subprocess.run(
        [lua, "tools/lua/test_route.lua", str(root / package.LUA) + "/", str(src / "lua") + "/", *args],
        cwd=package.ROOT,
        check=True,
    )
