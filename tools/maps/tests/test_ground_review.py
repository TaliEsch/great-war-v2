"""Visual exceptions survive the stock-calibrated numerical gate."""

import json
import unittest
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import Mock, patch

import numpy as np

from tools.maps.mapformat import ground_review as gate
from tools.twwf.tests import registered


def _slope(value):
    low, high = 0.54, 1.5
    return dict(metric="s_loc_cv", min=low, max=high, value=value, status="PASS" if low <= value <= high else "FAIL")


def _path(x, y, end, width=320):
    return [(x, y, 0, width), (x, end, 0, width)]


class ReviewTest(unittest.TestCase):
    def test_road_exit(self):
        paths = [_path(-13640, 3150, 19000), _path(-13640, 4700, 19000)]
        result = gate.roads(paths, (838, 683), 31, -6880)
        self.assertEqual(result["ends"], [(0, -13640, 3150), (1, -13640, 4700)])
        self.assertFalse(result["cuts"])
        paths = [_path(0, 3150, 19000), _path(5, 4700, 19000)]
        self.assertTrue(gate.roads(paths, (838, 683), 31, -6880)["cuts"])

    def test_layout_side_extent(self):
        shape = (838, 745)
        edge = gate._edge([[-14880, -16760], [14880, 16760]], shape)
        self.assertEqual(edge, 14860)
        self.assertEqual(gate._edge([[-13660, -14880], [13660, 14880]], (745, 683)), 13640)
        with self.assertRaisesRegex(ValueError, "wrong paper bounds"):
            gate._edge([[-13660, -14860], [13660, 14860]], (745, 683))
        gaps = [_path(-14860, y, 16800) for y in (1724, 3460)]
        self.assertTrue(gate.roads(gaps, shape, 31, None)["cuts"])
        known = gate.roads(gaps, shape, 31, None, edge)
        self.assertEqual(len(known["ends"]), 2)
        self.assertFalse(known["cuts"])
        gaps = [_path(-14859, y, 16800) for y in (1724, 3460)]
        self.assertTrue(gate.roads(gaps, shape, 31, None, edge)["cuts"])
        with self.assertRaisesRegex(ValueError, "bounds"):
            gate._edge([[-14500, -16760], [14500, 16760]], shape)

    def test_wheel_marks_are_not_another_road(self):
        for gap in (243, 350):
            arm = _path(0, gap, 20000, 240)
            rut = _path(0, gap, 20000, 150)
            trunk = [(-16000, 0, 0, 240), (0, 0, 0, 240), (16000, 0, 0, 240)]
            result = gate.roads([rut[::-1], trunk, arm], (745, 683), 26, None)
            self.assertEqual(result["ends"], [(2, 0, gap)])
            self.assertFalse(result["cuts"])
        self.assertFalse(gate.roads([trunk, _path(0, 0, 20000)], (745, 683), 26, None)["ends"])

    def test_mouth(self):
        paths = [_path(10, -20000, -5360), _path(30, -5280, 20000, 360), _path(1300, -5280, 20000)]
        result = gate.roads(paths, (745, 683), 26, -5340)
        self.assertEqual(result["widths"], [((0, 10, 320), (1, 30, 360))])
        self.assertEqual(result["unpaired"], [(2, 1300, 320)])
        paths.append([(-600, 3000, 0, 200), (-600, 3500, 0, 200), (0, 3500, 0, 200)])
        self.assertEqual(gate.roads(paths, (745, 683), 26, None)["turns"], [(3, 90, -600, 3500)])

    def test_no_taper_into_empty_ground(self):
        for sign in (1, -1):
            z = np.zeros((838, 683))
            field = SimpleNamespace(shape=z.shape, heights={gate.ted.BASE: z})
            for y in (-6880, -6860, -6840):
                new = [(10450, sign * y, 0, 6), (10400, sign * -6240, 0, 240), (10230, sign * 19000, 0, 240)]
                paths = [_path(9500, sign * -19000, sign * -8040), new]
                with (
                    patch.object(gate.scene, "splines", return_value=paths),
                    patch.object(gate.scene, "knots", side_effect=lambda path: path),
                ):
                    result = gate.review(field, 31, 247, "north" if sign > 0 else "south")
                self.assertEqual(result["gaps"], [(1, 10450, sign * y)])
                self.assertTrue(result["failed"])
        for x, connected in ((10450, True), (13640, False)):
            paths = [_path(x, -6880, 19000, 150)]
            if connected:
                paths.append(_path(x, -6880, -19000, 150))
            self.assertFalse(gate.roads(paths, (838, 683), 31, -6880)["gaps"])

    def test_partners(self):
        seam = -5340
        stem = _path(0, -20000, -5340)
        for tip in (_path(0, -20000, -5340), _path(0, -5340, 20000, 150), _path(0, -5340, 20000, 299)):
            review = gate.roads([stem, tip], (745, 683), 26, -5340)
            self.assertIn((0, 0, 320), review["unpaired"])
            self.assertEqual(bool(review["widths"]), tip[0][1] == seam)
        paths = [stem, _path(0, -5340, 20000, 320), _path(0, -5340, 20000, 150)]
        review = gate.roads(paths, (745, 683), 26, -5340)
        self.assertFalse(review["widths"] or review["unpaired"])
        loop = stem[::-1] + _path(0, 1000, -5340)
        self.assertEqual(len(gate.roads([loop], (745, 683), 26, -5340)["unpaired"]), 2)

    def test_ridge(self):
        flat = np.zeros((838, 180))
        self.assertFalse(any(r["failed"] for r in gate._ridges(flat, 31, -6880)))
        flat[264:310, 80:100] = 30
        ridges = list(gate._ridges(flat, 31, -6880))
        self.assertEqual([r["start"] for r in ridges if r["failed"]], [-6000])

    def test_south(self):
        z = np.zeros((745, 180))
        field = SimpleNamespace(shape=z.shape, heights={gate.ted.BASE: z})
        paths = [_path(0, -2550, -19000), _path(5, -3950, -19000)]
        paths.append([(1000, -2100, 0, 200), (1000, -3000, 0, 200), (2000, -3000, 0, 200)])
        with (
            patch.object(gate.scene, "splines", return_value=paths),
            patch.object(gate.scene, "knots", side_effect=lambda path: path),
        ):
            result = gate.review(field, 26, 239, "south")
        self.assertTrue(result["failed"])
        self.assertTrue(result["look"])
        self.assertIn((2, 90, 1000, -3000), result["turns"])
        self.assertIn((2, 1000, -2100), result["ends"])
        self.assertEqual(result["cuts"], [[(0, 0, -2550), (1, 5, -3950)]])

    def test_whole_field_contrast(self):
        for value, status, look in (
            (0.509, "FAIL", False),
            (0.510, "LOOK", True),
            (0.539, "LOOK", True),
            (0.540, "PASS", False),
            (1.500, "PASS", False),
            (1.501, "FAIL", False),
        ):
            other = dict(metric="flat_lt003_pct", min=15.5, max=52, value=15.33, status="FAIL")
            original = [_slope(value), other.copy()]
            actual = gate.whole_field_checks(iter(original))
            expected = dict(_slope(value), min=0.51, status=status, render_review=look)
            if look:
                expected["approval"] = None
            self.assertEqual(actual, [expected, other])
            self.assertEqual(original, [_slope(value), other])
        with self.assertRaisesRegex(ValueError, "limits"):
            gate.whole_field_checks([dict(_slope(0.519), min=0.51)])

    def test_playable(self):
        def probe(z, row):
            self.assertEqual(join.RIM, 31)
            self.assertEqual(z.shape, (755, 693))
            self.assertEqual(z[row, 8], 123)
            self.assertEqual(z[0, 5], 12)
            return row

        z = np.zeros((745, 683))
        z[239, 3], z[4, 0] = 123, 12
        join = SimpleNamespace(RIM=31, evaluate_metrics=lambda n: n, measure_join_and_rims=Mock(side_effect=probe))
        terrain = SimpleNamespace(measure_window=lambda a: a.shape, evaluate_metrics=Mock(return_value=[_slope(0.519)]))
        result = gate._windows(z, 26, 239, (terrain, join))
        self.assertEqual([c.args[0] for c in terrain.evaluate_metrics.call_args_list], [(693, 631), (480, 631)])
        self.assertEqual(result["whole"], [_slope(0.519)])
        self.assertEqual(result["new"], [_slope(0.519)])
        self.assertEqual(result["join"], 244)
        self.assertEqual(join.RIM, 31)
        join.measure_join_and_rims.side_effect = ValueError("join")
        with self.assertRaisesRegex(ValueError, "join"):
            gate._windows(z, 26, 239, (terrain, join))
        self.assertEqual(join.RIM, 31)
        self.assertEqual(gate._windows(z, 26, 0, (terrain, join)), {"whole": result["whole"]})
        self.assertEqual(terrain.evaluate_metrics.call_args.args[0], (693, 631))


