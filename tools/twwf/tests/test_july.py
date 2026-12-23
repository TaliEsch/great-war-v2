"""The June shortcut, fresh fallback and July reload never touch a live fixture."""

import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from tools.runner import carry_ids as ids
from tools.runner import july
from tools.twwf.tests import registered
from tools.twwf.tests.test_carry_ids import WINDOW_EXTENSION, WINDOW_SESSION

OLD = "P109-M3A"
NEW = "P132-M3B"
SLOT = "June.sav"
FIRST = b"June"
SECOND = b"July"
KIT = b"only the sealed kit"


class July(unittest.TestCase):
    def setUp(self):
        self.addCleanup(os.umask, os.umask(0o077))
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.host = Path(temp.name).resolve()
        self.ev = self.host / "play-evidence"
        self.store = self.ev / "fixtures"
        self.src = self.store / OLD
        self.dst = self.store / NEW
        self.src.mkdir(parents=True)
        self.user = self.host / "data/profile"
        self.slots = self.user / "remote/save_game"
        self.slots.mkdir(parents=True)
        self.june = self.slots / SLOT
        self.july = self.slots / "July.sav"
        self.before = self.host / ".game-session-snapshot"
        self.before.mkdir()
        self.proof = self.host / ".game-session-snapshot.ok"
        self.proof.touch()
        (self.host / ".game-run-active").touch()
        self.manifest = self.host / "data/build/manifest"
        self.manifest.parent.mkdir()
        self.manifest.write_text('"buildid" "17044257"\n')
        self.kit = self.host / july.ARCHIVE
        self.kit.write_bytes(KIT)
        self.pin = self.host / ".game-zip-sha256"
        self.pin.write_text(ids.digest(KIT) + "\n")
        self.pin.chmod(0o400)
        self.receipt = self.src / "meta.txt"
        self.receipt.write_text(
            f"name={OLD}\ncreated=2026-12-23T06:00:00Z\ngame_build=17044257\n"
            f"test_zip_sha256={july.JUNE_ZIP}\nsave_path=remote/save_game/{SLOT}\n"
            f"save_sha256={ids.digest(FIRST)}\n"
        )
        (self.src / SLOT).write_bytes(FIRST)
        self.exe = self.host / "game-fixture"
        self.session = self.host / "game-session"
        self.stage()

    def stage(self):
        roots = (
            f"U=${{TWWF_GUARD_U:-{self.user}}}\nS=${{TWWF_GUARD_S:-{self.host}/before}}\n"
            f"ACF=${{TWWF_ACF:-{self.manifest}}}\n"
        ).encode()
        # Call the generated admission guards before the synthetic session asks
        # for a fixture. No background processes, installer, guard or client.
        script = WINDOW_SESSION.replace(b"shift 3", b"shift 3; expected=" + ids.digest(KIT).encode())
        script += b"if [[ $mode == --save-fixture || $mode == --carryover-load ]]; then exit 0; fi\n"
        with (
            patch.object(ids, "SESSION", ids.digest(script)),
            patch.object(ids, "EXTENSION", ids.digest(WINDOW_EXTENSION)),
            patch.multiple(
                july,
                FIXTURE=ids.digest(roots),
                SEAL=ids.digest(KIT),
                JUNE_SAVE=ids.digest(FIRST),
                JUNE_META=ids.digest(self.receipt.read_bytes()),
            ),
        ):
            self.exe.write_bytes(july.fixture(roots))
            self.guard, extension = july.guards(script, WINDOW_EXTENSION)
        self.exe.chmod(0o500)
        self.session.write_text('#!/bin/bash\nset -eu\n"${0%/*}/game-fixture" "$op" "$id" "$2"\nexit 0\n')
        self.session.chmod(0o500)
        self.watch = dict(require=ids.require, re=re)
        exec(compile(extension, "test-july", "exec"), self.watch)

    def launch(self, run, mode, name, rc=3, *, minutes=None):
        flag, duration = july.window(run)
        log = self.ev / run / "runner.log"
        log.parent.mkdir(exist_ok=True)
        args = [self.session, "--mod", self.kit, flag, NEW, minutes or duration]
        with log.open("wb") as out:
            result = subprocess.run(
                args, check=False, env={"op": mode, "id": name}, stdout=out, stderr=subprocess.PIPE, timeout=4
            )
        self.assertEqual(result.returncode, rc, result.stderr)

    def test_pair(self):
        self.launch("P132a", "import", OLD, 0)
        self.assertEqual(self.june.read_bytes(), FIRST)
        self.launch("P132a", "import", OLD)
        (self.slots / "noise_AUTO.sav").write_bytes(SECOND)
        self.launch("P132a", "capture", NEW)
        self.july.write_bytes(SECOND)
        self.launch("P132a", "capture", NEW, 0)
        self.assertEqual({p.name for p in self.dst.iterdir()}, {"meta.txt", "July.sav"})
        self.assertIn(ids.digest(KIT), (self.dst / "meta.txt").read_text())
        self.launch("P132a", "capture", NEW)
        self.july.unlink()
        self.june.unlink()
        self.launch("P132g", "import", NEW, 0)
        self.assertEqual(self.july.read_bytes(), SECOND)
        self.assertFalse(self.june.exists())

    def test_fallback(self):
        self.launch("P132d", "import", OLD)
        self.launch("P132d", "import", NEW)
        self.july.write_bytes(SECOND)
        self.launch("P132a", "capture", NEW)
        self.launch("P132d", "capture", NEW, 0)
        self.july.unlink()
        (self.dst / "July.sav").write_bytes(FIRST)
        self.launch("P132g", "import", NEW)
        self.assertFalse(self.july.exists())

    def test_mutations(self):
        self.launch("P132c", "import", OLD, 0)
        self.july.write_bytes(SECOND)
        self.june.write_bytes(b"changed")
        self.launch("P132c", "capture", NEW)
        self.june.write_bytes(FIRST)
        self.july.write_bytes(FIRST)
        self.launch("P132c", "capture", NEW)
        self.july.write_bytes(SECOND)
        extra = self.slots / "june.SAV"
        extra.write_bytes(FIRST)
        self.launch("P132c", "capture", NEW)
        extra.rename(self.slots / "third.sav")
        self.launch("P132c", "capture", NEW)
        self.assertFalse(self.dst.exists())

    def test_source(self):
        self.launch("P132a", "import", NEW)
        self.launch("P132b", "import", OLD, minutes="105")
        self.launch("P132h", "import", OLD)
        for path in (self.kit, self.pin, self.manifest, self.receipt, self.src / SLOT, self.proof):
            original = path.read_bytes()
            path.chmod(0o600)
            path.write_bytes(b"wrong")
            self.launch("P132a", "import", OLD)
            path.write_bytes(original)
            self.pin.chmod(0o400)
        self.receipt.write_bytes(self.receipt.read_bytes().replace(b"06:", b"07:"))
        self.launch("P132a", "import", OLD)
        self.assertFalse(self.june.exists())

    def test_admission(self):
        for suffix in "abcdefghi":
            run = "P132" + suffix
            flag, minutes = july.window(run)
            for values in ((flag, NEW, minutes), (flag, OLD, minutes), (flag, NEW, b"60")):
                args = ["/bin/bash", "-c", self.guard, "test", self.host, run, self.kit, *values]
                denied = values != (flag, NEW, minutes)
                # Prefix only: test the shell admission up to the first fixture action.
                args[2] = self.guard.split(july.IMPORT.encode())[0]
                status = subprocess.run(args, env={}, check=False, timeout=2).returncode
                self.assertEqual(status, 2 if denied else 0)
                watch = self.watch["watch_seconds"]
                params = (
                    4,
                    SimpleNamespace(name=run),
                    [b"bash", b"session", b"--mod", os.fsencode(self.kit), *map(os.fsencode, values), b""],
                )
                if denied:
                    with self.assertRaises(ValueError):
                        watch(*params)
                else:
                    self.assertEqual(watch(*params), (int(minutes) + 20) * 60)
        with self.assertRaises(ValueError):
            july.fixture(b"other")
        with self.assertRaises(ValueError):
            july.window("P132j")


load_tests = registered(July)
