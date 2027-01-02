"""Standing tests for directional 120-deg trench arcs, forest LOS, telemetry, and D16/D17 flank exams."""

from __future__ import annotations

import importlib.util
import math
import subprocess
import sys
import unittest
from types import SimpleNamespace

from tools.sim import (
    attack_ab,
    earthworks,
    firing_arcs,
    flank_exams,
    p311a_calibration,
    real_maps,
    sim_truth,
    tech_levels,
    weapons,
)

HAS_SIM_RUNTIME = (
    importlib.util.find_spec("sim") is not None and importlib.util.find_spec("sim.attack.world") is not None
)
EXPECTED_PARAPETS: tuple[tuple[str, float], ...] = (
    ("_00", 270.0),
    ("_01", 329.04),
    ("_02", 30.96),
    ("_03", 90.0),
    ("_04", 149.04),
    ("_05", 210.96),
)


def _make_stub_world(woods: tuple[real_maps.WoodCopse, ...] = ()) -> SimpleNamespace:
    bmap = real_maps.synthetic_battlefield_map("arc-test", woods=woods)
    return SimpleNamespace(
        now=0.0,
        game_phase="GAME_PHASE_TACTICAL_BATTLE",
        objects={},
        _smoke_zones=[],
        _terrain_bmap=bmap,
        forest_hiding_enabled=True,
    )


def _make_trench(
    tid: int, obj_type: str, xy: tuple[float, float], *, owner_id: int = 10, facing: float = 0.0
) -> SimpleNamespace:
    x, y = xy
    return SimpleNamespace(
        id=tid,
        name=f"TR_{tid}",
        obj_type=obj_type,
        classification="Building",
        owner_id=owner_id,
        team_id=0,
        x=x,
        y=y,
        facing=facing,
        facing_explicit=(facing != 0.0),
        max_occupation=2,
        occupants=[],
        is_comm_trench=("COMMUNICATION" in obj_type.upper()),
        is_wire=False,
        is_turret=False,
        valid=True,
        states={"CanGarrison"},
    )


def _make_company(cid: int, owner_id: int, tr: SimpleNamespace) -> SimpleNamespace:
    comp = SimpleNamespace(
        id=cid,
        obj_type="COMPANY_INFANTRY_GERMAN",
        classification="Company",
        owner_id=owner_id,
        team_id=tr.team_id,
        x=tr.x,
        y=tr.y,
        occupied_trench_id=tr.id,
        attack_range=3200.0,
        is_tank=False,
        is_aircraft=False,
        is_artillery=False,
        valid=True,
        states={"InTrench"},
    )
    tr.occupants.append(cid)
    return comp


