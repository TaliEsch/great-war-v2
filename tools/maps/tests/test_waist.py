"""Independent SHARED claims, midpoint ties and a stock gap without native placement."""

import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from xml.etree import ElementTree as ET

import numpy as np

from tools.maps import skirmish
from tools.maps.mapformat.sob import Objects
from tools.maps.mapformat.waist import waist
from tools.twwf.tests import registered

from .test_mapformat import sample
from .test_occupancy import _band
from .test_probes import cli
from .test_territory import chunk, field, fixture


def _layer(kinds, values=None):
    root, raw = fixture()
    header = root.find("Chunk")
    root.remove(root.find("Raw"))
    for tag, value in (("MIN", "-12440 -15540 0"), ("MAX", "12440 15540 0")):
        field(header, f"GameModeClass::MAP_{tag}_BOUNDS_CHUNK", 1, "Vector3", value)
    if values is None:
        main = root.find('.//Chunk[@Name="TERRAIN_REGION_MAIN_CHUNK"]')
        main.remove(main.find('Chunk[@Name="TERRAIN_REGION_INSTANCE_LIST_CHUNK"]'))
    else:
        raw.text = values.tobytes().hex().upper()
    for key, kind in enumerate(kinds):
        obj = chunk(root, "125", 125)
        meta = chunk(obj, "126", 126)
        field(meta, "GameModeClass::MAP_OBJECT_EDITOR_ID_MICROCHUNK", 1, "Int32", key)
        field(meta, "GameModeClass::MAP_OBJECT_TYPE_NAME_MICROCHUNK", 2, "String", kind)
        position = chunk(chunk(obj, "141", 141), "0", 0)
        field(position, "POSITION_DATAPACK_CHUNK", 3, "Vector3", f"{key} 1400 0")
    return ET.tostring(root)


