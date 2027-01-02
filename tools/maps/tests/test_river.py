"""Dry crossings and visible water are a single contract, including at joins."""

import unittest
from types import SimpleNamespace
from unittest.mock import patch

import numpy as np

from tools.maps.mapformat import banks, cpd, production, river, ted, ted_container
from tools.twwf.tests import registered

from .test_ted import _groups, _micro


class RiverTests(unittest.TestCase):
    def stock(self, south=True):
        shape = (12, 5)
        old = production.Overlap.__new__(production.Overlap)
        old.south, old.stock, old.count, old.shift, old.wall, old.prior = south, True, 3, 6, None, "stock.TED"
        old.primary = np.zeros((5, 12, 2), np.uint8)
        paint = np.zeros(shape, np.uint8)
        paint[:: 1 if south else -1][8, 2] = river.LIQUID
        heights = {k: np.zeros(shape, np.int16) for k in ted.PLANES}
        heights[ted.BASE][paint != 0] = -3
        old.field = SimpleNamespace(heights=heights, layers={(37, ted.SURFACE): paint})
        return old, old.copy(np.zeros(shape, bool), paint != 0)

    def test_grade_against_actual_carried_water(self):
        old, wet = self.stock()
        layout = dict(river=dict(level_u=8, blend_cells=25, freeze_next=False))
        self.assertEqual(river.grade_level(layout, old, -70), -70)
        layout.update(grade_at_parent_water=True)
        with self.assertRaisesRegex(ValueError, "generated parent"):
            river.grade_level(layout, old, -70)
        old.stock = False
        region = np.ones_like(wet)
        with (
            patch.object(river.water_region, "_parent", return_value=(region, layout)),
            patch.object(river, "level", return_value=8),
        ):
            self.assertEqual(river.grade_level(layout, old, -70), 8)
            with self.assertRaisesRegex(ValueError, "different river levels"):
                river.grade_level(dict(layout, river=dict(layout["river"], level_u=9)), old, -70)
            region[8] = False
            with self.assertRaisesRegex(ValueError, "no captured river"):
                river.grade_level(layout, old, -70)

    def test_retired_reserve_is_not_a_ford(self):
        for south in (True, False):
            old, wet = self.stock(south)
            blank = np.zeros_like(wet)
            old.primary = np.zeros((*wet.T.shape, cpd.PRIMARY), np.uint8)
            old.primary[:, :, cpd.RESERVE_LANE].T[wet] = cpd.RESERVE
            roads = SimpleNamespace(surface=lambda mask=blank: mask)
            prior = old.field.layers[37, ted.SURFACE] == river.LIQUID
            render = SimpleNamespace(
                old=old,
                spec=SimpleNamespace(raw_json={"river": {}}),
                wet=wet,
                water=0,
                gap=blank,
                woods=blank,
                open=blank,
                brush=blank,
                reserve=blank,
                roads=roads,
                engine=SimpleNamespace(compute_territory_masks=lambda _, mask=blank: (~mask, None, None)),
            )
            self.assertFalse(river.retired_bank(render).any())
            old.stock = False
            old.prior = "earlier.ted"
            with (
                patch.object(river.water_region, "_parent", return_value=(prior, {"river": {}})) as parent,
                patch.object(river, "masks", return_value=(prior, None)),
                patch.object(river, "level", return_value=0),
            ):
                np.testing.assert_array_equal(river.retired_bank(render), wet)
                self.assertFalse(old.primary[:, :, 1].any())
                render.reserve = wet
                self.assertFalse(river.retired_bank(render).any())
                render.reserve = blank
                for field in ("gap", "brush", "woods", "open"):
                    setattr(render, field, wet)
                    with self.assertRaisesRegex(ValueError, "obstructed"):
                        river.retired_bank(render)
                    setattr(render, field, blank)
                old.primary[:, :, 1].T[wet] = cpd.BRUSH
                with self.assertRaisesRegex(ValueError, "occupied"):
                    river.retired_bank(render)
                old.primary[:, :, 1] = 0
                render.water = -1
                with self.assertRaisesRegex(ValueError, "unverified"):
                    river.retired_bank(render)
                render.water = 0
                parent.return_value = blank, {"river": {}}
                with self.assertRaisesRegex(ValueError, "unmapped"):
                    river.retired_bank(render)

    def test_retired_reserve_restores_pit_channel_without_river_key(self):
        stream = dict(movement="Pit", width_u=160, pts_xy=[[-80, 0], [80, 0]])
        for south in (True, False):
            old, wet = self.stock(south)
            old.stock = False
            old.prior = "earlier.ted"
            blank = np.zeros_like(wet)
            old.primary = np.zeros((*wet.T.shape, cpd.PRIMARY), np.uint8)
            old.primary[:, :, cpd.RESERVE_LANE].T[wet] = cpd.RESERVE
            prior = old.field.layers[37, ted.SURFACE] == river.LIQUID
            render = SimpleNamespace(
                old=old,
                spec=SimpleNamespace(raw_json={"streams": [stream]}),
                wet=wet,
                water=0,
                gap=blank,
                woods=blank,
                open=blank,
                brush=blank,
                reserve=blank,
                roads=SimpleNamespace(surface=lambda mask=blank: mask),
                engine=SimpleNamespace(compute_territory_masks=lambda _, mask=blank: (~mask, None, None)),
            )
            with (
                patch.object(river.water_region, "_parent", return_value=(prior, {"streams": [stream]})),
                patch.object(river.ford, "_water", return_value=prior),
                patch.object(river, "level", return_value=0),
            ):
                np.testing.assert_array_equal(river.retired_bank(render), wet)
            # Without a Pit stream or river key, retired_bank stays inert.
            render.spec.raw_json = {"streams": [dict(movement="open", width_u=80, pts_xy=[[-80, 0], [80, 0]])]}
            self.assertFalse(river.retired_bank(render).any())

    def test_stock_ceiling(self):
        for south in (True, False):
            old, wet = self.stock(south)
            planes = old.quantize(np.full(wet.shape, 10.0))
            river.check_surface(planes, 0, wet, old)
            with self.assertRaisesRegex(ValueError, "envelope"):
                river.check_surface(planes, 0, wet)
            planes[38][wet] = -1
            with self.assertRaisesRegex(ValueError, "envelope"):
                river.check_surface(planes, 0, wet, old)
            planes[38][wet] = 0
            old.wall = 2
            with self.assertRaisesRegex(ValueError, "envelope"):
                river.check_surface(planes, 0, wet, old)
            old.wall = None
            wet[5, 2] = True
            planes[38][5, 2] = planes[39][5, 2] = 0
            with self.assertRaisesRegex(ValueError, "envelope"):
                river.check_surface(planes, 0, wet, old)

    def test_stock_water(self):
        old, wet = self.stock(False)
        paint = wet.astype(np.uint8) * river.LIQUID
        planes = old.quantize(np.full(wet.shape, 10.0))
        terrain = SimpleNamespace(shape=wet.shape, heights=planes, layers={(37, ted.SURFACE): paint})
        render = SimpleNamespace(old=old, spec=SimpleNamespace(raw_json={}))
        movement = np.zeros_like(paint)
        region = np.zeros_like(wet)

        def match():
            return river._stock_liquid(render, terrain, movement, region)

        with patch.object(river.water_region, "_parent", return_value=(np.zeros_like(wet), {})):
            np.testing.assert_array_equal(match(), wet)
            for layer in (planes[ted.BASE], planes[38], planes[39], movement, paint, region):
                original = layer.copy()
                layer[wet] = 1
                with self.assertRaisesRegex(ValueError, "changed stock"):
                    match()
                layer[:] = original
            paint[6, 1] = river.LIQUID
            self.assertFalse(match()[6, 1])
        with patch.object(river.water_region, "_parent", return_value=(wet, {})):
            self.assertFalse(match().any())

    def test_submerged_edge(self):
        for step in (1, -1):
            old, wet = self.stock(step == 1)
            distance = np.zeros((9, 5))
            distance[2:] = 60
            nd = SimpleNamespace(
                distance_transform_edt=lambda rows, d=distance: d[: len(rows)], binary_propagation=lambda _, mask: mask
            )
            render = SimpleNamespace(old=old, engine=SimpleNamespace(nd=nd))
            land = np.full(wet.shape, -7.0)
            channel = np.zeros_like(wet)
            channel[::step][4] = True
            result = river._stock_bank(render, land, channel, 0, 9)[::step]
            self.assertTrue((result[3] > 0).all())
            np.testing.assert_array_equal(result[:3], -7)
            np.testing.assert_array_equal(result[4:], -7)
            frozen = river._stock_bank(render, land, np.zeros_like(channel), 0, 1)[::step]
            np.testing.assert_array_equal(frozen, result)
            # A two-row reach is not a lone submerged lip. Leave it to the survey.
            old.field.layers[37, ted.SURFACE][::step][7, 2] = river.LIQUID
            self.assertIs(river._stock_bank(render, land, channel, 0, 9), land)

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
