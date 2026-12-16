"""Synthetic scratch prefix only. No runtime required."""

from tools.twwf import game, package

from .test_package import ScratchArchive


class InstallTest(ScratchArchive):
    def setUp(self):
        super().setUp()
        self.private = self.work / "private"
        self.pin = self.fixture(self.members)

    def test_exact_install_never_overlays(self):
        first = game.install(self.pin)
        self.assertEqual(first.parent, self.private)
        self.assertNotEqual(first, game.install(self.pin))
        self.assertEqual(package.readback(first / game.MODS), package.payload(self.files))

    def test_wrong_pin_never_installs(self):
        with self.assertRaises(ValueError):
            game.install((self.pin[0], "incorrect"))
        self.assertFalse(list(self.private.iterdir()))

    def test_linked_destination_refused(self):
        self.private.symlink_to(self.work, target_is_directory=True)
        with self.assertRaises(ValueError):
            game.install(self.pin)
        self.assertFalse(list(self.work.glob("daily-*")))
