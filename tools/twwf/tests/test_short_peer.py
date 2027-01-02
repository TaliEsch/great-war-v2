"""Test only the in-memory backport, with fake time and disposable peer files."""

import runpy
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock

from tools.runner import progress, short_peer
from tools.twwf.tests import registered


class ShortPeer(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.marker = self.root / ".game-run-active"
        self.display = self.root / ".game-session-screen"
        self.marker.touch(0o600)
        self.network = self.root / ".game-session-net"
        self.clock = Mock()
        self.elapsed = 0
        self.clock.monotonic_ns.side_effect = lambda: self.elapsed
        self.clock.sleep.side_effect = self.advance
        self.other = Mock(return_value=(b":7", b"gamescope-4", b"987"))
        script = self.root / "probe.py"
        script.write_text(short_peer.PROBE + "def screen():\n" + short_peer.SCREEN + "\n")
        self.permit = Mock()
        self.owner = self.root / "owner"
        self.owner.touch(0o600)
        env = dict(
            time=self.clock,
            P=dict(private=progress.private, permit=self.permit),
            require=progress.require,
            other=self.other,
            root=self.root,
            name="P900a",
            pid=321,
            path=self.owner,
            info=self.owner.stat(),
            x=b":5",
            wayland=b"gamescope-5",
        )
        self.screen = runpy.run_path(str(script), init_globals=env)["screen"]

    def publish(self):
        self.network.touch(0o600)
        self.display.touch(0o600)

    def advance(self, seconds):
        self.elapsed += round(seconds * 10**9)

    def test_unapproved_pair(self):
        with self.assertRaises(ValueError):
            short_peer.render(b"watch", b"stage")

    def test_no_peer_and_already_ready_still_check_immediately(self):
        self.marker.unlink()
        self.other.return_value = None
        self.screen()
        self.assertEqual(self.other.call_count, 2)
        self.marker.touch(0o600)
        self.publish()
        self.other.side_effect = ValueError
        with self.assertRaises(ValueError):
            self.screen()
        self.clock.sleep.assert_not_called()

    def test_ready_in_time(self):
        ready_at = 700_000_000

        def appear(seconds):
            self.advance(seconds)
            if self.elapsed >= ready_at:
                self.publish()

        self.clock.sleep.side_effect = appear
        self.screen()
        self.assertEqual(self.other.call_count, 2)
        self.assertEqual(self.elapsed, ready_at)

    def test_never_published(self):
        with self.assertRaises(ValueError):
            self.screen()
        self.assertEqual(self.elapsed, 10**9)
        self.other.assert_not_called()

    def test_wrong_launch(self):
        self.publish()
        self.other.return_value = (b":5", b"gamescope-4", b"987")
        with self.assertRaises(ValueError):
            self.screen()
        self.clock.sleep.assert_not_called()

    def test_stale_marker(self):
        self.marker.chmod(0o644)
        with self.assertRaises(ValueError):
            self.screen()
        self.clock.sleep.assert_not_called()

    def test_exit(self):
        self.other.return_value = None
        self.clock.sleep.side_effect = lambda _: self.marker.unlink()
        self.screen()
        self.assertEqual(self.other.call_count, 2)
        self.assertEqual(self.permit.call_count, 2)

    def test_display_changed_across_permit(self):
        self.publish()
        pair = self.other.return_value
        self.other.side_effect = [(b":6", b"gamescope-6", b"123"), pair, pair, pair]
        self.screen()
        self.clock.sleep.assert_called_once()
        self.assertEqual(self.other.call_count, 4)

    def test_heat_or_stop_during_gap(self):
        self.permit.side_effect = ValueError("monitor")
        with self.assertRaisesRegex(ValueError, "monitor"):
            self.screen()
        self.clock.sleep.assert_not_called()


load_tests = registered(ShortPeer)
