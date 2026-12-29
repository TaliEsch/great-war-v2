"""Copy 2 lifecycle only. No real launcher, systemd, graphics or process table."""

import contextlib
import io
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, Mock, patch

from tools.runner import second_guard as guard
from tools.runner import second_watch as w
from tools.twwf import thermal
from tools.twwf.tests import registered


class SecondWatch(unittest.TestCase):
    def test_control_and_service_predecessors_are_pinned(self):
        with self.assertRaises(ValueError):
            guard.controls(b"wrong")
        with self.assertRaises(ValueError):
            guard.render(b"control", b"service")

    @staticmethod
    def live(value="42000"):
        sensor = MagicMock()
        sensor.return_value.read_text.return_value = value
        return w.Lifetime(MagicMock(), {"sensor": sensor, "Window": thermal.Window, "HOLD": thermal.HOLD})

    def test_boot_then_close_stops_permissions(self):
        with patch.object(w, "game_state", side_effect=["closed", "starting", "open", "draining"]):
            live = self.live()
            self.assertTrue(live())
            self.assertTrue(live())
            self.assertTrue(live())
            self.assertFalse(live())

    def test_unstarted_job_expires(self):
        with (
            patch.object(w, "game_state", return_value="closed"),
            patch.object(w.time, "monotonic", return_value=0) as clock,
        ):
            live = self.live()
            clock.return_value = w.START_SECONDS
            with self.assertRaises(ValueError):
                live()

    def test_immediate_temperature_protection(self):
        with patch.object(w, "game_state") as state:
            for value in ("0", "95000", "", "48000\n49000", "4_8000", " 48000", "\uff14\uff18\uff10\uff10\uff10"):
                with self.assertRaises(ValueError):
                    self.live(value)()
            state.assert_not_called()

    def test_paired_heat_and_cooler_reset(self):
        for cap in (w.PAIRED_HOT, thermal.HOT):
            live = self.live()
            if cap == thermal.HOT:
                live.paired.lstat.side_effect = FileNotFoundError
            samples = [cap, cap, cap - 1, cap, cap, cap]
            live.thermal["sensor"].return_value.read_text.side_effect = map(str, samples)
            times = [second * thermal.SECOND for second in (0, 8, 9, 10, 20, 20)]
            times[-2] -= 1
            with patch.object(w.time, "monotonic_ns", side_effect=times):
                for _ in samples[:-1]:
                    live.sample()
                with self.assertRaises(ValueError):
                    live.sample()
            self.assertEqual(live.peak, cap)
            live = self.live()
            if cap == thermal.HOT:
                live.paired.lstat.side_effect = FileNotFoundError
            live.thermal["sensor"].return_value.read_text.side_effect = (str(cap), "invalid")
            live.sample()
            with self.assertRaises(ValueError):
                live.sample()

    def test_state_fails_closed(self):
        with patch.object(w.subprocess, "run") as run:
            for rc, text in [(0, ""), (1, "inactive"), (3, "active"), (0, "deactivating")]:
                run.return_value = Mock(returncode=rc, stdout=text)
                with self.assertRaises(ValueError):
                    self.live()()

    def test_status_fails_closed(self):
        with patch.object(w.subprocess, "run") as run:
            for text in ("", "CLOSED", "CLOSED\nprograms left: ?", "UNKNOWN\nprograms left: 0"):
                run.return_value.stdout = text
                with self.assertRaises(ValueError):
                    w.status()
            run.side_effect = subprocess.TimeoutExpired("fake", 4)
            with self.assertRaises(subprocess.TimeoutExpired):
                w.status()

    def test_never_assume_a_count_during_drain(self):
        with patch.object(w.subprocess, "run") as run, patch.object(w.time, "sleep") as wait:
            run.side_effect = [
                Mock(stdout=f"{state}\nprograms left: {n}\n")
                for state, n in [("OPEN", 0), ("DRAINING", 0), ("CLOSED", 2), ("CLOSED", 0)]
            ]
            record = MagicMock()
            w.drain(record)
            self.assertEqual(wait.call_count, 3)
            self.assertEqual(record.check.call_count, 5)

    def test_emergency_shutdown_even_without_writable_progress(self):
        record = MagicMock()
        record.check.side_effect = ValueError
        record.stop.side_effect = OSError
        with (
            patch.object(w, "receipt"),
            patch.dict(w.P, Record=Mock(return_value=record)),
            patch.object(w, "close") as close,
            patch.object(w, "drain") as drain,
            self.assertRaises(OSError),
        ):
            w.watch(None, "P255a")
        close.assert_called_once_with("P255a")
        drain.assert_called_once_with()

    def test_same_observations_through_drain(self):
        record, supervise = MagicMock(), Mock()
        with (
            patch.object(w, "receipt"),
            patch.dict(w.P, Record=Mock(return_value=record), supervise=supervise),
            patch.object(w.runpy, "run_path", return_value={"Window": thermal.Window, "HOLD": thermal.HOLD}),
            patch.object(w, "drain") as drain,
        ):
            w.watch(MagicMock(), "P255a")
        self.assertIs(supervise.call_args.args[-1], record)
        drain.assert_called_once_with(record)

    def test_previous_job_cannot_close_another(self):
        record = MagicMock()
        with (
            patch.object(w, "receipt", side_effect=FileExistsError),
            patch.dict(w.P, Record=Mock(return_value=record)),
            patch.object(w, "close") as close,
            self.assertRaises(FileExistsError),
        ):
            w.watch(None, "P255a")
        close.assert_not_called()


