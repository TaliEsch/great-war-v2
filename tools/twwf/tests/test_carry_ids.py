"""Check both sides of Step 4 admission without invoking the runner, a game, or its extension."""

import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from tools.runner import carry_ids as ids
from tools.twwf.tests import registered

SHELL = """set -eu
D=$1; run=$1/play-evidence/$2; evidence=$1/play-evidence; mode=$3; name=$4
if [[ -n $name ]]; then [[ $name =~ ^P108-[A-Z0-9-]{1,32}$ ]] || exit 2; fi
if true; then [[ ${run##*/} =~ ^P108[a-z]?$ ]] || exit 2; fi
"""
CALLER = (
    're.fullmatch("P108[a-z]?", run.name) and '
    '(not argv[5] or re.fullmatch(rb"P108-[A-Z0-9-]{1,32}", argv[5]) is not None)'
)


class CarryNames(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        with (
            patch.object(ids, "SESSION", ids.digest(SHELL.encode())),
            patch.object(ids, "EXTENSION", ids.digest(CALLER.encode())),
        ):
            script, code = ids.migrate(SHELL.encode(), CALLER.encode())
        self.script = script.decode()
        self.validator = compile(code, "synthetic-extension", "eval")
        self.assertIn(f'"{ids.RUN}"', code.decode())
        self.assertIn(f'rb"{ids.FIXTURE}"', code.decode())
        self.assertIn('if argv[5][:4] == run.name[:4].encode("ascii") else None', code.decode())

    def allowed(self, name, fixture=""):
        args = {"run": SimpleNamespace(name=name), "argv": [b""] * 5 + [fixture.encode()]}
        return bool(eval(self.validator, {"__builtins__": {}, "re": re}, args))

    def admission(self, run, fixture="", mode="test"):
        args = ["/bin/bash", "-c", self.script, "guard", self.root, run, "--carryover-" + mode, fixture]
        return subprocess.run(args, check=False, env={}, timeout=2).returncode

    def test_pins(self):
        with self.assertRaises(ValueError):
            ids.migrate(SHELL.encode(), CALLER.encode())
        for broken in ("", SHELL * 2):
            with self.assertRaises(ValueError):
                ids._pair(broken, CALLER)

    def test_runs(self):
        for name in ("P108", "P108z", "P109", "P109a", "P109z"):
            self.assertEqual(self.admission(name), 0)
            self.assertTrue(self.allowed(name))
            self.assertTrue(self.allowed(name, name[:4] + "-A-B"))
            self.assertRegex(name, re.compile(ids.RUN + r"\Z"))
            for mode in ("capture", "load"):
                self.assertEqual(self.admission(name, name[:4] + "-A-B", mode), 0)
        for name in ("P107", "P110", "P1090", "P109ZZ", "P109aa", "p109", "P109a\n", "P109a/.."):
            self.assertEqual(self.admission(name), 2)
            self.assertFalse(self.allowed(name))
            self.assertIsNone(re.fullmatch(ids.RUN, name))

    def test_fixtures(self):
        for suffix in ("", "a", "A/B", "*", "A\n", "Z" * 33):
            self.assertEqual(self.admission("P109", "P109-" + suffix, "capture"), 2)
            self.assertFalse(self.allowed("P109", "P109-" + suffix))
            self.assertIsNone(re.fullmatch(ids.FIXTURE, "P109-" + suffix))
        self.assertEqual(self.admission("P109z", "P109-" + "A" * 32, "load"), 0)
        self.assertTrue(self.allowed("P109z", "P109-" + "A" * 32))
        self.assertFalse(self.allowed("P109z", "P108-A"))
        self.assertFalse(self.allowed("P108", "P109-A"))
        self.assertEqual(self.admission("P109z", "P108-A", "load"), 2)
        self.assertEqual(self.admission("P108", "P109-A", "capture"), 2)

    def test_fixture_root(self):
        folder = self.root / "play-evidence/fixtures"
        folder.parent.mkdir()
        folder.symlink_to("missing")
        for mode in ("capture", "load"):
            self.assertEqual(self.admission("P109", "P109-B", mode), 2)

    def test_collisions(self):
        for rel in (
            ".step4-P109z",
            "play-evidence/P109z/loader",
            "play-evidence/fixtures/P109-B",
            "play-evidence/P109z/log",
            "play-evidence/P109z/engine.sha256",
            "play-evidence/P109z/engine.partial",
        ):
            p = self.root / rel
            p.parent.mkdir(parents=True, exist_ok=True)
            p.symlink_to("missing")
            self.assertEqual(self.admission("P109z", "P109-B", "capture"), 2)
            p.unlink()
            p.mkdir()
            self.assertEqual(self.admission("P109z", "P109-B", "capture"), 2)
            if rel == "play-evidence/fixtures/P109-B":
                self.assertEqual(self.admission("P109z", "P109-B", "load"), 0)
            p.rmdir()
        self.assertEqual(self.admission("P109z", "P109-B", "capture"), 0)


class RecoveryWindow(unittest.TestCase):
    archive = b"/kit/V2-TEST-recovery-0123456789ab.zip"
    pickup = b"--carryover-capture"
    resume = b"--carryover-load"
    fixture = b"P109-M3A"

    def setUp(self):
        self.env = {"re": re, "require": ids.require}
        exec(ids.WINDOW, {"__builtins__": {"len": len, "int": int}, **self.env}, self.env)
        self.shell = (
            "set -eu\nrun=$1; zip=$2; mode=$3; name=$4; minutes=$5; shift 2\n"
            + ids.ARGS
            + "\n"
            + ids.LIMIT
            + "\n  exit 2\nfi\n"
            + ids.BIND
        )

    def verify(self, run, mode, minutes, seconds=None, *, sources=(fixture, archive)):
        name, kit = sources
        result = subprocess.run(
            ["/bin/bash", "-c", self.shell, "test", run, kit, mode, name, minutes], check=False, env={}, timeout=2
        )
        self.assertEqual(result.returncode, 0 if seconds else 2)
        argv = [b"bash", b"session", b"--mod", kit, mode, name, minutes, b""]
        args = (4, SimpleNamespace(name=run), argv)
        if seconds:
            self.assertEqual(self.env["watch_seconds"](*args), seconds)
        else:
            with self.assertRaises(ValueError):
                self.env["watch_seconds"](*args)

    def test_deadline(self):
        for suffix in "opq":
            self.verify("P109" + suffix, self.pickup, b"75", 5700)
        for suffix in "rstuvw":
            self.verify("P109" + suffix, self.resume, b"60", 4800)
        for prior in range(4):
            self.assertEqual(self.env["watch_seconds"](prior, None, []), 2100)
        for run, mode, window in (("P109o", self.pickup, b"75"), ("P109r", self.resume, b"60")):
            for minutes in (b"0", b"30", b"45", b"075", b"76", b"900", b"60" if window == b"75" else b"75"):
                self.verify(run, mode, minutes)
            for invalid in ("P108o", "P109n", "P109x", "P109", run + "\n"):
                self.verify(invalid, mode, window)
            self.verify("P109r" if mode == self.pickup else "P109o", mode, window)
            for wrong in (b"--save-fixture", b"--carryover-test", b"--carryover-check"):
                self.verify(run, wrong, window)
            for wrong_name in (b"P108-M3A", b"P109-M3A/", b"P109-A", b""):
                self.verify(run, mode, window, sources=(wrong_name, self.archive))
            for other in (
                self.archive + b".zip",
                self.archive.replace(b"recovery", b"c3"),
                self.archive.replace(b"b.", b"Z."),
            ):
                self.verify(run, mode, window, sources=(self.fixture, other))

    def test_migration_boundaries(self):
        with self.assertRaises(ValueError):
            ids.recovery(SHELL.encode(), CALLER.encode())
        with self.assertRaises(ValueError):
            ids._recovery_watch(CALLER)
        with self.assertRaises(ValueError):
            ids._recovery_shell(SHELL)


load_tests = registered(CarryNames, RecoveryWindow)
