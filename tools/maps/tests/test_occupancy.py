"""Matched CPD/GPD calibrations. Private trials require an explicit opt-in directory."""

import os
import struct
import tempfile
import unittest
from pathlib import Path

import numpy as np

from tools.maps.mapformat import calibration
from tools.twwf.tests import registered

from .test_cpd import packed, raster
from .test_gpd import stored
from .test_probes import cli


def _pair(folder, stem):
    return [folder / (stem + ext) for ext in (".cpd", ".gpd")]


def _band():
    # Independent dry VALE frame by known half-open raster addresses.
    primary = np.zeros((683, 838, 9), dtype="u1")
    primary[30:652, 59:499, 2] = 2
    primary[56:626, 85:473, 2] = 0
    header = bytearray(raster()[:48])
    struct.pack_into("<I", header, 20, 838)
    struct.pack_into("<I", header, 28, 683)
    secondary = bytes(683 * 838 * 5)
    return packed(
        header
        + struct.pack("<II", 4, primary.nbytes)
        + primary.tobytes()
        + struct.pack("<II", 3, len(secondary))
        + secondary
    )


class Borders(unittest.TestCase):
    def test_synthetic(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        cpd, gpd = _pair(root, "test")
        cpd.write_bytes(_band())
        gpd.write_bytes(stored(points=(-40000, 0, -40000, -40000, 0, 80000, 80000, 0, -40000)))
        (report,) = cli("border", "VALE", cpd, gpd)
        self.assertEqual(report["ring"]["count"], 52520)
        self.assertEqual(report["lanes"][0], [[1, 13], [0, 17]])
        self.assertEqual(report["lanes"][3], [[1, 14], [0, 16]])
        mesh = report["meshes"]["9"]
        self.assertEqual(mesh["lanes"], [[[1, 30]]] * 10)
        self.assertEqual(mesh["west"], 440)
        self.assertEqual(mesh["east"], 440)
        self.assertEqual(mesh["border"], report["ring"])
        self.assertEqual(mesh["core_missing"], {"count": 0})
        with self.assertRaisesRegex(ValueError, "reserve frame"):
            cli("border", "RIDGE", cpd, gpd)
        cpd.write_bytes(packed(raster()))
        with self.assertRaisesRegex(ValueError, "shape"):
            cli("border", "VALE", cpd, gpd)

    @unittest.skipUnless("TWWF_RESERVE_RUNS" in os.environ, "private reserve saves not provisioned")
    def test_matched_reserve(self):
        root = Path(os.environ["TWWF_RESERVE_RUNS"])
        old, new = [
            _pair(root / f"reserve-{tag}" / "copy", Path(calibration.SHARED).stem) for tag in ("control", "edit")
        ]
        (report,) = cli("occupancy", *new, "--before", *old)
        self.assertEqual(report["changed"], 2014)
        for ids, kept, margin in [
            ((0, 14, 16, 19), 0, 337),
            ((13, 18), 0, 520),
            ((3, 21), 38, 0),
            ((1, 2, 15, 17, 20), 2014, 0),
        ]:
            for k in ids:
                transition = report["meshes"][str(k)]["transition"]
                self.assertEqual(transition["before_inside"], 2014)
                self.assertEqual(transition["after_inside"], kept)
                self.assertEqual(transition["lost_outside"], margin)
                self.assertEqual(transition["gained"], 0)

    @unittest.skipUnless("TWWF_SLICE_MAPS" in os.environ, "private native Thionville exports not provisioned")
    def test_native_save(self):
        root = Path(os.environ["TWWF_SLICE_MAPS"])
        dry = _pair(root, "V2_QC_PORTAL_SHARED")
        for visit in ("VALE", "RIDGE"):
            stem = "V2_THIONVILLE_" + visit
            source, shared, control = [_pair(root, stem + suffix) for suffix in ("_SRC_SHARED", "_SHARED", "_CTRL")]
            self.assertEqual(source[0].read_bytes(), shared[0].read_bytes())
            self.assertEqual(source[1].read_bytes(), dry[1].read_bytes())
            cli("occupancy", *control, "--reference", *dry)
            (report,) = cli("border", visit, *shared)
            self.assertEqual(report["ring"]["count"], 52520)
            meshes = report["meshes"]
            for keys, count in [((0, 13, 14, 16, 18, 19), 0), ((3, 21), 1191), ((1, 15, 17, 20), 50760), ((2,), 52080)]:
                for k in keys:
                    mesh = meshes[str(k)]
                    self.assertEqual(mesh["border"]["count"], count)
                    self.assertEqual(mesh["east"], 440 if k in (2, 3, 21) else 0)
                    self.assertEqual(mesh["west"], 0)
                    for lane in mesh["lanes"]:
                        self.assertEqual(lane[-1][0], 1)
            (marks,) = cli("zones", shared[0].with_suffix(".sob"), shared[0])
            self.assertEqual(len(marks["points"]), 10)
            for pt in marks["points"]:
                self.assertEqual(pt["primary"][1:3], [0, 2])
                self.assertEqual(len(pt["regions"]), 1)


load_tests = registered(Borders)
