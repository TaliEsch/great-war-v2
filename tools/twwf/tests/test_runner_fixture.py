"""Exercise the staged fixture command only against disposable synthetic roots."""

import hashlib
import os
import stat
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

from tools.twwf import package
from tools.twwf.tests import registered

COMMAND = Path(__file__).resolve().parents[2] / "runner/game-fixture"
NAME = "DF-1916-05-19-32"
SLOT = "fake-private-slot.sav"
DATA = b"only synthetic data\x00\xff"
BUILD = '  "buildid"\t\t"123"\r\n'


def kit(path, *, root="V2_TEST", more=(), mode=0o100600, state=True):
    """Dummy finish_archive shape. No real mod files or install validation."""
    members = [
        "INSTALL.md",
        "REVISION.txt",
        "SHA256SUMS",
        *[root + "/TheGreatWar_Mod." + ext for ext in ("xml", "jpg")],
        *[root + "/Data/XML/" + name + ".xml" for name in ("ModConfig", "V2_FrontAge", "V2_FrontLeaves")],
        *[
            root + "/Data/luaversions/current/lua/MapScripts/V2_" + name + ".lua"
            for name in ("Front", "FrontA", "FrontB", "TESTFinish", "TESTState")
        ],
        *more,
    ]
    with zipfile.ZipFile(path, "w") as archive:
        for name in members:
            if not state and name.endswith("/V2_TESTState.lua"):
                continue
            item = zipfile.ZipInfo(name)
            item.external_attr = mode << 16
            archive.writestr(item, b"synthetic")


