"""Pre-painting corrections belong only to fresh dry ground."""

import unittest
from hashlib import sha256
from types import SimpleNamespace
from unittest.mock import patch

import numpy as np

from tools.maps.mapformat import yard
from tools.maps.mapformat.grading import (
    NEUTRAL,
    Relief,
    fringe,
    grade,
    meadow,
    scallop,
    shelter,
    skirts,
    undergrowth,
    worked_fade,
)
from tools.twwf.tests import registered


class YardTest(unittest.TestCase):
    def test_edges(self):
        for transform in (lambda a: a, np.fliplr, np.transpose, lambda a: np.flipud(a.T)):
            patch = np.zeros((30, 10), dtype=bool)
            patch[2:24, :5] = True
            patch[25:, :5] = True
            tiles = np.where(patch, 1, 7)
            tiles[:, 5:] = 21
            before = tiles.copy()
            report = yard.soften(transform(tiles), 21, transform(patch))
            self.assertEqual(report["runs"], 1)
            self.assertGreater(report["restored"], 0)
            self.assertEqual(report["remaining"], 0)
            changed = before != tiles
            self.assertFalse(changed[24:].any())
            self.assertFalse(changed[:, :2].any())
            self.assertFalse(changed[~patch].any())
            np.testing.assert_array_equal(tiles[changed], 21)

    def test_snapshot(self):
        profile = SimpleNamespace(base_slot=21, soil_slots=(1, 6))
        saved = np.ones((20, 5), dtype=np.uint8)
        saved[:, -1] = 21
        tiles = saved.copy()
        grass = np.ones_like(tiles, dtype=bool)
        tint = np.zeros((*tiles.shape, 4), dtype=np.uint8)
        colour = tint.copy()
        reserved = np.zeros_like(grass)
        # A tree, a yard over bare ground, a later repaint and a changed tint
        # each interrupt the cut. A different soil slot is still a repaint.
        reserved[3, 3] = True
        grass[7, 3] = False
        tiles[11, 3] = 6
        colour[15, 3, 1] = 1
        report = yard._finish((tiles, colour), profile, grass, (saved, tint), reserved)
        self.assertEqual(report["runs"], 0)
        self.assertEqual(tiles[11, 3], 6)
        self.assertEqual(report["restored"], 0)

    def test_paint_stage(self):
        source = """def soften(mat, bgra, prof):
    playable_mask = mat == prof.base_slot
    hard_forbid = open_trees = road_paint = road_center = verge_g = verge_t = ~playable_mask
    d_stream = 12
    # 3d. Organic
    mat[:, :4] = 1
    # 4. River / stream
    mat[:, 6:10] = 1
    stats = {}
    return mat, bgra, stats
"""
        original = yard.soften
        with (
            patch.object(yard, "_PAINT", sha256(source.encode()).hexdigest()),
            patch.object(yard.inspect, "getsource", return_value=source),
        ):
            render = yard.painter(original, {"yard_fringe": True})
        grass = 21
        tiles = np.full((20, 11), grass, dtype=np.uint8)
        colour = np.zeros((*tiles.shape, 4), dtype=np.uint8)
        mat, _, stats = render(tiles, colour, SimpleNamespace(base_slot=grass, soil_slots=(1, 6)))
        self.assertEqual(stats["yard_fringe"]["runs"], 1)
        self.assertGreater(stats["yard_fringe"]["restored"], 0)
        self.assertTrue((mat[:, 3] == grass).any())
        np.testing.assert_array_equal(mat[:, 6:10], 1)
        self.assertIs(yard.soften, original)
        self.assertNotIn("inspect_yard", original.__globals__)

    def test_old_layout(self):
        self.assertIs(yard.painter(yard.soften, {}), yard.soften)
        with self.assertRaisesRegex(ValueError, "boolean"):
            yard.painter(yard.soften, {"yard_fringe": 1})
        with self.assertRaisesRegex(ValueError, "unknown yard projection"):
            yard.painter(yard.soften, {"yard_fringe": True})


