"""Unit tests for the unified `AI-MUST-HAVES` points 1-12 recording audit command."""

from __future__ import annotations

import io
import json
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

from tools.sim import must_haves

EXPECTED_POINTS = 12


def _make_sample_sim_recording() -> dict[str, object]:
    """Build a fixture matching exact `tools/sim/replay.py` schemas (owner_id, team_sides, facings)."""
    flags = [
        [14, -2000, 2600, 0, None, 100, 3, None],
        [22, -2000, -2600, 1, None, 100, 3, None],
    ]
    return {
        "scenario": "provins-d2",
        "tech_level": "middle",
        "player_sides": {"500": 0, "600": 1},
        "team_sides": {"10": 0, "20": 1},
        "prebattle_supply": [600.0, 600.0],
        "facings": {"15": 180.0, "16": 270.0},
        "map": {
            "id": "provins-d2",
            "bounds": [[-12000, -13000], [12000, 13000]],
            "woods": [[2000, 1000, 600, 1]],
        },
        "entrances": [
            [1, -11800, 3800, 0, "west"],
            [2, 11800, 3900, 0, "east"],
            [3, -11800, -3800, 1, "west"],
            [4, 11800, -3900, 1, "east"],
        ],
        "trenches": {
            10: [[-2960, 2200], [-1040, 2200]],
            11: [[-3480, 4000], [-2520, 5600]],
            12: [[2520, 5600], [3480, 4000]],
            20: [[-2960, -2200], [-1040, -2200]],
        },
        "objects": {
            "10": ["trench", "FIRING_TRENCH_IMPROVED_00", "ATK_FRONT"],
            "11": ["trench", "FIRING_TRENCH_IMPROVED_01", "ATK_RES_W"],
            "12": ["trench", "FIRING_TRENCH_IMPROVED_05", "ATK_RES_E"],
            "13": ["HQ", "TRENCH_HQ_TRIANGLE", "ATK_HQ"],
            "14": ["flag", "CAPTURABLE_STRATEGIC_LOCATION_MARKER", "ATK_FLAG"],
            "15": ["mg", "TRENCH_SPUR_MG_GERMAN_04", "ATK_MG"],
            "16": ["trench_gun", "TURRET_FORT_CANNON_GERMAN", "ATK_GUN"],
            "17": ["gun", "ARTILLERY_LIGHT_GERMAN", "ATK_ARTY"],
            "20": ["trench", "FIRING_TRENCH_BASIC_03", "DEF_FRONT"],
            "21": ["HQ", "TRENCH_HQ_TRIANGLE", "DEF_HQ"],
            "22": ["flag", "CAPTURABLE_STRATEGIC_LOCATION_MARKER", "DEF_FLAG"],
            "101": ["company", "COMPANY_INFANTRY_GERMAN", "A1"],
            "102": ["company", "COMPANY_INFANTRY_GERMAN", "A2"],
            "103": ["company", "COMPANY_INFANTRY_GERMAN", "A3"],
            "104": ["company", "COMPANY_INFANTRY_GERMAN", "A4_REINF"],
            "201": ["company", "COMPANY_INFANTRY_BRITISH", "D1"],
        },
        "frames": [
            {
                "t": 0.0,
                "supply": [500, 0],
                "units": [
                    *flags,
                    [10, -2000, 2200, 0, None, 100, 3, None],
                    [11, -3000, 4800, 0, None, 100, 3, None],
                    [12, 3000, 4800, 0, None, 100, 3, None],
                    [13, 0, 8500, 0, None, 100, 3, None],
                    [15, -1200, 2200, 0, None, 100, 3, None],
                    [16, -800, 2200, 0, None, 100, 3, None],
                    [17, -600, 6000, 0, None, 100, 3, None],
                    [20, -2000, -2200, 1, None, 100, 3, None],
                    [21, 0, -8500, 1, None, 100, 3, None],
                    [101, -2000, 2200, 0, 10, 100, 3, None],
                    [102, -3000, 4800, 0, 11, 100, 3, None],
                    [103, 3000, 4800, 0, 12, 100, 3, None],
                    [201, 0, -8500, 1, None, 100, 3, None],
                ],
            },
            {
                "t": 10.0,
                "supply": [450, 0],
                "units": [
                    *flags,
                    [101, -2000, -200, 0, None, 80, 3, ["attack", None, -2000, -2200]],
                    [102, -1800, -250, 0, None, 95, 3, ["attack", None, -2000, -2200]],
                    [103, -2200, -150, 0, None, 92, 3, ["attack", None, -2000, -2200]],
                    [104, -11800, 3800, 0, None, 100, 3, None],
                    [201, -2000, -2200, 1, 20, 75, 3, None],
                ],
            },
            {
                "t": 20.0,
                "supply": [450, 0],
                "units": [
                    *flags,
                    [101, -2000, -1900, 0, None, 60, 3, None],
                    [201, -2000, 3500, 1, None, 75, 3, None],
                ],
            },
        ],
        "events": [
            [
                10.0,
                "spawn_reinforcement",
                {
                    "company_id": 104,
                    "owner_id": 500,
                    "x": -11800,
                    "y": 3800,
                    "target_x": -11500,
                    "target_y": 3700,
                    "pre_gate_objective_x": -9000,
                    "pre_gate_objective_y": 2500,
                    "direct_placed": False,
                },
            ],
            [8.0, "area_strike_resolved", {"strike_kind": "SMOKE", "x": -2000, "y": -200, "owner_id": 500}],
            # Enemy defensive barrage near crossing MUST NOT be credited to side 0 (Attack).
            [8.5, "area_strike_resolved", {"strike_kind": "BARRAGE", "x": -2000, "y": -200, "owner_id": 600}],
            # Unattributed strike MUST NOT be defaulted to side 0.
            [9.5, "area_strike_resolved", {"strike_kind": "BARRAGE", "x": 0, "y": 0}],
            [9.0, "mg_fire", {"source_id": 15, "target_id": 201}],
            [9.2, "trench_gun_fire", {"source_id": 16, "target_id": 201}],
        ],
    }


