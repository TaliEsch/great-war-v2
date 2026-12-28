"""Seal the isolated private TEST archive for Trench Shock (raider morale shock, unchanged physical rate)."""

import os
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import game_data
from tools.twwf import package as pkg

GUIDE = "docs/tests/trench-shock.md"
XML_PATH = "Data/XML/V2_TrenchShock.xml"
TARGET_COMPANY = "COMPANY_Infantry_British_Raider"
TRIAL_MORALE_DPS = "1"
STOCK_MELEE_PIN = (
    ("Base_Infantry_Company", "6", "0"),
    ("COMPANY_Infantry_British_Raider", "8", "0"),
    ("COMPANY_Infantry_German_Grenadier", "8", "0"),
    ("COMPANY_Infantry_Indian_Raider", "9", "0"),
)
EXPECTED_FILES = tuple(sorted((pkg.META, pkg.CONFIG, pkg.ART, XML_PATH)))


def trench_shock_xml() -> bytes:
    """Emit additive Modify="" XML setting TrenchMoraleDamagePerSecond=1 on British Raiders alone."""
    root = ET.Element("ObjectTypeList")
    obj = ET.SubElement(root, "ObjectTypeClass", Name=TARGET_COMPANY, Modify="")
    comp = ET.SubElement(obj, "CompanyComponent")
    morale = ET.SubElement(comp, "TrenchMoraleDamagePerSecond", network="server")
    morale.text = TRIAL_MORALE_DPS
    return pkg.xml_bytes(root)


def check_stock(src: Path) -> None:
    """Pin stock melee physical and morale DPS rates across base and specialist infantry companies."""
    companies = ET.parse(src / "xml/Objects/Misc/Company_Objects.xml").getroot()
    for name, expected_dmg, expected_morale in STOCK_MELEE_PIN:
        (obj,) = companies.findall(f"ObjectTypeClass[@Name='{name}']")
        (comp,) = obj.findall("CompanyComponent")
        (dmg,) = comp.findall("TrenchDamagePerSecond")
        (morale,) = comp.findall("TrenchMoraleDamagePerSecond")
        pkg.require(dmg.attrib.get("network") == "server" and (dmg.text or "").strip() == expected_dmg)
        pkg.require(morale.attrib.get("network") == "server" and (morale.text or "").strip() == expected_morale)
    (raider,) = companies.findall(f"ObjectTypeClass[@Name='{TARGET_COMPANY}']")
    pkg.require((raider.findtext("./DamageableComponent/MaxMorale/OverrideValue") or "").strip() == "200")


def check_rule(xml_bytes: bytes) -> None:
    """Verify V2_TrenchShock.xml sets only TrenchMoraleDamagePerSecond=1 on British Raiders."""
    root = ET.fromstring(xml_bytes)
    pkg.require(root.tag == "ObjectTypeList" and not root.attrib)
    (obj,) = list(root)
    pkg.require(obj.tag == "ObjectTypeClass" and obj.attrib == {"Name": TARGET_COMPANY, "Modify": ""})
    (comp,) = list(obj)
    pkg.require(comp.tag == "CompanyComponent" and not comp.attrib)
    (morale,) = list(comp)
    pkg.require(
        morale.tag == "TrenchMoraleDamagePerSecond"
        and morale.attrib == {"network": "server"}
        and len(morale) == 0
        and (morale.text or "").strip() == TRIAL_MORALE_DPS
    )


def payload(rev: str) -> dict[str, bytes]:
    """Assemble the isolated 4-file Trench Shock TEST payload with the stock physical rate."""
    source = pkg.snapshot(rev, ["mod/" + pkg.META])
    xml_bytes = trench_shock_xml()
    check_rule(xml_bytes)
    links = ET.Element("ModConfigs")
    config = ET.SubElement(links, "ModConfig")
    ET.SubElement(ET.SubElement(config, "AdditionalGameObjectXMLFiles"), "Entry").text = Path(XML_PATH).name
    files = {pkg.META: source["mod/" + pkg.META], pkg.CONFIG: pkg.xml_bytes(links), XML_PATH: xml_bytes}
    pkg._test_identity(
        files,
        "trench-shock",
        "British Raiders deal 1 morale damage per second in trench combat. Physical damage stays at 8.",
        "TRENCH SHOCK",
        "RAIDER MELEE    /    MORALE ONLY",
    )
    pkg.require(tuple(sorted(files)) == EXPECTED_FILES)
    return files


def build() -> tuple[Path, str]:
    """Seal V2-TEST-trench-shock-<rev>.zip from one clean commit. No install or launch."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE)
    src = pkg.WORK / "game/ModTools/src"
    check_stock(src)
    files = payload(rev)
    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))

    def validate(root):
        game_data.check_xml(root, src)
        check_rule((root / XML_PATH).read_bytes())

    return pkg._test_archive(rev, out, files, "trench-shock", validate)
