"""Unit tests for MG arcs/suppression, mortars, snipers, and trench guns (no private runtime needed)."""

from __future__ import annotations

import unittest
from types import SimpleNamespace

from tools.sim import weapons


def _make_obj(oid, *, owner_id=1, team_id=0, obj_type="COMPANY_INFANTRY_BRITISH", classification="Company", **kw):
    defaults = dict(
        id=oid,
        name=f"obj_{oid}",
        obj_type=obj_type,
        classification=classification,
        owner_id=owner_id,
        team_id=team_id,
        faction="Faction1" if team_id == 0 else "Faction2",
        x=0.0,
        y=0.0,
        health=100.0,
        max_health=100.0,
        morale=100.0,
        max_morale=100.0,
        morale_per_hp=0.5,
        facing=0.0,
        facing_explicit=True,
        occupied_trench_id=None,
        suppressed_until=0.0,
        next_mortar_volley_at=0.0,
        next_sniper_inf_at=-1.0,
        next_sniper_tank_at=-1.0,
        damage_group="Armor_Infantry",
        is_tank=False,
        is_artillery=False,
        is_aircraft=False,
        is_stormtrooper=False,
        is_pioneer=False,
        is_comm_trench=False,
        is_wire=False,
        is_turret=False,
        is_at_turret=False,
        is_mortar_spur=False,
        is_aa_spur=False,
        last_combat_time=0.0,
        valid=True,
        states=set(),
    )
    defaults.update(kw)
    return SimpleNamespace(**defaults)


def _make_world(objects, *, now=10.0, always_visible=True):
    trace = []

    def record(kind, **data):
        trace.append((kind, data))

    def kill(oid, **_kw):
        objects[oid].valid = False

    return SimpleNamespace(
        now=now,
        objects=objects,
        always_visible=always_visible,
        enforce_trench_target_filters=False,
        _smoke_zones=[],
        trace=trace,
        record=record,
        kill_object=kill,
        on_health_changed=None,
        can_see_position=lambda _pid, _x, _y: True,
        is_los_blocked_by_smoke=lambda *_a: False,
        _rps=lambda dt, dg: 1.0 if (dt == "Damage_Cannon" and dg == "Armor_Tank") or dt != "Damage_Cannon" else 0.02,
        _combat_damage_mult=lambda _a, _b: 1.0,
        _trench_cover_mult=lambda *_a, **_kw: 1.0,
    )


