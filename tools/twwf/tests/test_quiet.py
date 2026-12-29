"""Offline lock ordering: all descriptors and records belong to a fresh private scheduler."""

import fcntl
import tempfile
import unittest
from pathlib import Path

from tools.runner import quiet as q
from tools.twwf.tests import registered


class LeaseTests(unittest.TestCase):
    def setUp(self):
        home = tempfile.TemporaryDirectory()
        self.addCleanup(home.cleanup)
        self.root = Path(home.name)
        for name in ("gate.lock", "cpu.lock"):
            (self.root / name).touch(mode=0o600)
        self.scheduler = q.Schedule(self.root)
        self.first = q.lease("1", "P251e", "a" * 64, 1, "exit")
        self.other = q.lease("2", "P259b", "b" * 64, 1, "exit")

    def test_cpu_drains_first_then_exclusive_until_correct_handback(self):
        schedule = self.scheduler
        with (self.root / "cpu.lock").open() as cpu:
            fcntl.flock(cpu, fcntl.LOCK_SH)
            with schedule.gate():
                self.assertFalse(schedule.reserve(self.first))
            self.assertEqual(q.read(schedule.quiet), q.encode(self.first))
        with schedule.gate():
            self.assertFalse(schedule.reserve(self.other))
            self.assertTrue(schedule.reserve(self.first))
            for bad in (self.other, dict(self.first, run="P251f"), dict(self.first, index=0, kind="start")):
                with self.assertRaises(ValueError):
                    schedule.release(bad)
            schedule.release(self.first)
            self.assertTrue(schedule.reserve(self.other))

    def test_interrupted_owner_stays_blocked(self):
        schedule = self.scheduler
        with schedule.gate(), self.assertRaises(BlockingIOError), schedule.gate():
            self.fail("gate admitted two writers")
        for bad in (b"", b"null", b"{", b"{}"):
            q.create(schedule.quiet, bad)
            with schedule.gate():
                self.assertFalse(schedule.reserve(self.first))
                with self.assertRaises(ValueError):
                    schedule.release(self.first)
            self.assertEqual(q.read(schedule.quiet), bad)
            schedule.quiet.unlink()
        schedule.quiet.symlink_to("missing")
        with schedule.gate(), self.assertRaises(ValueError):
            schedule.reserve(self.first)
        self.assertTrue(schedule.quiet.is_symlink())

    def test_window_types_and_private_lock_files(self):
        for invalid in (dict(index=True), dict(kind="load"), dict(seat="0"), dict(run="P259b\n"), dict(clearance="")):
            with self.assertRaises(ValueError):
                q.lease(**(self.first | invalid))
        with self.assertRaises(ValueError):
            self.scheduler.reserve(dict(self.first, kind="start", index=0))
        self.assertFalse(self.scheduler.quiet.exists())
        gate = self.root / "gate.lock"
        gate.chmod(0o644)
        with self.assertRaises(ValueError), self.scheduler.gate():
            self.fail("loose gate")


load_tests = registered(LeaseTests)
