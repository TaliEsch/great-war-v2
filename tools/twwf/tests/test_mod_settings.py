"""Offline unit tests for the Mod Settings registry, UI hook, and TEST kit boundary."""

import os
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest import mock
from xml.etree import ElementTree as ET

from tools.twwf import game_data
from tools.twwf import package as pkg

ROOT = Path(__file__).resolve().parents[3]


def lua51():
    """Return the pinned offline Lua 5.1 binary path from TWWF_CHECK_ENV or work/checks."""
    env = Path(os.environ.get("TWWF_CHECK_ENV", ROOT / "work/checks"))
    lua = env / "usr/bin/lua5.1"
    if not lua.is_file():
        common = subprocess.check_output(
            ["git", "rev-parse", "--path-format=absolute", "--git-common-dir"],
            cwd=ROOT,
            text=True,
        ).strip()
        lua = Path(common).parent / "work/checks/usr/bin/lua5.1"
    return lua


class ModSettingsTests(unittest.TestCase):
    """Verify Mod Settings Lua behavior and strict separation of TEST probes."""

    def test_lua_suite(self):
        """Run the offline Lua 5.1 suite covering Registry, Server, UI tab, and ProbeA."""
        res = subprocess.run(
            [str(lua51()), "tools/lua/test_mod_settings.lua"],
            cwd=ROOT,
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("[ModSettings] hooked UI_GameOptionsConsolidated", res.stdout)
        self.assertIn("[ModSettings] open count=2 order=probe_a,probe_b", res.stdout)
        self.assertIn("[ModSettings] srv set mod=probe_b key=flag val=true", res.stdout)
        self.assertIn("test_mod_settings: OK", res.stdout)

    def test_dll_mods_lua_suite(self):
        """Run the offline Lua 5.1 suite covering ModStore, Server persistence, and Mod Manager DLL tab."""
        res = subprocess.run(
            [str(lua51()), "tools/lua/test_dll_mods.lua"],
            cwd=ROOT,
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("[ModSettings] hooked UI_ModManager_Scene", res.stdout)
        self.assertIn("test_dll_mods: OK", res.stdout)

    def test_star_recovery_lua_suite(self):
        """Run the offline Lua 5.1 suite covering display-only campaign region star recovery date (Q06)."""
        res = subprocess.run(
            [str(lua51()), "tools/lua/test_star_recovery.lua"],
            cwd=ROOT,
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("test_star_recovery: OK", res.stdout)

    def test_star_recovery_ten_language_fit(self):
        """Verify Q06 star-recovery labels localize all 10 shipped languages and fit one short line."""
        raw = (ROOT / "mod/Data/Text/V2_StarRecovery.tsv").read_bytes()
        table_rows = pkg.rows({pkg.CSV: pkg.localized_table(raw)})
        header = table_rows[0]
        by_id = {row[0]: dict(zip(header[3:], row[3:], strict=True)) for row in table_rows[1:]}
        shipped_10 = (
            "ENGLISH",
            "UNITED_KINGDOM",
            "GERMAN",
            "FRENCH",
            "SPANISH",
            "ITALIAN",
            "CHINESE",
            "RUSSIAN",
            "POLISH",
            "TURKISH",
        )
        month_keys = [f"TEXT_V2_STAR_MONTH_{m:02d}" for m in range(1, 13)]
        short_key = "TEXT_V2_STAR_COMPACT"
        formats = ("TEXT_V2_STAR_NEXT_QUIET", "TEXT_V2_STAR_EARLIEST_QUIET", short_key)
        for key in (*formats, *month_keys):
            self.assertIn(key, by_id, key)
        cjk_start = 0x2E7F
        for lang in shipped_10:
            self.assertEqual(by_id["TEXT_V2_STAR_FIELD"][lang], "##2 · " + by_id[short_key][lang])
            for fmt_key in formats:
                template = by_id[fmt_key][lang]
                self.assertIn("##0", template, f"{fmt_key}/{lang}")
                self.assertIn("##1", template, f"{fmt_key}/{lang}")
                for mkey in month_keys:
                    month_val = by_id[mkey][lang]
                    rendered = template.replace("##0", month_val).replace("##1", "1918")
                    # Visual width units: CJK characters count as 2, ASCII/Latin/Cyrillic as 1.
                    vis_width = sum(2 if ord(ch) > cjk_start else 1 for ch in rendered)
                    self.assertLessEqual(
                        vis_width,
                        12 if fmt_key == short_key else 36,
                        f"{fmt_key}/{lang}/{mkey} too wide ({vis_width}): {rendered}",
                    )
                    if fmt_key == short_key:
                        self.assertTrue(rendered.endswith(("?", "\N{FULLWIDTH QUESTION MARK}")), rendered)
                    # Only the 4-digit year (and Chinese month numeral) may appear — no star counts.
                    self.assertNotIn("/", rendered, f"no extra star fraction in {rendered}")

    def test_tsv_keys_and_localized_header_validation(self):
        """Verify tsv_keys/localized_table handle 2-col & 11-col TSVs and reject malformed headers."""
        two_col_keys = pkg.tsv_keys((ROOT / "mod/Data/Text/V2_ModSettings.tsv").read_bytes())
        self.assertIn("TEXT_V2_MODS_TAB", two_col_keys)
        eleven_col_keys = pkg.tsv_keys((ROOT / "mod/Data/Text/V2_StarRecovery.tsv").read_bytes())
        self.assertIn("TEXT_V2_STAR_NEXT_QUIET", eleven_col_keys)
        self.assertIn("TEXT_V2_STAR_EARLIEST_QUIET", eleven_col_keys)
        self.assertIn("TEXT_V2_STAR_COMPACT", eleven_col_keys)
        self.assertIn("TEXT_V2_STAR_FIELD", eleven_col_keys)
        specific_fields = (
            "32_4",
            "40_2",
            "41_2",
            "91_2",
            "134_2",
            "1_4",
            "9_3",
            "26_2",
            "45_2",
            "50_3",
            "60_2",
            "114_2",
            "118_2",
            "121_2",
            "144_2",
        )
        for field in specific_fields:
            self.assertIn("TEXT_V2_STAR_FIELD_" + field, eleven_col_keys)
        expected_star_keys = 16 + len(specific_fields)
        self.assertEqual(len(eleven_col_keys), expected_star_keys)

        bad_inputs = (
            b"TEXT ID\tENGLISH\tEXTRA_COL\nTEXT_A\tHello\tWorld\n",
            b"TEXT ID\tENGLISH\tENGLISH\nTEXT_A\tHello\tHello\n",
            b"TEXT ID\tGERMAN\nTEXT_A\tHallo\n",
            b"TEXT ID\tENGLISH\n",
            b"TEXT ID\tENGLISH\nTEXT_A\tHello\tExtra\n",
            b"TEXT_A\tHello\tExtra\n",
        )
        for bad in bad_inputs:
            with self.assertRaises(ValueError):
                pkg.tsv_keys(bad)
        with self.assertRaises(ValueError):
            pkg.localized_table(b"KEY\tENGLISH\nTEXT_A\tHello\n")

    def test_player_only_boundary(self):
        """Shipped Mod Settings files pass player_only while TEST probes stay excluded."""
        shipped = {}
        for rel in (
            "mod/Data/luaversions/current/lua/SetupEmptyUI.lua",
            "mod/Data/luaversions/current/lua/ModSettings/Registry.lua",
            "mod/Data/luaversions/current/lua/ModSettings/ModStore.lua",
            "mod/Data/luaversions/current/lua/ModSettings/Server.lua",
            "mod/Data/luaversions/current/lua/ModSettings/AICheatsBridge.lua",
            "mod/Data/luaversions/current/lua/ModSettings/Specs/Index.lua",
            "mod/Data/luaversions/current/lua/ModSettings/Specs/V2_AICheatsSpec.lua",
            "mod/Data/luaversions/current/lua/V2/Mechanics/ai_cheatsData.lua",
            "mod/Data/luaversions/current/lua/V2/Mechanics/ai_cheats.lua",
            "mod/Data/luaversions/current/lua/V2/Mechanics/star_recovery.lua",
            "mod/Data/luaversions/current/lua/UI/V2_UiCommon.lua",
            "mod/Data/luaversions/current/lua/UI/V2_ModSettingsUI.lua",
            "mod/Data/luaversions/current/lua/UI/V2_DllModsUI.lua",
            "mod/Data/luaversions/current/lua/UI/V2_StarRecoveryUI.lua",
            "mod/Data/XML/V2_AICheats.xml",
            "mod/Data/Text/V2_ModSettings.tsv",
            "mod/Data/Text/V2_StarRecovery.tsv",
        ):
            path = ROOT / rel
            self.assertTrue(path.is_file(), rel)
            shipped[rel] = path.read_bytes()
        pkg.player_only(shipped)
        self.assertIn(
            "ModSettings.Specs.V2_AICheatsSpec",
            (ROOT / "mod/Data/luaversions/current/lua/ModSettings/Specs/Index.lua").read_text(),
        )
        with self.assertRaises(ValueError):
            pkg.player_only(
                {"V2_TESTModSettingsProbeA.lua": (ROOT / "tools/lua/V2_TESTModSettingsProbeA.lua").read_bytes()}
            )
        with self.assertRaises(ValueError):
            pkg.player_only(
                {"V2_TESTModSettingsProbeB.lua": (ROOT / "tools/lua/V2_TESTModSettingsProbeB.lua").read_bytes()}
            )

    def test_tsv_labels(self):
        """Mod Settings TSV defines all required stock-style UI and approved DLL warning strings."""
        raw = (ROOT / "mod/Data/Text/V2_ModSettings.tsv").read_bytes()
        labels = pkg.fallback_labels(raw)
        self.assertEqual(labels["TEXT_V2_MODS_TAB"], "MODS")
        self.assertEqual(labels["TEXT_V2_MODS_RAW"], "##0")
        self.assertIn("TEXT_V2_ADDON_MISSING_NOTICE", labels)
        self.assertEqual(labels["TEXT_V2_DLL_TAB_MODS"], "MODS")
        self.assertEqual(labels["TEXT_V2_DLL_TAB_DLLS"], "DLL MODS")
        self.assertEqual(labels["TEXT_V2_DLL_APPLY_RESTART"], "APPLY AND RESTART")
        self.assertEqual(labels["TEXT_V2_DLL_WARN_TITLE"], "ENABLE CODE MOD?")
        self.assertEqual(
            labels["TEXT_V2_DLL_WARN_BODY"],
            "This mod runs the mod maker's own program code on your computer. Only turn it on if you trust"
            " the author. A broken mod can crash the game or harm your files.",
        )
        self.assertEqual(labels["TEXT_V2_DLL_WARN_DONT_SHOW"], "Do not show this again")
        self.assertEqual(labels["TEXT_V2_DLL_WARN_CONFIRM"], "CONFIRM")
        self.assertEqual(labels["TEXT_V2_DLL_WARN_CANCEL"], "CANCEL")
        self.assertEqual(labels["TEXT_V2_DLL_STATUS_BUILTIN"], "Built-in (Always On)")
        self.assertIn("TEXT_V2_DLL_CORE_META", labels)
        self.assertIn("TEXT_V2_DLL_CORE_DESC", labels)
        self.assertIn("TEXT_V2_DLL_DEFAULT_META", labels)
        self.assertIn("TEXT_V2_DLL_DEFAULT_DESC", labels)
        self.assertIn("TEXT_V2_DLL_STATUS_CORE_CRASHED", labels)
        self.assertIn("TEXT_V2_DLL_NOTICE_CORE_CRASH", labels)
        self.assertIn("TEXT_V2_DLL_NOTICE_MOD_CRASH", labels)
        self.assertIn("TEXT_V2_DLL_NOTICE_UNKNOWN_CRASH", labels)
        self.assertIn("TEXT_V2_DLL_QUIT_NOTICE", labels)
        self.assertIn("TEXT_V2_DLL_SAVE_FAILED", labels)
        self.assertIn("TEXT_V2_DLL_PAGE_PREV", labels)
        self.assertIn("TEXT_V2_DLL_PAGE_NEXT", labels)

    def test_warning_modal_ten_language_offline_fit(self):
        """Verify DialogBox warning geometry fits all 10 game UI languages without clipping."""
        raw = (ROOT / "mod/Data/Text/V2_ModSettings.tsv").read_bytes()
        labels = pkg.fallback_labels(raw)
        # Confirm english_table populates every supported language column cleanly in V2.csv.
        table_rows = pkg.rows({pkg.CSV: pkg.english_table(labels)})
        by_id = {row[0]: row[3:] for row in table_rows[1:]}
        for key in (
            "TEXT_V2_DLL_WARN_TITLE",
            "TEXT_V2_DLL_WARN_BODY",
            "TEXT_V2_DLL_WARN_DONT_SHOW",
            "TEXT_V2_DLL_WARN_CONFIRM",
            "TEXT_V2_DLL_WARN_CANCEL",
        ):
            self.assertEqual(len(by_id[key]), len(pkg.LANGUAGES))
            self.assertTrue(all(cell == labels[key] for cell in by_id[key]))

        # Read actual exported WARN_MODAL_LAYOUT geometry from V2_DllModsUI.lua so layout regressions fail here.
        lua_expr = (
            "package.path='mod/Data/luaversions/current/lua/?.lua;'..package.path; "
            "local L=require('UI.V2_DllModsUI').WARN_MODAL_LAYOUT; "
            "print(L.dialog_group.width, L.dialog_group.height, "
            "L.caption.width, L.caption.height, "
            "L.button_group.width, L.confirm_btn.width, L.cancel_btn.width)"
        )
        out = subprocess.check_output([str(lua51()), "-e", lua_expr], cwd=ROOT, text=True).strip()
        dlg_w, dlg_h, cap_w, cap_h, bgrp_w, cbtn_w, xbtn_w = (float(x) for x in out.split())
        screen_w, screen_h = 1280.0, 720.0
        dlg_w_px, dlg_h_px = dlg_w * screen_w, dlg_h * screen_h
        caption_w_px = int(dlg_w_px * cap_w)
        caption_h_px = int(dlg_h_px * cap_h)
        line_h_px = 20
        max_lines = caption_h_px // line_h_px
        self.assertGreaterEqual(max_lines, 6)

        # Check all 10 supported game UI languages (Latin + Cyrillic + CJK/Korean wide-glyph budgets)
        # against conservative worst-case expansion (1.45x European, 16 px wide CJK/Korean glyphs).
        ten_languages = (
            ("ENGLISH", 1.00, 9.0),
            ("FRENCH", 1.35, 9.0),
            ("GERMAN", 1.45, 9.5),
            ("SPANISH", 1.35, 9.0),
            ("ITALIAN", 1.30, 9.0),
            ("POLISH", 1.35, 9.0),
            ("RUSSIAN", 1.45, 9.5),
            ("PORTUGUESE", 1.35, 9.0),
            ("CHINESE", 0.55, 16.0),
            ("KOREAN", 0.65, 16.0),
        )
        body_chars = len(labels["TEXT_V2_DLL_WARN_BODY"])
        for lang, scale, glyph_px in ten_languages:
            est_chars = int(body_chars * scale) + 1
            chars_per_line = max(1, int((caption_w_px * 0.92) // glyph_px))
            est_lines = (est_chars + chars_per_line - 1) // chars_per_line
            self.assertLessEqual(
                est_lines,
                max_lines - 1,
                f"{lang} body estimate ({est_lines} lines) must keep >=1 line spare inside {max_lines}-line box",
            )
        # Confirm both button widths fit stock-capitalized CONFIRM/CANCEL even at 1.45x expansion.
        for key, btn_frac in (("TEXT_V2_DLL_WARN_CONFIRM", cbtn_w), ("TEXT_V2_DLL_WARN_CANCEL", xbtn_w)):
            btn_w_px = dlg_w_px * bgrp_w * btn_frac
            self.assertEqual(labels[key], labels[key].upper(), f"{key} must use stock capitals")
            self.assertLessEqual(len(labels[key]) * 1.45 * 14, btn_w_px)

    def test_modsettings_archive(self):
        """package.modsettings_archive seals the TEST-only probes, XML map, and CSV cleanly."""
        rev = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
        validated = []

        def check_extracted(folder):
            validated.append(folder)
            game_data.check_xml(folder, None)

        with tempfile.TemporaryDirectory(dir=pkg.ROOT) as tmp, mock.patch.object(pkg, "WORK", Path(tmp).resolve()):
            out = pkg.WORK / "build"
            out.mkdir()
            archive, _ = pkg.modsettings_archive(rev, out, check_extracted)
            zip_path = archive if archive.is_absolute() else pkg.WORK / archive
            with zipfile.ZipFile(zip_path) as zf:
                files = {name: zf.read(name) for name in zf.namelist() if not name.endswith("/")}
        self.assertEqual(len(validated), 1)
        self.assertIn("V2_TEST/Data/XML/ModConfig.xml", files)
        self.assertIn("V2_TEST/Data/XML/V2_TEST_ModSettings.xml", files)
        inst_root = ET.fromstring(files["V2_TEST/Data/XML/V2_TEST_ModSettings.xml"])
        inst = inst_root.find("Instance")
        self.assertIsNotNone(inst)
        self.assertEqual(inst.attrib.get("Variant"), "Base_SimpleRTS_Skirmish_Instance")
        desc = inst.find("LocationDescriptionTextID")
        self.assertIsNotNone(desc)
        self.assertEqual(desc.attrib.get("network"), "client")
        flag = inst.find("MapFlagPosition")
        self.assertIsNotNone(flag)
        self.assertEqual(flag.attrib.get("network"), "client")
        self.assertIn("V2_TEST/Data/Text/V2.csv", files)
        self.assertIn(f"V2_TEST/{pkg.LUA}SetupEmptyUI.lua", files)
        self.assertIn(f"V2_TEST/{pkg.LUA}ModSettings/Registry.lua", files)
        self.assertIn(f"V2_TEST/{pkg.LUA}ModSettings/ModStore.lua", files)
        self.assertIn(f"V2_TEST/{pkg.LUA}ModSettings/Server.lua", files)
        self.assertIn(f"V2_TEST/{pkg.LUA}UI/V2_UiCommon.lua", files)
        self.assertIn(f"V2_TEST/{pkg.LUA}UI/V2_ModSettingsUI.lua", files)
        self.assertIn(f"V2_TEST/{pkg.LUA}UI/V2_DllModsUI.lua", files)
        self.assertIn(f"V2_TEST/{pkg.LUA}MapScripts/V2_TESTModSettingsProbeB.lua", files)
        for tag in (
            "bool_btn_mouse_on",
            "bool_btn_signal",
            "slot_early_in_change",
            "bool_on_change",
            "before_net_set",
        ):
            self.assertIn(f"V2_TEST/{pkg.LUA}ModSettings/Specs/V2_TESTMS_{tag}.lua", files)
        index_src = files[f"V2_TEST/{pkg.LUA}ModSettings/Specs/Index.lua"].decode("utf-8")
        self.assertIn("probe_a", index_src)
        map_xml = files["V2_TEST/Data/XML/V2_TEST_ModSettings.xml"].decode("utf-8")
        self.assertIn("V2_TEST_MODSETTINGS", map_xml)
        self.assertIn("V2_TESTModSettingsProbeB.lua", map_xml)
        self.assertNotIn("IsSkirmishMap", map_xml)
        with self.assertRaises(ValueError):
            pkg.player_only(files)


if __name__ == "__main__":
    unittest.main()
