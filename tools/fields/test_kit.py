import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.twwf import package
from tools.twwf.package import digest

from . import kit
from .stage import BOURLON, WAIST, Handoff


class TestKit(unittest.TestCase):
    def test_guide(self):
        for stem in (WAIST, BOURLON):
            for mode in (False, True):
                text = kit.guide(Path(kit.GUIDE).read_text(), stem, mode)
                for value in (*kit.briefing(stem, sparse=mode), "3:3", "No install", "18 files", "41%"):
                    self.assertIn(value, text)
                self.assertEqual("southern reserve" in text, stem == WAIST)
                self.assertEqual("village turn" in text, stem == BOURLON)
                self.assertEqual("No forest cover" in text, mode)
                self.assertEqual("each marked stand" in text, not mode)
                self.assertEqual("two dark centres" in text, stem == WAIST and not mode)
                self.assertNotIn("{", text)

    def test_reject_drift(self):
        record = Handoff(WAIST, "", True, (0, ""), {})
        checks = b"test"
        for mode, pin, stem in ((True, digest(checks), BOURLON), (False, digest(checks), WAIST), (True, "", WAIST)):
            with patch.dict(kit.APPROVED, probe=(stem, mode, pin)), self.assertRaisesRegex(ValueError, "drift"):
                kit.authorize("probe", record, checks)
        with self.assertRaisesRegex(ValueError, "no reviewed"):
            kit.authorize("probe", record, checks)

    def test_fixture_kit(self):
        # Plain numbered text files only; no field, selector or registration.
        files = {f"{i:02d}.txt": b"fixture" for i in range(18)}
        checks = "".join(f"{digest(v)}  V2/{k}\n" for k, v in files.items()).encode("ascii")
        record = Handoff(WAIST, "", True, (0, ""), {})

        def validate(folder):
            self.assertEqual({f.name: f.read_bytes() for f in folder.iterdir()}, files)

        with (
            patch.dict(kit.APPROVED, probe=(WAIST, True, digest(checks))),
            patch.object(kit, "git", return_value=Path(kit.GUIDE).read_bytes()),
            tempfile.TemporaryDirectory() as workspace,
            patch.object(package, "ROOT", Path(workspace).resolve()),
            patch.object(package, "WORK", package.ROOT),
            tempfile.TemporaryDirectory(dir=package.WORK) as tmp,
        ):
            root = Path(tmp)
            with self.assertRaisesRegex(ValueError, "exact field"):
                kit.seal("probe", record, {**files, "03.txt": b"other"}, checks, root, "0" * 40, validate)
            name = kit.seal("probe", record, files, checks, root, "0" * 40, validate)
            self.assertTrue((root / name).is_file())
            self.assertIn("Setup only: Belleau", (root / "INSTALL.md").read_text())
            self.assertEqual(len((root / "SHA256SUMS").read_text().splitlines()), 20)
