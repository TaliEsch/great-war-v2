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
    return {
        "scenario": "provins-d2",
        "tech_level": "middle",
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
                "supply": [600, 600],
                "units": [
                    [10, -2000, 2200, 0, None, 100, 3, None],
                    [11, -3000, 4800, 0, None, 100, 3, None],
                    [12, 3000, 4800, 0, None, 100, 3, None],
                    [13, 0, 8500, 0, None, 100, 3, None],
                    [14, -2000, 2600, 0, None, 100, 3, None],
                    [15, -1200, 2200, 0, None, 100, 3, None],
                    [20, -2000, -2200, 1, None, 100, 3, None],
                    [21, 0, -8500, 1, None, 100, 3, None],
                    [22, -2000, -2600, 1, None, 100, 3, None],
                    [101, -2000, 2200, 0, 10, 100, 3, None],
                    [102, -3000, 4800, 0, 11, 100, 3, None],
                    [103, 3000, 4800, 0, 12, 100, 3, None],
                    [201, 0, -8500, 1, None, 100, 3, None],
                ],
            },
            {
                "t": 10.0,
                "supply": [500, 600],
                "units": [
                    [14, -2000, 2600, 0, None, 100, 3, None],
                    [22, -2000, -2600, 1, None, 100, 3, None],
                    [101, -2000, -200, 0, None, 90, 3, None],
                    [102, -1800, -250, 0, None, 95, 3, None],
                    [103, -2200, -150, 0, None, 92, 3, None],
                    [104, -11800, 3800, 0, None, 100, 3, None],
                    [201, -2000, -2200, 1, 20, 80, 3, None],
                ],
            },
        ],
        "events": [
            [
                10.0,
                "spawn_reinforcement",
                {
                    "company_id": 104,
                    "owner_side": 0,
                    "x": -11800,
                    "y": 3800,
                    "target_x": -11500,
                    "target_y": 3700,
                    "pre_gate_objective_x": -9000,
                    "pre_gate_objective_y": 2500,
                    "direct_placed": False,
                },
            ],
            [8.0, "area_strike_resolved", {"strike_kind": "SMOKE", "x": -2000, "y": -200, "owner_side": 0}],
            [9.0, "mg_fire", {"source_id": 15, "owner_side": 0, "target_id": 201}],
        ],
    }


