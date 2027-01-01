"""Unit tests for real authored map loading, terrain LOS/woods/water physics, and template parsing."""

from __future__ import annotations

import unittest
from types import SimpleNamespace

from tools.sim import real_maps


class RealMapsTest(unittest.TestCase):
    def test_load_provins_d2_real_map_has_stream_roads_woods_and_elevation(self):
        bmap = real_maps.load_battlefield_map("provins-d2")
        self.assertEqual(bmap.map_id, "provins-d2")
        self.assertEqual(bmap.stock_map_family, "FAR_20X22_MAP_05")
        self.assertGreaterEqual(len(bmap.north_flags), 2)
        self.assertGreaterEqual(len(bmap.south_flags), 2)
        self.assertGreaterEqual(len(bmap.streams), 1)
        self.assertGreaterEqual(len(bmap.roads), 1)
        self.assertGreaterEqual(len(bmap.fords), 1)
        self.assertGreaterEqual(len(bmap.woods), 1)
        # Stream point slows movement while ford point keeps full speed
        s_pt = bmap.streams[0].pts_xy[0]
        self.assertLess(bmap.water_speed_mult(s_pt[0], s_pt[1]), 1.0)
        fx, fy, _ = bmap.fords[0]
        self.assertEqual(bmap.water_speed_mult(fx, fy), 1.0)

    def test_ridge_blocks_ground_los_but_balloon_sees_over_it(self):
        ridge_map = real_maps.BattlefieldMap(
            map_id="test-ridge",
            label="Ridge",
            stock_map_family="",
            bounds_xy=((-5000.0, -5000.0), (5000.0, 5000.0)),
            north_hq=(0.0, 4000.0),
            south_hq=(0.0, -4000.0),
            north_flags=(),
            south_flags=(),
            front_lines=(),
            roads=(),
            streams=(),
            fords=(),
            woods=(),
            elevation_points=(),
            relief_hills=((300.0, 0.0, 0.0, 900.0, 900.0, 0.0),),
        )
        north_inf = SimpleNamespace(x=0.0, y=2000.0, is_aircraft=False, is_balloon=False, is_tank=False)
        south_inf = SimpleNamespace(x=0.0, y=-2000.0, is_aircraft=False, is_balloon=False, is_tank=False)
        balloon = SimpleNamespace(x=0.0, y=2000.0, is_aircraft=False, is_balloon=True, is_tank=False)
        self.assertFalse(ridge_map.has_los(north_inf, south_inf))
        self.assertTrue(ridge_map.has_los(balloon, south_inf))

    def test_blocking_woods_occlude_ground_los(self):
        wood_map = real_maps.BattlefieldMap(
            map_id="test-wood",
            label="Wood",
            stock_map_family="",
            bounds_xy=((-5000.0, -5000.0), (5000.0, 5000.0)),
            north_hq=(0.0, 4000.0),
            south_hq=(0.0, -4000.0),
            north_flags=(),
            south_flags=(),
            front_lines=(),
            roads=(),
            streams=(),
            fords=(),
            woods=(real_maps.WoodCopse(0.0, 0.0, 600.0, True),),
            elevation_points=(),
        )
        a = SimpleNamespace(x=0.0, y=2000.0, is_aircraft=False, is_balloon=False, is_tank=False)
        b = SimpleNamespace(x=0.0, y=-2000.0, is_aircraft=False, is_balloon=False, is_tank=False)
        self.assertFalse(wood_map.has_los(a, b))
        self.assertTrue(wood_map.in_woods(100.0, 100.0, blocking_only=True))

    def test_parse_trench_template_lua_handles_either_xy_order(self):
        sample = """return {
            {
                ["Position"] = { ["Y"] = 5220.0, ["X"] = -5260.0, },
                ["Facing"] = 329.1,
                ["ObjectType"] = "FIRING_TRENCH_BASIC_01",
            },
            {
                ["Position"] = { ["X"] = 1200.0, ["Y"] = -3400.0, },
                ["Facing"] = 90.0,
                ["ObjectType"] = "TRENCH_SPUR_MORTAR_STOKES",
            },
        }"""
        rows = real_maps.parse_trench_template_lua(sample)
        self.assertEqual(len(rows), 2)
        self.assertEqual(rows[0]["ObjectType"], "FIRING_TRENCH_BASIC_01")
        self.assertEqual((rows[0]["Position"]["X"], rows[0]["Position"]["Y"]), (-5260.0, 5220.0))
        self.assertEqual(rows[1]["ObjectType"], "TRENCH_SPUR_MORTAR_STOKES")
        self.assertEqual((rows[1]["Position"]["X"], rows[1]["Position"]["Y"]), (1200.0, -3400.0))
