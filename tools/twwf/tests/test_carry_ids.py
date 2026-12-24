"""Spent Step 4 selectors cannot enter the ordinary runner or extension."""

import os
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.twwf.tests import registered, test_game_session, test_runner_engine


class Closed(unittest.TestCase):
    archive = "V2-TEST-recovery-0123456789ab.zip"

    def setUp(self):
        self.session = test_game_session.Session()
        self.addCleanup(self.session.doCleanups)
        self.session.setUp()
        s = self.session
        self.root = s.root
        self.caller = test_runner_engine.EXT["caller"]
        self.enterContext(patch.dict(self.caller.__globals__, __file__=self.root / "game-extension"))
        self.control = ["bash", self.root / "game-session", "--mod", s.zip]
        self.change_kit(self.archive)
        self.from_parent(["--load-check", "15"])

    def change_kit(self, name):
        self.session.zip = self.session.zip.rename(self.root / name)
        self.control[-1] = self.session.zip

    def from_parent(self, flags, operation="remove"):
        raw = b"\0".join(map(os.fsencode, [*self.control, *flags, ""]))
        with (
            patch.object(Path, "read_bytes", return_value=raw),
            patch.object(Path, "resolve", return_value=Path("/usr/bin/bash")),
        ):
            self.caller(self.session.home, self.session.run_dir, operation)

    def refused(self, run, *flags):
        s = self.session
        s.run_dir = s.run_dir.rename(s.run_dir.with_name(run))
        s.log = s.run_dir / "runner.log"
        result, events = s.invoke(flags)
        self.assertEqual(result.returncode, 2, (run, flags, result.stderr))
        self.assertEqual(events, [])
        self.assertEqual(s.events.read_bytes(), b"")
        with self.assertRaises(ValueError):
            self.from_parent(flags)


class CarryNames(Closed):
    def test_pins(self):
        pin = self.root / ".game-zip-sha256"
        (self.root / ".game-run-active").touch()
        for bad in ("", "0" * 64 + "\n"):
            pin.write_text(bad)
            self.refused("P109z", "--carryover-test", "30")
            with self.assertRaises(ValueError), patch.object(os, "readlink", return_value=str(self.session.log)):
                self.from_parent(["--load-check", "15"], "install")

    def test_runs(self):
        for name in (
            "P108",
            "P108z",
            "P109",
            "P109a",
            "P109z",
            "P107",
            "P110",
            "P1090",
            "P109ZZ",
            "P109aa",
            "p109",
            "P109a\n",
        ):
            self.refused(name, "--carryover-test", "30")
            for mode in ("capture", "load"):
                self.refused(name, "--carryover-" + mode, name[:4] + "-A-B", "30")

    def test_fixtures(self):
        for suffix in ("", "a", "A/B", "*", "A\n", "Z" * 33, "A" * 32):
            self.refused("P109z", "--carryover-capture", "P109-" + suffix, "30")
        self.refused("P109z", "--carryover-load", "P108-A", "30")
        self.refused("P108", "--carryover-capture", "P109-A", "30")

    def test_fixture_root(self):
        folder = self.root / "play-evidence/fixtures"
        folder.symlink_to("missing")
        for mode in ("capture", "load"):
            self.refused("P109", "--carryover-" + mode, "P109-B", "30")
        self.assertTrue(folder.is_symlink())

    def test_collisions(self):
        self.refused("P109z", "--carryover-capture", "P109-B", "30")
        for rel in (
            ".step4-P109z",
            "play-evidence/P109z/loader",
            "play-evidence/fixtures/P109-B",
            "play-evidence/P109z/log",
            "play-evidence/P109z/engine.sha256",
            "play-evidence/P109z/engine.partial",
        ):
            path = self.root / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            path.symlink_to("missing")
            self.refused("P109z", "--carryover-capture", "P109-B", "30")
            path.unlink()
            path.mkdir()
            self.refused("P109z", "--carryover-load", "P109-B", "30")
            path.rmdir()


class RecoveryWindow(Closed):
    def test_binding(self):
        for run in ("P121", "P109o", "P109w"):
            self.refused(run, "--test", "30")
            self.refused(run, "--carryover-test", "30")
        self.refused("P109o", "--carryover-capture", "P109-M3A", "75")
        for other in (
            self.archive + ".zip",
            self.archive.replace(".zip", "Azip"),
            self.archive.replace("recovery", "c3"),
            self.archive.replace("b.", "Z."),
        ):
            self.change_kit(other)
            self.refused("P109o", "--carryover-capture", "P109-M3A", "75")

    def test_deadline(self):
        for suffix in "opqrstuvw":
            capture = suffix in "opq"
            mode = "--carryover-capture" if capture else "--carryover-load"
            self.refused("P109" + suffix, mode, "P109-M3A", "75" if capture else "60")
        for run, mode, window in (("P109o", "--carryover-capture", "75"), ("P109r", "--carryover-load", "60")):
            for minutes in ("0", "30", "45", "075", "76", "900", "60" if window == "75" else "75"):
                self.refused(run, mode, "P109-M3A", minutes)
            for other in ("P108o", "P109n", "P109x", "P109", run + "\n", "P109r" if run == "P109o" else "P109o"):
                self.refused(other, mode, "P109-M3A", window)
            for wrong in ("--save-fixture", "--carryover-test", "--carryover-check"):
                self.refused(run, wrong, "P109-M3A", window)
            for name in ("P108-M3A", "P109-M3A/", "P109-A", ""):
                self.refused(run, mode, name, window)

    def test_migration_boundaries(self):
        extra = ["--carryover-load", "P109-M3A", "60"]
        for flags in (extra[:-1], [*extra, ""], [*extra, "extra"], ["--load-check", "15", *extra]):
            self.refused("P109r", *flags)
        self.control[2] = "--fake"
        with self.assertRaises(ValueError):
            self.from_parent(["--load-check", "15"])


load_tests = registered(CarryNames, RecoveryWindow)
