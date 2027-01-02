"""Offline synthetic fixture unit tests for tools/engine/dllcheck.py (Steps 0-4)."""

from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from tools.engine import dllcheck

REV40 = "cfce8b7456bc8ca9340f6ad7b8f91e66326d979b"
UTC0 = "2026-12-22T12:00:00Z"
UTC1 = "2026-12-22T12:01:00Z"
UTC2 = "2026-12-22T12:02:00Z"
UTC3 = "2026-12-22T12:03:00Z"


def _write_common_engine_logs(
    ev_dir: Path,
    *,
    include_save: bool = True,
    incomplete_save: bool = False,
    server_crash: bool = False,
    include_tactical_battle: bool = False,
) -> None:
    logs = ev_dir / "log"
    logs.mkdir(parents=True, exist_ok=True)
    (ev_dir / "runner.log").write_text(
        f"{UTC0} start\n{UTC3} exit status=0\n",
        encoding="utf-8",
    )
    client_lines = [
        "[0x0001] 12-22-2026 12:00:05,000|Game started",
        "[0x0001] 12-22-2026 12:00:10,000|Main Menu Ready",
    ]
    if include_tactical_battle:
        client_lines.extend(
            [
                "[0x0001] 12-22-2026 12:00:15,000|LaunchGameManagerClass::Begin_Switch_Instance - "
                "InstanceName: FAR_STRATEGIC_CAMPAIGN_1916, SwitchInstanceState:1",
                "[0x0001] 12-22-2026 12:00:16,000|::: Loading map 'FAR_STRATEGIC_CAMPAIGN_1916.TED' :::",
                "[0x0001] 12-22-2026 12:00:17,000|BattleLoadDialogClass::Load_Battle -- Done!",
                "[0x0001] 12-22-2026 12:00:17,500|BattleLoadDialogClass::Deactivate -- LoadServiceState: 8",
                "[0x0001] 12-22-2026 12:01:00,500|LaunchGameManagerClass::Begin_Switch_Instance - "
                "InstanceName: V2_MAP, SwitchInstanceState:1",
                "[0x0001] 12-22-2026 12:01:01,000|::: Loading map 'V2_MAP.TED' :::",
                "[0x0001] 12-22-2026 12:01:02,000|BattleLoadDialogClass::Load_Battle -- Done!",
                "[0x0001] 12-22-2026 12:01:02,500|BattleLoadDialogClass::Deactivate -- LoadServiceState: 8",
                "[0x0001] 12-22-2026 12:01:50,500|LaunchGameManagerClass::Begin_Switch_Instance - "
                "InstanceName: FAR_STRATEGIC_CAMPAIGN_1916, SwitchInstanceState:1",
                "[0x0001] 12-22-2026 12:01:51,000|::: Loading map 'FAR_STRATEGIC_CAMPAIGN_1916.TED' :::",
                "[0x0001] 12-22-2026 12:01:52,000|BattleLoadDialogClass::Load_Battle -- Done!",
                "[0x0001] 12-22-2026 12:01:52,500|BattleLoadDialogClass::Deactivate -- LoadServiceState: 8",
            ]
        )
    if include_save:
        client_lines.append(
            "[0x0001] 12-22-2026 12:01:05,000|BaseMessage::write -- MessageID: IPCMsgID::IPC_SAVE_INSTANCE_MESSAGE"
        )
        if not incomplete_save:
            client_lines.append(
                "[0x0001] 12-22-2026 12:01:07,000|IPCMsgID::Dispatch -- Msg: IPCMsgID::IPC_INSTANCE_SAVED_MESSAGE"
            )
    client_lines.append("[0x0001] 12-22-2026 12:02:50,000|Main_Loop -- Falling out of Main_Loop")
    (logs / "LogFile_0.txt").write_text("\n".join(client_lines) + "\n", encoding="utf-8")

    server_lines = [
        "[0x0002] 12-22-2026 12:00:04,000|Begin instance of FAR_STRATEGIC_CAMPAIGN_1916 with ID 1 using port 16000",
    ]
    if include_tactical_battle:
        server_lines.extend(
            [
                "[0x0002] 12-22-2026 12:01:00,000|RegionManagerClass::Set_Current_Tactical_Region -- "
                "IsPlayerAttacking: 1, Region: STRATEGIC_REGION_32, Front: 0, Instance: V2_MAP, MarkerIndex: 0",
                "[0x0002] 12-22-2026 12:01:01,000|Begin instance of V2_MAP with ID 2 using port 16000",
                "[0x0002] 12-22-2026 12:01:01,500|Added player HUMAN to PlayerList. ID = 1",
                "[0x0002] 12-22-2026 12:01:02,000|Added player AIPLAYER to PlayerList. ID = 2",
                "[0x0002] 12-22-2026 12:01:02,500|FaradayCampaignPersistenceManagerClass::"
                "On_Player_Created_Or_Loaded -- Inst: V2_MAP, Player: HUMAN, Faction: 11, "
                "NewCampaign: 0, ResumingStrategicFromTactical: 0, In_Region: 1",
                "[0x0002] 12-22-2026 12:01:03,000|FaradayCampaignPersistenceManagerClass::"
                "On_Player_Created_Or_Loaded -- Inst: V2_MAP, Player: AIPLAYER, Faction: 12, "
                "NewCampaign: 0, ResumingStrategicFromTactical: 0, In_Region: 1",
                "[0x0002] 12-22-2026 12:01:04,000|Setting faction 11 pre battle available supply to 1125, "
                "global supply 1900, region 1500, corps 0, reserve 375",
                "[0x0002] 12-22-2026 12:01:04,001|Setting faction 12 pre battle available supply to 1050, "
                "global supply 2000, region 1425, corps 0, reserve 375",
                "[0x0002] 12-22-2026 12:01:05,000|Beginning game phase: GAME_PHASE_TACTICAL_BATTLE",
                "[0x0002] 12-22-2026 12:01:45,000|FaradayCampaignPersistenceManagerClass::Cache_Data -- "
                "Inst: V2_MAP, WasReset: 0, In_Region: 1",
                "[0x0002] 12-22-2026 12:01:46,000|NetworkEventBase::Send -- Event: "
                "SERVER_TO_CLIENT_STRATEGIC_REGION_COMBAT_FINISHED",
                "[0x0002] 12-22-2026 12:01:47,000|Post tactical - taken id 32, attacking id 32, "
                "player id 1, enemy id 2",
                "[0x0002] 12-22-2026 12:01:50,000|Begin instance of FAR_STRATEGIC_CAMPAIGN_1916 "
                "with ID 3 using port 16000",
                "[0x0002] 12-22-2026 12:01:51,000|TURN TRACKER - LOAD GAME ROUND, game round 18",
                "[0x0002] 12-22-2026 12:01:51,500|FaradayCampaignPersistenceManagerClass::"
                "On_Player_Created_Or_Loaded -- Inst: FAR_STRATEGIC_CAMPAIGN_1916, Player: HUMAN, Faction: 11, "
                "NewCampaign: 0, ResumingStrategicFromTactical: 1, In_Region: 1",
                "[0x0002] 12-22-2026 12:01:51,600|FaradayCampaignPersistenceManagerClass::"
                "On_Player_Created_Or_Loaded -- Inst: FAR_STRATEGIC_CAMPAIGN_1916, Player: AIPLAYER, Faction: 12, "
                "NewCampaign: 0, ResumingStrategicFromTactical: 1, In_Region: 1",
            ]
        )
    server_lines.append("[0x0002] 12-22-2026 12:02:51,000|Server shutdown complete")
    (logs / "InstanceLog_16000.txt").write_text("\n".join(server_lines) + "\n", encoding="utf-8")
    (logs / "InstanceErrorLog_16000.txt").write_text("", encoding="utf-8")
    (logs / "CrashLog.txt").write_text(
        "[0x0002] 12-22-2026 12:01:30,000|Crash|EIP: 0x00001234\n" if server_crash else "",
        encoding="utf-8",
    )
    launcher_lines = [
        "[0x0003] 12-22-2026 12:00:01,000|DebugProcess: InstanceServerG64.exe[1a4] Create Process: 1, processID: 420",
        "[0x0003] 12-22-2026 12:00:02,000|DebugProcess: InstanceServerG64.exe[1a4] "
        "DebugProcessLauncherClass::Update_Version_From_Process -- Version: 1.0",
    ]
    if server_crash:
        launcher_lines.append(
            "[0x0003] 12-22-2026 12:01:30,000|DebugProcess: InstanceServerG64.exe[1a4] EXCEPTION_ACCESS_VIOLATION"
        )
        launcher_lines.append(
            "[0x0003] 12-22-2026 12:01:31,000|DebugProcess: InstanceServerG64.exe[1a4] has exited with code 1"
        )
    else:
        launcher_lines.append(
            "[0x0003] 12-22-2026 12:02:52,000|DebugProcess: ClientG64.exe[1a5] has exited with code 0 (0x0)"
        )
        launcher_lines.append(
            "[0x0003] 12-22-2026 12:02:52,500|DebugProcess: InstanceServerG64.exe[1a4] Terminating Process."
        )
        launcher_lines.append(
            "[0x0003] 12-22-2026 12:02:53,000|DebugProcess: InstanceServerG64.exe[1a4] has exited with code 0 (0x0)"
        )
        launcher_lines.append("[0x0003] 12-22-2026 12:02:54,000|ClientLauncher -- Exiting")
    (logs / "ClientLauncher_0.txt").write_text("\n".join(launcher_lines) + "\n", encoding="utf-8")


