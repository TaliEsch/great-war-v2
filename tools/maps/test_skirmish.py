"""Fault injections against the private sample; no filesystem mutations."""

import os
import unittest
from pathlib import Path

from editor import parse_sob
from skirmish import MAGNET, STARTS, check, inspect

from tools.twwf.tests import registered

GAME = Path(os.environ.get("TWWF_SKIRMISH_SAMPLE", Path(__file__).resolve().parents[2] / "work/game"))
SAMPLE = GAME / "SampleMods/SkirmishTestMap/Data/Art/Maps/ServerObjects"
STEM = "PUB_20x25_MAP_01_00"


@unittest.skipUnless("TWWF_SKIRMISH_SAMPLE" in os.environ or SAMPLE.is_dir(), "private skirmish sample not installed")
class Intake(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.files = [SAMPLE / (STEM + suffix + ".sob") for suffix in ("_ALLIED_CTRL", "_SHARED")]
        cls.data = [p.read_bytes() for p in cls.files]
        cls.layers = [parse_sob(p, raw) for p, raw in zip(cls.files, cls.data, strict=False)]

    def changed(self, layer, old, new):
        layers = list(self.layers)
        raw = self.data[layer]
        blob = raw.replace(old.encode(), new.encode(), 1)
        self.assertNotEqual(raw, blob)
        layers[layer] = parse_sob(self.files[layer], blob)
        return inspect(STEM, *layers)

    def test_references(self):
        result = check(SAMPLE, STEM)
        self.assertEqual(result["review"], [])
        self.assertEqual(result["activation"], "unverified")
        self.assertEqual(len(result["anchors"]), 16)
        for k, item in result["anchors"].items():
            doc = self.layers[int(k.startswith("M"))][1]
            (obj,) = [o for o in doc["objects"] if o["id"] == item["anchor"]]
            self.assertEqual(obj["xyz"][:2], item["xy"])
            self.assertEqual(obj["parent"] is None, obj["name"] in STARTS)
            self.assertNotEqual(obj["type"], "SPAWNER")

    def test_tutorial_differences_require_review(self):
        stem = "MyNewMap_01_00"
        for phase in ("01", "02"):
            base = GAME / "TerrainEditorData/ModSampleFiles" / stem / ("Phase" + phase + "Mod_Data")
            result = check(base / "Art/Maps/ServerObjects", stem)
            self.assertIn(stem + "_ALLIED_CTRL.sob: stale TED name", result["review"])
            self.assertEqual(len(result["review"]), 5 if phase == "01" else 7)

    def test_same_counts_wrong_roles(self):
        for layer, old, new, issue in [
            (0, "CAPTURE_POINT_ALLIED_01_000", "CAPTURE_POINT_ALLIED_01_001", "Lua claim"),
            (0, "MARKER_PLAYER_START_000", "MARKER_PLAYER_START_001", "duplicate"),
            (0, "-11583.475586", "0", "wrong half"),
            (0, "45.010986", "90", "facing"),
            (0, "ENEMYPLAYER", "HUMANPLAYER", "allegiance"),
            (
                1,
                "ENVIRONMENTPLAYER</String>\r\n\t\t\t\t</MicroChunk>",
                "HUMANPLAYER</String>\r\n\t\t\t\t</MicroChunk>",
                "allegiance",
            ),
            (1, MAGNET, "REINFORCEMENT_DESTINATION_MAGNET_OBJECT", "wrong magnet"),
            (1, "Capturable_Region_Allied_Home", "Capturable_Region_Allied_home", "region"),
            (1, "12440.000000", "12430.000000", "frame"),
        ]:
            with self.subTest(old=old), self.assertRaisesRegex(ValueError, issue):
                self.changed(layer, old, new)

    def test_flag_is_not_a_magnet(self):
        flagged = self.changed(1, "-11959.946289", "-8000.000000")
        self.assertEqual(flagged["review"], ["M000: recheck reserve band"])
        offset = self.changed(1, "-11884.946289", "-8000.000000")
        self.assertEqual(offset["review"], [])
        self.assertNotEqual(offset["files"], flagged["files"])

    def test_parent_or_child_only(self):
        for field, before, after in [
            ("INITIALLY_ACTIVE_MICROCHUNK", "true", "false"),
            ("OBJECT_SPAWN_CHANCE_MICROCHUNK", "100", "99"),
            ("ACTIVATION_SPAWN_DELAY_MICROCHUNK", "0.000000", "1.000000"),
        ]:
            for layer in (0, 1):
                with self.subTest(layer=layer, field=field), self.assertRaisesRegex(ValueError, "changed"):
                    raw = self.data[layer].decode()
                    start = raw.index('"SPAWNER_' + field + '"')
                    key = raw[start : raw.index(">" + before + "<", start) + 1]
                    self.changed(layer, key + before, key + after)


load_tests = registered(Intake)