class WeaponsTest(unittest.TestCase):
    def test_mg_spur_180_flip_arc_and_no_invented_suppression(self):
        # Template North MG spur facing 60 deg (into trench) fires along 240 deg (SW, ±60 deg -> 180..300 deg)
        mg = _make_obj(
            10,
            owner_id=2,
            team_id=1,
            obj_type="TRENCH_SPUR_MG_GERMAN_04",
            classification="Building",
            x=0.0,
            y=0.0,
            facing=60.0,
            is_turret=True,
        )
        self.assertAlmostEqual(weapons.weapon_fire_bearing_deg(mg), 240.0)
        self.assertTrue(weapons.in_firing_arc(mg, -1000.0, -1732.0))  # 240 deg: centre of arc
        self.assertFalse(weapons.in_firing_arc(mg, 1000.0, 1732.0))  # 60 deg: behind spur

        behind = _make_obj(1, owner_id=1, team_id=0, x=500.0, y=900.0)
        front = _make_obj(2, owner_id=1, team_id=0, x=-800.0, y=-1400.0)
        world = _make_world({1: behind, 2: front, 10: mg})
        weapons.step_turrets(world, 1.0, [behind, front], [mg])
        self.assertEqual(behind.health, 100.0)
        self.assertLess(front.health, 100.0)
        self.assertEqual(front.last_combat_time, world.now)
        self.assertNotIn("UnderSuppression", front.states)
        self.assertEqual(front.suppressed_until, 0.0)
        self.assertTrue(any(k == "mg_fire" for k, _ in world.trace))

    def test_spur_not_silenced_by_default_and_opt_in_overrun(self):
        mg = _make_obj(
            10,
            owner_id=2,
            team_id=1,
            obj_type="TRENCH_SPUR_MG_GERMAN_04",
            classification="Building",
            x=0.0,
            y=0.0,
            facing=90.0,
            is_turret=True,
        )
        raider = _make_obj(1, owner_id=1, team_id=0, x=0.0, y=-150.0)
        world = _make_world({1: raider, 10: mg})
        weapons.step_turrets(world, 1.0, [raider], [mg])
        self.assertLess(raider.health, 100.0)
        self.assertNotIn("SpurOverrun", mg.states)
        raider.health = 100.0
        world.enable_spur_overrun = True
        weapons.step_turrets(world, 1.0, [raider], [mg])
        self.assertEqual(raider.health, 100.0)
        self.assertIn("SpurOverrun", mg.states)

    def test_mortar_suppresses_trenched_and_respects_min_max_range(self):
        trench = _make_obj(20, owner_id=1, team_id=0, obj_type="FIRING_TRENCH_BASIC_00", classification="Building")
        target = _make_obj(1, owner_id=1, team_id=0, x=0.0, y=-2000.0, occupied_trench_id=20)
        too_close = _make_obj(2, owner_id=1, team_id=0, x=0.0, y=-300.0)
        mortar = _make_obj(
            11,
            owner_id=2,
            team_id=1,
            obj_type="TRENCH_SPUR_MORTAR_STOKES",
            classification="Building",
            x=0.0,
            y=0.0,
            is_mortar_spur=True,
        )
        world = _make_world({1: target, 2: too_close, 11: mortar, 20: trench}, now=20.0)
        weapons.step_mortars(world, 1.0, [target, too_close], [mortar], [])
        self.assertEqual(too_close.health, 100.0)
        self.assertEqual(target.health, 100.0)  # trenched target spared HP, still suppressed!
        self.assertIn("UnderSuppression", target.states)
        self.assertAlmostEqual(target.suppressed_until, 26.0)
        self.assertTrue(any(k == "mortar_volley" for k, _ in world.trace))

    def test_sniper_fires_from_trench_with_los_and_respects_arming_delay(self):
        p1 = _make_obj(100, owner_id=100, team_id=0, classification="Player", states={weapons.SNIPER_TECH})
        p2 = _make_obj(101, owner_id=101, team_id=1, classification="Player", states=set())
        tr = _make_obj(20, owner_id=100, team_id=0, obj_type="FIRING_TRENCH_BASIC_00", classification="Building")
        elite = _make_obj(
            1,
            owner_id=100,
            team_id=0,
            obj_type="COMPANY_INFANTRY_BRITISH_ELITE",
            x=0.0,
            y=-5000.0,
            occupied_trench_id=20,
            states={"ManningTrench", "InTrench"},
        )
        enemy = _make_obj(2, owner_id=101, team_id=1, obj_type="COMPANY_INFANTRY_GERMAN", x=0.0, y=3000.0)
        world = _make_world({100: p1, 101: p2, 20: tr, 1: elite, 2: enemy}, now=10.0)
        # First tick arms the 2.5 s delay
        weapons.step_snipers(world, [elite, enemy])
        self.assertEqual(enemy.health, 100.0)
        # Blocked LOS prevents shot even after arming
        world.now = 13.0
        weapons.step_snipers(world, [elite, enemy], los_fn=lambda _a, _b: False)
        self.assertEqual(enemy.health, 100.0)
        # Open LOS fires and caps damage at 1 soldier HP (4.0)
        weapons.step_snipers(world, [elite, enemy], los_fn=lambda _a, _b: True)
        self.assertAlmostEqual(enemy.health, 96.0)
        self.assertTrue(any(k == "sniper_shot" for k, _ in world.trace))

    def test_trench_gun_prioritizes_tank_within_range(self):
        gun = _make_obj(
            30,
            owner_id=2,
            team_id=1,
            obj_type="TURRET_FORT_CANNON_GERMAN",
            classification="Building",
            x=0.0,
            y=0.0,
            is_turret=True,
            is_at_turret=True,
        )
        inf = _make_obj(1, owner_id=1, team_id=0, x=0.0, y=-800.0)
        tank = _make_obj(
            2,
            owner_id=1,
            team_id=0,
            obj_type="COMPANY_TANK_BRITISH_MKIV_MALE",
            x=0.0,
            y=-1600.0,
            is_tank=True,
            damage_group="Armor_Tank",
        )
        world = _make_world({1: inf, 2: tank, 30: gun})
        weapons.step_turrets(world, 1.0, [inf, tank], [gun])
        self.assertEqual(inf.health, 100.0)
        self.assertLess(tank.health, 100.0)
        self.assertTrue(any(k == "trench_gun_fire" for k, _ in world.trace))

    def test_ensure_sniper_elites_promotes_without_adding_units(self):
        p1 = _make_obj(100, owner_id=100, team_id=0, classification="Player", states={weapons.SNIPER_TECH})
        c1 = _make_obj(1, owner_id=100, team_id=0, y=-2000.0, occupied_trench_id=50)
        c2 = _make_obj(2, owner_id=100, team_id=0, y=-4000.0)
        c3 = _make_obj(3, owner_id=100, team_id=0, y=-6000.0)
        world = _make_world({100: p1, 1: c1, 2: c2, 3: c3})
        promoted = weapons.ensure_sniper_elites(world, [p1], quota=2)
        self.assertEqual(promoted, [1, 2])
        self.assertEqual(len(world.objects), 4)
        self.assertTrue(weapons.is_sniper_elite(c1.obj_type))
        self.assertFalse(weapons.is_sniper_elite(c3.obj_type))

    def test_install_weapons_masks_base_preserves_suppression_and_never_refills_elites(self):
        p1 = _make_obj(100, owner_id=100, team_id=0, classification="Player", states={weapons.SNIPER_TECH})
        mg = _make_obj(
            10, owner_id=100, team_id=0, obj_type="TRENCH_SPUR_MG_VICKERS_01", classification="Building", is_turret=True
        )
        c1 = _make_obj(1, owner_id=100, team_id=0, y=-1000.0)
        c2 = _make_obj(2, owner_id=100, team_id=0, y=-2000.0)
        c3 = _make_obj(3, owner_id=100, team_id=0, y=-3000.0)
        world = _make_world({100: p1, 10: mg, 1: c1, 2: c2, 3: c3}, now=10.0)
        seen_masked = []
        suppress_at = 12.0

        def base_step(_dt):
            seen_masked.append(
                ("UnderSuppression" in mg.states, mg.suppressed_until > world.now, weapons.SNIPER_TECH in p1.states)
            )
            if world.now >= suppress_at:
                mg.suppressed_until = world.now + 5.0
                mg.states.add("UnderSuppression")

        world._step_combat_and_capture = base_step
        counts = {}
        weapons.install_weapons(world, promoted_counts=counts)
        world._step_combat_and_capture(0.25)
        self.assertEqual(seen_masked[0], (True, True, False))
        self.assertNotIn("UnderSuppression", mg.states)
        self.assertEqual(counts[100], 2)
        c1.valid = False
        world.now = 12.0
        world._step_combat_and_capture(0.25)
        self.assertFalse(weapons.is_sniper_elite(c3.obj_type))  # quota never refilled after loss
        self.assertAlmostEqual(mg.suppressed_until, 17.0)  # real suppression preserved
        self.assertIn("UnderSuppression", mg.states)
        # Once world.now passes suppressed_until, suppression must expire cleanly (never permanently stuck).
        suppress_at = 999.0
        mg.states.add("HitBySuppression")
        world.now = 18.0
        world._step_combat_and_capture(0.25)
        self.assertNotIn("UnderSuppression", mg.states)
        self.assertNotIn("HitBySuppression", mg.states)

    def test_ensure_trench_guns_adds_one_per_side_when_missing(self):
        p1 = _make_obj(100, owner_id=100, team_id=0, classification="Player")
        hq1 = _make_obj(1, owner_id=100, team_id=0, classification="Building", y=-8000.0, states={"HQ"})
        world = _make_world({100: p1, 1: hq1})
        world.add_turret = lambda **kw: world.objects.setdefault(
            99,
            _make_obj(
                99,
                owner_id=kw["owner_id"],
                team_id=0,
                obj_type=kw["obj_type"],
                classification="Building",
                is_turret=True,
                is_at_turret=True,
            ),
        )
        added = weapons.ensure_trench_guns(world, [p1], [hq1])
        self.assertEqual(added, [99])
        self.assertEqual(weapons.ensure_trench_guns(world, [p1], [hq1]), [])