class MustHavesAuditTest(unittest.TestCase):
    def test_sim_json_and_html_audit_produces_all_12_points_and_distinguishes_yes_no_unmeasured(self):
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
            # Evidence extractor emits strictly Measured / Unmeasured (Prep owns Yes/No verdicts).
            for row in rows_atk + rows_def:
                self.assertIn(row.status, ("Measured", "Unmeasured"))
            self.assertEqual(by_num_atk[1].status, "Measured")
            self.assertEqual(by_num_atk[1].raw["in_trench"], 3)
            self.assertEqual(by_num_def[1].raw["in_trench"], 0)
            self.assertEqual(by_num_atk[2].status, "Measured")
            self.assertEqual(by_num_atk[2].raw["at_edge"], 1)
            self.assertEqual(by_num_atk[2].raw["nearest_to_need_status"], "Measured")
            self.assertEqual(by_num_atk[2].raw["nearest_ok"], 1)
            self.assertEqual(by_num_atk[2].raw["spawns"][0]["call_target_xy"], [-11500.0, 3700.0])
            self.assertEqual(by_num_atk[2].raw["spawns"][0]["pre_gate_objective_xy"], [-9000.0, 2500.0])
            self.assertEqual(by_num_def[2].status, "Unmeasured")
            self.assertEqual(by_num_atk[3].raw["angled_reserve"], 2)
            self.assertEqual(by_num_def[3].raw["angled_reserve"], 0)
            self.assertEqual(by_num_atk[6].status, "Unmeasured")
            self.assertEqual(by_num_atk[7].raw["grouped_crossings"], 3)
            self.assertEqual(by_num_atk[8].status, "Unmeasured")
            self.assertEqual(by_num_atk[11].raw["fired"]["mg"], 1)
            self.assertEqual(by_num_atk[12].raw["l2_plus"], 3)
            self.assertEqual(by_num_def[12].raw["l2_plus"], 0)

            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = must_haves.main([str(html_path), "--json"])
            self.assertEqual(rc, 0)
            parsed = json.loads(buf.getvalue())
            self.assertEqual(parsed["source_kind"], "sim_html")
            self.assertIn("order_counts", parsed)
            self.assertEqual(len(parsed["sides"]["Attack"]), EXPECTED_POINTS)

    def test_real_log_v2rec_parser_marks_missing_telemetry_unmeasured(self):
        pfx = "utc=2027-01-02T00:07:32Z event=bridge_log vm=2 level=INFO msg=V2R311|V2_TEST_SAMPLE|"
        # Translated coordinates (y in [2000, 14000], midpoint 8000): no hardcoded ey<0 assumption.
        log_lines = [
            f"{pfx}12|5|player|init|human|760|Faction1|0|true|6700",
            f"{pfx}14|5|player|init|ai|768|Faction2|1|false|12000",
            f"{pfx}20|5|entrance|init|750|1|REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT|-8800|2000|0",
            f"{pfx}21|5|entrance|init|751|1|REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT|-8800|14000|0",
            f"{pfx}107|1728|sample|V2REC|v1|H|V2_TEST_SAMPLE|0|0|760|768|0|1|Faction1|Faction2|-1|0|0",
            f"{pfx}108|1728|sample|V2REC|v1|D|787|1|B|FIRING_TRENCH_BASIC_00|-4000|11000|270|100|0",
            f"{pfx}109|1728|sample|V2REC|v1|D|831|1|C|COMPANY_INFANTRY_GERMAN|-4000|11000|0|100|0",
            f"{pfx}110|1728|sample|V2REC|v1|U|355|831,-4000,11000,100,787,0",
            f"{pfx}445|1730|reinforcement|GAME_PHASE_TACTICAL_BATTLE|3345|768|COMPANY_INFANTRY_GERMAN|-8805|13998|0",
        ]
        with tempfile.TemporaryDirectory() as td:
            log_path = Path(td) / "step4-sample.log"
            log_path.write_text("\n".join(log_lines) + "\n", encoding="utf-8")
            rec = must_haves.load_recording(log_path, battle_name="V2_TEST_SAMPLE")
            self.assertEqual(rec.source_kind, "real_log")
            self.assertEqual([e[0] for e in rec.entrances[1]], [751])
            self.assertEqual(rec.entrances[1][0][3], "north")
            rows_ai = {r.num: r for r in must_haves.evaluate_must_haves(rec, side=1)}
            self.assertEqual(rows_ai[1].status, "Measured")
            self.assertEqual(rows_ai[1].raw["in_trench"], 1)
            self.assertEqual(rows_ai[2].status, "Measured")
            self.assertEqual(rows_ai[2].raw["at_edge"], 1)
            # Missing requested objective in real log MUST report nearest_to_need as Unmeasured, never auto-pass.
            self.assertEqual(rows_ai[2].raw["nearest_to_need_status"], "Unmeasured")
            self.assertEqual(rows_ai[3].raw["angled_total"], 0)
            self.assertEqual(rows_ai[8].status, "Unmeasured")
            self.assertEqual(rows_ai[11].status, "Unmeasured")
            self.assertEqual(rows_ai[12].status, "Unmeasured")

            md = must_haves.format_markdown_table(rec, {1: list(rows_ai.values())})
            self.assertIn("| 1 | Companies stand in the trenches at second 0 |", md)
            self.assertIn("Prep owns Yes/No verdicts", md)

    def test_p2_does_not_fallback_to_staging_target_xy_for_nearest_to_need(self):
        doc = _make_sample_sim_recording()
        # Strip explicit pre-gate objective; leave only staging/call target_x/target_y.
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
            # Pre-H in-battle reinforcement for AI (774) before H appears.
            f"{pfx}90|1400|reinforcement|GAME_PHASE_TACTICAL_BATTLE|3480|774|COMPANY_INFANTRY_GERMAN|18082|3841|90",
            # H lists attacker (AI 774, team 20 != PID) in slot 0 and defender (Human 766, team 10 != PID) in slot 1.
            f"{pfx}101|1422|sample|V2REC|v1|H|V2_TEST_AI_ATK|0|0|774|766|20|10|Faction2|Faction1|-1|0|0",
            f"{pfx}102|1422|sample|V2REC|v1|D|800|0|B|FIRING_TRENCH_BASIC_00|0|5000|270|100|0",
            f"{pfx}103|1422|sample|V2REC|v1|D|801|1|B|FIRING_TRENCH_BASIC_03|0|-5000|90|100|0",
            f"{pfx}104|1422|sample|V2REC|v1|D|900|0|C|COMPANY_INFANTRY_GERMAN|0|5000|0|100|0",
            f"{pfx}105|1422|sample|V2REC|v1|D|901|1|C|COMPANY_INFANTRY_BRITISH|0|-5000|0|100|0",
            # T starts at raw_t = 0 with unequal Supply (slot0 AI=11500, slot1 Human=6200).
            f"{pfx}106|1422|sample|V2REC|v1|T|0|11500|6200",
            f"{pfx}107|1422|sample|V2REC|v1|U|0|900,0,5000,100,800,0;901,0,-5000,100,801,0",
            # Non-capture C event MUST be ignored.
            f"{pfx}120|1430|sample|V2REC|v1|C|25|765|Progress|20|10|80|240",
            # Unknown own_team (99) MUST be ignored even on Captured.
            f"{pfx}121|1435|sample|V2REC|v1|C|30|765|Captured|20|99|240|240",
            # Captured with team_id (20) != own_team (10) at raw_t=45 after t_base=0 keeps elapsed=45 & owner=10.
            f"{pfx}122|1445|sample|V2REC|v1|C|45|765|Captured|20|10|240|240",
            # Post-H in-battle reinforcement for AI (774).
            f"{pfx}446|1480|reinforcement|GAME_PHASE_TACTICAL_BATTLE|3484|774|COMPANY_INFANTRY_GERMAN|18085|3842|90",
            f"{pfx}447|1480|sample|V2REC|v1|D|3484|0|C|COMPANY_INFANTRY_GERMAN|18085|3842|0|100|0",
            f"{pfx}448|1480|sample|V2REC|v1|U|60|900,0,5000,100,800,0;901,0,-5000,100,801,0;3484,18085,3842,100,0,0",
        ]
        with tempfile.TemporaryDirectory() as td:
            p = Path(td) / "ai_atk.log"
            p.write_text("\n".join(log_lines) + "\n", encoding="utf-8")
            rec = must_haves.load_recording(p, battle_name="V2_TEST_AI_ATK")
            # Unequal Supply wallets permuted into stable seat order: [Human=6200, AI=11500].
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

            # Contradictory H team mapping must raise ValueError.
            bad_lines = [
                f"{pfx}12|5|player|init|human|766|Faction1|10|true|6700",
                f"{pfx}14|5|player|init|ai|774|Faction2|20|false|12000",
                f"{pfx}101|1422|sample|V2REC|v1|H|V2_TEST_AI_ATK|0|0|774|766|10|20|Faction2|Faction1|-1|0|0",
            ]
            bad_p = Path(td) / "bad_h.log"
            bad_p.write_text("\n".join(bad_lines) + "\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                must_haves.load_recording(bad_p, battle_name="V2_TEST_AI_ATK")


if __name__ == "__main__":
    unittest.main()
