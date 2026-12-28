"""Offline checks for the isolated Legion Sappers private TEST kit."""

import os
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

from tools import finish
from tools.twwf import game_data, legion_sappers_test
from tools.twwf import package as pkg
from tools.twwf.tests import registered

ROOT = Path(__file__).resolve().parents[3]
MOD_XML = ROOT / "mod" / legion_sappers_test.XML_PATH

SAMPLE_SKIRMISH_STATES = {
    "0": ("TECH_AIRSUP_ObservationBalloons", "TECH_MECH_AdvArtillery_1"),
    "1": ("TECH_AIRSUP_FlightTech_1", "TECH_INFCOM_EliteTraining"),
    "2": ("TECH_AIRSUP_FlightTech_1", "TECH_INFCOM_EliteTraining", "TECH_INFCOM_SniperTraining"),
}


def _write_stock_fixture(base: Path, **overrides):
    legion_has_range = overrides.get("legion_has_range", False)
    category = overrides.get("category", "Grenade")
    base_range = overrides.get("base_range", "1350")
    bonus = overrides.get("bonus", "450")
    skirmish_has_explosives3 = overrides.get("skirmish_has_explosives3", False)
    comp_dir = base / "xml/Objects/Misc"
    unit_dir = base / "xml/Objects/Units/Allies"
    eff_dir = base / "xml/Effects"
    for folder in (comp_dir, unit_dir, eff_dir):
        folder.mkdir(parents=True, exist_ok=True)

    legion_extra = f"<Entry>{legion_sappers_test.RANGE_GENERATOR}</Entry>" if legion_has_range else ""
    (comp_dir / "Company_Objects.xml").write_text(
        f"""<ObjectTypeList>
  <ObjectTypeClass Name="COMPANY_Infantry_Legion_Elite" Classification="Company">
    <EffectSystemComponent>
      <StartingGeneratorSet>
        <Entry>TranspExplosives_1_Grenade_Damage_Bonus_Effect_Generator</Entry>
        <Entry>TranspExplosives_2_Grenade_AoE_Bonus_Effect_Generator</Entry>
        {legion_extra}
      </StartingGeneratorSet>
    </EffectSystemComponent>
  </ObjectTypeClass>
  <ObjectTypeClass Name="COMPANY_Infantry_French_Elite" Classification="Company">
    <EffectSystemComponent>
      <StartingGeneratorSet>
        <Entry>TranspExplosives_1_Grenade_Damage_Bonus_Effect_Generator</Entry>
        <Entry>TranspExplosives_2_Grenade_AoE_Bonus_Effect_Generator</Entry>
        <Entry>{legion_sappers_test.RANGE_GENERATOR}</Entry>
      </StartingGeneratorSet>
    </EffectSystemComponent>
  </ObjectTypeClass>
</ObjectTypeList>
""",
        encoding="utf-8",
    )
    (unit_dir / "Unit_INF_Legion_Elite_00.xml").write_text(
        f"""<ObjectTypeList>
  <ObjectTypeClass Name="Legion_Infantry_Emplacement_Demolition_Ability" Classification="Ability">
    <AbilityDefinitionComponent>
      <MaxRange><OverrideValue>{base_range}</OverrideValue></MaxRange>
      <Category>{category}</Category>
    </AbilityDefinitionComponent>
  </ObjectTypeClass>
</ObjectTypeList>
""",
        encoding="utf-8",
    )
    (eff_dir / "Research_Effect_Generators.xml").write_text(
        f"""<ObjectTypeList>
  <EffectGeneratorTypeClass Name="{legion_sappers_test.RANGE_GENERATOR}">
    <GeneratorEntryTypes>
      <Entry Name="Entry1" type="EffectGeneratorEntryTypeClass">
        <EffectName>{legion_sappers_test.RANGE_EFFECT}</EffectName>
        <TargetGatheringMask>CompanyObjects</TargetGatheringMask>
        <ObjectStateChecks>
          <Entry>
            <IncludedStates><Entry>{legion_sappers_test.RANGE_TECH_STATE}</Entry></IncludedStates>
            <CheckStateType>SourcePlayer</CheckStateType>
          </Entry>
        </ObjectStateChecks>
      </Entry>
    </GeneratorEntryTypes>
  </EffectGeneratorTypeClass>
  <EffectTypeClass Name="{legion_sappers_test.RANGE_EFFECT}">
    <ComponentTypes>
      <Entry network="server" type="AttributeModifierEffectComponentTypeClass">
        <Attribute>MaxRange</Attribute>
        <ModifierCategory>Additive</ModifierCategory>
        <ModifierEffectFormula>{bonus}</ModifierEffectFormula>
        <SubSystem>Ability</SubSystem>
        <AbilityCategories><Entry>Grenade</Entry></AbilityCategories>
      </Entry>
    </ComponentTypes>
  </EffectTypeClass>
</ObjectTypeList>
""",
        encoding="utf-8",
    )
    extra_state = f"<entry>{legion_sappers_test.RANGE_TECH_STATE}</entry>" if skirmish_has_explosives3 else ""
    rows = []
    for key, states in SAMPLE_SKIRMISH_STATES.items():
        items = "".join(f"<entry>{s}</entry>" for s in states) + (extra_state if key == "2" else "")
        rows.append(f"<entry><key>{key}</key><value>{items}</value></entry>")
    (base / "xml/GameConstants.xml").write_text(
        "<GameConstants><GameConstantsClass>"
        "<TacticalSkirmishMPStartingPlayerStates>" + "".join(rows) + "</TacticalSkirmishMPStartingPlayerStates>"
        "</GameConstantsClass></GameConstants>\n",
        encoding="utf-8",
    )


