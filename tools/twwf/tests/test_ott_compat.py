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

    def test_no_starting_ai_pop_override(self):
        """Per owner ruling, no V2_OTT_FairPop.xml or StartingAIPopulation override ships."""
        self.assertFalse((ROOT / "mod/Data/XML/V2_OTT_FairPop.xml").exists())

    def test_assemble_layers_ott_compat(self):
        """assemble() adds V2_OTT_Compat, sets ModInfo, and keeps OTT's StartingAIPopulation untouched."""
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
            ott_compat.OTT_TEXT_SRC: (ROOT / ott_compat.OTT_TEXT_SRC).read_bytes(),
        }
        with (
            mock.patch.object(player_front, "assemble", side_effect=lambda *_: dict(base_files)),
            mock.patch.object(player_front, "check_player"),
            mock.patch.object(pkg, "snapshot", side_effect=lambda _r, paths: {p: snaps[p] for p in paths}),
        ):
            out = ott_compat.assemble("HEAD", {}, {}, art=b"jpeg")
            self.assertIn(ott_compat.OTT_COMPAT_LUA, out)
            self.assertIn(ott_compat.OTT_TEXT_CSV, out)
            ott_text = out[ott_compat.OTT_TEXT_CSV].decode("utf-16")
            self.assertIn("OTT_TITLE_CAMPAIGN_INTRO", ott_text)
            self.assertIn("OTT_OVERVIEW_CAMPAIGN_INTRO", ott_text)
            self.assertNotIn("Data/XML/V2_OTT_FairPop.xml", out)
            meta = ET.fromstring(out[pkg.META])
            self.assertEqual(meta.findtext("ModInfo/Name"), ott_compat.MOD_NAME)
            self.assertIn("2993435986", meta.findtext("ModInfo/Description"))
            self.assertIn("BELOW", meta.findtext("ModInfo/Description"))

    def test_assemble_rejects_copied_ott_files(self):
        """assemble() fails closed if any OTT_* or ModCompanyData/campaign intro file sneaks in."""
        snaps = {
            "mod/" + ott_compat.OTT_COMPAT_LUA: (ROOT / "mod" / ott_compat.OTT_COMPAT_LUA).read_bytes(),
            ott_compat.OTT_TEXT_SRC: (ROOT / ott_compat.OTT_TEXT_SRC).read_bytes(),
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
        """assemble_standalone() includes AI entries, V2_OTT_Compat, V2_Bread, and native XML rules."""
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
            self.assertIn(ott_compat.OTT_TEXT_CSV, out)
            self.assertIn(ott_compat.BREAD_SCRIPT, out)
            self.assertIn(player_front.BREAD, out)
            self.assertIn(ott_compat.CAMPAIGN_XML, out)
            self.assertIn("TEXT_V2_BREAD_TITLE", out[pkg.CSV].decode("utf-16"))
            self.assertNotIn("Data/XML/V2_OTT_FairPop.xml", out)
            self.assertIn(player_front.TACTICAL_AI_XML, out)
            self.assertIn(pkg.AI_ENTRY, out)
            self.assertIn(pkg.AI_STRATEGIC_ENTRY, out)
            self.assertIn("Data/XML/V2_Trials.xml", out)
            self.assertIn("Data/XML/V2_Bombers.xml", out)


if __name__ == "__main__":
    unittest.main()
