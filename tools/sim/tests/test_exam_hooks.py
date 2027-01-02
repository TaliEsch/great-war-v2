"""Unit tests for exam fixture constraints and passive battle observation hooks."""

from __future__ import annotations

import unittest
from types import SimpleNamespace

from tools.sim import earthworks, exam_hooks

DEF_OWNER_ID = 11
COMP_UNIT_ID = 2


def _make_obj(oid: int, **kwargs):
    defaults = dict(
        id=oid,
        name=f"obj_{oid}",
        obj_type="COMPANY_INFANTRY_BRITISH",
        valid=True,
        classification="Company",
        owner_id=10,
        team_id=1,
        faction="Faction1",
        x=0.0,
        y=0.0,
        facing=90.0,
        health=100.0,
        max_health=100.0,
        morale=100.0,
        occupied_trench_id=None,
        order=None,
        suppressed_until=-1.0,
        is_artillery=False,
        is_aircraft=False,
        is_tank=False,
        is_wire=False,
        is_turret=False,
        is_at_turret=False,
        is_mortar_spur=False,
        is_aa_spur=False,
        is_balloon=False,
        states=set(),
    )
    defaults.update(kwargs)
    return SimpleNamespace(**defaults)


class ExamHooksTest(unittest.TestCase):
    def test_firing_sectors_distinct_angles_and_trench_tiers(self):
        mg_left = _make_obj(
            1,
            classification="Building",
            obj_type="TRENCH_SPUR_MG_VICKERS_01",
            x=-900.0,
            y=0.0,
            facing=215.0,  # spur connector faces 215 -> fires along 35 deg (NE toward (0, 600))
            is_turret=True,
        )
        mg_right = _make_obj(
            2,
            classification="Building",
            obj_type="TURRET_MG_VICKERS",
            x=900.0,
            y=0.0,
            facing=145.0,  # turret fires along 145 deg (NW toward (0, 600))
            is_turret=True,
        )
        trench_l3 = _make_obj(
            3,
            classification="Building",
            obj_type="FIRING_TRENCH_ADVANCED_00",
            x=0.0,
            y=-1500.0,
            facing=90.0,
        )
        mortar = _make_obj(
            4,
            classification="Building",
            obj_type="TRENCH_SPUR_MORTAR_STOKES",
            x=0.0,
            y=-2000.0,
            is_mortar_spur=True,
        )
        s_left = exam_hooks.firing_sector(mg_left)
        s_right = exam_hooks.firing_sector(mg_right)
        s_trench = exam_hooks.firing_sector(trench_l3)
        s_mortar = exam_hooks.firing_sector(mortar)
        self.assertIsNotNone(s_left)
        self.assertIsNotNone(s_right)
        self.assertEqual(s_trench["range_u"], exam_hooks.DEFAULT_RIFLE_RANGE_U + 300.0)
        self.assertEqual(s_trench["half_arc_deg"], 60.0)
        self.assertEqual(s_trench["fire_bearing_deg"], 270.0)
        self.assertTrue(exam_hooks.sector_covers_point(s_trench, 0.0, -3500.0))
        self.assertFalse(exam_hooks.sector_covers_point(s_trench, 0.0, 500.0))
        light_gun = _make_obj(
            5,
            classification="Company",
            obj_type="TRENCH_LIGHT_FIELD_GUN_COMPANY_GERMAN_00",
            facing=270.0,
            is_artillery=True,
        )
        heavy_gun = _make_obj(
            6,
            classification="Company",
            obj_type="TRENCH_ARTILLERY_COMPANY_BRITISH_00",
            facing=90.0,
            is_artillery=True,
        )
        s_light = exam_hooks.firing_sector(light_gun)
        s_heavy = exam_hooks.firing_sector(heavy_gun)
        self.assertEqual((s_light["min_range_u"], s_light["range_u"], s_light["half_arc_deg"]), (1300.0, 17500.0, 70.0))
        self.assertEqual((s_heavy["min_range_u"], s_heavy["range_u"], s_heavy["half_arc_deg"]), (2500.0, 20000.0, 70.0))
        self.assertTrue(exam_hooks.sector_covers_point(s_left, 0.0, 600.0))
        self.assertTrue(exam_hooks.sector_covers_point(s_right, 0.0, 600.0))
        self.assertFalse(exam_hooks.sector_covers_point(s_left, 0.0, -2500.0))
        self.assertTrue(exam_hooks.distinct_firing_angles([s_left, s_right], 0.0, 600.0))
        self.assertFalse(exam_hooks.distinct_firing_angles([s_left], 0.0, 600.0))
        self.assertFalse(exam_hooks.sector_covers_point(s_mortar, 0.0, -1900.0))  # inside 500u min range
        self.assertTrue(exam_hooks.sector_covers_point(s_mortar, 0.0, 0.0))

    def test_breach_crossing_and_smoke_ray_blocking(self):
        breach = exam_hooks.BattleMarker("known_breach", "breach", x=0.0, y=0.0, radius=300.0)
        wires = [(-600.0, 0.0), (600.0, 0.0)]
        self.assertEqual(exam_hooks.segment_crosses_breach((0.0, -500.0), (0.0, 500.0), wires, breach), (True, False))
        self.assertEqual(
            exam_hooks.segment_crosses_breach((-600.0, -500.0), (-600.0, 500.0), wires, breach), (False, True)
        )

        smoke = [{"x": 0.0, "y": 500.0, "radius": 350.0, "start_t": 10.0, "expires_t": 40.0}]
        self.assertTrue(exam_hooks.smoke_blocks_ray(smoke, 20.0, (0.0, 0.0), (0.0, 1200.0)))
        self.assertFalse(exam_hooks.smoke_blocks_ray(smoke, 5.0, (0.0, 0.0), (0.0, 1200.0)))
        self.assertFalse(exam_hooks.smoke_blocks_ray(smoke, 20.0, (900.0, 0.0), (900.0, 1200.0)))

    def test_apply_fixture_constraints_and_scheduled_events(self):
        p0 = SimpleNamespace(id=10, currency=900.0, states=set())
        p1 = SimpleNamespace(id=11, currency=800.0, states=set())
        objects = {i: _make_obj(i, owner_id=11, x=float(i * 100)) for i in range(1, 9)}
        objects[20] = _make_obj(20, owner_id=10, obj_type="TRENCH_ARTILLERY_COMPANY_BRITISH_00", is_artillery=True)
        killed = []

        def kill_obj(oid, *, count_as_loss=True):
            objects[oid].valid = False
            killed.append((oid, count_as_loss))

        world = SimpleNamespace(objects=objects, kill_object=kill_obj)
        handles = SimpleNamespace(world=world, ai_player=p0, human_player=p1)
        templates: dict[int, list[dict]] = {}
        custom_sites = [earthworks.site("FIRING_TRENCH_BASIC_00", 100, -500, 90)]
        setup_called = []
        scheduled_hits = []
        fx = exam_hooks.ExamFixture(
            site_templates={1: custom_sites},
            budgets={0: 320.0, 1: 450.0},
            company_caps={1: 6},
            strip_guns_for_sides=(0,),
            enable_smoke_without_guns=True,
            setup_fn=lambda w, h, ps, b: setup_called.append((len(ps), b)),
            scheduled_events=((15.0, lambda w, h: scheduled_hits.append("feint_lost")),),
        )
        exam_hooks.apply_fixture_constraints(handles, fx, templates, bmap="map")
        self.assertEqual((p0.currency, p1.currency), (320.0, 450.0))
        self.assertEqual(templates[DEF_OWNER_ID], custom_sites)
        live_p1 = [o for o in objects.values() if o.valid and o.owner_id == DEF_OWNER_ID]
        self.assertEqual(len(live_p1), 6)
        self.assertFalse(objects[20].valid)
        self.assertIn("TECH_MECH_OrdersSmokeRounds", p0.states)
        self.assertEqual(setup_called, [(2, "map")])

        fired: set[int] = set()
        exam_hooks.run_scheduled_events(list(fx.scheduled_events), fired, 10.0, world, handles)
        self.assertEqual(scheduled_hits, [])
        exam_hooks.run_scheduled_events(list(fx.scheduled_events), fired, 15.0, world, handles)
        exam_hooks.run_scheduled_events(list(fx.scheduled_events), fired, 20.0, world, handles)
        self.assertEqual(scheduled_hits, ["feint_lost"])

    def test_observer_tracks_paths_sight_spend_suppression_and_stays_passive(self):
        p0 = SimpleNamespace(id=10, currency=500.0)
        p1 = SimpleNamespace(id=11, currency=400.0)
        trench = _make_obj(
            1,
            classification="Building",
            owner_id=11,
            obj_type="FIRING_TRENCH_BASIC_00",
            x=0.0,
            y=-1000.0,
            facing=90.0,
        )
        comp = _make_obj(2, owner_id=10, x=0.0, y=500.0, occupied_trench_id=None)
        enemy = _make_obj(3, owner_id=11, x=0.0, y=-1000.0, occupied_trench_id=1)
        objects = {1: trench, 2: comp, 3: enemy}
        trace = ["keep"]
        visible_targets = {3}

        def can_see(obs_id, x, y):
            trace.append((obs_id, x, y))
            return any(o.id in visible_targets and o.x == x and o.y == y for o in objects.values())

        world = SimpleNamespace(
            now=10.0,
            objects=objects,
            trace=trace,
            can_see_position=can_see,
            _smoke_zones=[{"x": 0.0, "y": 0.0, "radius": 250.0, "expires_at": 25.0}],
        )
        bypass = exam_hooks.BattleMarker(
            "covered_bypass", "corridor", points=((0.0, 500.0), (500.0, 0.0)), radius=200.0
        )
        obs = exam_hooks.BattleObserver([p0, p1], markers=(bypass,))

        before_ids = {1, 2}
        p1.currency = 360.0
        obs.record_prebattle_purchase(world, 1, before_ids, 400.0)
        obs.snapshot_initial_state(world)

        hosts = [SimpleNamespace(decision={"action": "advance", "axis_id": "left"}), SimpleNamespace(decision=None)]
        comp.order = SimpleNamespace(kind="move", target_id=None, target_x=500.0, target_y=0.0)
        obs.sample(world, hosts, 0.0)

        # Advance 5s: company moves along bypass with target-only order (None coords), enemy feint disappears, etc.
        world.now = 15.0
        comp.x, comp.y = 500.0, 0.0
        comp.order = SimpleNamespace(kind="garrison", target_id=1, target_x=None, target_y=None)
        comp.occupied_trench_id = 1
        comp.suppressed_until = 18.0
        p0.currency = 420.0
        visible_targets.clear()
        obs.sample(world, hosts, 5.0)

        self.assertEqual(trace, ["keep"])  # Strictly passive: world.trace untouched!
        fx = exam_hooks.ExamFixture(markers=(bypass,), deadlines={"victory_clock_s": 60.0, "staging_deadline_s": 30.0})
        data = obs.to_dict(world, start_t=10.0, duration_s=60.0, fixture=fx)

        self.assertEqual(len(data["spend_ledger"]), 2)
        self.assertEqual(len(data["placements"]), 1)
        self.assertEqual(len(data["orders"]), 2)
        self.assertIsNone(data["orders"][1]["target_x"])
        self.assertEqual(len(data["occupancy_events"]), 1)
        self.assertEqual(data["occupancy_events"][0]["event"], "enter")
        self.assertEqual(
            [(e["target_id"], e["state"], e["occupied_count"]) for e in data["sight_events"]],
            [(1, "seen", 1), (3, "seen", None), (1, "lost", 2), (3, "lost", None)],
        )
        self.assertEqual([(e["unit_id"], e["state"]) for e in data["suppression_events"]], [(2, "suppressed")])
        self.assertEqual(len(data["smoke_events"]), 1)
        self.assertEqual(len(data["decisions"]), 1)
        comp_path = next(p for p in data["paths"] if p["unit_id"] == COMP_UNIT_ID)
        self.assertIn("covered_bypass", comp_path["marker_entries"])
        self.assertGreater(comp_path["distance_u"], 600.0)
        self.assertEqual(data["clock"]["remaining_s"], 55.0)
