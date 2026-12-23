"""One TEST skirmish. Never bind the campaign instance of this same field."""

from copy import deepcopy
from pathlib import Path
from xml.etree import ElementTree as ET

from tools.maps.fields import deploy
from tools.maps.mapformat import advance, route
from tools.twwf import package
from tools.twwf.validation import one, require

GUIDE = "docs/tests/breach.md"
STEM = "V2_THIONVILLE_EXT_SLICE2_ALLIED_1916"
FIELD = "Data/XML/V2_Breach.xml"
ORDER = "Data/XML/V2_Parapet.xml"
WORDS = "mod/Data/Text/V2_Breach.tsv"
PINS = "maps/bezonvaux/network.json"
PLAN = "maps/bezonvaux/salient.json"
PARTS = ("Beach", "Landing", "Work", "Wound", "Links", "Companies", "Pivot", "Rampart", "Volley")


def entry(template):
    """Keep both claim pairs, not the optional player layout question."""
    require(Path(route.TEMPLATE).read_bytes() == template, "uncommitted field entry")
    body = deploy.map_script(deploy.WAIST)
    stock = deploy.WAIST.encode()
    question = b"MapData.UsePLayerTenchData = true"
    require(body.count(stock) == deploy.STEM_REFERENCES + template.count(b"Bellicourt:"), "unexpected stem")
    require(body.count(question) == 1, "unexpected template question")
    body = body.replace(stock, STEM.encode()).replace(question, b"MapData.UsePLayerTenchData = false")
    return body + b"\nrequire('MapScripts.V2_TESTBreach')(instance)\n"


def bindings(data):
    """Keep source symbols unique. Remap only the isolated kit, never Drill."""
    root = ET.fromstring(data["mod/" + FIELD])
    field = one(root, "Instance")
    require(field.get("Name") == "V2_BREACH", "wrong instance")
    field.set("Name", STEM)
    files = route.registration(STEM, package.xml_bytes(root), FIELD)
    config = ET.fromstring(files[package.CONFIG])
    group = ET.SubElement(one(config, "ModConfig"), "AdditionalGameObjectXMLFiles")
    ET.SubElement(group, "Entry").text = Path(ORDER).name
    files[package.CONFIG] = package.xml_bytes(config)
    words = package.fallback_labels(data[WORDS])
    event = ET.fromstring(data["mod/" + ORDER])
    order = one(event, "ObjectTypeClass")
    require(order.get("Name") == "V2_TURN_AT_X", "wrong order")
    receipt = deepcopy(order)
    receipt.set("Name", "V2_X_RESTORED")
    event.append(receipt)
    expected = {"TEXT_" + STEM, "TEXT_" + STEM + "_DESC"}
    for card, prefix in ((order, "TEXT_V2_BREACH_"), (receipt, "TEXT_V2_CHECK_")):
        for node in card.iter():
            if node.text and node.text.startswith("TEXT_V2_X_"):
                node.text = node.text.replace("TEXT_V2_X_", prefix)
                expected.add(node.text)
    for node in one(one(receipt, "StrategicEventComponent"), "TacticalModeScriptSettings"):
        node.text = node.text.replace("V2_X_TURN", "V2_X_CHECK").replace("V2_X_KEEP", "V2_X_STOP")
    require(words.keys() == expected, "missing order text")
    files[ORDER] = package.xml_bytes(event)
    files[package.CSV] = package.english_table(words)
    return files


def payload(rev):
    """Reuse the pinned network export and its empty southern layouts verbatim."""
    scripts = [f"tools/lua/V2_TEST{name}.lua" for name in PARTS]
    carry = package.LUA + "V2/Mechanics/carry.lua"
    inputs = [PINS, PLAN, WORDS, route.TEMPLATE, *scripts]
    data = package.snapshot(rev, inputs + ["mod/" + k for k in (FIELD, ORDER, package.META, carry)])
    files = bindings(data)
    files[package.META] = data["mod/" + package.META]
    files[route.SCRIPTS + STEM + ".lua"] = entry(data[route.TEMPLATE])
    files[carry] = data["mod/" + carry]
    files.update({route.SCRIPTS + Path(k).name: data[k] for k in scripts})
    package._settlement(files, rev, "parapet", "Breach")
    layers = advance.baked(package.WORK / "network", data[PINS], data[PLAN], package.WORK / "game/ModTools/src")
    require(files.keys().isdisjoint(layers), "overlapping assets")
    for suffix in ("", "_PLAYER"):
        require(
            layers[f"{package.LUA}TrenchTemplates/{STEM}_TMP_SOUTH_000{suffix}.lua"] == deploy.template([]),
            "friendly preseed",
        )
    return files | layers


def archive(rev, out, validate):
    """Only lead seals the skirmish, after review."""
    files = payload(rev)
    package._test_identity(files, "breach", "Bezonvaux. Rehearse and turn X.", "TURN AT X", "SKIRMISH ONLY")
    return package._test_archive(rev, out, files, "breach", validate)
