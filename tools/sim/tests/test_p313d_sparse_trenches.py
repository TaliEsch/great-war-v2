"""Standing simulator tests for Sedan D0 (P313d) sparse-trench and template-to-purchase paths."""

from __future__ import annotations

import importlib.util
import unittest
from types import SimpleNamespace

from tools.sim import earthworks, p313d_sparse, real_maps, weapons

HAS_SIM_RUNTIME = (
    importlib.util.find_spec("sim") is not None and importlib.util.find_spec("sim.attack.world") is not None
)


class P313dSparseGeometryTest(unittest.TestCase):
    def test_sedan_d0_geometry_and_south_facing_two_trench_template(self):
        bmap = real_maps.load_battlefield_map(p313d_sparse.SEDAN_MAP_ID)
        self.assertEqual(bmap.north_hq, (-940.0, 10820.0))
        self.assertEqual(bmap.north_flags, (("X", -7180.0, 5900.0), ("Y", 7660.0, 5660.0)))

        rows = p313d_sparse.north_template_rows()
        self.assertEqual(len(rows), 2)
        coords = [(r["Position"]["X"], r["Position"]["Y"]) for r in rows]
        self.assertEqual(coords, list(p313d_sparse.P313D_NORTH_TRENCH_XY))
        for row in rows:
            trench = SimpleNamespace(
                obj_type=row["ObjectType"],
                x=row["Position"]["X"],
                y=row["Position"]["Y"],
                facing=row["Facing"],
                facing_explicit=True,
                is_turret=False,
                is_at_turret=False,
            )
            # South-facing 270 deg bearing faces the southern approach (y=3020), away from the flags (y=5900/5660).
            self.assertAlmostEqual(weapons.weapon_fire_bearing_deg(trench), 270.0, delta=0.1)
            self.assertLess(trench.y, bmap.north_flags[0][2])
            self.assertLess(trench.y, bmap.north_flags[1][2])

    def test_no_template_layout_stays_empty_without_fabrication(self):
        self.assertEqual(earthworks.layout((-940.0, 10820.0), "Faction2", 1, template=[]), [])
        tpl = p313d_sparse.north_template_rows()
        self.assertEqual(earthworks.layout((-940.0, 10820.0), "Faction2", 1, template=tpl), tpl)


@unittest.skipUnless(HAS_SIM_RUNTIME, "requires private sim.attack runtime")
class P313dSparseStandingSimTest(unittest.TestCase):
    def test_zero_spawn_and_preexisting_two_trenches_both_tech_levels(self):
        for tech in p313d_sparse.P313D_TECH_LEVELS:
            # 1. Zero-spawn (no-template map): 0 forward trenches; passive HQ loses Y, active cover holds Y.
            z_pass = p313d_sparse.run_p313d_scenario(
                p313d_sparse.P313dConfig(mode="zero_spawn", tech_level=tech, defender="passive_hq", duration_s=220.0)
            )
            self.assertEqual(z_pass["forward_trenches_spawned"], 0)
            self.assertFalse(z_pass["y_flag_held"])
            self.assertTrue(z_pass["x_flag_held"])

            z_act = p313d_sparse.run_p313d_scenario(
                p313d_sparse.P313dConfig(mode="zero_spawn", tech_level=tech, defender="active_y", duration_s=220.0)
            )
            self.assertEqual(z_act["forward_trenches_spawned"], 0)
            self.assertTrue(z_act["y_flag_held"])
            self.assertGreaterEqual(z_act["attacker_losses"], 1)

            # 2. Pre-existing two trenches: empty trenches lose Y, manned trench at (7220, 3620) holds Y.
            p_pass = p313d_sparse.run_p313d_scenario(
                p313d_sparse.P313dConfig(
                    mode="preexisting_two_trenches", tech_level=tech, defender="passive_hq", duration_s=220.0
                )
            )
            self.assertEqual(p_pass["forward_trenches_spawned"], 2)
            self.assertFalse(p_pass["y_flag_held"])

            p_act = p313d_sparse.run_p313d_scenario(
                p313d_sparse.P313dConfig(
                    mode="preexisting_two_trenches", tech_level=tech, defender="active_y", duration_s=220.0
                )
            )
            self.assertEqual(p_act["forward_trenches_spawned"], 2)
            self.assertTrue(p_act["y_flag_held"])
            self.assertGreaterEqual(p_act["defender_in_trench_end"], 1)

    def test_template_purchase_with_stock_control_early_and_middle(self):
        for tech in p313d_sparse.P313D_TECH_LEVELS:
            res = p313d_sparse.run_p313d_scenario(
                p313d_sparse.P313dConfig(mode="template_purchase", tech_level=tech, defender="stock", duration_s=60.0)
            )
            self.assertEqual(res["lua_errors"], [])
            self.assertIn(res["boot_kind"], ("stock_lua", "stock_python"))
            self.assertEqual(res["forward_trenches_spawned"], 2)
            self.assertEqual(res["forward_trench_coords"], sorted(p313d_sparse.P313D_NORTH_TRENCH_XY))


if __name__ == "__main__":
    unittest.main()
