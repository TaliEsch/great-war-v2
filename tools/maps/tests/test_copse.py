"""Paper woods belong to the corridor, not to an individual depth."""

import unittest
from types import SimpleNamespace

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

    def test_sparse_dense_and_unbroken_woods(self):
        # Filters choose the ranking. Even an uneven ranking must respect the
        # caps, never plant on non-wood pixels and agree at the overlap.
        def label(mask):
            return mask.astype(int), 1

        nd = SimpleNamespace(
            gaussian_filter=lambda a, _: a, label=label, find_objects=lambda _: [], distance_transform_edt=lambda x: x
        )
        raw = np.ones((1958, 683), bool)
        raw[:, 150:250] = False
        keep, edge = copse.select(raw, nd)
        self.assertTrue(keep.any() and edge.any())
        self.assertFalse(((keep | edge) & ~raw).any() or (keep & edge).any())
        for start in (0, 560, 1120):
            self.assertLessEqual(copse.window(keep, start).mean(), 0.115)
            self.assertLessEqual(copse.window(keep, start, 250).mean(), 0.22)
        nd.find_objects = lambda _: [(slice(None), slice(None))]
        keep, _ = copse.select(raw, nd)
        self.assertEqual(keep.sum(), copse.STAND)
        empty, fringe = copse.select(raw & False, nd)
        self.assertFalse((empty | fringe).any())


load_tests = registered(CopseTest)
