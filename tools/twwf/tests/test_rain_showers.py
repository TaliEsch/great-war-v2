"""Offline checks for the isolated Rain in Showers private TEST kit."""

import os
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

from tools import finish
from tools.twwf import game_data, rain_showers_test
from tools.twwf import package as pkg
from tools.twwf.tests import isolated_finish, read_tracked, registered

ROOT = Path(__file__).resolve().parents[3]


def _phase_xml(spec):
    weather, intensity, lightning, duration, ease, *rest = spec
    fog_tag = f"<FogPlaneInterpolationAlpha>{rest[0]}</FogPlaneInterpolationAlpha>" if rest else ""
    return (
        f"<Phase><Weather>{weather}</Weather><EmitterIntensity>{intensity}</EmitterIntensity>"
        f"<LightningIntensity>{lightning}</LightningIntensity><Duration>{duration}</Duration>"
        f"<EaseOutDuration>{ease}</EaseOutDuration>{fog_tag}</Phase>"
    )


def _make_stock_weather_xml(*, constant_duration="500", lightning_on_const="0.0") -> bytes:
    random_phases = "\n      ".join(
        _phase_xml(spec)
        for spec in (
            ("CLEAR", "0.0", "0.0", "10", "5"),
            ("RAIN", "0.5", "2.0", "5", "10", "0.2"),
            ("RAIN", "1.0", "0.0", "90", "5", "0.0"),
            ("RAIN", "0.25", "0.5", "10", "10", "0.3"),
            ("CLEAR", "0.0", "0.0", "50", "5"),
            ("RAIN", "1.0", "0.75", "10", "5", "0.0"),
            ("CLEAR", "0.0", "0.0", "40", "5"),
        )
    )
    return f"""<?xml version="1.0" encoding="utf-8"?>
<WeatherScenarios>
  <WeatherScenarioClass name="Default_Always_Clear">
    <RandomizePatternSelection>false</RandomizePatternSelection>
    <Patterns>{_phase_xml(("CLEAR", "0.0", "0.0", "20", "10"))}</Patterns>
  </WeatherScenarioClass>
  <WeatherScenarioClass name="Rain_Random">
    <EmitterName>FX_Weather_Rain_00.alo</EmitterName>
    <RandomizePatternSelection>true</RandomizePatternSelection>
    <Patterns>
      {random_phases}
    </Patterns>
  </WeatherScenarioClass>
  <WeatherScenarioClass name="Rain_Constant">
    <EmitterName>FX_Weather_Rain_00.alo</EmitterName>
    <RandomizePatternSelection>false</RandomizePatternSelection>
    <Patterns>{_phase_xml(("RAIN", "1.0", lightning_on_const, constant_duration, "5"))}</Patterns>
  </WeatherScenarioClass>
  <WeatherScenarioClass name="Rain_Constant_NoFog">
    <EmitterName>FX_Weather_Rain_00.alo</EmitterName>
    <RandomizePatternSelection>false</RandomizePatternSelection>
    <Patterns>{_phase_xml(("RAIN", "1.0", "0.0", "500", "5"))}</Patterns>
  </WeatherScenarioClass>
  <WeatherScenarioClass name="Snow_Constant">
    <EmitterName>FX_Weather_Snow_Flurries_00.alo</EmitterName>
    <RandomizePatternSelection>false</RandomizePatternSelection>
    <Patterns>{_phase_xml(("SNOW", "1.0", "0.0", "500", "5"))}</Patterns>
  </WeatherScenarioClass>
  <WeatherScenarioClass name="Snow_Flurries_Constant">
    <EmitterName>FX_Weather_Snow_Flurries_00.alo</EmitterName>
    <RandomizePatternSelection>false</RandomizePatternSelection>
    <Patterns>{_phase_xml(("SNOW", "1.0", "0.0", "500", "5"))}</Patterns>
  </WeatherScenarioClass>
</WeatherScenarios>
""".encode()


