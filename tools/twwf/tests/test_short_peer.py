"""Test only the in-memory backport, with fake time and disposable peer files."""

import os
import runpy
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import Mock

from tools.runner import progress, short_peer


class ShortPeer(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.marker = self.root / ".game-run-active"
        self.display = self.root / ".game-session-screen"
        self.marker.touch(0o600)
        self.clock = Mock(time_ns=time.time_ns)
        self.elapsed = 0
        self.clock.monotonic_ns.side_effect = lambda: self.elapsed
        self.clock.sleep.side_effect = self.advance
        self.other = Mock(return_value=(b":7", b"gamescope-4", b"987"))
        script = self.root / "probe.py"
        script.write_text(short_peer.PROBE)
        env = dict(
            os=os, time=self.clock, P=vars(progress), require=progress.require, START_SECONDS=15, other=self.other
        )
        self.opening = runpy.run_path(str(script), init_globals=env)["opening"]

    def advance(self, seconds):
        self.elapsed += round(seconds * 10**9)

    def test_unapproved_pair(self):
        with self.assertRaises(ValueError):
            short_peer.render(b"watch", b"stage")

    def test_no_peer_and_already_ready_still_check_immediately(self):
        self.marker.unlink()
        self.other.return_value = None
        self.assertEqual(self.opening(self.root), (None, None))
        self.other.assert_called_once_with(self.root)
        self.display.touch(0o600)
        self.other.side_effect = ValueError
        with self.assertRaises(ValueError):
            self.opening(self.root)
        self.clock.sleep.assert_not_called()

    def test_ready_in_time(self):
        ready_at = 700_000_000

        def appear(seconds):
            self.advance(seconds)
            if self.elapsed >= ready_at:
                self.display.touch(0o600)

        self.clock.sleep.side_effect = appear
        result, (active, screen) = self.opening(self.root)
        self.other.assert_called_once_with(self.root)
        self.assertEqual(result, self.other.return_value)
        self.assertEqual((active[1], screen[1]), (self.marker.stat().st_ino, self.display.stat().st_ino))
        self.assertEqual(self.elapsed, ready_at)

    def test_never_published(self):
        with self.assertRaises(ValueError):
            self.opening(self.root)
        self.assertEqual(self.elapsed, 10**9)
        self.other.assert_not_called()

    def test_wrong_launch(self):
        def swap(_seconds):
            self.marker.rename(self.root / "first")
            self.marker.touch(0o600)
            self.display.touch(0o600)

        self.clock.sleep.side_effect = swap
        with self.assertRaises(ValueError):
            self.opening(self.root)
        self.other.assert_not_called()

    def test_stale_marker(self):
        self.clock.time_ns = lambda: self.marker.stat().st_ctime_ns + 16 * 10**9
        with self.assertRaises(ValueError):
            self.opening(self.root)
        self.clock.sleep.assert_not_called()
