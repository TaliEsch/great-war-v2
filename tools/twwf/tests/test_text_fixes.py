"""Offline tests for localized stock technology and objective text fixes merged into V2.csv."""

import unittest
from pathlib import Path

from tools.twwf import package, player_front

# Tech node / event ID paired with each patched stock TextID so unit-coverage and text fixes stay aligned.
AUDITED_TEXT_FIXES = {
    "TECH_NODE_Intelligence_Warfare_1": "TEXT_TECH_TREE_NODE_INTELLIGENCE_WARFARE_1_DESC",
    "TECH_NODE_Intelligence_Warfare_2": "TEXT_TECH_TREE_NODE_INTELLIGENCE_WARFARE_2_DESC",
    "TECH_NODE_Intelligence_Warfare_3": "TEXT_TECH_TREE_NODE_INTELLIGENCE_WARFARE_3_DESC",
    "TECH_NODE_Intelligence_Warfare_4": "TEXT_TECH_TREE_NODE_INTELLIGENCE_WARFARE_4_DESC",
    "TECH_NODE_Rifleman_Kit_1": "TEXT_TECH_TREE_NODE_RIFLEMAN_KIT_1_DESC",
    "TECH_NODE_Rifleman_Kit_2": "TEXT_TECH_TREE_NODE_RIFLEMAN_KIT_2_DESC",
    "TECH_NODE_Rifleman_Kit_3": "TEXT_TECH_TREE_NODE_RIFLEMAN_KIT_3_DESC",
    "TECH_NODE_Transportable_Explosives_1": "TEXT_TECH_TREE_NODE_TRANSPORTABLE_EXPLOSIVES_1_DESC",
    "TECH_NODE_Flight_Technology_3": "TEXT_TECH_TREE_NODE_FLIGHT_TECHNOLOGY_3_DESC",
    "TECH_NODE_Self_Protection_1": "TEXT_TECH_TREE_NODE_SELF_PROTECTION_1_DESC",
    "TECH_NODE_Interrupter_Gear_1": "TEXT_TECH_TREE_NODE_INTERRUPTER_GEAR_1_DESC",
    "TECH_NODE_Observation_Training_1": "TEXT_TECH_TREE_NODE_OBSERVATION_TRAINING_1_DESC",
    "TECH_NODE_Mobile_Artillery_1": "TEXT_TECH_TREE_NODE_MOBILE_ARTILLERY_1_DESC",
    "TECH_NODE_Automatic_Weapons_2": "TEXT_TECH_TREE_NODE_AUTOMATIC_WEAPONS_2_DESC",
    "TECH_NODE_Indirect_Fire_Weaponry_2": "TEXT_TECH_TREE_NODE_INDIRECT_FIRE_WEAPONRY_2_DESC",
    "FAR_HSTY_1916_BTTL_VERDUN00:Bonus_01": "TEXT_NAME_1916_BTTL_VERDUN_00_B01_OBJ_01",
}

STALE_INTEL_PRICES = (
    "300",
    "450",
    "600",
    "1,000",
    "1.000",
    "1000",
    "COST:",
    "KOSTEN:",
    "COSTE:",
    "COÛT",
    "COSTO:",
    "KOSZT:",
    "СТОИМОСТЬ:",
    "MALİYET:",
    "消耗\uff1a",
)
NON_ENGLISH_SHIPPED = tuple(lang for lang in package.SHIPPED_LANGUAGES if lang not in ("ENGLISH", "UNITED_KINGDOM"))


class TextFixesTest(unittest.TestCase):
    """Verify localized V2_TextFixes.csv preserves all 10 shipped languages and merges cleanly."""

    def test_csv_keys_and_all_shipped_languages_are_distinct_from_english(self):
        raw = Path(player_front.TEXT_FIXES).read_bytes()
        entries = package.localized_labels(raw)
        self.assertEqual(set(entries), set(AUDITED_TEXT_FIXES.values()))
        for key, langs in entries.items():
            self.assertEqual(tuple(langs), package.SHIPPED_LANGUAGES)
            en = langs["ENGLISH"]
            for lang in NON_ENGLISH_SHIPPED:
                self.assertNotEqual(langs[lang], en, f"{key} ({lang}) must keep native translation, not English")

    def test_intelligence_warfare_drops_fixed_prices_in_every_language(self):
        entries = package.localized_labels(Path(player_front.TEXT_FIXES).read_bytes())
        for tier in (1, 2, 3, 4):
            key = f"TEXT_TECH_TREE_NODE_INTELLIGENCE_WARFARE_{tier}_DESC"
            for lang, text in entries[key].items():
                self.assertIn("|%%COLOR=00|", text, f"{key} ({lang}) lost highlight tag")
                for stale in STALE_INTEL_PRICES:
                    self.assertNotIn(stale, text, f"{key} ({lang}) kept stale price token {stale!r}")

    def test_verdun_bonus_keeps_colour_tag_and_counter_placeholder(self):
        entries = package.localized_labels(Path(player_front.TEXT_FIXES).read_bytes())
        verdun = entries["TEXT_NAME_1916_BTTL_VERDUN_00_B01_OBJ_01"]
        for lang, text in verdun.items():
            self.assertIn("|%%COLOR=04|", text, f"Verdun ({lang}) lost colour tag")
            self.assertIn("##0", text, f"Verdun ({lang}) lost counter placeholder")

    def test_merge_localized_labels_maps_every_column_without_collisions(self):
        csv_bytes = Path(player_front.TEXT_FIXES).read_bytes()
        files = {package.CSV: Path("mod/Data/Text/V2.csv").read_bytes()}
        for companion in ("V2_Intel.tsv", "V2_Bread.tsv", "V2_ModSettings.tsv", "V2_Presentation.tsv"):
            files[package.CSV] = package.merge_labels(
                files,
                (Path("mod/Data/Text") / companion).read_bytes(),
                kind=companion,
            )
        files[package.CSV] = package.merge_localized_labels(files, csv_bytes, kind="text fixes")
        rows = package.rows(files)
        by_id = {row[0]: row for row in rows[1:]}
        expected = package.localized_labels(csv_bytes)
        col_index = {lang: 3 + idx for idx, lang in enumerate(package.LANGUAGES)}
        for key, langs in expected.items():
            self.assertIn(key, by_id)
            row = by_id[key]
            for lang in package.LANGUAGES:
                want = langs.get(lang, langs["ENGLISH"])
                self.assertEqual(row[col_index[lang]], want, f"{key} mismatch for {lang}")
        self.assertIn("TEXT_V2_INTEL_I_DESC", by_id)
        self.assertIn("TEXT_V2_INTEL_II_DESC", by_id)
        with self.assertRaises(ValueError):
            package.merge_localized_labels(files, csv_bytes, kind="text fixes")


if __name__ == "__main__":
    unittest.main()
