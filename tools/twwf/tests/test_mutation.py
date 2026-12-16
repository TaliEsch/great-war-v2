"""Synthetic scheduler, process and scope controls; no mutations of repository code."""

import json
import os
import signal
import subprocess
import unittest
from datetime import date, datetime
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, call, patch

from tools.lint import mutation_scope, nightly

NIGHT = datetime(2026, 12, 16, 3)
LATER = datetime(2026, 12, 18, 15)


class Scratch(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)


class Activity(Scratch):
    def setUp(self):
        super().setUp()
        self.table = self.root / "locks"
        self.table.touch()
        hw = self.root / "hwmon1"
        hw.mkdir()
        (hw / "name").write_text("k10temp")
        (hw / "temp1_label").write_text("Tctl")
        self.temp = hw / "temp1_input"
        self.temp.write_text("84999")
        self.game = self.enterContext(patch.object(nightly, "game_active", return_value=False))

    def reason(self):
        return nightly.blocked(self.root, self.table, self.root)

    def test_temperature_and_game(self):
        self.assertFalse(self.reason())
        self.game.return_value = True
        self.assertTrue(self.reason())
        self.game.return_value = False
        for reading in ("85000", "92001", "-1", "0", "?"):
            self.temp.write_text(reading)
            self.assertTrue(self.reason())
        self.temp.unlink()
        self.assertTrue(self.reason())
        self.temp.write_text("41000")
        self.assertFalse(self.reason())
        (self.root / ".game-run-active").touch()
        self.assertTrue(self.reason())

    def test_observe_only(self):
        for name in ("game.lock", "editor-slot-1.lock", "editor-slot-2.lock"):
            path = self.root / name
            path.touch()
            info = path.stat()
            device = f"{os.major(info.st_dev):02x}:{os.minor(info.st_dev):02x}"
            self.table.write_text(f"3: FLOCK ADVISORY WRITE 123 {device}:{info.st_ino} 0 EOF\n")
            self.assertTrue(self.reason())
            self.table.write_text("")
            self.assertFalse(self.reason())
        self.table.unlink()
        self.assertTrue(self.reason())


