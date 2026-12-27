"""Tests for standalone player_front Mod Settings + AI Cheats composition and 5th adapter pin."""

import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from xml.etree import ElementTree as ET

from tools.twwf import game_data, march, package, player_front, player_mod_settings
from tools.twwf.tests import test_package


class PlayerModSettingsTest(unittest.TestCase):
    """Verify player_front relay coverage, skirmish isolation, and 5th adapter tamper refusals."""

    def _assemble_front(self):
        helper = test_package.CombinedTrialTest()
        helper.setUp()
        self.addCleanup(helper.tearDown)
        with (
            test_package.daily_workspace() as (rev, _),
            patch.object(package, "ORDER_REVISION", "HEAD"),
            patch.object(package, "_personalities", return_value=helper._FRONT_PERS),
            patch("tools.maps.mapformat.advance.baked", return_value={}),
            patch("tools.maps.mapformat.defence.baked", return_value={}),
        ):
            files = player_front.assemble(rev, helper.pair, helper.order, b"front")
        return files, helper.pair

    def test_both_seats_all_campaign_battlefields_and_skirmish_isolation(self):
        """Every strategic seat and campaign battlefield gets one relay; skirmishes stay untouched."""
        files, pair = self._assemble_front()
        self.assertEqual(
            package.digest(files[player_mod_settings.KV_ADAPTER_PATH]),
            player_mod_settings.KV_ADAPTER_PIN,
        )
        self.assertEqual(
            files[player_mod_settings.KV_ADAPTER_PATH],
            Path(player_mod_settings.KV_ADAPTER_SRC).read_bytes(),
        )
        self.assertFalse(any("v2_dllmodsui" in k.lower() for k in files))
        self.assertFalse(any("gameconstants" in k.lower() for k in files))
        self.assertFalse(any("v2_test" in k.lower() for k in files))

        # Collect every Instance across all AdditionalInstancesXMLFiles to assert zero duplicates.
        cfg = ET.fromstring(files[package.CONFIG])
        xml_names = [el.text for el in cfg.findall("ModConfig/AdditionalInstancesXMLFiles/Entry") if el.text]
        seen_cf = {}
        for xml_name in xml_names:
            root = ET.fromstring(files["Data/XML/" + xml_name])
            for inst in root:
                if inst.tag != "Instance":
                    continue
                name = inst.get("Name")
                self.assertIsNotNone(name)
                cf = name.casefold()
                self.assertNotIn(cf, seen_cf, f"duplicate Instance {name} in {xml_name} and {seen_cf.get(cf)}")
                seen_cf[cf] = (xml_name, inst)

        # All 4 strategic seats bind V2_ModSettingsStratRelay via LuaVictoryConditionsScriptName.
        for seat in player_mod_settings.STRATEGIC_SEATS:
            _, el = seen_cf[seat.casefold()]
            self.assertEqual(
                el.findtext("LuaVictoryConditionsScriptName"),
                player_mod_settings.STRAT_RELAY_SCRIPT,
            )

        # All 195 stock campaign battlefields are covered exactly once (either painted/march wrapped or TacRelay).
        allowed_tac = {
            player_mod_settings.TAC_RELAY_SCRIPT,
            player_mod_settings.MARCH_RELAY_SCRIPT,
            player_mod_settings.APPROACH_RELAY_SCRIPT,
            player_mod_settings.PAINTED_RELAY_SCRIPT,
        }
        for bf in game_data.CAMPAIGN_BATTLEFIELDS:
            self.assertIn(bf.casefold(), seen_cf, f"missing stock campaign battlefield {bf}")
            _, el = seen_cf[bf.casefold()]
            self.assertIn(el.findtext("LuaMapScriptName"), allowed_tac)

        # Skirmish XML (V2_Fields.xml) stays byte-identical and isolated from V2_ModSettingsRelay.xml.
        self.assertEqual(files[package.FIELDS], pair[package.FIELDS])
        relay_names_cf = {
            (el.get("Name") or "").casefold()
            for el in ET.fromstring(files[player_mod_settings.RELAY_XML_PATH])
            if el.tag == "Instance"
        }
        for skirmish_el in ET.fromstring(files[package.FIELDS]):
            if skirmish_el.tag == "Instance" and skirmish_el.get("Name"):
                self.assertNotIn(skirmish_el.get("Name").casefold(), relay_names_cf)

        # Real assembled V2.csv keeps translated field-heading pairs alongside campaign Mod Settings keys.
        csv_by_id = {row[0]: row[3] for row in package.rows(files)[1:]}
        self.assertEqual(csv_by_id["TEXT_V2_FIELD_ATTACK_16_1"], "Attacking Château-Thierry")
        self.assertEqual(csv_by_id["TEXT_V2_FIELD_DEFEND_16_1"], "Defending Château-Thierry")
        self.assertEqual(csv_by_id["TEXT_V2_MODS_TAB"], "MODS")

        self._assert_026_extracted_entries(files)

    def _assert_026_extracted_entries(self, files):
        """Verify 0.26 extracted XML: 15 _1914/_1916/_1918 approach siblings + 3 Thionville March entries."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "modsettings-front"
            test_package.stage(root, files)
            game_data.check_xml(root, None)
            extracted_sectors = ET.parse(root / player_front.SECTORS).getroot()
            extracted_march = ET.parse(root / march.CAMPAIGN).getroot()
            extracted_relay = ET.parse(root / player_mod_settings.RELAY_XML_PATH).getroot()
            relay_cf = {(el.get("Name") or "").casefold() for el in extracted_relay if el.tag == "Instance"}

            approach_parents = {
                "V2_CHATEAU_THIERRY_D0_APPROACH_1916": "FAR_20x22_MAP_03_000_GERMAN_1916",
                "V2_METZ_D0_APPROACH_1916": "FAR_20x25_MAP_06_000_ALLIED_1916",
                "V2_SOISSONS_D0_APPROACH_1916": "FAR_20x25_MAP_03_V1_000_GERMAN_1916",
                "V2_STENAY_D0_APPROACH_1916": "FAR_22x25_MAP_01_000_ALLIED_1916",
                "V2_PERONNE_D0_APPROACH_1916": "FAR_20x25_MAP_01_000_ALLIED_1916",
            }
            for mid, src in list(approach_parents.items()):
                fam = src.removesuffix("_1916")
                approach_parents[mid.replace("_1916", "_1914")] = fam
                approach_parents[mid.replace("_1916", "_1918")] = fam + "_1918"
            self.assertEqual(len(approach_parents), 15)
            for app_name, expected_variant in approach_parents.items():
                el = extracted_sectors.find(f"Instance[@Name='{app_name}']")
                self.assertIsNotNone(el, f"missing extracted approach sibling {app_name}")
                self.assertEqual(el.get("Variant"), expected_variant)
                self.assertEqual(el.findtext("LuaMapScriptName"), player_mod_settings.APPROACH_RELAY_SCRIPT)
                self.assertNotIn(app_name.casefold(), relay_cf)

            for thionville in ("FAR_20X25_MAP_02_000_ALLIED", march.HOME, march.LATE):
                el = extracted_march.find(f"Instance[@Name='{thionville}']")
                self.assertIsNotNone(el, f"missing extracted Thionville entry {thionville}")
                self.assertEqual(el.findtext("LuaMapScriptName"), player_mod_settings.MARCH_RELAY_SCRIPT)
                self.assertNotIn(thionville.casefold(), relay_cf)

    def test_fifth_adapter_pin_and_security_refusals(self):
        """Missing/tampered AICheatsKV, extra V2Engine refs, GameConstants, or DLL UI all fail."""
        files, _ = self._assemble_front()
        player_front.check_player(files)

        # Tampered 5th adapter pin fails.
        bad_pin = dict(files)
        bad_pin[player_mod_settings.KV_ADAPTER_PATH] += b"\n"
        with self.assertRaisesRegex(ValueError, "pin mismatch"):
            player_front.check_player(bad_pin)

        # Missing 5th adapter fails.
        no_kv = {k: v for k, v in files.items() if k != player_mod_settings.KV_ADAPTER_PATH}
        with self.assertRaisesRegex(ValueError, "missing pinned"):
            player_front.check_player(no_kv)

        # Any other player file referencing V2Engine fails pkg.player_only.
        bad_relay = dict(files)
        relay_lua = package.LUA + "ModSettings/MapRelay.lua"
        bad_relay[relay_lua] += b"\n-- V2Engine.KV_Get\n"
        with self.assertRaises(ValueError):
            player_front.check_player(bad_relay)

        # Unfinished DLL Mods UI or GameConstants overrides are rejected.
        bad_dll_ui = dict(files)
        bad_dll_ui[package.LUA + "UI/V2_DllModsUI.lua"] = b"return {}"
        with self.assertRaisesRegex(ValueError, "DLL Mods UI"):
            player_front.check_player(bad_dll_ui)

        bad_gc = dict(files)
        bad_gc["Data/XML/GameConstants.xml"] = b"<GameConstants/>"
        with self.assertRaisesRegex(ValueError, "GameConstants"):
            player_front.check_player(bad_gc)

        # Truncated V2_AICheats.xml (missing expanded generators) is rejected.
        bad_gens = dict(files)
        bad_gens[player_mod_settings.XML_PATH] = b"<GameObjectList/>"
        with self.assertRaisesRegex(ValueError, "expanded EffectGenerators"):
            player_front.check_player(bad_gens)

        # Any shipped skirmish instance from Data/XML/V2_Fields.xml sneaking into V2_ModSettingsRelay.xml is rejected.
        shipped_skirmishes = [
            el.get("Name") for el in ET.fromstring(files[package.FIELDS]) if el.tag == "Instance" and el.get("Name")
        ]
        self.assertTrue(shipped_skirmishes)
        for skirm_name in (shipped_skirmishes[0], "V2_BELLEAU"):
            bad_skirm = dict(files)
            injected = (
                f'<Instance Name="{skirm_name}" Modify="">'
                r"<LuaMapScriptName>lua\MapScripts\V2_ModSettingsTacRelay.lua</LuaMapScriptName>"
                "</Instance></Instances>"
            ).encode()
            bad_skirm[player_mod_settings.RELAY_XML_PATH] = files[player_mod_settings.RELAY_XML_PATH].replace(
                b"</Instances>",
                injected,
            )
            with self.assertRaisesRegex(ValueError, "skirmishes"):
                player_front.check_player(bad_skirm)

        # Verify all 4 March adapter pins stayed untouched.
        for name, expected_pin in player_front.ADAPTERS.items():
            self.assertEqual(package.digest(files[march.SCRIPTS + name + ".lua"]), expected_pin)

    def test_dated_alias_inheritance_receives_single_wrapped_relay(self):
        """A dated alias child inheriting a V2 field receives the parent's wrapped relay without duplication."""
        files = {
            package.CONFIG: (
                b"<ModConfigs><ModConfig><AdditionalInstancesXMLFiles>"
                b"<Entry>V2_March.xml</Entry><Entry>V2_CampaignFields.xml</Entry>"
                b"</AdditionalInstancesXMLFiles></ModConfig></ModConfigs>"
            ),
            march.CAMPAIGN: (
                b'<Instances><Instance Name="CAMPAIGN_STRATEGIC_ALLIES_01" Modify="">'
                b"<LuaMapScriptName>lua\\MapScripts\\V2_Bread.lua</LuaMapScriptName></Instance>"
                b'<Instance Name="CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01" Modify="">'
                b"<LuaMapScriptName>lua\\MapScripts\\V2_MarchLaunch.lua</LuaMapScriptName></Instance></Instances>"
            ),
            player_front.SECTORS: (
                b'<Instances><Instance Name="V2_THIONVILLE_D2_TEST_1916" Variant="V2_Campaign_Ground">'
                b"<LuaMapScriptName>lua\\MapScripts\\V2_MarchOrders.lua</LuaMapScriptName></Instance>"
                b'<Instance Name="V2_THIONVILLE_D2_TEST_1918" Variant="V2_THIONVILLE_D2_TEST_1916"/>'
                b"</Instances>"
            ),
        }
        declared_cf, seats_bound_cf = player_mod_settings._rewrite_existing_xmls(files)
        sectors_root = ET.fromstring(files[player_front.SECTORS])
        parent = sectors_root.find("Instance[@Name='V2_THIONVILLE_D2_TEST_1916']")
        alias = sectors_root.find("Instance[@Name='V2_THIONVILLE_D2_TEST_1918']")
        self.assertEqual(parent.findtext("LuaMapScriptName"), player_mod_settings.MARCH_RELAY_SCRIPT)
        self.assertIsNone(alias.find("LuaMapScriptName"))
        self.assertIn("v2_thionville_d2_test_1918", declared_cf)
        relay_root = ET.fromstring(player_mod_settings._build_remaining_relay_xml(declared_cf, seats_bound_cf))
        relay_names = {(el.get("Name") or "").casefold() for el in relay_root}
        self.assertNotIn("v2_thionville_d2_test_1918", relay_names)
        self.assertIn("campaign_strategic_allies_00", relay_names)
        self.assertIn("campaign_strategic_central_powers_00", relay_names)

    def test_merge_labels_coexists_field_headings_and_campaign_settings(self):
        """package.merge_labels preserves literal + translated field headings alongside Mod Settings keys."""
        base_headings = {
            "TEXT_V2_FIELD_ATTACK_1_2": "Attacking Kemmelberg",
            "TEXT_V2_FIELD_DEFEND_1_2": "Defending Kemmelberg",
            "TEXT_V2_FIELD_ATTACK_16_1": "Attacking Château-Thierry",
            "TEXT_V2_FIELD_DEFEND_16_1": "Defending Château-Thierry",
        }
        files = {package.CSV: package.english_table(base_headings)}
        merged = {
            package.CSV: package.merge_labels(
                files,
                Path(player_mod_settings.TEXT_SRC).read_bytes(),
                kind="ModSettings",
            )
        }
        rows_by_id = {row[0]: row[3:] for row in package.rows(merged)[1:]}
        for key, label in base_headings.items():
            self.assertEqual(rows_by_id[key], [label] * len(package.LANGUAGES))
        self.assertEqual(rows_by_id["TEXT_V2_MODS_TAB"], ["MODS"] * len(package.LANGUAGES))
        self.assertEqual(
            rows_by_id["TEXT_V2_MODS_TOOLTIP"],
            ["Configure mod settings."] * len(package.LANGUAGES),
        )
        with self.assertRaisesRegex(ValueError, "duplicate ModSettings text key"):
            package.merge_labels(merged, b"text_v2_field_attack_16_1\tCollision\n", kind="ModSettings")
        with self.assertRaisesRegex(ValueError, "duplicate presentation text key"):
            package.merge_labels(merged, b"text_v2_mods_tab\tCollision\n", kind="presentation")
