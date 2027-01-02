"""Standing tests for directional 120-deg trench arcs, forest LOS, telemetry, and D16/D17 flank exams."""

from __future__ import annotations

import importlib.util
import math
import unittest
from types import SimpleNamespace

from tools.sim import attack_ab, earthworks, firing_arcs, flank_exams, real_maps, sim_truth, weapons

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
    bmap = real_maps.BattlefieldMap(
        map_id="arc-test",
        label="ArcTest",
        stock_map_family="",
        bounds_xy=((-10000.0, -10000.0), (10000.0, 10000.0)),
        north_hq=(0.0, 8000.0),
        south_hq=(0.0, -8000.0),
        north_flags=(),
        south_flags=(),
        front_lines=(),
        roads=(),
        streams=(),
        fords=(),
        woods=woods,
        elevation_points=(),
    )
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
        cands = [
            {"suffix": "_05", "facing_deg": 210.96, "cost": 25.0, "covers_lane": True},
            {"suffix": "_04", "facing_deg": 149.04, "cost": 25.0, "covers_lane": True},
        ]
        fb = flank_exams.evaluate_angle_rejection_fallback(cands, {"_05"}, budget_supply=100.0)
        self.assertEqual(fb["status"], "fallback_accepted")
        self.assertEqual(fb["accepted"]["suffix"], "_04")
        self.assertEqual(fb["phantom_debit"], 0.0)
        self.assertEqual(fb["spent_supply"], 25.0)
        self.assertTrue(fb["surviving_lane_covered"])

        blocked = flank_exams.evaluate_angle_rejection_fallback(cands, set(), budget_supply=100.0, blocked_all=True)
        self.assertEqual(blocked["status"], "blocked_all_directions")
        self.assertIsNone(blocked["accepted"])
        self.assertEqual(blocked["phantom_debit"], 0.0)
        self.assertFalse(blocked["surviving_lane_covered"])


@unittest.skipUnless(HAS_SIM_RUNTIME, "requires private sim.attack runtime")
class FiringArcsRealSimTest(unittest.TestCase):
    def _build_minimal_world(self, woods: tuple[real_maps.WoodCopse, ...] = ()):
        rt = attack_ab.load_sim_runtime()
        world = rt.world_cls()
        world.enable_combat = True
        p_n = world.add_player(name="NORTH", team_id=0, faction="Faction2", is_human=False, currency=500.0)
        p_s = world.add_player(name="SOUTH", team_id=1, faction="Faction1", is_human=False, currency=500.0)
        if woods:
            bmap = real_maps.BattlefieldMap(
                map_id="wood-los-test",
                label="WoodLosTest",
                stock_map_family="",
                bounds_xy=((-10000.0, -10000.0), (10000.0, 10000.0)),
                north_hq=(0.0, 8000.0),
                south_hq=(0.0, -8000.0),
                north_flags=(),
                south_flags=(),
                front_lines=(),
                roads=(),
                streams=(),
                fords=(),
                woods=woods,
                elevation_points=(),
            )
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
            d17 = flank_exams.run_d17_head_on_then_flank(cfg)
            self.assertEqual(d17["exam"], "D17_head_on_then_flank")
            self.assertIn(d17["verdict"], ("earned", "missed"))
            self.assertIn("angled_reserve_legs", d17)


if __name__ == "__main__":
    unittest.main()
