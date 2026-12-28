"""Synthetic sealed TEST receipts only; no profile or registered save is used."""

import hashlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.runner import save_identity as check
from tools.twwf.tests import registered

NAME = "P123-MANUAL"
XML = b"<Mod><ModInfo><Name>V2_TEST fake</Name><VersionHigh>0</VersionHigh><VersionLow>1</VersionLow></ModInfo></Mod>"


class CarryoverIdentity(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name).resolve()
        self.enterContext(patch.object(check, "_HOST", root))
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
            f"name={NAME}\ncreated=2026-12-02T11:03:59Z\ngame_build=17044257\ntest_zip_sha256={'d' * 64}\n"
            f"save_path=remote/save_game/slot.sav\nsave_sha256={hashlib.sha256(self.data).hexdigest()}\n"
        )
        self.meta.write_text(self.receipt)
        self.meta.chmod(0o600)

    def test_original_and_engine_receipts(self):
        self.assertEqual(check._backup(NAME), self.data)
        self.meta.write_text(self.receipt + f"engine_sha256={'e' * 64}\n")
        self.assertEqual(check._backup(NAME), self.data)
        with patch.object(check, "_MAX_SAVE", len(self.data) - 1), self.assertRaises(ValueError):
            check._backup(NAME)
        self.save.write_bytes(b"changed")
        with self.assertRaises(ValueError):
            check._backup(NAME)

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
                check._backup(NAME)
        self.meta.write_text(self.receipt)
        (self.slot / "other.sav").write_bytes(self.data)
        with self.assertRaises(ValueError):
            check._backup(NAME)
        for name in ("..", "", "a/name", "../" + NAME):
            with self.assertRaises(ValueError):
                check._backup(name)

    def test_private_unshared_inputs(self):
        for target in (self.meta, self.save):
            target.chmod(0o640)
            with self.assertRaises(ValueError):
                check._backup(NAME)
            target.chmod(0o600)
            alias = self.slot.parent / "alias"
            alias.hardlink_to(target)
            with self.assertRaises(ValueError):
                check._backup(NAME)
            target.unlink()
            target.symlink_to(alias)
            with self.assertRaises(ValueError):
                check._backup(NAME)
            target.unlink()
            alias.rename(target)

    def test_require_unique_canonical_manager_version(self):
        self.assertEqual(check._manager(XML), ("V2_TEST fake", 0, 1))
        for invalid in (b"", b"<Name>second</Name>1", b"01", b"1</VersionLow><VersionLow>1", b" 1", b"-1"):
            with self.assertRaises(ValueError):
                check._manager(XML.replace(b">1<", b">" + invalid + b"<"))


load_tests = registered(CarryoverIdentity)
