"""Synthetic dated terrain, binary controls, finished XML and pad evidence."""

import io
import json
import unittest
from contextlib import redirect_stdout
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import patch

import numpy as np

from tools.maps.mapformat import ch, field_recipe
from tools.maps.mapformat import command_grade as grade
from tools.twwf.tests import registered

from .test_mapformat import field
from .test_scene import _prop
from .test_ted import _micro, _sample


def _binary(tag, value):
    if isinstance(value, bytes):
        return ch.PAIR.pack(tag, len(value)) + value
    return ch.PAIR.pack(tag, 2**31 + len(value)) + b"".join(_binary(*child) for child in value)


def _control(north, kind="CAPTURE_POINT_ALLIED_01"):
    child = [(3, _micro(11, kind)), (4, [(grade.scene.TRANSFORM, b"\0\x0c" + grade.scene.XYZ.pack(400, 0, 0))])]
    parent = _prop("SPAWNER", 3, 5000)  # deliberately off the field
    parent[1].append((141, [(3799588479, [(1, [(2, child)])])]))
    nodes = [_prop(grade.MARKER, 1, -400), _prop(grade.MARKER, 2, north), parent]
    return ch.encode(_binary(140, nodes), ch.PACKED)


class StockTest(unittest.TestCase):
    def test_projection_and_mean(self):
        # Half steps round to even on both axes. A lone spike must not set the cap.
        slope = np.zeros((12, 18))
        slope[9, 5] = 1
        slope[10, 6] = 9
        sample = grade._pad(slope, (0, 0))
        self.assertEqual((sample["row"], sample["column"], sample["mean"]), (6, 8, 1 / 49))
        y, x = np.indices((12, 18))
        data = _sample(shape=(18, 12), heights=(3 * x + 4 * y).flat, colour=bytes(864), material=bytes(216))
        np.testing.assert_array_equal(grade._gradient(data), np.full((12, 18), 5 * 0.048828125 / 40))

    def test_short_type(self):
        with self.assertRaisesRegex(ValueError, "truncated control type"):
            grade._object([(126, b"\x03\x01\x00")])

    def test_incomplete_pads(self):
        slope = np.zeros((31, 31))
        for xy in ((520, 0), (0, -520), (np.inf, 0), (0, np.nan), (True, 0)):
            with self.subTest(xy=xy), self.assertRaises(ValueError):
                grade._pad(slope, xy)
        sites = list(grade._stock_sites(_control(400)))
        for bad in (sites[1:], sites[:-1], [*sites, sites[0]], [*sites, (grade.MARKER, (0, 300))]):
            with self.assertRaises(ValueError):
                grade._samples(slope, bad)
        slope[15, 25] = np.nan
        with self.assertRaisesRegex(ValueError, "invalid pad"):
            grade._samples(slope, sites)
        for data in (_control(np.nan), _control(400, grade.MARKER), _control(400)[:-1]):
            with self.assertRaises(ValueError):
                list(grade._stock_sites(data))

    def test_v1_and_both_sides(self):
        root = Path(self.enterContext(TemporaryDirectory()))
        ted = root / "FAR_A_1916.TED"
        ted.write_bytes(b"dated")
        for suffix, y in [("000_ALLIED", 160), ("000_GERMAN", 200), ("V1_000_ALLIED", 400)]:
            (root / f"FAR_A_{suffix}_CTRL.SOB").write_bytes(_control(y))
        files = sorted(root.iterdir())
        data = b"".join(p.name.encode() + b"\0" + sha256(p.read_bytes()).digest() for p in files)
        self.enterContext(patch.multiple(grade, STOCK=sha256(data).hexdigest(), TERRAINS=1, CONTROLS=3, STOCK_FLAGS=3))
        slope = np.zeros((31, 31))
        slope[25, 15] = 7
        slope[15, 25] = 49  # flag, never the HQ limit
        with patch.object(grade, "_gradient", return_value=slope) as read:
            report = grade.calibrate(root)
            read.assert_called_once_with(b"dated")
        self.assertEqual(len(report["layers"]), 3)
        self.assertEqual(report["layers"][0]["flags"]["CAPTURE_POINT_ALLIED_01"]["mean"], 1)
        self.assertEqual(report["layers"][0]["spacing"]["status"], "FAIL")
        self.assertAlmostEqual(report["layers"][0]["spacing"]["minimum"], np.hypot(400, 160))
        winner = report["winner"]
        self.assertEqual(winner["control"], "FAR_A_V1_000_ALLIED_CTRL.SOB")
        self.assertEqual((winner["terrain"], winner["side"], winner["mean"]), (ted.name, "N", 7 / 49))
        for path in files:
            moved = path.rename(root / path.name.replace("FAR_A", "FAR_B"))
            with self.assertRaisesRegex(ValueError, "incomplete"):
                grade.calibrate(root)
            moved.rename(path)
        files[-1].unlink()
        with self.assertRaisesRegex(ValueError, "incomplete"):
            grade.calibrate(root)


