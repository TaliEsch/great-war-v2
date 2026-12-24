"""Paper woods belong to the corridor, not to an individual depth."""

import json
import unittest
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import patch

import numpy as np

from tools.maps.mapformat import copse
from tools.twwf.tests import registered


def _survey(n):
    grid = dict(
        origin_en=[1, 2],
        bearing_deg_clockwise_from_north=150,
        playable_footprint=dict(corridor_y_center=22400 * n),
        raster_shape_rows_cols=[838, 683],
        playable_shape_rows_cols=[776, 621],
        crs="EPSG:2154",
        metres_per_cell=4,
        shift_rows=560,
    )
    region = dict(region_id=56, slug="village", depth=n, stock_map_family="FAR")
    return dict(map_id=f"village-d{n}", region=region, calibration_and_footprint=grid)


class CopseTest(unittest.TestCase):
    def test_lambert_sheet_covers_all_three_advances(self):
        spec = copse.corridor(list(map(_survey, (1, 2, 3))))
        self.assertEqual((spec.raster_rows, spec.raster_cols, spec.corridor_y_center), (1958, 683, 44800))
        for k, v in [
            ("origin_en", [2, 1]),
            ("shift_rows", 480),
            ("crs", "EPSG:4326"),
            ("metres_per_cell", 5),
            ("raster_shape_rows_cols", [838, 745]),
        ]:
            chain = list(map(_survey, (1, 2, 3)))
            chain[-1]["calibration_and_footprint"][k] = v
            with self.assertRaises(ValueError):
                copse.corridor(chain)
        with self.assertRaisesRegex(ValueError, "wrong chain"):
            copse.corridor(list(map(_survey, (2, 1, 3))))

    def test_rim_must_not_join_two_stands(self):
        # Two rectangular groves touching the west side but joined only by
        # the collar. Label each occupied row run, not one synthetic stand.
        raw = np.zeros((1958, 683), np.uint8)
        raw[:, :31] = 255
        raw[60:160, 31:211] = 1
        raw[800:810, 31:41] = 1

        def label(mask):
            runs = np.cumsum(np.diff(mask.any(axis=1).astype(int), prepend=0) > 0)
            return runs[:, None] * mask, int(runs[-1])

        def find(labels):
            for i in range(1, int(labels.max()) + 1):
                y, x = np.nonzero(labels == i)
                yield slice(y.min(), y.max() + 1), slice(x.min(), x.max() + 1)

        nd = SimpleNamespace(
            gaussian_filter=lambda a, _: a, label=label, find_objects=find, distance_transform_edt=lambda a: a
        )
        keep, edge = copse.select(raw, nd)
        self.assertFalse((keep | edge)[:, :31].any())
        self.assertEqual(int(keep[:560].sum()), copse.STAND)
        self.assertTrue(keep[800:810, 31:41].all())
        self.assertTrue(raw[:, :31].all())

    def test_files_share_every_overlapping_pixel(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            target = root / "canopy"
            argv = ["copse", str(root), str(target)]
            for depth in (1, 2, 3):
                survey = root / f"{depth}.json"
                survey.write_text(json.dumps(_survey(depth)))
                argv.append(str(survey))
            raw = np.zeros((1958, 683), bool)
            raw[55::17, 72::19] = True
            other = np.roll(raw, 1, axis=1)
            with (
                patch("sys.argv", argv),
                patch.object(copse, "period", return_value=(raw.astype(np.uint8) * 255, "sample")),
                patch.object(copse, "import_module"),
                patch.object(copse, "select", return_value=(raw, other)),
                redirect_stdout(StringIO()) as output,
            ):
                copse.main()
            for line in output.getvalue().splitlines():
                self.assertEqual(line.split()[-3], line.split()[-2])
            previous = {}
            for i in range(3):
                with np.load(target / f"village-d{i + 1}.npz") as archive:
                    self.assertEqual(set(archive.files), {"blocking_wood", "open_trees", "brush_ctx", "source"})
                    self.assertEqual(archive["source"].item(), "sample")
                    for key, full in [("blocking_wood", raw), ("open_trees", other), ("brush_ctx", np.zeros_like(raw))]:
                        part = archive[key]
                        self.assertEqual(part.shape, (838, 683))
                        np.testing.assert_array_equal(part, full[560 * i : 560 * i + 838])
                        if i:
                            np.testing.assert_array_equal(previous[key][560:], part[:-560])
                        previous[key] = part

    def test_sparse_dense_and_unbroken_woods(self):
        # Filters choose the ranking. Even an uneven ranking must respect the
        # caps, never plant on non-wood pixels and agree at the overlap.
        def label(mask):
            return mask.astype(int), 1

        nd = SimpleNamespace(
            gaussian_filter=lambda a, _: a,
            label=label,
            find_objects=lambda _: [],
            distance_transform_edt=lambda x: x,
        )
        raw = np.ones((1958, 683), bool)
        raw[:, 150:250] = False
        keep, edge = copse.select(raw, nd)
        self.assertTrue(keep.any() and edge.any())
        self.assertFalse(((keep | edge) & ~raw).any() or (keep & edge).any())
        for start in (0, 560, 1120):
            self.assertLessEqual(copse.window(keep, start).mean(), 0.115)
            self.assertLessEqual(copse.window(keep, start, 250).mean(), 0.22)
        self.assertFalse(keep[:31].any() or keep[-31:].any())
        # A continuous stand would mask both caps. Exercise midfield alone
        # with a strip small enough to stay below each depth's allowance.
        for start in (0, 560, 1120):
            strip = np.zeros_like(raw)
            copse.window(strip, start, 250)[:, :200] = True
            middle, _ = copse.select(strip, nd)
            self.assertEqual(middle.sum(), int(621 * 250 * 0.22))
        nd.find_objects = lambda _: [(slice(None), slice(None))]
        keep, _ = copse.select(raw, nd)
        self.assertEqual(keep.sum(), copse.STAND)
        empty, fringe = copse.select(raw & False, nd)
        self.assertFalse((empty | fringe).any())


load_tests = registered(CopseTest)
