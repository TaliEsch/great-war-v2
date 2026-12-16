"""Synthetic scratch prefix only. No runtime required."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from tools.twwf import game, package


class InstallTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.work = Path(tmp.name).resolve()
        setting = patch.object(package, 'WORK', self.work)
        setting.start()
        self.addCleanup(setting.stop)
        self.private = self.work/'private'
        self.files = {package.META: b'private marker', 'Data/test': b'payload'}
        members = package.payload(self.files) | {'INSTALL.md': b'test', 'REVISION.txt': b'fixture'}
        archive = self.work/'sample.zip'
        with ZipFile(archive, 'x') as z:
            for path, data in members.items():
                z.writestr(path, data)
            z.writestr('SHA256SUMS', package.checksums(members))
        self.pin = archive.name, package.digest(archive.read_bytes())

    def test_exact_install_never_overlays(self):
        first = game.install(self.pin)
        self.assertEqual(first.parent, self.private)
        self.assertNotEqual(first, game.install(self.pin))
        self.assertEqual(package.readback(first/game.MODS), package.payload(self.files))

    def test_wrong_pin_never_installs(self):
        with self.assertRaises(ValueError):
            game.install((self.pin[0], 'incorrect'))
        self.assertFalse(list(self.private.iterdir()))

    def test_linked_destination_refused(self):
        self.private.symlink_to(self.work, target_is_directory=True)
        with self.assertRaises(ValueError):
            game.install(self.pin)
        self.assertFalse(list(self.work.glob('daily-*')))