class Attribution(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.proc = self.root / "proc"
        self.private(".game-run-active", "")
        self.private(".game-session-screen", ":67 gamescope-2 100\n")
        self.process(100, 50, 3, "gamescope")
        self.process(101, 100, 5, "reaper")
        self.process(102, 101, 7, "anchor")
        for name in ("self", "102"):
            ns = self.proc / name / "ns/net"
            ns.parent.mkdir(parents=True)
            ns.touch()
        self.network()

    def private(self, name, text):
        path = self.root / name
        path.write_text(text)
        path.chmod(0o600)

    def network(self):
        ino = (self.proc / "102/ns/net").stat().st_ino
        self.private(".game-session-net", f"102 7 {ino}\n")

    def process(self, pid, parent, tick, name):
        folder = self.proc / str(pid)
        folder.mkdir(parents=True, exist_ok=True)
        stat = f"{pid} ({name}) S {parent} 50 50 " + "0 " * 15 + f"{tick} 0\n"
        (folder / "stat").write_text(stat)

    def pair(self):
        return w.paired(self.root, self.proc)

    def test_strict_chain_through_reaper_not_sibling(self):
        self.assertEqual(self.pair()[:5], (100, 3, 50, 102, 7))
        self.process(101, 50, 5, "sibling")
        self.process(50, 1, 1, "parent")
        with self.assertRaises(ValueError):
            self.pair()

    def test_host_namespace_even_when_inode_matches(self):
        net = self.proc / "102/ns/net"
        net.unlink()
        net.symlink_to(self.proc / "self/ns/net")
        self.network()
        with self.assertRaises(ValueError):
            self.pair()

    def test_reused_anchor(self):
        self.process(102, 101, 9, "anchor")
        with self.assertRaises(ValueError):
            self.pair()

    def test_only_known_scope_is_exempt(self):
        for launchers, scopes, left in [((), (100,), 0), ((), (100, 111), 1), ((202,), (100,), 1)]:
            with (
                patch.object(w, "paired", return_value=self.pair()),
                patch.object(w, "members", side_effect=[launchers, scopes] * 2),
                contextlib.redirect_stdout(io.StringIO()) as report,
            ):
                w.inventory(self.root)
            self.assertEqual(report.getvalue(), f"programs left: {left}\nraw: {left + 1} Copy 1 PID: 100\n")

    def test_concurrent_exit_pid_reuse_or_changed_set(self):
        first = self.pair()
        self.process(100, 50, 6, "gamescope")
        second = self.pair()
        for pair, scopes in [(second, (100,)), (None, ()), (first, ()), (first, (100, 111))]:
            with (
                patch.object(w, "paired", side_effect=[first, pair]),
                patch.object(w, "members", side_effect=[(), (100,), (), scopes]),
                self.assertRaises(ValueError),
            ):
                w.inventory(self.root)

    def test_missing_or_unattributable_scope(self):
        with (
            patch.object(w, "paired", return_value=self.pair()),
            patch.object(w, "members", side_effect=[(), (999,)] * 2),
            self.assertRaises(ValueError),
        ):
            w.inventory(self.root)


load_tests = registered(SecondWatch, Attribution)