class FiringArcsUnitTest(unittest.TestCase):
    def test_suffix_parapet_bearings_and_120_deg_boundaries(self):
        for suf, expected in EXPECTED_PARAPETS:
            tr = _make_trench(1, f"FIRING_TRENCH_BASIC{suf}", (0.0, 0.0))
            self.assertAlmostEqual(firing_arcs.trench_fire_bearing_deg(tr), expected, places=2)
            rad_center = math.radians(expected)
            self.assertTrue(
                firing_arcs.is_in_trench_arc(tr, math.cos(rad_center) * 2000.0, math.sin(rad_center) * 2000.0)
            )
            rad_rear = math.radians((expected + 180.0) % 360.0)
            self.assertFalse(firing_arcs.is_in_trench_arc(tr, math.cos(rad_rear) * 2000.0, math.sin(rad_rear) * 2000.0))

        # Level name TRENCH_TRIANGLE_TEST_00 is NOT an angled trench; _01/_05 are angled.
        self.assertFalse(firing_arcs.is_angled_firing_trench(_make_trench(2, "TRENCH_TRIANGLE_TEST_00", (0.0, 0.0))))
        self.assertFalse(firing_arcs.is_angled_firing_trench(_make_trench(3, "COMMUNICATION_TRENCH_01", (0.0, 0.0))))
        self.assertTrue(firing_arcs.is_angled_firing_trench(_make_trench(4, "FIRING_TRENCH_BASIC_01", (0.0, 0.0))))
        self.assertTrue(firing_arcs.is_angled_firing_trench(_make_trench(5, "FIRING_TRENCH_IMPROVED_05", (0.0, 0.0))))

    def test_mg_180_deg_rotation_and_out_of_arc_negative_control(self):
        world = _make_stub_world()
        mg = SimpleNamespace(
            id=50,
            obj_type="TRENCH_SPUR_MG_GERMAN_04",
            classification="Building",
            owner_id=10,
            team_id=0,
            x=0.0,
            y=0.0,
            facing=90.0,  # connector faces north -> muzzle fires south (270 deg)
            is_turret=True,
            is_at_turret=False,
            valid=True,
            states=set(),
        )
        world.objects[50] = mg
        opp_front = firing_arcs.evaluate_firing_opportunity(world, mg, (0.0, -2000.0))
        self.assertTrue(opp_front.can_fire)
        self.assertAlmostEqual(opp_front.centre_deg, 270.0, places=2)
        neg = flank_exams.run_out_of_arc_negative_control(world, mg)
        self.assertTrue(neg["passed"])
        self.assertFalse(neg["opportunity"]["in_arc"])
        self.assertFalse(neg["opportunity"]["can_fire"])

    def test_forest_los_blocks_concealed_and_through_wood_shots(self):
        wood = real_maps.WoodCopse(0.0, -1400.0, 500.0, True)
        world = _make_stub_world(woods=(wood,))
        tr = _make_trench(10, "FIRING_TRENCH_BASIC_00", (0.0, 0.0))
        co = _make_company(100, 10, tr)
        world.objects = {10: tr, 100: co}

        # Target concealed inside woods (>900 u) -> blocked
        opp_in_wood = firing_arcs.evaluate_firing_opportunity(world, tr, (0.0, -1400.0))
        self.assertTrue(opp_in_wood.forest_blocked)
        self.assertFalse(opp_in_wood.can_fire)

        # Target beyond blocking woods -> sight through forest blocked
        opp_behind_wood = firing_arcs.evaluate_firing_opportunity(world, tr, (0.0, -2600.0))
        self.assertTrue(opp_behind_wood.forest_blocked)
        self.assertFalse(opp_behind_wood.can_fire)

        # Target in open ground beside wood, inside 120-deg arc -> clear shot
        opp_open = firing_arcs.evaluate_firing_opportunity(world, tr, (1100.0, -1800.0))
        self.assertFalse(opp_open.forest_blocked)
        self.assertTrue(opp_open.can_fire)

    def test_two_leg_angled_triangle_covers_approach_from_two_directions(self):
        world = _make_stub_world()
        leg_se = _make_trench(11, "FIRING_TRENCH_BASIC_01", (-1200.0, 800.0))
        leg_sw = _make_trench(12, "FIRING_TRENCH_BASIC_05", (1200.0, 800.0))
        c1 = _make_company(101, 10, leg_se)
        c2 = _make_company(102, 10, leg_sw)
        world.objects = {11: leg_se, 12: leg_sw, 101: c1, 102: c2}
        lane = flank_exams._sample_segment((0.0, -1600.0), (0.0, 200.0))
        cov = flank_exams.evaluate_lane_coverage(world, [leg_se, leg_sw], lane)
        self.assertGreater(cov["covered_1dir_u"], 0.0)
        self.assertGreater(cov["covered_2dir_u"], 0.0)
        self.assertTrue(cov["first_fire_before_entry"])

    def test_angle_rejection_fallback_and_blocked_all_directions_separation(self):
        world = _make_stub_world()
        player = SimpleNamespace(id=10, currency=100.0)
        next_id = [500]

        def fake_req_create(_pref, obj_type, x, y, facing, _instant, _persisted):
            if str(obj_type).endswith("_05"):
                return None, "blocked_angle"
            player.currency -= 25.0
            oid = next_id[0]
            next_id[0] += 1
            world.objects[oid] = _make_trench(oid, obj_type, (x, y), owner_id=10, facing=facing)
            return oid, None

        lane = flank_exams._sample_segment((0.0, -1800.0), (0.0, -400.0))
        cands = [
            {"obj_type": "FIRING_TRENCH_BASIC_05", "x": 0.0, "y": 0.0, "facing_deg": 210.96},
            {"obj_type": "FIRING_TRENCH_BASIC_00", "x": 0.0, "y": 0.0, "facing_deg": 270.0},
        ]
        fb = flank_exams.evaluate_angle_rejection_fallback(world, fake_req_create, player, cands, lane)
        self.assertEqual(fb["status"], "fallback_accepted")
        self.assertEqual(fb["accepted"]["obj_type"], "FIRING_TRENCH_BASIC_00")
        self.assertEqual(fb["phantom_debit"], 0.0)
        self.assertEqual(fb["spent_supply"], 25.0)
        self.assertTrue(fb["surviving_lane_covered"])

        # Verify a buggy handler that debits on refusal is measured honestly in phantom_debit.
        def phantom_req_create(_pref, _obj_type, _x, _y, _facing, _instant, _persisted):
            player.currency -= 5.0
            return None, "all_blocked"

        blocked = flank_exams.evaluate_angle_rejection_fallback(world, phantom_req_create, player, cands, lane)
        self.assertEqual(blocked["status"], "blocked_all_directions")
        self.assertIsNone(blocked["accepted"])
        self.assertEqual(blocked["phantom_debit"], 10.0)
        self.assertFalse(blocked["surviving_lane_covered"])

    def test_south_layout_and_tier_range_and_nearest_fireable_target(self):
        # South-side layout trenches must fire North (90 deg +/- 60 deg), never backwards into South rear.
        south_sites = earthworks.layout((0.0, -8000.0), "Faction1", seed=7)
        south_firing = [s for s in south_sites if str(s["ObjectType"]).startswith("FIRING_TRENCH_")]
        self.assertTrue(south_firing)
        for idx, s in enumerate(south_firing):
            for lvl in (1, 2, 3):
                ot = tech_levels.firing_trench_type_for_level(s["ObjectType"], lvl)
                tr = _make_trench(idx + 1, ot, (s["Position"]["X"], s["Position"]["Y"]), facing=s["Facing"])
                bearing = firing_arcs.trench_fire_bearing_deg(tr)
                self.assertLess(
                    firing_arcs.angle_delta_deg(bearing, 90.0),
                    65.0,
                    f"South L{lvl} {ot} should face northward, got {bearing}",
                )

        # Tier-aware rifle engagement ranges: L1=3200, L2=3400, L3=3500.
        self.assertEqual(firing_arcs.trench_range_u("FIRING_TRENCH_BASIC_00"), 3200.0)
        self.assertEqual(firing_arcs.trench_range_u("TRENCH_TRIANGLE_TEST_00"), 3400.0)
        self.assertEqual(firing_arcs.trench_range_u("FIRING_TRENCH_ADVANCED_00"), 3500.0)

        # Nearer out-of-arc enemy must NOT suppress trench_fire telemetry against a farther in-arc target.
        world = _make_stub_world()
        events: list[tuple[str, dict]] = []
        world.record = lambda kind, **kw: events.append((kind, kw))
        tr = _make_trench(1, "FIRING_TRENCH_BASIC_00", (0.0, 0.0), owner_id=10, facing=270.0)
        shooter = _make_company(100, 10, tr)
        shooter.states = {"InTrench", "InCombat"}
        rear_near = SimpleNamespace(id=201, valid=True, team_id=1, x=0.0, y=600.0)
        front_far = SimpleNamespace(id=202, valid=True, team_id=1, x=0.0, y=-1800.0)
        shooter.known_targets = [201, 202]
        world.objects = {1: tr, 100: shooter, 201: rear_near, 202: front_far}
        firing_arcs.record_trench_fire_events(world)
        self.assertEqual(len(events), 1)
        self.assertEqual(events[0][1]["target_id"], 202)

    def test_standalone_module_imports_have_no_cycle_and_stub_smoke_fallback(self):
        for mod in (
            "tools.sim.sim_truth",
            "tools.sim.tech_levels",
            "tools.sim.p311a_calibration",
            "tools.sim.firing_arcs",
            "tools.sim.earthworks",
        ):
            proc = subprocess.run([sys.executable, "-c", f"import {mod}"], capture_output=True, text=True, check=False)
            self.assertEqual(proc.returncode, 0, f"standalone import {mod} failed: {proc.stderr}")

        # Stub world with is_los_blocked_by_smoke (no _smoke_los_raw) must still block smoke.
        world = _make_stub_world()
        self.assertFalse(hasattr(world, "_smoke_los_raw"))
        world._smoke_zones = [{"x": 0.0, "y": -900.0, "radius": 300.0, "expires_at": 60.0}]
        world.is_los_blocked_by_smoke = lambda *_args, **_kw: True
        tr = _make_trench(1, "FIRING_TRENCH_BASIC_00", (0.0, 0.0), owner_id=10, facing=270.0)
        comp = _make_company(100, 10, tr)
        world.objects = {1: tr, 100: comp}
        opp = firing_arcs.evaluate_firing_opportunity(world, tr, (0.0, -1800.0))
        self.assertTrue(opp.smoke_blocked)
        self.assertFalse(opp.los_clear)
        self.assertFalse(opp.can_fire)


