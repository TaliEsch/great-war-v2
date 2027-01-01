"""Hermetic unit tests for Copy 1's guarded direct isolated launcher (game-isolate)."""

import fcntl
import os
import re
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
from contextlib import ExitStack, suppress
from pathlib import Path
from unittest.mock import patch

from tools.twwf.tests import registered

SCRIPT = Path(__file__).resolve().parents[2] / "runner/game-isolate"
MOD = runpy.run_path(str(SCRIPT))


class IsolateTest(unittest.TestCase):
    def setUp(self):
        # Keep the fake host socket within the 107-byte Linux path limit on scheduler SSD.
        scratch = tempfile.TemporaryDirectory(prefix="")
        self.addCleanup(scratch.cleanup)
        self.home = Path(scratch.name).resolve()
        self.host = self.home / "Tali/AI/GreatWar"
        self.host.mkdir(parents=True)
        self.steam = self.home / ".steam/debian-installation"
        self.install = self.home / "fake/TheGreatWar"
        (self.install / "log").mkdir(parents=True)
        (self.install / "ClientLauncherG64.exe").write_bytes(b"MZ")
        proton = self.steam / "steamapps/common/Proton - Experimental/proton"
        proton.parent.mkdir(parents=True)
        proton.write_text("#!/bin/bash\nexit 0\n")
        proton.chmod(0o700)
        (self.steam / "steamapps/compatdata/2109370").mkdir(parents=True)
        pin = self.host / ".game-log-source"
        pin.write_text("fake/TheGreatWar/log\n")
        pin.chmod(0o400)

    def hold_session_locks(self, stack: ExitStack) -> None:
        for name in (".game-run-active", ".game-session-snapshot.ok"):
            marker = self.host / name
            marker.touch(mode=0o600)
        for name in ("game.lock", "editor-slot-1.lock", "editor-slot-2.lock"):
            fh = stack.enter_context((self.host / name).open("w"))
            fcntl.flock(fh, fcntl.LOCK_EX | fcntl.LOCK_NB)

    def test_unguarded_direct_calls_refuse_before_accessing_paths(self):
        # Calling game-isolate directly outside locked game-session must refuse immediately.
        for args in [
            ["launch", str(self.host)],
            ["screen-exec", str(self.host)],
            ["link-host", str(self.host)],
            ["link-inner", str(self.host)],
        ]:
            proc = subprocess.run(
                [sys.executable, "-I", str(SCRIPT), *args],
                env={"HOME": str(self.home), "PATH": "/usr/bin:/bin"},
                capture_output=True,
                timeout=60,
                check=False,
            )
            self.assertEqual(proc.returncode, 1)
            self.assertFalse((self.host / ".game-session-screen").exists())
            self.assertFalse((self.host / ".game-session-net").exists())
            self.assertFalse((self.host / ".game-session-steam.sock").exists())
        # Extra arbitrary command/port/socket CLI args must be rejected outright.
        for bad_args in [
            ["link-host", str(self.host), str(self.host / ".game-session-steam.sock"), "57343"],
            ["link-inner", str(self.host), "--", sys.executable, "-c", "pass"],
        ]:
            proc = subprocess.run(
                [sys.executable, "-I", str(SCRIPT), *bad_args],
                env={"HOME": str(self.home), "PATH": "/usr/bin:/bin"},
                capture_output=True,
                timeout=60,
                check=False,
            )
            self.assertEqual(proc.returncode, 2)

    def test_verify_session_ancestor(self):
        proc = self.home / "proc"
        sid = os.getsid(0)
        for pid, ppid, psid, cmd in [
            (20, 10, sid, b"gamescope\0"),
            (10, 5, sid, b"/bin/bash\0" + str(self.host / "game-session").encode() + b"\0"),
            (30, 1, sid + 1, b"/bin/bash\0" + str(self.host / "game-session").encode() + b"\0"),
            (40, 1, sid, b"unrelated\0"),
        ]:
            pdir = proc / str(pid)
            pdir.mkdir(parents=True)
            (pdir / "stat").write_text(f"{pid} (cmd) S {ppid} 0 {psid} " + "0 " * 17 + "\n")
            (pdir / "cmdline").write_bytes(cmd)
        MOD["verify_session_ancestor"](self.host, proc=proc, start_pid=20)
        for bad_pid in (30, 40):
            with self.assertRaises(ValueError):
                MOD["verify_session_ancestor"](self.host, proc=proc, start_pid=bad_pid)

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
        self.assertEqual(env["PRESSURE_VESSEL_FILESYSTEMS_RW"], str(self.host / "play-evidence"))
        self.assertIn("/usr/games", env["PATH"].split(":"))

    def test_pdeathsig_kills_child_when_parent_sigkilled(self):
        # Verify SETPRIV_PDEATH prevents orphaned gamescope/link-host children on parent SIGKILL.
        ready_file = self.host / "child.ready"
        ready_tmp = self.host / "child.ready.tmp"
        child_code = (
            "import os, pathlib, time; "
            f"tmp = pathlib.Path({str(ready_tmp)!r}); "
            "tmp.write_text(str(os.getpid())); "
            f"tmp.replace({str(ready_file)!r}); "
            "time.sleep(30)"
        )
        parent_code = (
            "import runpy, subprocess, sys, time; "
            f"m = runpy.run_path({str(SCRIPT)!r}); "
            f"subprocess.Popen([*m['SETPRIV_PDEATH'], sys.executable, '-c', {child_code!r}]); "
            "time.sleep(30)"
        )
        parent = subprocess.Popen([sys.executable, "-c", parent_code])
        child_pidfd = None
        try:
            deadline = time.monotonic() + 8.0
            while time.monotonic() < deadline and not ready_file.is_file():
                self.assertIsNone(parent.poll(), "parent exited before child armed PDEATHSIG")
                time.sleep(0.02)
            self.assertTrue(ready_file.is_file(), "child did not signal post-setpriv readiness")
            child_pid = int(ready_file.read_text().strip())
            self.assertTrue(Path(f"/proc/{child_pid}").exists())
            if hasattr(os, "pidfd_open") and hasattr(signal, "pidfd_send_signal"):
                with suppress(OSError):
                    child_pidfd = os.pidfd_open(child_pid, 0)
            parent.kill()
            parent.wait(timeout=4)
            deadline = time.monotonic() + 4.0
            while time.monotonic() < deadline and Path(f"/proc/{child_pid}").exists():
                time.sleep(0.02)
            self.assertFalse(Path(f"/proc/{child_pid}").exists())
        finally:
            if parent.poll() is None:
                parent.kill()
                parent.wait(timeout=4)
            if child_pidfd is not None:
                try:
                    with suppress(OSError):
                        signal.pidfd_send_signal(child_pidfd, signal.SIGKILL)
                finally:
                    os.close(child_pidfd)

    def test_write_private_refuses_existing_and_sets_0600(self):
        target = self.host / ".game-session-screen"
        MOD["write_private"](target, ":2 gamescope-0 123\n")
        self.assertEqual(stat.S_IMODE(target.lstat().st_mode), 0o600)
        self.assertEqual(target.read_text(), ":2 gamescope-0 123\n")
        with self.assertRaises(ValueError):
            MOD["write_private"](target, ":3 gamescope-1 124\n")

    def test_launch_during_peer_shutdown_checks_until_verified_absent(self):
        front = MOD["FRONT"]
        launch_peer = front["launch_peer"]
        states = iter([True, True, False])
        with (
            patch.dict(
                launch_peer.__globals__, copy2_active=lambda: next(states), unit_state=lambda: (3, "deactivating")
            ),
            patch.object(time, "sleep") as pause,
        ):
            self.assertEqual(launch_peer(self.home), (None, None))
            self.assertEqual(pause.call_count, 2)
        with (
            patch.dict(launch_peer.__globals__, copy2_active=lambda: True, unit_state=lambda: (3, "deactivating")),
            patch.object(time, "monotonic", side_effect=[10, 40]),
        ):
            self.assertRaisesRegex(front["Blocked"], "transition timed out", launch_peer, self.home)

    def test_only_launcher_waits_and_new_screen_must_be_valid(self):
        front = MOD["FRONT"]
        launch_peer = front["launch_peer"]
        target = self.home / front["COPY2_ENV"]
        target.parent.mkdir(exist_ok=True)
        with (
            patch.dict(launch_peer.__globals__, copy2_active=lambda: True, unit_state=lambda: (3, "activating")),
            patch.object(time, "sleep") as pause,
        ):
            self.assertRaises(front["Blocked"], front["copy2_screen"], self.home)
            pause.assert_not_called()
            pause.side_effect = lambda _: target.write_text(":7 gamescope-5\n")
            self.assertEqual(launch_peer(self.home), (":7", "gamescope-5"))
            target.write_text("broken")
            self.assertRaises(front["Blocked"], launch_peer, self.home)
            pause.assert_called_once()

    def test_screen_exec_rejects_visible_copy2_and_malformed_env(self):
        (self.home / "setup").mkdir()
        gw2 = self.home / "setup/gw-second.env"
        cases = [
            (":3 gamescope-1\n", {"DISPLAY": ":0", "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-0"}),
            (":3 gamescope-1\n", {"DISPLAY": ":1", "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-0"}),
            (":3 gamescope-1\n", {"DISPLAY": ":3", "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-0"}),
            (":3 gamescope-1\n", {"DISPLAY": ":2", "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-1"}),
            (":3 gamescope-1\n", {"DISPLAY": ":2", "GAMESCOPE_WAYLAND_DISPLAY": "wayland-0"}),
            ("DISPLAY=:3\n", {"DISPLAY": ":2", "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-0"}),
            ("", {"DISPLAY": ":2", "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-0"}),
        ]
        with (
            ExitStack() as stack,
            patch.dict(MOD["run_screen_exec"].__globals__, verify_session_ancestor=lambda _h: None),
            patch.dict(MOD["FRONT"]["copy2_screen"].__globals__, copy2_active=lambda: True),
        ):
            self.hold_session_locks(stack)
            for gw2_body, env in cases:
                gw2.write_text(gw2_body)
                with (
                    patch.object(Path, "home", return_value=self.home),
                    patch.dict(os.environ, env, clear=True),
                    self.assertRaises((ValueError, MOD["FRONT"]["Blocked"])),
                ):
                    MOD["run_screen_exec"](self.host)

    def test_screen_exec_publishes_screen_and_avoids_client_argv_self_match(self):
        recorded = {}

        def fake_execv(exe, argv):
            recorded["exe"] = exe
            recorded["argv"] = argv
            raise SystemExit(0)

        (self.home / "setup").mkdir()
        (self.home / "setup/gw-second.env").write_text(":2 gamescope-0\n")
        env = {"DISPLAY": ":2", "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-0"}
        with (
            ExitStack() as stack,
            patch.object(Path, "home", return_value=self.home),
            patch.dict(os.environ, env, clear=True),
            patch.dict(MOD["run_screen_exec"].__globals__, verify_session_ancestor=lambda _h: None),
            patch.dict(MOD["FRONT"]["copy2_screen"].__globals__, copy2_active=lambda: False),
            patch.dict(MOD["FRONT"], query_gamescope_pid=lambda _d: "4242"),
            patch.object(os, "execv", side_effect=fake_execv),
            self.assertRaises(SystemExit),
        ):
            self.hold_session_locks(stack)
            MOD["run_screen_exec"](self.host)
        screen_path = self.host / ".game-session-screen"
        self.assertEqual(screen_path.read_text(), ":2 gamescope-0 4242\n")
        self.assertEqual(stat.S_IMODE(screen_path.lstat().st_mode), 0o600)
        self.assertEqual(recorded["exe"], "/usr/bin/bwrap")
        self.assertIn("--die-with-parent", recorded["argv"])
        self.assertIn("--unshare-net", recorded["argv"])
        self.assertEqual(recorded["argv"][-2:], ["link-inner", str(self.host)])
        # Neither bwrap nor link-inner argv may match game-session's $client pgrep pattern.
        client_re = re.compile(r"Client(Launcher)?G64\.exe|InstanceServerG64\.exe")
        self.assertIsNone(client_re.search(" ".join(recorded["argv"])))
        self.assertNotIn("--bind", recorded["argv"])

    def test_link_inner_resolves_launcher_internally(self):
        self.addCleanup(os.chdir, os.getcwd())
        self.addCleanup(signal.signal, signal.SIGTERM, signal.getsignal(signal.SIGTERM))
        self.addCleanup(signal.signal, signal.SIGINT, signal.getsignal(signal.SIGINT))
        spawned = {}

        class FakeProc:
            def poll(self):
                return 0

            def terminate(self):
                pass

            def wait(self, timeout=None):
                return 0

        def fake_popen(cmd, **_kwargs):
            spawned["cmd"] = cmd
            spawned["cwd"] = Path.cwd()
            os.kill(os.getpid(), signal.SIGTERM)
            return FakeProc()

        inner_port = self._free_port()
        with (
            ExitStack() as stack,
            patch.object(Path, "home", return_value=self.home),
            patch.dict(MOD["run_link_inner"].__globals__, verify_session_ancestor=lambda _h: None),
            patch.object(subprocess, "Popen", side_effect=fake_popen),
        ):
            self.hold_session_locks(stack)
            rc = MOD["run_link_inner"](self.host, port=inner_port)
        self.assertEqual(rc, 0)
        self.assertEqual(spawned["cwd"], self.install)
        self.assertEqual(spawned["cmd"][:4], list(MOD["SETPRIV_PDEATH"]))
        self.assertIn("waitforexitandrun", spawned["cmd"])
        self.assertIn(str(self.install / "ClientLauncherG64.exe"), spawned["cmd"])
        self.assertIn("CRASHSERVER=disabled", spawned["cmd"])
        # P216a captured a manual save through the profile guard with these flags.
        # P218a added a game-local override; the resulting saves bypassed capture.
        self.assertNotIn("DISABLE_CLOUD_SAVES", spawned["cmd"])
        self.assertEqual(
            spawned["cmd"][4:],
            [
                str(self.steam / "steamapps/common/Proton - Experimental/proton"),
                "waitforexitandrun",
                str(self.install / "ClientLauncherG64.exe"),
                "DUMP_MINI",
                "IGNOREASSERTS",
                "CRASHSERVER=disabled",
            ],
        )

    def _start_echo_server(self):
        echo_sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        echo_sock.bind(("127.0.0.1", 0))
        echo_port = echo_sock.getsockname()[1]
        echo_sock.listen(4)

        def echo_worker():
            try:
                conn, _ = echo_sock.accept()
                with conn:
                    conn.sendall(b"ack:" + conn.recv(64))
            except OSError:
                pass

        threading.Thread(target=echo_worker, daemon=True).start()
        return echo_sock, echo_port

    def _free_port(self):
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as probe:
            probe.bind(("127.0.0.1", 0))
            return probe.getsockname()[1]

    def _wait_net_tokens(self, proc, net_file, expected=3, timeout=4.0):
        deadline = time.monotonic() + timeout
        tokens = []
        while time.monotonic() < deadline:
            self.assertIsNone(proc.poll(), "link-inner exited before publishing net anchor")
            if net_file.is_file():
                tokens = net_file.read_text().split()
                if len(tokens) == expected:
                    return tokens
            time.sleep(0.05)
        return tokens

    def test_steam_link_roundtrip_and_inner_publishes_3_token_anchor(self):
        echo_sock, echo_port = self._start_echo_server()
        unix_sock = self.host / ".game-session-steam.sock"
        net_file = self.host / ".game-session-net"
        inner_port = self._free_port()
        with ExitStack() as stack:
            self.hold_session_locks(stack)
            boot = (
                "import pathlib, runpy, sys; from unittest.mock import patch; "
                f"m = runpy.run_path({str(SCRIPT)!r}); "
                "patch.dict(m['require_guarded_session'].__globals__, "
                "verify_session_ancestor=lambda _h: None).start(); "
                "mode, host, port = sys.argv[1], pathlib.Path(sys.argv[2]), int(sys.argv[3]); "
                "rc = m['run_link_host'](host, port=port) if mode == 'host' else "
                "m['run_link_inner'](host, port=port, child_cmd=[sys.executable, '-c', 'pass']); "
                "sys.exit(rc)"
            )
            host_proc = subprocess.Popen([sys.executable, "-c", boot, "host", str(self.host), str(echo_port)])
            inner_proc = None
            try:
                deadline = time.monotonic() + 4.0
                while time.monotonic() < deadline and not unix_sock.is_socket():
                    self.assertIsNone(host_proc.poll(), "link-host exited before creating unix socket")
                    time.sleep(0.05)
                self.assertTrue(unix_sock.is_socket())
                self.assertEqual(stat.S_IMODE(unix_sock.lstat().st_mode), 0o600)
                inner_proc = subprocess.Popen([sys.executable, "-c", boot, "inner", str(self.host), str(inner_port)])
                tokens = self._wait_net_tokens(inner_proc, net_file)
                self.assertEqual(len(tokens), 3)
                self.assertEqual(int(tokens[0]), inner_proc.pid)
                self.assertEqual(stat.S_IMODE(net_file.lstat().st_mode), 0o600)
                with socket.create_connection(("127.0.0.1", inner_port), timeout=2) as client:
                    client.sendall(b"ping")
                    self.assertEqual(client.recv(64), b"ack:ping")
                time.sleep(0.2)
                self.assertIsNone(inner_proc.poll())
                inner_proc.send_signal(signal.SIGTERM)
                self.assertEqual(inner_proc.wait(timeout=4), 0)
            finally:
                echo_sock.close()
                for proc in (inner_proc, host_proc):
                    if proc and proc.poll() is None:
                        proc.terminate()
                        proc.wait(timeout=4)

    def test_only_parent_diagnostic_uses_the_session_sink(self):
        with patch.object(os, "write") as write:
            MOD["diagnostic"]("screen-exec", ValueError("private-child"))
            write.assert_not_called()
            MOD["diagnostic"]("launch", ValueError("private-parent"))
            write.assert_called_once_with(3, b"isolate launch: guard refused\n")
            write.side_effect = BrokenPipeError
            MOD["diagnostic"]("launch", None)
        session = SCRIPT.with_name("game-session").read_text()
        self.assertIn('"$D/game-isolate" launch "$D" 3>&1 >/dev/null 2>&1 &', session)

    def test_wait_socket_and_run_launch_stop_before_spawning_gamescope(self):
        sock_path = self.host / ".game-session-steam.sock"
        stop = threading.Event()
        stop.set()
        fake_link = type("FakeProc", (), {"poll": lambda _self: None})()
        self.assertFalse(MOD["wait_socket"](sock_path, fake_link, stop))

        spawned = []
        handlers = {}

        class FakeProc:
            def __init__(self, cmd, **_kwargs):
                spawned.append((cmd, _kwargs))
                self.terminated = False

            def poll(self):
                return 0 if self.terminated else None

            def terminate(self):
                self.terminated = True

            def wait(self, timeout=None):
                return 0

        def fake_wait(_sock, _proc, ev=None):
            handlers[signal.SIGTERM](signal.SIGTERM, None)
            return ev is None or not ev.is_set()

        fake_paths = (
            self.install,
            self.steam,
            self.steam / "steamapps/common/Proton - Experimental/proton",
            self.steam / "steamapps/compatdata/2109370",
            self.install / "ClientLauncherG64.exe",
        )
        with (
            patch.dict(
                MOD["run_launch"].__globals__,
                require_guarded_session=lambda _h: None,
                resolve_paths=lambda _h, _home: fake_paths,
                wait_socket=fake_wait,
            ),
            patch("os.setpgrp"),
            patch("subprocess.Popen", FakeProc),
            patch("signal.signal", side_effect=lambda sig, fn: handlers.__setitem__(sig, fn)),
        ):
            rc = MOD["run_launch"](self.host)
        self.assertEqual(rc, 0)
        self.assertEqual(len(spawned), 1)
        self.assertIn("link-host", spawned[0][0])
        self.assertEqual(spawned[0][1], dict.fromkeys(("stdin", "stdout", "stderr"), subprocess.DEVNULL))


load_tests = registered(IsolateTest)
