"""Synthetic engine logs in a private fake home. Never access a real game."""

import hashlib
import os
import runpy
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.twwf.tests import registered

HELPER = Path(__file__).resolve().parents[2] / "runner/game-logs"
ENGINE = runpy.run_path(str(HELPER))
START = "1767225600000000000"  # 2026-01-01 UTC
EARLY = b"[0x000000fe]:12-31-2025 23:59:59,999|  "
NOW = b"[0x000000af] 01-01-2026 00:00:00,000|    "
OPEN = b"LuaScriptClass::Internal_Open_File -- name="
BASE = rb"DATA\SCRIPTS\\LUAVERSIONS\CURRENT\LUA\AI\TGWAI.LUA"
MOD = rb"C:\private\Mods\V2_TEST\DATA\LUAVERSIONS\CURRENT\LUA\AI\V2_TESTSilent.LUA"


MARKERS = runpy.run_path(str(HELPER.with_name("game-markers")))
PAIR = (
    NOW
    + b"GameThreadClass::Do_Frame -- Advancing, TimeNow: 3, Frame: 2, Hits: 1, HitsSince: 1\r\n"
    + NOW
    + b"MainLoop::Render_Slow, example\r\n"
)


class GameLogs(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.source = self.home / "fixture/TheGreatWar/log"
        self.source.mkdir(parents=True)
        self.run_dir = self.home / "Tali/AI/GreatWar/play-evidence/P64b"
        self.run_dir.parent.mkdir(parents=True, mode=0o700)
        self.run_dir.mkdir(mode=0o700)
        self.pin = self.run_dir.parent.parent / ENGINE["SOURCE"]
        self.pin.write_text("fixture/TheGreatWar/log\n")
        self.pin.chmod(0o400)
        self.log = self.source / "InstanceLog_16000.txt.1"
        self.log.write_bytes(
            b"\r\n".join(
                (EARLY + OPEN + MOD + b", mode=rb", NOW + OPEN + BASE + b", mode=rb", NOW + OPEN + MOD + b", mode=r")
            )
        )

    def test_only_final_complete_current_frame_pair(self):
        stamp = ENGINE["stamp"](int(START))
        match = MARKERS["frame_pair"]
        self.assertTrue(match(b"head\n" + PAIR, stamp, stamp))
        for data in (
            PAIR[:-1],
            PAIR + b"p",
            PAIR + NOW + b"next\n",
            PAIR.replace(NOW, EARLY),
            PAIR.replace(b"Frame: 2", b"Frame: 3"),
            PAIR.replace(b"Slow", b"Fast"),
        ):
            self.assertFalse(match(data, stamp, stamp))
        self.assertFalse(match(PAIR, stamp, ENGINE["stamp"](int(START) - 1)))

    def test_marker_reads_only_regular_pinned_tail(self):
        path = self.source / "LogFile_0.txt"
        path.write_bytes(b"a" * 3000 + b"\n" + PAIR)
        sample = MARKERS["sample"]
        stamp = ENGINE["stamp"](int(START))
        with patch("time.time_ns", return_value=int(START)):
            self.assertTrue(sample(self.home, stamp)[-1].endswith(PAIR))
            os.link(path, self.home / "alias")
            self.assertIsNone(sample(self.home, stamp))
            path.unlink()
            path.symlink_to(self.home / "alias")
            with self.assertRaises(OSError):
                sample(self.home, stamp)

    def test_marker_requires_bound_session(self):
        host = self.run_dir.parent.parent
        log = self.run_dir / "runner.log"
        log.touch(mode=0o600)
        flags = host / ".game-run-active", host / ".game-session-snapshot.ok"
        for flag in flags:
            flag.touch()
        bound = MARKERS["bound"]
        parent = os.getppid()
        with (
            patch.dict(bound.__globals__, __file__=str(host / "game-markers")),
            patch("os.readlink", return_value=str(log)) as read,
            patch("os.fstat", side_effect=lambda _: log.stat()) as fd,
        ):
            self.assertTrue(bound(parent, self.home))
            self.assertFalse(bound(parent + 1, self.home))
            self.assertFalse(bound(parent, self.home / "wrong"))
            for path in (host / log.name, log.with_name("other"), log.parent.parent / "other" / log.name):
                read.return_value = str(path)
                self.assertFalse(bound(parent, self.home))
            read.return_value = str(log)
            log.chmod(0o644)
            self.assertFalse(bound(parent, self.home))
            log.chmod(0o600)
            fd.side_effect = lambda _: flags[0].stat()
            flags[0].chmod(0o600)
            self.assertFalse(bound(parent, self.home))
            fd.side_effect = lambda _: log.stat()
            for flag in flags:
                flag.unlink()
                flag.symlink_to(log)
                self.assertFalse(bound(parent, self.home))
                flag.unlink()
                flag.touch()
                self.assertTrue(bound(parent, self.home))

    def test_marker_resets_on_progress_or_read_failure_and_fires_once(self):
        startup = MARKERS["Startup"]
        with (
            patch.dict(startup.stalled.__globals__, bound=lambda *_: True),
            patch("pathlib.Path.home", return_value=self.home),
            patch("time.time_ns", return_value=int(START)),
            patch("time.monotonic", return_value=0) as clock,
        ):
            path = self.source / "LogFile_0.txt"
            watch = startup()
            path.write_bytes(PAIR)
            self.assertFalse(watch.stalled(1))
            clock.return_value = 29
            self.assertFalse(watch.stalled(1))
            path.write_bytes(PAIR + b"x")
            clock.return_value = 30
            self.assertFalse(watch.stalled(1))
            path.write_bytes(PAIR)
            self.assertFalse(watch.stalled(1))
            path.unlink()
            clock.return_value = 55
            self.assertFalse(watch.stalled(1))
            path.write_bytes(PAIR)
            self.assertFalse(watch.stalled(1))
            clock.return_value = 84
            self.assertFalse(watch.stalled(1))
            clock.return_value = 85
            self.assertTrue(watch.stalled(1))
            self.assertFalse(watch.stalled(1))
            next_client = startup()
            self.assertFalse(next_client.stalled(1))
            clock.return_value += MARKERS["WATCH_SECONDS"] + 1
            self.assertFalse(next_client.stalled(1))

    def capture(self, *args):
        return subprocess.run(
            [HELPER, self.run_dir, START, *args],
            env={"HOME": str(self.home)},
            capture_output=True,
            text=True,
            timeout=60,
            check=False,
        )

    def test_all_bytes_but_only_this_launch_in_summary(self):
        (self.source / "Other_0.txt").write_bytes(b"raw\x00\xff")
        (self.source / "Mod_Log_Client0.txt").write_bytes(
            NOW
            + b"Loading mod: V2_TEST silent at C:\\private\n"
            + NOW
            + b"Found file AI/V2_TESTSilent.lua in alternate location "
            + MOD
        )
        (self.source / "LogFile_0.txt").write_bytes(
            NOW + rb"Adding type file .\Data\XML\AI\AIDefaultPersonalities.xml."
        )
        for name in ("InstanceErrorLog_16000.txt", "InstanceServerErrorLog_Client0.txt"):
            (self.source / name).write_bytes(EARLY + b"Lua stale\n" + NOW + b"fault\r\nprivate.lua:99\n")
        result = self.capture()
        self.assertEqual(result.returncode, 0, result.stderr)
        for expected in (
            "mods (1): V2_TEST silent",
            "types (1): base/AIDEFAULTPERSONALITIES.XML",
            "open rb (1): base/TGWAI.LUA",
            "found (1): V2_TESTSILENT.LUA",
            "probe r (1): mod/V2_TESTSILENT.LUA",
            "Lua error lines (2)",
            "InstanceErrorLog_16000.txt:3",
        ):
            self.assertIn(expected, result.stdout)
        self.assertNotIn("private", result.stdout.lower())
        manifest = []
        for src in sorted(self.source.iterdir()):
            dest = self.run_dir / "log" / src.name
            self.assertEqual(dest.read_bytes(), src.read_bytes())
            self.assertEqual(dest.stat().st_mode & 0o777, 0o600)
            manifest.append(f"{hashlib.sha256(src.read_bytes()).hexdigest()}  log/{src.name}")
        self.assertEqual((self.run_dir / "engine.sha256").read_text().splitlines(), manifest)
        self.assertNotEqual(self.capture().returncode, 0)

    def test_mod_open_distinct_from_attempt(self):
        self.log.write_bytes(NOW + OPEN + MOD + b", mode=rb")
        self.assertIn("open rb (1): mod/V2_TESTSILENT.LUA", self.capture().stdout)

    def test_no_redirect_or_overwrite(self):
        other = self.home / "outside"
        other.write_bytes(b"unchanged")
        self.log.unlink()
        self.log.symlink_to(other)
        self.assertNotEqual(self.capture().returncode, 0)
        self.assertFalse((self.run_dir / "engine.sha256").exists())
        (self.run_dir / "engine.partial").unlink()
        (self.run_dir / "log").rmdir()
        self.log.unlink()
        os.link(other, self.log)
        self.assertNotEqual(self.capture().returncode, 0)
        self.assertEqual(other.read_bytes(), b"unchanged")

    def test_partial_capture_never_publishes_manifest(self):
        self.assertNotEqual(self.capture("extra").returncode, 0)
        self.assertFalse((self.run_dir / "log").exists())
        (self.source / "ZZZ.txt").symlink_to(self.log)
        self.assertNotEqual(self.capture().returncode, 0)
        self.assertIn(self.log.name, (self.run_dir / "engine.partial").read_text())
        self.assertFalse((self.run_dir / "engine.sha256").exists())

    def test_untrusted_pin(self):
        self.pin.chmod(0o600)
        self.assertNotEqual(self.capture().returncode, 0)
        for path in ("/fixture/TheGreatWar/log", "fixture/../fixture/TheGreatWar/log", "fixture/./TheGreatWar/log"):
            self.pin.chmod(0o600)
            self.pin.write_text(path + "\n")
            self.pin.chmod(0o400)
            self.assertNotEqual(self.capture().returncode, 0)
        self.assertFalse((self.run_dir / "log").exists())

    def test_redirected_parent(self):
        root = self.run_dir.parent
        saved = root.rename(root.with_name("saved"))
        root.symlink_to(saved)
        self.assertNotEqual(self.capture().returncode, 0)
        self.assertFalse((self.run_dir / "log").exists())


load_tests = registered(GameLogs)
