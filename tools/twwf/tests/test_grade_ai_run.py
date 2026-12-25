"""Offline unit tests for tools.twwf.grade_ai_run using synthetic log fixtures."""

from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from tools.twwf import grade_ai_run


def _dmg_block(
    ts: str,
    attacker: tuple[int, str],
    target: tuple[int, str],
    hp: tuple[float, float, float],
    owner: str,
) -> str:
    att_id, att_type = attacker
    tgt_id, tgt_type = target
    before, final, after = hp
    prefix = f"[0x000001d4]:{ts}|  [{att_id} ({att_type}) -> {tgt_id} ({tgt_type})] Process_Take_Damage_As_Damage:"
    return "\n".join(
        [
            f"{prefix} target health before damage calculations: {before:.6f}",
            f"{prefix} Final damage amount: {final:.6f}",
            f"{prefix} target health after damage calculations: {after:.6f}",
            f"{prefix} Avatar ({owner}) notified of owned object damage",
        ]
    )


def _mod_receipts(ts: str, names: list[str]) -> str:
    lines = [
        f"[0x000001d4]:{ts}|  Found file LUAVERSIONS\\CURRENT\\LUA\\AI\\V2_BESTAI_TACTICAL.LUA in alternate location X"
    ]
    for name in names:
        lines.append(f"[0x000001d4]:{ts}|  Found file AI/V2_TEST_{name}.lua in alternate location X")
        lines.append(f"[0x000001d4]:{ts}|  Found file AI/V2_TEST_{name}_ack.lua in alternate location X")
    return "\n".join(lines) + "\n"


