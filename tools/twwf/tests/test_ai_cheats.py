"""Offline unit tests for AI Cheat Settings XML expansion, invariants, and Lua suite."""

import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from xml.etree import ElementTree as ET

from tools.twwf import ai_cheats, game_data
from tools.twwf import package as pkg
from tools.twwf.tests import test_mod_settings

ROOT = Path(__file__).resolve().parents[3]
MOD = ROOT / "mod"
LUA = MOD / pkg.LUA


class AICheatsTests(unittest.TestCase):
    """Verify AI Cheat delta XML expansion, AI-lane invariants, and Lua 5.1 suite."""

    HEALTH_CASES = (
        ("P50", "0.50"),
        ("P25", "0.25"),
        ("P20", "0.20"),
        ("M17", "-0.1667"),
        ("M20", "-0.20"),
        ("M33", "-0.3333"),
    )
    DAMAGE_CASES = (
        ("P50", "0.50", "Increase"),
        ("P25", "0.25", "Increase"),
        ("M17", "0.1667", "Reduce"),
        ("M33", "0.3333", "Reduce"),
    )

    def test_lua_suite(self):
        """Run the full offline Lua 5.1 AI Cheat Settings suite."""
        res = subprocess.run(
            [str(test_mod_settings.lua51()), "tools/lua/test_ai_cheats.lua"],
            cwd=ROOT,
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("test_ai_cheats: OK", res.stdout)

    def test_expand_xml_generators_match_lua_data(self):
        """ai_cheats.expand_xml produces all 10 delta generators named in ai_cheatsData.lua."""
        raw = (MOD / "Data/XML/V2_AICheats.xml").read_bytes()
        expanded = ai_cheats.expand_xml(raw)
        root = ET.fromstring(expanded)
        self.assertEqual(root.tag, "ObjectTypeList")
        gen_names = {node.get("Name") for node in root if node.tag == "EffectGeneratorTypeClass"}
        expected_health = {
            "V2_AI_Cheat_Health_P50",
            "V2_AI_Cheat_Health_P25",
            "V2_AI_Cheat_Health_P20",
            "V2_AI_Cheat_Health_M17",
            "V2_AI_Cheat_Health_M20",
            "V2_AI_Cheat_Health_M33",
        }
        expected_damage = {
            "V2_AI_Cheat_Damage_P50",
            "V2_AI_Cheat_Damage_P25",
            "V2_AI_Cheat_Damage_M17",
            "V2_AI_Cheat_Damage_M33",
        }
        self.assertEqual(gen_names, expected_health | expected_damage)

        data_lua = (LUA / "V2/Mechanics/ai_cheatsData.lua").read_text(encoding="utf-8")
        referenced = set(re.findall(r"V2_AI_Cheat_(?:Health|Damage)_[PM]\d+", data_lua))
        self.assertEqual(referenced, gen_names)

        # Verify Reduction variants use ModificationType=Reduce and positive AmountFormula.
        by_name = {node.get("Name"): node for node in root}
        for tag, want_amt, want_mod in self.DAMAGE_CASES:
            eff = by_name[f"V2_AI_Cheat_Damage_{tag}_Effect"]
            dm = eff.find("ComponentTypes/Entry/DamageModification")
            self.assertIsNotNone(dm)
            self.assertEqual(dm.findtext("AmountFormula"), want_amt)
            self.assertEqual(dm.findtext("ModificationType"), want_mod)
            self.assertEqual(dm.findtext("ActivationType"), "Attack")

        # Expanded XML passes game_data.check_xml cleanly.
        with tempfile.TemporaryDirectory() as tmp:
            stage = Path(tmp) / "mod"
            xml_dir = stage / "Data/XML"
            xml_dir.mkdir(parents=True)
            (xml_dir / "V2_AICheats.xml").write_bytes(expanded)
            refs = game_data.check_xml(stage, None)
            self.assertGreaterEqual(refs, 40)

        # Reject double expansion and mutated template names.
        with self.assertRaises(ValueError):
            ai_cheats.expand_xml(expanded)
        with self.assertRaises(ValueError):
            ai_cheats.expand_xml(raw.replace(b"V2_AI_Cheat_Health_P50", b"WRONG_NAME", 1))

    def test_expand_xml_tactical_reevaluation_and_awareness(self):
        """Expanded generators carry stock PlayerAll re-evaluation, undo, awareness, and no re-stack."""
        raw = (MOD / "Data/XML/V2_AICheats.xml").read_bytes()
        expanded = ai_cheats.expand_xml(raw)
        root = ET.fromstring(expanded)
        by_name = {node.get("Name"): node for node in root}

        for family, tag, want_filter in (
            *(("Health", t, "Common_Target_Filter_Own_Non_Structure") for t, _ in self.HEALTH_CASES),
            *(("Damage", t, "Common_Target_Filter_Own") for t, _, _ in self.DAMAGE_CASES),
        ):
            gen_name = f"V2_AI_Cheat_{family}_{tag}"
            eff_name = f"{gen_name}_Effect"
            gen = by_name[gen_name]
            eff = by_name[eff_name]
            self.assertEqual(gen.findtext("ActivationTrackingUndoDirective"), "OnDeactivateAdditive")
            self.assertEqual(gen.findtext("StartsActive"), "True")
            entries = gen.findall("GeneratorEntryTypes/Entry")
            self.assertEqual(len(entries), 1)
            entry = entries[0]
            self.assertEqual(entry.findtext("EffectName"), eff_name)
            self.assertEqual(entry.findtext("DurationFormula"), "-1")
            self.assertEqual(entry.findtext("TargetGatheringMask"), "PlayerAll")
            self.assertEqual(entry.findtext("TargetFilter"), want_filter)
            self.assertEqual(entry.findtext("TargetReevaluationFrequency"), "2")
            self.assertEqual(entry.findtext("ReevaluationAlwaysChecksActivationConditions"), "True")
            self.assertIsNone(entry.find("ReevaluationResetsCurrentTargets"))
            self.assertEqual(eff.findtext("Class"), "AlwaysEffectClass")
            self.assertEqual(eff.findtext("ShouldClientBeAware"), "True")

        for tag, want_formula in self.HEALTH_CASES:
            comp = by_name[f"V2_AI_Cheat_Health_{tag}_Effect"].find("ComponentTypes/Entry")
            self.assertIsNotNone(comp)
            self.assertEqual(comp.findtext("Attribute"), "MaxHealth")
            self.assertEqual(comp.findtext("ModifierCategory"), "Multiplicative")
            self.assertEqual(comp.findtext("ModifierEffectFormula"), want_formula)

        for tag, want_amt, want_mod in self.DAMAGE_CASES:
            dm = by_name[f"V2_AI_Cheat_Damage_{tag}_Effect"].find("ComponentTypes/Entry/DamageModification")
            self.assertIsNotNone(dm)
            self.assertEqual(dm.findtext("AmountFormula"), want_amt)
            self.assertEqual(dm.findtext("AmountIsMultiplier"), "True")
            self.assertEqual(dm.findtext("ModificationType"), want_mod)
            self.assertEqual(dm.findtext("ActivationType"), "Attack")
            self.assertEqual(dm.findtext("PrecedenceLevel"), "2")

        self.assertNotIn(b"GameConstants", expanded)
        self.assertNotIn(b"ProgressiveCampaignDifficultyInfo", expanded)

    def test_zero_game_constants_override(self):
        """AI Cheats ships zero GameConstants / ProgressiveCampaignDifficultyInfo overrides."""
        xml_dir = MOD / "Data/XML"
        self.assertFalse((xml_dir / "V2_AICheats_GameConstants.xml").exists())
        raw = (xml_dir / "V2_AICheats.xml").read_text(encoding="utf-8")
        body = re.sub(r"<!--.*?-->", "", raw, flags=re.S)
        self.assertNotIn("GameConstants", body)
        self.assertNotIn("ProgressiveCampaignDifficultyInfo", body)
        self.assertNotIn("HumanMaxHealthMultiplier", body)
        self.assertNotIn("HumanVsAIDamageMultiplier", body)

    def test_zero_difficulty_reads_in_ai_lane(self):
        """Gemini AI-lane invariant: ZERO GetDifficulty references in AI/ or enemy_commander*.lua."""
        targets = sorted((LUA / "AI").rglob("*.lua")) + sorted((LUA / "V2/Mechanics").glob("enemy_commander*.lua"))
        self.assertTrue(targets)
        for path in targets:
            text = path.read_text(encoding="utf-8")
            self.assertNotIn("GetDifficulty", text, f"Forbidden GetDifficulty in {path}")

    def test_stock_damage_types_if_sdk_present(self):
        """When local ModTools SDK is present, verify all 16 AffectedDamageTypes exist in DamageType.xml."""
        dmg_xml = ROOT / "work/game/ModTools/src/xml/Enum/DamageType.xml"
        if not dmg_xml.is_file():
            common = subprocess.check_output(
                ["git", "rev-parse", "--path-format=absolute", "--git-common-dir"],
                cwd=ROOT,
                text=True,
            ).strip()
            dmg_xml = Path(common).parent / "work/game/ModTools/src/xml/Enum/DamageType.xml"
        if not dmg_xml.is_file():
            self.skipTest("local ModTools SDK not mounted")
        stock_types = {child.tag for child in ET.parse(dmg_xml).getroot()}
        root = ET.parse(MOD / "Data/XML/V2_AICheats.xml").getroot()
        entries = [e.text.strip() for e in root.findall(".//AffectedDamageTypes/Entry") if e.text]
        self.assertEqual(len(entries), 16)
        self.assertEqual(len(set(entries)), 16)
        for name in entries:
            self.assertIn(name, stock_types, f"Unknown stock damage type: {name}")

    def _assert_kit_tamper_refusals(self, files, kv_bytes):
        """Verify tamper, missing files, forbidden witness globals, and GameConstants are rejected."""
        tampered = dict(files)
        tampered[ai_cheats.KV_ADAPTER_PATH] = kv_bytes + b"\n"
        with self.assertRaisesRegex(ValueError, "pin mismatch"):
            ai_cheats.check_kit(tampered)

        absent = {k: v for k, v in files.items() if k != ai_cheats.KV_ADAPTER_PATH}
        with self.assertRaisesRegex(ValueError, "missing pinned"):
            ai_cheats.check_kit(absent)

        bad_witness_kv_get = dict(files)
        bad_witness_kv_get[ai_cheats.WITNESS_DEST] = files[ai_cheats.WITNESS_DEST] + b"\n-- V2Engine.KV_Get\n"
        with self.assertRaisesRegex(ValueError, "kv_get"):
            ai_cheats.check_kit(bad_witness_kv_get)

        bad_witness_other = dict(files)
        bad_witness_other[ai_cheats.WITNESS_DEST] = files[ai_cheats.WITNESS_DEST] + b"\n-- V2Engine.Ping\n"
        with self.assertRaisesRegex(ValueError, "only call V2Engine.Log"):
            ai_cheats.check_kit(bad_witness_other)

        bad_witness_kv = dict(files)
        bad_witness_kv[ai_cheats.WITNESS_DEST] = files[ai_cheats.WITNESS_DEST] + b"\n-- set_kv_bridge\n"
        with self.assertRaisesRegex(ValueError, "wire KV"):
            ai_cheats.check_kit(bad_witness_kv)

        bad_relay = dict(files)
        relay_key = pkg.LUA + "ModSettings/MapRelay.lua"
        bad_relay[relay_key] = files[relay_key] + b"\n-- V2Engine\n"
        with self.assertRaises(ValueError):
            ai_cheats.check_kit(bad_relay)

        no_relay_xml = {k: v for k, v in files.items() if k != ai_cheats.RELAY_XML_PATH}
        with self.assertRaisesRegex(ValueError, "V2_AICheatsRelay.xml"):
            ai_cheats.check_kit(no_relay_xml)

        bad_gc = dict(files)
        bad_gc["Data/XML/GameConstants.xml"] = b"<GameConstants/>"
        with self.assertRaisesRegex(ValueError, "GameConstants"):
            ai_cheats.check_kit(bad_gc)

    def test_kv_adapter_pin_and_kit_tamper_refusals(self):
        """Pinned AICheatsKV adapter matches disk; tamper, absence, witness V2Engine, and GameConstants fail."""
        kv_bytes = (ROOT / ai_cheats.KV_ADAPTER_SRC).read_bytes()
        self.assertEqual(pkg.digest(kv_bytes), ai_cheats.KV_ADAPTER_PIN)

        pers_fixture = (
            b"<AI_Personalities>"
            b"<AIPersonalityTypeClass name='Balanced'>"
            b"<LuaFilename>lua\\AI\\V2_TESTTactical.lua</LuaFilename></AIPersonalityTypeClass>"
            b"<AIPersonalityTypeClass name='BalancedStrategic'>"
            b"<LuaFilename>lua\\AI\\V2_TESTStrategic.lua</LuaFilename></AIPersonalityTypeClass>"
            b"</AI_Personalities>"
        )

        def fake_snapshot(_rev, paths):
            return {p: (ROOT / p).read_bytes() for p in paths}

        with (
            patch.object(pkg, "snapshot", side_effect=fake_snapshot),
            patch.object(pkg, "_personalities", return_value=pers_fixture),
        ):
            files = ai_cheats.payload("0" * 40)

        ai_cheats.check_kit(files)
        self.assertIn(ai_cheats.KV_ADAPTER_PATH, files)
        self.assertIn(ai_cheats.WITNESS_DEST, files)
        self.assertIn(ai_cheats.XML_PATH, files)
        self.assertIn(ai_cheats.RELAY_XML_PATH, files)
        self.assertFalse(any("gameconstants" in k.lower() for k in files))
        spec_text = (LUA / "ModSettings/Specs/V2_AICheatsSpec.lua").read_text(encoding="utf-8")
        self.assertNotIn("&", spec_text)
        self.assertIn("+50% (Campaign and Battle)", spec_text)

        self._assert_kit_tamper_refusals(files, kv_bytes)

        # Replay game_data.check_xml and test_ai_cheats.lua directly against the staged archive tree.
        with tempfile.TemporaryDirectory() as tmp:
            stage = Path(tmp) / "extracted"
            pkg.stage(stage, files)
            refs = game_data.check_xml(stage, None)
            self.assertGreaterEqual(refs, 42)
            extracted_lua = str(stage / pkg.LUA) + "/"
            res = subprocess.run(
                [str(test_mod_settings.lua51()), "tools/lua/test_ai_cheats.lua", extracted_lua],
                cwd=ROOT,
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
            self.assertIn("test_ai_cheats: OK", res.stdout)
