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
                    "target_x": -9000,
                    "target_y": 2500,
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
            self.assertEqual(by_num_atk[1].status, "Yes")  # 3/3 in trenches at t=0
            self.assertEqual(by_num_def[1].status, "No")  # 0/1 in trench at t=0
            self.assertEqual(by_num_atk[2].status, "Yes")  # spawned at west edge magnet near target
            self.assertEqual(by_num_def[2].status, "Unmeasured")  # 0 battle reinforcements
            self.assertEqual(by_num_atk[3].status, "Yes")  # 2 angled reserve legs covering front
            self.assertEqual(by_num_def[3].status, "No")  # 0 angled trenches
            self.assertEqual(by_num_atk[6].status, "Unmeasured")  # no flag lost
            self.assertEqual(by_num_atk[7].status, "Yes")  # 3 crossed together with timed smoke
            self.assertEqual(by_num_atk[8].status, "Unmeasured")  # <5 losses
            self.assertEqual(by_num_atk[11].status, "Yes")  # MG fired
            self.assertEqual(by_num_atk[12].status, "Yes")  # L2 trenches in middle era
            self.assertEqual(by_num_def[12].status, "No")  # BASIC L1 trenches in middle era

            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = must_haves.main([str(html_path), "--json"])
            self.assertEqual(rc, 0)
            parsed = json.loads(buf.getvalue())
            self.assertEqual(parsed["source_kind"], "sim_html")
            self.assertEqual(len(parsed["sides"]["Attack"]), EXPECTED_POINTS)

    def test_real_log_v2rec_parser_marks_missing_telemetry_unmeasured(self):
        log_lines = [
            "utc=2027-01-02T00:07:32Z event=bridge_log vm=2 level=INFO msg=V2R311|V2_TEST_SAMPLE|12|5|player|init|human|760|Faction1|0|true|6700",
            "utc=2027-01-02T00:07:32Z event=bridge_log vm=2 level=INFO msg=V2R311|V2_TEST_SAMPLE|14|5|player|init|ai|768|Faction2|1|false|12000",
            "utc=2027-01-02T00:07:32Z event=bridge_log vm=2 level=INFO msg=V2R311|V2_TEST_SAMPLE|21|5|entrance|init|751|1|REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT|-8800|12800|0",
            "utc=2027-01-02T00:13:51Z event=bridge_log vm=2 level=INFO msg=V2R311|V2_TEST_SAMPLE|107|1728|sample|V2REC|v1|H|V2_TEST_SAMPLE|0|0|760|768|0|1|Faction1|Faction2|-1|0|0",
            "utc=2027-01-02T00:13:51Z event=bridge_log vm=2 level=INFO msg=V2R311|V2_TEST_SAMPLE|108|1728|sample|V2REC|v1|D|787|1|B|FIRING_TRENCH_BASIC_00|-4000|5000|270|100|0",
            "utc=2027-01-02T00:13:51Z event=bridge_log vm=2 level=INFO msg=V2R311|V2_TEST_SAMPLE|109|1728|sample|V2REC|v1|D|831|1|C|COMPANY_INFANTRY_GERMAN|-4000|5000|0|100|0",
            "utc=2027-01-02T00:13:51Z event=bridge_log vm=2 level=INFO msg=V2R311|V2_TEST_SAMPLE|110|1728|sample|V2REC|v1|U|355|831,-4000,5000,100,787,0",
            "utc=2027-01-02T00:14:08Z event=bridge_log vm=2 level=INFO msg=V2R311|V2_TEST_SAMPLE|445|1730|reinforcement|GAME_PHASE_TACTICAL_BATTLE|3345|768|COMPANY_INFANTRY_GERMAN|-8805|12798|0",
        ]
        with tempfile.TemporaryDirectory() as td:
            log_path = Path(td) / "step4-sample.log"
            log_path.write_text("\n".join(log_lines) + "\n", encoding="utf-8")
            rec = must_haves.load_recording(log_path, battle_name="V2_TEST_SAMPLE")
            self.assertEqual(rec.source_kind, "real_log")
            rows_ai = {r.num: r for r in must_haves.evaluate_must_haves(rec, side=1)}
            self.assertEqual(rows_ai[1].status, "Yes")
            self.assertEqual(rows_ai[2].status, "Yes")
            self.assertEqual(rows_ai[3].status, "No")
            self.assertEqual(rows_ai[8].status, "Unmeasured")
            self.assertEqual(rows_ai[11].status, "Unmeasured")
            self.assertEqual(rows_ai[12].status, "Unmeasured")

            md = must_haves.format_markdown_table(rec, {1: list(rows_ai.values())})
            self.assertIn("| 1 | Companies stand in the trenches at second 0 |", md)


if __name__ == "__main__":
    unittest.main()