class RainShowersTest(unittest.TestCase):
    def test_patch_rule_and_refusals(self):
        stock_bytes = _make_stock_weather_xml()
        patched = rain_showers_test.patch_weather_scenarios(stock_bytes)
        rain_showers_test.check_rule(patched, stock_bytes)

        # Nonzero lightning, wrong emitter, or mutated sibling scenario must fail closed.
        for bad in (
            patched.replace(
                b"<LightningIntensity>0.0</LightningIntensity>", b"<LightningIntensity>2.0</LightningIntensity>", 1
            ),
            patched.replace(b"FX_Weather_Rain_00.alo", b"FX_Weather_Snow_Flurries_00.alo"),
            patched.replace(b"<Duration>20</Duration>", b"<Duration>99</Duration>"),
        ):
            with self.assertRaises(ValueError):
                rain_showers_test.check_rule(bad, stock_bytes)

    def test_only_the_intended_scenario_and_phase_values_change(self):
        stock = _make_stock_weather_xml()
        for tag, replacement in (("FogPlaneInterpolationAlpha", "0.9"), ("LightningIntensity", "1.0")):
            xml = ET.fromstring(rain_showers_test.patch_weather_scenarios(stock))
            patched = xml.find("WeatherScenarioClass[@name='Rain_Constant']")
            field = patched.find("Patterns/Phase/" + tag)
            self.assertIsNotNone(field)
            self.assertNotEqual(field.text, replacement)
            field.text = replacement
            with self.assertRaises(ValueError):
                rain_showers_test.check_rule(ET.tostring(xml), stock)
        patched = ET.fromstring(rain_showers_test.patch_weather_scenarios(stock)).find(
            "WeatherScenarioClass[@name='Rain_Constant']"
        )
        extra = ET.SubElement(patched, "Patterns")
        extra.append(ET.Element("Phase"))
        with self.assertRaises(ValueError):
            list(game_data.references(patched, "weather"))
        unrelated = ET.fromstring("<ModConfig><EmitterIntensity>1</EmitterIntensity></ModConfig>")
        with self.assertRaises(ValueError):
            list(game_data.references(unrelated, "unrelated"))

    def test_cli_rain_showers(self):
        parsed = finish.parse_args(["--TEST", "rain-showers"])
        self.assertEqual(parsed.winner, "rain-showers")
        self.assertIsNone(parsed.scale)
        self.assertIsNone(parsed.multiplier)

    def test_stock_pin_synthetic_and_private(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            xml_dir = base / "xml"
            xml_dir.mkdir(parents=True, exist_ok=True)
            (xml_dir / "WeatherScenarios.xml").write_bytes(_make_stock_weather_xml())
            rain_showers_test.check_stock(base, pin_digest=False)

            (xml_dir / "WeatherScenarios.xml").write_bytes(_make_stock_weather_xml(constant_duration="100"))
            with self.assertRaises(ValueError):
                rain_showers_test.check_stock(base, pin_digest=False)

            (xml_dir / "WeatherScenarios.xml").write_bytes(_make_stock_weather_xml(lightning_on_const="1.0"))
            with self.assertRaises(ValueError):
                rain_showers_test.check_stock(base, pin_digest=False)

        sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
        if sample:
            base = Path(sample) / "ModTools/src"
            raw = rain_showers_test.check_stock(base, pin_digest=True)
            weather = rain_showers_test.patch_weather_scenarios(raw)
            rain_showers_test.check_rule(weather, raw)
            with tempfile.TemporaryDirectory() as tmp:
                stage = Path(tmp) / "extracted"
                with patch.object(pkg, "snapshot", side_effect=read_tracked()):
                    files = rain_showers_test.payload("0" * 40, raw)
                pkg.stage(stage, files)
                game_data.check_xml(stage, base)
                self.assertEqual((stage / rain_showers_test.XML_PATH).read_bytes(), weather)

    def test_isolated_payload_and_xml_validation(self):
        stock_bytes = _make_stock_weather_xml()

        with patch.object(pkg, "snapshot", side_effect=read_tracked()):
            files = rain_showers_test.payload("0" * 40, stock_bytes)

        self.assertEqual(tuple(sorted(files)), rain_showers_test.EXPECTED_FILES)
        meta = ET.fromstring(files[pkg.META])
        self.assertEqual(meta.findtext("ModInfo/Name"), "V2_TEST rain-showers")
        self.assertIn("TEST ONLY.", meta.findtext("ModInfo/Description") or "")

        sample = os.environ.get("TWWF_SKIRMISH_SAMPLE")
        stock = Path(sample) / "ModTools/src" if sample else None
        with tempfile.TemporaryDirectory() as tmp:
            stage = Path(tmp) / "extracted"
            pkg.stage(stage, files)
            game_data.check_xml(stage, stock)

    def test_seal_rain_showers_via_finish(self):
        rev = "d" * 40
        stock_bytes = _make_stock_weather_xml()

        with tempfile.TemporaryDirectory() as tmp:
            fake_root = Path(tmp)
            xml_dir = fake_root / "work/game/ModTools/src/xml"
            xml_dir.mkdir(parents=True)
            (xml_dir / "WeatherScenarios.xml").write_bytes(stock_bytes)
            with isolated_finish(
                pkg,
                fake_root,
                rev,
                extra_patches=(
                    patch.object(rain_showers_test, "STOCK_SHA256", pkg.digest(stock_bytes)),
                    patch.object(game_data, "check_xml", return_value=0),
                ),
            ) as (work, rev_mock, (_, xml_mock)):
                rel, digest = finish.build(winner="rain-showers", scale=None)
            rev_mock.assert_called_once_with(rain_showers_test.GUIDE)
            self.assertEqual(rel.name, f"V2-TEST-rain-showers-{rev[:12]}.zip")
            archive = work / rel
            self.assertEqual(pkg.digest(archive.read_bytes()), digest)
            extracted = archive.parent / "V2_TEST"
            xml_mock.assert_called_once_with(extracted, work / "game/ModTools/src")
            expected = rain_showers_test.patch_weather_scenarios(stock_bytes)
            self.assertEqual((extracted / rain_showers_test.XML_PATH).read_bytes(), expected)
            with ZipFile(archive) as bundle:
                self.assertEqual(bundle.read("INSTALL.md"), (ROOT / rain_showers_test.GUIDE).read_bytes())
                self.assertEqual(
                    ET.fromstring(bundle.read("V2_TEST/" + pkg.META)).findtext("ModInfo/Name"),
                    "V2_TEST rain-showers",
                )
                sealed = bundle.read("V2_TEST/" + rain_showers_test.XML_PATH)
                self.assertEqual(sealed, expected)
                rain_showers_test.check_rule(sealed, stock_bytes)


load_tests = registered(RainShowersTest)
