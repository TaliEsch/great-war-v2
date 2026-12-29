"""Seal an Indian Corps artillery trial without campaign, tech or price changes."""

import os
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from . import crew_rules as rules
from . import game_data
from . import package as pkg
from .validation import require

GUIDE = "docs/tests/indian-crews.md"
XML_PATH = "Data/XML/" + rules.FILENAME
EXPECTED_FILES = tuple(sorted((pkg.META, pkg.CONFIG, pkg.ART, XML_PATH)))


def _record(root, name):
    (obj,) = root.findall(f"ObjectTypeClass[@Name='{name}']")
    return obj


def check_stock(src: Path):
    """Pin dispatch, animation parent and gun count before replacing the fallback."""
    objects = src / "xml/Objects"
    corps = _record(ET.parse(objects / "Misc/Corps_Objects.xml").getroot(), "CORPS_Indian_Base")
    states = {e.text.strip() for e in corps.findall("ObjectStateComponent/DefaultProperties/Entry")}
    guns = sorted(
        e.text.strip()
        for e in corps.findall("CorpsComponent/Companies/Entry")
        if e.text.strip().startswith("COMPANY_ARTY_")
    )
    require(
        states == {"Indian", "BritishSet"} and guns == ["COMPANY_ARTY_British_BL60", "COMPANY_ARTY_French_75"],
        "expected an Indian corps with one of each battery",
    )
    companies = ET.parse(objects / "Misc/Company_Objects.xml").getroot()
    for tier, (brush, gun) in rules.GUNS.items():
        brushes = ET.parse(objects / "Prototype_Test" / f"{brush}.xml").getroot()
        (rows,) = _record(brushes, brush).findall("./BrushComponent/CompaniesByNationalityState")
        require(rules.shape(rows) == rules.shape(rules.route(tier, fallback=True)), f"{tier}: changed gun assignments")
        units = ET.parse(objects / "Units/Allies" / f"{gun}.xml").getroot()
        for root, name in ((units, rules.unit(tier)), (companies, rules.company(tier))):
            require(not root.findall(f"ObjectTypeClass[@Name='{name}']"), f"already defined: {name}")
        parent = rules.unit(tier, "British")
        model = _record(units, parent)
        (actor,) = model.findall("ActorAnimationComponent")
        require(
            model.get("Variant") == gun
            and actor.findtext("AnimTemplateName", "").strip() == gun
            and actor.findtext("AssetName", "").strip().lower() == gun.lower() + ".alo",
            f"{tier}: different gun or animation",
        )
        battery = _record(companies, rules.company(tier, "British"))
        (counts,) = battery.findall("./CompanyComponent/StartingUnitCounts")
        (pair,) = counts
        require(
            pair.findtext("key", "").strip() == parent and pair.findtext("value", "").strip() == "5",
            f"{tier}: changed battery",
        )


def check_rule(xml_bytes: bytes):
    """Require both gun weights and exactly the isolated dispatch overrides."""
    rules.check(ET.fromstring(xml_bytes), routed=True)


def payload(rev: str):
    """Build the trial XML from the reviewed source, not the player config."""
    source = pkg.snapshot(rev, ["mod/" + pkg.META, "mod/" + XML_PATH])
    root = ET.fromstring(source["mod/" + XML_PATH])
    rules.check(root, routed=False)
    rules.append_brushes(root)
    config = ET.Element("ModConfigs")
    files_list = ET.SubElement(ET.SubElement(config, "ModConfig"), "AdditionalGameObjectXMLFiles")
    ET.SubElement(files_list, "Entry").text = rules.FILENAME
    files = {pkg.META: source["mod/" + pkg.META], pkg.CONFIG: pkg.xml_bytes(config), XML_PATH: pkg.xml_bytes(root)}
    pkg._test_identity(
        files,
        "indian-crews",
        "Try the Indian gun crews on both weights of artillery.",
        "INDIAN GUN CREWS",
        "ALLIED ARTILLERY    /    INDIAN CORPS",
    )
    pkg.require(tuple(sorted(files)) == EXPECTED_FILES)
    return files


def build() -> tuple[Path, str]:
    """No install or launch."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE)
    src = pkg.WORK / "game/ModTools/src"
    check_stock(src)
    trial_files = payload(rev)
    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))

    def validate(root):
        extracted = (root / XML_PATH).read_bytes()
        check_rule(extracted)
        pkg.require(extracted == trial_files[XML_PATH])
        game_data.check_xml(root, src)

    return pkg._test_archive(rev, out, trial_files, "indian-crews", validate)
