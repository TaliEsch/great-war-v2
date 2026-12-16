"""Synthetic controls only: no fixture reads or real screenshots."""

import json
import sys
import unittest
from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

import numpy as np
from PIL import Image

from tools.twwf import panel


class PanelTest(unittest.TestCase):
    def setUp(self):
        scratch = TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name).resolve()
        self.run = self.root / "P123"
        self.run.mkdir(mode=0o700)
        self.frame = self.run / "X1.png"
        self.frame.touch(mode=0o600)
        self.enterContext(patch.object(panel, "EVIDENCE", self.root))

    def row(self, phase, *items, manual=False):
        return panel.record("P123", phase, "X1", items, manual)

    def test_exact_digits(self):
        glyphs = {v: np.array([[1], [n & 1], [n >> 1]], bool) for n, v in enumerate("01,")}
        alphabet = {panel.fingerprint(mask): key for key, mask in glyphs.items()}

        def read(text):
            mask = np.hstack([np.pad(glyphs[c], ((0, 0), (0, 1))) for c in text])
            return panel.digits(mask, alphabet, "[1-9],[0-9]{3}")

        self.assertEqual(read("1,010"), 1010)
        for text in ("0,010", "1010", "1,10", "1,0101"):
            self.assertIsNone(read(text))
        glyphs["1"][2] = True  # one changed pixel, not nearest digit
        self.assertIsNone(read("1,010"))

    def test_map(self):
        Image.new("RGB", (1280, 720)).save(self.frame)
        self.assertFalse(self.row("map")["template"])
        with patch.object(panel, "templates", return_value={"gold": 1123, "campaign_supply": None}):
            row = self.row("map", "owner32=central", "campaign_supply=0")
            self.assertEqual(row["gold"], 1123)
            self.assertEqual(row["campaign_supply"], 0)
            self.assertEqual(row["template"], ["gold"])
            self.assertEqual(row["typed"], ["owner32", "campaign_supply"])
            self.assertIsNone(row["owner19"])
            self.assertIsNone(row["local_a"])
            with self.assertRaisesRegex(ValueError, "conflict"):
                self.row("map", "gold=0")
            self.assertEqual(self.row("map", "gold=0", manual=True)["gold"], 0)

    def test_pending(self):
        for size, alpha in [((1280, 720), 0), ((640, 360), 255)]:
            Image.new("RGBA", size, (0, 0, 0, alpha)).save(self.frame)
            with patch.object(panel, "templates", side_effect=AssertionError):
                row = self.row("pending", "origin=19", "target=20", "available=83")
            self.assertEqual(row["target"], 20)
            self.assertIsNone(row["owner32"])
            self.assertIsNone(row["campaign_supply"])

    def test_pending_requires_heading_and_independent_quote(self):
        rgb = np.full((720, 1280, 3), 127, dtype=np.uint8)
        with patch.object(panel, "fingerprint", return_value="5e80d693083a23a9"):
            self.assertEqual(panel.templates(rgb, "pending"), {})
        with patch.object(panel, "fingerprint", side_effect=["eb26048a1ce4fe49", "unknown"]):
            self.assertEqual(panel.templates(rgb, "pending"), {"origin": 19, "target": 32})

    def test_tactical_lines(self):
        row = self.row(
            "deployment", "DF B  R32 N0  Age?", "instance=Test_FIELD_00", "V2_TEST T18 Y1916 M5 local A/B 101/?"
        )
        self.assertEqual(
            [row[key] for key in panel.FIELDS["deployment"]],
            ["B", 32, 0, None, "Test_FIELD_00", 18, 1916, 5, 101, None],
        )
        self.assertIsNone(row["date"])
        self.assertIsNone(row["campaign_supply"])
        self.assertEqual(self.row("deployment", "month_raw=0")["month_raw"], 0)

    def test_refuse_unfiltered_duplicate_and_wrong_phase(self):
        for item in (
            "instance=/path",
            "gold=1",
            "origin=19",
            "turn=-1",
            "leaf=C",
            "note=text",
            "V2_TEST T18 Y1916 M5 local A/B 101/? extra",
            "count=1",
        ):
            with self.subTest(item=item), self.assertRaises(ValueError):
                self.row("deployment", "DF A R32 N0 Age17", item)

    def test_paths(self):
        for run, stem in (("../P123", "X1"), ("P123", "../X1"), ("P123", "X1.png")):
            with self.assertRaises(ValueError):
                panel.record(run, "map", stem, [], True)
        self.frame.chmod(0o644)
        with self.assertRaises(ValueError):
            self.row("map", manual=True)
        self.frame.unlink()
        self.frame.symlink_to(self.root / "other")
        with self.assertRaises(ValueError):
            self.row("map", manual=True)

    def test_cli(self):
        args = ["panel", "--manual", "map", "X1", "will_allied=0"]
        for filename in ("state.jsonl", "other.jsonl"):
            path = self.run / filename
            path.touch(mode=0o600)
            with path.open("a") as f, redirect_stdout(f), redirect_stderr(StringIO()):
                with patch.object(sys, "argv", args), self.assertRaises(SystemExit):
                    panel.main()
                with patch.object(sys, "argv", [*args, "--TEST", "P123"]):
                    if filename == "state.jsonl":
                        panel.main()
                    else:
                        with self.assertRaises(SystemExit):
                            panel.main()
            if filename == "state.jsonl":
                (line,) = path.read_text().splitlines()
                self.assertEqual(json.loads(line)["will_allied"], 0)
                self.assertNotIn(str(self.root), line)
            else:
                self.assertEqual(path.read_text(), "")
