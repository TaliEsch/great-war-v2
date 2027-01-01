"""Offline observation guard. Never run an input command or inspect a real operator record."""

import os
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from datetime import UTC, datetime
from pathlib import Path
from unittest.mock import patch

from tools.runner import named_slot, sector_campaign
from tools.runner import progress as p
from tools.runner import progress_guard as guard
from tools.twwf.tests import registered, test_runner_input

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
            (225, "investigate inactivity"),
            (230, "investigate inactivity"),
            (86400, "investigate inactivity"),
        ]:
            with self.subTest(seconds=seconds):
                self.clock.return_value = START + seconds
                self.record.check()
                self.assertEqual(self.record.warning, notice)

    def test_genuine_observation_resets_warning_after_long_gap(self):
        self.record.check()
        self.clock.return_value = START + 226
        for seconds, text in [
            (45, "reminder"),
            (120, "investigating inactivity"),
            (220, "timer tick"),
            (226, "panel visible"),
        ]:
            self.append(stamp(seconds, text))
        self.record.check()
        self.assertEqual(self.record.warning, "")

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

    def test_never_grant_backdated_progress_or_late_catch_up(self):
        self.record.check()
        self.clock.return_value += 210
        self.record.check()
        self.append(stamp(110, "on screen"))
        self.clock.return_value = START + 221
        with self.assertRaises(ValueError):
            self.record.check()
        for once in (True, False):
            self.phase.write_text(stamp(0, "LOAD_START P255a opening"))
            self.clock.return_value = START
            record = p.Record(self.root, "1", NAME)
            record.check()
            self.clock.return_value += 226
            if once:
                self.append(stamp(224, "actual view"))
            else:
                self.append(stamp(120, "boot") + stamp(226, "actual view"))
            record.check()
            self.assertEqual(record.warning, "")

    def test_delayed_observation_across_second_boundary(self):
        self.clock.return_value = START + 0.916
        self.record.check()
        self.append(stamp(0.904, "troops visible"))
        self.clock.return_value += 0.005
        self.record.check()
        self.assertEqual(self.record.last, START + 0.904)
        self.clock.return_value = START + 9
        self.record.check()
        self.append(stamp(4, "weather visible"))
        self.record.check()
        self.clock.return_value = START + 10
        self.record.check()
        self.append(stamp(4.999, "outside tolerance"))
        with self.assertRaises(ValueError):
            self.record.check()

    def test_in_place_board_growth(self):
        def read(path, limit):
            raw = p.FILES["regular"](path, limit)
            if path == self.board and b"amended" not in raw:
                path.write_bytes(raw.replace(p.EDGE, b"amended\n" + p.EDGE))
                raise ValueError("size changed")
            return raw

        with patch.object(p, "regular", read):
            self.record.check()
        self.assertIn(b"amended", self.record.board.history)

    def test_both_pinned_sessions_and_all_cleanup_paths(self):
        with patch.object(named_slot, "SESSION", guard.digest(b"inert")):
            standard = named_slot.session(b"inert")
        held = sector_campaign.session(standard)
        for original, pin in ((standard, guard.STANDARD), (held, guard.HELD)):
            self.assertEqual(guard.digest(original), pin)
            script = guard.session(original)
            subprocess.run(["bash", "-n"], input=script, check=True, timeout=5)
            self.assertEqual(script.count(guard.START.encode()), 1)
            self.assertEqual(script.count(guard.CHECK.encode()), 1)
            self.assertLess(script.index(b"trap finish_operator EXIT"), script.index(b"trap cleanup EXIT"))
            self.assertEqual(script.count(b"finish_operator; echo 'BLOCKED: game closure unconfirmed"), 2)
            self.assertIn(b"finish_operator; echo 'BLOCKED: snapshot incomplete'", script)
            self.assertLess(
                script.index(b"    finish_operator\n    if (( observing ))"), script.index(b'"$D/game-logs"')
            )

    def test_symlinked_monitor_clean_term(self):
        tool = self.root / "progress.py"
        tool.symlink_to(guard.HERE / tool.name)
        now = datetime.now(UTC)
        self.board.write_text(f"- {now:%Y-%m-%d %H:%M} UTC lead → Tester1: {GO}\n\n## Answers from Gemini\n")
        line = f"{now:%Y-%m-%d %H:%M:%S}Z LOAD_START {NAME} idle\n"
        self.phase.write_text(line)
        sock = p.endpoint(self.root, "1")
        with subprocess.Popen([sys.executable, "-IB", tool, "watch", "1", NAME, str(os.getpid())]) as child:
            try:
                until = time.monotonic() + 5
                while not sock.exists() and child.poll() is None and time.monotonic() < until:
                    time.sleep(0.01)
                self.assertEqual(p.permit(self.root, "1", NAME, child.pid), NAME)
                child.terminate()
                self.assertEqual(child.wait(timeout=3), 0)
            finally:
                if child.poll() is None:
                    child.kill()
        self.assertFalse(sock.exists())
        self.assertEqual(self.phase.read_text(), line)

    def test_truncated_seconds_and_lowercase_stop(self):
        self.clock.return_value += 12.87
        self.record.check()
        self.append("2026-12-29 09:03:48Z units stop firing\n")
        self.clock.return_value += 0.3
        self.record.check()

    def test_first_header_quotes_blank_rows_and_spaced_recipients(self):
        raw = self.board.read_bytes()
        self.board.write_bytes(raw[raw.index(b"- 2026", raw.index(STOP.encode())) :])
        self.post("quote: " + GO + "\n\n  notes")
        self.record.check()
        self.post(STOP, " Tester1 / Tester2")
        with self.assertRaisesRegex(ValueError, "operator STOP"):
            self.record.check()

    def test_concurrent_board_replace_and_progress_append(self):
        def read(path, limit):
            raw = p.FILES["regular"](path, limit)
            if path == self.board and b"new post" not in raw:
                self.post("new post")
                self.append(stamp(1, "boot"))
            return raw

        self.clock.return_value += 1
        with patch.object(p, "regular", read):
            self.record.check()
        self.assertEqual(self.record.last, START + 1)
        self.assertIn(b"new post", self.record.board.history)
        with (
            patch.object(self.record.board, "read", side_effect=lambda _: self.append("STOP\n")),
            self.assertRaisesRegex(ValueError, "operator STOP"),
        ):
            self.record.check()

    def test_real_socket_both_seats_and_abandoned_peer(self):
        for seat in ("1", "2"):
            if seat == "2":
                self.post(GO.replace("Tester1", "Tester2"), "Tester2")
                self.phase.parent.parent.rename(self.root / "tester2")
            with watching(self.root, seat, NAME):
                with socket.socket(socket.AF_UNIX) as peer:
                    peer.connect(str(p.endpoint(self.root, seat)))
                with self.assertRaises(ValueError):
                    p.permit(self.root, seat, NAME, os.getpid() + 1)
                with self.assertRaises(ValueError):
                    p.permit(self.root, seat, "P2")
                self.assertEqual(p.permit(self.root, seat, NAME, os.getpid()), NAME)
            self.assertFalse(p.endpoint(self.root, seat).exists())

    def test_rendered_actions_in_an_isolated_symlinked_host(self):
        runner = test_runner_input.RunnerTest()
        self.addCleanup(runner.doCleanups)
        runner.setUp()
        snapshot = runner.home / "snapshot"
        snapshot.mkdir()
        front, shot = ((guard.HERE / name).read_bytes() for name in ("game-front-check", "game-shot"))
        for name, data in guard.controls(front, shot).items():
            (snapshot / name).write_bytes(data)
        for name in ("game-front-check", "game-shot", "game-key", "game-focus", "guard_files.py"):
            if not (snapshot / name).exists():
                (snapshot / name).write_bytes((guard.HERE / name).read_bytes())
            (runner.home / name).unlink()
            (runner.home / name).symlink_to(snapshot / name)
        (runner.home / self.board.name).write_bytes(self.board.read_bytes().replace(b"P255a", b"P1"))
        phase = runner.run_dir / "phase.log"
        phase.write_bytes(self.phase.read_bytes().replace(b"P255a", b"P1"))
        phase.chmod(0o600)
        runner.invoke("key", "esc", status=1)
        self.assertFalse(runner.actions)
        runner.invoke("focus", active=["32"], status=1)
        self.assertFalse(runner.actions)
        runner.invoke("shot", runner.out, status=1)
        self.assertFalse(runner.out.exists())
        with watching(runner.home, "1", "P1"):
            runner.invoke("key", "esc")
            self.assertTrue(runner.actions)
            runner.invoke("key", "esc", status=3, failure="xdotool")
            runner.invoke("shot", runner.out)
            self.assertTrue(runner.out.exists())

    def test_render_controls_only_at_the_two_points_of_use(self):
        front, shot = ((guard.HERE / name).read_bytes() for name in ("game-front-check", "game-shot"))
        rendered = guard.controls(front, shot)
        self.assertIn(b'operator_permit()\n    try:\n        command("xdotool"', rendered["game-front-check"])
        self.assertIn(b'operator_permit"](out.parent.name, host)\n        subprocess.run', rendered["game-shot"])
        with self.assertRaises(ValueError):
            guard.controls(front + b" ", shot)


@contextmanager
def watching(root, seat, name):
    ready, done = threading.Event(), threading.Event()

    def alive():
        ready.set()
        return not done.is_set()

    with ThreadPoolExecutor(max_workers=1) as workers:
        job = workers.submit(p.supervise, root, seat, name, alive)
        try:
            if not ready.wait(3):
                raise AssertionError("supervisor did not start")
            yield
        finally:
            done.set()
            job.result(timeout=3)


load_tests = registered(Progress)
