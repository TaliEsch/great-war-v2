"""Only the checked-out helper, disposable staging roots and offline ZIPs."""

import fcntl
import os
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile
from dataclasses import dataclass
from pathlib import Path
from unittest.mock import patch

from tools.twwf import package

HELPER = Path(__file__).resolve().parents[2] / "runner/real-game-mod"
REV = "a1" * 20
MAPS = package.LUA + "MapScripts/"
FRONT = MAPS + "V2_FrontA.lua"
STATE = b"\nrequire('MapScripts.V2_TESTState')\n"


def payload(root):
    names = {package.META, package.CONFIG, "TheGreatWar_Mod.jpg", *package.FRONT_INPUTS}
    if root == "V2":
        names.update((package.FIELDS, package.CSV))
        for stem, *_ in package.KITS.values():
            names.add(package.LUA + "MapScripts/" + stem + ".lua")
            for tag in ("NORTH", "SOUTH"):
                template = package.LUA + f"TrenchTemplates/{stem}_TMP_{tag}_000"
                names.update((template + ".lua", template + "_PLAYER.lua"))
            names.update((f"Data/Art/Maps/{stem}.ted", f"Data/Art/Textures/SRGB/{stem}.tga"))
            for suffix in ("_ALLIED_CTRL", "_SHARED"):
                names.add(f"Data/Art/Maps/ServerObjects/{stem}{suffix}.sob")
                for ext in ("cpd", "gpd"):
                    names.add(f"Data/Art/Maps/Passability/{stem}{suffix}.{ext}")
    else:
        names.update((MAPS + "V2_TESTFinish.lua", MAPS + "V2_TESTState.lua"))
    files = {root + "/" + name: b"synthetic " + name.encode() for name in names}
    if root == "V2_TEST":
        files[root + "/" + package.META] = b"<Name>V2_TEST attacker 1</Name>"
        for leaf in "AB":
            files[root + "/" + MAPS + f"V2_Front{leaf}.lua"] += STATE
        files[root + "/" + FRONT] += b"\nrequire('MapScripts.V2_TESTFinish')('attacker',1)\n"
    return files | {"INSTALL.md": b"fake guide", "REVISION.txt": (REV + "\n").encode()}


@dataclass(frozen=True, kw_only=True)
class ArchiveOptions:
    """Independent ways to break the manifest, directory or a particular member."""

    sums: bool = True
    duplicate: bool = False
    link: str | None = None
    wrong_method: str | None = None


class ModTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name).resolve()
        self.mods, self.state = self.home / "Mods", self.home / "journal"
        self.mods.mkdir(mode=0o700)
        self.env = dict(TWWF_GUARDED_RUN="1", RGM_STATE=str(self.state), RGM_MODS=str(self.mods))
        self.dst = self.mods / "V2"
        self.zip = self.seal(payload("V2"))

    def seal(self, files, kind="daily", **options):
        archive = ArchiveOptions(**options)
        path = self.home / f"V2-{kind}-{REV[:12]}.zip"
        entries = dict(files)
        if archive.sums:
            entries["SHA256SUMS"] = package.checksums(files)
        names = sorted(entries)
        if archive.duplicate:
            names.append(names[-1])
        with zipfile.ZipFile(path, "w") as z, warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            for name in names:
                i = zipfile.ZipInfo(name)
                i.external_attr = (0o120777 if name == archive.link else 0o100600) << 16
                if name.startswith("V2/Data/Art/") != (name == archive.wrong_method):
                    i.compress_type = zipfile.ZIP_DEFLATED
                z.writestr(i, entries[name])
        return path

    def invoke(self, *args, env=None, status=0, inject=""):
        command = [sys.executable, "-IB"]
        if inject:
            # Simulate a fault in a subprocess, never add probe switches to the runner.
            script = f"""import os, runpy, sys
main = runpy.run_path(sys.argv[1])['main']
scope = main.__globals__
{inject}
main(sys.argv[2:])"""
            command += ["-c", script]
        p = subprocess.run(
            [*command, HELPER, *args],
            cwd=self.home,
            check=False,
            env=self.env if env is None else env,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=60,
        )
        self.assertEqual(p.returncode, status, p.stderr)
        if not inject:
            self.assertNotIn(str(self.home), p.stdout + p.stderr)
            self.assertNotIn("Traceback", p.stderr)
        return p.stdout

    def test_round_trip(self):
        for root, kind, count in [("V2", "daily", 36), ("V2_TEST", "TEST-attacker-1", 10)]:
            with self.subTest(root=root):
                data = payload(root)
                path = self.seal(data, kind)
                self.assertEqual(len(data), count + 2)
                log = self.invoke("install", path)
                self.assertIn("installed: " + root, log)
                self.assertIn(package.digest(path.read_bytes()), log)
                expected = {k: v for k, v in data.items() if "/" in k}
                self.assertEqual(package.readback(self.mods), expected)
                self.invoke("install", path, status=1)
                self.assertEqual(package.readback(self.mods), expected)
                path.unlink()  # recovery does not depend on the original ZIP
                self.invoke("remove")
                self.invoke("remove")
                self.assertEqual(list(self.home.iterdir()), [self.mods])
                self.assertFalse(list(self.mods.iterdir()))

    def test_finish_archive_round_trip(self):
        self.enterContext(patch.object(package, "stock_scripts", return_value=[Path("Stock.lua")]))
        # Exercise the actual packager at HEAD, not the synthetic layout above.
        rev = package.git("rev-parse", "HEAD").decode("ascii").strip()
        with tempfile.TemporaryDirectory(dir=package.ROOT) as tmp, patch.object(package, "WORK", Path(tmp).resolve()):
            out = package.WORK / "build"
            out.mkdir()
            extracted = []
            path, pin = package.finish_archive(rev, out, winner="defender", scale=2, validate=extracted.append)
            self.assertEqual(extracted, [out / "V2_TEST"])
            self.dst = self.mods / "V2_TEST"
            inode = self.prior()
            log = self.invoke("install", package.WORK / path)
            self.assertIn("installed: V2_TEST sha256: " + pin, log)
            self.assertEqual(package.readback(self.dst), package.readback(extracted[0]))
            self.invoke("remove")
            self.restored(inode)

    def test_clock_archives(self):
        for multiplier, other_multiplier in ((11, 40), (40, 11)):
            files = package.finish_files("HEAD", winner="clock", scale=multiplier)
            tree = payload("V2_TEST") | {"V2_TEST/" + name: body for name, body in files.items()}
            title = f"TEST-clock-{multiplier}"
            self.invoke("install", self.seal(tree, title))
            self.invoke("remove")
            other = package.finish_files("HEAD", winner="clock", scale=other_multiplier)
            for xml in (b"<GameConstants/>", other[package.FRONT_AGE]):
                changed = tree | {"V2_TEST/" + package.FRONT_AGE: xml}
                self.invoke("install", self.seal(changed, title), status=1)
            for wrong in ("TEST-clock-1", "TEST-attacker-40"):
                self.invoke("install", self.seal(tree, wrong), status=1)

    def test_explicit_guard_and_physical_paths(self):
        alias = self.home / "alias"
        alias.symlink_to(self.mods)
        for env in [
            *(
                self.env | {k: v}
                for k, v in [
                    ("TWWF_GUARDED_RUN", "0"),
                    ("RGM_MODS", str(alias)),
                    ("RGM_MODS", "Mods"),
                    ("RGM_STATE", str(self.mods / "state")),
                    ("RGM_STATE", "relative"),
                ]
            ),
            *({k: v for k, v in self.env.items() if k != omit} for omit in self.env),
        ]:
            self.invoke("install", self.zip, env=env, status=1)
            self.invoke("remove", env=env, status=1)
        self.assertFalse(list(self.mods.iterdir()))
        self.assertFalse(self.state.exists())

    def test_lock_contention_blocks_install_and_remove(self):
        fd = os.open(self.state.parent, os.O_DIRECTORY)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.invoke("install", self.zip, status=1)
            self.assertFalse(list(self.mods.iterdir()))
            self.assertFalse(self.state.exists())
            fcntl.flock(fd, fcntl.LOCK_UN)
            self.invoke("install", self.zip)
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.invoke("remove", status=1)
            self.assertTrue(self.state.is_file())
            self.assertTrue(self.dst.is_dir())
        finally:
            os.close(fd)
        self.invoke("remove")

    def test_group_writable_parents(self):
        unsafe = self.home / "unsafe"
        unsafe.mkdir()
        unsafe.chmod(0o770)
        for key, path in [("RGM_MODS", unsafe / "Mods"), ("RGM_STATE", unsafe / "journal")]:
            env = self.env | {key: str(path)}
            self.invoke("install", self.zip, env=env, status=1)
            self.invoke("remove", env=env, status=1)
            self.assertFalse(list(unsafe.iterdir()))
            self.assertFalse(list(self.mods.iterdir()))
            self.assertFalse(self.state.exists())

    def test_cross_device_refusal_before_mkdir(self):
        hook = """import stat
from types import SimpleNamespace
fstat = os.fstat
def foreign(fd):
    info = fstat(fd)
    return SimpleNamespace(st_dev=info.st_dev+1) if stat.S_ISDIR(info.st_mode) else info
os.fstat = foreign"""
        self.invoke("install", self.zip, inject=hook, status=1)
        self.mods.rmdir()
        self.invoke("install", self.zip, inject=hook, status=1)
        self.assertEqual(list(self.home.iterdir()), [self.zip])

    def test_wrong_compression(self):
        base = payload("V2")
        art = next(k for k in sorted(base) if k.startswith("V2/Data/Art/"))
        for name in (art, "V2/" + FRONT):
            self.invoke("install", self.seal(base, wrong_method=name), status=1)
            self.assertFalse(list(self.mods.iterdir()))
            self.assertFalse(self.state.exists())

    def test_manifest_and_member_refusals(self):
        base = payload("V2")
        meta = "V2/" + package.META
        missing = {k: v for k, v in base.items() if k != meta}
        for name in [
            "../escape",
            "V2/a/../../escape",
            "V2/./x",
            "V2\\Data\\x",
            "/outside",
            "V2//invalid",
            meta + ".",
            meta.lower(),
            "V2_TEST/Data/extra",
            "V2/Data/other.lua",
        ]:
            self.invoke("install", self.seal(base | {name: b"extra"}), status=1)
        for bad in [
            missing,
            {k: v for k, v in base.items() if k != "REVISION.txt"},
            base | {"REVISION.txt": b"0" * 40 + b"\n"},
            base | {"REVISION.txt": REV.encode()},
            base | {meta: b"V2_Test"},
            base | {"V2/" + FRONT: b"force_\0TEAM_win"},
            base | {"V2/" + FRONT: b"Main_Timer_Count"},
            base | {"V2/" + FRONT: b"AIEventTest"},
            base | {"V2/" + FRONT: b"HARDCHOICE_AI_SURRENDER_AS_GERMANS_00"},
        ]:
            self.invoke("install", self.seal(bad), status=1)
        for kw in [dict(sums=False), dict(link=meta), dict(duplicate=True)]:
            self.invoke("install", self.seal(base, **kw), status=1)
        sums = package.checksums(base)
        for malformed in (
            sums[:-1],
            sums * 2,
            sums.split(b"\n", 1)[1],
            package.checksums(missing),
            package.checksums(base | {meta: b"wrong"}),
        ):
            self.invoke("install", self.seal(base | {"SHA256SUMS": malformed}, sums=False), status=1)
        self.invoke("install", self.seal(payload("V2_TEST"), "TEST-defender-2"), status=1)
        self.assertFalse(list(self.mods.iterdir()))
        self.assertFalse(self.state.exists())
        self.assertFalse((self.home / "escape").exists())

    def test_require_state_on_both_test_leaves_and_finish_only_on_a(self):
        base = payload("V2_TEST")
        prefix = "V2_TEST/" + MAPS
        missing = base.copy()
        del missing[prefix + "V2_TESTState.lua"]
        self.invoke("install", self.seal(missing, "TEST-attacker-1"), status=1)
        for leaf in "AB":
            key = prefix + f"V2_Front{leaf}.lua"
            for binding in (b"", STATE.replace(b"TESTState", b"TESTOther"), STATE * 2):
                bad = base | {key: base[key].replace(STATE, binding)}
                self.invoke("install", self.seal(bad, "TEST-attacker-1"), status=1)
        key = prefix + "V2_FrontB.lua"
        bad = base | {key: base["V2_TEST/" + FRONT] + STATE}
        self.invoke("install", self.seal(bad, "TEST-attacker-1"), status=1)
        self.assertFalse(list(self.mods.iterdir()))
        self.assertFalse(self.state.exists())

    def test_no_staging_on_rejected_archive(self):
        self.mods.rmdir()
        self.zip.write_bytes(b"not a ZIP")
        self.invoke("install", self.zip, status=1)
        self.assertEqual(list(self.home.iterdir()), [self.zip])
        self.invoke("install", self.seal(payload("V2")))
        self.invoke("remove")
        self.assertFalse(list(self.mods.iterdir()))

    def test_refuse_alias_backup_and_link(self):
        other = self.home / "unrelated"
        other.mkdir()
        for path in (
            self.mods / "v2.",
            self.mods / "V2_TEST",
            self.mods / "V2.aside-by-real-game-mod",
            self.home / "journal.prior",
            self.home / "journal.stage",
        ):
            path.mkdir()
            self.invoke("install", self.zip, status=1)
            path.rmdir()
        for path in (self.dst, self.state):
            path.symlink_to(other)
            self.invoke("install", self.zip, status=1)
            self.assertTrue(path.is_symlink())
            path.unlink()
        self.zip.rename(other / self.zip.name)
        self.zip.symlink_to(other / self.zip.name)
        self.invoke("install", self.zip, status=1)
        self.assertFalse(list(self.mods.iterdir()))

    def prior(self):
        self.dst.mkdir(mode=0o700)
        (self.dst / "untouched").write_bytes(b"prior")
        return self.dst.stat().st_ino

    def restored(self, inode):
        self.assertEqual(self.dst.stat().st_ino, inode)
        self.assertEqual(package.readback(self.mods), {self.dst.name + "/untouched": b"prior"})
        self.assertFalse(self.state.exists())
        self.assertEqual(set(self.home.iterdir()), {self.mods, self.zip})

    def test_prejournal_interruption_preserves_prior_and_blocks_reuse(self):
        inode = self.prior()
        self.invoke("install", self.zip, inject="scope['move'] = lambda *_: os._exit(42)", status=42)
        self.invoke("remove", status=1)
        self.invoke("install", self.zip, status=1)
        self.assertEqual(self.dst.stat().st_ino, inode)
        self.assertFalse(self.state.exists())
        self.assertTrue((self.home / "journal.stage").is_dir())

    def test_resume_after_each_rename(self):
        inode = self.prior()
        hook = """move = scope['move']
count = 0
def crash(src, dst):
    global count
    move(src, dst)
    count += 1
    if count == %d:
        os._exit(42)
scope['move'] = crash"""
        for step in (1, 2, 3):
            self.invoke("install", self.zip, inject=hook % step, status=42)
            self.assertTrue(self.state.exists())
            self.invoke("remove")
            self.restored(inode)
        for step in (1, 2):
            self.invoke("install", self.zip)
            self.invoke("remove", inject=hook % step, status=42)
            self.invoke("remove")
            self.restored(inode)

    def test_rollback_on_publish_or_readback_failure(self):
        inode = self.prior()
        for hook in [
            """def fault(*args):
    raise OSError('stage')
scope['verify'] = fault""",
            """move = scope['move']
def fault(src, dst):
    if src.name.endswith('.stage'):
        raise OSError('publish')
    move(src, dst)
scope['move'] = fault""",
            """verify = scope['verify']
def fault(path, *args, **kwargs):
    if path.name == 'V2':
        raise OSError('readback')
    return verify(path, *args, **kwargs)
scope['verify'] = fault""",
        ]:
            self.invoke("install", self.zip, inject=hook, status=1)
            self.restored(inode)

    def test_never_clean_unowned_content(self):
        inode = self.prior()
        self.invoke("install", self.zip)
        actual = self.state.read_bytes()
        self.state.write_bytes(b'{"mods":[".."]}')
        self.invoke("remove", status=1)
        self.state.write_bytes(actual)
        moved = self.home / "moved"
        self.dst.rename(moved)
        self.dst.mkdir()
        self.invoke("remove", status=1)
        self.dst.rmdir()
        moved.rename(self.dst)
        (self.dst / "unexpected").symlink_to(self.zip)
        self.invoke("remove", status=1)
        self.assertEqual(self.dst.stat().st_ino, inode)
        staged = self.home / "journal.stage"
        self.assertTrue((staged / "unexpected").is_symlink())
        (staged / "unexpected").unlink()
        meta = staged / package.META
        alias = self.home / "alias"
        alias.hardlink_to(meta)
        self.invoke("remove", status=1)
        self.assertTrue(alias.samefile(meta))
        alias.unlink()
        meta.write_bytes(b"changed")
        self.invoke("remove", status=1)
        self.assertEqual(meta.read_bytes(), b"changed")
        meta.unlink()  # also models an interrupted partial cleanup
        self.invoke("remove")
        self.restored(inode)
