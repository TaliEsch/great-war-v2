"""Private TEST: a scheduled pair of campaign windows, never an outcome selector."""

import json
import re
import subprocess
from datetime import date
from pathlib import Path
from xml.etree import ElementTree as ET

from tools.maps import mapio, variant
from tools.maps.thionville import layout, readback
from tools.twwf import package
from tools.twwf.validation import integer, label, one, require, text, unique

INSTANCES = "Data/XML/V2_TESTEdgeInstances.xml"
REGIONS = "Data/XML/V2_TESTEdgeRegions.xml"
ENDPOINTS = 2
FIELD = mapio.MODEL["ground"]
STEM = mapio.MODEL["files"][FIELD]
RECIPE = mapio.ROOT / "maps" / FIELD / "ground.json"
require(RECIPE.resolve() == RECIPE and RECIPE.is_file(), "nonlocal campaign recipe")


def recipe(doc):
    """Check one directed campaign pair and the exact art inventory."""
    headers = {"title", "subtitle", "description"}
    require(
        isinstance(doc, dict) and doc.keys() == headers | {"windows", "pins", "source", "target", "dig"}, "ground keys"
    )
    for key in headers:
        label(doc[key])
    require(integer(doc["source"], 1) != integer(doc["target"], 1), "same region")
    dig = doc["dig"]
    require(isinstance(dig, dict) and dig.keys() == headers | {"strip"}, "dig keys")
    for key in headers:
        label(dig[key])
    strip = dig["strip"]
    require(isinstance(strip, list) and len(strip) == ENDPOINTS, "dig strip")
    require(integer(strip[0], -20000, 20000) < integer(strip[1], -20000, 20000), "reversed strip")
    visits = doc["windows"]
    require(
        isinstance(visits, list)
        and all(re.fullmatch("[A-Z]+", label(w)) for w in visits)
        and len(visits) == len(set(visits)) == len(package.FRONT_TAGS),
        "unsafe window",
    )
    expected = {
        f"{STEM}_{w}_{role}.{ext}" for w in visits for role in ("CTRL", "SHARED") for ext in ("sob", "cpd", "gpd")
    }
    pins = doc["pins"]
    require(isinstance(pins, dict) and pins.keys() == expected | {STEM + ".ted"}, "layer names")
    require(all(re.fullmatch("[0-9a-f]{64}", label(pin)) for pin in pins.values()), "layer pin")
    return doc


GROUND = recipe(json.loads(RECIPE.read_bytes(), object_pairs_hook=unique))
FAMILY = STEM + "_ALLIED"
WINDOWS = GROUND["windows"]
SOURCE = GROUND["source"]
TARGET = GROUND["target"]
PINS = GROUND["pins"]
SCRIPTS = package.LUA + "MapScripts/"
SIDE = "FAR_MAP_I_NORMAL_SIDE_"


def _instances(xml):
    """Retain stock ancestry, undated assets, preview textures and date bounds."""
    stock = ET.parse(xml / "Instances.xml").getroot()
    names = {label(node.get("Name")).strip().casefold() for node in stock}
    base = one(stock, f"Instance[@Name='{package.FRONT_FAMILY}']")
    base.set("Name", FAMILY)
    result = ET.Element("Instances")
    result.append(base)
    dates = one(base, "AlternatesByDate")
    for entry, window in zip(dates, WINDOWS, strict=True):
        require(text(entry, "StartMonth") == text(entry, "StartDay") == "0", "changed alternate boundary")
        original = text(entry, "AlternateInstance")
        leaf = one(stock, f"Instance[@Name='{original}']")
        year = original.removeprefix(package.FRONT_FAMILY + "_")
        script = package.FRONT_TAGS[year]
        name = f"{FAMILY}_{year}"
        one(entry, "AlternateInstance").text = name
        leaf.set("Name", name)
        leaf.set("Variant", FAMILY)
        stem = STEM + "_" + window
        one(leaf, "MapFileName").text = STEM + ".ted"
        one(leaf, "ArtServerObjectFileName").text = stem + "_SHARED.sob"
        # Both placement and passability would otherwise come from the undated base.
        for tag, value in (
            ("ServerObjectFileName", stem + "_CTRL.sob"),
            ("PassabilityFilePrefix", stem + "_SHARED"),
            ("LuaMapScriptName", rf"lua\MapScripts\V2_Front{script}.lua"),
        ):
            require(leaf.find(tag) is None, f"unexpected leaf override: {tag}")
            ET.SubElement(leaf, tag).text = value
        result.append(leaf)
    require(all(node.get("Name").casefold() not in names for node in result), "TEST instance already exists")
    return package.xml_bytes(result)


def _regions(xml):
    """Replace two complete Fronts lists; never append competing entries for an existing neighbour."""
    stock = ET.parse(xml / "Objects/Strategic/Strategic_Regions.xml").getroot()
    regions = unique((label(obj.get("Name")).strip().casefold(), obj) for obj in stock)
    result = ET.Element("ObjectTypeList")
    for source, target, owner, other in ((SOURCE, TARGET, 1, 2), (TARGET, SOURCE, 2, 1)):
        name = f"Strategic_Region_{source}"
        obj = regions.get(name.casefold())
        require(obj is not None and obj.get("Name") == name, f"missing exact {name}")
        component = one(obj, "StrategicRegionComponent")
        require(not component.attrib, "unexpected StrategicRegionComponent attributes")
        require(text(component, "RegionId") == str(source), f"wrong region for {name}")
        fronts = one(component, "Fronts")
        require(not fronts.attrib, "unexpected Fronts attributes")
        (entry,) = [e for e in fronts if text(e, "RegionId") == str(target)]
        binding = f"InstanceForOwnerAsFaction{owner}"
        require(
            text(entry, binding) == SIDE + "A" and text(entry, f"InstanceForOwnerAsFaction{other}") == SIDE + "B",
            f"unexpected layout for {source} -> {target}",
        )
        one(entry, binding).text = FAMILY
        fronts.set("overwrite", "")
        change = ET.SubElement(result, "ObjectTypeClass", Name=name, Modify="")
        ET.SubElement(change, "StrategicRegionComponent").append(fronts)
    return package.xml_bytes(result)


