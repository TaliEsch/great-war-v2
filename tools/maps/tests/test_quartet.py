"""Carriage markers must survive serialization; a matching quartet is not evidence of game use."""

import os
import struct
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest.mock import patch

from tools.maps.mapformat import identity, quartet, reopen
from tools.maps.mapformat.cpd import Passability
from tools.maps.mapformat.gpd import Navigation
from tools.maps.mapformat.mesh_diff import compare_mesh
from tools.maps.mapformat.quartet import CPD, GPD, SOB, TED
from tools.twwf.tests import registered

from .test_cpd import packed, raster
from .test_gpd import stored
from .test_mapformat import sample as sob_sample
from .test_probes import cli
from .test_ted import _sample as ted_sample


class Quartet(unittest.TestCase):
    def test_signed_zero(self):
        layer = Navigation(stored())
        tile = (1, 0, 0)
        changed = layer.signed_zero(9, tile, 2)
        self.assertEqual(changed, stored(points=(4, 0, 0, 4, 0, 4, 8, -0.0, 4)))
        self.assertEqual(layer.serialize(), stored())
        self.assertEqual(Navigation(changed).meshes, layer.meshes)  # numerical equality misses the marker
        report = compare_mesh(layer.meshes[9], Navigation(changed).meshes[9])
        self.assertEqual(report["nonlink"], [tile])
        self.assertEqual(report["counts"], {"vertices": 1})
        with self.assertRaisesRegex(ValueError, "positive zero"):
            Navigation(changed).signed_zero(9, tile, 2)
        with self.assertRaisesRegex(ValueError, "positive zero"):
            Navigation(stored(points=(4, 0, 0, 4, 0, 4, 8, 1, 4))).signed_zero(9, tile, 2)
        for index in [-1, True, 3]:
            with self.assertRaisesRegex(ValueError, "vertex index"):
                layer.signed_zero(9, tile, index)

    def test_elevation(self):
        raw = raster()[:-4] + struct.pack("<f", -317.333984375)
        layer = Passability(packed(raw))
        self.assertEqual(layer.lower_ulp(2, 1), packed(raw[:-4] + struct.pack("<f", -317.334014892578125)))
        self.assertEqual(layer.serialize(), packed(raw))
        for bad in [float("nan"), float("inf"), -float("inf"), -3.4028234663852886e38]:
            with self.assertRaisesRegex(ValueError, "invalid CPD elevation"):
                Passability(packed(raw[:-4] + struct.pack("<f", bad))).lower_ulp(2, 1)
        for xy in [(3, 0), (0, 2), (-1, 0), (0, False)]:
            with self.assertRaisesRegex(ValueError, "bad CPD cell"):
                layer.lower_ulp(*xy)

    def test_guards(self):
        parts = dict.fromkeys(reopen.PINS, b"")
        with self.assertRaisesRegex(ValueError, "bad quartet mode"):
            quartet.build("all", parts)
        for invalid in ({}, {**parts, "extra": b""}, {**parts, CPD: bytearray()}):
            with self.assertRaisesRegex(ValueError, "expected quartet bytes"):
                quartet.build("sob", invalid)
        with self.assertRaisesRegex(ValueError, "pin mismatch"):
            quartet.build("stock", parts)
        parts[GPD] = stored(mesh=0)
        fake = {k: identity(v)["sha256"] for k, v in parts.items()}
        with (
            patch.object(quartet, "pins", return_value=fake),
            patch.object(quartet, "TILE", (1, 0, 0)),
            patch.object(quartet, "VERTEX", 2),
        ):
            quartet.verify("stock", parts)
            with self.assertRaisesRegex(ValueError, "wrong GPD signed zero"):
                quartet.verify("combined", parts)

    def test_pins(self):
        self.assertEqual(quartet.pins("stock"), reopen.PINS)
        self.assertEqual(quartet.pins("combined"), quartet.EDITS)
        for key, mode in [(SOB, "sob"), (TED, "ted"), (CPD, "cpd"), (GPD, "gpd")]:
            self.assertNotEqual(quartet.EDITS[key], reopen.PINS[key])
            self.assertEqual(quartet.pins(mode), {**reopen.PINS, key: quartet.EDITS[key]})

    def test_synthetic_variants(self):
        raw = raster()[:-14] + struct.pack("<f", -1) + raster()[-10:]
        parts = {
            SOB: sob_sample().replace(b">4<", b">3<", 1).replace(b"1  2  3", b"1.000000  2  3", 1),
            TED: ted_sample(),
            CPD: packed(raw),
            GPD: stored(mesh=0),
        }
        edited = {
            SOB: parts[SOB].replace(b"1.000000  2  3", b"5.000000  2  3", 1),
            TED: ted_sample(colour=bytes(range(16)) + bytes([255, 255, 0]) + bytes(range(19, 24))),
            CPD: packed(raw[:-14] + struct.pack("<I", 0xBF800001) + raw[-10:]),
            GPD: stored(mesh=0, points=(4, 0, 0, 4, 0, 4, 8, -0.0, 4)),
        }
        with (
            patch.object(reopen, "PINS", {k: identity(v)["sha256"] for k, v in parts.items()}),
            patch.multiple(
                quartet,
                X=1,
                Y=1,
                TILE=(1, 0, 0),
                VERTEX=2,
                TARGET=5,
                EDITS={k: identity(v)["sha256"] for k, v in edited.items()},
            ),
        ):
            self._audit(parts)
            self.assertEqual(quartet.build("combined", parts), edited)
            self.assertEqual(quartet.build("stock", parts), parts)
            for k in parts:
                self.assertEqual(quartet.build(k.split(".")[-1], parts), {**parts, k: edited[k]})
            with (
                patch.object(Navigation, "signed_zero", return_value=parts[GPD]),
                self.assertRaisesRegex(ValueError, "pin mismatch"),
            ):
                quartet.build("gpd", parts)

    def _audit(self, parts):
        sample = Path(self.enterContext(tempfile.TemporaryDirectory()))
        root = sample / "SampleMods/SkirmishTestMap/Data/Art/Maps"
        for suffix, folder in ((SOB, "ServerObjects"), (TED, ""), (CPD, "Passability"), (GPD, "Passability")):
            target = root / folder / (reopen.STEM + suffix)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(parts[suffix])
        (report,) = cli("quartet", sample, "combined")
        self.assertEqual(report["before"]["start"], [1, 2, 3])
        self.assertEqual(report["after"]["start"], [5, 2, 3])
        self.assertEqual(report["after"]["cell"], [1, 1])
        self.assertEqual(report["after"]["bgra"], [255, 255, 0, 19])
        self.assertEqual(report["layers"][SOB]["offsets"], [parts[SOB].index(b"1.000000")])
        self.assertEqual(report["layers"][CPD]["offsets"], [len(raster()) - 14])
        self.assertEqual(len(report["layers"][TED]["offsets"]), 3)
        for value, reason in ((15, "outside playable bounds"), (8, "misaligned quartet")):
            with patch.object(quartet, "TARGET", value), self.assertRaisesRegex(ValueError, reason):
                cli("quartet", sample, "stock")

    def test_private_quartet(self):
        if "TWWF_SKIRMISH_SAMPLE" not in os.environ:
            self.skipTest("private sample not provisioned")
        sample = Path(os.environ["TWWF_SKIRMISH_SAMPLE"])
        parts = quartet.stock(sample)
        original = dict(parts)
        self.assertEqual(quartet.build("stock", parts), original)
        combined = quartet.build("combined", parts)
        for key, mode in [(SOB, "sob"), (TED, "ted"), (CPD, "cpd"), (GPD, "gpd")]:
            self.assertEqual(quartet.build(mode, parts), {**original, key: combined[key]})
        self.assertEqual(parts, original)
        quartet.verify("combined", {k: zlib.decompress(zlib.compress(v)) for k, v in combined.items()})
        with self.assertRaisesRegex(ValueError, "pin mismatch"):
            quartet.verify("combined", {**combined, GPD: original[GPD]})
        with self.assertRaisesRegex(ValueError, "pin mismatch"):
            quartet.build("combined", combined)
        (report,) = cli("quartet", sample, "combined")
        self.assertEqual(
            {k: v["after"]["bytes"] for k, v in report["layers"].items()},
            {SOB: 9213361, TED: 903235, CPD: 124438, GPD: 3341261},
        )
        self.assertEqual(report["after"]["start"][0], -8591.274414)
        self.assertEqual(report["after"]["elevation"], -317.334014892578125)
        self.assertEqual(report["after"]["cell"], [126, 129])
        self.assertEqual(report["after"]["bgra"], [255, 255, 0, 255])
        self.assertEqual(report["before"]["primary"], report["after"]["primary"])
        self.assertEqual(
            {k: v["offsets"] for k, v in report["layers"].items()},
            {SOB: [1725, 1726], TED: [2077451, 2077452, 2077453], CPD: [5679836], GPD: [8, 9, 10, 11, 103972]},
        )


load_tests = registered(Quartet)
