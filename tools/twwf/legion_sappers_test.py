"""Seal the isolated private TEST archive for Legion Sappers grenade-range parity."""

import os
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.twwf import game_data
from tools.twwf import package as pkg

GUIDE = "docs/tests/sappers.md"
XML_PATH = "Data/XML/V2_LegionSappers.xml"
TECH_XML_PATH = "Data/XML/V2_TESTSappersTech.xml"
TARGET_COMPANY = "COMPANY_Infantry_Legion_Elite"
SIBLING_COMPANY = "COMPANY_Infantry_French_Elite"
TARGET_ABILITY = "Legion_Infantry_Emplacement_Demolition_Ability"
PREREQ_GENERATORS = (
    "TranspExplosives_1_Grenade_Damage_Bonus_Effect_Generator",
    "TranspExplosives_2_Grenade_AoE_Bonus_Effect_Generator",
)
RANGE_GENERATOR = "TranspExplosives_3_Grenade_Range_Bonus_Effect_Generator"
RANGE_EFFECT = "TranspExplosives_3_Grenade_Range_Bonus_Effect"
RANGE_TECH_STATE = "TECH_INFCOM_TranspExplosives_3"
SKIRMISH_ERA_KEYS = ("0", "1", "2")
LATE_WAR_KEY = "2"
EXPECTED_FILES = tuple(sorted((pkg.META, pkg.CONFIG, pkg.ART, XML_PATH, TECH_XML_PATH)))


def _generators(company):
    return [entry.text.strip() for entry in company.findall("./EffectSystemComponent/StartingGeneratorSet/Entry")]


def _skirmish_states_map(game_constants_root) -> dict[str, tuple[str, ...]]:
    (table,) = game_constants_root.findall("./GameConstantsClass/TacticalSkirmishMPStartingPlayerStates")
    rows: dict[str, tuple[str, ...]] = {}
    for row in table.findall("entry"):
        key = (row.findtext("key") or "").strip()
        pkg.require(key not in rows)
        vals = tuple((e.text or "").strip() for e in row.findall("./value/entry"))
        pkg.require(bool(vals) and all(vals))
        rows[key] = vals
    pkg.require(tuple(rows) == SKIRMISH_ERA_KEYS)
    return rows


def check_stock(src: Path) -> dict[str, tuple[str, ...]]:
    """Pin stock Legion Sappers omission, Rifle Grenades effect, and Late War skirmish starting states."""
    companies = ET.parse(src / "xml/Objects/Misc/Company_Objects.xml").getroot()
    (legion,) = companies.findall(f"ObjectTypeClass[@Name='{TARGET_COMPANY}']")
    (sibling,) = companies.findall(f"ObjectTypeClass[@Name='{SIBLING_COMPANY}']")
    legion_gens = _generators(legion)
    sibling_gens = _generators(sibling)
    for gen in PREREQ_GENERATORS:
        pkg.require(gen in legion_gens and gen in sibling_gens)
    pkg.require(RANGE_GENERATOR not in legion_gens)
    pkg.require(RANGE_GENERATOR in sibling_gens)

    unit = ET.parse(src / "xml/Objects/Units/Allies/Unit_INF_Legion_Elite_00.xml").getroot()
    (ability,) = unit.findall(f"ObjectTypeClass[@Name='{TARGET_ABILITY}']/AbilityDefinitionComponent")
    pkg.require((ability.findtext("Category") or "").strip() == "Grenade")
    pkg.require((ability.findtext("MaxRange/OverrideValue") or "").strip() == "1350")

    effects = ET.parse(src / "xml/Effects/Research_Effect_Generators.xml").getroot()
    (gen_node,) = effects.findall(f"EffectGeneratorTypeClass[@Name='{RANGE_GENERATOR}']")
    (entry_node,) = gen_node.findall("./GeneratorEntryTypes/Entry")
    pkg.require((entry_node.findtext("EffectName") or "").strip() == RANGE_EFFECT)
    pkg.require((entry_node.findtext("TargetGatheringMask") or "").strip() == "CompanyObjects")
    checked_states = {
        (state.text or "").strip() for state in entry_node.findall("./ObjectStateChecks/Entry/IncludedStates/Entry")
    }
    pkg.require(RANGE_TECH_STATE in checked_states)

    (eff_node,) = effects.findall(f"EffectTypeClass[@Name='{RANGE_EFFECT}']")
    (comp,) = eff_node.findall("./ComponentTypes/Entry")
    pkg.require((comp.findtext("Attribute") or "").strip() == "MaxRange")
    pkg.require((comp.findtext("ModifierCategory") or "").strip() == "Additive")
    pkg.require((comp.findtext("ModifierEffectFormula") or "").strip() == "450")
    pkg.require((comp.findtext("SubSystem") or "").strip() == "Ability")
    categories = {(cat.text or "").strip() for cat in comp.findall("./AbilityCategories/Entry")}
    pkg.require(categories == {"Grenade"})

    stock_states = _skirmish_states_map(ET.parse(src / "xml/GameConstants.xml").getroot())
    for states in stock_states.values():
        pkg.require(RANGE_TECH_STATE not in states)
    return stock_states


