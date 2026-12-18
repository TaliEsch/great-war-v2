"""Synthetic engine logs in a private fake home. Never access a real game."""

import hashlib
import os
import runpy
import subprocess
import tempfile
import unittest
from pathlib import Path

from tools.twwf.tests import registered

HELPER = Path(__file__).resolve().parents[2] / "runner/game-logs"
ENGINE = runpy.run_path(str(HELPER))
START = "1767225600000000000"  # 2026-01-01 UTC
EARLY = b"[0x000000fe]:12-31-2025 23:59:59,999|  "
NOW = b"[0x000000af] 01-01-2026 00:00:00,000|    "
OPEN = b"LuaScriptClass::Internal_Open_File -- name="
BASE = rb"DATA\SCRIPTS\\LUAVERSIONS\CURRENT\LUA\AI\TGWAI.LUA"
MOD = rb"C:\private\Mods\V2_TEST\DATA\LUAVERSIONS\CURRENT\LUA\AI\V2_TESTSilent.LUA"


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

    def capture(self, *args):
        return subprocess.run(
            [HELPER, self.run_dir, START, *args],
            env={"HOME": str(self.home)},
            capture_output=True,
            text=True,
            timeout=5,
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