class MustHavesAuditTest(unittest.TestCase):
    def test_sim_json_and_html_audit_covers_all_12_points_with_real_replay_schema(self):
        doc = _make_sample_sim_recording()
        with tempfile.TemporaryDirectory() as td:
            json_path = Path(td) / "sample.json"
            html_path = Path(td) / "sample.html"
            json_path.write_text(json.dumps(doc), encoding="utf-8")
            html_path.write_text(f"<script>\nconst data={json.dumps(doc)};\n</script>\n", encoding="utf-8")

            rec_j = must_haves.load_recording(json_path)
            rec_h = must_haves.load_recording(html_path)
            rows_atk = must_haves.evaluate_must_haves(rec_j, side=0)
            rows_def = must_haves.evaluate_must_haves(rec_h, side=1)
            self.assertEqual(len(rows_atk), EXPECTED_POINTS)
            self.assertEqual(len(rows_def), EXPECTED_POINTS)

            by_num_atk = {r.num: r for r in rows_atk}
            by_num_def = {r.num: r for r in rows_def}
            for row in rows_atk + rows_def:
                self.assertIn(row.status, ("Measured", "Unmeasured"))
            # P1 & P2
            self.assertEqual(by_num_atk[1].raw["in_trench"], 3)
            self.assertEqual(by_num_def[1].raw["in_trench"], 0)
            self.assertEqual(by_num_atk[2].raw["at_edge"], 1)
            self.assertEqual(by_num_atk[2].raw["nearest_to_need_status"], "Measured")
            self.assertEqual(by_num_atk[2].raw["nearest_ok"], 1)
            self.assertEqual(by_num_atk[2].raw["spawns"][0]["call_target_xy"], [-11500.0, 3700.0])
            self.assertEqual(by_num_atk[2].raw["spawns"][0]["pre_gate_objective_xy"], [-9000.0, 2500.0])
            self.assertEqual(by_num_def[2].status, "Unmeasured")
            # P3 & P4 (map edge & woods measured)
            self.assertEqual(by_num_atk[3].raw["angled_reserve"], 2)
            self.assertEqual(by_num_def[3].raw["angled_reserve"], 0)
            self.assertEqual(by_num_atk[4].raw["map_edge_status"], "Measured")
            self.assertEqual(by_num_atk[4].raw["forest_watch_status"], "Measured")
            # P5 (flags held/empty)
            self.assertEqual(by_num_atk[5].status, "Measured")
            self.assertGreater(by_num_atk[5].raw["worst_uncovered_s"], 0.0)
            # P7 (only friendly strike counted; enemy barrage excluded)
            self.assertEqual(by_num_atk[7].raw["grouped_crossings"], 3)
            self.assertEqual(by_num_atk[7].raw["total_support_strikes"], 1)
            self.assertEqual(by_num_atk[7].raw["timed_support_crossings"], 3)
            # P9 (enemy probed own half) & P10 (open vs trenched under fire)
            self.assertEqual(by_num_atk[9].status, "Measured")
            self.assertGreaterEqual(by_num_atk[9].raw["unopposed_frames"], 1)
            self.assertEqual(by_num_atk[10].status, "Measured")
            self.assertAlmostEqual(by_num_atk[10].raw["open_share"], 1.0)
            self.assertEqual(by_num_def[10].status, "Measured")
            self.assertAlmostEqual(by_num_def[10].raw["open_share"], 0.0)
            # P11 (artillery and trench_gun tracked separately; unattributed strike NOT given to side 0)
            self.assertEqual(by_num_atk[11].raw["present"]["artillery"], 1)
            self.assertEqual(by_num_atk[11].raw["present"]["trench_gun"], 1)
            self.assertEqual(by_num_atk[11].raw["fired"]["mg"], 1)
            self.assertEqual(by_num_atk[11].raw["fired"]["artillery"], 1)
            self.assertEqual(by_num_atk[11].raw["fired"]["trench_gun"], 1)
            # P12 (prebattle_supply=600 still measures Defence even though t0 supply spent down to 0)
            self.assertEqual(by_num_atk[12].raw["l2_plus"], 3)
            self.assertEqual(by_num_def[12].status, "Measured")
            self.assertEqual(by_num_def[12].raw["l2_plus"], 0)
            self.assertEqual(by_num_def[12].raw["prebattle_supply"], 600.0)

    def test_cli_json_output_from_sim_html(self):
        doc = _make_sample_sim_recording()
        with tempfile.TemporaryDirectory() as td:
            html_path = Path(td) / "sample.html"
            html_path.write_text(f"<script>\nconst data={json.dumps(doc)};\n</script>\n", encoding="utf-8")
            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = must_haves.main([str(html_path), "--json"])
            self.assertEqual(rc, 0)
            parsed = json.loads(buf.getvalue())
            self.assertEqual(parsed["source_kind"], "sim_html")
            self.assertIn("order_counts", parsed)
            self.assertEqual(len(parsed["sides"]["Attack"]), EXPECTED_POINTS)

    def test_p4_verifies_outer_flanks_with_fire_not_suffix_and_skips_missing_facing(self):
        doc = _make_sample_sim_recording()
        # West end angled INWARD (_01 -> 329 deg SE, away from west flank 180 deg): MUST fail west check!
        # East end angled OUTWARD (_01 -> 329 deg SE, covers east flank 0 deg within 60 deg): MUST pass east check!
        # Add an MG with missing facing: MUST be skipped rather than fabricated as 0.0 deg!
        doc["objects"] = {
            "10": ["trench", "FIRING_TRENCH_IMPROVED_01", "WEST_INWARD"],
            "11": ["trench", "FIRING_TRENCH_IMPROVED_01", "EAST_OUTWARD"],
            "13": ["HQ", "TRENCH_HQ_TRIANGLE", "ATK_HQ"],
            "15": ["mg", "TRENCH_SPUR_MG_GERMAN_04", "NO_FACING_MG"],
        }
        doc["facings"] = {}
        doc["frames"] = [
            {
                "t": 0.0,
                "supply": [500, 500],
                "units": [
                    [10, -4000, 2200, 0, None, 100, 3, None],
                    [11, 4000, 2200, 0, None, 100, 3, None],
                    [13, 0, 8500, 0, None, 100, 3, None],
                    [15, -4500, 2200, 0, None, 100, 3, None],
                ],
            }
        ]
        with tempfile.TemporaryDirectory() as td:
            p = Path(td) / "p4_fire.json"
            p.write_text(json.dumps(doc), encoding="utf-8")
            rec = must_haves.load_recording(p)
            p4 = {r.num: r for r in must_haves.evaluate_must_haves(rec, side=0)}[4]
            self.assertFalse(p4.raw["west_covered"])
            self.assertTrue(p4.raw["east_covered"])
            self.assertEqual(p4.raw["covered_ends"], 1)
            self.assertEqual(p4.raw["skipped_missing_facing"], 1)

    def test_p6_enforces_recapture_after_loss_and_p8_distinguishes_kia_vs_retreat(self):
        doc = _make_sample_sim_recording()
        doc["objects"] = {
            "13": ["HQ", "TRENCH_HQ_TRIANGLE", "ATK_HQ"],
            "14": ["flag", "CAPTURABLE_STRATEGIC_LOCATION_MARKER", "F1"],
            "21": ["HQ", "TRENCH_HQ_TRIANGLE", "DEF_HQ"],
            **{str(100 + i): ["company", "COMPANY_INFANTRY_GERMAN", f"A{i}"] for i in range(1, 7)},
        }
        # Side 0 captures F1 at t=5, then loses F1 uncontested at t=20 (never retaken after t=20).
        # Companies 101..105 disappear at t=10 WITHOUT object_killed (off-map retreats) -> P8 Unmeasured.
        doc["frames"] = [
            {
                "t": 0.0,
                "supply": [500, 500],
                "units": [
                    [13, 0, 8500, 0, None, 100, 3, None],
                    [21, 0, -8500, 1, None, 100, 3, None],
                    [14, 0, 0, 1, None, 100, 3, None],
                    *[[100 + i, 0, 5000, 0, None, 100, 3, None] for i in range(1, 7)],
                ],
            },
            {"t": 5.0, "supply": [500, 500], "units": [[14, 0, 0, 0, None, 100, 3, None]]},
            {"t": 20.0, "supply": [500, 500], "units": [[14, 0, 0, 1, None, 100, 3, None]]},
        ]
        doc["events"] = []
        with tempfile.TemporaryDirectory() as td:
            p_retreat = Path(td) / "retreat.json"
            p_retreat.write_text(json.dumps(doc), encoding="utf-8")
            rec = must_haves.load_recording(p_retreat)
            rows = {r.num: r for r in must_haves.evaluate_must_haves(rec, side=0)}
            # Early capture at t=5 MUST NOT count as retaking the t=20 loss!
            self.assertEqual(rows[6].status, "Measured")
            self.assertEqual(rows[6].raw["flags_lost"], 1)
            self.assertEqual(rows[6].raw["recaptured"], 0)
            self.assertEqual(rows[6].raw["responded"], 0)
            # Off-map retreats without object_killed MUST NOT count as KIA in P8.
            self.assertEqual(rows[8].status, "Unmeasured")
            self.assertEqual(rows[8].raw["gross_infantry_losses"], 0)

            # Now add 5 genuine object_killed KIA events + cp_captured with real `new_team: 10` (side 0).
            doc["events"] = [
                *[[float(2 * i), "object_killed", {"object_id": 100 + i}] for i in range(1, 6)],
                [5.0, "cp_captured", {"cp_id": 14, "new_team": 10}],
            ]
            p_kia = Path(td) / "kia.json"
            p_kia.write_text(json.dumps(doc), encoding="utf-8")
            rec_k = must_haves.load_recording(p_kia)
            p8 = {r.num: r for r in must_haves.evaluate_must_haves(rec_k, side=0)}[8]
            self.assertEqual(p8.status, "Measured")
            self.assertEqual(p8.raw["gross_infantry_losses"], 5)
            self.assertTrue(p8.raw["flag_gained"])

    def test_real_log_v2rec_parser_evaluates_capture_point_flags_and_unmeasured_strikes(self):
        pfx = "utc=2027-01-02T00:07:32Z event=bridge_log vm=2 level=INFO msg=V2R311|V2_TEST_SAMPLE|"
        log_lines = [
            f"{pfx}12|5|player|init|human|760|Faction1|0|true|6700",
            f"{pfx}14|5|player|init|ai|768|Faction2|1|false|12000",
            f"{pfx}20|5|entrance|init|750|1|REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT|-8800|2000|0",
            f"{pfx}21|5|entrance|init|751|1|REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT|-8800|14000|0",
            f"{pfx}107|1728|sample|V2REC|v1|H|V2_TEST_SAMPLE|0|0|760|768|0|1|Faction1|Faction2|-1|0|0",
            f"{pfx}108|1728|sample|V2REC|v1|D|787|1|B|FIRING_TRENCH_BASIC_00|-4000|11000|270|100|0",
            f"{pfx}109|1728|sample|V2REC|v1|D|831|1|C|COMPANY_INFANTRY_GERMAN|-4000|11000|0|100|0",
            f"{pfx}110|1728|sample|V2REC|v1|D|765|0|B|CAPTURE_POINT_ALLIED_01_000|-4000|4000|0|100|0",
            f"{pfx}111|1728|sample|V2REC|v1|U|355|831,-4000,11000,100,787,0",
            f"{pfx}112|1730|sample|V2REC|v1|U|365|831,-4000,5000,100,0,0",
            f"{pfx}113|1732|sample|V2REC|v1|C|370|765|Captured|1|1|240|240",
            f"{pfx}445|1735|reinforcement|GAME_PHASE_TACTICAL_BATTLE|3345|768|COMPANY_INFANTRY_GERMAN|-8805|13998|0",
            # Unknown pid 999 MUST NOT default to side 1.
            f"{pfx}446|1736|reinforcement|GAME_PHASE_TACTICAL_BATTLE|3346|999|COMPANY_INFANTRY_GERMAN|-8805|13998|0",
        ]
        with tempfile.TemporaryDirectory() as td:
            log_path = Path(td) / "step4-sample.log"
            log_path.write_text("\n".join(log_lines) + "\n", encoding="utf-8")
            rec = must_haves.load_recording(log_path, battle_name="V2_TEST_SAMPLE")
            self.assertEqual(rec.source_kind, "real_log")
            self.assertEqual([e[0] for e in rec.entrances[1]], [751])
            self.assertEqual(rec.entrances[1][0][3], "north")
            rows_hum = {r.num: r for r in must_haves.evaluate_must_haves(rec, side=0)}
            rows_ai = {r.num: r for r in must_haves.evaluate_must_haves(rec, side=1)}
            self.assertEqual(rows_ai[1].status, "Measured")
            self.assertEqual(rows_ai[1].raw["in_trench"], 1)
            self.assertEqual(rows_ai[2].raw["total"], 1)  # unknown pid 999 excluded
            self.assertEqual(rows_ai[2].raw["at_edge"], 1)
            self.assertEqual(rows_ai[2].raw["nearest_to_need_status"], "Unmeasured")
            # V2REC D+C flag ownership measures P5 & P6 for Human!
            self.assertEqual(rows_hum[5].status, "Measured")
            self.assertEqual(rows_hum[6].status, "Measured")
            self.assertEqual(rows_hum[6].raw["flags_lost"], 1)
            # P7 crossing on real log reports strike_support_status=Unmeasured.
            self.assertEqual(rows_ai[7].status, "Measured")
            self.assertEqual(rows_ai[7].raw["strike_support_status"], "Unmeasured")
            self.assertEqual(rows_ai[8].status, "Unmeasured")
            self.assertEqual(rows_ai[11].status, "Unmeasured")
            self.assertEqual(rows_ai[12].status, "Unmeasured")

            md = must_haves.format_markdown_table(rec, {1: list(rows_ai.values())})
            self.assertIn("| 1 | Companies stand in the trenches at second 0 |", md)
            self.assertIn("Prep owns Yes/No verdicts", md)

    def test_p2_does_not_fallback_to_staging_target_xy_for_nearest_to_need(self):
        doc = _make_sample_sim_recording()
        spawn_ev = doc["events"][0][2]
        assert isinstance(spawn_ev, dict)
        spawn_ev.pop("pre_gate_objective_x")
        spawn_ev.pop("pre_gate_objective_y")
        with tempfile.TemporaryDirectory() as td:
            p = Path(td) / "staging_only.json"
            p.write_text(json.dumps(doc), encoding="utf-8")
            rec = must_haves.load_recording(p)
            p2 = {r.num: r for r in must_haves.evaluate_must_haves(rec, side=0)}[2]
            self.assertEqual(p2.status, "Measured")
            self.assertEqual(p2.raw["at_edge"], 1)
            self.assertEqual(p2.raw["nearest_to_need_status"], "Unmeasured")
            self.assertEqual(p2.raw["nearest_total"], 0)
            self.assertEqual(p2.raw["spawns"][0]["call_target_xy"], [-11500.0, 3700.0])
            self.assertIsNone(p2.raw["spawns"][0]["pre_gate_objective_xy"])
            self.assertIsNone(p2.raw["spawns"][0]["nearest_to_requested"])

    def test_real_log_ai_attacker_slot0_preserves_human_and_ai_ownership(self):
        pfx = "utc=2027-01-02T00:32:36Z event=bridge_log vm=4 level=INFO msg=V2R311|V2_TEST_AI_ATK|"
        log_lines = [
            f"{pfx}12|5|player|init|human|766|Faction1|10|true|6700",
            f"{pfx}14|5|player|init|ai|774|Faction2|20|false|12000",
            f"{pfx}20|5|entrance|init|750|1|REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT|18080|-3840|0",
            f"{pfx}21|5|entrance|init|751|1|REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT|18080|3840|0",
            f"{pfx}90|1400|reinforcement|GAME_PHASE_TACTICAL_BATTLE|3480|774|COMPANY_INFANTRY_GERMAN|18082|3841|90",
            f"{pfx}101|1422|sample|V2REC|v1|H|V2_TEST_AI_ATK|0|0|774|766|20|10|Faction2|Faction1|-1|0|0",
            f"{pfx}102|1422|sample|V2REC|v1|D|800|0|B|FIRING_TRENCH_BASIC_00|0|5000|270|100|0",
            f"{pfx}103|1422|sample|V2REC|v1|D|801|1|B|FIRING_TRENCH_BASIC_03|0|-5000|90|100|0",
            f"{pfx}104|1422|sample|V2REC|v1|D|900|0|C|COMPANY_INFANTRY_GERMAN|0|5000|0|100|0",
            f"{pfx}105|1422|sample|V2REC|v1|D|901|1|C|COMPANY_INFANTRY_BRITISH|0|-5000|0|100|0",
            f"{pfx}106|1422|sample|V2REC|v1|T|0|11500|6200",
            f"{pfx}107|1422|sample|V2REC|v1|U|0|900,0,5000,100,800,0;901,0,-5000,100,801,0",
            f"{pfx}120|1430|sample|V2REC|v1|C|25|765|Progress|20|10|80|240",
            f"{pfx}121|1435|sample|V2REC|v1|C|30|765|Captured|20|99|240|240",
            # Captured with team_id (20) != own_team (10) at raw_t=45 after t_base=0 keeps elapsed=45 & owner=10.
            f"{pfx}122|1445|sample|V2REC|v1|C|45|765|Captured|20|10|240|240",
            f"{pfx}446|1480|reinforcement|GAME_PHASE_TACTICAL_BATTLE|3484|774|COMPANY_INFANTRY_GERMAN|18085|3842|90",
            f"{pfx}447|1480|sample|V2REC|v1|D|3484|0|C|COMPANY_INFANTRY_GERMAN|18085|3842|0|100|0",
            f"{pfx}448|1480|sample|V2REC|v1|U|60|900,0,5000,100,800,0;901,0,-5000,100,801,0;3484,18085,3842,100,0,0",
        ]
        with tempfile.TemporaryDirectory() as td:
            p = Path(td) / "ai_atk.log"
            p.write_text("\n".join(log_lines) + "\n", encoding="utf-8")
            rec = must_haves.load_recording(p, battle_name="V2_TEST_AI_ATK")
            self.assertEqual(rec.frames[0]["supply"], [6200, 11500])
            cap_evs = [(t, d) for t, k, d in rec.events if k == "cp_captured"]
            self.assertEqual(len(cap_evs), 1)
            self.assertAlmostEqual(cap_evs[0][0], 45.0)
            self.assertEqual(cap_evs[0][1]["new_side"], 0)
            rows_hum = {r.num: r for r in must_haves.evaluate_must_haves(rec, side=0)}
            rows_ai = {r.num: r for r in must_haves.evaluate_must_haves(rec, side=1)}
            self.assertEqual(rows_hum[1].raw["total_infantry"], 1)
            self.assertEqual(rows_ai[1].raw["total_infantry"], 1)
            self.assertEqual(rows_hum[2].status, "Unmeasured")
            self.assertEqual(rows_ai[2].status, "Measured")
            self.assertEqual(rows_ai[2].raw["total"], 2)
            self.assertEqual(rows_ai[2].raw["at_edge"], 2)

            bad_lines = [
                f"{pfx}12|5|player|init|human|766|Faction1|10|true|6700",
                f"{pfx}14|5|player|init|ai|774|Faction2|20|false|12000",
                f"{pfx}101|1422|sample|V2REC|v1|H|V2_TEST_AI_ATK|0|0|774|766|10|20|Faction2|Faction1|-1|0|0",
            ]
            bad_p = Path(td) / "bad_h.log"
            bad_p.write_text("\n".join(bad_lines) + "\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                must_haves.load_recording(bad_p, battle_name="V2_TEST_AI_ATK")

    def test_low_followups_truncated_d_facing_none_and_neutral_flag_p8_gain(self):
        # 14-field truncated V2REC D line lacking parts[14] must record facing=None (never 0.0).
        pfx = "utc=2027-01-02T00:07:32Z event=bridge_log vm=2 level=INFO msg=V2R311|V2_TRUNC|"
        lines = [
            f"{pfx}12|5|player|init|human|760|Faction1|0|true|6700",
            f"{pfx}14|5|player|init|ai|768|Faction2|1|false|12000",
            f"{pfx}107|1728|sample|V2REC|v1|H|V2_TRUNC|0|0|760|768|0|1|Faction1|Faction2|-1|0|0",
            f"{pfx}108|1728|sample|V2REC|v1|D|787|1|B|TRENCH_SPUR_MG_GERMAN_04|-4000|11000",
        ]
        with tempfile.TemporaryDirectory() as td:
            lp = Path(td) / "trunc.log"
            lp.write_text("\n".join(lines) + "\n", encoding="utf-8")
            rec = must_haves.load_recording(lp, battle_name="V2_TRUNC")
            self.assertIsNone(rec.objects[787]["facing"])

            # Neutral flag (owner_side=2) captured by side 0 must emit a P8 flag_gained transition.
            doc = _make_sample_sim_recording()
            doc["objects"] = {
                "13": ["HQ", "TRENCH_HQ_TRIANGLE", "ATK_HQ"],
                "14": ["flag", "CAPTURABLE_STRATEGIC_LOCATION_MARKER", "NEUTRAL_F"],
                **{str(100 + i): ["company", "COMPANY_INFANTRY_GERMAN", f"A{i}"] for i in range(1, 6)},
            }
            doc["frames"] = [
                {
                    "t": 0.0,
                    "supply": [500, 500],
                    "units": [
                        [13, 0, 8500, 0, None, 100, 3, None],
                        [14, 0, 0, 2, None, 100, 3, None],
                        *[[100 + i, 0, 5000, 0, None, 100, 3, None] for i in range(1, 6)],
                    ],
                },
                {"t": 15.0, "supply": [500, 500], "units": [[14, 0, 0, 0, None, 100, 3, None]]},
            ]
            doc["events"] = [[float(2 * i), "object_killed", {"object_id": 100 + i}] for i in range(1, 6)]
            np = Path(td) / "neutral.json"
            np.write_text(json.dumps(doc), encoding="utf-8")
            p8 = {r.num: r for r in must_haves.evaluate_must_haves(must_haves.load_recording(np), side=0)}[8]
            self.assertEqual(p8.status, "Measured")
            self.assertTrue(p8.raw["flag_gained"])

    def test_p6_neutralize_multi_frame_and_recapture_no_duplicate_loss(self):
        # Held flag neutralized across multiple frames (0 -> 2 -> 2 -> 0) must emit one loss and one recapture.
        doc = _make_sample_sim_recording()
        doc["objects"] = {
            "13": ["HQ", "TRENCH_HQ_TRIANGLE", "ATK_HQ"],
            "14": ["flag", "CAPTURABLE_STRATEGIC_LOCATION_MARKER", "F1"],
            "101": ["company", "COMPANY_INFANTRY_GERMAN", "A1"],
        }
        doc["frames"] = [
            {
                "t": 0.0,
                "supply": [500, 500],
                "units": [
                    [13, 0, 8500, 0, None, 100, 3, None],
                    [14, 0, 0, 0, None, 100, 3, None],
                    [101, 0, 0, 0, None, 100, 3, None],
                ],
            },
            {
                "t": 10.0,
                "supply": [500, 500],
                "units": [
                    [14, 0, 0, 2, None, 100, 3, None],
                    [101, 0, 5000, 0, None, 100, 3, None],
                ],
            },
            {
                "t": 20.0,
                "supply": [500, 500],
                "units": [
                    [14, 0, 0, 2, None, 100, 3, None],
                    [101, 0, 5000, 0, None, 100, 3, None],
                ],
            },
            {
                "t": 30.0,
                "supply": [500, 500],
                "units": [
                    [14, 0, 0, 0, None, 100, 3, None],
                    [101, 0, 0, 0, None, 100, 3, None],
                ],
            },
        ]
        doc["events"] = []
        with tempfile.TemporaryDirectory() as td:
            p = Path(td) / "neut_recap.json"
            p.write_text(json.dumps(doc), encoding="utf-8")
            rows = {r.num: r for r in must_haves.evaluate_must_haves(must_haves.load_recording(p), side=0)}
            self.assertEqual(rows[6].status, "Measured")
            self.assertEqual(rows[6].raw["flags_lost"], 1)
            self.assertEqual(rows[6].raw["recaptured"], 1)
            self.assertEqual(rows[6].raw["responded"], 1)
            self.assertAlmostEqual(rows[5].raw["worst_uncovered_s"], 0.0)


if __name__ == "__main__":
    unittest.main()
