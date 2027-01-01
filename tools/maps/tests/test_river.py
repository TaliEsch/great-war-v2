"""Dry crossings and visible water are a single contract, including at joins."""

import unittest
from types import SimpleNamespace

import numpy as np

from tools.maps.mapformat import banks, river, ted, ted_container
from tools.twwf.tests import registered

from .test_ted import _groups, _micro


class RiverTests(unittest.TestCase):
    def test_plane(self):
        settings = _micro(1, 8) + _micro(54, -10.0) + _micro(99, 2)
        groups = _groups(extras=[(40, [(41, settings)])])
        source = ted.Terrain(ted_container.encode(groups))
        changed = river.datum(source, -49.7)
        self.assertEqual(river.level(source), -10)
        self.assertEqual(river.level(changed), float(np.float32(-49.7)))
        self.assertEqual(river.datum(changed, -10).groups, source.groups)
        with self.assertRaises(ValueError):
            river.level(ted.Terrain(ted_container.encode(_groups())))

    def test_bounds(self):
        paper = dict(level_u=8, blend_cells=29, freeze_next=True)
        self.assertEqual(river.Reach.read(paper), (8, 29, True))
        for change in (
            dict(extra=0),
            dict(level_u=True),
            dict(level_u=np.inf),
            dict(blend_cells=19),
            dict(blend_cells=31),
            dict(freeze_next=1),
        ):
            with self.assertRaises(ValueError):
                river.Reach.read(paper | change)
        inert = SimpleNamespace(spec=SimpleNamespace(raw_json={}))
        river.apply(inert)
        self.assertEqual(river.pave(inert, {}), {})
        river.check(inert, None, None, None)

    def test_canal(self):
        stream = dict(movement="Pit", width_u=160, pts_xy=[[-1200, 0], [1200, 0]])
        shape = (31, 51)
        mask, natural = river.masks(shape, [stream])
        self.assertEqual(mask.sum(), 4 * 51)
        self.assertTrue(np.array_equal(mask, natural))
        canal, curves = river.masks(shape, [stream | dict(kind="canal")])
        self.assertTrue(np.array_equal(mask, canal))
        self.assertFalse(curves.any())
        with self.assertRaises(ValueError):
            river.masks(shape, [stream | dict(width_u=159)])
        with self.assertRaises(ValueError):
            river.masks(shape, [stream | dict(movement="open")])

    def test_freeze(self):
        old = SimpleNamespace(count=4, south=True)
        render = SimpleNamespace(z=np.zeros((30, 12)), spec=SimpleNamespace(shift_rows=24), old=old)
        for direction, both, one in [(True, (4, 24), (4, 30)), (False, (6, 26), (0, 26))]:
            old.south = direction
            self.assertEqual(river._limits(render, river.Reach(8, 20, True)), both)
            self.assertEqual(river._limits(render, river.Reach(8, 20, False)), one)

    def test_causeway(self):
        # Analytic distances for a straight canal, no external image library.
        shape = (31, 11)
        y, x = np.indices(shape)
        first, last, road = 13, 17, 5
        level, bank_min, bank_max = 8, 14, 18
        band = (y >= first) & (y <= last)
        gaps = band & (x == road)
        nearest = np.clip(y, first, last)

        def distance(mask, return_indices=False):
            if return_indices:
                return abs(y - nearest).astype(float), (nearest, x)
            return np.where(mask, 1.0, 0.0)

        nd = SimpleNamespace(
            distance_transform_edt=distance,
            gaussian_filter=lambda a, k: a,
            uniform_filter=lambda a, k: a,
            binary_dilation=lambda a, **kw: np.ones_like(a),
        )
        land = np.full(shape, 2000 * ted.STEP)
        bed, crest = river.cut(nd, land, river.Reach(8, 20, True), (band, np.zeros(shape, bool), gaps), (6, 24))
        np.testing.assert_array_equal(bed < level, band & ~gaps)
        np.testing.assert_array_equal(crest, gaps)
        np.testing.assert_array_equal(bed[:6], land[:6])
        np.testing.assert_array_equal(bed[24:], land[24:])
        self.assertTrue((bed[gaps] >= bank_min).all())
        self.assertTrue(((bed[12] >= bank_min) & (bed[12] <= bank_max)).all())

    def test_bank_tails(self):
        wet = np.zeros((10, 12), bool)
        wet[2:8, 3:5] = True
        wet[5:8, 6] = True
        wet[5:8, 9] = True
        bridge = np.zeros_like(wet)
        bridge[2:8, 5] = True
        edit = np.ones_like(wet)
        edit[7:] = False
        expect = np.zeros_like(wet)
        expect[5:7, 6] = True
        np.testing.assert_array_equal(banks._slivers(wet, bridge, edit), expect)

    def test_fork(self):
        wet = np.zeros((7, 18), bool)
        wet[2:5, 5:9] = True
        dry = np.zeros_like(wet)
        dry[2:5, [4, 9]] = True
        labels = dry.astype(int)
        labels[:, 9] *= 2
        edit = np.ones_like(wet)
        self.assertTrue(banks._pocket(wet, labels, edit))
        self.assertFalse(banks._pocket(wet, dry, edit))
        self.assertFalse(banks._pocket(wet, labels, ~edit))
        long = wet.copy()
        long[3, 16] = True
        self.assertFalse(banks._pocket(long, labels, edit))
        nd = SimpleNamespace(
            label=lambda data, _: (data.copy(), 1) if data is wet else (labels, 2),
            find_objects=lambda _: [(slice(2, 5), slice(5, 9))],
        )
        old = wet | dry
        banks.join_forks(nd, wet, dry, edit)
        np.testing.assert_array_equal(dry, old)
        self.assertFalse(wet.any())

    def test_mismatch(self):
        wet = np.array([True, True, False, False])
        pit = np.array([True, False, False, False])
        gap = np.array([False, False, True, False])
        river.verify(wet, wet, pit, gap)
        for i, msg in enumerate(
            ("dry river blockage", "missing river water", "submerged crossing", "stray river flood")
        ):
            changed = wet.copy()
            changed[i] = not changed[i]
            with self.assertRaisesRegex(ValueError, msg):
                river.verify(changed, wet, pit, gap)


load_tests = registered(RiverTests)
