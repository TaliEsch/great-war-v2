"""A stock spike needs the complete influence region of both density samples."""

import io
import json
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import patch

import numpy as np

from tools.maps.mapformat import crater_rows as cr
from tools.twwf.tests import registered


class WindowTest(unittest.TestCase):
    def setUp(self):
        self.stock = np.arange(240 * 100, dtype=np.int16).reshape(240, 100)
        self.heights = np.zeros_like(self.stock)
        self.heights[:110] = self.stock[100:210]
        self.steps = np.zeros(162)
        self.steps[11] = 3.85

    def review(self, steps=None):
        prior = self.steps if steps is None else steps
        with patch.object(cr, "_steps", side_effect=[self.steps, prior, self.steps / 2]):
            return cr._report(self.heights, self.stock, (31, 110, 100), None)

    def test_clipped_edge(self):
        result = self.review()
        self.assertFalse(result["failed"])
        self.assertEqual(result["copied_over_limit"], [dict(row=42, stock_row=142, peak=3.85, stock=3.85)])
        with self.assertRaisesRegex(ValueError, "mismatch"):
            self.review(self.steps - 1)

    def test_one_changed_sample(self):
        for row in (31, 92):
            self.heights[row, 51] += 1
            self.assertTrue(self.review()["failed"])
            self.heights[row, 51] -= 1
        self.heights[93, 51] += 1
        self.assertFalse(self.review()["failed"])

    def test_new_or_mixed_strip(self):
        self.steps[29] = cr.LIMIT
        self.assertFalse(self.review()["failed"])
        self.steps[29] += 0.001
        self.assertTrue(self.review()["failed"])
        self.steps[141] = 4.1
        self.assertEqual(self.review()["other_peak"], 4.1)

    def test_compact_edge(self):
        heights = np.zeros((180, 102), dtype=int)
        heights[26, 26] = -100
        heights[26, 27] = -90  # not a local minimum
        heights[73, 47] = -60  # shallower than three units

        def smooth(z, sigma):
            self.assertEqual(sigma, 5)
            self.assertEqual(z.shape, (128, 50))
            self.assertEqual(z[0, 0], -100 * cr.ted.STEP)
            return np.zeros_like(z)

        def minima(z, size):
            self.assertEqual(size, 5)
            windows = np.lib.stride_tricks.sliding_window_view(np.pad(z, 2, mode="symmetric"), (5, 5))
            return windows.min(axis=(2, 3))

        def density(holes, size):
            self.assertEqual(size, 25)
            self.assertEqual(holes.sum(), 1)
            windows = np.lib.stride_tricks.sliding_window_view(np.pad(holes, 12, mode="symmetric"), (25, 25))
            return windows.mean(axis=(2, 3))

        nd = SimpleNamespace(gaussian_filter=smooth, minimum_filter=minima, uniform_filter=density)
        steps = cr._steps(heights, 26, nd)
        np.testing.assert_allclose(steps, [1] * 12 + [0.5] + [0] * 99)
        with self.assertRaisesRegex(ValueError, "crop"):
            cr._report(heights, heights, (26, 26, 100), nd)

        short = heights[: 52 + cr.STRIDE]
        with self.assertRaisesRegex(ValueError, "crop"):
            cr._report(short, short, (26, 32, 10), nd)

    def test_field(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp) / "ridge"
            (root / "input").mkdir(parents=True)
            (root / "clean").mkdir()
            spec = dict(map_id="ridge", leaf="V2_A", depth=1, previous_map="FAR_A", rim_cells=26, shift_rows=104)

            def read(**changes):
                record = dict(spec, seam_row=110, attack_direction="north") | changes
                (root / "input/ridge.json").write_text(json.dumps(record))
                (root / "clean" / cr.finish.META).write_text(json.dumps(record))
                return cr.check(Path(tmp), root, None)

            def terrain(data):
                z = self.stock if data == b"old" else self.heights
                return SimpleNamespace(shape=z.shape, heights={cr.ted.BASE: z})

            with (
                patch.object(cr.finish, "members", return_value={"V2_A.ted": b"fresh"}),
                patch.object(cr.command_grade, "_inventory", return_value={"FAR_A_1916.TED": b"old"}),
                patch.object(cr.ted, "Terrain", side_effect=terrain),
                patch.object(cr.finish, "join", return_value=b"fresh") as join,
                patch.object(cr, "_report") as report,
            ):
                for direction, step in (("north", 1), ("south", -1)):
                    read(attack_direction=direction)
                    current, stock, span, _ = report.call_args.args
                    self.assertEqual(span, (26, 110, 104))
                    np.testing.assert_array_equal(current, self.heights[::step])
                    np.testing.assert_array_equal(stock, self.stock[::step])
                for changes in (
                    dict(depth=True),
                    dict(depth=2),
                    dict(previous_map=None),
                    dict(map_id="other"),
                    dict(previous_map="x"),
                ):
                    with self.assertRaises(ValueError):
                        read(**changes)
                join.return_value = b"changed"
                with self.assertRaisesRegex(ValueError, "changed masks"):
                    read()

    def test_failed_report(self):
        output = io.StringIO()
        with (
            patch("sys.argv", ["crater_rows", "stock", "field"]),
            patch.object(cr, "import_module"),
            patch.object(cr, "check", return_value={"failed": True}),
            redirect_stdout(output),
            self.assertRaisesRegex(ValueError, "new crater band"),
        ):
            cr.main()
        self.assertEqual(json.loads(output.getvalue()), {"failed": True})


load_tests = registered(WindowTest)