def skirmish_tech_xml(stock_states: dict[str, tuple[str, ...]]) -> bytes:
    """Emit TEST-only GameConstants fragment adding Rifle Grenades strictly to Late War Skirmish."""
    pkg.require(tuple(stock_states) == SKIRMISH_ERA_KEYS)
    root = ET.Element("GameConstants")
    gc = ET.SubElement(root, "GameConstantsClass")
    table = ET.SubElement(gc, "TacticalSkirmishMPStartingPlayerStates", overwrite="")
    for key in SKIRMISH_ERA_KEYS:
        row = ET.SubElement(table, "entry")
        ET.SubElement(row, "key").text = key
        val = ET.SubElement(row, "value")
        entries = (*stock_states[key], RANGE_TECH_STATE) if key == LATE_WAR_KEY else stock_states[key]
        for state in entries:
            ET.SubElement(val, "entry").text = state
    return pkg.xml_bytes(root)


def check_rule(xml_bytes: bytes) -> None:
    """Verify V2_LegionSappers.xml appends only the Rifle Grenades generator to Legion Elite."""
    root = ET.fromstring(xml_bytes)
    pkg.require(root.tag == "ObjectTypeList")
    (obj,) = list(root)
    pkg.require(obj.tag == "ObjectTypeClass" and obj.attrib == {"Name": TARGET_COMPANY, "Modify": ""})
    (eff,) = list(obj)
    pkg.require(eff.tag == "EffectSystemComponent" and not eff.attrib)
    (sgs,) = list(eff)
    pkg.require(sgs.tag == "StartingGeneratorSet" and sgs.attrib == {"append": ""})
    (entry,) = list(sgs)
    pkg.require(entry.tag == "Entry" and not entry.attrib and (entry.text or "").strip() == RANGE_GENERATOR)


def check_tech_rule(xml_bytes: bytes, stock_states: dict[str, tuple[str, ...]]) -> None:
    """Verify V2_TESTSappersTech.xml touches only TacticalSkirmishMPStartingPlayerStates key=2."""
    root = ET.fromstring(xml_bytes)
    pkg.require(root.tag == "GameConstants" and not root.attrib)
    (gc,) = list(root)
    pkg.require(gc.tag == "GameConstantsClass" and not gc.attrib)
    (table,) = list(gc)
    pkg.require(table.tag == "TacticalSkirmishMPStartingPlayerStates" and table.attrib == {"overwrite": ""})
    parsed = _skirmish_states_map(root)
    for key in SKIRMISH_ERA_KEYS:
        expected = (*stock_states[key], RANGE_TECH_STATE) if key == LATE_WAR_KEY else stock_states[key]
        pkg.require(parsed[key] == expected)


def payload(rev: str, stock_states: dict[str, tuple[str, ...]]) -> dict[str, bytes]:
    """Assemble the isolated 5-file Legion Sappers TEST payload with Late War skirmish tech grant."""
    source = pkg.snapshot(rev, ["mod/" + pkg.META, "mod/" + XML_PATH])
    xml_bytes = source["mod/" + XML_PATH]
    tech_bytes = skirmish_tech_xml(stock_states)
    check_rule(xml_bytes)
    check_tech_rule(tech_bytes, stock_states)
    links = ET.Element("ModConfigs")
    config = ET.SubElement(links, "ModConfig")
    ET.SubElement(ET.SubElement(config, "AdditionalGameObjectXMLFiles"), "Entry").text = Path(XML_PATH).name
    ET.SubElement(ET.SubElement(config, "AdditionalGameConstantsXMLFiles"), "Entry").text = Path(TECH_XML_PATH).name
    files = {
        pkg.META: source["mod/" + pkg.META],
        pkg.CONFIG: pkg.xml_bytes(links),
        XML_PATH: xml_bytes,
        TECH_XML_PATH: tech_bytes,
    }
    pkg._test_identity(
        files,
        "sappers",
        "Verify Legion Sappers receive Rifle Grenades (+450 -> 1800 vs French 1350) in Late War Skirmish.",
        "LEGION SAPPERS",
        "LATE WAR SKIRMISH    /    RIFLE GRENADES",
    )
    pkg.require(tuple(sorted(files)) == EXPECTED_FILES)
    return files


def build() -> tuple[Path, str]:
    """Seal V2-TEST-sappers-<rev>.zip from one clean commit. No install or launch."""
    os.umask(0o077)
    pkg.require(__debug__ and Path.cwd() == pkg.ROOT)
    rev = pkg.revision(GUIDE)
    src = pkg.WORK / "game/ModTools/src"
    stock_states = check_stock(src)
    files = payload(rev, stock_states)
    out = Path(tempfile.mkdtemp(prefix="TEST-", dir=pkg.WORK))

    def validate(root):
        game_data.check_xml(root, src)
        check_rule((root / XML_PATH).read_bytes())
        check_tech_rule((root / TECH_XML_PATH).read_bytes(), stock_states)

    return pkg._test_archive(rev, out, files, "sappers", validate)