class GradeTest(unittest.TestCase):
    def test_worked_join(self):
        site = np.ones((90, 72))
        edge = np.full_like(site, 0.5)
        site[35, 29] = 0.25
        result = worked_fade(site, edge, (12, 30), copied_is_south=True, next_north=False)
        np.testing.assert_array_equal(result[:32], 0)
        self.assertEqual(result[35, 29], 0.0625)
        np.testing.assert_array_equal(result[39:], edge[39:])
        north = worked_fade(site[::-1], edge[::-1], (12, 30), copied_is_south=False, next_north=False)
        np.testing.assert_array_equal(north[::-1], result)
        old = worked_fade(site, edge, (12, 0), copied_is_south=True, next_north=False)
        np.testing.assert_array_equal(old, site * edge)

    def test_worked_parent(self):
        site = np.ones((90, 72))
        edge = np.zeros_like(site)
        site[77, 30] = 0.25
        for join in (0, 30):
            result = worked_fade(site, edge, (12, join), copied_is_south=True, next_north=True)
            np.testing.assert_array_equal(result[: max(join, 14)], 0)
            np.testing.assert_array_equal(result[:, :14], 0)
            np.testing.assert_array_equal(result[:, -14:], 0)
            np.testing.assert_array_equal(result[77, 23:49], site[77, 23:49])
            self.assertEqual(result[81, 35], 0.5)
            np.testing.assert_array_equal(result[85:], 0)
        with self.assertRaisesRegex(ValueError, "invalid advance"):
            worked_fade(site, edge, (12, 30), copied_is_south=False, next_north=True)

    def test_both_ends(self):
        z = np.random.default_rng(41).normal(70, 12, (281, 120))
        z[:, 40:45] = [-4, 0, 1, 2, -10]
        original = z.copy()
        field = grade(z, (10, 80), 0, copied_is_south=True)
        np.testing.assert_array_equal(z, original)
        np.testing.assert_array_equal(field, grade(z[::-1], (10, 80), 0, copied_is_south=False)[::-1])
        np.testing.assert_array_equal(field[:83], z[:83])
        np.testing.assert_array_equal(field[-10:], z[-10:])
        np.testing.assert_array_equal(field[:, :10], z[:, :10])
        np.testing.assert_array_equal(field[:, -10:], z[:, -10:])
        shore = 2
        np.testing.assert_array_equal(field[z <= shore], z[z <= shore])
        self.assertFalse(np.array_equal(z, field))
        np.testing.assert_array_equal(z, grade(z, (10, 0), 0, copied_is_south=False))

    def test_steep_stock_bank(self):
        z = np.full((180, 90), 100.0)
        z[:60] = np.random.default_rng(7).normal(100, 250, (60, 90))
        z[78:80, 40:42] = 12
        with self.assertRaisesRegex(ValueError, "water's edge"):
            grade(z, (10, 60), 0, copied_is_south=True)
        for step in (1, -1):
            graded = grade(z[::step], (10, 60), 0, copied_is_south=step == 1, relief=Relief(stock_river=True))[::step]
            np.testing.assert_array_equal(graded[:60], z[:60])
            np.testing.assert_array_equal(graded < 0, z < 0)
            self.assertGreater(graded[78, 40], 2)

    def test_corridor_grade(self):
        y, x = np.indices((300, 140))
        relief = 400.0 + 3.0 * x + 2 * np.cos(y / 2)
        field = grade(relief, (12, 95), 0, copied_is_south=True, relief=Relief(corridor=True))
        stock = grade(relief, (12, 95), 0, copied_is_south=True)
        np.testing.assert_array_equal(field[:98], relief[:98])
        self.assertLess(np.ptp(field[215:264, 70]), np.ptp(stock[215:264, 70]))
        north = grade(relief[::-1], (12, 95), 0, copied_is_south=False, relief=Relief(corridor=True))
        np.testing.assert_array_equal(field, north[::-1])

    def test_steep_flag(self):
        z = np.broadcast_to(100.0 + 6.0 * np.arange(128), (260, 128)).copy()
        for side, row in ((True, 180), (False, 79)):
            z2 = shelter(z, [(180, 60), (79, 60)], (10, 90), 0, copied_is_south=side)
            self.assertEqual(z2[row, 60], z[row, 60])
            self.assertLess(z2[row, 63] - z2[row, 60], 9)
            np.testing.assert_array_equal(z2[259 - row], z[259 - row])
            np.testing.assert_array_equal(z2[:, :48], z[:, :48])
        with self.assertRaisesRegex(ValueError, "site outside"):
            shelter(z, [(1, 3)], (10, 90), 0, copied_is_south=True)

    def test_shelf(self):
        z = np.full((194, 120), 44.0)
        z[:, 20:100] += 80
        z[:, 103:] = -5
        fixed = skirts(z, 20, 74, 0, copied_is_south=True)
        np.testing.assert_array_equal(fixed[:75], z[:75])
        np.testing.assert_array_equal(fixed[:, 103:], z[:, 103:])
        np.testing.assert_array_equal(fixed[:, :6], z[:, :6])
        self.assertLess(fixed[100, 20] - fixed[100, 19], 40)
        np.testing.assert_array_equal(fixed, skirts(z[::-1], 20, 74, 0, copied_is_south=False)[::-1])

    def test_paint_follows_free_ground(self):
        tiles = np.zeros((64, 75), dtype=np.uint8)
        turf = 5
        tiles[17:] = turf
        fence = np.zeros_like(tiles, dtype=bool)
        fence[16:18, 5:24] = True
        fence[16, 32:55] = True
        south, north = tiles.copy(), tiles[::-1].copy()
        fringe(south, fence, 16, copied_is_south=True)
        fringe(north, fence[::-1], 16, copied_is_south=False)
        np.testing.assert_array_equal(south, north[::-1])
        np.testing.assert_array_equal(south[:, 5:24], tiles[:, 5:24])
        np.testing.assert_array_equal(south[:, 32:55], tiles[:, 32:55])
        np.testing.assert_array_equal(south[20:], tiles[20:])
        np.testing.assert_array_equal(south[:17], tiles[:17])
        self.assertTrue((south[17] == 0).any())
        self.assertTrue((south[17, 55:] == turf).any())

    def test_cut_wood_floor(self):
        wood = 4
        tiles = np.zeros((64, 200), dtype=np.uint8)
        tiles[:20, 2:9] = tiles[:20, 30:192] = wood
        tiles[20:24, 60:82] = wood
        tiles[24, 118:133] = 8
        tiles[20, 77:83] = 7
        grass = tiles == 0
        grass[22, 85:97] = False
        before = tiles.copy()
        clear = np.ones_like(grass)
        clear[23, 70:74] = False
        tint = np.full((*tiles.shape, 4), 255, dtype=np.uint8)
        tint[:20, :, :3] = [173, 178, 181]
        tint[22, 40, :3] = 74
        original = tint.copy()
        undergrowth((tiles, tint), grass, clear, (wood, 7), 20)
        np.testing.assert_array_equal(tiles[20:22, 77:83], wood)
        np.testing.assert_array_equal(tint[:20], original[:20])
        np.testing.assert_array_equal(tint[:, :30], original[:, :30])
        np.testing.assert_array_equal(tint[23:, 70:74], original[23:, 70:74])
        np.testing.assert_array_equal(tint[22, 40], original[22, 40])
        np.testing.assert_array_equal(tint[:, :, 3], original[:, :, 3])
        np.testing.assert_array_equal(tint[20, 80], tint[19, 80])
        self.assertGreater(np.ptp(tint[40, 50:180, 1]), 20)
        np.testing.assert_array_equal(tint[50:], original[50:])
        np.testing.assert_array_equal(tiles[:, 70:74], before[:, 70:74])
        np.testing.assert_array_equal(tiles[:20], before[:20])
        np.testing.assert_array_equal(tiles[:, :30], before[:, :30])
        np.testing.assert_array_equal(tiles[22:, 85:97], before[22:, 85:97])
        np.testing.assert_array_equal(tiles[24:, 118:133], before[24:, 118:133])
        np.testing.assert_array_equal(tiles[44:], before[44:])
        lengths = (tiles[20:, 42:70] == wood).sum(axis=0)
        self.assertGreater(lengths.min(), 4)
        self.assertGreater(np.ptp(lengths), 6)
        self.assertFalse(grass[tiles == wood].any())

    def test_woodland_lanes(self):
        for south in [True, False]:
            reserve = np.zeros((300, 200), dtype=bool)
            reserve[:, 12:46] = reserve[:, -46:-12] = True
            edge = scallop(reserve, 85, copied_is_south=south)
            lanes = edge if south else edge[::-1]
            reserve[:, 40:46] = reserve[:, -46:-40] = False
            np.testing.assert_array_equal(scallop(reserve, 85, copied_is_south=south), edge)
            self.assertFalse(lanes[:85].any())
            self.assertFalse(lanes[:, 80:120].any())
            self.assertTrue(lanes[85:, :54].all() and lanes[85:, -54:].all())
            self.assertGreater(np.ptp(lanes[85:, :90].sum(axis=1)), 12)

    def test_asymmetric_sides(self):
        reserve = np.zeros((300, 240), dtype=bool)
        reserve[:, 18:72] = reserve[:, -43:-12] = True
        edge = scallop(reserve, 0, copied_is_south=True)
        self.assertTrue(edge[:, :84].all())
        self.assertFalse(edge[:, -80].any())
        reserve[:, :72] = False
        with self.assertRaisesRegex(ValueError, "side reserves"):
            scallop(reserve, 0, copied_is_south=True)

    def test_stock_wood_meets_bright_meadow(self):
        shape = 240, 100
        empty = np.zeros(shape, dtype=bool)
        light = np.full((*shape, 4), 255, dtype=np.uint8)
        light[:, :, 3] = 137
        profile = SimpleNamespace(is_untinted_vc=True, base_slot=0, alt_grass_slots=(), wood_slot=4, moss_slot=7)
        render = SimpleNamespace(
            profile=profile,
            style=SimpleNamespace(material=np.zeros(shape), bgra=light),
            spec=SimpleNamespace(depth=1, rim_cells=14),
            channel=empty,
            stream=empty,
            woods=empty,
            wet=empty,
        )
        for south in (True, False):
            for fresh in (255, 240):
                with self.subTest(south=south, fresh=fresh):
                    render.old = SimpleNamespace(stock=True, south=south, count=80)
                    tiles = np.zeros(shape, dtype=int)
                    tint = light.copy()
                    step = 1 if south else -1
                    floor, shade = tiles[::step], tint[::step]
                    shade[80:, :, :3] = fresh
                    floor[79, 5:95] = 4
                    shade[79, 5:95, :3] = [170, 180, 190]
                    meadow(render, tiles, tint, ~empty, empty)
                    np.testing.assert_array_equal(shade[80, 50], shade[79, 50])
                    self.assertEqual(floor[80, 50], 4)
                    end = 80 + np.count_nonzero(floor[80:, 50] == profile.wood_slot)
                    tail = shade[end : end + 7, 50, 0].astype(int)
                    self.assertTrue(np.all(np.diff(tail) >= 0))
                    self.assertGreater(np.count_nonzero((tail >= NEUTRAL) & (tail < light[0, 0, 0])), 2)
                    self.assertEqual(tail[-1], 255)
                    np.testing.assert_array_equal(tint[:, :, 3], light[:, :, 3])

    def test_grass_only(self):
        shape = (420, 14)
        donor = np.full(shape, 2)
        donor[:, 6] = 5
        style = SimpleNamespace(material=donor, bgra=np.full((*shape, 4), 170, dtype=np.uint8))
        profile = SimpleNamespace(is_untinted_vc=True, base_slot=1, alt_grass_slots=[2])

        def stripe(col):
            result = np.zeros(shape, dtype=bool)
            result[:, col] = True
            return result

        render = SimpleNamespace(
            old=SimpleNamespace(south=False, count=100, stock=False),
            profile=profile,
            style=style,
            spec=SimpleNamespace(depth=2, rim_cells=14),
            channel=stripe(2),
            stream=stripe(13),
            woods=stripe(3),
            wet=stripe(4),
        )
        tiles = np.ones(shape, dtype=int)
        tiles[:, 5] = 3
        tint = np.full((*shape, 4), 240, dtype=np.uint8)
        tint[-100:, :, :3] = 255
        tint[-102, 8, 0] = 170
        tint[-99, 11, :3] = 230
        tint[0, 8, 0] = 120
        previous = tint.copy()
        profile.is_untinted_vc = False
        meadow(render, tiles, tint, ~stripe(0), stripe(1))
        np.testing.assert_array_equal(tint, previous)
        np.testing.assert_array_equal(tiles[:, 7:], 1)
        profile.is_untinted_vc = True
        meadow(render, tiles, tint, ~stripe(0), stripe(1))
        np.testing.assert_array_equal(tint[-100:], previous[-100:])
        np.testing.assert_array_equal(tint[:, :6], previous[:, :6])
        np.testing.assert_array_equal(tint[-102, 8], previous[-102, 8])
        self.assertEqual(list(tint[-102, 7]), [255, 255, 255, 240])
        self.assertTrue((tiles[:90, :5] == 1).all())
        self.assertTrue((tiles[:, 6] == 1).all())
        np.testing.assert_array_equal(tint[-102, 11], previous[-102, 11])
        np.testing.assert_array_equal(tint[0, 8], previous[0, 8])
        np.testing.assert_array_equal(tint[:, 13], previous[:, 13])
        np.testing.assert_array_equal(tiles[:, 13], 1)
        np.testing.assert_array_equal(tiles[:90, 7:13], 2)
        np.testing.assert_array_equal(tint[1:60, 7:13], 170)
        np.testing.assert_array_equal(tint[100:120, 7:], 240)
        self.assertTrue((tiles[-190:, 7:] == 1).all())
        render.old.south = True
        render.old.count = 0
        fresh = np.ones_like(tiles)
        colour = previous[::-1].copy()
        meadow(render, fresh, colour, ~stripe(0), stripe(1))
        np.testing.assert_array_equal(colour[:100], previous[::-1][:100])
        np.testing.assert_array_equal(colour[-30:-1, 7:13], 170)
        np.testing.assert_array_equal(fresh[-60:, 7:13], 2)

    def test_long_cut(self):
        heights = np.full((320, 150), 100.0)
        heights[:, 70:78] -= 36
        softened = grade(heights, (12, 95), 0, copied_is_south=True)
        self.assertGreater(softened[240, 74], heights[240, 74] + 10)
        self.assertLess(softened[240, 74], softened[240, 60])
        with self.assertRaisesRegex(ValueError, "short advance"):
            grade(heights, (12, 295), 0, copied_is_south=True)
        heights[95, 36] = np.nan
        with self.assertRaisesRegex(ValueError, "invalid relief"):
            grade(heights, (12, 95), 0, copied_is_south=True)


load_tests = registered(YardTest, GradeTest)