def _step0_log(*, host_abi: int = 1, module: int = 1, module_abi: int = 1) -> str:
    return (
        f"utc={UTC0} process=InstanceServerG64.exe pid=420 revision={REV40} build=17044257 "
        f"step=0 trigger=attach marker=1 path=1 match=1 pin_err=0\n"
        f"host=1 host_abi={host_abi} module={module} module_abi={module_abi} hooks=0 shutdown=1\n"
    )


def _step1_log() -> str:
    return (
        f"utc={UTC0} process=InstanceServerG64.exe pid=420 revision={REV40} build=17044257 "
        f"step=1 trigger=attach marker=1 path=1 match=1 pin_err=0\n"
        f"host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none mode=observe hooks=1 hook_err=none "
        f"armed=1 shutdown=0\n"
        f"utc={UTC1} event=observe seq=1 stage=launch caller_rva=0x1000 reverse=0 obj_id=10 front=0 "
        f"read=ok rida=32 region=32 faction=ALLIED cur_stars=4 max_stars=4 depth=1 "
        f"front_age=17 battle_count=0 marker=0 stock_map=V2_MAP stock_crc=0x12345678 "
        f"inst_valid=1 override=0\n"
    )


def _step2_log(*, depth: int = 2, override: int = 1) -> str:
    return (
        f"utc={UTC0} process=InstanceServerG64.exe pid=420 revision={REV40} build=17044257 "
        f"step=2 trigger=attach marker=1 path=1 match=1 pin_err=0\n"
        f"host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none table=1 table_err=none "
        f"entries=1 mode=swap hooks=1 hook_err=none armed=1 shutdown=0\n"
        f"utc={UTC1} event=swap seq=1 stage=launch caller_rva=0x1000 reverse=0 obj_id=10 front=0 "
        f"read=ok rida=32 region=32 faction=ALLIED cur_stars={5 - depth} max_stars=4 depth={depth} "
        f"front_age=17 battle_count=1 stock_marker=0 final_marker=0 stock_map=STOCK_MAP "
        f"stock_crc=0x12345678 inst_valid=1 chosen_map=V2_MAP chosen_crc=0x87654321 "
        f"override={override} reason=override_applied\n"
    )