def _xml(index, kind, xy, child=""):
    tag, meta, component, prefix = "125", "126", "141", "GameModeClass::MAP_OBJECT_"
    if kind.startswith("CAPTURE_POINT_"):
        prefix = "SPAWNER_OBJECT_"
        tag, meta, component = (prefix + key for key in ("CHUNK", "VARIABLES_CHUNK", "COMPONENT_CHUNK"))
    header = field(prefix + "TYPE_NAME_MICROCHUNK", kind, "String") + field(prefix + "EDITOR_ID_MICROCHUNK", index)
    point = field("POSITION_DATAPACK_CHUNK", f"{xy[0]} {xy[1]} 0", "Vector3")
    return (
        f'<Chunk Name="{tag}"><Chunk Name="{meta}">{header}</Chunk>'
        f'<Chunk Name="{component}"><Chunk>{point}{child}</Chunk></Chunk></Chunk>'
    )


class FieldTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(TemporaryDirectory())) / "hill-d1"
        (self.root / "input").mkdir(parents=True)
        (self.root / "clean").mkdir()
        meta = dict(leaf="V2_HILL_1916", depth=1, shape=[321, 321], map_id=self.root.name, flags_per_side=[2, 2])
        (self.root / "clean" / grade.finish.META).write_text(json.dumps(meta))
        hqs = {"S": dict(xy=[0, -6000]), "N": dict(xy=[0, 6000])}
        flags = {side: [dict(xy=[x, y]) for x in (-3000, 3000)] for side, y in [("south", -2000), ("north", 2000)]}
        self.layout = self.root / "input" / "hill-d1.json"
        self.spec = dict(meta, hqs=hqs, flags=flags)
        self.layout.write_text(json.dumps(self.spec))
        objects = [_xml(i, grade.MARKER, h["xy"]) for i, h in enumerate(hqs.values())]
        for side, group in zip(("ALLIED", "GERMAN"), flags.values(), strict=True):
            for n, point in enumerate(group, 1):
                capture = _xml(len(objects) + 10, f"CAPTURE_POINT_{side}_0{n}", point["xy"])
                objects.append(_xml(len(objects), "SPAWNER", (0, 0), capture))
        header = "".join(
            field(f"GameModeClass::MAP_{k}_CHUNK", v)
            for k, v in [
                ("WIDTH", 12840),
                ("HEIGHT", 12840),
                ("MIN_BOUNDS", "-6420 -6420 0"),
                ("MAX_BOUNDS", "6420 6420 0"),
            ]
        )
        self.xml = f"<ChunkFile><Chunk>{header}</Chunk>{''.join(objects)}</ChunkFile>".encode()
        self.files = {"V2_HILL_1916.ted": b"height", "V2_HILL_1916_CTRL.sob": self.xml}
        self.slope = np.zeros((321, 321))
        self.slope[160, 160] = 49  # all spawner origins
        self.enterContext(patch.object(grade.finish, "members", return_value=self.files))
        self.enterContext(patch.object(grade, "_gradient", return_value=self.slope))

    def test_deployment_distance(self):
        result = grade._review(self.root, 0.11)
        self.assertEqual(result["status"], "PASS")
        self.assertEqual(result["checks"]["spacing"]["minimum"], 5000)
        self.spec["flags"]["south"][0]["xy"][0] += 1
        self.layout.write_text(json.dumps(self.spec))
        self.files["V2_HILL_1916_CTRL.sob"] = self.xml.replace(b"-3000 -2000 0", b"-2999 -2000 0")
        failed = grade._review(self.root, 0.11)
        self.assertEqual(failed["status"], "FAIL")
        gap = failed["checks"]["spacing"]
        self.assertEqual((gap["status"], gap["hq"], gap["flag"]), ("FAIL", "S", "CAPTURE_POINT_ALLIED_01"))

    def test_both_headquarters(self):
        spec = SimpleNamespace(
            hqs={k: SimpleNamespace(**v) for k, v in self.spec["hqs"].items()},
            flags_north=[SimpleNamespace(**v) for v in self.spec["flags"]["north"]],
            flags_south=[SimpleNamespace(**v) for v in self.spec["flags"]["south"]],
        )
        field_recipe.check_flags(spec)
        spec.flags_north.append(SimpleNamespace(xy=(7000, 1000)))
        spec.flags_south.append(SimpleNamespace(xy=(-7000, -1000)))
        field_recipe.check_flags(spec)
        for point, side in [((0, 1000.01), "N"), ((0, -1010), "S")]:
            spec.flags_north[-1].xy = point
            with self.assertRaisesRegex(ValueError, f"flag N3 too near HQ {side}"):
                field_recipe.check_flags(spec)
        spec.flags_north[-1].xy = (0, np.nan)
        with self.assertRaisesRegex(ValueError, "invalid flag spacing"):
            field_recipe.check_flags(spec)

    def test_independent_caps(self):
        self.slope[10, 160] = 4.9
        result = grade._review(self.root, 0.11)
        self.assertEqual(result["legacy_site_pad_max_slope"]["status"], "FAIL")
        self.assertEqual(result["status"], "PASS")
        self.assertEqual(grade._review(self.root, 0.09)["status"], "FAIL")
        self.slope[110, 85] = 0.085001 * 49
        failed = grade._review(self.root, 0.11)
        self.assertEqual(failed["status"], "FAIL")
        self.assertEqual(failed["checks"]["flag"]["status"], "FAIL")
        self.assertEqual(grade._check(0.085, grade.LEGACY)["status"], "PASS")

    def test_missing_or_stale(self):
        for kind in (b"MARKER_PLAYER_START", b"CAPTURE_POINT_GERMAN_01"):
            self.files["V2_HILL_1916_CTRL.sob"] = self.xml.replace(kind, b"OTHER", 1)
            with self.assertRaises(ValueError):
                grade._review(self.root, 0.12)
        self.files["V2_HILL_1916_CTRL.sob"] = self.xml
        a, b = self.spec["flags"].values()
        self.spec["flags"] = dict(attacker=dict(enumerate(a)), defender=dict(enumerate(b)))
        self.layout.write_text(json.dumps(self.spec))
        self.assertEqual(grade._review(self.root, 0.12)["status"], "PASS")
        a[0]["xy"][0] += 1
        self.layout.write_text(json.dumps(self.spec))
        with self.assertRaisesRegex(ValueError, "flag mismatch"):
            grade._review(self.root, 0.12)

    def test_batch(self):
        with (
            patch("sys.argv", ["command_grade", "stock", "hill-d1", "hill-d2"]),
            patch.object(grade, "calibrate", return_value={"winner": {"mean": 0.1}}),
            patch.object(grade, "_review", side_effect=[{"status": "FAIL"}, {"status": "PASS"}]),
            redirect_stdout(io.StringIO()) as out,
        ):
            self.assertEqual(grade.main(), 1)
            self.assertEqual([f["status"] for f in json.loads(out.getvalue())["fields"]], ["FAIL", "PASS"])


load_tests = registered(StockTest, FieldTest)
