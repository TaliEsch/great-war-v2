"""Synthetic sealed receipts only; no profile or registered save is used."""

import hashlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

from tools.runner import save_identity as check
from tools.twwf.tests import registered

NAME = "P123-MANUAL"
SOURCE = "V2-TEST-fake-abcdef123456.zip"
XML = (
    b"<GreatWarMods><ModInfo><Name>V2_TEST fake</Name>"
    b"<VersionHigh>0</VersionHigh><VersionLow>1</VersionLow></ModInfo></GreatWarMods>"
)


class CarryoverIdentity(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name).resolve()
        self.enterContext(patch.object(check, "_HOST", root))
        work = root / "work"
        self.enterContext(patch.object(check, "_WORK", work))
        work.mkdir(mode=0o700)
        folder = work / "TEST-12345_ab"
        folder.mkdir(mode=0o700)
        self.archive = folder / SOURCE
        self.write_archive()
        for part in ("play-evidence", "fixtures", NAME):
            root /= part
            root.mkdir(mode=0o700)
        self.slot = root
        self.save = root / "slot.sav"
        self.meta = root / "meta.txt"
        self.data = b"inert bytes"
        self.save.write_bytes(self.data)
        self.save.chmod(0o600)
        self.receipt = (
            f"name={NAME}\ncreated=2026-12-02T11:03:59Z\ngame_build=17044257\ntest_zip_sha256={self.digest}\n"
            f"save_path=remote/save_game/slot.sav\nsave_sha256={hashlib.sha256(self.data).hexdigest()}\n"
        )
        self.meta.write_text(self.receipt)
        self.meta.chmod(0o600)

    def write_archive(self, extra=None, root="V2_TEST"):
        with ZipFile(self.archive, "w") as bundle:
            bundle.writestr(root + "/TheGreatWar_Mod.xml", XML)
            if extra:
                bundle.writestr(extra, XML)
        self.archive.chmod(0o600)
        self.digest = hashlib.sha256(self.archive.read_bytes()).hexdigest()

    def test_original_and_engine_receipts(self):
        check.verify(NAME, XML, SOURCE)
        self.meta.write_text(self.receipt + f"engine_sha256={'e' * 64}\n")
        check.verify(NAME, XML, SOURCE)
        for source in ("../" + SOURCE, SOURCE.upper(), SOURCE.replace("fake", "other")):
            with self.assertRaises(ValueError):
                check.verify(NAME, XML, source)
        for old, new in ((b"fake", b"other"), (b">0<", b">1<"), (b">1<", b">0<")):
            with self.assertRaisesRegex(ValueError, "different mods"):
                check.verify(NAME, XML.replace(old, new), SOURCE)

    def test_integrated_source_binds_both_roots_and_capture_bytes(self):
        source = "V2-integrated-abcdef123456.zip"
        self.archive = check._WORK / "integrated-12345_ab" / source
        self.archive.parent.mkdir(mode=0o700)
        old = self.digest
        for root in ("V2_TEST", "V2"):
            self.write_archive(root=root)
            self.meta.write_text(self.receipt.replace(old, self.digest))
            if root == "V2_TEST":
                with self.assertRaises(ValueError):
                    check.verify(NAME, XML, source)
        check.verify(NAME, XML, source)
        with self.assertRaisesRegex(ValueError, "different mods"):
            check.verify(NAME, XML.replace(b"fake", b"new"), source)
        misplaced = check._WORK / "TEST-12345_ab" / source
        self.archive.rename(misplaced)
        with self.assertRaises(ValueError):
            check.verify(NAME, XML, source)
        misplaced.rename(self.archive)
        self.archive.write_bytes(self.archive.read_bytes() + b"added")
        with self.assertRaises(ValueError):
            check.verify(NAME, XML, source)

    def test_requires_exact_capture_and_one_manager(self):
        self.archive.write_bytes(self.archive.read_bytes() + b"added")
        with self.assertRaises(ValueError):
            check.verify(NAME, XML, SOURCE)
        old = self.digest
        self.write_archive("Other/thegreatwar_mod.xml")
        self.meta.write_text(self.receipt.replace(old, self.digest))
        with self.assertRaises(ValueError):
            check.verify(NAME, XML, SOURCE)
        self.archive.unlink()
        with self.assertRaises(ValueError):
            check.verify(NAME, XML, SOURCE)

    def test_reject_bad_receipts_and_ambiguous_backups(self):
        for raw in (
            self.receipt.replace(NAME, "P123-OTHER"),
            self.receipt.replace("17044257", "17044258"),
            self.receipt.replace("slot.sav", "../slot.sav"),
            self.receipt.replace("slot.sav", "slot_AUTO.sav"),
            self.receipt + "bad\n",
            self.receipt + "a" * 2048,
        ):
            self.meta.write_text(raw)
            with self.assertRaises(ValueError):
                check.verify(NAME, XML, SOURCE)
        self.meta.write_text(self.receipt)
        (self.slot / "other.sav").write_bytes(self.data)
        with self.assertRaises(ValueError):
            check.verify(NAME, XML, SOURCE)
        for name in ("..", "", "a/name", "../" + NAME):
            with self.assertRaises(ValueError):
                check.verify(name, XML, SOURCE)

    def test_private_unshared_inputs(self):
        for target in (self.meta, self.archive):
            target.chmod(0o640)
            with self.assertRaises(ValueError):
                check.verify(NAME, XML, SOURCE)
            target.chmod(0o600)
            alias = self.slot.parent / "alias"
            alias.hardlink_to(target)
            with self.assertRaises(ValueError):
                check.verify(NAME, XML, SOURCE)
            target.unlink()
            target.symlink_to(alias)
            with self.assertRaises(ValueError):
                check.verify(NAME, XML, SOURCE)
            target.unlink()
            alias.rename(target)

    def test_require_unique_canonical_manager_version(self):
        self.assertEqual(check._manager(XML), ("V2_TEST fake", 0, 1))
        for invalid in (b"", b"<Name>second</Name>1", b"01", b"1</VersionLow><VersionLow>1", b" 1", b"-1"):
            with self.assertRaises(ValueError):
                check._manager(XML.replace(b">1<", b">" + invalid + b"<"))


load_tests = registered(CarryoverIdentity)
