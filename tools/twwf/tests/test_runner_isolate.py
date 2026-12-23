"""Hermetic unit tests for Copy 1's direct isolated launcher (game-isolate)."""

import os
import runpy
import signal
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.twwf.tests import registered

SCRIPT = Path(__file__).resolve().parents[2] / "runner/game-isolate"
MOD = runpy.run_path(str(SCRIPT))


class IsolateTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.home = Path(scratch.name).resolve()
        self.host = self.home / "Tali/AI/GreatWar"
        self.host.mkdir(parents=True)
        self.steam = self.home / ".steam/debian-installation"
        self.install = self.steam / "steamapps/common/ExampleGame"
        (self.install / "log").mkdir(parents=True)
        (self.install / "ClientLauncherG64.exe").write_bytes(b"MZ")
        proton = self.steam / "steamapps/common/Proton - Experimental/proton"
        proton.parent.mkdir(parents=True)
        proton.write_text("#!/bin/bash\nexit 0\n")
        proton.chmod(0o700)
        (self.steam / "steamapps/compatdata/2109370").mkdir(parents=True)
        pin = self.host / ".game-log-source"
        pin.write_text(".steam/debian-installation/steamapps/common/ExampleGame/log\n")
        pin.chmod(0o400)

    def test_resolve_paths_and_proton_env(self):
        install, steam, proton, compat, launcher = MOD["resolve_paths"](self.host, self.home)
        self.assertEqual(install, self.install)
        self.assertEqual(steam, self.steam)
        self.assertEqual(proton.name, "proton")
        self.assertEqual(compat, self.steam / "steamapps/compatdata/2109370")
        self.assertEqual(launcher, self.install / "ClientLauncherG64.exe")
        env = MOD["proton_env"](self.host, install, steam, compat)
        self.assertEqual(env["WINEDLLOVERRIDES"], "version=n,b")
        self.assertEqual(env["SteamAppId"], "2109370")
        self.assertEqual(env["STEAM_COMPAT_DATA_PATH"], str(compat))
        self.assertEqual(env["STEAM_COMPAT_INSTALL_PATH"], str(install))
        self.assertEqual(env["PRESSURE_VESSEL_FILESYSTEMS_RW"], str(self.host))
        self.assertIn("/usr/games", env["PATH"].split(":"))

    def test_write_private_refuses_existing_and_sets_0600(self):
        target = self.host / ".game-session-screen"
        MOD["write_private"](target, ":2 gamescope-0 123\n")
        self.assertEqual(stat.S_IMODE(target.lstat().st_mode), 0o600)
        self.assertEqual(target.read_text(), ":2 gamescope-0 123\n")
        with self.assertRaises(ValueError):
            MOD["write_private"](target, ":3 gamescope-1 124\n")

    def test_screen_exec_rejects_visible_and_copy2_collisions(self):
        (self.home / "setup").mkdir()
        (self.home / "setup/gw-second.env").write_text(":3 gamescope-1\n")
        for env in [
            {"DISPLAY": ":0", "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-0"},
            {"DISPLAY": ":1", "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-0"},
            {"DISPLAY": ":3", "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-0"},
            {"DISPLAY": ":2", "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-1"},
            {"DISPLAY": ":2", "GAMESCOPE_WAYLAND_DISPLAY": "wayland-0"},
        ]:
            with (
                patch.object(Path, "home", return_value=self.home),
                patch.dict(os.environ, env, clear=True),
                self.assertRaises(ValueError),
            ):
                MOD["run_screen_exec"](self.host)

    def test_screen_exec_publishes_screen_and_invokes_bwrap_unshare_net(self):
        recorded = {}

        def fake_execv(exe, argv):
            recorded["exe"] = exe
            recorded["argv"] = argv
            raise SystemExit(0)

        env = {"DISPLAY": ":2", "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-0"}
        with (
            patch.object(Path, "home", return_value=self.home),
            patch.dict(os.environ, env, clear=True),
            patch.dict(MOD["run_screen_exec"].__globals__, gamescope_pid=lambda d: "4242"),
            patch.object(os, "execv", side_effect=fake_execv),
            self.assertRaises(SystemExit),
        ):
            MOD["run_screen_exec"](self.host)
        screen_path = self.host / ".game-session-screen"
        self.assertEqual(screen_path.read_text(), ":2 gamescope-0 4242\n")
        self.assertEqual(stat.S_IMODE(screen_path.lstat().st_mode), 0o600)
        self.assertEqual(recorded["exe"], "/usr/bin/bwrap")
        self.assertIn("--unshare-net", recorded["argv"])
        self.assertIn("CRASHSERVER=disabled", recorded["argv"])
        self.assertIn("DISABLE_CLOUD_SAVES", recorded["argv"])
        self.assertNotIn("--bind", recorded["argv"])

    def test_steam_link_roundtrip_and_inner_stays_alive_until_sigterm(self):
        # Local echo server stands in for offline Steam's local port.
        echo_sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        echo_sock.bind(("127.0.0.1", 0))
        echo_port = echo_sock.getsockname()[1]
        echo_sock.listen(4)

        def echo_worker():
            try:
                conn, _ = echo_sock.accept()
                with conn:
                    data = conn.recv(64)
                    conn.sendall(b"ack:" + data)
            except OSError:
                pass

        t = threading.Thread(target=echo_worker, daemon=True)
        t.start()
        unix_sock = self.host / ".game-session-steam.sock"
        net_file = self.host / ".game-session-net"
        host_proc = subprocess.Popen([sys.executable, "-I", str(SCRIPT), "link-host", str(unix_sock), str(echo_port)])
        # Pick an ephemeral free port for link-inner.
        probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        probe.bind(("127.0.0.1", 0))
        inner_port = probe.getsockname()[1]
        probe.close()
        inner_proc = None
        try:
            deadline = time.monotonic() + 4.0
            while time.monotonic() < deadline and not unix_sock.is_socket():
                time.sleep(0.05)
            self.assertTrue(unix_sock.is_socket())
            self.assertEqual(stat.S_IMODE(unix_sock.lstat().st_mode), 0o600)
            inner_proc = subprocess.Popen(
                [
                    sys.executable,
                    "-I",
                    str(SCRIPT),
                    "link-inner",
                    str(unix_sock),
                    str(inner_port),
                    str(net_file),
                    "--",
                    sys.executable,
                    "-c",
                    "pass",
                ]
            )
            deadline = time.monotonic() + 4.0
            while time.monotonic() < deadline and not net_file.is_file():
                time.sleep(0.05)
            self.assertTrue(net_file.is_file())
            self.assertEqual(int(net_file.read_text().strip()), inner_proc.pid)
            self.assertEqual(stat.S_IMODE(net_file.lstat().st_mode), 0o600)
            # Proxy works even after the short child exits, and inner stays alive until SIGTERM.
            with socket.create_connection(("127.0.0.1", inner_port), timeout=2) as client:
                client.sendall(b"ping")
                self.assertEqual(client.recv(64), b"ack:ping")
            time.sleep(0.2)
            self.assertIsNone(inner_proc.poll())
            inner_proc.send_signal(signal.SIGTERM)
            self.assertEqual(inner_proc.wait(timeout=4), 0)
        finally:
            echo_sock.close()
            if inner_proc and inner_proc.poll() is None:
                inner_proc.kill()
                inner_proc.wait(timeout=4)
            host_proc.terminate()
            host_proc.wait(timeout=4)


load_tests = registered(IsolateTest)
