"""Exercise the supervised route using only generated images and mocked helpers."""

import fcntl
import hashlib
import runpy
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, call, patch

from PIL import Image

from tools.twwf.tests import registered

SCRIPT = Path(__file__).resolve().parents[2] / "runner/game-replay"


class Replay(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.host = Path(scratch.name).resolve()
        self.evidence = self.host / "play-evidence"
        self.run_dir = self.evidence / "P99b"
        self.run_dir.mkdir(parents=True)
        self.replay = runpy.run_path(str(SCRIPT))["replay"]
        self.env = self.replay.__globals__
        self.image = Image.new("RGB", self.env["SIZE"], "gray")
        self.commands = Mock(side_effect=self.fake)
        self.env.update(HOST=self.host, EVIDENCE=self.evidence, call=self.commands, time=Mock(), log=Mock())
        self.lock = self.enterContext((self.host / "game.lock").open("wb"))
        fcntl.flock(self.lock, fcntl.LOCK_EX)
        for name in (".game-run-active", ".game-session-snapshot.ok"):
            (self.host / name).touch()
        for ref in self.env["DIGESTS"]:
            path = self.evidence / (ref + ".png")
            path.parent.mkdir(exist_ok=True)
            self.image.save(path)
            self.env["DIGESTS"][ref] = hashlib.sha256(path.read_bytes()).hexdigest()

    def fake(self, tool, *args):
        if tool == "game-shot":
            with args[0].open("xb") as stream:
                self.image.save(stream, format="PNG")

    def inputs(self):
        return [entry for entry in self.commands.call_args_list if entry.args[0] in ("game-key", "game-click")]

    def test_checkpoint(self):
        self.assertEqual(self.replay("P99b", "front"), 0)
        self.assertEqual(
            self.inputs(),
            [
                call("game-click", "1098", "369"),
                call("game-click", "964", "429"),
                call("game-click", "1098", "369", "right"),
            ],
        )
        self.assertTrue((self.run_dir / "auto-front-end.png").is_file())
        with self.assertRaises(FileExistsError):
            self.replay("P99b", "front")
        self.assertEqual(len(self.inputs()), 3)

    def test_stop_on_wrong_selection_or_missing_target(self):
        for route, box in [
            ("front", (320, 626, 480, 710)),
            ("manager", (65, 30, 130, 50)),
            ("notice", (266, 108, 1014, 530)),
        ]:
            self.image.paste("white", box)
            self.assertEqual(self.replay("P99b", route), 1)
            self.image.paste("gray", box)
        self.assertFalse(self.inputs())

    def test_mid_route(self):
        def change(tool, *args):
            self.fake(tool, *args)
            if tool == "game-click":
                self.image.paste("white", (0, 0, *self.image.size))

        self.commands.side_effect = change
        self.assertEqual(self.replay("P99b", "campaign"), 1)
        self.assertEqual(self.inputs(), [call("game-click", "280", "589")])

    def test_lost_focus_before_input(self):
        def lost(tool, *args):
            if tool == "game-front-check" and (self.run_dir / "auto-notice-1.png").exists():
                raise subprocess.CalledProcessError(1, tool)
            self.fake(tool, *args)

        self.commands.side_effect = lost
        with self.assertRaises(subprocess.CalledProcessError):
            self.replay("P99b", "notice")
        self.assertFalse(self.inputs())

    def test_require_guard_and_fixed_references(self):
        for run, route in [("../P99b", "notice"), ("P99b", "arbitrary")]:
            with self.assertRaises(ValueError):
                self.replay(run, route)
        (self.evidence / "P17/R01h.png").write_bytes(b"other")
        with self.assertRaises(ValueError):
            self.replay("P99b", "notice")
        with patch.dict(self.env, HOST=self.host / "missing"), self.assertRaises(ValueError):
            self.replay("P99b", "front")
        self.lock.close()
        with self.assertRaises(ValueError):
            self.replay("P99b", "front")
        self.commands.assert_not_called()


load_tests = registered(Replay)
