"""Two battery substitutions. Build nationality routing only for the private artillery trial."""

import xml.etree.ElementTree as ET

from .validation import require

FILENAME = "V2_IndianGunCrews.xml"
OTHER_NATIONS = ("British", "American", "Australian", "Canadian", "French", "Belgian")
GUNS = {
    "Heavy": ("Trench_Artillery_Company_British_00", "Unit_ARTY_British_BL60_00"),
    "Light": ("Trench_Artillery_Company_French_75_00", "Unit_ARTY_French_75_00"),
}


def unit(tier, nation="Indian"):
    """Return the unit variant used in the starting gun count."""
    return f"Unit_ARTY_{tier}_{nation}_Variant_00"


def company(tier, nation="Indian"):
    """Name the battery by nation and gun weight."""
    return f"COMPANY_ARTY_{nation}_{tier}"


def route(tier, *, fallback=False):
    """The entire vector must be installed at once; no duplicate nationalities."""
    rows = ET.Element("CompaniesByNationalityState")
    for nation in (*OTHER_NATIONS, "Indian"):
        entry = ET.SubElement(rows, "Entry")
        ET.SubElement(entry, "State").text = nation
        target = "British" if fallback and nation == "Indian" else nation
        ET.SubElement(ET.SubElement(entry, "AlternativeTypes"), "Entry").text = company(tier, target)
    return rows


def append_brushes(root):
    """Route Indian corps to the trial companies without changing other nations."""
    for tier, (brush, _) in GUNS.items():
        node = ET.SubElement(root, "ObjectTypeClass", Name=brush, Modify="")
        rows = route(tier)
        rows.set("overwrite", "")
        ET.SubElement(node, "BrushComponent").append(rows)


def shape(node):
    """Compare fields, order and attributes, ignoring only formatting."""
    return node.tag, node.attrib, (node.text or "").strip(), (node.tail or "").strip(), tuple(map(shape, node))


def check(root, *, routed):
    """Reject any change beyond the crew, its company and the requested routing."""
    expected = ET.Element("ObjectTypeList")
    for tier in GUNS:
        node = ET.SubElement(
            expected, "ObjectTypeClass", Name=unit(tier), Variant=unit(tier, "British"), Classification="Building"
        )
        ET.SubElement(ET.SubElement(node, "ActorAnimationComponent"), "AssetName").text = unit(tier) + ".ALO"
    for tier in GUNS:
        node = ET.SubElement(
            expected, "ObjectTypeClass", Name=company(tier), Variant=company(tier, "British"), Classification="Company"
        )
        counts = ET.SubElement(ET.SubElement(node, "CompanyComponent"), "StartingUnitCounts", overwrite="")
        pair = ET.SubElement(counts, "entry")
        ET.SubElement(pair, "key").text = unit(tier)
        ET.SubElement(pair, "value").text = "5"
    if routed:
        append_brushes(expected)
    require(shape(root) == shape(expected), "Indian batteries: expected two model changes and five guns per company")