class GuardedFixture(unittest.TestCase):
    def setUp(self):
        self.addCleanup(os.umask, os.umask(0o077))
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.user = self.root / "sandbox"
        self.slots = self.user / "remote/save_game"
        self.slots.mkdir(parents=True, mode=0o700)
        self.save = self.slots / SLOT
        self.save.write_bytes(DATA)
        self.snapshot = self.root / "before"
        self.snapshot.mkdir(mode=0o700)
        self.marker = self.root / "before.ok"
        self.marker.touch()
        self.store = self.root / "fixtures"
        self.fixture = self.store / NAME
        self.meta = self.fixture / "meta.txt"
        self.copy = self.fixture / SLOT
        self.acf = self.root / "game.acf"
        self.acf.write_text(BUILD)
        self.archive = self.root / "private.zip"
        kit(self.archive)
        self.env = dict(
            TWWF_GUARDED_RUN="1",
            TWWF_GUARD_U=self.user,
            TWWF_GUARD_S=self.snapshot,
            TWWF_FIXTURES=self.store,
            TWWF_ACF=self.acf,
        )

    def call(self, mode, expected=3, *, name=NAME, env=None, inject=""):
        """No runner, inherited environment, shell commands or external dependencies."""
        cmd = [COMMAND]
        if inject:
            cmd = [
                "/usr/bin/python3",
                "-I",
                "-c",
                "import os, runpy, sys\nsys.argv.pop(0)\n"
                + inject
                + '\nrunpy.run_path(sys.argv[0], run_name="__main__")',
                COMMAND,
            ]
        proc = subprocess.run(
            [*cmd, mode, name, self.archive],
            check=False,
            cwd=self.root,
            env=self.env if env is None else env,
            capture_output=True,
            text=True,
            timeout=60,
        )
        output = proc.stdout + proc.stderr
        self.assertEqual(proc.returncode, expected, output)
        for private in (SLOT, NAME, str(self.root), "Traceback"):
            self.assertNotIn(private, output)

    def capture(self):
        self.call("capture", 0)
        self.save.unlink()

    def retained(self):
        self.call("capture", 0)
        self.previous = self.snapshot / "remote/save_game" / self.save.name
        self.previous.parent.mkdir(parents=True)
        self.previous.write_bytes(DATA)
        self.listing = self.root / "kept-saves.txt"
        self.listing.write_text(f"previous\n{NAME}\n")

    def test_listed_slot_verified_without_writes(self):
        self.retained()
        files = [self.save, self.previous, self.marker, self.meta, self.copy, self.listing]
        before = [p.stat().st_ctime_ns for p in files]
        self.call("verify", 0)
        self.assertEqual([p.stat().st_ctime_ns for p in files], before)
        self.assertEqual(list(self.slots.iterdir()), [self.save])
        self.assertEqual(self.save.read_bytes(), DATA)
        self.save.unlink()
        self.call("verify")
        self.assertFalse(self.save.exists())

    def test_verify_requires_an_unambiguous_opt_in(self):
        self.retained()
        for raw in (
            b"",
            b"other\n",
            NAME.lower().encode() + b"\n",
            f"{NAME}\n{NAME.lower()}\n".encode(),
            f"{NAME}\n../other\n".encode(),
            b"\xff\n",
            NAME.encode(),
            b"a\n" * 33000,
        ):
            self.listing.write_bytes(raw)
            self.call("verify")
        self.listing.write_text(NAME + "\n")
        self.listing.chmod(0o660)
        self.call("verify")
        other = self.listing.with_name("alias")
        self.listing.rename(other)
        self.call("verify")
        other.chmod(0o600)
        self.listing.symlink_to(other)
        self.call("verify")

    def test_verify_checks_both_slots_and_seal(self):
        self.retained()
        for path in (self.previous, self.save, self.copy):
            path.write_bytes(b"changed")
            self.call("verify")
            path.unlink()
            self.call("verify")
            self.assertFalse(path.exists())
            path.symlink_to(self.meta)
            self.call("verify")
            path.unlink()
            path.write_bytes(DATA)
            alias = path.with_name(SLOT.upper() + ". ")
            alias.write_bytes(DATA)
            self.call("verify")
            alias.unlink()
        self.call("verify", 0)

    def test_verify_rejects_autosave_even_when_listed(self):
        self.save = self.save.rename(self.slots / "only_aUtO.sav")
        self.retained()
        self.call("verify")

    def test_verify_still_requires_exact_receipt_and_run(self):
        self.retained()
        for file in (self.meta, self.acf, self.archive):
            original = file.read_bytes()
            file.write_bytes(original + b"!")
            if file == self.acf:
                file.write_text(BUILD.replace("123", "321"))
            self.call("verify")
            file.write_bytes(original)
        self.call("verify", env=self.env | {"TWWF_GUARDED_RUN": "0"})
        self.marker.unlink()
        self.call("verify")

    def test_committed_finish_archive_round_trip(self):
        """Keep the standalone guard in sync with the sealed TEST roster and modes."""
        revision = package.git("rev-parse", "HEAD").decode("ascii").strip()
        with tempfile.TemporaryDirectory(dir=package.ROOT) as tmp:
            work = Path(tmp).resolve()
            out = work / "build"
            out.mkdir()
            seen = []
            with patch.object(package, "WORK", work):
                relative, digest = package.finish_archive(
                    revision, out, winner="attacker", scale=1, validate=seen.append
                )
            self.assertEqual(seen, [out / "V2_TEST"])
            self.archive = work / relative
            self.capture()
            self.assertIn("test_zip_sha256=" + digest, self.meta.read_text().splitlines())
            self.call("import", 0)
            self.assertEqual(self.save.read_bytes(), DATA)

    def test_round_trip_legacy_receipt_and_manual_preference(self):
        settings = self.user / "remote/Player_settings_fake.bin"
        cache = self.user / "remotecache.vdf"
        for path in (settings, cache):
            path.write_bytes(b"unchanged")
        old = self.snapshot / "remote/save_game"
        old.mkdir(parents=True)
        (old / "existing.sav").write_bytes(b"before")
        (self.slots / "existing.sav").write_bytes(b"changed")
        for extra in ("x_AUTO.sav", "y_AUTO.sav"):
            (self.slots / extra).write_bytes(b"auto")
        self.capture()
        self.assertEqual(set(self.fixture.iterdir()), {self.copy, self.meta})
        for path in (self.store, self.fixture, self.copy, self.meta):
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o700 if path.is_dir() else 0o600)
        fields = self.meta.read_text().splitlines()
        self.assertRegex(fields[1], r"^created=\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$")
        self.assertEqual(
            fields,
            [
                "name=" + NAME,
                fields[1],
                "game_build=123",
                "test_zip_sha256=" + hashlib.sha256(self.archive.read_bytes()).hexdigest(),
                "save_path=remote/save_game/" + SLOT,
                "save_sha256=" + hashlib.sha256(DATA).hexdigest(),
            ],
        )
        self.call("import", 0)
        self.assertEqual(self.save.read_bytes(), DATA)
        self.assertEqual(stat.S_IMODE(self.save.stat().st_mode), 0o600)
        for path in (settings, cache):
            self.assertEqual(path.read_bytes(), b"unchanged")

    def test_retained_capture_requires_a_registrable_manual_save(self):
        keep = self.env | {"TWWF_KEEP_MANUAL": "1"}
        for name in ("only_AuTo.sav", "only_AUTO.SAV"):
            other = self.save.rename(self.slots / name)
            self.call("capture", env=keep)
            self.assertFalse(self.meta.parent.exists())
            other.rename(self.save)
        self.call("capture", 0, env=keep)
        self.assertTrue(self.meta.is_file())

    def test_single_auto_and_absent_save_directory(self):
        auto = self.slots / "new_AUTO.sav"
        self.save.rename(auto)
        self.call("capture", 0)
        auto.unlink()
        self.slots.rmdir()
        self.slots.parent.rmdir()
        self.call("import", 0)
        self.assertEqual(auto.read_bytes(), DATA)

    def test_no_new_or_multiple_candidates(self):
        old = self.snapshot / "remote/save_game"
        old.mkdir(parents=True)
        (old / SLOT.upper()).touch()
        self.call("capture")
        for name in ("a_AUTO", "b_AUTO", "a", "b"):
            (self.slots / (name + ".sav")).write_bytes(b"new")
            if name.startswith("b"):
                self.call("capture")
        self.assertFalse(self.fixture.exists())

    def test_guard_mandatory_on_both_paths(self):
        for key in self.env:
            self.call("capture", env={k: v for k, v in self.env.items() if k != key})
        self.call("capture", env=self.env | {"TWWF_GUARDED_RUN": "0"})
        self.call("capture", env=self.env | {"TWWF_FIXTURES": self.user / "nested"})
        self.call("capture", env=self.env | {"TWWF_GUARD_S": "before"})
        self.marker.unlink()
        self.call("capture")
        self.marker.touch()
        self.capture()
        self.marker.unlink()
        self.call("import")
        self.marker.symlink_to(self.copy)
        self.call("import")
        self.assertFalse(self.save.exists())

    def test_bad_arguments_build_and_shape(self):
        self.call("reset", 2)
        for name in ("../unsafe", "-flag", "a" * 49):
            self.call("capture", 2, name=name)
        for content in ("", BUILD * 2, BUILD.replace("123", "invalid")):
            self.acf.write_text(content)
            self.call("capture")
        self.acf.write_text(BUILD)
        self.archive.write_bytes(b"not a zip")
        self.call("capture")
        for options in (
            {"root": "V2"},
            {"state": False},
            {"mode": 0o120600},
            {"mode": 0o100644},
            {"more": ["V2/Data/other"]},
            {"more": ["V2_TEST/Data/../../outside"]},
        ):
            kit(self.archive, **options)
            self.call("capture")
        self.assertFalse(self.fixture.exists())

    def test_no_overwrite_or_snapshot_collision(self):
        self.capture()
        self.save.write_bytes(b"new bytes")
        self.call("capture")
        self.call("import")
        self.assertEqual(self.save.read_bytes(), b"new bytes")
        self.assertEqual(self.copy.read_bytes(), DATA)
        self.save.rename(self.slots / SLOT.upper())
        self.call("import")
        old = self.snapshot / "remote/save_game"
        old.mkdir(parents=True)
        (self.slots / SLOT.upper()).rename(old / SLOT)
        self.call("import")
        self.assertFalse(self.save.exists())

    def test_changed_binding_or_bytes(self):
        self.capture()
        self.acf.write_text(BUILD.replace("123", "456"))
        self.call("import")
        self.acf.write_text(BUILD)
        with zipfile.ZipFile(self.archive, "a") as z:
            members = z.namelist()
            z.comment = b"changed bytes, identical members"
        with zipfile.ZipFile(self.archive) as changed:
            self.assertEqual(changed.comment, b"changed bytes, identical members")
            self.assertEqual(changed.namelist(), members)
        self.call("import")
        kit(self.archive)
        self.copy.write_bytes(b"changed")
        self.call("import")
        self.assertFalse(self.save.exists())

    def test_malformed_or_extra_metadata(self):
        self.capture()
        meta = self.meta.read_text()
        for bad in (
            "x" * 2049,
            meta + "game_build=123\n",
            meta.replace(NAME, "other"),
            meta.replace(SLOT, "alias.sav"),
            meta.replace(SLOT, "../" + SLOT),
        ):
            self.meta.write_text(bad)
            self.call("import")
        self.meta.write_text(meta)
        (self.fixture / "second.sav").touch()
        self.call("import")
        self.assertFalse(self.save.exists())

    def test_non_private_or_redirected_inputs(self):
        self.capture()
        for path in (self.store, self.fixture, self.meta, self.copy):
            original = stat.S_IMODE(path.stat().st_mode)
            path.chmod(original | 0o004)
            self.call("import")
            path.chmod(original)
        for path in (
            self.store,
            self.fixture,
            self.meta,
            self.copy,
            self.user / "remote",
            self.snapshot,
            self.slots,
            self.acf,
            self.archive,
        ):
            moved = self.root / "moved"
            path.rename(moved)
            path.symlink_to(moved)
            self.call("import")
            path.unlink()
            moved.rename(path)
        self.save.symlink_to(self.root / "missing")
        self.call("import")
        self.assertTrue(self.save.is_symlink())
        self.assertFalse((self.root / "missing").exists())

    def test_redirected_empty_or_malformed_new_save(self):
        self.save.unlink()
        self.save.symlink_to(self.acf)
        self.call("capture")
        self.save.unlink()
        os.link(self.acf, self.save)
        self.call("capture")
        self.save.unlink()
        self.save.touch()
        self.call("capture")
        self.save.write_bytes(DATA)
        self.save.rename(self.slots / "bad\nname.sav")
        self.call("capture")
        self.assertEqual(list(self.store.iterdir()), [])

    def test_failed_flush_leaves_no_copy(self):
        failure = 'def fail(fd): raise OSError("synthetic failure")\nos.fsync = fail'
        self.call("capture", inject=failure)
        self.assertEqual(list(self.store.iterdir()), [])
        self.capture()
        self.call("import", inject=failure)
        self.assertEqual(list(self.slots.iterdir()), [])
        self.slots.rmdir()
        self.slots.parent.rmdir()
        self.call("import", inject=failure)
        self.assertFalse(self.slots.parent.exists())

    def test_lost_guard_or_changed_archive_before_publish(self):
        self.call("capture", inject='os.fsync = lambda fd: open("private.zip", "ab").write(b"!")')
        self.assertEqual(list(self.store.iterdir()), [])
        kit(self.archive)
        self.capture()
        self.call("import", inject='os.fsync = lambda fd: os.unlink("before.ok")')
        self.assertEqual(list(self.slots.iterdir()), [])

    def test_snapshot_alias_cannot_hide_old_slots(self):
        (self.snapshot / "REMOTE/save_game").mkdir(parents=True)
        (self.snapshot / "REMOTE/save_game" / SLOT).write_bytes(DATA)
        self.call("capture")
        self.assertFalse(self.fixture.exists())

    def test_publish_race_cannot_replace_even_an_empty_directory(self):
        race = """
import ctypes
rename = ctypes.CDLL(None).renameat2
class Race:
    @staticmethod
    def renameat2(src, tmp, dest, name, flags):
        rename.argtypes = Race.renameat2.argtypes
        rename.restype = Race.renameat2.restype
        if name.endswith(b'.sav'):
            os.close(os.open(name, os.O_CREAT | os.O_EXCL, 0o600, dir_fd=dest))
        else:
            os.mkdir(name, dir_fd=dest)
        return rename(src, tmp, dest, name, flags)
ctypes.CDLL = lambda *a, **kw: Race()
"""
        self.call("capture", inject=race)
        self.assertEqual(list(self.fixture.iterdir()), [])
        self.fixture.rmdir()
        self.capture()
        self.call("import", inject=race)
        self.assertEqual(self.save.read_bytes(), b"")
        self.assertEqual(list(self.slots.iterdir()), [self.save])


load_tests = registered(GuardedFixture)
