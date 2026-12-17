"""A private test bundle must carry precisely the edited pathing pair, not an unused copy."""

import os
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from tools.maps import mapio
from tools.maps.mapformat import carriage, quartet, reopen
from tools.twwf import package
from tools.twwf.tests import registered

from .test_room import local


def sample_xml():
    return (
        "<Instances>"
        + "".join(
            f'<Instance Name="{reopen.STEM}"><PassabilityFilePrefix>{reopen.STEM}_SHARED</PassabilityFilePrefix>'
            f"<LocationNameTextID> TITLE{i} </LocationNameTextID>"
            f"<LocationDescriptionTextID>DESC{i}</LocationDescriptionTextID></Instance>"
            for i in range(3)
        )
        + "</Instances>"
    ).encode()


class Carriage(unittest.TestCase):
    def setUp(self):
        self.work = Path(self.enterContext(TemporaryDirectory(dir=package.ROOT)))
        self.enterContext(patch.object(package, "WORK", self.work))
        self.folder = self.work / "game/SampleMods/SkirmishTestMap"
        (self.work / "game").mkdir(mode=0o700)
        members = {k: k.encode() for k in carriage.STOCK}
        members[carriage.INSTANCES] = sample_xml()
        for name, body in members.items():
            local(self.folder / name, body)
        self.stock = {k: package.digest(v) for k, v in members.items()}

    def test_distinct_labels(self):
        csv = carriage.labels(sample_xml()).decode("utf-16")
        self.assertIn("V2 TEST FOUR LAYERS", csv)
        self.assertIn("Scarred /", csv)
        with self.assertRaisesRegex(ValueError, "pathing binding"):
            carriage.labels(sample_xml().replace(b"_SHARED", b"_CTRL"))
        with self.assertRaisesRegex(ValueError, "incomplete sample"):
            carriage.labels(sample_xml().replace(b"DESC1", b"DESC2"))
        for replacement in (b"", b" ", b"\t"):
            with self.assertRaisesRegex(ValueError, "incomplete sample"):
                carriage.labels(sample_xml().replace(b"TITLE1", replacement))
        with self.assertRaisesRegex(ValueError, "incomplete sample"):
            carriage.labels(sample_xml().replace(b"LocationDescriptionTextID", b"Other"))

    def test_paths(self):
        self.enterContext(patch.object(carriage, "STOCK", self.stock))
        for name in ("../bad.ted", "/bad.sob", "dir/h.gpd", "x.xml"):
            with self.assertRaisesRegex(ValueError, "bad layer"):
                mapio.asset(name)
        xml = self.folder / carriage.INSTANCES
        local(xml, b"unknown")
        with self.assertRaisesRegex(ValueError, "sample drift"):
            carriage.files(self.work / "game")
        (self.work / "copy").hardlink_to(xml)
        with self.assertRaisesRegex(ValueError, "unsafe sample"):
            carriage.files(self.work / "game")

    def test_seal(self):
        self.enterContext(patch.object(carriage, "STOCK", self.stock))
        parts = {s: s.encode() for s in quartet.pins("shared")}
        layers = {**parts, reopen.SHARED: b"unchanged"}
        pins = {s: package.digest(v) for s, v in layers.items()}
        files = {mapio.MODEL["files"]["sample"] + s: v for s, v in layers.items()}
        out = self.work / "kit"
        out.mkdir()
        with (
            patch.object(reopen, "marker", return_value=files) as marker,
            patch.object(reopen, "pins", return_value=pins),
            patch.object(quartet, "verify") as verify,
        ):
            pin = package.layers_archive("HEAD", out)
            marker.assert_called_once_with(self.work / "game", "shared")
            verify.assert_called_once_with("shared", parts)
            root = out / package.TEST_ROOT
            self.assertEqual((out / "INSTALL.md").read_bytes(), Path(package.LAYERS_GUIDE).read_bytes())
            self.assertEqual((root / mapio.asset(reopen.STEM + reopen.SHARED)).read_bytes(), b"unchanged")
            with self.assertRaises(ValueError):
                package.original(pin)
            with self.assertRaisesRegex(ValueError, "TEST content"):
                package.player_only(package.readback(root))
            extra = local(root / "unlisted", b"unexpected")
            with self.assertRaisesRegex(ValueError, "wrong layer package"):
                carriage.check(root)
            extra.unlink()
            local(root / mapio.asset(reopen.STEM + quartet.GPD_SHARED), b"wrong")
            with self.assertRaisesRegex(ValueError, "sample drift"):
                carriage.check(root)

    @unittest.skipUnless("TWWF_SKIRMISH_SAMPLE" in os.environ, "private sample not provisioned")
    def test_private_binding(self):
        sample = Path(os.environ["TWWF_SKIRMISH_SAMPLE"]).resolve()
        files = carriage.files(sample)
        root = self.work / "trial"
        for k, b in files.items():
            local(root / k, b)
        carriage.check(root)


load_tests = registered(Carriage)
