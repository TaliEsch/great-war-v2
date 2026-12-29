"""Offline observation guard. Never run an input command or inspect a real operator record."""

import os
import tempfile
import unittest
from datetime import UTC, datetime
from pathlib import Path
from unittest.mock import patch

from tools.runner import progress as p
from tools.runner import progress_guard as guard
from tools.twwf.tests import registered

START = datetime(2026, 12, 29, 9, 3, 36, 86000, tzinfo=UTC).timestamp()
NAME = "P255a"
GO = "[NOW] GO P255a Tester1 Copy 1"
STOP = "[NOW] STOP P255a"


def stamp(seconds, text):
    when = datetime.fromtimestamp(START + seconds, UTC)
    return f"{when:%Y-%m-%d %H:%M:%S}.{when.microsecond // 1000:03}Z {text}\n"


class Progress(unittest.TestCase):
    def setUp(self):
        home = tempfile.TemporaryDirectory()
        self.addCleanup(home.cleanup)
        self.root = Path(home.name)
        self.board = self.root / "DLL-HANDOFF.md"
        self.board.write_bytes(b"old\n" + p.EDGE + b"\nhistory")
        self.post(STOP)
        self.post(GO)
        self.phase = self.root / "play-evidence" / NAME / "phase.log"
        self.phase.parent.parent.mkdir(mode=0o700)
        self.phase.parent.mkdir(mode=0o700)
        self.phase.touch(mode=0o600)
        self.append(stamp(0, "LOAD_START P255a Copy 1"))
        self.record = p.Record(self.root, "1", NAME)
        self.clock = self.enterContext(patch.object(p.time, "time", return_value=START))

    def post(self, text, to="Tester1"):
        line = f"- 2026-12-29 09:03 UTC lead → Coordinator/{to}: {text}"
        copy = self.root / "post"
        copy.write_bytes(self.board.read_bytes().replace(p.EDGE, line.encode() + b"\n" + p.EDGE))
        os.replace(copy, self.board)

    def append(self, text):
        with self.phase.open("a") as out:
            out.write(text)

    def test_thresholds_and_real_boot_gap(self):
        for seconds, notice in [
            (44, ""),
            (45, "progress reminder"),
            (54.213, "progress reminder"),
            (119, "progress reminder"),
            (120, "investigate inactivity"),
            (224.999, "investigate inactivity"),
        ]:
            with self.subTest(seconds=seconds):
                self.clock.return_value = START + seconds
                self.record.check()
                self.assertEqual(self.record.warning, notice)
        self.clock.return_value = START + 225
        with self.assertRaises(ValueError):
            self.record.check()

    def test_timeout_cannot_be_erased_by_append(self):
        self.record.check()
        self.clock.return_value = START + 226
        for seconds, text in [
            (45, "reminder"),
            (120, "investigating inactivity"),
            (220, "timer tick"),
            (226, "panel visible"),
        ]:
            self.append(stamp(seconds, text))
        with self.assertRaises(ValueError):
            self.record.check()

    def test_observations_reset_even_on_quiet_load(self):
        self.record.check()
        for seconds in (54.213, 200, 400):
            self.clock.return_value = START + seconds
            self.append(stamp(seconds, "LOAD_START verified screen"))
            self.record.check()
            self.assertEqual(self.record.warning, "")

    def test_read_board_not_relay_and_keep_isolation(self):
        self.post("Quoting: [NOW] STOP P255a")
        self.post("[NOW] STOP P255b")
        self.post(STOP, "Tester2")
        self.record.check()
        self.clock.return_value += 5
        self.post(STOP)
        with self.assertRaises(ValueError):
            self.record.check()

    def test_order_between_go_and_launch(self):
        self.post("[NOW] P255a end now. Tester1 flush standalone STOP")
        with self.assertRaises(ValueError):
            self.record.check()

    def test_unreadable_board_or_rewound_orders(self):
        original = self.board.read_bytes()
        self.post("Readback")
        self.record.check()
        self.board.write_bytes(original)
        with self.assertRaises(ValueError):
            self.record.check()
        self.board.unlink()
        with self.assertRaises(OSError):
            self.record.check()

    def test_lost_phase_and_alias_refused(self):
        self.record.check()
        saved = self.phase.rename(self.phase.with_suffix(".old"))
        self.phase.symlink_to(saved)
        with self.assertRaises(ValueError):
            self.record.stop()
        self.phase.unlink()
        self.phase.touch(mode=0o600)
        self.phase.write_bytes(saved.read_bytes())
        with self.assertRaises(ValueError):
            self.record.check()

    def test_stop_once_even_if_buried_by_later_progress(self):
        self.append("STOP\n" + stamp(0, "next"))
        with self.assertRaises(ValueError):
            self.record.check()
        self.record.stop()
        self.assertEqual(self.phase.read_text().splitlines().count("STOP"), 1)

    def test_changed_text_bad_timestamps_and_unexpected_exit(self):
        initial = self.phase.read_text()
        self.record.check()
        for changed in [
            initial.replace("Copy", "copy"),
            "",
            initial + "partial",
            initial + stamp(-1, "late"),
            initial + stamp(1, "future"),
            initial + stamp(0, "CRASHED"),
        ]:
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                self.phase.write_text(changed)
                self.record.check()

    def test_refuse_between_ready_and_action(self):
        actions = []

        def ready(*_args):
            self.post(STOP)
            return [True], [], []

        with patch.object(p.select, "select", ready), patch.object(p.socket.socket, "accept") as accept:
            peer = accept.return_value[0].__enter__.return_value
            peer.recv.return_value = b"?"
            peer.sendall.side_effect = actions.append
            with self.assertRaises(ValueError):
                p.supervise(self.root, "1", NAME, lambda: True)
        self.assertEqual(actions, [])
        self.assertTrue(self.phase.read_text().endswith("\nSTOP\n"))
        self.assertFalse(p.endpoint(self.root, "1").exists())

    def test_no_live_monitor_no_permission(self):
        with self.assertRaises(OSError):
            p.permit(self.root, "1")
        with self.assertRaises(ValueError):
            guard.session(b"unknown predecessor")

    def test_render_controls_only_at_the_two_points_of_use(self):
        front, shot = ((guard.HERE / name).read_bytes() for name in ("game-front-check", "game-shot"))
        rendered = guard.controls(front, shot)
        self.assertIn(b'operator_permit()\n        command("xdotool"', rendered["game-front-check"])
        self.assertIn(b'operator_permit"](out.parent.name)\n        subprocess.run', rendered["game-shot"])
        with self.assertRaises(ValueError):
            guard.controls(front + b" ", shot)


load_tests = registered(Progress)
