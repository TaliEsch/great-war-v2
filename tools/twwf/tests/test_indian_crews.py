"""Offline checks for the isolated Indian Gun Crews private TEST kit."""

import os
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

from tools import finish
from tools.twwf import crew_rules, game_data, indian_crews_test
from tools.twwf import package as pkg
from tools.twwf.tests import isolated_finish, read_tracked, registered

ROOT = Path(__file__).resolve().parents[3]
MOD_XML = ROOT / "mod" / indian_crews_test.XML_PATH


def _brush_xml(brush_name, tier, indian_target):
    entries = "\n".join(
        f"        <Entry><State>{nation}</State><AlternativeTypes>"
        f"<Entry>COMPANY_ARTY_{nation}_{tier}</Entry></AlternativeTypes></Entry>"
        for nation in crew_rules.OTHER_NATIONS
    )
    return f"""<ObjectTypeList>
  <ObjectTypeClass Name="{brush_name}" Classification="Building">
    <BrushComponent>
      <CompaniesByNationalityState>
{entries}
        <Entry><State>Indian</State><AlternativeTypes><Entry>{indian_target}</Entry></AlternativeTypes></Entry>
      </CompaniesByNationalityState>
    </BrushComponent>
  </ObjectTypeClass>
</ObjectTypeList>
"""


def _write_stock_fixture(base: Path, *, indian_already_routed=False, extra_indian_unit=False):
    xml = base / "xml"
    for rel in ("Objects/Prototype_Test", "Objects/Misc", "Objects/Units/Allies"):
        (xml / rel).mkdir(parents=True, exist_ok=True)

    (xml / "ObjectClassifications.xml").write_text(
        "<ObjectClassifications><Entry><Key>Building</Key></Entry><Entry><Key>Company</Key></Entry></ObjectClassifications>\n",
        encoding="utf-8",
    )
    (xml / "ObjectStates.xml").write_text(
        "<ObjectStates>"
        + "".join(f'<ObjectStateTypeClass Name="{n}"/>' for n in (*crew_rules.OTHER_NATIONS, "Indian"))
        + "</ObjectStates>\n",
        encoding="utf-8",
    )

    heavy_target = "COMPANY_ARTY_Indian_Heavy" if indian_already_routed else "COMPANY_ARTY_British_Heavy"
    (xml / "Objects/Prototype_Test/Trench_Artillery_Company_British_00.xml").write_text(
        _brush_xml("Trench_Artillery_Company_British_00", "Heavy", heavy_target),
        encoding="utf-8",
    )
    (xml / "Objects/Prototype_Test/Trench_Artillery_Company_French_75_00.xml").write_text(
        _brush_xml("Trench_Artillery_Company_French_75_00", "Light", "COMPANY_ARTY_British_Light"),
        encoding="utf-8",
    )

    corpus = ET.Element("ObjectTypeList")
    corps = ET.SubElement(corpus, "ObjectTypeClass", Name="CORPS_Indian_Base")
    for group, attr, entries in [
        ("ObjectStateComponent", "DefaultProperties", ("Indian", "BritishSet")),
        ("CorpsComponent", "Companies", ("COMPANY_ARTY_French_75", "COMPANY_ARTY_British_BL60")),
    ]:
        table = ET.SubElement(ET.SubElement(corps, group), attr)
        for entry in entries:
            ET.SubElement(table, "Entry").text = entry
    ET.ElementTree(corpus).write(xml / "Objects/Misc/Corps_Objects.xml")
    companies = ET.Element("ObjectTypeList")
    for tier, gun in [("Light", "Unit_ARTY_French_75_00"), ("Heavy", "Unit_ARTY_British_BL60_00")]:
        parent = f"Unit_ARTY_{tier}_British_Variant_00"
        for nation in crew_rules.OTHER_NATIONS:
            co = ET.SubElement(companies, "ObjectTypeClass", Name=f"COMPANY_ARTY_{nation}_{tier}")
            if nation == "British":
                pair = ET.SubElement(
                    ET.SubElement(ET.SubElement(co, "CompanyComponent"), "StartingUnitCounts"), "entry"
                )
                ET.SubElement(pair, "key").text = parent
                ET.SubElement(pair, "value").text = "5"
        models = ET.Element("ObjectTypeList")
        if extra_indian_unit:
            ET.SubElement(models, "ObjectTypeClass", Name=f"Unit_ARTY_{tier}_Indian_Variant_00")
        node = ET.SubElement(models, "ObjectTypeClass", Name=parent, Variant=gun)
        actor = ET.SubElement(node, "ActorAnimationComponent")
        ET.SubElement(actor, "AssetName").text = gun + ".ALO"
        ET.SubElement(actor, "AnimTemplateName").text = gun
        ET.ElementTree(models).write(xml / "Objects/Units/Allies" / f"{gun}.xml")
    ET.ElementTree(companies).write(xml / "Objects/Misc/Company_Objects.xml")