def _step3_log(*, blacklist: int = 1, extra_lines: list[str] | None = None) -> str:
    lines = [
        f"utc={UTC0} process=InstanceServerG64.exe pid=420 revision={REV40} build=17044257 "
        f"step=3 trigger=attach marker=1 path=1 match=1 pin_err=0",
        "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none mode=bridge log_only=0 "
        "hooks=2 hook_err=none armed=1 shutdown=0",
        f"utc={UTC1} event=bridge_attach vm=1 blacklist={blacklist}",
        f"utc={UTC1} event=bridge_log vm=1 level=INFO msg=hello from lua",
    ]
    if extra_lines:
        lines.extend(extra_lines)
    return "\n".join(lines) + "\n"


def _step4_log(
    *,
    armed: int = 1,
    hooks: int | str | None = None,
    hook_err: str = "none",
    swap_spec: tuple[int, int, int] = (2, 1, 0),
    extra_lines: list[str] | None = None,
) -> str:
    swap_depth, swap_override, swap_reverse = swap_spec
    hook_count = (9 if armed else 0) if hooks is None else hooks
    lines = [
        f"utc={UTC0} process=InstanceServerG64.exe pid=420 revision={REV40} build=17044257 "
        f"step=4 trigger=attach marker=1 path=1 match=1 pin_err=0",
        f"host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none table=1 table_err=none "
        f"entries=1 mode=carryover log_only=0 hooks={hook_count} hook_err={hook_err} armed={armed} "
        f"shutdown={0 if armed else 1}",
    ]
    if armed:
        lines.extend(
            [
                f"utc={UTC1} event=bridge_attach vm=1 blacklist=1",
                f"utc={UTC1} event=swap seq=1 stage=launch caller_rva=0x1000 reverse={swap_reverse} obj_id=10 front=0 "
                f"read=ok rida=32 region=32 faction=ALLIED cur_stars={5 - swap_depth} max_stars=4 "
                f"depth={swap_depth} front_age=17 battle_count=1 stock_marker=0 final_marker=0 "
                f"stock_map=STOCK_MAP stock_crc=0x12345678 inst_valid=1 chosen_map=V2_MAP "
                f"chosen_crc=0x87654321 override={swap_override} reason=override_applied",
                f"utc={UTC2} event=df_load_save kind=tactical_return kv_cleared=0",
            ]
        )
    if extra_lines:
        lines.extend(extra_lines)
    return "\n".join(lines) + "\n"