class Schedule(Scratch):
    def setUp(self):
        super().setUp()
        self.queue = nightly.Queue(self.root, NIGHT)
        self.day = self.queue.path(NIGHT.date())
        self.clock = self.enterContext(patch.object(nightly, "datetime"))
        self.clock.now.return_value = NIGHT
        self.time = self.enterContext(patch.object(nightly, "time"))
        self.time.monotonic.return_value = 0
        self.time.sleep.side_effect = self.advance
        self.spawn = self.enterContext(patch.object(subprocess, "Popen"))
        self.child = self.spawn.return_value
        self.child.pid = 411
        self.child.returncode = 0
        self.wait = self.enterContext(patch.object(os, "waitid", return_value=None))
        self.send = self.enterContext(patch.object(os, "killpg"))
        self.check = self.enterContext(patch.object(nightly, "blocked", return_value=""))

    def advance(self, seconds):
        self.time.monotonic.return_value += seconds

    def test_calendar_and_restart(self):
        self.assertEqual(nightly.due(NIGHT.replace(hour=2)), date(2026, 12, 15))
        self.assertEqual(nightly.due(NIGHT), NIGHT.date())
        self.queue.finish({"status": "complete", "revision": "first"})
        self.queue = nightly.Queue(self.root, LATER)
        self.assertEqual(self.queue.last, LATER.date())
        self.queue.finish({"status": "error", "revision": "second"})
        self.queue = nightly.Queue(self.root, NIGHT)
        self.assertEqual(self.queue.base, "first")
        self.assertEqual(self.queue.next_day, LATER.date())
        self.assertEqual(self.queue.last, LATER.date())
        self.queue.finish({"status": "no changes", "revision": "third"})
        queue = nightly.Queue(self.root, LATER)
        self.assertGreater(queue.next_day, queue.last)
        self.assertEqual(queue.base, "third")

    def test_backlog_while_stopped_then_resume(self):
        def elapsed(seconds):
            self.advance(seconds)
            if self.send.call_count == 1:
                self.clock.now.return_value = LATER
                self.advance(200000)

        self.time.sleep.side_effect = elapsed
        self.check.side_effect = ["hot", "", "editor", "editor", ""]
        self.wait.side_effect = [None, None, None, Mock()]
        nightly.save(self.root / "progress.json", {"status": "complete", "revision": "first"})
        report = json.loads(self.day.read_text())
        nightly.Job(self.queue, report, self.root, self.root).run()
        self.assertTrue(self.spawn.call_args.kwargs["start_new_session"])
        self.assertEqual(
            self.send.call_args_list,
            [call(411, s) for s in (signal.SIGSTOP, signal.SIGCONT, signal.SIGKILL)],
        )
        self.child.wait.assert_called_once_with(timeout=5)
        self.assertEqual(self.queue.last, LATER.date())
        for day in (date(2026, 12, 17), LATER.date()):
            self.assertEqual(json.loads(self.queue.path(day).read_text())["status"], "queued")
        self.assertEqual(report["active"], 1)
        self.assertEqual(report["status"], "complete")

    def test_active_budget_across_restart(self):
        nightly.save(self.day, {"status": "running", "active": 7190, "reserve": 6})
        self.check.side_effect = ["game"] * 10 + [""] * 10
        self.queue.base = "first"
        nightly.drain(self.queue, self.root)
        self.send.assert_called_once_with(411, signal.SIGKILL)
        report = json.loads(self.day.read_text())
        self.assertEqual(report["active"], 7200)
        self.assertEqual(report["status"], "timeout")
        self.assertEqual(self.queue.base, "first")

    def test_no_launch_when_recovered_at_cap(self):
        nightly.save(self.day, {"status": "running", "active": 7199, "reserve": 1})
        nightly.drain(self.queue, self.root)
        self.spawn.assert_not_called()
        self.send.assert_not_called()
        self.assertEqual(json.loads(self.day.read_text())["status"], "timeout")

    def test_cleanup_on_interruption(self):
        self.check.side_effect = ["", "game", KeyboardInterrupt()]
        with self.assertRaises(KeyboardInterrupt):
            nightly.drain(self.queue, self.root)
        self.assertEqual(self.send.call_args_list, [call(411, signal.SIGSTOP), call(411, signal.SIGKILL)])
        self.child.wait.assert_called_once_with(timeout=5)
        report = json.loads(self.day.read_text())
        self.assertEqual(report["active"], 0.5)
        self.assertEqual(report["reserve"], 0)
        self.assertEqual(nightly.Queue(self.root, LATER).next_day, NIGHT.date())

    def test_partial_does_not_advance(self):
        self.wait.return_value = Mock()
        self.queue.base = "first"
        nightly.save(self.root / "progress.json", {"status": "partial", "revision": "second", "tested": 2})
        report = json.loads(self.day.read_text())
        nightly.Job(self.queue, report, self.root, self.root).run()
        self.queue.finish(report)
        self.assertEqual(report["status"], "error")
        self.assertEqual(report["tested"], 2)
        self.assertEqual(nightly.Queue(self.root, LATER).base, "first")

    def test_drain_missed_nights_in_order(self):
        self.queue.enqueue(LATER)
        self.wait.return_value = Mock()
        self.check.return_value = ""
        self.child.returncode = 1
        nightly.drain(self.queue, self.root)
        self.assertEqual(self.spawn.call_count, 3)
        self.assertEqual(self.queue.next_day, date(2026, 12, 19))
        for day in (NIGHT.date(), date(2026, 12, 17), LATER.date()):
            report = json.loads(self.queue.path(day).read_text())
            self.assertEqual(report["night"], str(day))
            self.assertEqual(report["status"], "error")
        self.assertIsNone(self.queue.base)

    def test_worker_error(self):
        self.child.returncode = 1
        self.wait.return_value = Mock()
        nightly.drain(self.queue, self.root)
        self.assertEqual(json.loads(self.day.read_text())["status"], "error")
        self.assertIsNone(self.queue.base)


class Scope(unittest.TestCase):
    def test_changed_lua_tokens(self):
        prior = "a == b\n-- c == d\n"
        source = prior + "--[=[\nx ~= y\n]=]\nif x >= 4 then print('a == b') end\n"
        edits = list(mutation_scope.lua_edits(source, mutation_scope.changed(prior, source)))
        self.assertEqual(len(edits), 1)
        self.assertEqual(edits[0].apply(source), source.replace(">=", ">"))
        self.assertFalse(mutation_scope.changed(source, source))

    def test_reject_symlink_and_unlisted_blob(self):
        for record in ("120000 blob abc\tpath", "100644 blob abc\twork/ignored"):
            with (
                patch.object(mutation_scope, "git", return_value=record),
                self.assertRaises(ValueError),
            ):
                mutation_scope.snapshot(None, "tip", ("path",))