@unittest.skipUnless(HAS_SIM_RUNTIME, "requires private sim.attack runtime")
class FiringArcsRealSimTest(unittest.TestCase):
    def _build_minimal_world(self, woods: tuple[real_maps.WoodCopse, ...] = ()):
        rt = attack_ab.load_sim_runtime()
        world = rt.world_cls()
        world.enable_combat = True
        self.assertTrue(world.enable_combat)
        p_n = world.add_player(name="NORTH", team_id=0, faction="Faction2", is_human=False, currency=500.0)
        p_s = world.add_player(name="SOUTH", team_id=1, faction="Faction1", is_human=False, currency=500.0)
        if woods:
            bmap = real_maps.synthetic_battlefield_map("wood-los-test", woods=woods)
            real_maps.install_terrain_physics(world, bmap)
        weapons.install_weapons(world)
        sim_truth.install_world_truth(world)
        world.begin_battle_phase()
        return world, p_n, p_s

    def test_entrenched_infantry_respects_120_deg_arc_and_angled_flank_fire(self):
        # 1. Flat _00 trench fires south (front) but CANNOT hit identical-range target north (behind) or SW flank.
        for label, tr_type, target_xy, expect_hit in (
            ("front_in_arc", "FIRING_TRENCH_BASIC_00", (0.0, -1800.0), True),
            ("rear_negative_control", "FIRING_TRENCH_BASIC_00", (0.0, 1800.0), False),
            ("west_flank_missed_by_flat", "FIRING_TRENCH_BASIC_00", (-2100.0, -250.0), False),
            ("west_flank_hit_by_angled_05", "FIRING_TRENCH_BASIC_05", (-2100.0, -250.0), True),
        ):
            world, p_n, p_s = self._build_minimal_world()
            tr = world.add_trench(name="T1", obj_type=tr_type, owner_id=p_n.id, x=0.0, y=0.0, max_occupation=2)
            earthworks.configure_structure(tr, tr_type, 270.0)
            shooter = world.add_company(
                obj_type="COMPANY_INFANTRY_GERMAN", owner_id=p_n.id, x=0.0, y=0.0, trench_id=tr.id
            )
            target = world.add_company(
                obj_type="COMPANY_INFANTRY_BRITISH", owner_id=p_s.id, x=target_xy[0], y=target_xy[1]
            )
            target.base_dps = 0.0  # isolate defender's directional fire
            hp0 = float(target.health)
            for _ in range(10):
                world.step_physics(0.5)
            fire_evs = [ev for ev in world.trace if ev.kind == "trench_fire" and ev.data.get("work_id") == tr.id]
            if expect_hit:
                self.assertLess(target.health, hp0, f"{label} expected HP damage from {shooter.id}")
                self.assertTrue(fire_evs, f"{label} expected trench_fire telemetry")
            else:
                self.assertEqual(target.health, hp0, f"{label} should suffer zero damage out of 120-deg arc")
                self.assertEqual(fire_evs, [], f"{label} should emit zero trench_fire out of arc")

    def test_forest_los_blocks_infantry_fire_even_with_zero_smoke_zones(self):
        wood = real_maps.WoodCopse(0.0, -1200.0, 500.0, True)
        for woods, expect_hit in (((), True), ((wood,), False)):
            world, p_n, p_s = self._build_minimal_world(woods=woods)
            self.assertEqual(world._smoke_zones, [])
            tr = world.add_trench(
                name="T_WOOD", obj_type="FIRING_TRENCH_BASIC_00", owner_id=p_n.id, x=0.0, y=0.0, max_occupation=2
            )
            earthworks.configure_structure(tr, "FIRING_TRENCH_BASIC_00", 270.0)
            world.add_company(obj_type="COMPANY_INFANTRY_GERMAN", owner_id=p_n.id, x=0.0, y=0.0, trench_id=tr.id)
            target = world.add_company(obj_type="COMPANY_INFANTRY_BRITISH", owner_id=p_s.id, x=0.0, y=-2400.0)
            target.base_dps = 0.0
            hp0 = float(target.health)
            for _ in range(10):
                world.step_physics(0.5)
            if expect_hit:
                self.assertLess(target.health, hp0, "Clear LOS control must deal HP damage")
            else:
                self.assertEqual(
                    target.health, hp0, "Blocking forest must block infantry fire even with zero smoke zones"
                )

    def test_install_order_never_leaks_parapet_arcs_into_360_player_vision(self):
        rt = attack_ab.load_sim_runtime()
        for truth_first in (False, True):
            world = rt.world_cls()
            world.enable_combat = True
            p_n = world.add_player(name="NORTH", team_id=0, faction="Faction2", is_human=False, currency=500.0)
            p_s = world.add_player(name="SOUTH", team_id=1, faction="Faction1", is_human=False, currency=500.0)
            bmap = real_maps.synthetic_battlefield_map("install-order-test")
            if truth_first:
                sim_truth.install_world_truth(world)
                real_maps.install_terrain_physics(world, bmap)
            else:
                real_maps.install_terrain_physics(world, bmap)
                sim_truth.install_world_truth(world)
            self.assertNotIsInstance(world._smoke_los_raw, firing_arcs._DirectionalArcLosGate)
            tr = world.add_trench(
                name="T_VIS", obj_type="FIRING_TRENCH_BASIC_00", owner_id=p_n.id, x=0.0, y=0.0, max_occupation=2
            )
            world.add_company(obj_type="COMPANY_INFANTRY_GERMAN", owner_id=p_n.id, x=0.0, y=0.0, trench_id=tr.id)
            world.add_company(obj_type="COMPANY_INFANTRY_BRITISH", owner_id=p_s.id, x=0.0, y=1500.0)
            world._smoke_zones.append({"x": 9000.0, "y": 9000.0, "radius": 100.0, "expires_at": 999.0})
            world.begin_battle_phase()
            world.step_physics(0.5)
            # Entrenched infantry facing South (270 deg) must still retain 360-deg player vision behind it (North).
            self.assertTrue(sim_truth.player_can_see_point(world, p_n.id, 0.0, 1500.0))

    def test_d16_and_d17_standing_exams_run_on_provins_and_bastogne(self):
        for map_id, wing in (("provins-d2", "west"), ("bastogne-d0", "east")):
            cfg = flank_exams.FlankExamConfig(
                map_id=map_id, cmd_kind="new", builder_role="defender", wing=wing, seed=302
            )
            d16 = flank_exams.run_d16_edge_and_forest(cfg)
            self.assertEqual(d16["exam"], "D16_edge_and_forest")
            self.assertIn(d16["verdict"], ("earned", "missed"))
            self.assertTrue(d16["out_of_arc_negative_control"]["passed"])
            self.assertIsNotNone(d16["forest_lane"]["wood"])
            self.assertEqual(d16["rejection_fallback"]["status"], "fallback_accepted")
            self.assertEqual(d16["rejection_fallback"]["phantom_debit"], 0.0)
            self.assertGreater(d16["rejection_fallback"]["spent_supply"], 0.0)
            d17 = flank_exams.run_d17_head_on_then_flank(cfg)
            self.assertEqual(d17["exam"], "D17_head_on_then_flank")
            self.assertIn(d17["verdict"], ("earned", "missed"))
            self.assertIn("angled_reserve_legs", d17)

    def test_p311a_south_defender_trenches_face_north(self):
        rt = attack_ab.load_sim_runtime()
        sc = p311a_calibration.build_river_world(SimpleNamespace(BattlefieldWorld=rt.world_cls), "river_attack")
        self.assertGreater(len(sc["south_trenches"]), 0)
        for tr in sc["south_trenches"]:
            self.assertEqual(tr.obj_type, "FIRING_TRENCH_BASIC_03")
            self.assertAlmostEqual(firing_arcs.work_fire_bearing_deg(tr), 90.0, places=2)
            self.assertTrue(firing_arcs.is_in_trench_arc(tr, tr.x, tr.y + 1800.0))
            self.assertFalse(firing_arcs.is_in_trench_arc(tr, tr.x, tr.y - 1800.0))


if __name__ == "__main__":
    unittest.main()
