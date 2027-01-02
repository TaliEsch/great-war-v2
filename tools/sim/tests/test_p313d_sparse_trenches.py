"""Standing simulator tests for Sedan D0 (P313d) sparse-trench and template-to-purchase paths."""

from __future__ import annotations

import importlib.util
import unittest
from pathlib import Path
from types import SimpleNamespace

from tools.sim import earthworks, p313d_sparse, real_maps, weapons

HAS_SIM_RUNTIME = (
    importlib.util.find_spec("sim") is not None and importlib.util.find_spec("sim.attack.world") is not None
)


class _StubP313dWorld:
    def __init__(self, **_kw):
        self.now = 0.0
        self.objects = {}
        self.spawn_points = {}
        self.local_ai_player_id = None
        self.lua_errors = []
        self._hooks = []
        self._next_id = 1
        self.connected = []
        self.always_visible = False

    def add_physics_hook(self, fn):
        self._hooks.append(fn)

    def is_los_blocked_by_smoke(self, *_a, **_kw):
        return False

    def can_see_position(self, *_a):
        return True

    def connect_trenches(self, a, b):
        self.connected.append((a, b))

    def begin_battle_phase(self):
        return None

    def advance_physics(self, duration, **_kw):
        self.now += duration

    def _step_combat_and_capture(self, *_a, **_kw):
        return None

    def add_player(self, *, name, team_id, faction, is_human, currency):
        oid = self._next_id
        self._next_id += 1
        obj = SimpleNamespace(
            id=oid,
            name=name,
            team_id=team_id,
            faction=faction,
            is_human=is_human,
            currency=currency,
            classification="Player",
            obj_type="PLAYER",
            owner_id=oid,
            valid=True,
            states=set(),
        )
        self.objects[oid] = obj
        return obj

    def add_trench(self, *, name, obj_type, owner_id, x, y, **opts):
        oid = self._next_id
        self._next_id += 1
        owner = self.objects[owner_id]
        max_occupation = opts.pop("max_occupation", 2)
        is_hq = opts.pop("is_hq", False)
        is_capture_point = opts.pop("is_capture_point", False)
        if opts:
            raise TypeError(f"unexpected kwargs: {sorted(opts)}")
        states = set()
        if is_hq:
            states.add("HQ")
        if is_capture_point:
            states.add("CapturePoint")
        obj = SimpleNamespace(
            id=oid,
            name=name,
            obj_type=obj_type,
            owner_id=owner_id,
            team_id=owner.team_id,
            capture_owning_team=owner.team_id,
            faction=owner.faction,
            classification="Building",
            x=float(x),
            y=float(y),
            facing=90.0,
            facing_explicit=False,
            health=800.0,
            max_health=800.0,
            max_occupation=max_occupation,
            valid=True,
            is_wire=False,
            is_razorwire=False,
            is_turret=False,
            is_at_turret=False,
            is_mortar_spur=False,
            is_aa_spur=False,
            is_balloon=False,
            damage_group="Armor_Structure",
            states=states,
        )
        self.objects[oid] = obj
        return obj

    def add_company(self, *, obj_type, owner_id, x, y):
        oid = self._next_id
        self._next_id += 1
        owner = self.objects[owner_id]
        obj = SimpleNamespace(
            id=oid,
            name=f"CO_{oid}",
            obj_type=obj_type,
            owner_id=owner_id,
            team_id=owner.team_id,
            faction=owner.faction,
            classification="Company",
            x=float(x),
            y=float(y),
            health=100.0,
            max_health=100.0,
            occupied_trench_id=None,
            order=None,
            valid=True,
            is_artillery=False,
            is_aircraft=False,
            is_tank=False,
            states=set(),
        )
        self.objects[oid] = obj
        return obj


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
            self.assertAlmostEqual(weapons.weapon_fire_bearing_deg(trench), 270.0, delta=0.1)
            self.assertLess(trench.y, bmap.north_flags[0][2])
            self.assertLess(trench.y, bmap.north_flags[1][2])

    def test_no_template_layout_stays_empty_without_fabrication(self):
        self.assertEqual(earthworks.layout((-940.0, 10820.0), "Faction2", 1, template=[]), [])
        tpl = p313d_sparse.north_template_rows()
        self.assertEqual(earthworks.layout((-940.0, 10820.0), "Faction2", 1, template=tpl), tpl)

    def test_validate_config_and_forward_trenches_l2_filtering(self):
        with self.assertRaises(ValueError):
            p313d_sparse._validate_config(p313d_sparse.P313dConfig(mode="bogus"))
        with self.assertRaises(ValueError):
            p313d_sparse._validate_config(p313d_sparse.P313dConfig(tech_level="late"))
        with self.assertRaises(ValueError):
            p313d_sparse._validate_config(p313d_sparse.P313dConfig(defender="unknown"))

        world = SimpleNamespace(
            objects={
                1: SimpleNamespace(
                    valid=True,
                    owner_id=10,
                    classification="Building",
                    obj_type="FIRING_TRENCH_BASIC_00",
                    y=3620.0,
                    states=set(),
                ),
                2: SimpleNamespace(
                    valid=True,
                    owner_id=10,
                    classification="Building",
                    obj_type="TRENCH_TRIANGLE_TEST",
                    y=3620.0,
                    states=set(),
                ),
                3: SimpleNamespace(
                    valid=True,
                    owner_id=10,
                    classification="Building",
                    obj_type="COMMUNICATION_TRENCH_TRIANGLE_TEST",
                    y=3620.0,
                    states=set(),
                ),
                4: SimpleNamespace(
                    valid=True,
                    owner_id=10,
                    classification="Building",
                    obj_type="FIRING_TRENCH_BASIC_00",
                    y=10820.0,
                    states={"HQ"},
                ),
            }
        )
        fwd = p313d_sparse._forward_trenches(world, 10)
        self.assertEqual([o.obj_type for o in fwd], ["FIRING_TRENCH_BASIC_00", "TRENCH_TRIANGLE_TEST"])

    def test_stub_world_stock_python_deducts_supply_skips_host_and_counts_losses_with_reinforcements(self):
        host_constructed = []
        created_worlds = []

        class _ExplodingHost:
            def __init__(self, *_a, **_kw):
                host_constructed.append(True)

        def _make_world(**kw):
            w = _StubP313dWorld(**kw)
            created_worlds.append(w)
            return w

        rt = SimpleNamespace(
            world_cls=_make_world,
            host_cls=_ExplodingHost,
            company_order_cls=lambda **kw: SimpleNamespace(**kw),
            paths_cls=object,
            runner_mod=None,
        )
        paths = SimpleNamespace(v2_lua=Path("/tmp"), modtools_lua=None)
        res = p313d_sparse.run_p313d_scenario(
            p313d_sparse.P313dConfig(mode="template_purchase", tech_level="middle", defender="stock", duration_s=1.0),
            runtime=rt,
            paths=paths,
        )
        self.assertEqual(host_constructed, [])
        self.assertEqual(res["boot_kind"], "stock_python")
        self.assertEqual(res["forward_trenches_spawned"], 2)
        self.assertEqual(res["forward_trench_coords"], sorted(p313d_sparse.P313D_NORTH_TRENCH_XY))
        # Verify real Supply deduction via earthworks.purchase (not free pre-spawn).
        w = created_worlds[0]
        def_pl = next(o for o in w.objects.values() if o.classification == "Player" and o.faction == "Faction2")
        self.assertLess(def_pl.currency, p313d_sparse.P313D_DEFENDER_SUPPLY)

        # Verify reinforcements and aircraft never produce negative losses or corrupt ground counts.
        extra_co = w.add_company(obj_type="COMPANY_INFANTRY_GERMAN", owner_id=def_pl.id, x=0.0, y=5000.0)
        air_co = w.add_company(obj_type="COMPANY_AIRCRAFT_GERMAN_RECON", owner_id=def_pl.id, x=7660.0, y=5660.0)
        air_co.is_aircraft = True
        air_co.valid = False
        self.assertTrue(p313d_sparse._is_ground_company(extra_co, def_pl.id))
        self.assertFalse(p313d_sparse._is_ground_company(air_co, def_pl.id))
        self.assertEqual(res["defender_losses"], 0)
        self.assertEqual(res["attacker_losses"], 0)


