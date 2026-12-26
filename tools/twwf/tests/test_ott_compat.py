"""Offline unit tests for Over the Top (Workshop 2993435986) compatibility packaging and Lua."""

import subprocess
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest import mock

from tools import daily
from tools.twwf import ott_compat, pilot, player_front
from tools.twwf import package as pkg

ROOT = Path(__file__).resolve().parents[3]


class OttCompatTests(unittest.TestCase):
    """Verify Over the Top compatibility XML, Lua, packaging boundary, and CLI rules."""

    def test_lua_suite(self):
        """Run the offline Lua 5.1 OTT compatibility test suite."""
        lua, _ = pilot.replay_inputs(ROOT, None)
        res = subprocess.run(
            [str(lua), "tools/lua/test_ott_compat.lua"],
            cwd=ROOT,
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("test_ott_compat: OK", res.stdout)

    def test_fair_pop_xml_shape(self):
        """V2_OTT_FairPop.xml overrides StartingAIPopulation=32 for all 5 stock faction objects."""
        xml_path = ROOT / "mod" / ott_compat.FAIR_POP_XML
        self.assertTrue(xml_path.is_file())
        root = ET.parse(xml_path).getroot()
        self.assertEqual(root.tag, "ObjectTypeList")
        seen = {}
        for cls in root.findall("ObjectTypeClass"):
            name = cls.attrib["Name"]
            self.assertIn("Modify", cls.attrib)
            entries = cls.findall("AttributeDirectoryComponent/DynamicBaseValues/Entry")
            self.assertEqual(len(entries), 1)
            self.assertEqual(entries[0].findtext("Key"), "StartingAIPopulation")
            seen[name] = entries[0].findtext("Value/OverrideValue")
        self.assertEqual(
            seen,
            {
                "Faction1": "32",
                "Faction1_Strategic": "32",
                "Faction2": "32",
                "Faction2_Strategic": "32",
                "Replay": "32",
            },
        )

    def test_assemble_layers_ott_compat_and_toggle(self):
        """assemble() adds V2_OTT_Compat, sets ModInfo, toggles FairPop, and rejects OTT copies."""
        base_files = {
            pkg.META: (ROOT / "mod" / pkg.META).read_bytes(),
            pkg.CONFIG: (
                b'<?xml version="1.0" encoding="utf-8"?>'
                b"<ModConfigs><ModConfig><AdditionalGameObjectXMLFiles>"
                b"<Entry>V2_Trials.xml</Entry>"
                b"</AdditionalGameObjectXMLFiles></ModConfig></ModConfigs>"
            ),
        }
        snaps = {
            "mod/" + ott_compat.OTT_COMPAT_LUA: (ROOT / "mod" / ott_compat.OTT_COMPAT_LUA).read_bytes(),
            "mod/" + ott_compat.FAIR_POP_XML: (ROOT / "mod" / ott_compat.FAIR_POP_XML).read_bytes(),
        }
        with (
            mock.patch.object(player_front, "assemble", side_effect=lambda *_: dict(base_files)),
            mock.patch.object(player_front, "check_player"),
            mock.patch.object(pkg, "snapshot", side_effect=lambda _r, paths: {p: snaps[p] for p in paths}),
        ):
            out = ott_compat.assemble("HEAD", {}, {}, art=b"jpeg")
            self.assertIn(ott_compat.OTT_COMPAT_LUA, out)
            self.assertIn(ott_compat.FAIR_POP_XML, out)
            cfg = ET.fromstring(out[pkg.CONFIG])
            entries = [e.text for e in cfg.findall("ModConfig/AdditionalGameObjectXMLFiles/Entry")]
            self.assertIn("V2_OTT_FairPop.xml", entries)
            meta = ET.fromstring(out[pkg.META])
            self.assertEqual(meta.findtext("ModInfo/Name"), ott_compat.MOD_NAME)
            self.assertIn("2993435986", meta.findtext("ModInfo/Description"))
            self.assertIn("BELOW", meta.findtext("ModInfo/Description"))

            with mock.patch.object(ott_compat, "INCLUDE_FAIR_POP", False):
                out_no_pop = ott_compat.assemble("HEAD", {}, {}, art=b"jpeg")
                self.assertNotIn(ott_compat.FAIR_POP_XML, out_no_pop)
                cfg2 = ET.fromstring(out_no_pop[pkg.CONFIG])
                entries2 = [e.text for e in cfg2.findall("ModConfig/AdditionalGameObjectXMLFiles/Entry")]
                self.assertNotIn("V2_OTT_FairPop.xml", entries2)

    def test_assemble_rejects_copied_ott_files(self):
        """assemble() fails closed if any OTT_* or ModCompanyData/campaign intro file sneaks in."""
        snaps = {
            "mod/" + ott_compat.OTT_COMPAT_LUA: (ROOT / "mod" / ott_compat.OTT_COMPAT_LUA).read_bytes(),
            "mod/" + ott_compat.FAIR_POP_XML: (ROOT / "mod" / ott_compat.FAIR_POP_XML).read_bytes(),
        }
        for bad_path in (
            "Data/XML/OTT_Factions.xml",
            pkg.LUA + "AI/ModCompanyData.lua",
            pkg.LUA + "MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua",
        ):
            base_files = {
                pkg.META: (ROOT / "mod" / pkg.META).read_bytes(),
                pkg.CONFIG: (
                    b'<?xml version="1.0" encoding="utf-8"?>'
                    b"<ModConfigs><ModConfig><AdditionalGameObjectXMLFiles/></ModConfig></ModConfigs>"
                ),
                bad_path: b"-- forbidden copy",
            }
            with (
                mock.patch.object(player_front, "assemble", return_value=base_files),
                mock.patch.object(player_front, "check_player"),
                mock.patch.object(pkg, "snapshot", side_effect=lambda _r, paths: {p: snaps[p] for p in paths}),
                self.assertRaises(ValueError),
            ):
                ott_compat.assemble("HEAD", {}, {}, art=b"jpeg")

    def test_daily_ott_cannot_install(self):
        """tools.daily --ott / --ott-lite --install are refused as archive-only."""
        self.assertGreater(len(ott_compat.ott_tile()), 1024)
        with (
            mock.patch.object(daily.game, "install") as install,
            mock.patch.object(ott_compat, "build") as build,
            mock.patch.object(ott_compat, "build_standalone") as build_lite,
        ):
            for flag in ("--ott", "--ott-lite"):
                with self.assertRaises(SystemExit) as caught:
                    daily.main([flag, "--install"])
                self.assertEqual(caught.exception.code, 2)
            install.assert_not_called()
            build.assert_not_called()
            build_lite.assert_not_called()

    def test_assemble_standalone_packages_ai_and_rules(self):
        """assemble_standalone() includes AI entries, V2_OTT_Compat, FairPop, and native XML rules."""
        pers = (
            b"<AI_Personalities>"
            b"<AIPersonalityTypeClass name='Balanced'>"
            b"<LuaFilename>lua\\AI\\V2_TESTTactical.lua</LuaFilename></AIPersonalityTypeClass>"
            b"<AIPersonalityTypeClass name='BalancedStrategic'>"
            b"<LuaFilename>lua\\AI\\V2_TESTStrategic.lua</LuaFilename></AIPersonalityTypeClass>"
            b"</AI_Personalities>"
        )
        with (
            mock.patch.object(pkg, "_personalities", return_value=pers),
            mock.patch.object(
                pkg, "snapshot", side_effect=lambda _r, names: {n: (ROOT / n).read_bytes() for n in names}
            ),
        ):
            out = ott_compat.assemble_standalone("HEAD", art=b"jpeg")
            self.assertIn(ott_compat.OTT_COMPAT_LUA, out)
            self.assertIn(ott_compat.FAIR_POP_XML, out)
            self.assertIn(player_front.TACTICAL_AI_XML, out)
            self.assertIn(pkg.AI_ENTRY, out)
            self.assertIn(pkg.AI_STRATEGIC_ENTRY, out)
            self.assertIn("Data/XML/V2_Trials.xml", out)
            self.assertIn("Data/XML/V2_Bombers.xml", out)


if __name__ == "__main__":
    unittest.main()
