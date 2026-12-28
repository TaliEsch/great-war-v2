"""Offline checks for the isolated Trench Shock private TEST kit."""

import os
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

from tools import finish
from tools.twwf import game_data, trench_shock_test
from tools.twwf import package as pkg
from tools.twwf.tests import isolated_finish, read_tracked, registered

ROOT = Path(__file__).resolve().parents[3]


def _write_stock_fixture(base: Path, *, raider_morale="0", raider_dmg="8", max_morale="200"):
    comp_dir = base / "xml/Objects/Misc"
    comp_dir.mkdir(parents=True, exist_ok=True)
    (comp_dir / "Company_Objects.xml").write_text(
        f"""<ObjectTypeList>
  <ObjectTypeClass Name="Base_Infantry_Company" Classification="Company">
    <CompanyComponent>
      <TrenchDamagePerSecond network="server">6</TrenchDamagePerSecond>
      <TrenchMoraleDamagePerSecond network="server">0</TrenchMoraleDamagePerSecond>
    </CompanyComponent>
  </ObjectTypeClass>
  <ObjectTypeClass Name="COMPANY_Infantry_British_Raider" Classification="Company">
    <DamageableComponent>
      <MaxMorale><OverrideValue>{max_morale}</OverrideValue></MaxMorale>
    </DamageableComponent>
    <CompanyComponent>
      <TrenchDamagePerSecond network="server">{raider_dmg}</TrenchDamagePerSecond>
      <TrenchMoraleDamagePerSecond network="server">{raider_morale}</TrenchMoraleDamagePerSecond>
    </CompanyComponent>
  </ObjectTypeClass>
  <ObjectTypeClass Name="COMPANY_Infantry_German_Grenadier" Classification="Company">
    <CompanyComponent>
      <TrenchDamagePerSecond network="server">8</TrenchDamagePerSecond>
      <TrenchMoraleDamagePerSecond network="server">0</TrenchMoraleDamagePerSecond>
    </CompanyComponent>
  </ObjectTypeClass>
  <ObjectTypeClass Name="COMPANY_Infantry_Indian_Raider" Classification="Company">
    <CompanyComponent>
      <TrenchDamagePerSecond network="server">9</TrenchDamagePerSecond>
      <TrenchMoraleDamagePerSecond network="server">0</TrenchMoraleDamagePerSecond>
    </CompanyComponent>
  </ObjectTypeClass>
</ObjectTypeList>
""",
        encoding="utf-8",
    )


