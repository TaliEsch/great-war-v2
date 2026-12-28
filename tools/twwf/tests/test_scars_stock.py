"""Offline checks for the isolated 4-file stock-field Battle Scars Look TEST kit."""

import io
import os
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from contextlib import ExitStack, redirect_stderr
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

from tools import finish
from tools.twwf import game_data, scars_look_test, scars_stock_test
from tools.twwf import package as pkg
from tools.twwf.tests import registered

ROOT = Path(__file__).resolve().parents[3]

SAMPLE_SPEC = scars_stock_test.StockSurfaceSpec(
    particles=("FX_Artillery_MD_00.alo", "FX_Artillery_MD_01.alo"),
    min_energy="1",
    blob_material="Shadowblob_Bump_Crater_01",
    intensity="0.7",
    size="250",
    size_variation="100",
    randomly_rotated="true",
    ignore_fow="true",
)


def _write_stock_surface_fixture(base: Path, **overrides) -> None:
    sfx_name = overrides.get("sfx_name", scars_stock_test.TARGET_EVENT)
    fadeout = overrides.get("fadeout", scars_stock_test.STOCK_FADEOUT)
    blob_mtl = overrides.get("blob_mtl", scars_stock_test.BLOB_MATERIAL)
    excluded = overrides.get("excluded", scars_stock_test.MUDDY_STATE)
    stacking = overrides.get("stacking", "")

    eff_dir = base / "xml/Effects"
    eff_dir.mkdir(parents=True, exist_ok=True)
    (eff_dir / "Artillery_Cast_Ability_Generators.xml").write_text(
        f"""<Effects>
  <EffectGeneratorTypeClass Name="{scars_stock_test.TARGET_GENERATOR}">
    <GeneratorEntryTypes>
      <entry Name="Entry9" type="EffectGeneratorEntryTypeClass">
        <EffectName>{scars_stock_test.TARGET_EFFECT}</EffectName>
        <ObjectStateChecks>
          <Entry>
            <ExcludedStates><Entry>{excluded}</Entry></ExcludedStates>
            <CheckStateType>SourcePlayer</CheckStateType>
          </Entry>
        </ObjectStateChecks>
      </entry>
    </GeneratorEntryTypes>
  </EffectGeneratorTypeClass>
  <EffectTypeClass Name="{scars_stock_test.TARGET_EFFECT}">
    <ComponentTypes>
      <Entry network="client" type="SurfaceFXEffectComponentTypeClass">
        <SurfaceFXName>{sfx_name}</SurfaceFXName>
      </Entry>
    </ComponentTypes>
  </EffectTypeClass>
</Effects>
""",
        encoding="utf-8",
    )
    (base / "xml/SurfaceFX.xml").write_text(
        f"""<SurfaceEffects>
  <SurfaceFXEventClass Name="{scars_stock_test.TARGET_EVENT}">
    <Settings>
      <Entry>
        <Key>DEFAULT</Key>
        <Value>
          <ParticlesList>
            <entry>FX_Artillery_MD_00.alo</entry>
            <entry>FX_Artillery_MD_01.alo</entry>
          </ParticlesList>
          <ParticleMinEnergy>1</ParticleMinEnergy>
          <TerrainBlob>
            <BlobMaterial>{blob_mtl}</BlobMaterial>
            <Intensity>0.7</Intensity>
            <Size>250</Size>
            <SizeVariation>100</SizeVariation>
            <IsRandomlyRotated>true</IsRandomlyRotated>
            <FadeoutTime>{fadeout}</FadeoutTime>
          </TerrainBlob>
          <IgnoreFOW>true</IgnoreFOW>
        </Value>
      </Entry>
    </Settings>
  </SurfaceFXEventClass>
</SurfaceEffects>
""",
        encoding="utf-8",
    )
    stacking_xml = f"<IsAffectedByStackingRestriction>{stacking}</IsAffectedByStackingRestriction>" if stacking else ""
    (base / "xml/ShadowBlobMaterials.xml").write_text(
        f"""<Shadow_Blob_Materials>
  <ShadowBlobMtl Name="{scars_stock_test.BLOB_MATERIAL}">
    <RenderingSettings>
      <TextureName1>D_Crater_07.tga</TextureName1>
      {stacking_xml}
    </RenderingSettings>
  </ShadowBlobMtl>
</Shadow_Blob_Materials>
""",
        encoding="utf-8",
    )


