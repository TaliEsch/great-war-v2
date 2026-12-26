"""Offline unit tests for tools.twwf.grade_ai_run using synthetic log fixtures."""

from __future__ import annotations

import contextlib
import io
import json
import tempfile
import unittest
from pathlib import Path

from tools.twwf import grade_ai_run


def _dmg_line(ts: str, attacker: tuple[int, str], target: tuple[int, str], msg: str) -> str:
    att_id, att_type = attacker
    tgt_id, tgt_type = target
    return f"[0x000001d4]:{ts}|  [{att_id} ({att_type}) -> {tgt_id} ({tgt_type})] Process_Take_Damage_As_Damage: {msg}"


def _dmg_block(
    ts: str,
    attacker: tuple[int, str],
    target: tuple[int, str],
    hp: tuple[float, float, float],
    owner: str,
) -> str:
    before, final, after = hp
    return "\n".join(
        [
            _dmg_line(ts, attacker, target, f"target health before damage calculations: {before:.6f}"),
            _dmg_line(ts, attacker, target, f"Final damage amount: {final:.6f}"),
            _dmg_line(ts, attacker, target, f"target health after damage calculations: {after:.6f}"),
            _dmg_line(ts, attacker, target, f"Avatar ({owner}) notified of owned object damage"),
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
            self.assertEqual(
                report.damage.files_read,
                ["InstanceLog_Damage_16000.txt.1", "InstanceLog_Damage_16000.txt"],
            )

    def test_contact_pass_allows_yield_fallback_and_handles_split_ms_and_rotations(self):
        with tempfile.TemporaryDirectory() as tmp:
            blocks = [
                _dmg_block(
                    f"12-25-2026 10:50:{30 + i:02d},200",
                    (14300, "MK4_TANK_CANNON_HARDPOINT_UNIT"),
                    (7000 + i, "UNIT_INF_GERMAN_ELITE_00"),
                    (6.0, 4.0, 2.0),
                    "TEXT_AI_NAME_2",
                )
                for i in range(13)
            ]
            # 1 ms split inside one block (must NOT be dropped) + already-dead hit (before=0 -> not counted as kill).
            cannon = (14300, "MK4_TANK_CANNON_HARDPOINT_UNIT")
            t7050 = (7050, "UNIT_INF_GERMAN_ELITE_00")
            blocks.append(
                "\n".join(
                    [
                        _dmg_line(
                            "12-25-2026 10:50:48,999",
                            cannon,
                            t7050,
                            "target health before damage calculations: 4.000000",
                        ),
                        _dmg_line("12-25-2026 10:50:48,999", cannon, t7050, "Final damage amount: 4.000000"),
                        _dmg_line(
                            "12-25-2026 10:50:49,000",
                            cannon,
                            t7050,
                            "target health after damage calculations: 0.000000",
                        ),
                        _dmg_line(
                            "12-25-2026 10:50:49,000",
                            cannon,
                            t7050,
                            "Avatar (TEXT_AI_NAME_2) notified of owned object damage",
                        ),
                    ]
                )
            )
            blocks.append(_dmg_block("12-25-2026 10:50:50,000", cannon, t7050, (0.0, 2.0, 0.0), "TEXT_AI_NAME_2"))
            # Cleanup >= 1,000,000 and DESTROYABLE props must be ignored.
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
            # Cross-rotation split: first two lines in .txt.1, last two in .txt.
            t7099 = (7099, "UNIT_INF_GERMAN_ELITE_00")
            rot_tail = "\n".join(
                [
                    _dmg_line(
                        "12-25-2026 10:50:29,500", cannon, t7099, "target health before damage calculations: 6.000000"
                    ),
                    _dmg_line("12-25-2026 10:50:29,500", cannon, t7099, "Final damage amount: 4.000000"),
                ]
            )
            main_head = "\n".join(
                [
                    _dmg_line(
                        "12-25-2026 10:50:29,501", cannon, t7099, "target health after damage calculations: 2.000000"
                    ),
                    _dmg_line(
                        "12-25-2026 10:50:29,501",
                        cannon,
                        t7099,
                        "Avatar (TEXT_AI_NAME_2) notified of owned object damage",
                    ),
                ]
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
                    "t040_contest",
                    "act_yield",
                    "yield_fallback",
                    "def_arty",
                ],
                dmg_main=main_head + "\n" + "\n".join(blocks) + "\n",
                dmg_rot=rot_tail + "\n",
                phase=phase,
            )
            report = grade_ai_run.grade_stage1(ev)
            self.assertEqual(report.verdict, "PASS")
            self.assertEqual(report.mod_log.faults, [])
            self.assertEqual(report.damage.ai_unit_hits, 16)
            self.assertEqual(report.damage.ai_unit_kills, 1)
            self.assertEqual(report.damage.ai_unit_types, {"UNIT_INF_GERMAN_ELITE_00": 16})
            self.assertAlmostEqual(report.damage.ai_unit_hp_actual, 60.0)
            self.assertIn("trigger_tank", report.sensing_receipts)
            self.assertIn("t040_contest", report.sensing_receipts)
            self.assertIn("delegate_ok", report.mod_log.receipt_times)
            self.assertIn("UNIT_INF_GERMAN_ELITE_00=16", grade_ai_run.format_report(report))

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
                ["delegate_ok", "fortify_elastic", "defend_elastic", "tick_20s", "t020_tank", "act_yield"],
            )
            report = grade_ai_run.grade_stage1(ev, mode="quiet")
            self.assertEqual(report.verdict, "FAIL (quiet)")
            self.assertTrue(any("t020_tank" in r and "act_yield" in r for r in report.reasons))

    def test_error_logs_orphan_ack_and_inconclusive_contact(self):
        # InstanceErrorLog_16000.txt catches in-window BAD DATA / stack traceback while ignoring pre-window errors.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._make_run(
                Path(tmp),
                ["delegate_ok", "fortify_elastic", "defend_elastic", "tick_20s", "trigger_tank"],
                phase="2026-12-25 10:50:15Z Start\n2026-12-25 10:52:00Z Done\n",
            )
            (ev / "log" / "InstanceErrorLog_16000.txt").write_text(
                "[0x000001d4]:12-25-2026 09:00:00,000|  Lua error: old run\n"
                "stack traceback:\n"
                "[0x000001d4]:12-25-2026 10:50:40,100|  BAD DATA: InWire state invalid\n",
                encoding="utf-8",
            )
            report = grade_ai_run.grade_stage1(ev, mode="contact")
            self.assertEqual(report.verdict, "FAIL")
            self.assertEqual(report.mod_log.lua_errors, 1)

        # Orphan _ack and non-'Found file' lines are handled strictly.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._make_run(
                Path(tmp),
                ["delegate_ok", "fortify_elastic", "defend_elastic", "tick_20s"],
            )
            with (ev / "log" / "Mod_Log_16000.txt").open("a", encoding="utf-8") as handle:
                handle.write("[0x000001d4]:12-25-2026 10:50:15,000|  Missing file AI/V2_TEST_fake.lua\n")
                handle.write("[0x000001d4]:12-25-2026 10:50:15,000|  Found file AI/V2_TEST_stray_ack.lua in X\n")
            report = grade_ai_run.grade_stage1(ev, mode="quiet")
            self.assertEqual(report.verdict, "FAIL (quiet)")
            self.assertEqual(report.mod_log.unpaired, ["stray_ack"])

        # Contact mode with zero AI unit damage and only diagnostic t040_e1 is INCONCLUSIVE (exit 1).
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._make_run(
                Path(tmp),
                ["delegate_ok", "fortify_elastic", "defend_elastic", "tick_20s", "t040_e1", "act_hold"],
                phase="2026-12-25 10:50:15Z FIRST MOVE ORDER ISSUED\n2026-12-25 10:52:00Z Done\n",
            )
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = grade_ai_run.main(
                    [
                        str(ev),
                        "--mode",
                        "contact",
                        "--start",
                        "2026-12-25 10:50:15Z",
                        "--end",
                        "2026-12-25 10:52:00Z",
                        "--json",
                    ]
                )
            self.assertEqual(rc, 1)
            payload = json.loads(buf.getvalue())
            self.assertEqual(payload["verdict"], "INCONCLUSIVE (no_contact_evidence)")

        # Diagnostic t040_e1 alone with real AI combat losses MUST still yield FAIL (sensing).
        with tempfile.TemporaryDirectory() as tmp:
            blocks = [
                _dmg_block(
                    f"12-25-2026 10:50:{20 + i:02d},100",
                    (10, "MK4_TANK_MG_HARDPOINT_UNIT"),
                    (200 + i, "UNIT_INF_GERMAN_ELITE_00"),
                    (6.0, 6.0, 0.0),
                    "TEXT_AI_NAME_2",
                )
                for i in range(12)
            ]
            ev = self._make_run(
                Path(tmp),
                ["delegate_ok", "fortify_elastic", "defend_elastic", "tick_20s", "t040_e1", "read_l0", "act_hold"],
                dmg_main="\n".join(blocks) + "\n",
                phase="2026-12-25 10:50:15Z FIRST MOVE ORDER ISSUED\n2026-12-25 10:52:00Z Done\n",
            )
            self.assertEqual(grade_ai_run.grade_stage1(ev).verdict, "FAIL (sensing)")

        # Missing damage logs and unpaired base receipts (no _ack) are both caught cleanly.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._make_run(
                Path(tmp),
                ["delegate_ok", "fortify_elastic", "defend_elastic", "tick_20s", "trigger_tank"],
            )
            with (ev / "log" / "Mod_Log_16000.txt").open("a", encoding="utf-8") as handle:
                handle.write("[0x000001d4]:12-25-2026 10:50:15,000|  Found file AI/V2_TEST_orphan_base.lua in X\n")
            (ev / "log" / "InstanceLog_Damage_16000.txt").unlink()
            report = grade_ai_run.grade_stage1(ev, mode="contact")
            self.assertEqual(report.verdict, "FAIL")
            self.assertIn("missing_damage_logs", report.reasons)
            self.assertEqual(report.mod_log.unpaired, ["orphan_base"])

        # Without phase.log, multi-boot Mod_Log anchors to the latest V2_BESTAI_TACTICAL boot
        # and InstanceLog_16000.txt extends window_end across late combat damage.
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            log_dir = root / "log"
            log_dir.mkdir(parents=True, exist_ok=True)
            mod_text = (
                _mod_receipts("12-25-2026 09:00:00,000", ["delegate_ok"])
                + "[0x000001d4]:12-25-2026 11:00:00,000|  Found file AI/V2_BESTAI_TACTICAL.LUA in X\n"
                + "[0x000001d4]:12-25-2026 11:00:02,000|  Found file AI/V2_TEST_delegate_ok.lua in X\n"
                + "[0x000001d4]:12-25-2026 11:00:02,001|  Found file AI/V2_TEST_delegate_ok_ack.lua in X\n"
            )
            (log_dir / "Mod_Log_16000.txt").write_text(mod_text, encoding="utf-8")
            (log_dir / "InstanceLog_16000.txt").write_text(
                "[0x000001d4]:12-25-2026 11:05:00,000|  Battle tick\n",
                encoding="utf-8",
            )
            start, end, _ = grade_ai_run.resolve_window(root)
            self.assertEqual(grade_ai_run.fmt_utc(start), "2026-12-25 11:00:00Z")
            self.assertEqual(grade_ai_run.fmt_utc(end), "2026-12-25 11:05:00Z")

    @staticmethod
    def _write_stage2(root: Path, timed_tags: list[tuple[str, str]], dmg_text: str = "") -> Path:
        log_dir = root / "log"
        log_dir.mkdir(parents=True, exist_ok=True)
        lines = [
            "[0x000001d4]:12-25-2026 12:00:00,000|  "
            "Found file LUAVERSIONS\\CURRENT\\LUA\\AI\\V2_BESTAI_TACTICAL.LUA in X"
        ]
        for ts, name in timed_tags:
            lines.append(f"[0x000001d4]:{ts}|  Found file AI/V2_TEST2_{name}.lua in X")
            lines.append(f"[0x000001d4]:{ts}|  Found file AI/V2_TEST2_{name}_ack.lua in X")
        (log_dir / "Mod_Log_16000.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
        (log_dir / "InstanceLog_16000.txt").write_text(
            "[0x000001d4]:12-25-2026 12:03:00,000|  Battle tick\n", encoding="utf-8"
        )
        (log_dir / "InstanceLog_Damage_16000.txt").write_text(dmg_text, encoding="utf-8")
        return root

    @staticmethod
    def _stage2_dmg_series(attacker_type: str, start_sec: int = 51) -> str:
        mins_per_hour = 60
        return (
            "\n".join(
                _dmg_block(
                    f"12-25-2026 12:{(start_sec + i) // mins_per_hour:02d}:{(start_sec + i) % mins_per_hour:02d},100",
                    (500 + i, attacker_type),
                    (800 + i, "UNIT_INF_BRITISH_00"),
                    (6.0, 2.0, 4.0),
                    "HUMANPLAYER",
                )
                for i in range(12)
            )
            + "\n"
        )

    @staticmethod
    def _stage2_base_tags() -> list[tuple[str, str]]:
        return [
            ("12-25-2026 12:00:01,000", "atk_delegate_ok"),
            ("12-25-2026 12:00:02,000", "atk_mode_on"),
            ("12-25-2026 12:00:10,000", "atk_axis_picked"),
            ("12-25-2026 12:00:10,001", "ax_x_p06"),
            ("12-25-2026 12:00:10,002", "ax_y_m02"),
            ("12-25-2026 12:00:12,000", "in_see_y"),
            ("12-25-2026 12:00:14,500", "atk_prep_fired"),
            ("12-25-2026 12:00:16,000", "atk_wave_launched"),
            ("12-25-2026 12:00:18,000", "atk_wave_moving"),
            ("12-25-2026 12:00:20,000", "t020_e1"),
            ("12-25-2026 12:00:20,000", "t020_c4"),
            ("12-25-2026 12:00:20,000", "hp_raw"),
        ]

    @staticmethod
    def _stage2_arrival_tags() -> list[tuple[str, str]]:
        return [
            ("12-25-2026 12:00:50,000", "atk_wave_arrived"),
            ("12-25-2026 12:00:50,001", "vg_x_p06"),
            ("12-25-2026 12:00:50,002", "vg_y_m02"),
        ]

    def test_stage2_auto_detect_timing_window_and_fallback_rejection(self):
        inf_contact = self._stage2_dmg_series("UNIT_INF_GERMAN_00")
        base = self._stage2_base_tags()
        arrival = self._stage2_arrival_tags()
        # Clean Stage 2 PASS with 35.5s prep->arrival, >=10 post-arrival AI hits, and chronological coord replan.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage2(
                Path(tmp),
                [
                    *base,
                    ("12-25-2026 12:00:25,000", "ax_x_m04"),
                    ("12-25-2026 12:00:25,001", "ax_y_m04"),
                    ("12-25-2026 12:00:50,000", "atk_wave_arrived"),
                    ("12-25-2026 12:00:50,001", "vg_x_m04"),
                    ("12-25-2026 12:00:50,002", "vg_y_m04"),
                ],
                dmg_text=inf_contact,
            )
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = grade_ai_run.main([str(ev)])
            self.assertEqual(rc, 0)
            out = buf.getvalue()
            self.assertIn("VERDICT: PASS (mode=stage2)", out)
            self.assertIn("Prep->arrival timing: 35.500s", out)
            self.assertIn("ai_infantry_hits=12", out)
            self.assertIn("post_arrival_hits=12 (UNIT_INF_BRITISH_00=12)", out)
            self.assertIn("Axis coords:         (~-4000, ~-4000), Vanguard@arrival: (~-4000, ~-4000)", out)

        # Prep->arrival > 120s fails the Stage 2 timing gate.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage2(
                Path(tmp),
                [
                    *base,
                    ("12-25-2026 12:02:20,000", "atk_wave_arrived"),
                    ("12-25-2026 12:02:20,001", "vg_x_p06"),
                    ("12-25-2026 12:02:20,002", "vg_y_m02"),
                ],
                dmg_text=self._stage2_dmg_series("UNIT_INF_GERMAN_00", start_sec=145),
            )
            report = grade_ai_run.grade_stage2(ev)
            self.assertEqual(report.verdict, "FAIL (stage2)")
            self.assertTrue(any("prep_to_arrival_out_of_window" in r for r in report.reasons))

        # atk_fallback is rejected as a fault receipt.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage2(
                Path(tmp),
                [*base, *arrival, ("12-25-2026 12:00:52,000", "atk_fallback")],
                dmg_text=inf_contact,
            )
            report = grade_ai_run.grade_stage2(ev)
            self.assertEqual(report.verdict, "FAIL (stage2)")
            self.assertIn("atk_fallback", report.mod_log.faults)

    def test_stage2_contact_hardpoints_post_arrival_and_coord_gates(self):
        base = self._stage2_base_tags()
        arrival = self._stage2_arrival_tags()
        sec_per_min = 60
        learned_owner_lines = [
            _dmg_block(
                "12-25-2026 12:00:51,000",
                (500, "UNIT_INF_GERMAN_00"),
                (9900, "MK4_TANK_MG_HARDPOINT_UNIT"),
                (100.0, 2.0, 98.0),
                "HUMANPLAYER",
            )
        ]
        for i in range(11):
            m, s = divmod(52 + i, sec_per_min)
            ts = f"12-25-2026 12:{m:02d}:{s:02d},100"
            learned_owner_lines.extend(
                [
                    _dmg_line(
                        ts,
                        (501 + i, "UNIT_INF_GERMAN_00"),
                        (9900, "MK4_TANK_MG_HARDPOINT_UNIT"),
                        "target health before damage calculations: 98.000000",
                    ),
                    _dmg_line(
                        ts,
                        (501 + i, "UNIT_INF_GERMAN_00"),
                        (9900, "MK4_TANK_MG_HARDPOINT_UNIT"),
                        "Final damage amount: 2.000000",
                    ),
                    _dmg_line(
                        ts,
                        (501 + i, "UNIT_INF_GERMAN_00"),
                        (9900, "MK4_TANK_MG_HARDPOINT_UNIT"),
                        "target health after damage calculations: 96.000000",
                    ),
                ]
            )
        contact_cases = [
            (self._stage2_dmg_series("SturmpanzerwagenA7V_Cannon_Hardpoint_Unit"), "PASS", 12, 12),
            (self._stage2_dmg_series("MK4_FEMALE_GERMAN_SIDE_MG_HARDPOINT_UNIT"), "PASS", 12, 12),
            ("\n".join(learned_owner_lines) + "\n", "PASS", 12, 12),
            (self._stage2_dmg_series("UNIT_INF_GERMAN_00", start_sec=30), "FAIL (stage2)", 12, 0),
            ("", "FAIL (stage2)", 0, 0),
            (self._stage2_dmg_series("TURRET_MORTAR_CONCRETE_GERMAN"), "FAIL (stage2)", 0, 0),
        ]
        for dmg_case, expect_verdict, expect_total, expect_post in contact_cases:
            with tempfile.TemporaryDirectory() as tmp:
                ev = self._write_stage2(Path(tmp), [*base, *arrival], dmg_text=dmg_case)
                report = grade_ai_run.grade_stage2(ev)
                self.assertEqual(report.verdict, expect_verdict)
                self.assertEqual(report.damage.ai_infantry_hits_on_human, expect_total)
                self.assertEqual(report.damage.ai_infantry_hits_after_arrival, expect_post)
                if expect_post == 0:
                    self.assertTrue(any(r.startswith("missing_post_arrival_contact(") for r in report.reasons))

        # Missing ax/vg coord receipts (P221b regression), (0,0) phantom axis without post-arrival contact,
        # and vanguard stuck far from axis all FAIL.
        inf_contact = self._stage2_dmg_series("UNIT_INF_GERMAN_00")
        no_coord_base = [pair for pair in base if not pair[1].startswith("ax_")]
        coord_fail_cases = [
            ([*no_coord_base, ("12-25-2026 12:00:50,000", "atk_wave_arrived")], inf_contact, "missing_coord_receipts"),
            (
                [
                    *no_coord_base,
                    ("12-25-2026 12:00:10,001", "ax_x_p00"),
                    ("12-25-2026 12:00:10,002", "ax_y_p00"),
                    ("12-25-2026 12:00:50,000", "atk_wave_arrived"),
                    ("12-25-2026 12:00:50,001", "vg_x_p00"),
                    ("12-25-2026 12:00:50,002", "vg_y_p00"),
                ],
                "",
                "zero_origin_axis",
            ),
            (
                [
                    *base,
                    ("12-25-2026 12:00:50,000", "atk_wave_arrived"),
                    ("12-25-2026 12:00:50,001", "vg_x_m06"),
                    ("12-25-2026 12:00:50,002", "vg_y_p06"),
                ],
                inf_contact,
                "vanguard_far_from_axis",
            ),
        ]
        for tags, dmg_text, expect_reason in coord_fail_cases:
            with tempfile.TemporaryDirectory() as tmp:
                ev = self._write_stage2(Path(tmp), tags, dmg_text=dmg_text)
                report = grade_ai_run.grade_stage2(ev)
                self.assertEqual(report.verdict, "FAIL (stage2)")
                self.assertTrue(any(r.startswith(expect_reason) for r in report.reasons), report.reasons)

    def test_stage2_single_axis_replan_center_map_objective_and_missing_arrival(self):
        base = self._stage2_base_tags()
        inf_contact = self._stage2_dmg_series("UNIT_INF_GERMAN_00")
        # Single-axis replan (x shifts from +6000 to -4000 while y stays -2000 so ax_y_m02 is not re-emitted):
        # retained y preserves (-4000, -2000) so vanguard (-4000, -2000) passes cleanly.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage2(
                Path(tmp),
                [
                    *base,
                    ("12-25-2026 12:00:25,000", "ax_x_m04"),
                    ("12-25-2026 12:00:50,000", "atk_wave_arrived"),
                    ("12-25-2026 12:00:50,001", "vg_x_m04"),
                    ("12-25-2026 12:00:50,002", "vg_y_m02"),
                ],
                dmg_text=inf_contact,
            )
            report = grade_ai_run.grade_stage2(ev)
            self.assertEqual(report.verdict, "PASS")
            self.assertIn("Axis coords:         (~-4000, ~-2000)", grade_ai_run.format_report(report))

        # Legitimate center-map objective in [-1000, +1000)^2 with matching vanguard and post-arrival combat PASSES.
        no_coord_base = [pair for pair in base if not pair[1].startswith("ax_")]
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage2(
                Path(tmp),
                [
                    *no_coord_base,
                    ("12-25-2026 12:00:10,001", "ax_x_p00"),
                    ("12-25-2026 12:00:10,002", "ax_y_p00"),
                    ("12-25-2026 12:00:50,000", "atk_wave_arrived"),
                    ("12-25-2026 12:00:50,001", "vg_x_p00"),
                    ("12-25-2026 12:00:50,002", "vg_y_p00"),
                ],
                dmg_text=inf_contact,
            )
            self.assertEqual(grade_ai_run.grade_stage2(ev).verdict, "PASS")

        # Proximity boundary around STAGE2_MAX_AXIS_VANGUARD_DIST (4250u): 4000u PASSES, 4472u FAILS,
        # and a (0,0) axis with combat hits but a far vanguard (6000u) FAILS with zero_origin_axis.
        boundary_cases = [
            (
                [
                    *base,
                    ("12-25-2026 12:00:50,000", "atk_wave_arrived"),
                    ("12-25-2026 12:00:50,001", "vg_x_p02"),
                    ("12-25-2026 12:00:50,002", "vg_y_m02"),
                ],
                "PASS",
                None,
            ),
            (
                [
                    *base,
                    ("12-25-2026 12:00:50,000", "atk_wave_arrived"),
                    ("12-25-2026 12:00:50,001", "vg_x_p02"),
                    ("12-25-2026 12:00:50,002", "vg_y_p00"),
                ],
                "FAIL (stage2)",
                "vanguard_far_from_axis",
            ),
            (
                [
                    *no_coord_base,
                    ("12-25-2026 12:00:10,001", "ax_x_p00"),
                    ("12-25-2026 12:00:10,002", "ax_y_p00"),
                    ("12-25-2026 12:00:50,000", "atk_wave_arrived"),
                    ("12-25-2026 12:00:50,001", "vg_x_p06"),
                    ("12-25-2026 12:00:50,002", "vg_y_p00"),
                ],
                "FAIL (stage2)",
                "zero_origin_axis",
            ),
        ]
        for tags, expect_verdict, expect_reason in boundary_cases:
            with tempfile.TemporaryDirectory() as tmp:
                ev = self._write_stage2(Path(tmp), tags, dmg_text=inf_contact)
                report = grade_ai_run.grade_stage2(ev)
                self.assertEqual(report.verdict, expect_verdict)
                if expect_reason is not None:
                    self.assertTrue(any(r.startswith(expect_reason) for r in report.reasons), report.reasons)

        # Missing atk_wave_arrived reports 0 post-arrival hits even when earlier combat hits occurred.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage2(Path(tmp), base, dmg_text=inf_contact)
            report = grade_ai_run.grade_stage2(ev)
            self.assertEqual(report.verdict, "FAIL (stage2)")
            self.assertIn("missing_atk_wave_arrived", report.reasons)
            self.assertEqual(report.damage.ai_infantry_hits_on_human, 12)
            self.assertEqual(report.damage.ai_infantry_hits_after_arrival, 0)

    def test_stage2_campaign_aiplayer_owner_and_zero_infantry_contact(self):
        # Campaign battles log `Avatar (AIPLAYER)` instead of `Avatar (TEXT_AI_NAME_*)`: French rifle kills on
        # German AIPLAYER infantry MUST count as AI losses (not human losses / AI infantry contact).
        base = [
            *self._stage2_base_tags(),
            ("12-25-2026 12:00:50,000", "atk_wave_arrived"),
            ("12-25-2026 12:00:50,001", "vg_x_p06"),
            ("12-25-2026 12:00:50,002", "vg_y_m02"),
        ]
        blocks = [
            _dmg_block(
                f"12-25-2026 12:00:{51 + i:02d},000",
                (200 + i, "UNIT_INF_FRENCH_00"),
                (300 + i, "UNIT_INF_GERMAN_00"),
                (5.0, 5.0, 0.0),
                "AIPLAYER",
            )
            for i in range(6)
        ]
        blocks.append(
            _dmg_block(
                "12-25-2026 12:01:02,000",
                (400, "SPELL_LIGHT_ARTILLERY_SUPPRESSION_EXPLOSION"),
                (201, "UNIT_INF_FRENCH_00"),
                (5.0, 2.5, 2.5),
                "LOCALPLAYER",
            )
        )
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage2(Path(tmp), base, dmg_text="\n".join(blocks) + "\n")
            report = grade_ai_run.grade_stage2(ev)
            self.assertEqual(report.verdict, "FAIL (stage2)")
            self.assertEqual(report.damage.ai_owners, ["AIPLAYER"])
            self.assertEqual(report.damage.ai_unit_hits, 6)
            self.assertEqual(report.damage.ai_unit_kills, 6)
            self.assertEqual(report.damage.human_unit_hits, 1)
            self.assertEqual(report.damage.ai_infantry_hits_on_human, 0)
            self.assertEqual(report.damage.ai_rifle_hits_on_human, 0)
            self.assertIn("missing_post_arrival_contact(hits=0,total=0)", report.reasons)

        # Tank MG hardpoints count in ai_infantry_hits_on_human (mobile combat) while ai_rifle_hits_on_human stays 0.
        tank_only = _dmg_block(
            "12-25-2026 12:00:55,000",
            (500, "MK4_FEMALE_GERMAN_SIDE_MG_HARDPOINT_UNIT"),
            (201, "UNIT_INF_BRITISH_00"),
            (4.0, 0.4, 3.6),
            "LOCALPLAYER",
        )
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage2(Path(tmp), base, dmg_text=tank_only + "\n")
            report = grade_ai_run.grade_stage2(ev)
            self.assertEqual(report.damage.ai_infantry_hits_on_human, 1)
            self.assertEqual(report.damage.ai_rifle_hits_on_human, 0)
            self.assertIn("ai_rifle_hits=0", grade_ai_run.format_report(report))

    def test_stage2_ignores_clickscript_and_allows_called_off_rebuild_window(self):
        # Stock Skirmish ClickScript map-load lines are NOT Lua errors, and an intervening atk_called_off
        # switches to the bounded 0..240s post-call-off arrival window (Wave 1 call-off -> HOLD_REBUILD -> Wave 2).
        tags = [
            *self._stage2_base_tags(),
            ("12-25-2026 12:01:10,000", "atk_called_off"),
            ("12-25-2026 12:03:50,000", "atk_wave_arrived"),
            ("12-25-2026 12:03:50,001", "vg_x_p06"),
            ("12-25-2026 12:03:50,002", "vg_y_m02"),
        ]
        inf_contact = self._stage2_dmg_series("UNIT_INF_GERMAN_00", start_sec=235)
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage2(Path(tmp), tags, dmg_text=inf_contact)
            (ev / "log" / "InstanceLog_16000.txt").write_text(
                "[0x1]:12-25-2026 12:00:05,000|  ### ClickScript Error: failed to open source file: MAP.cls\n"
                "[0x1]:12-25-2026 12:05:00,000|  Battle tick\n",
                encoding="utf-8",
            )
            report = grade_ai_run.grade_stage2(ev)
            self.assertEqual(report.verdict, "PASS", report.reasons)
            self.assertEqual(report.mod_log.lua_errors, 0)
            self.assertEqual(report.prep_to_arrival_s, 215.5)
            self.assertEqual(report.post_calloff_arrival_s, 160.0)
            self.assertIn("post-call-off arrival 160.000s, window 0..240s", grade_ai_run.format_report(report))

        # Genuine standalone `Script error:` MUST still fail with lua_errors=1.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage2(Path(tmp), tags, dmg_text=inf_contact)
            (ev / "log" / "InstanceLog_16000.txt").write_text(
                "[0x1]:12-25-2026 12:00:05,000|  Script error: nil value in V2_BestAI_Tactical.lua\n"
                "[0x1]:12-25-2026 12:05:00,000|  Battle tick\n",
                encoding="utf-8",
            )
            report = grade_ai_run.grade_stage2(ev)
            self.assertEqual(report.verdict, "FAIL (stage2)")
            self.assertEqual(report.mod_log.lua_errors, 1)
            self.assertIn("lua_errors=1", report.reasons)

        # Excessive post-call-off stall (>240s after atk_called_off) MUST fail post_calloff_arrival_out_of_window.
        stall_tags = [
            *self._stage2_base_tags(),
            ("12-25-2026 12:01:00,000", "atk_called_off"),
            ("12-25-2026 12:05:30,000", "atk_wave_arrived"),
            ("12-25-2026 12:05:30,001", "vg_x_p06"),
            ("12-25-2026 12:05:30,002", "vg_y_m02"),
        ]
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage2(
                Path(tmp), stall_tags, dmg_text=self._stage2_dmg_series("UNIT_INF_GERMAN_00", start_sec=335)
            )
            (ev / "log" / "InstanceLog_16000.txt").write_text(
                "[0x1]:12-25-2026 12:06:30,000|  Battle tick\n", encoding="utf-8"
            )
            report = grade_ai_run.grade_stage2(ev)
            self.assertEqual(report.verdict, "FAIL (stage2)")
            self.assertIn("post_calloff_arrival_out_of_window(270.0s)", report.reasons)

        # atk_called_off AFTER atk_wave_arrived MUST NOT relax the 120s prep->arrival window.
        late_co_tags = [
            *self._stage2_base_tags(),
            ("12-25-2026 12:03:00,000", "atk_wave_arrived"),
            ("12-25-2026 12:03:00,001", "vg_x_p06"),
            ("12-25-2026 12:03:00,002", "vg_y_m02"),
            ("12-25-2026 12:03:20,000", "atk_called_off"),
        ]
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage2(
                Path(tmp), late_co_tags, dmg_text=self._stage2_dmg_series("UNIT_INF_GERMAN_00", start_sec=185)
            )
            (ev / "log" / "InstanceLog_16000.txt").write_text(
                "[0x1]:12-25-2026 12:04:30,000|  Battle tick\n", encoding="utf-8"
            )
            report = grade_ai_run.grade_stage2(ev)
            self.assertEqual(report.verdict, "FAIL (stage2)")
            self.assertIn("prep_to_arrival_out_of_window(165.5s)", report.reasons)

    @staticmethod
    def _write_stage6(root: Path, tags: list[str], *, error_line: str = "") -> Path:
        log_dir = root / "log"
        log_dir.mkdir(parents=True, exist_ok=True)
        lines = [
            "[0x1]:12-26-2026 03:00:00,000|  Found file LUAVERSIONS\\CURRENT\\LUA\\AI\\V2_BESTAI_STRATEGIC.LUA in X"
        ]
        for idx, name in enumerate(tags):
            ts = f"12-26-2026 03:00:{idx + 1:02d},000"
            lines.append(f"[0x1]:{ts}|  Found file AI/V2_TEST6_{name}.lua in X")
            lines.append(f"[0x1]:{ts}|  Found file AI/V2_TEST6_{name}_ack.lua in X")
        (log_dir / "Mod_Log_16000.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
        (log_dir / "InstanceErrorLog_16000.txt").write_text(error_line, encoding="utf-8")
        return root

    def test_stage6_auto_detect_pass_and_fault_rejection(self):
        base = [
            "strat_init",
            "strat_turn_1",
            "strat_floor_ok",
            "strat_atk_cap_ok",
            "strat_end_turn",
            "strat_built_depot",
            "strat_built_cap2",
            "strat_reload_ok",
        ]
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage6(Path(tmp), base)
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = grade_ai_run.main([str(ev)])
            self.assertEqual(rc, 0)
            out = buf.getvalue()
            self.assertIn("VERDICT: PASS (mode=stage6)", out)
            self.assertIn("strat_built_depot", out)
            self.assertIn("strat_reload_ok", out)

        # Overcap (>2 buildings/turn) or missing required receipt MUST FAIL stage6.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage6(Path(tmp), [*base, "strat_built_overcap"])
            report = grade_ai_run.grade_stage6(ev)
            self.assertEqual(report.verdict, "FAIL (stage6)")
            self.assertIn("strat_built_overcap", report.mod_log.faults)

        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage6(Path(tmp), ["strat_init", "strat_floor_ok"])
            report = grade_ai_run.grade_stage6(ev)
            self.assertEqual(report.verdict, "FAIL (stage6)")
            self.assertIn("missing_strat_turn_1", report.reasons)
            self.assertIn("missing_strat_atk_cap_ok", report.reasons)

        # Multi-boot Save & Reload without phase.log anchors on the campaign start (before reload),
        # retaining strat_init + Turn 1-2 faults/Lua errors AND post-reload strat_reload_ok.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage6(
                Path(tmp),
                [
                    "strat_init",
                    "strat_turn_1",
                    "strat_floor_ok",
                    "strat_atk_cap_ok",
                    "strat_built_depot",
                    "strat_built_cap2",
                    "strat_end_turn",
                ],
            )
            with (ev / "log" / "Mod_Log_16000.txt").open("a", encoding="utf-8") as handle:
                handle.write(
                    "[0x1]:12-26-2026 03:02:00,000|  "
                    "Found file LUAVERSIONS\\CURRENT\\LUA\\AI\\V2_BESTAI_STRATEGIC.LUA in X\n"
                    "[0x1]:12-26-2026 03:02:01,000|  Found file AI/V2_TEST6_strat_reload_ok.lua in X\n"
                    "[0x1]:12-26-2026 03:02:01,000|  Found file AI/V2_TEST6_strat_reload_ok_ack.lua in X\n"
                    "[0x1]:12-26-2026 03:02:02,000|  Found file AI/V2_TEST6_strat_turn_2.lua in X\n"
                    "[0x1]:12-26-2026 03:02:02,000|  Found file AI/V2_TEST6_strat_turn_2_ack.lua in X\n"
                )
            report = grade_ai_run.grade_stage6(ev)
            self.assertEqual(report.verdict, "PASS", report.reasons)
            self.assertIn("strat_init", report.sensing_receipts)
            self.assertIn("strat_reload_ok", report.sensing_receipts)
            self.assertIn("strat_turn_2", report.sensing_receipts)
            # Pre-reload Lua error on Turn 1 MUST NOT be dropped after reload.
            (ev / "log" / "InstanceErrorLog_16000.txt").write_text(
                "[0x1]:12-26-2026 03:00:30,000|  Lua error: turn 1 failure\n", encoding="utf-8"
            )
            err_report = grade_ai_run.grade_stage6(ev)
            self.assertEqual(err_report.verdict, "FAIL (stage6)")
            self.assertEqual(err_report.mod_log.lua_errors, 1)

        # P225a regression: zero Stage 6b structure builds MUST FAIL even when Stage 6a receipts pass.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage6(
                Path(tmp),
                [
                    "strat_init",
                    "strat_turn_1",
                    "strat_floor_ok",
                    "strat_atk_cap_ok",
                    "strat_reload_ok",
                    "strat_end_turn",
                ],
            )
            no_build = grade_ai_run.grade_stage6(ev)
            self.assertEqual(no_build.verdict, "FAIL (stage6)")
            self.assertIn("missing_strat_built", no_build.reasons)
            self.assertIn("missing_strat_built_cap2", no_build.reasons)

    def test_stage6_known_engine_bad_data_counted_and_printed(self):
        # Known stock engine 4294967295 StrategicStructureCategoryType BAD DATA assert is counted and printed,
        # not failed as a Lua error; any other BAD DATA line still fails.
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage6(
                Path(tmp),
                [
                    "strat_init",
                    "strat_turn_1",
                    "strat_floor_ok",
                    "strat_atk_cap_ok",
                    "strat_built_depot",
                    "strat_built_cap2",
                    "strat_end_turn",
                ],
            )
            (ev / "log" / "InstanceErrorLog_16000.txt").write_text(
                "[0x1]:12-26-2026 03:00:04,000|  *** BAD DATA ***\n"
                "[0x1]:12-26-2026 03:00:04,000|  Expr = Dbg_Print_Internal_And_Assert\n"
                "Problem = EnumConverterClass::Parse_Single_Enum_Value - "
                "Failed to find value 4294967295 in enum StrategicStructureCategoryType.\n",
                encoding="utf-8",
            )
            ok_rep = grade_ai_run.grade_stage6(ev)
            self.assertEqual(ok_rep.verdict, "PASS", ok_rep.reasons)
            self.assertEqual(ok_rep.mod_log.lua_errors, 0)
            self.assertEqual(ok_rep.mod_log.known_engine_bad_data, 1)
            self.assertIn("known engine BAD DATA: 1", grade_ai_run.format_report(ok_rep))
            with (ev / "log" / "InstanceErrorLog_16000.txt").open("a", encoding="utf-8") as fh:
                fh.write("[0x1]:12-26-2026 03:00:05,000|  *** BAD DATA ***\nProblem = Unexpected real error\n")
            fail_rep = grade_ai_run.grade_stage6(ev)
            self.assertEqual(fail_rep.verdict, "FAIL (stage6)")
            self.assertEqual(fail_rep.mod_log.lua_errors, 1)
            self.assertEqual(fail_rep.mod_log.known_engine_bad_data, 1)
            # Strictly 2-line lookahead: known Problem on the 3rd line after *** BAD DATA *** MUST NOT suppress it.
            (ev / "log" / "InstanceErrorLog_16000.txt").write_text(
                "[0x1]:12-26-2026 03:00:04,000|  *** BAD DATA ***\n"
                "[0x1]:12-26-2026 03:00:04,000|  Expr = OtherAssert\n"
                "[0x1]:12-26-2026 03:00:04,000|  Problem = Real unrelated problem\n"
                "Problem = EnumConverterClass::Parse_Single_Enum_Value - "
                "Failed to find value 4294967295 in enum StrategicStructureCategoryType.\n",
                encoding="utf-8",
            )
            strict_rep = grade_ai_run.grade_stage6(ev)
            self.assertEqual(strict_rep.verdict, "FAIL (stage6)")
            self.assertEqual(strict_rep.mod_log.lua_errors, 1)
            self.assertEqual(strict_rep.mod_log.known_engine_bad_data, 0)

    @staticmethod
    def _write_stage5(root: Path, tags: list[str], *, unpaired: list[str] = (), error_line: str = "") -> Path:
        log_dir = root / "log"
        log_dir.mkdir(parents=True, exist_ok=True)
        lines = [
            "[0x1]:12-26-2026 08:00:00,000|  Found file LUAVERSIONS\\CURRENT\\LUA\\AI\\V2_BESTAI_TACTICAL.LUA in X"
        ]
        for idx, name in enumerate(tags):
            ts = f"12-26-2026 08:00:{idx + 1:02d},000"
            lines.append(f"[0x1]:{ts}|  Found file AI/V2_TEST5_{name}.lua in X")
            lines.append(f"[0x1]:{ts}|  Found file AI/V2_TEST5_{name}_ack.lua in X")
        for idx, name in enumerate(unpaired):
            ts = f"12-26-2026 08:00:{len(tags) + idx + 1:02d},000"
            lines.append(f"[0x1]:{ts}|  Found file AI/V2_TEST5_{name}.lua in X")
        (log_dir / "Mod_Log_16000.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
        (log_dir / "InstanceErrorLog_16000.txt").write_text(error_line, encoding="utf-8")
        return root

    def test_stage5_auto_detect_pass_fault_unpaired_and_lua_error_rejection(self):
        required = [
            "siting_init",
            "siting_no_sup_ok",
            "siting_e1_zero_cost",
            "siting_e2_no_snap_ok",
            "siting_accept_90_ok",
            "siting_comm_ok",
            "siting_done",
        ]
        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage5(Path(tmp), required)
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = grade_ai_run.main([str(ev)])
            self.assertEqual(rc, 0)
            out = buf.getvalue()
            self.assertIn("VERDICT: PASS (mode=stage5)", out)
            self.assertIn("siting_e1_zero_cost", out)
            self.assertIn("siting_e2_no_snap_ok", out)

        for fault in ("siting_sup_fault", "siting_e1_cost_fault", "siting_snap_fault"):
            with tempfile.TemporaryDirectory() as tmp:
                ev = self._write_stage5(Path(tmp), [*required, fault])
                rep = grade_ai_run.grade_stage5(ev)
                self.assertEqual(rep.verdict, "FAIL (stage5)")
                self.assertIn(fault, rep.mod_log.faults)

        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage5(Path(tmp), required[:-1])
            rep = grade_ai_run.grade_stage5(ev)
            self.assertEqual(rep.verdict, "FAIL (stage5)")
            self.assertIn("missing_siting_done", rep.reasons)

        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage5(Path(tmp), required, unpaired=["siting_orphan"])
            rep = grade_ai_run.grade_stage5(ev)
            self.assertEqual(rep.verdict, "FAIL (stage5)")
            self.assertEqual(rep.mod_log.unpaired, ["siting_orphan"])

        with tempfile.TemporaryDirectory() as tmp:
            ev = self._write_stage5(
                Path(tmp),
                required,
                error_line="[0x1]:12-26-2026 08:00:05,000|  Lua error: siting nil index\n",
            )
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = grade_ai_run.main([str(ev), "--stage", "5"])
            self.assertEqual(rc, 1)
            self.assertIn("VERDICT: FAIL (stage5)", buf.getvalue())
            self.assertIn("lua_errors=1", buf.getvalue())


if __name__ == "__main__":
    unittest.main()