class TrenchShockTest(unittest.TestCase):
    def test_generated_xml_rule_and_refusals(self):
        raw = trench_shock_test.trench_shock_xml()
        trench_shock_test.check_rule(raw)

        # Missing Modify, missing network="server", wrong value, lethality edit, or wrong unit must fail.
        for bad in (
            raw.replace(b'Modify=""', b""),
            raw.replace(b' network="server"', b""),
            raw.replace(b'network="server"', b'network="client"'),
            raw.replace(b">1<", b">0<"),
            raw.replace(b">1<", b">10<"),
            raw.replace(b"</CompanyComponent>", b"9</CompanyComponent>"),
            raw.replace(b"<ObjectTypeList>", b'<ObjectTypeList Extra="true">'),
            raw.replace(b">1<", b">1<TrenchDamagePerSecond>9</TrenchDamagePerSecond><"),
            raw.replace(b"COMPANY_Infantry_British_Raider", b"COMPANY_Infantry_Indian_Raider"),
            raw.replace(
                b"</CompanyComponent>",
                b'<TrenchDamagePerSecond network="server">9</TrenchDamagePerSecond></CompanyComponent>',
            ),
        ):
            with self.assertRaises(ValueError):
                trench_shock_test.check_rule(bad)

    def test_stock_pin_synthetic_and_private(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            _write_stock_fixture(base)
            trench_shock_test.check_stock(base)

            for kwargs in (
                {"raider_morale": "1"},
                {"raider_dmg": "9"},
                {"max_morale": "100"},
            ):
                _write_stock_fixture(base, **kwargs)
                with self.assertRaises(ValueError):
                    trench_shock_test.check_stock(base)

        sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
        if sample:
            trench_shock_test.check_stock(Path(sample) / "ModTools/src")

    def test_isolated_payload_and_xml_validation(self):
        with patch.object(pkg, "snapshot", side_effect=read_tracked()):
            files = trench_shock_test.payload("0" * 40)

        self.assertEqual(tuple(sorted(files)), trench_shock_test.EXPECTED_FILES)
        config = ET.fromstring(files[pkg.CONFIG])
        entries = [e.text for e in config.findall("ModConfig/AdditionalGameObjectXMLFiles/Entry")]
        self.assertEqual(entries, ["V2_TrenchShock.xml"])
        meta = ET.fromstring(files[pkg.META])
        self.assertEqual(meta.findtext("ModInfo/Name"), "V2_TEST trench-shock")
        self.assertIn("TEST ONLY.", meta.findtext("ModInfo/Description") or "")

        base_cfg = (ROOT / "mod" / pkg.CONFIG).read_text(encoding="utf-8")
        self.assertNotIn("V2_TrenchShock.xml", base_cfg)

        with tempfile.TemporaryDirectory() as tmp:
            stage = Path(tmp) / "extracted"
            pkg.stage(stage, files)
            stock = Path(tmp) / "stock"
            _write_stock_fixture(stock)
            trench_shock_test.validate_extracted(stage, stock)
            sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
            if sample:
                trench_shock_test.validate_extracted(stage, Path(sample) / "ModTools/src")
            rule = stage / trench_shock_test.XML_PATH
            raw = rule.read_bytes()
            rule.write_bytes(raw.replace(b">1<", b">2<"))
            with self.assertRaisesRegex(ValueError, "Raider trench morale"):
                trench_shock_test.validate_extracted(stage, stock)
            other = rule.with_name("V2_Other.xml")
            other.write_bytes(raw)
            with self.assertRaisesRegex(ValueError, "unsupported tag CompanyComponent"):
                list(game_data.links(other, ET.fromstring(raw)[0]))

    def test_seal_trench_shock_via_finish(self):
        rev = "c" * 40

        with tempfile.TemporaryDirectory() as tmp:
            fake_root = Path(tmp)
            _write_stock_fixture(fake_root / "work/game/ModTools/src")
            with isolated_finish(
                pkg,
                fake_root,
                rev,
                extra_patches=(patch.object(game_data, "check_xml", wraps=game_data.check_xml),),
            ) as (work, rev_mock, (xml_mock,)):
                rel, digest = finish.build(winner="trench-shock", scale=None)
            rev_mock.assert_called_once_with(trench_shock_test.GUIDE)
            self.assertEqual(rel.name, f"V2-TEST-trench-shock-{rev[:12]}.zip")
            archive = work / rel
            extracted = archive.parent / "V2_TEST"
            xml_mock.assert_called_once_with(extracted, work / "game/ModTools/src")
            self.assertEqual(tuple(sorted(pkg.readback(extracted))), trench_shock_test.EXPECTED_FILES)
            self.assertEqual(pkg.digest(archive.read_bytes()), digest)
            with ZipFile(archive) as bundle:
                self.assertEqual(bundle.read("INSTALL.md"), (ROOT / trench_shock_test.GUIDE).read_bytes())
                self.assertEqual(
                    ET.fromstring(bundle.read("V2_TEST/" + pkg.META)).findtext("ModInfo/Name"),
                    "V2_TEST trench-shock",
                )
                trench_shock_test.check_rule(bundle.read("V2_TEST/" + trench_shock_test.XML_PATH))

    def test_cli_trench_shock(self):
        parsed = finish.parse_args(["--TEST", "trench-shock"])
        self.assertEqual(parsed.winner, "trench-shock")
        self.assertIsNone(parsed.scale)
        self.assertIsNone(parsed.multiplier)


load_tests = registered(TrenchShockTest)