class LegionSappersTest(unittest.TestCase):
    def test_tracked_xml_rule_and_refusals(self):
        raw = MOD_XML.read_bytes()
        legion_sappers_test.check_rule(raw)

        for bad in (
            raw.replace(b'append=""', b""),
            raw.replace(b'Modify=""', b""),
            raw.replace(b"COMPANY_Infantry_Legion_Elite", b"COMPANY_Infantry_Jaeger_Elite"),
            raw.replace(
                b"TranspExplosives_3_Grenade_Range_Bonus_Effect_Generator",
                b"Universal_Weather_Speed_Reduction_Effect_Generator",
            ),
            raw.replace(
                b"</ObjectTypeList>",
                b'<ObjectTypeClass Name="COMPANY_Infantry_Indian_Raider" Modify=""/></ObjectTypeList>',
            ),
        ):
            with self.assertRaises(ValueError):
                legion_sappers_test.check_rule(bad)

        tech_xml = legion_sappers_test.skirmish_tech_xml(SAMPLE_SKIRMISH_STATES)
        legion_sappers_test.check_tech_rule(tech_xml, SAMPLE_SKIRMISH_STATES)
        for bad in (
            tech_xml.replace(b'overwrite=""', b""),
            tech_xml.replace(b"<entry>TECH_INFCOM_TranspExplosives_3</entry>", b""),
            tech_xml.replace(
                b"<entry>TECH_MECH_AdvArtillery_1</entry>",
                b"<entry>TECH_MECH_AdvArtillery_1</entry><entry>TECH_INFCOM_TranspExplosives_3</entry>",
            ),
            tech_xml.replace(
                b"</GameConstantsClass>",
                b"<BattleAgeBattleCountMultiplier>0.9</BattleAgeBattleCountMultiplier></GameConstantsClass>",
            ),
        ):
            with self.assertRaises(ValueError):
                legion_sappers_test.check_tech_rule(bad, SAMPLE_SKIRMISH_STATES)

    def test_stock_pin_synthetic_and_private(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            _write_stock_fixture(base)
            states = legion_sappers_test.check_stock(base)
            self.assertEqual(states, SAMPLE_SKIRMISH_STATES)

            for kwargs in (
                {"legion_has_range": True},
                {"category": "Rifle"},
                {"base_range": "900"},
                {"bonus": "300"},
                {"skirmish_has_explosives3": True},
            ):
                _write_stock_fixture(base, **kwargs)
                with self.assertRaises(ValueError):
                    legion_sappers_test.check_stock(base)

        sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
        if sample:
            real_states = legion_sappers_test.check_stock(Path(sample) / "ModTools/src")
            self.assertEqual(tuple(real_states), ("0", "1", "2"))

    def test_isolated_payload_and_xml_validation(self):
        def fake_snapshot(_rev, paths):
            return {p: (ROOT / p).read_bytes() for p in paths}

        with patch.object(pkg, "snapshot", side_effect=fake_snapshot):
            files = legion_sappers_test.payload("0" * 40, SAMPLE_SKIRMISH_STATES)

        self.assertEqual(tuple(sorted(files)), legion_sappers_test.EXPECTED_FILES)
        config = ET.fromstring(files[pkg.CONFIG])
        obj_entries = [e.text for e in config.findall("ModConfig/AdditionalGameObjectXMLFiles/Entry")]
        gc_entries = [e.text for e in config.findall("ModConfig/AdditionalGameConstantsXMLFiles/Entry")]
        self.assertEqual(obj_entries, ["V2_LegionSappers.xml"])
        self.assertEqual(gc_entries, ["V2_TESTSappersTech.xml"])
        meta = ET.fromstring(files[pkg.META])
        self.assertEqual(meta.findtext("ModInfo/Name"), "V2_TEST sappers")
        self.assertIn("TEST ONLY.", meta.findtext("ModInfo/Description") or "")

        base_cfg = (ROOT / "mod" / pkg.CONFIG).read_text(encoding="utf-8")
        self.assertNotIn("V2_LegionSappers.xml", base_cfg)
        self.assertNotIn("V2_TESTSappersTech.xml", base_cfg)

        sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            if sample:
                stock = Path(sample) / "ModTools/src"
            else:
                stock = root / "stock"
                _write_stock_fixture(stock)
            stage = root / "extracted"
            pkg.stage(stage, files)
            refs = game_data.check_xml(stage, stock)
            self.assertGreaterEqual(refs, 2)

    def test_seal_sappers_via_finish(self):
        rev = "a" * 40

        def fake_snapshot(_rev, paths):
            return {p: (ROOT / p).read_bytes() for p in paths}

        def fake_git(*args):
            if args[0] == "show" and ":" in args[1]:
                return (ROOT / args[1].split(":", 1)[1]).read_bytes()
            raise AssertionError(f"unexpected git call: {args}")

        with tempfile.TemporaryDirectory() as tmp:
            fake_root = Path(tmp)
            work = fake_root / "work"
            _write_stock_fixture(work / "game/ModTools/src")
            with (
                patch.object(pkg, "ROOT", fake_root),
                patch.object(pkg, "WORK", work),
                patch.object(Path, "cwd", return_value=fake_root),
                patch.object(pkg, "revision", return_value=rev) as rev_mock,
                patch.object(pkg, "snapshot", side_effect=fake_snapshot),
                patch.object(pkg, "git", side_effect=fake_git),
                patch.object(game_data, "check_xml", return_value=2) as xml_mock,
            ):
                rel, digest = finish.build(winner="sappers", scale=None)
            rev_mock.assert_called_once_with(legion_sappers_test.GUIDE)
            self.assertEqual(rel.name, f"V2-TEST-sappers-{rev[:12]}.zip")
            archive = work / rel
            self.assertEqual(pkg.digest(archive.read_bytes()), digest)
            xml_mock.assert_called_once_with(archive.parent / "V2_TEST", work / "game/ModTools/src")
            with ZipFile(archive) as bundle:
                self.assertEqual(bundle.read("INSTALL.md"), (ROOT / legion_sappers_test.GUIDE).read_bytes())
                self.assertEqual(
                    ET.fromstring(bundle.read("V2_TEST/" + pkg.META)).findtext("ModInfo/Name"),
                    "V2_TEST sappers",
                )
                legion_sappers_test.check_rule(bundle.read("V2_TEST/" + legion_sappers_test.XML_PATH))
                legion_sappers_test.check_tech_rule(
                    bundle.read("V2_TEST/" + legion_sappers_test.TECH_XML_PATH),
                    SAMPLE_SKIRMISH_STATES,
                )


load_tests = registered(LegionSappersTest)
