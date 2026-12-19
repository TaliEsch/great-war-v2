"""Synthetic session status only. Never access an actual Steam client or its files."""

import runpy
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from tools.twwf import thermal
from tools.twwf.tests import registered

GUARD = runpy.run_path(str(Path(__file__).resolve().parents[2] / "runner/game-ready"))
OFFLINE = GUARD["offline"]
STAMP = "2026-12-16 06:32:33"
HEADER = f"[{STAMP}] Client version: 1234\n"
LOGGED_OFF = "[Logged Off, 0, 0] LogOff()"
REPORT = "[AppID 2109370] Failed sync [login=false][offlineMode=true]"


LOGIN = [
    "[ None ] Start offline - 1",
    "[ None ] SetLoginState: WaitingForLibraryReady - OK",
    "[ WaitingForLibraryReady ] SetLoginState: Success - OK",
    "[ Success ] Received post-logon callback: L=0,P=0,A=0,R=0,C=0,I=0,CM=0,SKIP=0",
    "[ Success ] Ignoring post-logon callback due to current state",
]
INIT = "[AppID 1] Starting sync (init,)"
LAUNCH = REPORT.replace("sync ", "sync for 'AC Launch,example,' ")


class ReadyTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        self.start = time.mktime(time.strptime(STAMP, "%Y-%m-%d %H:%M:%S"))

    def check(self, report=REPORT, event=LOGGED_OFF, offset=0, login=LOGIN, since=None):
        (self.root / "steamui_login.txt").write_text(HEADER + "".join(f"[{STAMP}] {msg}\n" for msg in login))
        for name, line in [("cloud", report), ("connection", event)]:
            (self.root / f"{name}_log.txt").write_text(HEADER + f"[{STAMP}] {line}\n")
        OFFLINE(self.root, self.start + offset, self.start + 100, since)

    def test_first_launch(self):
        self.check(INIT)
        self.check(INIT + f"\n[{STAMP}] [AppID 1] Init local cache")
        for later in ["[AppID 2109370] Unknown", "[login=true]", "[offlineMode=false]"]:
            with self.assertRaises(ValueError):
                self.check(INIT + f"\n[{STAMP}] {later}")
        self.check(LAUNCH, since=self.start)
        for report in [
            INIT,
            REPORT,
            LAUNCH.replace("Launch", "Exit"),
            LAUNCH.replace("2109370", "111"),
            LAUNCH.replace("true", "false"),
            LAUNCH + f"\n[{STAMP}] [login=true]",
        ]:
            with self.assertRaises(ValueError):
                self.check(report, since=self.start)
        with self.assertRaises(ValueError):
            self.check(LAUNCH, since=self.start + 1)
        with self.assertRaises(ValueError):
            self.check("[AppID 2109370] Unexpected")

    def test_launch_window(self):
        two = LAUNCH + f"\n[2026-12-16 06:32:38] {LAUNCH}"
        self.check(two, since=self.start + 5)
        self.check(LAUNCH, since=self.start - 1)
        for since in [self.start - 2, self.start + 6, self.start + 101]:
            with self.assertRaises(ValueError):
                self.check(two, since=since)

    def test_offline_start_sequence_is_mandatory(self):
        for login in [
            [],
            LOGIN[:2],
            LOGIN[::-1],
            [LOGIN[0].replace("1", "0"), *LOGIN[1:]],
            [*LOGIN, "[ Success ] Reconnecting"],
            [*LOGIN, HEADER.strip()],
        ]:
            for report in [INIT, LAUNCH]:
                with self.assertRaises(ValueError):
                    self.check(report, login=login)
        with self.assertRaises(ValueError):
            self.check(INIT, event=LOGGED_OFF + f"\n[{STAMP}] LogOn()")

    def test_cutoff_and_pause(self):
        pause = self.root / "pause"
        pause.write_text("0")
        sensor = self.root / "Tctl"
        api = {**vars(thermal), "sensor": lambda: sensor}
        for value in ["0", "95000", "unknown"]:
            sensor.write_text(value)
            with self.assertRaises(RuntimeError):
                GUARD["permit"](pause, api)
        sensor.write_text("92000")
        with patch.object(thermal.time, "monotonic_ns", side_effect=[100, 200, 10 * thermal.SECOND + 100]):
            token = GUARD["permit"](pause, api)
            self.assertEqual(GUARD["permit"](pause, api, token), token)
            with self.assertRaises(RuntimeError):
                GUARD["permit"](pause, api, token)
        sensor.write_text("91999")
        self.assertEqual(GUARD["permit"](pause, api, token), "clear")
        pause.write_text(str(int(time.time()) + 3600))
        with self.assertRaises(ValueError):
            GUARD["permit"](pause, api)

    def test_cli(self):
        ready = GUARD["ready"]
        offline = Mock()
        (self.root / ".steam/debian-installation").mkdir(parents=True)
        with (
            patch.object(Path, "home", return_value=self.root),
            patch.dict(ready.__globals__, clients=lambda _: [(1, 1)], offline=offline),
            patch.object(runpy, "run_path", return_value={}),
            patch.dict(ready.__globals__, permit=lambda _path, _api, token: token),
            patch("builtins.print") as output,
        ):
            with patch.object(sys, "argv", ["game-ready", "--track", "412"]):
                ready()
                output.assert_called_once_with("412")
            with patch.object(sys, "argv", ["game-ready"]):
                ready()
                output.assert_called_once()
            self.assertIsNone(offline.call_args.args[-1])
            with patch.object(sys, "argv", ["game-ready", "--track", "clear", "--launched", "123"]):
                ready()
                self.assertEqual(offline.call_args.args[-1], 123)
                output.assert_called_with("clear")
            for args in [
                ["--track"],
                ["--other", "12"],
                ["--track", "clear", "extra"],
                ["--track", "clear", "--launched", "-1"],
                ["--track", "clear", "--bogus", "100"],
            ]:
                with patch.object(sys, "argv", ["game-ready", *args]), self.assertRaises(ValueError):
                    ready()

    def test_network_is_not_an_account(self):
        self.check(event=LOGGED_OFF + f"\n[{STAMP}] Connectivity test: result=Connected")
        self.check(event="[Logged Off, 0, 0] [U:0:0] CCMInterface::SetSteamID( [U:0:0] )", offset=0.95)
        for event in [
            "[Logged On, 0, 0]",
            LOGGED_OFF + f"\n[{STAMP}] LogOn()",
            LOGGED_OFF + "\n" + HEADER,
            "[Logged Off, 0, 0] LogOn()",
            "[Logged Off, 0, 0] [U:0:0] StartAutoReconnect()",
        ]:
            with self.assertRaises(ValueError):
                self.check(event=event)

    def test_no_stale_positive(self):
        for offset in [2, -91]:
            with self.assertRaises(ValueError):
                self.check(offset=offset)
        for report in [
            REPORT.replace("true", "false"),
            REPORT.replace("false", "true"),
            REPORT.replace("2109370", "100"),
            REPORT + f"\n[{STAMP}] [offlineMode=false]",
            REPORT + "\n" + HEADER,
        ]:
            with self.assertRaises(ValueError):
                self.check(report)

    def test_missing_pause_and_redirected_log(self):
        with self.assertRaises(FileNotFoundError):
            GUARD["permit"](self.root / "pause", {})
        self.check()
        link = self.root / "alias"
        link.symlink_to(self.root / "connection_log.txt")
        with self.assertRaises(OSError):
            GUARD["session"](link, self.start, self.start + 1)

    def test_client_identity(self):
        proc = self.root / "proc"
        for pid in [1, 2]:
            item = proc / str(pid)
            item.mkdir(parents=True)
            (item / "comm").write_text("steam\n")
            (item / "exe").symlink_to(self.root / "steamrt64/steam")
            (item / "stat").write_text(f"{pid} (steam) " + "0 " * 19 + str(pid * 100))
            (item / "cmdline").write_bytes(b"steam\0")
        clients = GUARD["clients"]
        before = clients(self.root, proc)
        self.assertEqual(before, {(1, 100), (2, 200)})
        (proc / "2/cmdline").write_bytes(b"steam\0-applaunch\x002109370\0")
        self.assertEqual(clients(self.root, proc), {(1, 100)})
        (proc / "1/stat").write_text("1 (renamed ) client) " + "0 " * 19 + "101")
        self.assertEqual(clients(self.root, proc), {(1, 101)})
        exe = proc / "2/exe"
        args = proc / "2/cmdline"
        for target in [self.root / "ubuntu12_32/steam", Path("/usr/bin/bash"), Path("/usr/bin/dash")]:
            exe.unlink()
            exe.symlink_to(target)
            args.write_bytes(b"/usr/games/steam\0-applaunch\x002109370\0")
            self.assertEqual(clients(self.root, proc), {(1, 101)})
            args.write_bytes(b"/usr/games/steam\0")
            with self.assertRaises(ValueError):
                clients(self.root, proc)
        args.write_bytes(b"unknown\0-applaunch\x002109370\0")
        with self.assertRaises(ValueError):
            clients(self.root, proc)
        args.write_bytes(b"/usr/games/steam\0-applaunch\x002109370\0")
        (proc / "1/comm").write_text("other")
        with self.assertRaises(ValueError):
            clients(self.root, proc)


load_tests = registered(ReadyTest)
