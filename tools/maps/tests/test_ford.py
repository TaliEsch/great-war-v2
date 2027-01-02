"""Cells on a surveyed bank, not a general exemption for every road."""

import unittest
from types import SimpleNamespace
from unittest.mock import Mock

import numpy as np

from tools.maps.mapformat import cpd, ford
from tools.twwf.tests import registered

from .test_finish import _surface


class FordTest(unittest.TestCase):
    """A real opening on the named curve and nowhere else."""

    def setUp(self):
        self.fresh = np.ones((41, 51), bool)
        self.fresh[:6] = False
        self.fresh[:, 0] = False
        self.road = dict(id="R03", width_u=120, curve_xy=[[0, -240], [0, 0], [0, 240]])
        self.crossing = dict(road="R03", xy=[0, 0], width_u=400)
        self.stream = dict(movement="Pit", width_u=160, pts_xy=[[-1200, 0], [1200, 0]], crossings=[self.crossing])

    def water(self):
        """Run with the declared new field and just one finished crossing road."""
        return ford.channels([self.stream], [self.road], self.fresh)

    def test_four_cells_and_gap(self):
        """A four-cell band has the right width even on an odd-sized field."""
        pit, gap = self.water()
        self.assertEqual(int(pit[:, 10].sum()), 4)
        self.assertFalse(pit[:, 0].any())
        self.assertFalse(pit[:, 25].any())
        self.assertTrue(gap[20, 25])
        self.assertTrue(pit[20, 31])
        self.assertFalse((pit & gap).any())
        self.stream["movement"] = "open"
        self.assertFalse(any(layer.any() for layer in self.water()))

    def test_retained_end(self):
        """A winding channel must never erase an older slot or reserve ring."""
        self.stream.update(pts_xy=[[0, -850], [0, 0], [0, 850]])
        pit, _ = self.water()
        self.assertFalse(pit[:6].any())
        self.assertTrue(pit[6, 25])

    def test_stray_crossing(self):
        """Both the declared river and the actual road must reach the gap."""
        cases = [
            ("xy", [120, 0], "missed finished road"),
            ("xy", [0, 240], "missed water"),
            ("road", "other", "missing bridge road"),
            ("width_u", 120, "narrower"),
        ]
        for key, value, error in cases:
            with self.subTest(error=error):
                self.stream["crossings"] = [{**self.crossing, key: value}]
                with self.assertRaisesRegex(ValueError, error):
                    self.water()

    def test_readback(self):
        """Movement is column-first, with retained bits and bridge checks separate."""
        base = cpd.Passability(cpd.Passability(_surface(9)).blank())
        mask = np.zeros_like(base.movement.T, dtype=bool)
        mask[2, 1] = True
        places = mask.astype(np.uint8) * cpd.PIT
        gap = np.zeros_like(mask)
        gap[3, 1] = True
        raw = base.ground(places, np.zeros_like(places), np.zeros_like(mask))
        ford.verify(raw, mask, gap)
        with self.assertRaisesRegex(ValueError, "missing"):
            ford.verify(raw, gap, mask)
        with self.assertRaisesRegex(ValueError, "blocked"):
            ford.verify(raw, mask, mask)

    def test_same_road_returns(self):
        other = dict(self.road, curve_xy=[[800, -100], [800, 0], [800, 100]])
        for visits in ([self.road, other], [other, self.road]):
            pit, gap = ford.channels([self.stream], visits, self.fresh)
            self.assertTrue(gap[20, 25] and pit[20, 45])
        self.crossing["xy"] = [400, 0]
        with self.assertRaisesRegex(ValueError, "missed finished road"):
            ford.channels([self.stream], visits, self.fresh)

    def _field(self, south):
        all_cells = np.ones_like(self.fresh)
        spec = SimpleNamespace(raw_json=dict(streams=[self.stream]), flags_north=[], flags_south=[], hqs={})
        render = SimpleNamespace(
            spec=spec,
            shape=all_cells.shape,
            engine=Mock(),
            old=SimpleNamespace(south=south, count=6),
            reserve=~all_cells,
            roads=Mock(plan=None, inputs=[self.road]),
            woods=all_cells.copy(),
            open=all_cells.copy(),
            brush=all_cells.astype(np.uint8),
        )
        render.engine.compute_territory_masks.return_value = (all_cells, None, None)
        render.roads.surface.return_value = ~all_cells
        return render

    def test_pond_over_outer_reserve(self):
        for south in (True, False):
            render = self._field(south)
            render.old.stock = False
            render.spec.raw_json["river"] = dict(freeze_next=False)
            sign = 1 if south else -1
            play = np.ones_like(render.reserve)
            play[::sign][-3:] = False
            render.reserve[::sign][-9:-3] = True
            render.spec.entrances_south = render.spec.entrances_north = []
            pond = dict(movement="Pit", width_u=160, reserve_water=True, pts_xy=[[0, 600 * sign], [0, 760 * sign]])
            roads = np.zeros_like(play)

            def inspect_pond(render=render, pond=pond, play=play, roads=roads, **extra):
                ford._in_reserve(render, dict(pond, **extra), play, roads)

            inspect_pond()
            with self.assertRaisesRegex(ValueError, "reserve crossing"):
                inspect_pond(crossings=[self.crossing])
            with self.assertRaisesRegex(ValueError, "missed outer edge"):
                inspect_pond(pts_xy=[[0, 600 * sign], [80, 600 * sign]])
            with self.assertRaisesRegex(ValueError, "outside reserve"):
                inspect_pond(pts_xy=[[0, 0], [0, 760 * sign]])
            render.spec.raw_json["river"]["freeze_next"] = True
            with self.assertRaisesRegex(ValueError, "frozen reserve"):
                inspect_pond()
            render.spec.raw_json["river"]["freeze_next"] = False
            edge = "north" if south else "south"
            gates = [SimpleNamespace(edge=edge, xy=(0, 520 * sign))]
            setattr(render.spec, "entrances_" + edge, gates)
            with self.assertRaisesRegex(ValueError, "arrival or road"):
                inspect_pond()
            gates.clear()
            roads[::sign][-4, 25] = True
            with self.assertRaisesRegex(ValueError, "arrival or road"):
                inspect_pond()

    @staticmethod
    def _captured_motion(old, wet):
        old.field = SimpleNamespace(layers={(37, ford.ted.SURFACE): wet * 4})
        old.copy = lambda target, source: source.copy()
        old.primary = np.zeros((*wet.T.shape, 4), np.uint8)
        motion = old.primary[:, :, 1].T
        motion[wet] = cpd.PIT
        return motion

    def test_only_inherited_reach(self):
        stream = self.stream | dict(crossings=[])
        render = self._field(True)
        old = render.old
        old.count = 26
        editable = np.ones_like(self.fresh)
        editable[: old.count] = False
        footprint = ford._water(ford._axes(self.fresh.shape), stream)
        road = np.zeros_like(footprint)
        road[:, 25] = True
        render.roads.surface.return_value = road
        wet = footprint & ~road
        motion = self._captured_motion(old, wet)
        render.engine.nd.label.side_effect = lambda gap, structure: (gap.astype(int), 1)

        def carry(reach):
            return ford.channels([reach], [], editable, inherited=render)

        self.assertFalse(any(m.any() for m in carry(stream)))
        render.spec.raw_json["streams"] = [stream]
        with self.assertRaisesRegex(ValueError, "missed field"):
            ford.apply(render)
        render.spec.raw_json.update(river={}, streams=[stream, stream])
        with self.assertRaisesRegex(ValueError, "missed field"):
            ford.apply(render)
        with self.assertRaisesRegex(ValueError, "missed field"):
            carry(self.stream)
        with self.assertRaisesRegex(ValueError, "channel moved"):
            carry(stream | dict(width_u=120))
        old.stock = False
        pond = dict(movement="Pit", width_u=160, reserve_water=True, pts_xy=[[520, 600], [520, 760]])
        render.spec.raw_json.update(river=dict(freeze_next=False), streams=[stream, pond])
        render.spec.entrances_south = render.spec.entrances_north = []
        play = render.engine.compute_territory_masks.return_value[0]
        play[-3:] = False
        render.reserve[-9:-3] = True
        render.engine.nd.binary_dilation.return_value = road.copy()
        self.assertFalse(any(mask.any() for mask in ford.apply(render)))
        motion[20, 25] = cpd.BRUSH
        with self.assertRaisesRegex(ValueError, "blocked inherited crossing"):
            carry(stream)
        motion[20, 25] = 0
        road[:] = False
        with self.assertRaisesRegex(ValueError, "missing inherited road"):
            carry(stream)
        motion[wet] = 0
        with self.assertRaisesRegex(ValueError, "missing inherited water"):
            carry(stream)

    def _nested(self, render, pools, raw, sign):
        pools.append(dict(pools[0], pts_xy=[[-400, -560 * sign], [-400, -440 * sign]]))
        raw["held_pools"] = [0, 1, 3]
        with self.assertRaisesRegex(ValueError, "missing inherited pool"):
            ford.apply(render)
        raw["nested_pools"] = [3]
        ford.apply(render)
        raw["nested_pools"] = [1, 3]
        with self.assertRaisesRegex(ValueError, "uncovered nested pool"):
            ford.apply(render)
        raw["nested_pools"] = [3, 4]
        pools.append(pools[3])
        raw["held_pools"].append(4)
        with self.assertRaisesRegex(ValueError, "duplicate pool"):
            ford.apply(render)
        del pools[3:]
        del raw["nested_pools"]
        raw["held_pools"] = [0, 1]

    def test_held_marsh(self):
        for south in (True, False):
            render = self._field(south)
            old = render.old
            old.stock = False
            old.count = 15
            render.engine.nd.binary_dilation.return_value = np.zeros(render.shape, bool)
            sign = 1 if south else -1
            pools = [
                dict(kind="marsh", movement="Pit", width_u=160, pts_xy=[[x, -600 * sign], [x, y * sign]])
                for x, y in [(-400, -400), (0, -400), (400, 500)]
            ]
            raw = render.spec.raw_json
            raw.update(river={}, streams=pools, held_pools=[0, 1])
            arms = [ford._water(ford._axes(render.shape), p) for p in pools]
            wet = np.logical_or.reduce(arms)
            wet[::sign][old.count :] = False
            motion = self._captured_motion(old, wet)
            motion[arms[1]] = 0
            with self.assertRaisesRegex(ValueError, "marsh movement"):
                ford.apply(render)
            old.primary[:, :, cpd.RESERVE_LANE].T[arms[1]] = cpd.RESERVE
            fresh, gap = ford.apply(render)
            np.testing.assert_array_equal(fresh, arms[2] & ~wet)
            self.assertFalse(gap.any())
            raw["held_pools"] = [False, True]
            with self.assertRaisesRegex(ValueError, "held pool indices"):
                ford.apply(render)
            # A continuing arm must not bypass the arrival-lane checks by
            # crossing the capture line entirely within the side reserve.
            render.reserve[arms[2]] = True
            raw["held_pools"] = [0, 1, 2]
            with self.assertRaisesRegex(ValueError, "held pool enters fresh ground"):
                ford.apply(render)
            render.reserve.fill(False)
            self._nested(render, pools, raw, sign)
            # A rear pool can survive exclusively in the new reserve. Its
            # liquid still has to be present; movement belongs to the reserve.
            render.reserve[arms[0]] = True
            motion[arms[0]] = 0
            ford.apply(render)
            old.field.layers[37, ford.ted.SURFACE][arms[0]] = 0
            with self.assertRaisesRegex(ValueError, "marsh moved"):
                ford.apply(render)
            old.field.layers[37, ford.ted.SURFACE] = wet * 4
            raw["held_pools"] = [1]
            with self.assertRaisesRegex(ValueError, "wrong inherited pools"):
                ford.apply(render)
            raw["held_pools"] = [0, 1]
            pools[0] = pools[1]
            with self.assertRaisesRegex(ValueError, "marsh moved"):
                ford.apply(render)

    def test_clear_channel_not_rear(self):
        self.stream["pts_xy"] = [[0, -850], [0, 850]]
        for south in (True, False):
            render = self._field(south)
            render.reserve[8, 25] = True
            pit, gap = ford.apply(render)
            oriented = pit if south else pit[::-1]
            self.assertFalse(oriented[:6].any() or pit[8, 25])
            self.assertTrue(oriented[6, 25] and gap[20, 25])
            for mask in (render.woods, render.open, render.brush):
                np.testing.assert_array_equal(mask, ~(pit | gap))

    def test_keep_crossing_clear(self):
        render = self._field(True)
        place = SimpleNamespace(xy=[400, 0])
        render.spec.flags_south.append(place)
        with self.assertRaisesRegex(ValueError, "flag"):
            ford.apply(render)
        render.spec.flags_south.clear()
        render.spec.hqs["north"] = place
        with self.assertRaisesRegex(ValueError, "HQ"):
            ford.apply(render)
        render.spec.hqs.clear()
        render.roads.surface.return_value[20, 35] = True
        with self.assertRaisesRegex(ValueError, "water blocks a road"):
            ford.apply(render)
        self.assertTrue(render.woods.all())


load_tests = registered(FordTest)