class BatchTest(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        self.meta = dict(
            map_id="V2_A",
            leaf="A",
            depth=0,
            shape=[745, 683],
            attack_direction="south",
            seam_row=0,
            parent_ted_path=None,
        )
        self.z = np.arange(745 * 683).reshape(745, 683)
        self.field = SimpleNamespace(shape=self.z.shape, heights={gate.ted.BASE: self.z})

    def inspect(self, bounds=None, **changes):
        meta = self.meta | changes
        layout = self.folder / "layout.json"
        grid = {"playable_rows": 693}
        if bounds is not None:
            grid["full_bounds_xy"] = bounds
        layout.write_text(json.dumps(dict(meta, grid=grid, shift_rows=480)))
        (self.folder / gate.finish.META).write_text(json.dumps(meta))
        with (
            patch.object(gate.finish, "members", return_value={"A.ted": b"x"}),
            patch.object(gate.ted, "Terrain", return_value=self.field),
            patch.object(gate, "_assess", return_value=1) as surface,
        ):
            self.assertEqual(gate.inspect(self.folder, layout, ()), 1)
            side = 13640 if bounds is not None else None
            surface.assert_called_once_with(b"x", meta, (26, side), (), None)

    def test_inspect(self):
        self.inspect()
        self.inspect([[-13660, -14880], [13660, 14880]], full_bounds=None)
        with self.assertRaises(ValueError):
            self.inspect(full_bounds=[])
        prior = dict(depth=1, seam_row=239, parent_ted_path="prior")
        with self.assertRaisesRegex(ValueError, "wrong predecessor"):
            self.inspect(depth=1, seam_row=239)
        with patch.object(gate.finish, "join", return_value=b"x") as verify:
            self.inspect(**prior)
            self.assertEqual(verify.call_args.args[-1], Path("prior"))
            verify.return_value = b"wrong"
            with self.assertRaisesRegex(ValueError, "masks changed"):
                self.inspect(**prior)
        with self.assertRaisesRegex(ValueError, "integer"):
            self.inspect(depth=True)

    def test_whole_field_look(self):
        with (
            patch.object(gate.ted, "Terrain", return_value=self.field),
            patch.object(gate, "review", side_effect=lambda *_: dict(failed=False, look=False)),
        ):
            terrain = SimpleNamespace(measure_window=len, evaluate_metrics=lambda _: [_slope(0.519)])
            result = gate.surface(b"x", self.meta, 26, (terrain, None))
            self.assertTrue(result["failed"])
            self.assertTrue(result["look"])
            entry = dict(reviewer="Desk", approved=True, terrain=result["sha256"], comparison="a" * 64)
            path = self.folder / "reviews.json"
            path.write_text(json.dumps({"V2_A": entry}))
            signed = gate._assess(b"x", self.meta, (26, None), (terrain, None), gate.read_reviews(path))
            self.assertFalse(signed["failed"])
            self.assertTrue(signed["look"])
            self.assertEqual(signed["metrics"]["whole"][0]["approval"], entry)
            with self.assertRaisesRegex(ValueError, "stale"):
                gate._assess(b"y", self.meta, (26, None), (terrain, None), gate.read_reviews(path))
            path.write_text('{"V2_A":{}, "V2_A":{}}')
            with self.assertRaisesRegex(ValueError, "duplicate"):
                gate.read_reviews(path)

    def test_named_review(self):
        identity = "field", sha256(b"field").hexdigest()
        sign = dict(reviewer="Desk", terrain=identity[1], comparison="a" * 64, approved=True)
        for change in (dict(reviewer=" "), dict(approved=1), dict(comparison=""), dict(extra=1)):
            with self.assertRaises(ValueError):
                gate.whole_field_checks([_slope(0.532)], identity=identity, reviews={"field": sign | change})
        wrong = gate.whole_field_checks([_slope(0.532)], identity=identity, reviews={"other": sign})
        self.assertEqual(wrong[0]["status"], "LOOK")
        flat = dict(metric="flat_lt003_pct", min=15.5, max=52, value=15.33, status="FAIL")
        for score, status in ((0.479, "FAIL"), (0.532, "PASS"), (1.501, "FAIL")):
            actual = gate.whole_field_checks([_slope(score), flat], identity=identity, reviews={"field": sign})
            self.assertEqual([c["status"] for c in actual], [status, "FAIL"])

    def test_reversed_failure(self):
        with (
            patch.object(gate.ted, "Terrain", return_value=self.field),
            patch.object(gate, "review", return_value={"failed": False}),
            patch.object(gate, "_windows", return_value={"whole": [_slope(0.479)]}) as windows,
        ):
            self.assertTrue(gate.surface(b"x", self.meta, 26, ())["failed"])
            np.testing.assert_array_equal(windows.call_args.args[0], self.z[::-1] * gate.ted.STEP)

    def test_calibration(self):
        with self.assertRaisesRegex(ValueError, "13 stock"):
            gate.calibration(self.folder, ())
        for n in range(13):
            (self.folder / f"FAR_{n}_1916.TED").touch()
        metrics = [dict(metric=str(n), status="PASS", min=0, max=40, value=n) for n in range(20)]
        metrics[0] = _slope(0.558)
        terrain = SimpleNamespace(measure_window=len, evaluate_metrics=lambda _: metrics[:12])
        join = SimpleNamespace(RIM=31, evaluate_metrics=lambda _: metrics[12:], measure_join_and_rims=Mock())
        with patch.object(gate.ted, "Terrain", return_value=self.field):
            probes = terrain, join
            result = gate.calibration(self.folder, probes)
            self.assertEqual(result["14"]["stock"], [14, 14])
            slope = dict(stock=[0.558, 0.558], limits=[0.51, 1.5], stock_limits=[0.54, 1.5], fresh_limits=[0.54, 1.5])
            self.assertEqual(result["s_loc_cv"], slope)
            metrics[0] = _slope(0.539)
            with self.assertRaisesRegex(ValueError, "failed s_loc_cv"):
                gate.calibration(self.folder, probes)
            metrics[0] = _slope(0.540)
            metrics[14]["status"] = "FAIL"
            with self.assertRaisesRegex(ValueError, "failed 14"):
                gate.calibration(self.folder, probes)

    def test_batch(self):
        with (
            patch("sys.argv", ["review", "stock", "layout", "field1", "field2"]),
            patch.object(gate, "_probes"),
            patch.object(gate, "calibration", return_value={}),
            patch.object(gate, "inspect", side_effect=[{"failed": True}, {"failed": False}]) as inspect,
            patch("builtins.print"),
        ):
            self.assertEqual(gate.main(), 1)
            self.assertEqual(inspect.call_count, 2)
            self.assertEqual([c.kwargs["reviews"] for c in inspect.call_args_list], [None, None])
            path = self.folder / "reviews.json"
            reviews = {"field1": {"approved": False}}
            path.write_text(json.dumps(reviews))
            inspect.reset_mock()
            inspect.side_effect = [{"failed": True}, {"failed": False}]
            with patch("sys.argv", ["review", "stock", "layout", "field1", "field2", "--reviews", str(path)]):
                self.assertEqual(gate.main(), 1)
            self.assertEqual([c.kwargs["reviews"] for c in inspect.call_args_list], [reviews, reviews])


load_tests = registered(ReviewTest, BatchTest)