class GradeAiRunTest(unittest.TestCase):
    def _make_run(
        self,
        root: Path,
        receipts: list[str],
        dmg_main: str = "",
        dmg_rot: str = "",
        phase: str = "",
    ) -> Path:
        log_dir = root / "log"
        log_dir.mkdir(parents=True, exist_ok=True)
        (log_dir / "Mod_Log_16000.txt").write_text(_mod_receipts("12-25-2026 10:50:15,000", receipts), encoding="utf-8")
        (log_dir / "InstanceLog_Damage_16000.txt").write_text(dmg_main, encoding="utf-8")
        if dmg_rot:
            (log_dir / "InstanceLog_Damage_16000.txt.1").write_text(dmg_rot, encoding="utf-8")
        if phase:
            (root / "phase.log").write_text(phase, encoding="utf-8")
        return root

    def test_rotated_log_owner_filter_catches_p220d_sensing_fail(self):
        with tempfile.TemporaryDirectory() as tmp:
            rot_blocks = [
                _dmg_block(
                    "12-25-2026 09:10:00,000",
                    (1, "MK4_TANK_MG_HARDPOINT_UNIT"),
                    (2, "UNIT_INF_GERMAN_ELITE_00"),
                    (6.0, 6.0, 0.0),
                    "TEXT_AI_NAME_1",
                )
            ]
            for i in range(12):
                rot_blocks.append(
                    _dmg_block(
                        f"12-25-2026 10:50:{20 + i:02d},100",
                        (10, "MK4_TANK_MG_HARDPOINT_UNIT"),
                        (100 + i, "UNIT_INF_PIONEER_00"),
                        (6.0, 6.0, 0.0),
                        "TEXT_AI_NAME_5",
                    )
                )
            phase = "2026-12-25 10:50:15Z FIRST MOVE ORDER ISSUED\n2026-12-25 10:52:30Z Completed contact window\n"
            ev = self._make_run(
                Path(tmp),
                ["delegate_ok", "fortify_elastic", "defend_elastic", "tick_20s", "tick_60s", "read_l0", "act_hold"],
                dmg_main="",
                dmg_rot="\n".join(rot_blocks) + "\n",
                phase=phase,
            )
            report = grade_ai_run.grade_stage1(ev)
            self.assertEqual(report.verdict, "FAIL (sensing)")
            self.assertEqual(report.damage.ai_unit_hits, 12)
            self.assertEqual(report.damage.ai_owners, ["TEXT_AI_NAME_5"])
            self.assertIn("InstanceLog_Damage_16000.txt.1", report.damage.files_read)

    def test_contact_pass_when_sensing_receipts_and_damage_match(self):
        with tempfile.TemporaryDirectory() as tmp:
            blocks = [
                _dmg_block(
                    f"12-25-2026 10:50:{30 + i:02d},200",
                    (14300, "MK4_TANK_CANNON_HARDPOINT_UNIT"),
                    (7000 + i, "UNIT_INF_GERMAN_ELITE_00"),
                    (6.0, 4.0, 2.0),
                    "TEXT_AI_NAME_2",
                )
                for i in range(15)
            ]
            blocks.append(
                _dmg_block(
                    "12-25-2026 10:50:55,000",
                    (9, "MK4_TANK_MG_HARDPOINT_UNIT"),
                    (8000, "P_FENCES_FENCEA_01_DESTROYABLE"),
                    (100.0, 100.0, 0.0),
                    "TEXT_AI_NAME_2",
                )
            )
            blocks.append(
                _dmg_block(
                    "12-25-2026 10:50:56,000",
                    (9, "UNIT_INF_BRITISH_00"),
                    (8001, "UNIT_INF_GERMAN_ELITE_00"),
                    (6.0, 1000000.0, 0.0),
                    "TEXT_AI_NAME_2",
                )
            )
            phase = "2026-12-25 10:50:15Z FIRST MOVE ORDER ISSUED\n2026-12-25 10:52:30Z Completed contact window\n"
            ev = self._make_run(
                Path(tmp),
                [
                    "delegate_ok",
                    "fortify_elastic",
                    "defend_elastic",
                    "tick_20s",
                    "tick_60s",
                    "in_see_y",
                    "read_l1",
                    "trigger_tank",
                    "t040_e1",
                    "t040_l1",
                    "act_yield",
                ],
                dmg_main="\n".join(blocks) + "\n",
                phase=phase,
            )
            report = grade_ai_run.grade_stage1(ev)
            self.assertEqual(report.verdict, "PASS")
            self.assertEqual(report.damage.ai_unit_hits, 15)
            self.assertEqual(report.damage.ai_unit_types, {"UNIT_INF_GERMAN_ELITE_00": 15})
            self.assertAlmostEqual(report.damage.ai_unit_hp_actual, 60.0)
            self.assertIn("trigger_tank", report.sensing_receipts)
            self.assertIn("delegate_ok", report.mod_log.receipt_times)
            self.assertIn("UNIT_INF_GERMAN_ELITE_00=15", grade_ai_run.format_report(report))

    def test_quiet_mode_passes_clean_hold_and_rejects_false_triggers(self):
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._make_run(
                Path(tmp),
                ["delegate_ok", "fortify_elastic", "defend_elastic", "hold_20s", "tick_20s", "act_hold"],
            )
            self.assertEqual(grade_ai_run.grade_stage1(ev, mode="quiet").verdict, "PASS")

        with tempfile.TemporaryDirectory() as tmp:
            ev = self._make_run(
                Path(tmp),
                ["delegate_ok", "fortify_elastic", "defend_elastic", "tick_20s", "read_l1", "trigger_losses"],
            )
            report = grade_ai_run.grade_stage1(ev, mode="quiet")
            self.assertEqual(report.verdict, "FAIL (quiet)")
            self.assertTrue(any("quiet_false_triggers" in r for r in report.reasons))

    def test_lua_error_or_unpaired_receipt_fails_run(self):
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._make_run(
                Path(tmp),
                ["delegate_ok", "fortify_elastic", "defend_elastic", "tick_20s", "trigger_tank"],
                phase="2026-12-25 10:50:15Z Start\n2026-12-25 10:52:00Z Done\n",
            )
            (ev / "log" / "InstanceLog_16000.txt").write_text(
                "[0x000001d4]:12-25-2026 10:50:40,100|  Lua error: attempt to index nil value\n",
                encoding="utf-8",
            )
            report = grade_ai_run.grade_stage1(ev, mode="contact")
            self.assertEqual(report.verdict, "FAIL")
            self.assertEqual(report.mod_log.lua_errors, 1)

        with tempfile.TemporaryDirectory() as tmp:
            ev = self._make_run(
                Path(tmp),
                ["delegate_ok", "fortify_elastic", "defend_elastic", "tick_20s"],
            )
            with (ev / "log" / "Mod_Log_16000.txt").open("a", encoding="utf-8") as handle:
                handle.write("[0x000001d4]:12-25-2026 10:50:15,000|  Found file AI/V2_TEST_orphan.lua in X\n")
            report = grade_ai_run.grade_stage1(ev, mode="quiet")
            self.assertEqual(report.verdict, "FAIL (quiet)")
            self.assertEqual(report.mod_log.unpaired, ["orphan"])

        with tempfile.TemporaryDirectory() as tmp:
            ev = self._make_run(
                Path(tmp),
                ["delegate_ok", "fortify_elastic", "defend_elastic", "tick_20s", "trigger_tank"],
            )
            (ev / "log" / "InstanceLog_Damage_16000.txt").unlink()
            report = grade_ai_run.grade_stage1(ev, mode="contact")
            self.assertEqual(report.verdict, "FAIL")
            self.assertIn("missing_damage_logs", report.reasons)


if __name__ == "__main__":
    unittest.main()
