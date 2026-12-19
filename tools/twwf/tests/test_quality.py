"""Formatter commits must be repeatable and confined to clean, tracked inputs."""

import fcntl
import os
import shutil
import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from tools.twwf.tests import registered

LINT = Path(__file__).resolve().parents[2] / "lint"
STUB = """#!/bin/bash
set -eu
if [[ $1 == --version ]]; then echo '@VERSION@'; exit 0; fi
if [[ $1 == check ]]; then printf '%s\\n' "$*"; exit 0; fi
for arg do
    case "$arg" in
        ./*) if [[ " $* " == *' --check '* ]]; then
                 if grep -q '^raw$' "$arg"; then exit 1; fi
             else sed -i 's/^raw$/formatted/' "$arg"; fi ;;
    esac
done
"""
# clang-format verifies with --dry-run instead of --check.
C_STUB = STUB.replace("' --check '", "' --dry-run '")


class Formatting(unittest.TestCase):
    def setUp(self):
        """Do not inherit hooks, repository settings or the host tool environment."""
        self.root = Path(self.enterContext(TemporaryDirectory())).resolve()
        self.repo = self.root / "repo"
        self.repo.mkdir()
        self.env = {"PATH": os.defpath, "HOME": str(self.root), "GIT_CONFIG_NOSYSTEM": "1"}
        self.lint = self.repo / "tools/lint"
        self.lint.mkdir(parents=True)
        for name in ("preflight", "quality"):
            shutil.copy(LINT / name, self.lint)
        for name in ("ruff.toml", "stylua.toml", ".clang-format", "field.lua", "script.py", "hook.cpp"):
            (self.repo / name).write_text("raw\n")
        self.control = self.lint / "c-controls/format.cpp"
        self.control.parent.mkdir()
        self.control.write_text("raw\n")
        self.command = self.repo / "helper with spaces"
        self.command.write_text("#!/usr/bin/env python3 -I\nraw\n")
        self.bin = self.root / "checks/bin"
        self.bin.mkdir(parents=True)
        for version in ("ruff 0.14.10", "stylua 2.7.0", "clang-format version 23.1.8"):
            exe = self.bin / version.split()[0]
            exe.write_text((C_STUB if exe.name == "clang-format" else STUB).replace("@VERSION@", version))
            exe.chmod(0o700)
        self.invoke("git", "init", "-b", "master", self.repo)
        self.invoke("git", "config", "user.name", "Offline")
        self.invoke("git", "config", "user.email", "test@example.invalid")
        self.invoke("git", "config", "diff.noprefix", "true")
        self.invoke("git", "add", "--all")
        self.invoke("git", "commit", "-m", "base")
        self.invoke("git", "switch", "-c", "w/test")
        self.env["TWWF_CHECK_ENV"] = os.path.relpath(self.bin.parent, self.lint)

    def invoke(self, *args, success=True):
        """Run in the fixture subdirectory so relative paths need resolving."""
        result = subprocess.run(
            args, cwd=self.lint, env=self.env, capture_output=True, text=True, check=False, timeout=15
        )
        self.assertEqual(result.returncode == 0, success, result.stderr)
        return result.stdout.strip()

    def test_commit_once(self):
        other = self.repo / "untracked.py"
        other.write_text("raw\n")
        for _ in range(2):
            self.invoke("./preflight", "w/test")
        self.assertEqual(self.invoke("git", "log", "--format=%s", "master.."), "style: format")
        for path in (self.command, self.repo / "field.lua", self.repo / "script.py", self.repo / "hook.cpp"):
            self.assertTrue(path.read_text().endswith("formatted\n"))
        self.assertEqual(other.read_text(), "raw\n")
        self.assertEqual(self.control.read_text(), "raw\n")
        self.assertEqual((self.repo / "ruff.toml").read_text(), "raw\n")

    def test_refuse_dirty_and_linked(self):
        self.command.write_text("user edit\n")
        self.invoke("./preflight", "w/test", success=False)
        self.assertEqual(self.command.read_text(), "user edit\n")
        self.invoke("git", "add", "-u", "../..")
        self.invoke("./preflight", "w/test", success=False)
        (self.repo / "link.py").symlink_to(self.command)
        self.invoke("git", "add", "../../link.py")
        self.invoke("git", "commit", "-m", "linked")
        self.invoke("./preflight", "w/test", success=False)
        self.assertEqual(self.command.read_text(), "user edit\n")

    def test_ruff_is_independent(self):
        (self.bin / "stylua").unlink()
        shared = self.repo / "tools"
        public = [
            "maps/drive.py",
            "maps/isolate.py",
            "maps/mapformat/reader.py",
            "maps/mapio.py",
            "maps/screen.py",
            "maps/variant.py",
            "twwf/api.py",
            "twwf/child/public.py",
        ]
        files = [*public, "maps/tests/test_reader.py", "twwf/tests/example.py", "twwf/harnesses/local.py"]
        for name in files:
            path = shared / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("raw\n")
        self.invoke("git", "add", "../twwf", "../maps")
        output = self.invoke("./quality", "ruff")
        checks = [line for line in output.splitlines() if line.startswith("check ")]
        self.assertEqual(len(checks), 2)
        self.assertIn("--select D101,D102,D103,D106,D107", checks[1])
        self.assertIn("--ignore-noqa", checks[1])
        self.assertEqual(checks[1].split(" -- ")[1].split(), [f"./tools/{name}" for name in public])
        for name in files:
            self.assertIn(f"./tools/{name}", checks[0])
            self.assertEqual((shared / name).read_text(), "raw\n")
        self.assertEqual((self.repo / "script.py").read_text(), "raw\n")
        self.assertTrue(self.command.read_text().endswith("raw\n"))
        self.invoke("./quality", "check", success=False)

    def test_refuse_installer_before_download(self):
        """Use the real guards with the installer truncated before any download."""
        guard = (LINT / "install-lua").read_text().split("scratch=$(mktemp", 1)[0]
        self.assertNotIn("curl ", guard)
        (self.root / "guard").write_text(guard + "\nexit 0\n")
        directory = self.bin.parent
        directory.chmod(0o700)
        alias = self.root / "alias"
        alias.symlink_to(directory)
        self.invoke("bash", self.root / "guard", alias, success=False)
        (self.bin / "stylua").unlink()
        self.invoke("bash", self.root / "guard", directory)
        handle = os.open(directory, os.O_RDONLY)
        try:
            fcntl.flock(handle, fcntl.LOCK_EX)
            self.invoke("bash", self.root / "guard", directory, success=False)
        finally:
            os.close(handle)
        (self.bin / "stylua").touch()
        self.invoke("bash", self.root / "guard", directory, success=False)
        (self.bin / "stylua").unlink()
        directory.chmod(0o755)
        self.invoke("bash", self.root / "guard", directory, success=False)


load_tests = registered(Formatting)
