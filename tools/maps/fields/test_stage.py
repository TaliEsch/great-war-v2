import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.twwf.tests import registered

from . import stage as s


class Gate(unittest.TestCase):
    def test_dirty_maps_block_staging(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(s, "WORK", Path(tmp).resolve()),
            patch.object(s, "ROOT", Path.cwd()),
            patch.object(s.os, "umask"),
            patch.object(s, "git", return_value=b" M maps/belleau/editor/reopens.json") as git,
            patch.object(s, "assemble") as build,
            self.assertRaisesRegex(ValueError, "commit .*maps"),
        ):
            s.stage("belleau-setup", archive=True)
        self.assertIn("maps", git.call_args.args[4:])
        build.assert_not_called()

    def test_no_fallbacks(self):
        with patch.object(s, "register") as writer:
            for name in ("W9", "W16", "../../work", ""):
                with self.assertRaisesRegex(ValueError, "not a reviewed"):
                    s.assemble(name, "HEAD")
            writer.assert_not_called()

    def test_no_receipt_no_card(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(s, "WORK", Path(tmp).resolve()),
            patch.dict(s.REVIEWED, fake=s.Handoff(s.WAIST, s.WAIST + "-test", True, (1, "0" * 64), {})),
            patch.object(s, "register") as writer,
        ):
            with self.assertRaisesRegex(ValueError, "incomplete field evidence"):
                s.assemble("fake", "HEAD")
            writer.assert_not_called()

    def test_linked_root(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(s, "WORK", Path(tmp).resolve() / "link"):
            s.WORK.symlink_to(s.WORK.parent, target_is_directory=True)
            with self.assertRaisesRegex(ValueError, "unsafe receipt root"), patch.object(s, "verified") as probe:
                s.assemble("belleau-setup", "HEAD")
            probe.assert_not_called()

    def test_ambiguous_card_or_folder(self):
        for stem, folder, mode in (
            (s.BOURLON, s.BOURLON + "-test", None),
            (s.WAIST, s.BOURLON + "-test", True),
            (s.WAIST, "../work", False),
        ):
            with (
                patch.dict(s.REVIEWED, fake=s.Handoff(stem, folder, mode, (1, "0" * 64), {})),
                patch.object(s, "verified") as probe,
            ):
                with self.assertRaises(ValueError):
                    s.assemble("fake", "HEAD")
                probe.assert_not_called()

    def test_no_combined_wood(self):
        for stem in s.WAIST, s.BOURLON:
            with self.assertRaisesRegex(ValueError, "combination"):
                s.register({}, stem, solo=False, labels=(), description="", art=None)


load_tests = registered(Gate)
