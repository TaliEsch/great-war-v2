"""A message informs the player; it cannot authorize play or refresh phase.log."""

import io
import os
import tempfile
import unittest
from contextlib import redirect_stderr
from pathlib import Path

from tools.runner import run_notes as notes
from tools.twwf.tests import registered


class Notes(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        for seat in ("tester2", "play-evidence"):
            (self.root / seat).mkdir(mode=0o700)
            run = self.root / seat / "P288b"
            run.mkdir(mode=0o700)
            (run / "phase.log").write_text("genuine deployment\n")
        self.run = run
        self.path = run / "NOTES.txt"

    def read(self, seat="play-evidence", run="P288b"):
        output = io.StringIO()
        with redirect_stderr(output):
            notes.notify(self.root, seat, run)
        return output.getvalue()

    def test_whole_lines_once_only_per_copy(self):
        self.assertFalse(self.read())
        self.path.touch(mode=0o600)
        self.path.write_bytes(b"quit by menu\nsecond")
        self.assertEqual(self.read(), "NOTE P288b: quit by menu\n")
        self.assertFalse(self.read())
        self.assertFalse(self.read("tester2"))
        with self.path.open("a") as f:
            f.write(" view\nthird\n")
        self.assertEqual(self.read(), "NOTE P288b: second view\nNOTE P288b: third\n")
        self.assertFalse(self.read())
        self.assertEqual((self.run / "phase.log").read_text(), "genuine deployment\n")

    def test_private_plain_text_only(self):
        self.path.touch(mode=0o600)
        self.path.write_bytes(b"\x1b[2J\n")
        self.assertFalse(self.read())
        self.path.write_bytes(b"private\n")
        self.path.chmod(0o640)
        self.assertNotIn("private", self.read())
        self.path.chmod(0o600)
        target = self.path.rename(self.root / "other")
        self.path.symlink_to(target)
        self.assertNotIn("private", self.read())
        self.path.unlink()
        os.link(target, self.path)
        self.assertNotIn("private", self.read())
        self.path.unlink()
        os.mkfifo(self.path)
        self.assertNotIn("private", self.read())
        self.assertFalse(self.read(run="../P288b"))
        self.assertFalse(list(self.run.glob(".note-*")))


load_tests = registered(Notes)
