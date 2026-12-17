"""Only a fresh, pinned VALE candidate may enter the relief editor."""

import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.maps import mapio
from tools.maps.mapformat import elevation, identity, relief
from tools.twwf.tests import registered

from .test_gpd import stored
from .test_room import local


class Relief(unittest.TestCase):
    def setUp(self):
        self.work = Path(self.enterContext(tempfile.TemporaryDirectory())).resolve()
        self.maps = self.work / mapio.DOCS
        self.maps.parent.mkdir(mode=0o700, parents=True)
        self.parts = {k: k.encode() for k in elevation.PINS}
        pins = {k: identity(v)["sha256"] for k, v in self.parts.items()}
        self.enterContext(patch.object(elevation, "PINS", pins))
        self.enterContext(patch.object(elevation, "candidate", return_value=self.parts))
        self.readback = self.enterContext(patch.object(mapio, "readback", return_value=self.work))
        self.stage()
        for name in self.parts:
            mapio.private(self.maps / name, False, exact=True)

    def stage(self):
        relief.stage(self.work, self.work, self.work)

    def test_room(self):
        self.readback.assert_called_once_with(self.work, "quentin", "relief-init", "init", verify_images=True)
        job = mapio.recipe("elevation/save")
        mapio.selections(job, list(self.parts))
        self.assertEqual(mapio.overlay(self.work, job, self.work), (self.maps, []))
        with self.assertRaisesRegex(ValueError, "not empty"):
            self.stage()
        local(self.maps / "other.sob")
        with self.assertRaisesRegex(ValueError, "unexpected relief"):
            mapio.overlay(self.work, job, self.work)
        (self.maps / "other.sob").unlink()
        local(self.maps / (elevation.TRIAL + ".ted"))
        with self.assertRaisesRegex(ValueError, "VALE control pins"):
            mapio.overlay(self.work, job, self.work)

    def test_identical_backup_only_after_save(self):
        backup = self.maps / "Backup"
        copy = local(backup / (relief.OUTPUT + "!2026_12_17-16;48;45.sob"))
        with self.assertRaisesRegex(ValueError, "unexpected relief"):
            relief.verify_inputs(self.maps)
        for ext in ("cpd", "gpd", "sob"):
            local(self.maps / (relief.OUTPUT + "." + ext))
        original = self.maps / (relief.OUTPUT + ".sob")
        original.unlink()
        with self.assertRaisesRegex(ValueError, "unexpected relief"):
            relief.verify_inputs(self.maps, saved=True)
        local(original)
        relief.verify_inputs(self.maps, saved=True)
        local(copy, b"changed")
        with self.assertRaises(ValueError):
            relief.verify_inputs(self.maps, saved=True)
        copy.unlink()
        local(backup / "other.sob")
        with self.assertRaisesRegex(ValueError, "unexpected backup"):
            relief.verify_inputs(self.maps, saved=True)
        local(copy)
        with self.assertRaisesRegex(ValueError, "unexpected backup"):
            relief.verify_inputs(self.maps, saved=True)

    def test_save(self):
        native = local(self.work / relief.NATIVE, stored())
        self.enterContext(patch.dict(relief.edge.PINS, {relief.NATIVE: mapio.digest(native)}))
        local(self.work / "console", b"Tctl 1 87000\n")
        local(self.maps / (relief.OUTPUT + ".sob"))
        cpd = local(self.maps / (relief.OUTPUT + ".cpd"), self.parts[elevation.TRIAL + elevation.SOURCE + ".cpd"])
        nav = local(self.maps / (relief.OUTPUT + ".gpd"), stored(link=2))
        with patch("builtins.print") as report:
            relief.compare(self.work, self.work)
            self.assertIn("87000", report.call_args.args[0])
            console = local(self.work / "console", b"Tctl 2 95000\n")
            with self.assertRaisesRegex(ValueError, "unsafe Tctl"):
                relief.compare(self.work, self.work)
            local(console, b"Tctl 3 88000\n")
            local(native, stored(link=1))
            with self.assertRaisesRegex(ValueError, "wrong native"):
                relief.compare(self.work, self.work)
            local(native, stored())
            local(nav, stored(flag=0))
            with self.assertRaisesRegex(ValueError, "different navigation"):
                relief.compare(self.work, self.work)
            local(cpd)
            with self.assertRaisesRegex(ValueError, "different elevation"):
                relief.compare(self.work, self.work)
            local(self.maps / (elevation.TRIAL + ".ted"))
            with self.assertRaisesRegex(ValueError, "VALE control pins"):
                relief.compare(self.work, self.work)


load_tests = registered(Relief)
