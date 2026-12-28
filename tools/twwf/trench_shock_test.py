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
    game_data.check_trench_shock(ET.fromstring(xml_bytes))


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


def validate_extracted(root: Path, stock: Path) -> None:
    """Reject any extra payload, dangling registration or changed rate after extraction."""
    pkg.require(tuple(sorted(pkg.readback(root))) == EXPECTED_FILES)
    pkg.require(game_data.check_xml(root, stock) >= 1)
    check_rule((root / XML_PATH).read_bytes())


def build() -> tuple[Path, str]:
    """Only seal this British Raider trial against the pinned stock melee controls."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    revision = pkg.revision(GUIDE)
    stock = pkg.WORK / "game/ModTools/src"
    check_stock(stock)
    trial = payload(revision)
    destination = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))
    return pkg._test_archive(revision, destination, trial, "trench-shock", lambda root: validate_extracted(root, stock))
