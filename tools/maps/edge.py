"""Private TEST XML only: scheduled Thionville ground, never an outcome selector."""

from datetime import date
from pathlib import Path
from xml.etree import ElementTree as ET

from tools.maps import variant
from tools.twwf import package
from tools.twwf.validation import label, one, require, text, unique

INSTANCES = "Data/XML/V2_TESTEdgeInstances.xml"
REGIONS = "Data/XML/V2_TESTEdgeRegions.xml"
FAMILY = "V2_THIONVILLE_ALLIED"
WINDOWS = ("VALE", "RIDGE")
THIONVILLE = 32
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
        stem = "V2_THIONVILLE_" + window
        one(leaf, "MapFileName").text = "V2_THIONVILLE.ted"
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
    for source, target, owner, other in ((package.VERDUN, THIONVILLE, 1, 2), (THIONVILLE, package.VERDUN, 2, 1)):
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
    opening = variant.forecast(xml, variant.Visit(package.VERDUN, THIONVILLE, "allied", date(1916, 5, 1), 0))
    require(opening.marker == 0 and opening.families == (package.FRONT_FAMILY,), "wrong Thionville orientation")
    package.front_stock(src)
    return {INSTANCES: _instances(xml), REGIONS: _regions(xml)}