class ScarsStockTest(unittest.TestCase):
    def test_cli_argparse_scars_stock(self):
        parsed = finish.parse_args(["--TEST", "scars-stock"])
        self.assertEqual(parsed.winner, "scars-stock")
        self.assertIsNone(parsed.scale)
        self.assertIsNone(parsed.multiplier)

        for bad_argv in (
            ["--TEST", "scars-stock", "--scale", "1"],
            ["--TEST", "scars-stock", "--multiplier", "11"],
            ["--TEST", "no-such-kit"],
        ):
            with redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as cm:
                finish.parse_args(bad_argv)
            self.assertEqual(cm.exception.code, 2)

        help_proc = subprocess.run(
            [sys.executable, "-B", "-m", "tools.finish", "--help"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=True,
        )
        self.assertIn("scars-stock", help_proc.stdout)

    def test_retired_bellicourt_scars_look_refuses_build(self):
        with self.assertRaisesRegex(ValueError, "scars-stock"):
            scars_look_test.build()
        with self.assertRaisesRegex(ValueError, "scars-stock"):
            finish.build(winner="scars-look", scale=None)

    def test_surface_rule_and_refusals(self):
        raw = scars_stock_test.surface_fx_xml(SAMPLE_SPEC)
        scars_stock_test.check_rule(raw, SAMPLE_SPEC)
        mutations = (
            raw.replace(b'Modify=""', b""),
            raw.replace(b"<FadeoutTime>0</FadeoutTime>", b"<FadeoutTime>60</FadeoutTime>"),
            raw.replace(b"<entry>FX_Artillery_MD_01.alo</entry>", b""),
            raw.replace(b"<Intensity>0.7</Intensity>", b"<Intensity>1.0</Intensity>"),
            raw.replace(b"<IgnoreFOW>true</IgnoreFOW>", b"<IgnoreFOW>false</IgnoreFOW>"),
            raw.replace(
                b"</SurfaceEffects>",
                b'<SurfaceFXEventClass Name="SURFACEFX_Alt_Muddy_Artillery" Modify=""/></SurfaceEffects>',
            ),
            raw.replace(b"</Entry>", b"<Extra>1</Extra></Entry>"),
            raw.replace(b"</Value>", b"<ExtraSound>foo</ExtraSound></Value>"),
            raw.replace(b"</ParticlesList>", b"<Bonus>x.alo</Bonus></ParticlesList>"),
            raw.replace(b"</TerrainBlob>", b"<Opacity>1</Opacity></TerrainBlob>"),
            raw.replace(b"</TerrainBlob>", b"<FadeoutTime>0</FadeoutTime></TerrainBlob>"),
            raw.replace(b"<TerrainBlob>", b'<TerrainBlob flag="1">'),
            raw.replace(b"<Value>", b'<Value flag="1">'),
            raw.replace(b"<ParticlesList>", b'<ParticlesList flag="1">'),
            raw.replace(
                b"<Intensity>0.7</Intensity>\n            <Size>250</Size>",
                b"<Size>250</Size>\n            <Intensity>0.7</Intensity>",
            ),
        )
        for mutated in mutations:
            self.assertNotEqual(mutated, raw)
            with self.assertRaises(ValueError):
                scars_stock_test.check_rule(mutated, SAMPLE_SPEC)

    def test_stock_pin_synthetic_and_private(self):
        with tempfile.TemporaryDirectory() as tmp:
            stock = Path(tmp)
            _write_stock_surface_fixture(stock)
            parsed = scars_stock_test.check_stock(stock)
            self.assertEqual(parsed, SAMPLE_SPEC)

            for bad_args in (
                {"sfx_name": "SURFACEFX_Alt_Muddy_Artillery"},
                {"fadeout": "30"},
                {"blob_mtl": "Shadowblob_Bump_Crater_Mud_00"},
                {"excluded": "SomeOtherState"},
                {"stacking": "true"},
            ):
                _write_stock_surface_fixture(stock, **bad_args)
                with self.assertRaises(ValueError):
                    scars_stock_test.check_stock(stock)

            _write_stock_surface_fixture(stock)
            sfx_path = stock / "xml/SurfaceFX.xml"
            clean_sfx = sfx_path.read_text(encoding="utf-8")
            for target, injected in (
                ("</Entry>", "<Extra>1</Extra></Entry>"),
                ("</Value>", "<NewField>1</NewField></Value>"),
                ("</ParticlesList>", "<Other>x.alo</Other></ParticlesList>"),
                ("</TerrainBlob>", "<ExtraBlob>1</ExtraBlob></TerrainBlob>"),
                ("<Entry>", '<Entry extra="1">'),
                ("<Value>", '<Value extra="1">'),
                ("<ParticlesList>", '<ParticlesList extra="1">'),
                ("<TerrainBlob>", '<TerrainBlob extra="1">'),
            ):
                mutated_sfx = clean_sfx.replace(target, injected, 1)
                self.assertNotEqual(mutated_sfx, clean_sfx)
                sfx_path.write_text(mutated_sfx, encoding="utf-8")
                with self.assertRaises(ValueError):
                    scars_stock_test.check_stock(stock)

        sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
        if sample:
            src = Path(sample) / "ModTools/src"
            real_spec = scars_stock_test.check_stock(src)
            self.assertEqual(real_spec, SAMPLE_SPEC)
            stock_root = ET.parse(src / "xml/SurfaceFX.xml").getroot()
            (stock_ev,) = stock_root.findall(f"SurfaceFXEventClass[@Name='{scars_stock_test.TARGET_EVENT}']")
            emitted_ev = ET.fromstring(scars_stock_test.surface_fx_xml(real_spec))[0]

            def tree_sig(node: ET.Element) -> tuple:
                text = "" if list(node) else (node.text or "").strip()
                return (node.tag, tuple(sorted(node.attrib.items())), text, tuple(tree_sig(c) for c in node))

            stock_fade = stock_ev.find("./Settings/Entry/Value/TerrainBlob/FadeoutTime")
            self.assertIsNotNone(stock_fade)
            self.assertEqual((stock_fade.text or "").strip(), scars_stock_test.STOCK_FADEOUT)
            stock_fade.text = scars_stock_test.LOOK_FADEOUT
            stock_ev.attrib["Modify"] = ""
            self.assertEqual(tree_sig(emitted_ev), tree_sig(stock_ev))

    def test_isolated_4_file_payload_and_xml_validation(self):
        with patch.object(pkg, "snapshot", side_effect=lambda _r, ps: {p: (ROOT / p).read_bytes() for p in ps}):
            files = scars_stock_test.payload("0" * 40, SAMPLE_SPEC)

        self.assertEqual(tuple(sorted(files)), scars_stock_test.EXPECTED_FILES)
        self.assertEqual(len(files), 4)
        cfg = ET.fromstring(files[pkg.CONFIG])
        mod_cfg = cfg.find("ModConfig")
        self.assertIsNotNone(mod_cfg)
        self.assertEqual([child.tag for child in mod_cfg], ["AdditionalSurfaceFXXMLFiles"])
        self.assertEqual(
            [e.text for e in mod_cfg.findall("AdditionalSurfaceFXXMLFiles/Entry")],
            ["V2_TESTScarsSurfaceFX.xml"],
        )
        meta = ET.fromstring(files[pkg.META])
        self.assertEqual(meta.findtext("ModInfo/Name"), "V2_TEST scars-stock")
        self.assertEqual(meta.findtext("ModInfo/VersionLow"), "1")
        self.assertEqual(meta.findtext("ModInfo/ModTypeText"), pkg.GENERAL)
        self.assertTrue((meta.findtext("ModInfo/Description") or "").startswith("TEST ONLY. "))
        self.assertFalse(any(k.endswith((".lua", ".ted", ".sob")) for k in files))

        base_cfg = (ROOT / "mod" / pkg.CONFIG).read_text(encoding="utf-8")
        self.assertNotIn("V2_TESTScarsSurfaceFX.xml", base_cfg)

        sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            stock = Path(sample) / "ModTools/src" if sample else root / "stock"
            if not sample:
                _write_stock_surface_fixture(stock)
            staged = root / "extracted"
            pkg.stage(staged, files)
            refs = game_data.check_xml(staged, stock)
            self.assertGreaterEqual(refs, 2)

    def test_seal_scars_stock_via_finish(self):
        rev = "b" * 40

        def read_repo_paths(_rev, paths):
            return {p: (ROOT / p).read_bytes() for p in paths}

        def read_git_blob(*argv):
            if argv[0] != "show" or ":" not in argv[1]:
                raise AssertionError(f"unexpected git call: {argv}")
            return (ROOT / argv[1].split(":", 1)[1]).read_bytes()

        with tempfile.TemporaryDirectory() as tmp:
            repo_dir = Path(tmp)
            work_dir = repo_dir / "work"
            stock_src = work_dir / "game/ModTools/src"
            _write_stock_surface_fixture(stock_src)
            with ExitStack() as stack:
                stack.enter_context(patch.object(Path, "cwd", return_value=repo_dir))
                stack.enter_context(patch.object(pkg, "ROOT", repo_dir))
                stack.enter_context(patch.object(pkg, "WORK", work_dir))
                rev_spy = stack.enter_context(patch.object(pkg, "revision", return_value=rev))
                stack.enter_context(patch.object(pkg, "snapshot", side_effect=read_repo_paths))
                stack.enter_context(patch.object(pkg, "git", side_effect=read_git_blob))
                xml_spy = stack.enter_context(patch.object(game_data, "check_xml", return_value=2))
                rel_zip, sha256_hex = finish.build(winner="scars-stock", scale=None)
            rev_spy.assert_called_once_with(scars_stock_test.GUIDE)
            self.assertEqual(rel_zip.name, f"V2-TEST-scars-stock-{rev[:12]}.zip")
            sealed_path = work_dir / rel_zip
            self.assertEqual(pkg.digest(sealed_path.read_bytes()), sha256_hex)
            xml_spy.assert_called_once_with(sealed_path.parent / "V2_TEST", stock_src)
            with ZipFile(sealed_path) as zf:
                expected_members = sorted(
                    (
                        "INSTALL.md",
                        "REVISION.txt",
                        "SHA256SUMS",
                        *(f"V2_TEST/{k}" for k in scars_stock_test.EXPECTED_FILES),
                    )
                )
                self.assertEqual(sorted(zf.namelist()), expected_members)
                self.assertEqual(zf.read("INSTALL.md"), (ROOT / scars_stock_test.GUIDE).read_bytes())
                scars_stock_test.check_rule(
                    zf.read("V2_TEST/" + scars_stock_test.SURFACE_FX_XML),
                    SAMPLE_SPEC,
                )


load_tests = registered(ScarsStockTest)