@unittest.skipUnless(HAS_SIM_RUNTIME, "requires private sim.attack runtime")
class P313dSparseStandingSimTest(unittest.TestCase):
    def test_zero_spawn_and_preexisting_two_trenches_both_tech_levels(self):
        for tech in p313d_sparse.P313D_TECH_LEVELS:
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

    def test_template_purchase_and_zero_spawn_with_stock_and_v2_commanders(self):
        for tech in p313d_sparse.P313D_TECH_LEVELS:
            res_tp = p313d_sparse.run_p313d_scenario(
                p313d_sparse.P313dConfig(mode="template_purchase", tech_level=tech, defender="stock", duration_s=45.0)
            )
            self.assertEqual(res_tp["lua_errors"], [])
            self.assertIn(res_tp["boot_kind"], ("stock_lua", "stock_python"))
            self.assertEqual(res_tp["forward_trenches_spawned"], 2)
            self.assertEqual(res_tp["forward_trench_coords"], sorted(p313d_sparse.P313D_NORTH_TRENCH_XY))
            self.assertGreaterEqual(res_tp["defender_losses"], 0)

            res_zs = p313d_sparse.run_p313d_scenario(
                p313d_sparse.P313dConfig(mode="zero_spawn", tech_level=tech, defender="stock", duration_s=30.0)
            )
            self.assertEqual(res_zs["lua_errors"], [])
            self.assertEqual(res_zs["forward_trenches_spawned"], 0)

        for defender in ("v2_old", "v2_new"):
            for mode in ("template_purchase", "zero_spawn"):
                res_v2 = p313d_sparse.run_p313d_scenario(
                    p313d_sparse.P313dConfig(mode=mode, tech_level="middle", defender=defender, duration_s=30.0)
                )
                self.assertEqual(res_v2["lua_errors"], [])
                self.assertEqual(res_v2["boot_kind"], defender)
                self.assertGreaterEqual(res_v2["defender_losses"], 0)
                if mode == "zero_spawn":
                    self.assertEqual(res_v2["forward_trenches_spawned"], 0)


if __name__ == "__main__":
    unittest.main()