def layers(src: Path) -> dict[str, bytes]:
    """Read private ModTools/src and return two registration payloads. No scalar, config or writes."""
    xml = src / "xml"
    # Validate reciprocal markers, aliases and paired layouts BEFORE splitting the Allied side.
    opening = variant.forecast(xml, variant.Visit(SOURCE, TARGET, "allied", date(1916, 5, 1), 0))
    require(opening.marker == 0 and opening.families == (package.FRONT_FAMILY,), f"wrong {FIELD.title()} orientation")
    package.front_stock(src)
    return {INSTANCES: _instances(xml), REGIONS: _regions(xml)}


def _register(files, dig):
    """Narrow the shared diagnostic to two new leaves and one stock front binding."""
    files.pop(package.FRONT_LEAVES)
    config = ET.fromstring(files[package.CONFIG])
    row = config.find("ModConfig")
    row.find("AdditionalInstancesXMLFiles/Entry").text = Path(INSTANCES).name
    ET.SubElement(ET.SubElement(row, "AdditionalGameObjectXMLFiles"), "Entry").text = Path(REGIONS).name
    files[package.CONFIG] = package.xml_bytes(config)
    if dig:
        return  # Keep stock multiplier 11; no scheduled change of ground.
    clock = ET.fromstring(files[package.FRONT_AGE])
    clock.find("GameConstantsClass/BattleAgeBattleCountMultiplier").text = "40"
    files[package.FRONT_AGE] = package.xml_bytes(clock)


def _scripts(rev, files, dig):
    """Keep stock phase and eligibility checks except the sole permitted May ID."""
    files.pop(SCRIPTS + "V2_TESTState.lua")
    added = package.snapshot(
        rev, [f"tools/lua/V2_TEST{script}.lua" for script in ("Ground", "Work", "Survey", "Bounds")]
    )
    for path, data in added.items():
        files[SCRIPTS + Path(path).name] = data
    strip = "".join(f",{n}" for n in GROUND["dig"]["strip"]) if dig else ""
    for entry, window in zip("AB", WINDOWS, strict=True):
        name = SCRIPTS + f"V2_Front{entry}.lua"
        state = b"require('MapScripts.V2_TESTState')"
        require(files[name].count(state) == 1, "lost private observer")
        hook = f"require('MapScripts.V2_TESTGround')('{window}')\nrequire('MapScripts.V2_TESTSurvey')"
        hook += f"(require('MapScripts.V2_TESTBounds'){strip})"
        files[name] = files[name].replace(state, hook.encode("ascii"))
    name = SCRIPTS + "V2_TESTFinish.lua"
    stock = (package.FRONT_FAMILY.upper() + "_1916").encode("ascii")
    # The isolated layout has no second campaign route. Refuse that selector outright.
    other = f"longwy and leaf ~= '{package.LONGWY_LEAF.upper()}'".encode("ascii")
    require(files[name].count(other) == files[name].count(stock) == 1, "unexpected May gate")
    files[name] = files[name].replace(other, b"longwy")
    files[name] = files[name].replace(stock, (FAMILY + "_1916").encode("ascii"))
    for key, data in layout.layout(advance=not dig).items():
        files[package.LUA + key] = data


def controls(rev, src, *, dig=False):
    """Return XML, AI offers, stock-based scripts and labels. No map bytes or archive."""
    require(type(dig) is bool, "invalid player control")
    files = package.finish_files(rev, winner="clock" if dig else "offer", scale=11)
    _register(files, dig)
    _scripts(rev, files, dig)
    files.update(layers(src))
    card = GROUND["dig"] if dig else GROUND
    info = ET.fromstring(files[package.META])
    info.find("ModInfo/Name").text = "V2_TEST Dig" if dig else "V2_TEST Ground"
    info.find("ModInfo/Description").text = card["description"]
    files[package.META] = package.xml_bytes(info)
    image, _, caption = package.manager_frame()
    caption(80, 330, 92, "TEST ONLY", "#e9bc75")
    caption(80, 470, 56, card["title"])
    caption(80, 665, 36, card["subtitle"])
    files["TheGreatWar_Mod.jpg"] = package.manager_jpeg(image)
    return files


def replay(lua, root, src, *, dig=False):
    """Exercise only the extracted private hooks against stock in the offline harness."""
    require(type(dig) is bool, "invalid player control")
    mode = ["clock", "11", "dig"] if dig else ["offer", "11", "ground"]
    subprocess.run(
        [lua, "tools/lua/finish.lua", str(root / package.LUA) + "/", str(src / "lua") + "/", *mode],
        cwd=package.ROOT,
        check=True,
    )


def art():
    """Read and authenticate the corrected payloads before assigning game paths."""
    assets = readback.assets()
    require({key: package.digest(body) for key, body in assets.items()} == PINS, "unreviewed ground layers")
    return {mapio.asset(name): body for name, body in assets.items()}


def files(rev, src, *, dig=False):
    """Combine the fixed controls and map, keeping the art tree exclusive to this pair."""
    data = controls(rev, src, dig=dig)
    require(not any(key.casefold().startswith("data/art/") for key in data), "unexpected bundled art")
    data.update(art())
    return data
