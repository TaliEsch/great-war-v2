"""Unit tests for real authored map loading, terrain LOS/woods/water physics, and template parsing."""

from __future__ import annotations

import unittest
from types import SimpleNamespace

from tools.sim import real_maps, sim_truth


def _stub_map(map_id: str, label: str, **overrides) -> real_maps.BattlefieldMap:
    fields = dict(
        map_id=map_id,
        label=label,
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
    )
    fields.update(overrides)
    return real_maps.BattlefieldMap(**fields)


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
        ridge_map = _stub_map("test-ridge", "Ridge", relief_hills=((300.0, 0.0, 0.0, 900.0, 900.0, 0.0),))
        north_inf = SimpleNamespace(x=0.0, y=2000.0, is_aircraft=False, is_balloon=False, is_tank=False)
        south_inf = SimpleNamespace(x=0.0, y=-2000.0, is_aircraft=False, is_balloon=False, is_tank=False)
        balloon = SimpleNamespace(x=0.0, y=2000.0, is_aircraft=False, is_balloon=True, is_tank=False)
        self.assertFalse(ridge_map.has_los(north_inf, south_inf))
        self.assertTrue(ridge_map.has_los(balloon, south_inf))

    def test_blocking_woods_occlude_ground_los(self):
        wood_map = _stub_map("test-wood", "Wood", woods=(real_maps.WoodCopse(0.0, 0.0, 600.0, True),))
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
                ["Position"] = { ["X"] = 1.2e-05, ["Y"] = -3400.0, },
                ["Facing"] = 90.0,
                ["ObjectType"] = "TRENCH_SPUR_MORTAR_STOKES",
            },
        }"""
        rows = real_maps.parse_trench_template_lua(sample)
        self.assertEqual(len(rows), 2)
        self.assertEqual(rows[0]["ObjectType"], "FIRING_TRENCH_BASIC_01")
        self.assertEqual((rows[0]["Position"]["X"], rows[0]["Position"]["Y"]), (-5260.0, 5220.0))
        self.assertEqual(rows[1]["ObjectType"], "TRENCH_SPUR_MORTAR_STOKES")
        self.assertAlmostEqual(rows[1]["Position"]["X"], 1.2e-05)
        self.assertEqual(rows[1]["Position"]["Y"], -3400.0)

    def test_install_terrain_physics_balloon_radius_and_positional_smoke_kwarg(self):
        ridge_map = _stub_map("r", "R", relief_hills=((300.0, 0.0, 0.0, 900.0, 900.0, 0.0),))
        balloon = SimpleNamespace(
            id=1,
            valid=True,
            owner_id=10,
            classification="Building",
            obj_type="TRENCH_SPUR_OBS_BALLOON_ALLIES",
            x=0.0,
            y=2000.0,
            is_aircraft=False,
            is_balloon=True,
            is_artillery=False,
            is_turret=False,
            states={"IsDeployed"},
        )
        hooks = []
        world = SimpleNamespace(
            objects={1: balloon},
            always_visible=False,
            vision_radius=3200.0,
            hq_vision_radius=2400.0,
            balloon_vision_radius=5000.0,
            spur_vision_radius=4800.0,
            add_physics_hook=hooks.append,
            is_los_blocked_by_smoke=lambda *_a, **_kw: False,
            can_see_position=lambda *_a: True,
        )
        real_maps.install_terrain_physics(world, ridge_map)
        self.assertTrue(world.can_see_position(10, 0.0, -2000.0))  # 4000u <= 5000u balloon radius
        self.assertFalse(world.can_see_position(10, 0.0, -4500.0))  # 6500u > 5000u balloon radius
        self.assertTrue(world.is_los_blocked_by_smoke(0.0, 2000.0, 0.0, -2000.0, False))  # positional arg
        self.assertFalse(world.is_los_blocked_by_smoke(0.0, 2000.0, 0.0, -2000.0, True))  # aircraft sees over ridge

    def test_apply_real_map_respects_trench_capacity_skips_tanks_and_updates_spawns(self):
        bmap = _stub_map(
            "m",
            "M",
            north_hq=(100.0, 5000.0),
            south_hq=(-100.0, -5000.0),
            north_flags=(("X", 0.0, 2000.0),),
            south_flags=(("A", 0.0, -2000.0),),
        )

        def obj(oid, **kw):
            base = dict(
                id=oid,
                valid=True,
                owner_id=20,
                classification="Company",
                obj_type="COMPANY_INFANTRY_FRENCH",
                x=0.0,
                y=0.0,
                facing=0.0,
                max_occupation=1,
                occupied_trench_id=None,
                is_artillery=False,
                is_tank=False,
                is_aircraft=False,
                is_wire=False,
                is_turret=False,
                is_balloon=False,
                is_mortar_spur=False,
                states=set(),
            )
            base.update(kw)
            return SimpleNamespace(**base)

        ai_hq = obj(1, owner_id=10, classification="Building", obj_type="HQ", states={"HQ"})
        en_hq = obj(2, owner_id=20, classification="Building", obj_type="HQ", states={"HQ"})
        cp_n = obj(3, owner_id=10, classification="Building", obj_type="CP", states={"CapturePoint"})
        cp_s = obj(4, owner_id=20, classification="Building", obj_type="CP", states={"CapturePoint"})
        tr1 = obj(5, owner_id=20, classification="Building", obj_type="FIRING_TRENCH_BASIC", max_occupation=1)
        c1, c2 = obj(6), obj(7)
        tank = obj(8, is_tank=True)
        wire = obj(9, classification="Building", obj_type="GRID_PLACE_BARBWIRE_00", is_wire=True)
        tur = obj(10, classification="Building", obj_type="TURRET_MG_VICKERS", is_turret=True)
        objs = {o.id: o for o in (ai_hq, en_hq, cp_n, cp_s, tr1, c1, c2, tank, wire, tur)}
        world = SimpleNamespace(
            objects=objs,
            spawn_points={},
            always_visible=False,
            vision_radius=3200.0,
            hq_vision_radius=2400.0,
            add_physics_hook=lambda _h: None,
            is_los_blocked_by_smoke=lambda *_a, **_kw: False,
            can_see_position=lambda *_a: True,
            kill_object=lambda oid, **_kw: setattr(objs[oid], "valid", False),
        )
        handles = SimpleNamespace(
            world=world,
            ai_player=SimpleNamespace(id=10, faction="Faction2"),
            human_player=SimpleNamespace(id=20, faction="Faction1"),
            ai_hq=ai_hq,
            enemy_hq=en_hq,
            ai_cps=[cp_n],
            enemy_cps=[cp_s],
            ai_heavy_arty=[],
            ai_light_arty=[],
            human_arty=[],
            ai_balloon=None,
            enemy_balloon=None,
            enemy_wires=[wire],
            enemy_turrets=[tur],
        )
        real_maps.apply_real_map(handles, bmap, duel=False)
        self.assertEqual(tr1.max_occupation, 2)  # real game XML: 2 companies per firing trench
        self.assertEqual(c1.occupied_trench_id, 5)
        self.assertEqual(c2.occupied_trench_id, 5)  # second company fits in the same firing trench
        self.assertIsNone(tank.occupied_trench_id)  # tank never garrisoned
        self.assertEqual(wire.y, -2000.0 + 920.0)  # scripted wire repositioned to south flag
        self.assertEqual(tur.y, -2000.0 + 380.0)
        self.assertIn(10, world.spawn_points)
        self.assertIn(20, world.spawn_points)

    def test_woods_hide_troops_from_balloons_and_distant_ground(self):
        bmap = real_maps.BattlefieldMap(
            map_id="wood-hide",
            label="WoodHide",
            stock_map_family="FAR_20X25_MAP_01",
            bounds_xy=((-6000.0, -6000.0), (6000.0, 6000.0)),
            north_hq=(0.0, 5000.0),
            south_hq=(0.0, -5000.0),
            north_flags=(),
            south_flags=(),
            front_lines=(),
            roads=(),
            streams=(),
            fords=(),
            woods=(real_maps.WoodCopse(0.0, 0.0, 700.0, True),),
            elevation_points=(),
        )
        balloon = SimpleNamespace(
            id=1,
            owner_id=10,
            valid=True,
            classification="Building",
            obj_type="OBSERVATION_BALLOON",
            x=0.0,
            y=2500.0,
            is_balloon=True,
            is_aircraft=False,
            is_turret=False,
            is_artillery=False,
            states={"IsDeployed"},
        )
        far_inf = SimpleNamespace(
            id=2,
            owner_id=10,
            valid=True,
            classification="Company",
            obj_type="COMPANY_INFANTRY",
            x=0.0,
            y=1500.0,
            is_balloon=False,
            is_aircraft=False,
            is_turret=False,
            is_artillery=False,
            states=set(),
        )
        objs = {1: balloon, 2: far_inf}
        world = SimpleNamespace(
            objects=objs,
            always_visible=False,
            vision_radius=3200.0,
            hq_vision_radius=2400.0,
            balloon_vision_radius=12000.0,
            add_physics_hook=lambda _h: None,
            is_los_blocked_by_smoke=lambda *_a, **_kw: False,
            can_see_position=lambda *_a: True,
        )
        real_maps.install_terrain_physics(world, bmap)
        # Balloon and 1500u infantry cannot spot inside woods; direct fire >900u into woods blocked.
        self.assertFalse(world.can_see_position(10, 0.0, 0.0))
        self.assertTrue(world.is_los_blocked_by_smoke(0.0, 1500.0, 0.0, 0.0))
        # Moving ground infantry within 750u reveals woods; aircraft also spots woods.
        far_inf.y = 600.0
        self.assertTrue(world.can_see_position(10, 0.0, 0.0))
        self.assertFalse(world.is_los_blocked_by_smoke(0.0, 600.0, 0.0, 0.0))

    def test_dense_woods_blocks_tanks_and_grants_infantry_brush_and_cover_region(self):
        bmap = _stub_map("wood-move", "WoodMove", woods=(real_maps.WoodCopse(0.0, 0.0, 600.0, True),))
        tank = SimpleNamespace(
            id=1,
            valid=True,
            owner_id=10,
            classification="Company",
            obj_type="COMPANY_TANK_BRITISH_M4",
            x=0.0,
            y=900.0,
            occupied_trench_id=None,
            is_aircraft=False,
            is_artillery=False,
            is_tank=True,
            states=set(),
        )
        inf = SimpleNamespace(
            id=2,
            valid=True,
            owner_id=10,
            classification="Company",
            obj_type="COMPANY_INFANTRY_BRITISH",
            x=0.0,
            y=900.0,
            occupied_trench_id=None,
            is_aircraft=False,
            is_artillery=False,
            is_tank=False,
            states=set(),
        )
        hooks = []
        world = SimpleNamespace(
            objects={1: tank, 2: inf},
            always_visible=False,
            add_physics_hook=hooks.append,
            is_los_blocked_by_smoke=lambda *_a, **_kw: False,
            can_see_position=lambda *_a: True,
        )
        real_maps.install_terrain_physics(world, bmap)
        hooks[0](world, 1.0)
        tank.y = 200.0
        inf.y = 200.0
        hooks[0](world, 1.0)
        self.assertEqual(tank.y, 900.0)
        self.assertEqual(inf.y, 200.0)
        self.assertIn("IsInBrush", inf.states)
        self.assertIn("InCoverRegion", inf.states)
        inf.y = -900.0
        hooks[0](world, 1.0)
        self.assertNotIn("IsInBrush", inf.states)
        self.assertNotIn("InCoverRegion", inf.states)

    def test_terrain_and_sim_truth_vision_compose_in_both_orders(self):
        bmap = _stub_map(
            "compose",
            "Compose",
            relief_hills=((300.0, 0.0, 0.0, 900.0, 900.0, 0.0),),
            woods=(real_maps.WoodCopse(3000.0, 3000.0, 500.0, True),),
        )
        for truth_first in (True, False):
            balloon = SimpleNamespace(
                id=1,
                valid=True,
                owner_id=10,
                classification="Building",
                obj_type="TRENCH_SPUR_OBS_BALLOON_ALLIES",
                x=0.0,
                y=2000.0,
                health=300.0,
                max_health=300.0,
                is_aircraft=False,
                is_balloon=True,
                is_artillery=False,
                is_turret=False,
                states={"IsDeployed"},
            )
            fighter = SimpleNamespace(
                id=2,
                valid=True,
                owner_id=20,
                classification="Company",
                obj_type="COMPANY_Aircraft_British_Air_Superiority",
                x=3000.0,
                y=3000.0,
                is_aircraft=True,
                is_balloon=False,
                is_artillery=False,
                is_turret=False,
                states=set(),
            )
            recon = SimpleNamespace(
                id=3,
                valid=True,
                owner_id=30,
                classification="Company",
                obj_type="COMPANY_Aircraft_British_Recon",
                x=3000.0,
                y=3000.0,
                is_aircraft=True,
                is_balloon=False,
                is_artillery=False,
                is_turret=False,
                states=set(),
            )
            world = SimpleNamespace(
                objects={1: balloon, 2: fighter, 3: recon},
                always_visible=False,
                metrics={},
                trace=[],
                _smoke_zones=[{"x": -4000.0, "y": -4000.0, "radius": 300.0}],
                on_capture_event=None,
                step_physics=lambda _dt: None,
                _step_combat_and_capture=lambda _dt: None,
                add_physics_hook=lambda _h: None,
                record=lambda *_a, **_kw: None,
                is_los_blocked_by_smoke=lambda *_a, **_kw: False,
                can_see_position=lambda *_a: True,
            )
            if truth_first:
                sim_truth.install_world_truth(world)
                real_maps.install_terrain_physics(world, bmap)
            else:
                real_maps.install_terrain_physics(world, bmap)
                sim_truth.install_world_truth(world)
            # Balloon sees over the ridge even when an unrelated smoke zone is active.
            self.assertTrue(world.can_see_position(10, 0.0, -2000.0))
            # Combat aircraft has 0 reveal radius; recon aircraft reveals woods within 2000 u.
            self.assertFalse(world.can_see_position(20, 3000.0, 3000.0))
            self.assertTrue(world.can_see_position(30, 3000.0, 3000.0))
            self.assertFalse(world.can_see_position(30, 3000.0, 6000.0))