class DllCheckTests(unittest.TestCase):
    """Verify dllcheck grading across Steps 0-4 pass, fail, and inconclusive fixtures."""

    def _grade(self, ev_dir: Path, step: int, expected_log_only: int | None = None) -> dllcheck.CheckReport:
        cfg = dllcheck.CheckConfig(step=step, expected_log_only=expected_log_only)
        return dllcheck.check_evidence_dir(ev_dir, cfg)

    def test_step0_and_step1_pass(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            ev0 = Path(tmp) / "P104"
            _write_common_engine_logs(ev0, include_save=False)
            (ev0 / "loader").mkdir(parents=True)
            (ev0 / "loader" / "step0-420.log").write_text(_step0_log(), encoding="utf-8")
            self.assertEqual(self._grade(ev0, step=0).verdict, "PASS")

            # Real probe.cpp host ABI mismatch logs host=1 host_abi=0 module=0 module_abi=0
            ev0_host_abi = Path(tmp) / "P104hostabi"
            _write_common_engine_logs(ev0_host_abi, include_save=False)
            (ev0_host_abi / "loader").mkdir(parents=True)
            (ev0_host_abi / "loader" / "step0-420.log").write_text(
                _step0_log(host_abi=0, module=0, module_abi=0), encoding="utf-8"
            )
            rep_host_abi = self._grade(ev0_host_abi, step=0)
            self.assertEqual(rep_host_abi.verdict, "FAIL")
            self.assertEqual(rep_host_abi.code, "ABI_MISMATCH")

            # Module ABI mismatch logs host=1 host_abi=1 module=1 module_abi=0
            ev0_mod_abi = Path(tmp) / "P104modabi"
            _write_common_engine_logs(ev0_mod_abi, include_save=False)
            (ev0_mod_abi / "loader").mkdir(parents=True)
            (ev0_mod_abi / "loader" / "step0-420.log").write_text(
                _step0_log(host_abi=1, module=1, module_abi=0), encoding="utf-8"
            )
            rep_mod_abi = self._grade(ev0_mod_abi, step=0)
            self.assertEqual(rep_mod_abi.verdict, "FAIL")
            self.assertEqual(rep_mod_abi.code, "ABI_MISMATCH")

            ev1 = Path(tmp) / "P105"
            _write_common_engine_logs(ev1, include_save=False, include_tactical_battle=True)
            (ev1 / "loader").mkdir(parents=True)
            (ev1 / "loader" / "step1-420.log").write_text(_step1_log(), encoding="utf-8")
            self.assertEqual(self._grade(ev1, step=1).verdict, "PASS")

    def test_step2_pass_and_depth_lt_1_override_fail(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            ok_dir = Path(tmp) / "P106ok"
            _write_common_engine_logs(ok_dir, include_save=False, include_tactical_battle=True)
            (ok_dir / "loader").mkdir(parents=True)
            (ok_dir / "loader" / "step2-420.log").write_text(_step2_log(depth=2, override=1), encoding="utf-8")
            self.assertEqual(self._grade(ok_dir, step=2).verdict, "PASS")

            ok_d1_dir = Path(tmp) / "P106ok_d1"
            _write_common_engine_logs(ok_d1_dir, include_save=False, include_tactical_battle=True)
            (ok_d1_dir / "loader").mkdir(parents=True)
            (ok_d1_dir / "loader" / "step2-420.log").write_text(_step2_log(depth=1, override=1), encoding="utf-8")
            self.assertEqual(self._grade(ok_d1_dir, step=2).verdict, "PASS")

            bad_dir = Path(tmp) / "P106bad"
            _write_common_engine_logs(bad_dir, include_save=False, include_tactical_battle=True)
            (bad_dir / "loader").mkdir(parents=True)
            (bad_dir / "loader" / "step2-420.log").write_text(_step2_log(depth=0, override=1), encoding="utf-8")
            bad = self._grade(bad_dir, step=2)
            self.assertEqual(bad.verdict, "FAIL")
            self.assertEqual(bad.code, "DEPTH_LT_1_OVERRIDDEN")

    def test_step3_pass_and_bridge_pcall_err_fails_hygiene(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            ok_dir = Path(tmp) / "P107ok"
            _write_common_engine_logs(ok_dir)
            (ok_dir / "loader").mkdir(parents=True)
            (ok_dir / "loader" / "step3-420.log").write_text(_step3_log(), encoding="utf-8")
            self.assertEqual(self._grade(ok_dir, step=3, expected_log_only=0).verdict, "PASS")

            err_dir = Path(tmp) / "P107err"
            _write_common_engine_logs(err_dir)
            (err_dir / "loader").mkdir(parents=True)
            pcall_line = f"utc={UTC2} event=bridge_pcall_err vm=1 err=attempt to call nil value"
            (err_dir / "loader" / "step3-420.log").write_text(_step3_log(extra_lines=[pcall_line]), encoding="utf-8")
            rep = self._grade(err_dir, step=3, expected_log_only=0)
            self.assertEqual(rep.verdict, "FAIL")
            self.assertEqual(rep.code, "HYGIENE_ERROR")

            save_dir = Path(tmp) / "P107save"
            _write_common_engine_logs(save_dir, incomplete_save=True)
            (save_dir / "loader").mkdir(parents=True)
            (save_dir / "loader" / "step3-420.log").write_text(_step3_log(), encoding="utf-8")
            rep_save = self._grade(save_dir, step=3, expected_log_only=0)
            self.assertEqual(rep_save.verdict, "FAIL")
            self.assertEqual(rep_save.code, "SAVE_INCOMPLETE")

    def test_step4_pass_error_events_and_illegal_swap(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            ok_dir = Path(tmp) / "P109ok"
            _write_common_engine_logs(ok_dir)
            (ok_dir / "loader").mkdir(parents=True)
            veto_lines = [
                f"utc={UTC1} event=df_veto_add dry_run=0 idx=0 x=100 y=200 r=150 mask=0x1800000 count=1",
                (
                    f"utc={UTC1} event=df_work_veto action=sell refused=1 dry_run=0 "
                    "obj_id=10 x=100 y=200 circle=0 cx=100 cy=200 r=150 mask=0x1800000 "
                    "bits=0x800000 by=sector caller_rva=0x1234"
                ),
                f"utc={UTC2} event=df_veto_clear dry_run=0 cleared=1",
            ]
            (ok_dir / "loader" / "step4-420.log").write_text(_step4_log(extra_lines=veto_lines), encoding="utf-8")
            self.assertEqual(self._grade(ok_dir, step=4, expected_log_only=0).verdict, "PASS")

            # Legacy schema-5 Step 4 logs (hooks=6) remain backward-compatible.
            ok_legacy = Path(tmp) / "P109ok6"
            _write_common_engine_logs(ok_legacy)
            (ok_legacy / "loader").mkdir(parents=True)
            (ok_legacy / "loader" / "step4-420.log").write_text(_step4_log(hooks=6), encoding="utf-8")
            self.assertEqual(self._grade(ok_legacy, step=4, expected_log_only=0).verdict, "PASS")

            for tag, line in (
                ("links", f"utc={UTC2} event=df_links_err obj_id=74 stage=peer_vtable err=9 pt=0 peer=30"),
                ("place", f"utc={UTC2} event=df_place_err owner_id=9 stage=type_lookup err=10"),
                ("veto", f"utc={UTC2} event=df_work_veto_err action=sell stage=pos caller_rva=0x1234"),
            ):
                err_dir = Path(tmp) / f"P109_{tag}"
                _write_common_engine_logs(err_dir)
                (err_dir / "loader").mkdir(parents=True)
                log_path = err_dir / "loader" / "step4-420.log"
                log_path.write_text(_step4_log(extra_lines=[line]), encoding="utf-8")
                if tag == "links":
                    parsed = dllcheck.parse_loader_file(log_path, "loader/step4-420.log")
                    self.assertEqual(parsed.error_events[0].fields.get("err"), "9")
                    self.assertEqual(parsed.error_events[0].fields.get("pt"), "0")
                    self.assertEqual(parsed.error_events[0].fields.get("peer"), "30")
                rep = self._grade(err_dir, step=4, expected_log_only=0)
                self.assertEqual(rep.verdict, "FAIL", f"{tag} should fail C5 hygiene")
                self.assertEqual(rep.code, "HYGIENE_ERROR")

            ok_d1_swap = Path(tmp) / "P109_ok_d1"
            _write_common_engine_logs(ok_d1_swap)
            (ok_d1_swap / "loader").mkdir(parents=True)
            (ok_d1_swap / "loader" / "step4-420.log").write_text(
                _step4_log(swap_spec=(1, 1, 0)),
                encoding="utf-8",
            )
            self.assertEqual(self._grade(ok_d1_swap, step=4, expected_log_only=0).verdict, "PASS")

            bad_swap = Path(tmp) / "P109_badswap"
            _write_common_engine_logs(bad_swap)
            (bad_swap / "loader").mkdir(parents=True)
            (bad_swap / "loader" / "step4-420.log").write_text(
                _step4_log(swap_spec=(0, 1, 0)),
                encoding="utf-8",
            )
            rep_swap = self._grade(bad_swap, step=4, expected_log_only=0)
            self.assertEqual(rep_swap.verdict, "FAIL")
            self.assertEqual(rep_swap.code, "DEPTH_LT_1_OVERRIDDEN")

            bad_rev = Path(tmp) / "P109_badrev"
            _write_common_engine_logs(bad_rev)
            (bad_rev / "loader").mkdir(parents=True)
            (bad_rev / "loader" / "step4-420.log").write_text(
                _step4_log(swap_spec=(2, 1, 1)),
                encoding="utf-8",
            )
            rep_rev = self._grade(bad_rev, step=4, expected_log_only=0)
            self.assertEqual(rep_rev.verdict, "FAIL")
            self.assertEqual(rep_rev.code, "REVERSE_CALL_OVERRIDDEN")

    def test_step4_remains_hook_count_validation(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            # Step 4 with optional server tank-wreck remains hook (hooks=10) passes cleanly.
            ok_remains = Path(tmp) / "P109ok10"
            _write_common_engine_logs(ok_remains)
            (ok_remains / "loader").mkdir(parents=True)
            remains_lines = [
                f"utc={UTC1} event=server_wreck_remains_hit active=1 orig=300.0 eff=-1.0 log_only=0",
            ]
            (ok_remains / "loader" / "step4-420.log").write_text(
                _step4_log(hooks=10, extra_lines=remains_lines),
                encoding="utf-8",
            )
            self.assertEqual(self._grade(ok_remains, step=4, expected_log_only=0).verdict, "PASS")

            # Unexpected or malformed Step 4 hook counts remain strictly rejected.
            for bad_hooks in (0, 7, 8, 11, "abc"):
                bad_dir = Path(tmp) / f"P109_hooks_{bad_hooks}"
                _write_common_engine_logs(bad_dir)
                (bad_dir / "loader").mkdir(parents=True)
                (bad_dir / "loader" / "step4-420.log").write_text(_step4_log(hooks=bad_hooks), encoding="utf-8")
                rep_bad = self._grade(bad_dir, step=4, expected_log_only=0)
                self.assertEqual(rep_bad.verdict, "FAIL", f"hooks={bad_hooks} must fail")
                self.assertEqual(rep_bad.code, "CARRYOVER_NOT_ARMED", f"hooks={bad_hooks} code")

    def test_step4_unarmed_and_table_load_failure(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            not_armed = Path(tmp) / "P109_unarmed"
            _write_common_engine_logs(not_armed)
            (not_armed / "loader").mkdir(parents=True)
            (not_armed / "loader" / "step4-420.log").write_text(
                _step4_log(armed=0, hook_err="api_prologue"),
                encoding="utf-8",
            )
            rep_unarmed = self._grade(not_armed, step=4, expected_log_only=0)
            self.assertEqual(rep_unarmed.verdict, "FAIL")
            self.assertEqual(rep_unarmed.code, "CARRYOVER_NOT_ARMED")

            # Step 4 map-table load failure (table=0 table_err=open, module=0) reports table_open
            bad_table = Path(tmp) / "P109_badtable"
            _write_common_engine_logs(bad_table)
            (bad_table / "loader").mkdir(parents=True)
            bad_table_log = (
                f"utc={UTC0} process=InstanceServerG64.exe pid=420 revision={REV40} build=17044257 "
                f"step=4 trigger=attach marker=1 path=1 match=1 pin_err=0\n"
                f"host=1 host_abi=1 module=0 module_abi=0 spec=1 spec_err=none table=0 table_err=open "
                f"entries=0 mode=carryover log_only=0 hooks=0 hook_err=skipped armed=0 shutdown=1\n"
            )
            (bad_table / "loader" / "step4-420.log").write_text(bad_table_log, encoding="utf-8")
            parsed_tbl = dllcheck.parse_loader_file(bad_table / "loader" / "step4-420.log", "loader/step4-420.log")
            self.assertEqual(parsed_tbl.module_refusals[0].fields.get("reason"), "table_open")
            rep_tbl = self._grade(bad_table, step=4, expected_log_only=0)
            self.assertEqual(rep_tbl.verdict, "FAIL")
            self.assertEqual(rep_tbl.code, "MODULE_REFUSED")
            self.assertEqual(next(c.reason_code for c in rep_tbl.criteria if c.code == "C2"), "MAP_TABLE_FAILED")

    def test_step4_crash_and_inconclusive_missing_logs(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            crash_dir = Path(tmp) / "P109crash"
            _write_common_engine_logs(crash_dir, server_crash=True)
            (crash_dir / "loader").mkdir(parents=True)
            (crash_dir / "loader" / "step4-420.log").write_text(_step4_log(), encoding="utf-8")
            rep_crash = self._grade(crash_dir, step=4, expected_log_only=0)
            self.assertEqual(rep_crash.verdict, "FAIL")
            self.assertEqual(rep_crash.code, "CRASH")

            empty_dir = Path(tmp) / "P109empty"
            empty_dir.mkdir(parents=True)
            (empty_dir / "loader").mkdir()
            (empty_dir / "loader" / "step4-420.log").write_text(_step4_log(), encoding="utf-8")
            rep_empty = self._grade(empty_dir, step=4, expected_log_only=0)
            self.assertEqual(rep_empty.verdict, "INCONCLUSIVE")

            srv_only = Path(tmp) / "P109srvonly"
            (srv_only / "log").mkdir(parents=True)
            (srv_only / "log" / "InstanceLog_16000.txt").write_text(
                "[0x0002] 12-22-2026 12:00:04,000|Begin instance of FAR_STRATEGIC_CAMPAIGN_1916 with ID 1\n",
                encoding="utf-8",
            )
            (srv_only / "loader").mkdir()
            (srv_only / "loader" / "step4-420.log").write_text(_step4_log(), encoding="utf-8")
            rep_srv = self._grade(srv_only, step=4, expected_log_only=0)
            self.assertEqual(rep_srv.verdict, "INCONCLUSIVE")
            self.assertEqual(rep_srv.code, "MISSING_ENGINE_LOGS")

    def test_step4_p324a_client_host_logs_pass(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            ev_dir = Path(tmp) / "P324a"
            _write_common_engine_logs(ev_dir)
            (ev_dir / "log" / "ClientLauncher_0.txt").write_text(
                "\n".join(
                    [
                        "[0x0170] 12-22-2026 12:00:00,500|DebugProcess: "
                        "ClientG64.exe[174] Create Process: 1, processID: 372",
                        "[0x01a0] 12-22-2026 12:00:01,000|DebugProcess: "
                        "InstanceServerG64.exe[1a4] Create Process: 1, processID: 420",
                        "[0x01a0] 12-22-2026 12:00:02,000|DebugProcess: InstanceServerG64.exe[1a4] "
                        "DebugProcessLauncherClass::Update_Version_From_Process -- Version: 1.0",
                        "[0x01a0] 12-22-2026 12:00:10,000|DebugProcess: "
                        "InstanceServerG64.exe[1a4] has exited with code 0 (0x0)",
                        "[0x0170] 12-22-2026 12:00:10,100|DebugProcess: "
                        "ClientG64.exe[174] has exited with code 0 (0x0)",
                        "[0x02b8] 12-22-2026 12:00:10,300|DebugProcess: "
                        "InstanceServerG64.exe[2c4] Create Process: 1, processID: 708",
                        "[0x02b4] 12-22-2026 12:00:10,400|DebugProcess: "
                        "ClientG64.exe[2bc] Create Process: 1, processID: 700",
                        "[0x02b4] 12-22-2026 12:02:52,000|DebugProcess: "
                        "ClientG64.exe[2bc] has exited with code 0 (0x0)",
                        "[0x02b8] 12-22-2026 12:02:52,500|DebugProcess: "
                        "InstanceServerG64.exe[2c4] Terminating Process.",
                        "[0x02b8] 12-22-2026 12:02:53,000|DebugProcess: "
                        "InstanceServerG64.exe[2c4] has exited with code 0 (0x0)",
                        "[0x0154] 12-22-2026 12:02:54,000|ClientLauncher -- Exiting",
                    ]
                )
                + "\n",
                encoding="utf-8",
            )
            loader = ev_dir / "loader"
            loader.mkdir(parents=True)
            (loader / "step4-420.log").write_text(_step4_log(hooks=10), encoding="utf-8")
            (loader / "step4-708.log").write_text(
                _step4_log(hooks=10).replace("pid=420", "pid=708"),
                encoding="utf-8",
            )
            (loader / "client-step4-372.log").write_text(
                "\n".join(
                    [
                        f"utc={UTC0} process=ClientG64.exe pid=372 revision={REV40} build=17044257 "
                        "step=4 trigger=attach marker=1 path=1 match=1 pin_err=0",
                        "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none "
                        "mode=client_host log_only=0 hooks=4 hook_err=none armed=1 shutdown=0",
                        f"utc={UTC0} event=client_module name=bridge enabled=1 armed=1 hooks=2 reason=ok",
                        f"utc={UTC0} event=client_module name=held_ground enabled=1 armed=1 hooks=2 reason=ok",
                        f"utc={UTC0} event=client_module name=scars enabled=0 armed=0 hooks=0 reason=disabled",
                        f"utc={UTC0} event=bridge_attach vm=1 mode=client_tgwv2 tgwv2=0 blacklist=1",
                    ]
                )
                + "\n",
                encoding="utf-8",
            )
            (loader / "client-step4-700.log").write_text(
                "\n".join(
                    [
                        f"utc={UTC1} process=ClientG64.exe pid=700 revision={REV40} build=17044257 "
                        "step=4 trigger=attach marker=1 path=1 match=1 pin_err=0",
                        "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none "
                        "mode=client_host log_only=0 hooks=4 hook_err=none armed=1 shutdown=0",
                        f"utc={UTC1} event=client_module name=bridge enabled=1 armed=1 hooks=2 reason=ok",
                        f"utc={UTC1} event=client_module name=held_ground enabled=1 armed=1 hooks=2 reason=ok",
                        f"utc={UTC1} event=client_module name=scars enabled=0 armed=0 hooks=0 reason=disabled",
                        f"utc={UTC1} event=bridge_attach vm=1 mode=client_tgwv2 tgwv2=0 blacklist=1",
                        f"utc={UTC1} event=hg_client_mask caller=grid orig=0x3 blocked=0x2 out=0x1 dry_run=0",
                        f"utc={UTC2} event=bridge_detach vm=1 calls=0",
                    ]
                )
                + "\n",
                encoding="utf-8",
            )
            rep = self._grade(ev_dir, step=4, expected_log_only=0)
            self.assertEqual(rep.verdict, "PASS")
            self.assertEqual(next(c.status for c in rep.criteria if c.code == "C1"), "PASS")

    def test_step4_client_host_strict_malformed_and_process_checks(self) -> None:
        def _client_log(
            *,
            pid: int = 372,
            process: str = "ClientG64.exe",
            mode: str = "client_host",
            extra: str = "",
        ) -> str:
            lines = [
                f"utc={UTC0} process={process} pid={pid} revision={REV40} build=17044257 "
                "step=4 trigger=attach marker=1 path=1 match=1 pin_err=0",
                f"host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none "
                f"mode={mode} log_only=0 hooks=4 hook_err=none armed=1 shutdown=0",
                f"utc={UTC0} event=client_module name=bridge enabled=1 armed=1 hooks=2 reason=ok",
            ]
            if extra:
                lines.append(extra)
            return "\n".join(lines) + "\n"

        def _make_dir(root: Path, name: str, cli_name: str, cli_text: str, *, include_srv: bool = True) -> Path:
            d = root / name
            _write_common_engine_logs(d)
            launcher = (d / "log" / "ClientLauncher_0.txt").read_text(encoding="utf-8")
            (d / "log" / "ClientLauncher_0.txt").write_text(
                "[0x0170] 12-22-2026 12:00:00,500|DebugProcess: ClientG64.exe[174] Create Process: 1, processID: 372\n"
                + launcher,
                encoding="utf-8",
            )
            (d / "loader").mkdir(parents=True)
            if include_srv:
                (d / "loader" / "step4-420.log").write_text(_step4_log(), encoding="utf-8")
            (d / "loader" / cli_name).write_text(cli_text, encoding="utf-8")
            return d

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for tag, cli_text in (
                ("unknown_event", _client_log(extra=f"utc={UTC1} event=unknown_bogus_event foo=1")),
                ("missing_key", _client_log(extra=f"utc={UTC1} event=client_module name=bridge enabled=1")),
                ("garbage_line", _client_log(extra="unformatted garbage line")),
                ("bad_mode", _client_log(mode="carryover")),
            ):
                rep = self._grade(_make_dir(root, tag, "client-step4-372.log", cli_text), step=4, expected_log_only=0)
                self.assertEqual(rep.verdict, "FAIL", tag)
                self.assertEqual(rep.code, "MALFORMED_LOADER_LOG", tag)

            wrong_proc = _make_dir(
                root, "wrong_proc", "client-step4-372.log", _client_log(process="InstanceServerG64.exe")
            )
            rep_wp = self._grade(wrong_proc, step=4, expected_log_only=0)
            self.assertEqual((rep_wp.verdict, rep_wp.code), ("FAIL", "WRONG_PROCESS"))

            wrong_pid = _make_dir(root, "wrong_pid", "client-step4-420.log", _client_log(pid=420))
            rep_pid = self._grade(wrong_pid, step=4, expected_log_only=0)
            self.assertEqual((rep_pid.verdict, rep_pid.code), ("FAIL", "WRONG_PROCESS"))

            gfx_fault = _make_dir(
                root,
                "gfx_fault",
                "client-step4-372.log",
                _client_log(extra=f"utc={UTC1} event=gfx_fault reason=device_removed hr=0x887a0005 fail_closed=1"),
            )
            rep_fault = self._grade(gfx_fault, step=4, expected_log_only=0)
            self.assertEqual((rep_fault.verdict, rep_fault.code), ("FAIL", "HYGIENE_ERROR"))

            cli_only = _make_dir(root, "cli_only", "client-step4-372.log", _client_log(), include_srv=False)
            rep_co = self._grade(cli_only, step=4, expected_log_only=0)
            self.assertEqual((rep_co.verdict, rep_co.code), ("FAIL", "LOADER_NOT_LOADED"))

            # Third launcher process PID must not pass as a client loader PID or inflate cli_count.
            third_dir = _make_dir(root, "third_proc", "client-step4-999.log", _client_log(pid=999))
            launcher_txt = (third_dir / "log" / "ClientLauncher_0.txt").read_text(encoding="utf-8")
            (third_dir / "log" / "ClientLauncher_0.txt").write_text(
                "[0x0190] 12-22-2026 12:00:00,600|DebugProcess: HelperTool.exe[194] Create Process: 1, processID: 999\n"
                + launcher_txt,
                encoding="utf-8",
            )
            rep_third = self._grade(third_dir, step=4, expected_log_only=0)
            self.assertEqual((rep_third.verdict, rep_third.code), ("FAIL", "WRONG_PROCESS"))

            # Unarmed / refused client host hooks (module=1, armed=0, hook_err!=none) must fail C1.
            unarmed_cli = _client_log().replace("hook_err=none armed=1", "hook_err=prologue armed=0")
            rep_unarmed = self._grade(
                _make_dir(root, "cli_unarmed", "client-step4-372.log", unarmed_cli),
                step=4,
                expected_log_only=0,
            )
            self.assertEqual((rep_unarmed.verdict, rep_unarmed.code), ("FAIL", "CLIENT_NOT_ARMED"))

            # Filename step mismatch (client-step3-372.log declaring step=4) must fail C1.
            rep_step_mm = self._grade(
                _make_dir(root, "cli_step_mismatch", "client-step3-372.log", _client_log()),
                step=4,
                expected_log_only=0,
            )
            self.assertEqual((rep_step_mm.verdict, rep_step_mm.code), ("FAIL", "STEP_MISMATCH"))


if __name__ == "__main__":
    unittest.main()