class IndianGunCrewsTest(unittest.TestCase):
    def test_tracked_xml_rule_and_refusals(self):
        source = ET.parse(MOD_XML).getroot()
        crew_rules.check(source, routed=False)
        crew_rules.append_brushes(source)
        raw = pkg.xml_bytes(source)
        indian_crews_test.check_rule(raw)

        # Wrong ALO, missing overwrite="", changed non-Indian dispatch, or wrong battery count must fail.
        for bad in (
            raw.replace(b"Unit_ARTY_Heavy_Indian_Variant_00.ALO", b"Unit_ARTY_Heavy_Canadian_Variant_00.ALO"),
            raw.replace(b"<AssetName>", b"<Scale>2</Scale><AssetName>", 1),
            raw.replace(b'British_Light"', b'British_Heavy"', 1),
            raw.replace(b"<AlternativeTypes>", b'<AlternativeTypes append="">', 1),
            raw.replace(b'overwrite=""', b"", 1),
            raw.replace(b"<value>5</value>", b"<value>6</value>", 1),
            raw.replace(b"COMPANY_ARTY_Canadian_Heavy", b"COMPANY_ARTY_Indian_Heavy"),
        ):
            with self.assertRaises(ValueError):
                indian_crews_test.check_rule(bad)

    def test_stock_pin_synthetic_and_private(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            _write_stock_fixture(base)
            indian_crews_test.check_stock(base)

            for kwargs in ({"indian_already_routed": True}, {"extra_indian_unit": True}):
                _write_stock_fixture(base, **kwargs)
                with self.assertRaises(ValueError):
                    indian_crews_test.check_stock(base)

        sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
        if sample:
            indian_crews_test.check_stock(Path(sample) / "ModTools/src")

    def test_isolated_payload_and_xml_validation(self):
        with patch.object(pkg, "snapshot", side_effect=read_tracked()):
            files = indian_crews_test.payload("0" * 40)

        self.assertEqual(tuple(sorted(files)), indian_crews_test.EXPECTED_FILES)
        config = ET.fromstring(files[pkg.CONFIG])
        entries = [e.text for e in config.findall("ModConfig/AdditionalGameObjectXMLFiles/Entry")]
        self.assertEqual(entries, ["V2_IndianGunCrews.xml"])
        meta = ET.fromstring(files[pkg.META])
        self.assertEqual(meta.findtext("ModInfo/Name"), "V2_TEST indian-crews")
        self.assertIn("TEST ONLY.", meta.findtext("ModInfo/Description") or "")

        base_cfg = (ROOT / "mod" / pkg.CONFIG).read_text(encoding="utf-8")
        self.assertNotIn("V2_IndianGunCrews.xml", base_cfg)

        with tempfile.TemporaryDirectory() as tmp:
            stage = Path(tmp) / "extracted"
            pkg.stage(stage, files)
            indian_crews_test.check_rule((stage / indian_crews_test.XML_PATH).read_bytes())
            fixture = Path(tmp) / "stock"
            _write_stock_fixture(fixture)
            self.assertGreaterEqual(game_data.check_xml(stage, fixture), 20)
            if sample := os.environ.get("TWWF_SKIRMISH_SAMPLE"):
                self.assertGreaterEqual(game_data.check_xml(stage, Path(sample) / "ModTools/src"), 20)

    def test_seal_indian_crews_via_finish(self):
        rev = "e" * 40

        with tempfile.TemporaryDirectory() as tmp:
            fake_root = Path(tmp)
            stock = fake_root / "work/game/ModTools/src"
            _write_stock_fixture(stock)
            validate_xml = patch.object(game_data, "check_xml", wraps=game_data.check_xml)
            with isolated_finish(pkg, fake_root, rev, extra_patches=(validate_xml,)) as (work, rev_mock, (xml_mock,)):
                rel, digest = finish.build(winner="indian-crews", scale=None)
            rev_mock.assert_called_once_with(indian_crews_test.GUIDE)
            self.assertEqual(rel.name, f"V2-TEST-indian-crews-{rev[:12]}.zip")
            archive = work / rel
            extracted = archive.parent / "V2_TEST"
            xml_mock.assert_called_once_with(extracted, stock)
            self.assertEqual(digest, pkg.digest(archive.read_bytes()))
            with ZipFile(archive) as bundle:
                self.assertEqual(
                    set(bundle.namelist()),
                    {
                        "INSTALL.md",
                        "SHA256SUMS",
                        "REVISION.txt",
                        *("V2_TEST/" + name for name in indian_crews_test.EXPECTED_FILES),
                    },
                )
                self.assertEqual((ROOT / indian_crews_test.GUIDE).read_bytes(), bundle.read("INSTALL.md"))
                self.assertEqual(
                    ET.fromstring(bundle.read("V2_TEST/" + pkg.META)).findtext("ModInfo/Name"),
                    "V2_TEST indian-crews",
                )
                indian_crews_test.check_rule(bundle.read("V2_TEST/" + indian_crews_test.XML_PATH))

    def test_cli_indian_crews(self):
        parsed = finish.parse_args(["--TEST", "indian-crews"])
        self.assertEqual(parsed.winner, "indian-crews")
        self.assertIsNone(parsed.scale)
        self.assertIsNone(parsed.multiplier)

    def test_renamed_stock_gun_and_resized_battery_are_not_controls(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            for path, old, new in [
                ("Misc/Company_Objects.xml", "<value>5", "<value>4"),
                ("Misc/Corps_Objects.xml", "BritishSet", "FrenchSet"),
                ("Misc/Corps_Objects.xml", "British_BL60", "French_75"),
                ("Units/Allies/Unit_ARTY_French_75_00.xml", "<AnimTemplateName>Unit", "<AnimTemplateName>Other"),
            ]:
                _write_stock_fixture(base)
                table = base / "xml/Objects" / path
                table.write_text(table.read_text().replace(old, new))
                with self.assertRaises(ValueError):
                    indian_crews_test.check_stock(base)


load_tests = registered(IndianGunCrewsTest)