class Waist(unittest.TestCase):
    def test_only_bit_removals(self):
        obj = Objects(Path("example.sob"), sample())
        self.assertEqual(obj.regions(obj.cells), obj.data)
        for bad in [obj.cells.T, obj.cells.astype("u1"), None]:
            with self.assertRaisesRegex(ValueError, "bad region grid"):
                obj.regions(bad)
        for bad in [obj.cells ^ 1, obj.cells ^ (1 << 63)]:
            with self.assertRaisesRegex(ValueError, "declared bit removals"):
                obj.regions(bad)

    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))

    def test_ctrl_guards(self):
        sob, cpd, ctrl = (self.root / ("a_" + s) for s in ("SHARED.sob", "SHARED.cpd", "CTRL.sob"))
        cells = np.zeros((838, 683), dtype="<u8")
        cells[429, 354] = 1 << 21
        sob.write_bytes(_layer([skirmish.MAGNET] * 10, cells))
        cpd.write_bytes(_band())
        (empty,) = cli("waist", sob, cpd, 0, 40)
        self.assertEqual(empty["midpoints"], {})
        self.assertEqual(empty["counts"], dict(claim_seam=0, cpd_seam=0, claimed=0, clear_pair=0))
        controls = [skirmish.MARKER] * 2 + list(skirmish.CLAIMS)
        for unexpected in ("CAPTURE_POINT_ALLIED_03", "CAPTURE_POINT_GERMAN_03", "CAPTURE_POINT_UNKNOWN"):
            ctrl.write_bytes(_layer([*controls, unexpected]))
            with self.assertRaisesRegex(ValueError, "unexpected anchors"):
                waist(sob, cpd, 400, 440, ctrl)
        ctrl.write_bytes(_layer(controls, cells))
        with self.assertRaisesRegex(ValueError, "claims on CTRL"):
            waist(sob, cpd, 400, 440, ctrl)
        ctrl.write_bytes(_layer(controls).replace(b"-12440 ", b"-12400 "))
        with self.assertRaisesRegex(ValueError, "different CTRL frame"):
            waist(sob, cpd, 400, 440, ctrl)
        with self.assertRaisesRegex(ValueError, "different CTRL stem"):
            waist(sob, cpd, 400, 440, sob)

    def test_cut(self):
        root = self.root
        sob, cpd, ctrl = (root / ("a_" + s) for s in ("SHARED.sob", "SHARED.cpd", "CTRL.sob"))
        magnets = [skirmish.MAGNET] * 10
        cells = np.zeros((838, 683), dtype="<u8")
        cells[429, 354] = 2**63 + 1 + (1 << 21)
        cells[430, 354] = 1 << 20
        cells[428, 354] = 1 << 25
        sob.write_bytes(_layer(magnets, cells))
        ctrl.write_bytes(_layer([skirmish.MARKER] * 2 + list(skirmish.CLAIMS)))
        cpd.write_bytes(_band())
        with patch("tools.maps.mapio.DROPS", root):
            (report,) = cli("waist", sob, cpd, 400, 440, "--cut", ctrl)
        self.assertEqual(report["counts"]["claim_seam"], 1)
        self.assertEqual(report["counts"]["claimed"], 1)
        self.assertEqual(report["changed"], 1)
        self.assertEqual(report["midpoints"], {"420": 26})
        edited = Path(report["output"])
        cells[429, 354] = 2**63 + 1
        self.assertTrue(edited.read_bytes() == _layer(magnets, cells))
        with self.assertRaisesRegex(ValueError, "already neutral"):
            waist(edited, cpd, 400, 440, ctrl)
        for limits, reason in [((400, 421), "align gap"), ((400, 1440), "anchor in gap"), ((0, 0), "cell centres")]:
            with self.assertRaisesRegex(ValueError, reason):
                waist(sob, cpd, *limits, ctrl)
        cells[429, 354] = 3 << 20
        sob.write_bytes(_layer(magnets, cells))
        with self.assertRaisesRegex(ValueError, "overlapping claims"):
            waist(sob, cpd, 400, 440)

    @unittest.skipUnless("TWWF_SKIRMISH_SAMPLE" in os.environ, "private sample not provisioned")
    def test_skirmish(self):
        root = Path(os.environ["TWWF_SKIRMISH_SAMPLE"]) / "SampleMods/SkirmishTestMap/Data/Art/Maps"
        (sob,) = (root / "ServerObjects").glob("*SHARED.sob")
        (ctrl,) = sob.parent.glob("*CTRL.sob")
        cpd = root / "Passability" / sob.with_suffix(".cpd").name
        report, data = waist(sob, cpd, -2400, 2400, ctrl)
        self.assertEqual(report["changed"], 10698)
        self.assertEqual(
            report["after"],
            dict(bytes=9305926, sha256="3441520df5c91070f2562cb3c3cd0923aac6e204ba0a438f8fd02b2b9a829db0"),
        )
        self.assertEqual(report["counts"]["claimed"], 19)
        self.assertEqual(report["witnesses"]["Capturable_Region_Allied_02"], [3860, -1980])
        layer = Objects(sob, data)
        self.assertFalse((layer.cells[359:479] & (255 << 20)).any())

    @unittest.skipUnless("TWWF_SLICE_MAPS" in os.environ, "private slice export not provisioned")
    def test_native(self):
        for visit, low in [("RIDGE", 3200), ("VALE", -8000)]:
            for suffix in ("SRC_SHARED", "SHARED"):
                path = Path(os.environ["TWWF_SLICE_MAPS"]) / f"V2_THIONVILLE_{visit}_{suffix}.sob"
                (report,) = cli("waist", path, path.with_suffix(".cpd"), low, low + 4800)
                self.assertEqual(sum(report["claims"].values()), 0)
                self.assertEqual(sum(report["midpoints"].values()), 153)
                self.assertEqual(report["counts"], dict(claim_seam=0, cpd_seam=0, claimed=0, clear_pair=141))


load_tests = registered(Waist)
