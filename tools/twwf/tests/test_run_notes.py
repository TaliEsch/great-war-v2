"""A message informs the player; it cannot authorize play or refresh phase.log."""

import io
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr
from pathlib import Path

from tools.runner import run_notes as notes
from tools.runner import second_guard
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

    def test_delivery_preserves_output_and_status(self):
        src = Path(notes.__file__).parent
        for name in ("game-shot", "game-replay", "guard_files.py"):
            shutil.copyfile(src / name, self.root / name)
        (self.root / "game-front-check").write_text(
            "class Blocked(Exception): pass\ndef screen(host):raise Blocked()\n"
        )
        run2 = self.root / "tester2/P288b"
        stub = "D=$0; job=$3; reject(){ exit 75; }; permit(){ reject; };"
        py = [sys.executable, "-IB"]
        calls = [
            (self.run, [*py, "game-shot", self.run / "denied.png"], 1),
            (
                run2,
                ["/bin/bash", "-uc", stub + second_guard.ACTIONS, self.root, "shot", run2 / "denied.png", "P288b"],
                75,
            ),
            (self.run, [*py, "game-replay", "P288b", "manual-list"], 1),
            (run2, [*py, "game-replay", "P288b", "river-manager"], 1),
        ]
        target = self.root / "run_notes.py"
        for folder, command, status in calls:
            message = folder / "NOTES.txt"
            message.touch(mode=0o600)
            with message.open("a") as out:
                out.write("Check board now\n")
            for count, broken in ((1, False), (0, False), (0, True)):
                if broken:
                    target.write_text("raise SystemExit(71)\n")
                else:
                    shutil.copyfile(src / target.name, target)
                result = subprocess.run(command, capture_output=True, cwd=self.root, timeout=10, check=False)
                self.assertEqual(result.returncode, status, result.stderr)
                if "game-replay" in command:
                    self.assertEqual(
                        result.stdout.split(maxsplit=1)[1],
                        b"missing reference "
                        + (b"P254d/02_after_esc" if folder == run2 else b"P268a/08_menu_after_modmgr")
                        + b" no helpers or input; hand off "
                        + command[-1].encode()
                        + b"\n",
                    )
                else:
                    self.assertEqual(result.stdout, b"")
                self.assertEqual(result.stderr.count(b"NOTE P288b: "), count, result.stderr)
                if broken:
                    self.assertIn(b"notes unavailable", result.stderr)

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
