#!/usr/bin/env python3
"""Offline read-only log checker for Deep Front DLL game runs (Steps 0-4).

Usage:
    python3 dllcheck.py <evidence-dir> --step {0,1,2,3,4} [--json] [--full-server-log]

Grades Petroglyph engine logs, run-window scoping, benign-error filtering, and
the Step 0-4 structured DLL loader/bridge/carry-over log contracts documented in
engine/README.md.

Exit codes:
    0  PASS          All log-verifiable criteria for the requested step passed
    1  FAIL          Decisive failure (exact reason code printed on verdict line)
    2  INCONCLUSIVE  Missing/incomplete logs or indeterminate launcher termination
"""

from __future__ import annotations

import argparse
import dataclasses
import datetime as dt
import json
import re
import shlex
import sys
from pathlib import Path
from typing import Any

# ---------------------------------------------------------------------------
# Constants & defaults
# ---------------------------------------------------------------------------

EXPECTED_BUILD_ID = "17044257"
EXPECTED_SERVER_EXE = "INSTANCESERVERG64.EXE"
EXPECTED_CLIENT_EXE = "CLIENTG64.EXE"
EXPECTED_CLIENT_HOST_MODE = "client_host"
EXPECTED_MODULE_NAME = "TGWV2_DEEPFRONT"
EXPECTED_BRIDGE_MODULE_NAME = "TGWV2_LUABRIDGE"
EXPECTED_CLIENT_MODULE_NAME = "TGWV2_CLIENTHOST"
EXPECTED_HOOK_ID = "region_get_instance_data"
EXPECTED_BRIDGE_HOOK_ID = "lua_bridge_hooks"
EXPECTED_CARRYOVER_HOOK_ID = "carryover_combined_hooks"
EXPECTED_CLIENT_HOOK_ID = "client_host_hooks"
EXPECTED_BRIDGE_HOOKS = 2
EXPECTED_CARRYOVER_HOOKS = 9
EXPECTED_CARRYOVER_HOOK_COUNTS = frozenset({6, 9, 10})

STEP_LOAD_ONLY = 0
STEP_WATCH_ONLY = 1
STEP_MAP_SWAP = 2
STEP_LUA_BRIDGE = 3
STEP_CARRYOVER = 4

EXIT_PASS = 0
EXIT_FAIL = 1
EXIT_INCONCLUSIVE = 2

WINDOW_START_SLACK_S = 10.0
WINDOW_END_SLACK_S = 5.0
RESTART_LOOKBACK_S = 60.0
HOOK_CORRELATION_AFTER_S = 5.0
LOAD_STATE_PRELOAD = 5
LOAD_STATE_DEACTIVATE = 7
LOAD_STATE_DONE = 8
MIN_PLAYERS_BOTH_SIDES = 2
MIN_STRATEGIC_LOADS_FOR_RETURN = 2
MAX_EVIDENCE_PER_CRITERION = 8
MAX_ERRORS_SHOWN = 5

FACTION_ALLIES_STRAT = 11
FACTION_CENTRAL_STRAT = 12
MAY1916_ATTACK_REGION = 19
MAY1916_FRONT_ID = 3
MAY1916_ATTACK_FEE = 100
MAY1916_ORIG_SUPPLY = 2000
MAY1916_REM_SUPPLY = 1900
MAY1916_PRE_SUPPLY = 1125
MAY1916_REGION_SUPPLY = 600
MAY1916_CORPS_SUPPLY = 900
MAY1916_RESERVE_SUPPLY = 375
MAY1916_ALLIES_GLOBAL = 1900
MAY1916_CENTRAL_GLOBAL = 2000

MIN_DRIVE_PREFIX_LEN = 2
NON_PLAYABLE_PLAYERS = frozenset({"ENVIRONMENTPLAYER", "OBSERVERPLAYER", "ENEMYPLAYER"})
W90_FORBIDDEN_FIELDS = frozenset({"crash_link", "minidump_path", "dump_path", "env", "token", "exe_path"})

# ---------------------------------------------------------------------------
# Compiled engine log regexes
# ---------------------------------------------------------------------------

TS_LINE_RE = re.compile(r"^\[0x[0-9a-fA-F]+\][: ](\d{2})-(\d{2})-(\d{4}) (\d{2}):(\d{2}):(\d{2}),(\d{3})\|(.*)$")

CRASH_LOG_RE = re.compile(r"\|Crash\||EIP:\s*0x[0-9a-fA-F]+|Hash:\s*0x[0-9a-fA-F]+", re.IGNORECASE)
LAUNCHER_EXCEPTION_RE = re.compile(
    r"EXCEPTION_ACCESS_VIOLATION|0xc0000005|"
    r"DebugProcessLauncherClass::Write_Dump|Exception\s*$",
    re.IGNORECASE,
)
LAUNCHER_NONZERO_EXIT_RE = re.compile(r"has exited with code\s+(?!0\b)(-?\d+)", re.IGNORECASE)
LAUNCHER_ZERO_EXIT_RE = re.compile(r"DebugProcess:\s*([^\[\s]+)\[[0-9a-fA-F]+\].*has exited with code 0 \(0x0\)", re.I)
LAUNCHER_CREATE_PROC_RE = re.compile(
    r"DebugProcess:\s*([^\[\s]+)\[[0-9a-fA-F]+\]\s+Create Process:\s*1,.*processID:\s*(\d+)",
    re.IGNORECASE,
)
LAUNCHER_VERSION_RE = re.compile(
    r"DebugProcess:\s*([^\[\s]+)\[[0-9a-fA-F]+\]\s+DebugProcessLauncherClass::Update_Version_From_Process\s+--\s+"
    r"Version:\s*(\S+)",
    re.IGNORECASE,
)
LAUNCHER_TERM_SERVER_RE = re.compile(
    r"DebugProcess:\s*InstanceServerG64\.exe\[[0-9a-fA-F]+\]\s+Terminating Process\.",
    re.IGNORECASE,
)
LAUNCHER_CMDLINE_RE = re.compile(r"Command line:\s*(.*)$", re.IGNORECASE)
LAUNCHER_UPLOAD_CONTACT_RE = re.compile(
    r"CrashUpload -- (?:Contacting crash reporting server|Sending crash report|\d+ sent\.)",
    re.IGNORECASE,
)
LAUNCHER_UPLOAD_BLOCKED_RE = re.compile(
    r"CrashUpload -- Failed to crack url|\(Disconnected\) Packaging report",
    re.IGNORECASE,
)

CLIENT_MAP_LOAD_RE = re.compile(r"::: Loading map '([^']+)' :::", re.IGNORECASE)
CLIENT_BEGIN_SWITCH_RE = re.compile(
    r"LaunchGameManagerClass::Begin_Switch_Instance - InstanceName:\s*([A-Za-z0-9_]+),\s*SwitchInstanceState:(\d+)"
)
CLIENT_LOAD_STATE_RE = re.compile(
    r"BattleLoadDialogClass::Load_Battle -- LoadServiceState:\s*(\d+),\s*TotalLoadingProgress:\s*([0-9.]+)"
)
CLIENT_DEACTIVATE_RE = re.compile(r"BattleLoadDialogClass::Deactivate -- LoadServiceState:\s*(\d+)")
CLIENT_LOAD_DONE_RE = re.compile(r"BattleLoadDialogClass::Load_Battle -- Done!")
CLIENT_MAIN_LOOP_EXIT_RE = re.compile(r"Main_Loop -- Falling out of Main_Loop")
CLIENT_SAVE_REQ_RE = re.compile(r"BaseMessage::write -- MessageID:\s*IPCMsgID::IPC_SAVE_INSTANCE_MESSAGE")
CLIENT_SAVE_DONE_RE = re.compile(r"IPCMsgID::Dispatch -- Msg:\s*IPCMsgID::IPC_INSTANCE_SAVED_MESSAGE")
CLIENT_LOAD_RESUME_RE = re.compile(r"Handling message from server:\s*SERVER_TO_CLIENT_RESUME_LOADED_SAVE_GAME")

SRV_BEGIN_INST_RE = re.compile(r"Begin instance of ([A-Za-z0-9_]+) with ID \d+ using port")
SRV_SET_REGION_RE = re.compile(
    r"RegionManagerClass::Set_Current_Tactical_Region -- IsPlayerAttacking:\s*(\d+),\s*"
    r"Region:\s*STRATEGIC_REGION_(\d+),\s*Front:\s*(\d+),\s*Instance:\s*([A-Za-z0-9_]+)"
    r"(?:,\s*MarkerIndex:\s*(-?\d+))?"
)
SRV_RESERVED_LOC_RE = re.compile(r"\^\^\^\^\^ Player (\d+) has reserved location (\d+)")
SRV_CACHE_DATA_RE = re.compile(
    r"FaradayCampaignPersistenceManagerClass::Cache_Data -- Inst:\s*([A-Za-z0-9_]+),\s*"
    r"WasReset:\s*(\d+),\s*In_Region:\s*(\d+)"
)
SRV_ATTACK_FEE_RE = re.compile(
    r"Deducting attack supply cost of (\d+)\.\s*Original supply (\d+),\s*remaining supply (\d+)"
)
SRV_ADDED_PLAYER_RE = re.compile(r"Added player (\S+) to PlayerList\. ID = (\d+)")
SRV_PLAYER_LOADED_RE = re.compile(
    r"FaradayCampaignPersistenceManagerClass::On_Player_Created_Or_Loaded -- "
    r"Inst:\s*([A-Za-z0-9_]+),\s*Player:\s*([^,]+),\s*Faction:\s*(\d+),\s*"
    r"NewCampaign:\s*(\d+),\s*ResumingStrategicFromTactical:\s*(\d+),\s*In_Region:\s*(\d+)"
)
SRV_PRE_SUPPLY_RE = re.compile(
    r"Setting faction (\d+) pre battle available supply to (\d+),\s*"
    r"global supply (\d+),\s*region (\d+),\s*corps (\d+),\s*reserve (\d+)"
)
SRV_LUA_SWITCH_RE = re.compile(r"LuaAPI_Switch_Instance -- Instance:\s*([A-Za-z0-9_]+)")
SRV_SEND_EVENT_RE = re.compile(r"NetworkEventBase::Send -- Event:\s*([A-Z0-9_]+)")
SRV_RECV_EVENT_RE = re.compile(r"ClientServerControlClass::Service -- Event:\s*([A-Z0-9_]+)")
SRV_GAME_PHASE_RE = re.compile(r"Beginning game phase:\s*([A-Z0-9_]+)")
SRV_DISCONNECT_RE = re.compile(
    r"InstanceClass::Disconnect_Connection -- Conn:\s*([^,]+),\s*Addr:\s*[^,]+,\s*"
    r"P:(\d+),\s*TO:(\d+),\s*U:(\d+),\s*F:(\d+)"
)
SRV_TURN_LOAD_RE = re.compile(r"TURN TRACKER - LOAD GAME ROUND,\s*game round (\d+)")
SRV_POST_TAC_RE = re.compile(
    r"Post tactical - taken id (-?\d+),\s*attacking id (\d+),\s*player id (\d+),\s*enemy id (\d+)"
)
SRV_SUPPLY_SPENT_RE = re.compile(r"Sending supply spent (\d+) for faction (\d+)")
SRV_INIT_NET_OBJ_RE = re.compile(r"NetworkObjectClass::Init_Network_Object -- NID: (\d+), Owner: (\d+), Type: (\S+)")

BENIGN_ERROR_PATTERNS = (
    re.compile(r"File open failed on 'DATA\\SCRIPTS\\[^']+\.clsym'", re.IGNORECASE),
    re.compile(r"File open failed on '\.\\Data\\Misc\\APFINFO\.xml'", re.IGNORECASE),
    re.compile(r"File open failed on '\.\\Data\\Art\\PostFxs\\PostFxSteps\\AddHDRIRT0\.xml'", re.IGNORECASE),
    re.compile(r"MultiplayerManagerClass::On_Team_Lobby_Created -- Team Lobby Create Failed, Error: 3"),
    re.compile(r"^ModuleList:"),
    re.compile(r"^\(ML:"),
)

# Stock non-fatal enum-conversion warnings seen identically in unmodded runs.
# Whitelisted strictly when tied to these exact enum warnings so real asserts always fail C5.
STOCK_BENIGN_ENUM_RE = re.compile(
    r"EnumConverterClass::Parse_Single_Enum_Value - Failed to find value 4294967295 "
    r"in enum (?:StrategicStructureCategoryType|FactionType|StrategicEventCompletionContextEnum)\."
)
STOCK_BENIGN_ENUM_REPEAT_RE = re.compile(r"^Assert:\s+Expr\s*=\s*Dbg_Print_Internal_And_Assert$")

SEVERE_CLIENT_ERROR_RE = re.compile(
    r"Lua Error|SCRIPT ERROR|SaveLoad|Assertion|Fatal|EXCEPTION_|Access Violation",
    re.IGNORECASE,
)

# ---------------------------------------------------------------------------
# Compiled DLL loader log & marker regexes (structured key=value formats)
# ---------------------------------------------------------------------------

PROTOTYPE_DLL_LINE_RE = re.compile(
    r"^(?P<utc>\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z)\s+"
    r"mono=(?P<mono>\d+)\s+"
    r"tid=(?P<tid>0x[0-9a-fA-F]+)\s+"
    r"run=(?P<run>\S+)\s+"
    r"module=(?P<module>\S+)\s+"
    r"level=(?P<level>[A-Z]+)\s+"
    r"event=(?P<event>[A-Z0-9_]+)"
    r"(?:\s+(?P<rest>.*))?$"
)

W90_KV_LINE_RE = re.compile(r"^(?P<utc>\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z)\s+(?P<rest>.+)$")

LOADER_FILENAME_PID_RE = re.compile(
    r"(?:^step(?P<step>[0-4])-(?P<spid>\d+)\.log$|^client-step(?P<cstep>[34])-(?P<cpid>\d+)\.log$|_pid(?P<ppid>\d+)\.log$)",
    re.I,
)
W90_RUN_ID_RE = re.compile(r"^P[1-9][0-9]*[a-z]?$")

ON_SCREEN_CHECKS_BY_STEP: dict[int, tuple[str, ...]] = {
    STEP_LOAD_ONLY: (
        "Runner restore guard: confirm post-run game directory SHA-256 manifest matches pre-run byte-for-byte.",
        "Visual sanity: game reached main menu / campaign screen normally with zero visual, UI, or audio glitches.",
        "Stock parity: no unintended behavior difference vs a stock run without the DLL staged.",
    ),
    STEP_WATCH_ONLY: (
        "Runner restore guard: confirm post-run game directory SHA-256 manifest matches pre-run byte-for-byte.",
        "Campaign setup: confirm expected region/stars on the strategic map match the loader's rida/region/stars.",
        "Stock parity: battle loaded stock terrain cleanly and behaved identically to a stock run.",
    ),
    STEP_MAP_SWAP: (
        "Runner restore guard: confirm post-run game directory SHA-256 manifest matches pre-run byte-for-byte.",
        "First-load UX: confirm single tactical loading screen (no double load or Battle A flash).",
        "Terrain rendering: confirm the chosen deeper map's terrain rendered cleanly (no black screen/glare).",
        "HUD & armies: confirm enemy German units/trenches are visibly present and HUD supply matches expectations.",
        "Debrief & strategic panels: confirm sensible debrief bill, interactive campaign panels, clean Exit.",
    ),
    STEP_LUA_BRIDGE: (
        "Runner restore guard: confirm post-run game directory SHA-256 manifest matches pre-run byte-for-byte.",
        "Campaign UI: confirm Save Game / Load Game dialogs and strategic map rendered normally with zero freeze.",
        "Owner saves untouched: confirm saves snapshot/restore restored the owner's save directory byte-for-byte.",
    ),
    STEP_CARRYOVER: (
        "Runner restore guard: confirm post-run game directory SHA-256 manifest matches pre-run byte-for-byte.",
        "Trench visuals: confirm carried-over Strip C works appear at exact locations with matching HP/damage.",
        "Isolation & return: confirm manual reload never applies stale RAM handoff and clean Exit restores all files.",
    ),
}


# ---------------------------------------------------------------------------
# Data structures
# ---------------------------------------------------------------------------


@dataclasses.dataclass(frozen=True)
class LogLine:
    """Single parsed line from an engine or loader log file."""

    file: str
    line_no: int
    ts: dt.datetime | None
    text: str

    def format_ref(self) -> str:
        """Render concise file:line | verbatim line citation."""
        return f"{self.file}:{self.line_no} | {self.text.strip()}"


@dataclasses.dataclass(frozen=True)
class RunWindow:
    """Time window bounding the active game session for appended server logs."""

    start: dt.datetime | None
    end: dt.datetime | None
    basis: str


@dataclasses.dataclass
class CriterionResult:
    """Evaluation outcome for one checker criterion."""

    code: str
    name: str
    status: str  # PASS | FAIL | INCONCLUSIVE | SKIP
    reason_code: str
    detail: str
    evidence: list[str] = dataclasses.field(default_factory=list)


@dataclasses.dataclass(frozen=True)
class SpawnedProcess:
    """Process launched by ClientLauncher_0.txt."""

    exe_name: str
    pid: int
    line: LogLine


@dataclasses.dataclass(frozen=True)
class VersionCheck:
    """Version query logged by ClientLauncher_0.txt (proves VERSION.dll forwarding)."""

    exe_name: str
    version: str
    line: LogLine


@dataclasses.dataclass
class LauncherInfo:
    """Parsed summary of ClientLauncher_0.txt."""

    present: bool = False
    command_lines: list[LogLine] = dataclasses.field(default_factory=list)
    crashserver_disabled: bool = False
    last_restart_ts: dt.datetime | None = None
    startup_ts: dt.datetime | None = None
    exiting_line: LogLine | None = None
    spawned_processes: list[SpawnedProcess] = dataclasses.field(default_factory=list)
    version_checks: list[VersionCheck] = dataclasses.field(default_factory=list)
    server_terminated_by_launcher: LogLine | None = None
    client_exit0_lines: list[LogLine] = dataclasses.field(default_factory=list)
    server_exit0_lines: list[LogLine] = dataclasses.field(default_factory=list)
    exception_lines: list[LogLine] = dataclasses.field(default_factory=list)
    nonzero_exit_lines: list[LogLine] = dataclasses.field(default_factory=list)
    upload_contact_lines: list[LogLine] = dataclasses.field(default_factory=list)
    upload_blocked_lines: list[LogLine] = dataclasses.field(default_factory=list)


@dataclasses.dataclass
class ClientPhase:
    """One client map loading phase in LogFile_0.txt."""

    kind: str  # strategic | tactical
    map_name: str
    start_line: LogLine
    max_load_state: int = -1
    deactivate_line: LogLine | None = None
    done_line: LogLine | None = None


@dataclasses.dataclass
class ClientTrace:
    """Parsed summary of LogFile_0.txt."""

    present: bool = False
    first_ts: dt.datetime | None = None
    last_ts: dt.datetime | None = None
    last_line: LogLine | None = None
    main_loop_exit: LogLine | None = None
    phases: list[ClientPhase] = dataclasses.field(default_factory=list)
    switch_instances: list[tuple[str, LogLine]] = dataclasses.field(default_factory=list)
    save_requests: list[LogLine] = dataclasses.field(default_factory=list)
    save_completions: list[LogLine] = dataclasses.field(default_factory=list)
    save_load_resumes: list[LogLine] = dataclasses.field(default_factory=list)


@dataclasses.dataclass
class PlayerLoadRecord:
    """Parsed On_Player_Created_Or_Loaded record."""

    line: LogLine
    instance: str
    player: str
    faction: int
    resuming_strategic: int
    in_region: int


@dataclasses.dataclass
class SupplyRecord:
    """Parsed pre-battle supply line."""

    line: LogLine
    faction: int
    available: int
    global_supply: int
    region_supply: int
    corps_supply: int
    reserve_supply: int


@dataclasses.dataclass
class CacheRecord:
    """Parsed Cache_Data line."""

    line: LogLine
    instance: str
    was_reset: int
    in_region: int


@dataclasses.dataclass
class InstanceSession:
    """All server events associated with one Begin instance block."""

    instance_name: str
    begin_line: LogLine
    is_strategic: bool
    set_region_line: LogLine | None = None
    set_region_info: tuple[int, int, int, str, int | None] | None = None
    reserved_locations: list[tuple[int, int, LogLine]] = dataclasses.field(default_factory=list)
    attack_fee_line: LogLine | None = None
    attack_fee_values: tuple[int, int, int] | None = None
    instance_loaded_line: LogLine | None = None
    added_players: list[tuple[str, int, LogLine]] = dataclasses.field(default_factory=list)
    assigning_random_team_lines: list[LogLine] = dataclasses.field(default_factory=list)
    player_loads: list[PlayerLoadRecord] = dataclasses.field(default_factory=list)
    supply_records: list[SupplyRecord] = dataclasses.field(default_factory=list)
    game_phases: list[tuple[str, LogLine]] = dataclasses.field(default_factory=list)
    lua_switches: list[tuple[str, LogLine]] = dataclasses.field(default_factory=list)
    fort_turret_lines: list[LogLine] = dataclasses.field(default_factory=list)
    exit_cache: CacheRecord | None = None


@dataclasses.dataclass
class ServerTrace:
    """Parsed summary of InstanceLog_16000.txt (scoped to run window)."""

    present: bool = False
    instances: list[InstanceSession] = dataclasses.field(default_factory=list)
    all_lua_switches: list[tuple[str, LogLine]] = dataclasses.field(default_factory=list)
    server_switch_sends: list[LogLine] = dataclasses.field(default_factory=list)
    tactical_caches: list[CacheRecord] = dataclasses.field(default_factory=list)
    return_turn_load: LogLine | None = None
    return_players: list[PlayerLoadRecord] = dataclasses.field(default_factory=list)
    return_post_tactical: tuple[int, int, int, int, LogLine] | None = None
    return_combat_finished: LogLine | None = None
    return_supply_spent: LogLine | None = None
    timeout_disconnects: list[LogLine] = dataclasses.field(default_factory=list)


@dataclasses.dataclass
class ErrorLogSummary:
    """Parsed summary of InstanceErrorLog_16000.txt and LogFileErrors_0.txt."""

    any_present: bool = False
    srv_errors: list[LogLine] = dataclasses.field(default_factory=list)
    cli_errors: list[LogLine] = dataclasses.field(default_factory=list)


@dataclasses.dataclass(frozen=True)
class LoaderEvent:
    """Single parsed event from a DLL loader log file."""

    line: LogLine
    event: str
    level: str
    module: str
    run_id: str | None
    fields: dict[str, str]
    fmt: str  # prototype | w90


@dataclasses.dataclass(frozen=True)
class HookCallRecord:
    """Parsed HOOK_CALL decision record from TGWV2_DeepFront."""

    event: LoaderEvent
    hook_id: str
    mode: str
    engine_read: str
    reverse_call: bool
    region: str
    depth: str
    faction: str
    stock_map: str
    chosen_map: str
    override: bool
    reason: str


@dataclasses.dataclass
class LoaderFileSummary:
    """Parsed summary of one loader log file."""

    path: Path
    rel_name: str
    filename_pid: int | None = None
    filename_step: int | None = None
    is_w90_step0_name: bool = False
    is_w90_step1_name: bool = False
    is_w90_step2_name: bool = False
    is_w90_step3_name: bool = False
    is_w90_step4_name: bool = False
    is_w90_client_name: bool = False
    armed_observer: bool = False
    log_only_declared: bool | None = None
    malformed_lines: list[LogLine] = dataclasses.field(default_factory=list)
    startup_events: list[LoaderEvent] = dataclasses.field(default_factory=list)
    process_name: str | None = None
    pid: int | None = None
    run_id: str | None = None
    step_declared: int | None = None
    target_build: str | None = None
    marker_source: str | None = None
    marker_events: list[LoaderEvent] = dataclasses.field(default_factory=list)
    fingerprint_events: list[LoaderEvent] = dataclasses.field(default_factory=list)
    fingerprint_matched: bool | None = None
    module_loads: list[LoaderEvent] = dataclasses.field(default_factory=list)
    module_refusals: list[LoaderEvent] = dataclasses.field(default_factory=list)
    abi_mismatch_events: list[LoaderEvent] = dataclasses.field(default_factory=list)
    proxy_forward_events: list[LoaderEvent] = dataclasses.field(default_factory=list)
    proxy_forward_failed: list[LoaderEvent] = dataclasses.field(default_factory=list)
    forwarded_calls_reported: int | None = None
    hooks_installed: list[LoaderEvent] = dataclasses.field(default_factory=list)
    hooks_refused: list[LoaderEvent] = dataclasses.field(default_factory=list)
    explicit_zero_hooks_events: list[LoaderEvent] = dataclasses.field(default_factory=list)
    map_table_loads: list[LoaderEvent] = dataclasses.field(default_factory=list)
    module_ready_events: list[LoaderEvent] = dataclasses.field(default_factory=list)
    hook_calls: list[HookCallRecord] = dataclasses.field(default_factory=list)
    bridge_attaches: list[LoaderEvent] = dataclasses.field(default_factory=list)
    bridge_detaches: list[LoaderEvent] = dataclasses.field(default_factory=list)
    bridge_localg_mts: list[LoaderEvent] = dataclasses.field(default_factory=list)
    bridge_logs: list[LoaderEvent] = dataclasses.field(default_factory=list)
    bridge_kvs: list[LoaderEvent] = dataclasses.field(default_factory=list)
    carryover_events: list[LoaderEvent] = dataclasses.field(default_factory=list)
    heartbeats: list[LoaderEvent] = dataclasses.field(default_factory=list)
    crash_events: list[LoaderEvent] = dataclasses.field(default_factory=list)
    error_events: list[LoaderEvent] = dataclasses.field(default_factory=list)
    shutdown_events: list[LoaderEvent] = dataclasses.field(default_factory=list)
    clean_shutdown_events: list[LoaderEvent] = dataclasses.field(default_factory=list)
    privacy_warnings: list[str] = dataclasses.field(default_factory=list)


@dataclasses.dataclass
class LoaderTrace:
    """Combined summary across all loader logs and dumps in <evidence>/loader/."""

    loader_dir: Path | None = None
    files: list[LoaderFileSummary] = dataclasses.field(default_factory=list)
    minidump_files: list[Path] = dataclasses.field(default_factory=list)
    marker_file_issues: list[str] = dataclasses.field(default_factory=list)
    marker_file_path: Path | None = None


@dataclasses.dataclass(frozen=True)
class CheckConfig:
    """Configuration options for one dllcheck.py invocation."""

    step: int
    full_server_log: bool = False
    loader_dir: Path | None = None
    expected_stock_map: str | None = None
    expected_chosen_map: str | None = None
    expected_chosen_ted: str | None = None
    expected_supply: int | None = None
    expected_supply_allies: int | None = None
    expected_supply_central: int | None = None
    expected_log_only: int | None = None
    require_save: bool = False
    require_bridge_logs: tuple[str, ...] = ()
    allow_launcher_terminate: bool = False


@dataclasses.dataclass
class RunBundle:
    """All parsed inputs for evaluating criteria."""

    evidence_dir: Path
    log_dir: Path
    cfg: CheckConfig
    window: RunWindow
    launcher: LauncherInfo
    client: ClientTrace
    server: ServerTrace
    errors: ErrorLogSummary
    crash_present: bool
    crash_in_win: list[LogLine]
    crash_out_win: list[LogLine]
    loader: LoaderTrace


@dataclasses.dataclass
class CheckReport:
    """Full structured output of dllcheck.py."""

    step: int
    evidence_dir: str
    log_dir: str
    loader_dir: str
    verdict: str  # PASS | FAIL | INCONCLUSIVE
    code: str
    summary: str
    window: RunWindow
    files_checked: list[str]
    criteria: list[CriterionResult]
    diagnostics: list[str]
    screen_checks: list[str]


# ---------------------------------------------------------------------------
# Timestamp, path & helper utilities
# ---------------------------------------------------------------------------


def parse_timestamp(line: str) -> tuple[dt.datetime | None, str]:
    """Parse Petroglyph engine log timestamp prefix (UTC) if present."""
    match = TS_LINE_RE.match(line)
    if not match:
        return None, line
    month, day, year, hour, minute, second, ms = (int(match.group(i)) for i in range(1, 8))
    return dt.datetime(year, month, day, hour, minute, second, ms * 1000), match.group(8)


def parse_utc_iso(utc_str: str) -> dt.datetime | None:
    """Parse ISO-8601 UTC timestamp string into naive UTC datetime (matching engine log tz)."""
    text = utc_str.strip()
    if not text.endswith("Z"):
        return None
    body = text[:-1]
    for fmt in ("%Y-%m-%dT%H:%M:%S.%f", "%Y-%m-%dT%H:%M:%S"):
        try:
            return dt.datetime.strptime(body, fmt)
        except ValueError:
            continue
    return None


def resolve_log_dir(evidence_dir: Path) -> Path:
    """Return <evidence_dir>/log if present, else <evidence_dir>."""
    candidate = evidence_dir / "log"
    if candidate.is_dir():
        return candidate
    return evidence_dir


def resolve_loader_dir(evidence_dir: Path, explicit: Path | None) -> tuple[Path | None, bool]:
    """Locate the loader log directory (<evidence>/loader/, sibling loader/, or fallback)."""
    if explicit is not None:
        return explicit, explicit.is_dir()
    direct = evidence_dir / "loader"
    if direct.is_dir():
        return direct, True
    if evidence_dir.name.lower() == "log" and (evidence_dir.parent / "loader").is_dir():
        return evidence_dir.parent / "loader", True
    if evidence_dir.is_dir():
        for child in evidence_dir.iterdir():
            if child.is_file() and LOADER_FILENAME_PID_RE.search(child.name):
                return evidence_dir, True
    return direct, False


def in_window(ts: dt.datetime | None, window: RunWindow) -> bool:
    """Return True if timestamp falls within the active run window."""
    if ts is None:
        return True
    if window.start is not None and ts < window.start:
        return False
    return not (window.end is not None and ts > window.end)


def fmt_ts(ts: dt.datetime | None) -> str:
    """Format timestamp cleanly for human/JSON output."""
    if ts is None:
        return "(open)"
    return ts.strftime("%Y-%m-%d %H:%M:%S.%f")[:-3]


def _add_evidence(items: list[str], line: LogLine | None) -> None:
    if line is not None and len(items) < MAX_EVIDENCE_PER_CRITERION:
        ref = line.format_ref()
        if ref not in items:
            items.append(ref)


def _truthy(value: str | None) -> bool:
    return (value or "").strip().lower() in ("yes", "true", "1", "ok", "matched", "passed")


def _falsy(value: str | None) -> bool:
    return (value or "").strip().lower() in ("no", "false", "0", "failed", "mismatch")


def _parse_int(value: str | None) -> int | None:
    if value is None:
        return None
    text = value.strip()
    if text and (text.isdigit() or (text.startswith("-") and text[1:].isdigit())):
        return int(text)
    return None


# ---------------------------------------------------------------------------
# Engine log parsers
# ---------------------------------------------------------------------------


def parse_launcher(log_dir: Path) -> LauncherInfo:
    """Parse ClientLauncher_0.txt for processes, version checks, exits, exceptions, and uploads."""
    info = LauncherInfo()
    path = log_dir / "ClientLauncher_0.txt"
    if not path.is_file():
        return info
    info.present = True
    with path.open(encoding="utf-8", errors="replace") as fh:
        for line_no, raw in enumerate(fh, 1):
            ts, body = parse_timestamp(raw.rstrip("\r\n"))
            ll = LogLine(path.name, line_no, ts, raw.rstrip("\r\n"))
            _ingest_launcher_line(info, ll, body)
    return info


def _ingest_launcher_line(info: LauncherInfo, ll: LogLine, body: str) -> None:
    if "ClientLauncher -- Startup" in body and info.startup_ts is None:
        info.startup_ts = ll.ts
    if "Client Restart Request -- Launching Client!" in body and ll.ts is not None:
        info.last_restart_ts = ll.ts
    cmd_match = LAUNCHER_CMDLINE_RE.search(body)
    if cmd_match:
        info.command_lines.append(ll)
        cmd_upper = cmd_match.group(1).upper()
        info.crashserver_disabled = info.crashserver_disabled or ("CRASHSERVER=DISABLED" in cmd_upper)
    if "ClientLauncher -- Exiting" in body:
        info.exiting_line = ll
    _ingest_launcher_proc_and_errors(info, ll, body)


def _ingest_launcher_proc_and_errors(info: LauncherInfo, ll: LogLine, body: str) -> None:
    proc_m = LAUNCHER_CREATE_PROC_RE.search(body)
    if proc_m:
        info.spawned_processes.append(SpawnedProcess(proc_m.group(1), int(proc_m.group(2)), ll))
    ver_m = LAUNCHER_VERSION_RE.search(body)
    if ver_m:
        info.version_checks.append(VersionCheck(ver_m.group(1), ver_m.group(2), ll))
    if LAUNCHER_TERM_SERVER_RE.search(body):
        info.server_terminated_by_launcher = ll
    z_m = LAUNCHER_ZERO_EXIT_RE.search(body)
    if z_m:
        if z_m.group(1).upper() == EXPECTED_SERVER_EXE:
            info.server_exit0_lines.append(ll)
        else:
            info.client_exit0_lines.append(ll)
    if LAUNCHER_EXCEPTION_RE.search(body):
        info.exception_lines.append(ll)
    if LAUNCHER_NONZERO_EXIT_RE.search(body):
        info.nonzero_exit_lines.append(ll)
    if LAUNCHER_UPLOAD_CONTACT_RE.search(body):
        info.upload_contact_lines.append(ll)
    if LAUNCHER_UPLOAD_BLOCKED_RE.search(body):
        info.upload_blocked_lines.append(ll)


def parse_crash_log(log_dir: Path, window: RunWindow) -> tuple[bool, list[LogLine], list[LogLine]]:
    """Parse CrashLog.txt into (present, in_window_crashes, out_of_window_crashes)."""
    path = log_dir / "CrashLog.txt"
    if not path.is_file():
        return False, [], []
    in_win: list[LogLine] = []
    out_win: list[LogLine] = []
    with path.open(encoding="utf-8", errors="replace") as fh:
        for line_no, raw in enumerate(fh, 1):
            stripped = raw.strip()
            if not stripped:
                continue
            ts, _ = parse_timestamp(stripped)
            ll = LogLine(path.name, line_no, ts, stripped)
            if CRASH_LOG_RE.search(stripped):
                (in_win if in_window(ts, window) else out_win).append(ll)
    return True, in_win, out_win


def parse_client_log(log_dir: Path) -> ClientTrace:
    """Parse LogFile_0.txt into ordered strategic/tactical loading phases."""
    trace = ClientTrace()
    path = log_dir / "LogFile_0.txt"
    if not path.is_file():
        return trace
    trace.present = True
    current_phase: ClientPhase | None = None

    with path.open(encoding="utf-8", errors="replace") as fh:
        for line_no, raw in enumerate(fh, 1):
            stripped = raw.rstrip("\r\n")
            if not stripped:
                continue
            ts, body = parse_timestamp(stripped)
            ll = LogLine(path.name, line_no, ts, stripped)
            if ts is not None:
                if trace.first_ts is None:
                    trace.first_ts = ts
                trace.last_ts = ts
            trace.last_line = ll
            current_phase = _ingest_client_line(trace, current_phase, ll, body)
    return trace


def _ingest_client_line(
    trace: ClientTrace,
    current_phase: ClientPhase | None,
    ll: LogLine,
    body: str,
) -> ClientPhase | None:
    if CLIENT_MAIN_LOOP_EXIT_RE.search(body):
        trace.main_loop_exit = ll
    elif CLIENT_SAVE_REQ_RE.search(body):
        trace.save_requests.append(ll)
    elif CLIENT_SAVE_DONE_RE.search(body):
        trace.save_completions.append(ll)
    elif CLIENT_LOAD_RESUME_RE.search(body):
        trace.save_load_resumes.append(ll)
    elif (sw := CLIENT_BEGIN_SWITCH_RE.search(body)) is not None:
        trace.switch_instances.append((sw.group(1).upper(), ll))
    elif (map_match := CLIENT_MAP_LOAD_RE.search(body)) is not None:
        map_name = map_match.group(1)
        kind = "strategic" if "STRATEGIC" in map_name.upper() else "tactical"
        phase = ClientPhase(kind=kind, map_name=map_name, start_line=ll)
        trace.phases.append(phase)
        return phase
    elif current_phase is not None:
        _update_client_phase(current_phase, ll, body)
    return current_phase


def _update_client_phase(phase: ClientPhase, ll: LogLine, body: str) -> None:
    st = CLIENT_LOAD_STATE_RE.search(body)
    if st:
        val = int(st.group(1))
        phase.max_load_state = max(phase.max_load_state, val)
        return
    if CLIENT_DEACTIVATE_RE.search(body) and phase.deactivate_line is None:
        phase.deactivate_line = ll
        phase.max_load_state = max(phase.max_load_state, LOAD_STATE_DEACTIVATE)
        return
    if CLIENT_LOAD_DONE_RE.search(body) and phase.done_line is None:
        phase.done_line = ll
        phase.max_load_state = max(phase.max_load_state, LOAD_STATE_DONE)


def determine_run_window(
    client: ClientTrace,
    launcher: LauncherInfo,
    full_server_log: bool,
) -> RunWindow:
    """Compute active session time window to scope appended server logs."""
    if full_server_log:
        return RunWindow(None, None, "full server log (--full-server-log)")

    start: dt.datetime | None = None
    basis_parts: list[str] = []

    if client.first_ts is not None:
        start = client.first_ts - dt.timedelta(seconds=WINDOW_START_SLACK_S)
        basis_parts.append("LogFile_0.txt start -10s")
        if launcher.last_restart_ts is not None:
            gap = (client.first_ts - launcher.last_restart_ts).total_seconds()
            if 0.0 <= gap <= RESTART_LOOKBACK_S:
                start = min(start, launcher.last_restart_ts - dt.timedelta(seconds=2.0))
                basis_parts.append("launcher restart")
    elif launcher.last_restart_ts is not None:
        start = launcher.last_restart_ts - dt.timedelta(seconds=2.0)
        basis_parts.append("ClientLauncher_0.txt last restart")
    elif launcher.startup_ts is not None:
        start = launcher.startup_ts - dt.timedelta(seconds=2.0)
        basis_parts.append("ClientLauncher_0.txt startup")

    end: dt.datetime | None = None
    if launcher.exiting_line is not None and launcher.exiting_line.ts is not None:
        end = launcher.exiting_line.ts + dt.timedelta(seconds=WINDOW_END_SLACK_S)
        basis_parts.append("ClientLauncher_0.txt exit +5s")

    basis = ", ".join(basis_parts) if basis_parts else "unbounded (no client/launcher timestamps)"
    return RunWindow(start, end, basis)


@dataclasses.dataclass
class _ServerParseState:
    trace: ServerTrace
    current: InstanceSession | None = None
    pending_set_region: tuple[LogLine, tuple[int, int, int, str, int | None]] | None = None
    pending_reserved: list[tuple[int, int, LogLine]] = dataclasses.field(default_factory=list)
    pending_attack_fee: tuple[LogLine, tuple[int, int, int]] | None = None


def parse_server_log(log_dir: Path, window: RunWindow) -> ServerTrace:
    """Stream InstanceLog_16000.txt once within the active run window."""
    trace = ServerTrace()
    path = log_dir / "InstanceLog_16000.txt"
    if not path.is_file():
        return trace
    trace.present = True
    state = _ServerParseState(trace=trace)

    with path.open(encoding="utf-8", errors="replace") as fh:
        for line_no, raw in enumerate(fh, 1):
            if not raw or raw[0] != "[":
                continue
            stripped = raw.rstrip("\r\n")
            ts, body = parse_timestamp(stripped)
            if not in_window(ts, window):
                continue
            _ingest_server_line(state, LogLine(path.name, line_no, ts, stripped), body)
    return trace


def _ingest_server_line(state: _ServerParseState, ll: LogLine, body: str) -> None:
    if "Begin instance of " in body:
        _handle_srv_begin(state, ll, body)
        return
    if "Cache_Data -- " in body:
        _handle_srv_cache(state, ll, body)
        return
    if "On_Player_Created_Or_Loaded -- " in body:
        _handle_srv_player_loaded(state, ll, body)
        return
    _handle_srv_detail_line(state, ll, body)


def _handle_srv_begin(state: _ServerParseState, ll: LogLine, body: str) -> None:
    m = SRV_BEGIN_INST_RE.search(body)
    if not m:
        return
    inst = m.group(1).upper()
    is_strat = "STRATEGIC" in inst
    session = InstanceSession(instance_name=inst, begin_line=ll, is_strategic=is_strat)
    if not is_strat:
        if state.pending_set_region is not None:
            session.set_region_line, session.set_region_info = state.pending_set_region
            state.pending_set_region = None
        if state.pending_reserved:
            session.reserved_locations.extend(state.pending_reserved)
            state.pending_reserved.clear()
        if state.pending_attack_fee is not None:
            session.attack_fee_line, session.attack_fee_values = state.pending_attack_fee
            state.pending_attack_fee = None
    state.trace.instances.append(session)
    state.current = session


def _handle_srv_cache(state: _ServerParseState, ll: LogLine, body: str) -> None:
    m = SRV_CACHE_DATA_RE.search(body)
    if not m:
        return
    rec = CacheRecord(line=ll, instance=m.group(1).upper(), was_reset=int(m.group(2)), in_region=int(m.group(3)))
    if "STRATEGIC" not in rec.instance:
        state.trace.tactical_caches.append(rec)
        if state.current is not None and state.current.instance_name == rec.instance:
            state.current.exit_cache = rec


def _handle_srv_player_loaded(state: _ServerParseState, ll: LogLine, body: str) -> None:
    m = SRV_PLAYER_LOADED_RE.search(body)
    if not m:
        return
    rec = PlayerLoadRecord(
        line=ll,
        instance=m.group(1).upper(),
        player=m.group(2).strip(),
        faction=int(m.group(3)),
        resuming_strategic=int(m.group(5)),
        in_region=int(m.group(6)),
    )
    if "STRATEGIC" in rec.instance and rec.resuming_strategic == 1:
        state.trace.return_players.append(rec)
    elif state.current is not None and state.current.instance_name == rec.instance:
        state.current.player_loads.append(rec)


def _handle_srv_detail_line(state: _ServerParseState, ll: LogLine, body: str) -> None:
    if "Set_Current_Tactical_Region -- " in body:
        m = SRV_SET_REGION_RE.search(body)
        if m:
            marker_idx = int(m.group(5)) if m.group(5) is not None else None
            state.pending_set_region = (
                ll,
                (int(m.group(1)), int(m.group(2)), int(m.group(3)), m.group(4).upper(), marker_idx),
            )
    elif "has reserved location" in body:
        m = SRV_RESERVED_LOC_RE.search(body)
        if m:
            state.pending_reserved.append((int(m.group(1)), int(m.group(2)), ll))
    elif "Deducting attack supply cost of " in body:
        m = SRV_ATTACK_FEE_RE.search(body)
        if m:
            state.pending_attack_fee = (ll, (int(m.group(1)), int(m.group(2)), int(m.group(3))))
    elif "LuaAPI_Switch_Instance -- " in body:
        m = SRV_LUA_SWITCH_RE.search(body)
        if m:
            pair = (m.group(1).upper(), ll)
            state.trace.all_lua_switches.append(pair)
            if state.current is not None:
                state.current.lua_switches.append(pair)
    else:
        _handle_srv_session_and_return(state, ll, body)


def _handle_srv_session_and_return(state: _ServerParseState, ll: LogLine, body: str) -> None:
    cur = state.current
    if "pre battle available supply to " in body and cur is not None:
        m = SRV_PRE_SUPPLY_RE.search(body)
        if m:
            cur.supply_records.append(
                SupplyRecord(
                    ll,
                    int(m.group(1)),
                    int(m.group(2)),
                    int(m.group(3)),
                    int(m.group(4)),
                    int(m.group(5)),
                    int(m.group(6)),
                )
            )
    elif "Added player " in body and cur is not None:
        m = SRV_ADDED_PLAYER_RE.search(body)
        if m:
            cur.added_players.append((m.group(1), int(m.group(2)), ll))
    elif "Assigning random team" in body and cur is not None:
        cur.assigning_random_team_lines.append(ll)
    elif "Beginning game phase:" in body and cur is not None:
        m = SRV_GAME_PHASE_RE.search(body)
        if m:
            cur.game_phases.append((m.group(1), ll))
    elif "Init_Network_Object -- " in body and cur is not None:
        m = SRV_INIT_NET_OBJ_RE.search(body)
        if m and m.group(3).upper().startswith("TURRET_FORT_"):
            cur.fort_turret_lines.append(ll)
    else:
        _handle_srv_network_and_settlement(state, ll, body)


def _handle_srv_network_and_settlement(state: _ServerParseState, ll: LogLine, body: str) -> None:
    if "NetworkEventBase::Send -- Event: " in body:
        _record_srv_send(state, ll, body)
    elif "ClientServerControlClass::Service -- Event: " in body:
        _record_srv_recv(state, ll, body)
    elif "Disconnect_Connection -- " in body:
        m = SRV_DISCONNECT_RE.search(body)
        if m and int(m.group(3)) == 1:
            state.trace.timeout_disconnects.append(ll)
    elif "TURN TRACKER - LOAD GAME ROUND" in body and state.trace.tactical_caches and SRV_TURN_LOAD_RE.search(body):
        state.trace.return_turn_load = ll
    elif "Post tactical - taken id " in body:
        m = SRV_POST_TAC_RE.search(body)
        if m:
            state.trace.return_post_tactical = (int(m.group(1)), int(m.group(2)), int(m.group(3)), int(m.group(4)), ll)
    elif "Sending supply spent " in body and SRV_SUPPLY_SPENT_RE.search(body):
        state.trace.return_supply_spent = ll


def _record_srv_send(state: _ServerParseState, ll: LogLine, body: str) -> None:
    m = SRV_SEND_EVENT_RE.search(body)
    if not m:
        return
    ev = m.group(1)
    if ev == "SERVER_TO_CLIENT_SWITCH_INSTANCE":
        state.trace.server_switch_sends.append(ll)
    elif ev == "SERVER_TO_CLIENT_STRATEGIC_REGION_COMBAT_FINISHED":
        state.trace.return_combat_finished = ll


def _record_srv_recv(state: _ServerParseState, ll: LogLine, body: str) -> None:
    m = SRV_RECV_EVENT_RE.search(body)
    if not m or m.group(1) != "CLIENT_TO_SERVER_INSTANCE_LOADED":
        return
    if (
        state.trace.return_turn_load is None
        and state.current is not None
        and state.current.instance_loaded_line is None
    ):
        state.current.instance_loaded_line = ll


def _flush_bad_data_block(pending_block: list[LogLine] | None, summary: ErrorLogSummary) -> None:
    if not pending_block:
        return
    has_stock_problem = any(
        "Problem =" in entry.text and STOCK_BENIGN_ENUM_RE.search(entry.text) for entry in pending_block
    )
    has_enum_facility = any(entry.text.strip() == "Facility = ENUM_CONVERSION_FACILITY" for entry in pending_block)
    if not (has_stock_problem and has_enum_facility):
        summary.srv_errors.extend(pending_block)


def _bad_data_block_continues(pending_block: list[LogLine], has_ts: bool, body_stripped: str) -> bool:
    if not has_ts:
        return True
    return len(pending_block) == 1 and body_stripped == "Expr = Dbg_Print_Internal_And_Assert"


def _parse_server_error_log(srv_path: Path, window: RunWindow, summary: ErrorLogSummary) -> None:
    last_ts: dt.datetime | None = None
    last_was_stock_enum = False
    pending_block: list[LogLine] | None = None

    with srv_path.open(encoding="utf-8", errors="replace") as fh:
        for line_no, raw in enumerate(fh, 1):
            stripped = raw.strip()
            if not stripped:
                continue
            ts, body = parse_timestamp(stripped)
            if ts is not None:
                last_ts = ts
            effective_ts = ts if ts is not None else last_ts
            body_stripped = body.strip()

            if pending_block is not None:
                if _bad_data_block_continues(pending_block, ts is not None, body_stripped):
                    if in_window(effective_ts, window):
                        pending_block.append(LogLine(srv_path.name, line_no, effective_ts, stripped))
                    continue
                _flush_bad_data_block(pending_block, summary)
                pending_block = None

            if not in_window(effective_ts, window):
                last_was_stock_enum = False
            elif body_stripped == "*** BAD DATA ***":
                pending_block = [LogLine(srv_path.name, line_no, effective_ts, stripped)]
                last_was_stock_enum = False
            elif STOCK_BENIGN_ENUM_RE.search(body_stripped):
                last_was_stock_enum = True
            elif last_was_stock_enum and STOCK_BENIGN_ENUM_REPEAT_RE.match(body_stripped):
                last_was_stock_enum = False
            else:
                last_was_stock_enum = False
                if not any(p.search(body_stripped) for p in BENIGN_ERROR_PATTERNS):
                    summary.srv_errors.append(LogLine(srv_path.name, line_no, effective_ts, stripped))
    _flush_bad_data_block(pending_block, summary)


def parse_error_logs(log_dir: Path, window: RunWindow) -> ErrorLogSummary:
    """Parse InstanceErrorLog_16000.txt and LogFileErrors_0.txt within run window."""
    summary = ErrorLogSummary()

    srv_path = log_dir / "InstanceErrorLog_16000.txt"
    if srv_path.is_file():
        summary.any_present = True
        _parse_server_error_log(srv_path, window, summary)

    cli_path = log_dir / "LogFileErrors_0.txt"
    if cli_path.is_file():
        summary.any_present = True
        with cli_path.open(encoding="utf-8", errors="replace") as fh:
            for line_no, raw in enumerate(fh, 1):
                stripped = raw.strip()
                if not stripped or any(p.search(stripped) for p in BENIGN_ERROR_PATTERNS):
                    continue
                if SEVERE_CLIENT_ERROR_RE.search(stripped):
                    summary.cli_errors.append(LogLine(cli_path.name, line_no, None, stripped))

    return summary


# ---------------------------------------------------------------------------
# DLL loader log & marker parsers (structured UTC+kv formats)
# ---------------------------------------------------------------------------


def parse_kv_fields(rest: str | None) -> dict[str, str]:
    """Parse key=value tokens (supporting quoted strings with escapes)."""
    if not rest:
        return {}
    fields: dict[str, str] = {}
    for token in shlex.split(rest, comments=False, posix=True):
        if "=" not in token:
            return {}
        key, val = token.split("=", 1)
        if not key:
            return {}
        fields[key] = val
    return fields


def _parse_prototype_loader_line(rel_name: str, line_no: int, stripped: str) -> LoaderEvent | None:
    proto_m = PROTOTYPE_DLL_LINE_RE.match(stripped)
    if proto_m is None:
        return None
    ts = parse_utc_iso(proto_m.group("utc"))
    if ts is None:
        return None
    rest = proto_m.group("rest")
    try:
        fields = parse_kv_fields(rest) if rest and rest.strip() else {}
    except ValueError:
        return None
    if rest and rest.strip() and not fields:
        return None
    return LoaderEvent(
        line=LogLine(rel_name, line_no, ts, stripped),
        event=proto_m.group("event").upper(),
        level=proto_m.group("level").upper(),
        module=proto_m.group("module"),
        run_id=proto_m.group("run"),
        fields=fields,
        fmt="prototype",
    )


def _parse_w90_loader_line(rel_name: str, line_no: int, stripped: str) -> LoaderEvent | None:
    w90_m = W90_KV_LINE_RE.match(stripped)
    if w90_m is None:
        return None
    ts = parse_utc_iso(w90_m.group("utc"))
    if ts is None:
        return None
    try:
        fields = parse_kv_fields(w90_m.group("rest"))
    except ValueError:
        return None
    if not fields or "event" not in fields:
        return None
    return LoaderEvent(
        line=LogLine(rel_name, line_no, ts, stripped),
        event=fields["event"].upper(),
        level=fields.get("level", "INFO").upper(),
        module=fields.get("module", "loader"),
        run_id=fields.get("run_id") or fields.get("run"),
        fields=fields,
        fmt="w90",
    )


def parse_loader_line(rel_name: str, line_no: int, raw: str) -> LoaderEvent | None:
    """Parse one loader log line in structured UTC+kv format."""
    stripped = raw.rstrip("\r\n")
    parsed = _parse_prototype_loader_line(rel_name, line_no, stripped)
    return parsed if parsed is not None else _parse_w90_loader_line(rel_name, line_no, stripped)


W90_STEP0_LINE1_RE = re.compile(r"^utc=(?P<utc>\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z)\s+(?P<rest>.+)$")


@dataclasses.dataclass(frozen=True)
class _W90Header:
    rel_name: str
    ts: dt.datetime
    n1: int
    l1: str
    n2: int
    l2: str
    f1: dict[str, str]
    f2: dict[str, str]


W90_HEADER_LINES = 2
MIN_SWAP_DEPTH = 1
W90_REQ1 = frozenset({"process", "pid", "revision", "build", "step", "match"})
W90_REQ2_BASE = frozenset(
    {
        "host",
        "host_abi",
        "module",
        "module_abi",
        "spec",
        "spec_err",
        "mode",
        "hooks",
        "hook_err",
        "armed",
        "shutdown",
    }
)
W90_REQ2_TABLE = frozenset({"table", "table_err", "entries"})
W90_COMMON_CALL_KEYS = frozenset(
    {
        "event",
        "seq",
        "stage",
        "caller_rva",
        "reverse",
        "obj_id",
        "front",
        "read",
        "rida",
        "region",
        "faction",
        "cur_stars",
        "max_stars",
        "depth",
        "front_age",
        "battle_count",
        "stock_map",
        "stock_crc",
        "inst_valid",
        "override",
    }
)
W90_STEP1_OBSERVE_KEYS = W90_COMMON_CALL_KEYS | {"marker"}
W90_STEP2_SWAP_KEYS = W90_COMMON_CALL_KEYS | {"stock_marker", "final_marker", "chosen_map", "chosen_crc", "reason"}


def _parse_w90_header(
    rel_name: str,
    lines: list[tuple[int, str]],
    req1: frozenset[str],
    req2: frozenset[str],
    *,
    exact_two: bool = False,
) -> _W90Header | None:
    if len(lines) < W90_HEADER_LINES or (exact_two and len(lines) != W90_HEADER_LINES):
        return None
    (n1, l1), (n2, l2) = lines[0], lines[1]
    m = W90_STEP0_LINE1_RE.match(l1)
    if m is None or "event=" in l1 or "event=" in l2:
        return None
    ts = parse_utc_iso(m.group("utc"))
    try:
        f1 = parse_kv_fields(m.group("rest"))
        f2 = parse_kv_fields(l2)
    except ValueError:
        return None
    if ts is None or not f1.keys() >= req1 or not f2.keys() >= req2:
        return None
    return _W90Header(rel_name=rel_name, ts=ts, n1=n1, l1=l1, n2=n2, l2=l2, f1=f1, f2=f2)


def _w90_ev(hdr: _W90Header, line_idx: int, event: str, fields: dict[str, str]) -> LoaderEvent:
    line_no, raw = (hdr.n1, hdr.l1) if line_idx == 1 else (hdr.n2, hdr.l2)
    return LoaderEvent(LogLine(hdr.rel_name, line_no, hdr.ts, raw), event, "INFO", "loader", None, fields, "w90")


def _w90_start_events(hdr: _W90Header, extra_start: dict[str, str] | None = None) -> list[LoaderEvent]:
    f1 = hdr.f1
    path_ok = f1.get("path", "1") == "1"
    matched = "1" if (path_ok and f1["match"] == "1") else "0"
    pin_reason = (
        "path_mismatch" if not path_ok else (f"pin_err={f1.get('pin_err', 'mismatch')}" if f1["match"] != "1" else "ok")
    )
    start_fields = {
        "process": f1["process"],
        "pid": f1["pid"],
        "revision": f1["revision"],
        "build": f1["build"],
        "build_match": matched,
        "marker": f1.get("marker", "1"),
        "step": f1["step"],
    }
    if extra_start:
        start_fields.update(extra_start)
    return [
        _w90_ev(hdr, 1, "STEP0_START", start_fields),
        _w90_ev(hdr, 1, "BUILD_MATCH", {"build": f1["build"], "matched": matched, "reason": pin_reason}),
    ]


def _w90_map_table_event(hdr: _W90Header) -> LoaderEvent:
    f2 = hdr.f2
    return _w90_ev(
        hdr,
        2,
        "MAP_TABLE_LOAD",
        {"loaded": "yes" if f2["table"] == "1" else "no", "entries": f2["entries"], "error": f2["table_err"]},
    )


def _has_abi_mismatch(f2: dict[str, str]) -> bool:
    return (f2["host"] == "1" and f2["host_abi"] != "1") or (f2["module"] == "1" and f2["module_abi"] != "1")


def _w90_refusal_reason(f2: dict[str, str], *, check_table: bool = False) -> str:
    if _has_abi_mismatch(f2):
        return "abi_mismatch"
    if f2["spec"] != "1":
        return f"spec_{f2['spec_err']}"
    if check_table and f2["table"] != "1":
        return f"table_{f2['table_err']}"
    return "host or module not loaded"


def _w90_append_module_and_hook(
    out: list[LoaderEvent],
    hdr: _W90Header,
    mod_spec: tuple[str, bool],
    ready_fields: dict[str, str],
    hook_fields: dict[str, str],
) -> bool:
    mod_name, check_table = mod_spec
    f2 = hdr.f2
    abi_ok = f2["host_abi"] == "1" and f2["module_abi"] == "1"
    if f2["host"] == "1" and f2["module"] == "1" and abi_ok:
        out.append(
            _w90_ev(
                hdr,
                2,
                "MODULE_LOAD",
                {"abi": f2["module_abi"], "name": mod_name, "log_only": ready_fields["log_only"]},
            )
        )
        out.append(_w90_ev(hdr, 2, "MODULE_READY", ready_fields))
    else:
        reason = _w90_refusal_reason(f2, check_table=check_table)
        out.append(_w90_ev(hdr, 2, "MODULE_REFUSED", {"status": "refused", "reason": reason}))
    out.append(_w90_ev(hdr, 2, "HOOK_CHECK", hook_fields))
    armed = f2["armed"] == "1"
    if not armed:
        out.append(_w90_ev(hdr, 2, "STEP0_CLOSE", {"reason": "clean" if f2["shutdown"] == "1" else "fail"}))
    return armed


def _make_w90_swap_event(ll: LogLine, fields: dict[str, str], engine_read: str) -> LoaderEvent:
    overrode = fields["override"] == "1"
    hook_fields = dict(fields)
    hook_fields.update(
        {
            "hook_id": EXPECTED_HOOK_ID,
            "mode": "override",
            "engine_read": engine_read,
            "reverse_call": "yes" if fields["reverse"] == "1" else "no",
            "marker": fields["final_marker"],
            "override": "yes" if overrode else "no",
        }
    )
    return LoaderEvent(ll, "HOOK_CALL", "INFO", "loader", None, hook_fields, "w90")


def _translate_w90_step0(rel_name: str, lines: list[tuple[int, str]]) -> list[LoaderEvent] | None:
    """Translate the two-line step0-<pid>.log emitted by engine/probe.cpp."""
    hdr = _parse_w90_header(
        rel_name,
        lines,
        frozenset({"process", "pid", "revision", "build", "match"}),
        frozenset({"host", "host_abi", "module", "module_abi", "hooks", "shutdown"}),
        exact_two=True,
    )
    if hdr is None:
        return None
    f1, f2 = hdr.f1, hdr.f2
    matched = "1" if (f1["match"] == "1" and f1.get("path", "1") == "1") else "0"
    abi_ok = f2["host_abi"] == "1" and f2["module_abi"] == "1"
    ok = f2["host"] == "1" and f2["module"] == "1" and abi_ok
    out = [
        _w90_ev(
            hdr,
            1,
            "STEP0_START",
            {
                "process": f1["process"],
                "pid": f1["pid"],
                "revision": f1["revision"],
                "build": f1["build"],
                "build_match": matched,
                "marker": f1.get("marker", "1"),
                "step": "0",
            },
        ),
        _w90_ev(hdr, 1, "BUILD_MATCH", {"build": f1["build"], "matched": matched}),
    ]
    if ok:
        out.append(_w90_ev(hdr, 2, "MODULE_LOAD", {"abi": f2["module_abi"], "name": EXPECTED_MODULE_NAME}))
        out.append(_w90_ev(hdr, 2, "MODULE_READY", {"abi": f2["host_abi"]}))
    else:
        reason = "abi_mismatch" if _has_abi_mismatch(f2) else "host or module not loaded"
        out.append(_w90_ev(hdr, 2, "MODULE_REFUSED", {"status": "refused", "reason": reason}))
    if f2["hooks"] == "0":
        out.append(_w90_ev(hdr, 2, "ZERO_HOOKS", {"hooks": "0"}))
    out.append(_w90_ev(hdr, 2, "STEP0_CLOSE", {"reason": "clean" if f2["shutdown"] == "1" else "fail"}))
    return out


def _validate_w90_depth(fields: dict[str, str]) -> str:
    engine_read = fields["read"]
    if engine_read != "ok":
        return engine_read
    cur_s = _parse_int(fields.get("cur_stars"))
    max_s = _parse_int(fields.get("max_stars"))
    dep = _parse_int(fields.get("depth"))
    if cur_s is None or max_s is None or dep is None or dep != min(max_s, (max_s - cur_s) + 1):
        return "depth_formula_mismatch"
    if fields["reverse"] == "0" and fields["inst_valid"] != "1":
        return "inst_invalid"
    return "ok"


def _parse_w90_seq_line(
    rel_name: str,
    line_no: int,
    raw: str,
    req_keys: frozenset[str],
    expected_event: str,
) -> tuple[LogLine, dict[str, str]] | None:
    m = W90_STEP0_LINE1_RE.match(raw)
    if m is None:
        return None
    ts = parse_utc_iso(m.group("utc"))
    try:
        fields = parse_kv_fields(m.group("rest"))
    except ValueError:
        return None
    if ts is None or not fields.keys() >= req_keys or fields.get("event") != expected_event:
        return None
    return LogLine(rel_name, line_no, ts, raw), fields


def _iter_w90_seq_records(
    rel_name: str,
    raw_lines: list[tuple[int, str]],
    req_keys: frozenset[str],
    expected_event: str,
) -> tuple[list[tuple[LogLine, dict[str, str]]], list[LogLine]]:
    records: list[tuple[LogLine, dict[str, str]]] = []
    malformed: list[LogLine] = []
    expected_seq = 1
    for line_no, raw in raw_lines:
        parsed = _parse_w90_seq_line(rel_name, line_no, raw, req_keys, expected_event)
        if parsed is None or _parse_int(parsed[1].get("seq")) != expected_seq:
            malformed.append(LogLine(rel_name, line_no, None, raw))
            continue
        expected_seq += 1
        records.append(parsed)
    return records, malformed


def _translate_w90_step1_observe(
    rel_name: str,
    obs_lines: list[tuple[int, str]],
) -> tuple[list[LoaderEvent], list[LogLine]]:
    records, malformed = _iter_w90_seq_records(rel_name, obs_lines, W90_STEP1_OBSERVE_KEYS, "observe")
    events: list[LoaderEvent] = []
    for ll, fields in records:
        hook_fields = dict(fields)
        hook_fields.update(
            {
                "hook_id": EXPECTED_HOOK_ID,
                "mode": "spy",
                "engine_read": _validate_w90_depth(fields),
                "reverse_call": "yes" if fields["reverse"] == "1" else "no",
                "chosen_map": fields["stock_map"],
                "override": "yes" if fields["override"] != "0" else "no",
                "reason": "reverse_call3_passthrough" if fields["reverse"] == "1" else "spy_observe",
            }
        )
        events.append(LoaderEvent(ll, "HOOK_CALL", "INFO", "loader", None, hook_fields, "w90"))
    return events, malformed


def _translate_w90_step1(
    rel_name: str,
    lines: list[tuple[int, str]],
) -> tuple[list[LoaderEvent], list[LogLine], bool] | None:
    """Translate Step 1 step1-<pid>.log (2-line header + 0..N event=observe lines)."""
    hdr = _parse_w90_header(rel_name, lines, W90_REQ1, W90_REQ2_BASE)
    if hdr is None:
        return None
    f2 = hdr.f2
    out = _w90_start_events(hdr)
    ready_fields = {
        "abi": f2["host_abi"],
        "mode": "spy" if f2["mode"] == "observe" else f2["mode"],
        "log_only": "yes" if f2["mode"] == "observe" else "no",
        "engine_binding": "ready" if (f2["spec"] == "1" and f2["hooks"] == "1") else f2["spec_err"],
    }
    hook_fields = {
        "hook_id": EXPECTED_HOOK_ID,
        "status": "installed" if f2["hooks"] == "1" else "refused",
        "reason": f2["hook_err"] if f2["spec"] == "1" else f"spec_{f2['spec_err']}",
    }
    armed = _w90_append_module_and_hook(out, hdr, (EXPECTED_MODULE_NAME, False), ready_fields, hook_fields)
    obs_events, malformed = _translate_w90_step1_observe(rel_name, lines[2:])
    out.extend(obs_events)
    return out, malformed, armed


def _validate_w90_swap_read(fields: dict[str, str]) -> str:
    engine_read = _validate_w90_depth(fields)
    dep = _parse_int(fields.get("depth"))
    if fields["override"] == "1" and fields["reverse"] == "1":
        return "reverse_call_overridden"
    if fields["override"] == "1" and (dep is None or dep < MIN_SWAP_DEPTH):
        return "depth_lt_1_overridden"
    return engine_read


def _translate_w90_step2_swaps(
    rel_name: str,
    swap_lines: list[tuple[int, str]],
) -> tuple[list[LoaderEvent], list[LogLine]]:
    records, malformed = _iter_w90_seq_records(rel_name, swap_lines, W90_STEP2_SWAP_KEYS, "swap")
    events = [_make_w90_swap_event(ll, fields, _validate_w90_swap_read(fields)) for ll, fields in records]
    return events, malformed


def _translate_w90_step2(
    rel_name: str,
    lines: list[tuple[int, str]],
) -> tuple[list[LoaderEvent], list[LogLine], bool] | None:
    """Translate Step 2 step2-<pid>.log (2-line header + 0..N event=swap lines)."""
    hdr = _parse_w90_header(rel_name, lines, W90_REQ1, W90_REQ2_BASE | W90_REQ2_TABLE)
    if hdr is None:
        return None
    f2 = hdr.f2
    out = [*_w90_start_events(hdr), _w90_map_table_event(hdr)]
    ready_fields = {
        "abi": f2["host_abi"],
        "mode": "override" if f2["mode"] == "swap" else f2["mode"],
        "log_only": "no",
        "engine_binding": "ready" if (f2["spec"] == "1" and f2["hooks"] == "1") else f2["spec_err"],
    }
    hook_reason = (
        f2["hook_err"]
        if (f2["spec"] == "1" and f2["table"] == "1")
        else (f"spec_{f2['spec_err']}" if f2["spec"] != "1" else f"table_{f2['table_err']}")
    )
    hook_fields = {
        "hook_id": EXPECTED_HOOK_ID,
        "status": "installed" if f2["hooks"] == "1" else "refused",
        "reason": hook_reason,
    }
    armed = _w90_append_module_and_hook(out, hdr, (EXPECTED_MODULE_NAME, True), ready_fields, hook_fields)
    swap_events, malformed = _translate_w90_step2_swaps(rel_name, lines[2:])
    out.extend(swap_events)
    return out, malformed, armed


def _split_trailing_free_text(rest: str) -> tuple[str, str | None, str | None]:
    if rest.startswith("event=bridge_log ") and " msg=" in rest:
        head, tail = rest.split(" msg=", 1)
        return head, "msg", tail
    if rest.startswith("event=bridge_pcall_err ") and " err=" in rest:
        head, tail = rest.split(" err=", 1)
        return head, "err", tail
    return rest, None, None


def _parse_w90_event_line(rel_name: str, line_no: int, raw: str) -> tuple[LogLine, dict[str, str], str] | None:
    m = W90_STEP0_LINE1_RE.match(raw)
    if m is None:
        return None
    ts = parse_utc_iso(m.group("utc"))
    head, tail_key, tail_val = _split_trailing_free_text(m.group("rest"))
    try:
        fields = parse_kv_fields(head)
    except ValueError:
        fields = {}
    if tail_key is not None and tail_val is not None:
        fields[tail_key] = tail_val
    ev_name = fields.get("event", "").strip()
    if ts is None or not ev_name:
        return None
    return LogLine(rel_name, line_no, ts, raw), fields, ev_name


def _parse_w90_bridge_body(
    rel_name: str,
    body_lines: list[tuple[int, str]],
    allow_swap: bool,
) -> tuple[list[LoaderEvent], list[LogLine]]:
    events: list[LoaderEvent] = []
    malformed: list[LogLine] = []
    last_swap_seq = 0
    for line_no, raw in body_lines:
        parsed = _parse_w90_event_line(rel_name, line_no, raw)
        if parsed is None:
            malformed.append(LogLine(rel_name, line_no, None, raw))
            continue
        ll, fields, ev_name = parsed
        if allow_swap and ev_name == "swap":
            seq_val = _parse_int(fields.get("seq"))
            if not (fields.keys() >= W90_STEP2_SWAP_KEYS) or seq_val is None or seq_val <= last_swap_seq:
                malformed.append(ll)
                continue
            last_swap_seq = seq_val
            events.append(_make_w90_swap_event(ll, fields, _validate_w90_swap_read(fields)))
            continue
        is_err = ev_name.endswith(("_err", "_error")) or fields.get("level", "").upper() == "ERROR"
        level = "ERROR" if is_err else "INFO"
        events.append(LoaderEvent(ll, ev_name.upper(), level, "loader", None, fields, "w90"))
    return events, malformed


def _build_w90_ready_and_hook(
    f2: dict[str, str],
    hook_id: str,
    binding_ok: bool,
    hook_ok: bool,
) -> tuple[dict[str, str], dict[str, str]]:
    ready_fields = {
        "abi": f2["host_abi"],
        "mode": f2["mode"],
        "log_only": f2["log_only"],
        "hooks": f2["hooks"],
        "armed": f2["armed"],
        "engine_binding": "ready" if (f2["spec"] == "1" and binding_ok) else f2["spec_err"],
    }
    hook_fields = {
        "hook_id": hook_id,
        "status": "installed" if hook_ok else "refused",
        "hooks": f2["hooks"],
        "reason": f2["hook_err"] if f2["spec"] == "1" else f"spec_{f2['spec_err']}",
    }
    return ready_fields, hook_fields


def _translate_w90_step3_or_4(
    rel_name: str,
    lines: list[tuple[int, str]],
    step: int,
) -> tuple[list[LoaderEvent], list[LogLine], bool] | None:
    """Translate Step 3 (step3-<pid>.log) or Step 4 (step4-<pid>.log) armed logs."""
    req2 = W90_REQ2_BASE | {"log_only"}
    if step == STEP_CARRYOVER:
        req2 = req2 | W90_REQ2_TABLE
    hdr = _parse_w90_header(rel_name, lines, W90_REQ1, req2)
    if hdr is None:
        return None
    f2 = hdr.f2
    mod_name = EXPECTED_BRIDGE_MODULE_NAME if step == STEP_LUA_BRIDGE else EXPECTED_MODULE_NAME
    hook_id = EXPECTED_BRIDGE_HOOK_ID if step == STEP_LUA_BRIDGE else EXPECTED_CARRYOVER_HOOK_ID
    hooks_int = _parse_int(f2.get("hooks")) or 0
    hooks_match = (
        hooks_int == EXPECTED_BRIDGE_HOOKS if step == STEP_LUA_BRIDGE else hooks_int in EXPECTED_CARRYOVER_HOOK_COUNTS
    )
    out = _w90_start_events(hdr, {"log_only": f2["log_only"]})
    if step == STEP_CARRYOVER:
        out.append(_w90_map_table_event(hdr))
    hook_ok = f2["armed"] == "1" and hooks_match and f2["hook_err"] == "none"
    ready_fields, hook_fields = _build_w90_ready_and_hook(f2, hook_id, hooks_match, hook_ok)
    armed = _w90_append_module_and_hook(out, hdr, (mod_name, step == STEP_CARRYOVER), ready_fields, hook_fields)
    body_events, malformed = _parse_w90_bridge_body(rel_name, lines[2:], allow_swap=(step == STEP_CARRYOVER))
    out.extend(body_events)
    return out, malformed, armed


_CLIENT_SCARS_HIT_KEYS = frozenset({"active", "orig", "eff", "dry_run"})
_CLIENT_GFX_STATE_KEYS = frozenset({"state", "frame", "pso_swaps", "wb_applied", "af_16x", "gpu_us"})
W90_CLIENT_EVENT_REQUIRED_KEYS: dict[str, frozenset[str]] = {
    "client_module": frozenset({"name", "enabled", "armed", "hooks", "reason"}),
    "bridge_attach": frozenset({"vm", "mode", "blacklist"}),
    "bridge_detach": frozenset({"vm", "calls"}),
    "bridge_attach_skip": frozenset({"reason"}),
    "bridge_log": frozenset({"vm", "level", "msg"}),
    "bridge_pcall_err": frozenset({"vm", "status", "err"}),
    "bridge_kv": frozenset({"vm", "op", "dry_run", "key"}),
    "bridge_readonly": frozenset({"vm"}),
    "bridge_localg_mt": frozenset({"vm"}),
    "hg_client_mask": frozenset({"caller", "orig", "blocked", "out", "dry_run"}),
    "hg_client_preview": frozenset({"x", "y", "site_bits", "mask", "blocked", "allowed"}),
    "scars_remains_seed": frozenset({"source", "keep"}),
    "scars_remains_set": frozenset({"keep", "ok"}),
    "scars_blob_hit": _CLIENT_SCARS_HIT_KEYS,
    "scars_body_reg_hit": _CLIENT_SCARS_HIT_KEYS,
    "scars_body_fade_hit": _CLIENT_SCARS_HIT_KEYS,
    "scars_wreck_rb_hit": _CLIENT_SCARS_HIT_KEYS,
    "gfx_look_seed": frozenset({"source", "look"}),
    "gfx_look_set": frozenset({"mode", "ok"}),
    "gfx_dx12_init": frozenset({"dxr11", "width", "height", "timer", "shaders", "af_stock"}),
    "gfx_rt_formats": frozenset({"normal_rt_fmt", "hdr_rt_fmt", "width", "height"}),
    "gfx_latch_cleared": frozenset({"frames"}),
    "gfx_toggle": frozenset({"from", "to", "frame", "vk", "reason", "elapsed_ms", "phase", "stalled", "af_16x"}),
    "gfx_present_state": _CLIENT_GFX_STATE_KEYS,
    "gfx_first_3d_apply": _CLIENT_GFX_STATE_KEYS,
    "gfx_perf": _CLIENT_GFX_STATE_KEYS,
    "gfx_fault": frozenset({"reason", "hr", "fail_closed"}),
    "gfx_dir_pending": frozenset({"frame", "rt_count", "rt0_fmt", "samples", "blend", "src", "dst", "op"}),
    "gfx_mv_proof_state": frozenset({"proof_active", "mv_proof_spec", "faulted", "reason", "path"}),
    "gfx_mv_proof_gap": frozenset({"reason", "frame", "last_good_frame", "epoch", "gap_count"}),
    "gfx_mv_proof": frozenset({"trigger", "frame", "prev_cam_frame", "prev_hdr_frame", "epoch", "burst", "gap_count"}),
    # Historical archived Copy 2 trial graphics events retained for re-grading older runs.
    "gfx_capture_check": frozenset({"attempt", "frame", "reason", "selected"}),
    "gfx_contact_capture": frozenset({"build"}),
    "gfx_contact_capture_submit": frozenset({"accepted"}),
    "gfx_contact_trial": frozenset({"build", "cycle_ms"}),
    "gfx_scar_frame": frozenset({"frame", "look", "present", "ready", "requested"}),
    "gfx_scar_return": frozenset({"build", "cycle_ms"}),
    "gfx_soil_frame": frozenset({"frame", "applies", "complete", "continuous", "rows"}),
    "gfx_soil_order": frozenset({"build"}),
    "gfx_soil_rt": frozenset({"id", "format", "target"}),
    "gfx_soil_span": frozenset({"frame", "count", "family", "first", "last"}),
    "gfx_soil_state": frozenset({"id", "depth", "write", "samples"}),
}
W90_CLIENT_ERROR_EVENTS = frozenset({"gfx_fault"})


def _valid_client_event_fields(ev_name: str, fields: dict[str, str]) -> bool:
    req = W90_CLIENT_EVENT_REQUIRED_KEYS.get(ev_name)
    if req is None or not (fields.keys() >= req):
        return False
    if ev_name == "client_module":
        hooks_val = _parse_int(fields.get("hooks"))
        if fields.get("enabled") not in ("0", "1") or fields.get("armed") not in ("0", "1"):
            return False
        if hooks_val is None or hooks_val < 0:
            return False
    return True


def _parse_w90_client_body(
    rel_name: str,
    body_lines: list[tuple[int, str]],
) -> tuple[list[LoaderEvent], list[LogLine]]:
    events: list[LoaderEvent] = []
    malformed: list[LogLine] = []
    for line_no, raw in body_lines:
        parsed = _parse_w90_event_line(rel_name, line_no, raw)
        if parsed is None:
            malformed.append(LogLine(rel_name, line_no, None, raw))
            continue
        ll, fields, ev_name = parsed
        if not _valid_client_event_fields(ev_name, fields):
            malformed.append(ll)
            continue
        is_err = (
            ev_name in W90_CLIENT_ERROR_EVENTS
            or ev_name.endswith(("_err", "_error"))
            or fields.get("level", "").upper() == "ERROR"
        )
        level = "ERROR" if is_err else "INFO"
        events.append(LoaderEvent(ll, ev_name.upper(), level, "client_host", None, fields, "w90"))
    return events, malformed


def _translate_w90_client(
    rel_name: str,
    lines: list[tuple[int, str]],
) -> tuple[list[LoaderEvent], list[LogLine], bool] | None:
    """Translate client host logs (client-step3-<pid>.log / client-step4-<pid>.log)."""
    hdr = _parse_w90_header(rel_name, lines, W90_REQ1, W90_REQ2_BASE | {"log_only"})
    if hdr is None:
        return None
    f1, f2 = hdr.f1, hdr.f2
    hooks_int = _parse_int(f2.get("hooks"))
    if (
        f2["mode"] != EXPECTED_CLIENT_HOST_MODE
        or f2["log_only"] not in ("0", "1")
        or f1["step"] not in ("3", "4")
        or hooks_int is None
        or hooks_int < 0
    ):
        return None
    out = _w90_start_events(hdr, {"log_only": f2["log_only"]})
    hook_ok = f2["armed"] == "1" and f2["hook_err"] == "none"
    ready_fields, hook_fields = _build_w90_ready_and_hook(f2, EXPECTED_CLIENT_HOOK_ID, f2["armed"] == "1", hook_ok)
    armed = _w90_append_module_and_hook(out, hdr, (EXPECTED_CLIENT_MODULE_NAME, False), ready_fields, hook_fields)
    body_events, malformed = _parse_w90_client_body(rel_name, lines[2:])
    out.extend(body_events)
    return out, malformed, armed


def _apply_translated_armed(
    summary: LoaderFileSummary,
    translated: tuple[list[LoaderEvent], list[LogLine], bool] | None,
) -> bool:
    if translated is None:
        return False
    events, malformed, armed = translated
    summary.armed_observer = armed
    summary.malformed_lines.extend(malformed)
    for tev in events:
        _apply_loader_event(summary, tev)
    return True


def _try_apply_w90_translation(
    summary: LoaderFileSummary,
    rel_name: str,
    nonblank: list[tuple[int, str]],
) -> bool:
    if summary.is_w90_client_name:
        return _apply_translated_armed(summary, _translate_w90_client(rel_name, nonblank))
    if summary.is_w90_step0_name:
        translated = _translate_w90_step0(rel_name, nonblank)
        if translated is not None:
            for tev in translated:
                _apply_loader_event(summary, tev)
            return True
        return False
    if summary.is_w90_step1_name or summary.is_w90_step2_name:
        fn = _translate_w90_step2 if summary.is_w90_step2_name else _translate_w90_step1
        return _apply_translated_armed(summary, fn(rel_name, nonblank))
    if summary.is_w90_step3_name or summary.is_w90_step4_name:
        step_num = STEP_CARRYOVER if summary.is_w90_step4_name else STEP_LUA_BRIDGE
        return _apply_translated_armed(summary, _translate_w90_step3_or_4(rel_name, nonblank, step_num))
    return False


def parse_loader_file(path: Path, rel_name: str) -> LoaderFileSummary:
    """Parse one loader log file into a LoaderFileSummary."""
    summary = LoaderFileSummary(path=path, rel_name=rel_name)
    fm = LOADER_FILENAME_PID_RE.search(path.name)
    if fm:
        if fm.group("spid") is not None:
            summary.filename_pid = int(fm.group("spid"))
            summary.filename_step = int(fm.group("step"))
            summary.is_w90_step0_name = summary.filename_step == STEP_LOAD_ONLY
            summary.is_w90_step1_name = summary.filename_step == STEP_WATCH_ONLY
            summary.is_w90_step2_name = summary.filename_step == STEP_MAP_SWAP
            summary.is_w90_step3_name = summary.filename_step == STEP_LUA_BRIDGE
            summary.is_w90_step4_name = summary.filename_step == STEP_CARRYOVER
        elif fm.group("cpid") is not None:
            summary.filename_pid = int(fm.group("cpid"))
            summary.filename_step = int(fm.group("cstep"))
            summary.is_w90_client_name = True
        elif fm.group("ppid") is not None:
            summary.filename_pid = int(fm.group("ppid"))

    with path.open(encoding="utf-8", errors="replace") as fh:
        raw_lines = fh.readlines()
    nonblank = [(i, r.rstrip("\r\n")) for i, r in enumerate(raw_lines, 1) if r.strip()]
    if _try_apply_w90_translation(summary, rel_name, nonblank):
        return summary
    for line_no, raw in enumerate(raw_lines, 1):
        stripped = raw.rstrip("\r\n")
        if not stripped.strip():
            continue
        ev = parse_loader_line(rel_name, line_no, stripped)
        if ev is None:
            summary.malformed_lines.append(LogLine(rel_name, line_no, None, stripped))
            continue
        _apply_loader_event(summary, ev)
    return summary


def _apply_loader_event(summary: LoaderFileSummary, ev: LoaderEvent) -> None:
    if summary.run_id is None and ev.run_id:
        summary.run_id = ev.run_id
    if summary.is_w90_step0_name:
        for bad_key in W90_FORBIDDEN_FIELDS:
            if bad_key in ev.fields:
                summary.privacy_warnings.append(f"Step 0 privacy warning: field '{bad_key}' in {ev.line.format_ref()}")
    if ev.level == "FATAL" or ev.event in ("CRASH_EXCEPTION", "CRASH_FRAME", "CRASH_MINIDUMP"):
        summary.crash_events.append(ev)
        return
    if ev.event in ("STARTUP_BANNER", "STEP0_START", "LOADER_START", "HOST_INIT"):
        _ingest_loader_startup(summary, ev)
    elif ev.event in ("MARKER_READ", "MARKER_CHECK", "MARKER_OK", "MARKER_VALIDATED"):
        _ingest_loader_marker(summary, ev)
    elif ev.event in ("FINGERPRINT_CHECK", "BUILD_MATCH", "BUILD_CHECK"):
        _ingest_loader_fingerprint(summary, ev)
    elif ev.event in ("MODULE_LOAD", "HOST_MODULE_LOAD", "MODULE_REFUSED", "MODULE_READY"):
        _ingest_loader_module(summary, ev)
    elif ev.event in ("PROXY_FORWARD", "FORWARD_CHECK", "VERSION_FORWARD"):
        _ingest_loader_forward(summary, ev)
    else:
        _ingest_loader_hooks_and_lifecycle(summary, ev)


def _ingest_loader_startup(summary: LoaderFileSummary, ev: LoaderEvent) -> None:
    summary.startup_events.append(ev)
    f = ev.fields
    summary.process_name = f.get("process_name") or f.get("process") or f.get("exe") or summary.process_name
    pid_val = _parse_int(f.get("pid"))
    if pid_val is not None:
        summary.pid = pid_val
    summary.target_build = f.get("target_build") or f.get("build") or summary.target_build
    if f.get("marker_source"):
        summary.marker_source = f["marker_source"].lower()
    elif _truthy(f.get("marker")):
        summary.marker_source = "file"
    _ingest_loader_startup_tail(summary, ev, f)


def _apply_step_and_log_only(summary: LoaderFileSummary, f: dict[str, str]) -> None:
    step_val = _parse_int(f.get("step"))
    if step_val is not None:
        summary.step_declared = step_val
    if "log_only" in f:
        summary.log_only_declared = _truthy(f.get("log_only"))


def _ingest_loader_startup_tail(summary: LoaderFileSummary, ev: LoaderEvent, f: dict[str, str]) -> None:
    _apply_step_and_log_only(summary, f)
    if _truthy(f.get("build_match")):
        summary.fingerprint_matched = True
        summary.fingerprint_events.append(ev)
    if f.get("hooks") == "0" or f.get("hooks_installed") == "0" or _truthy(f.get("zero_hooks")):
        summary.explicit_zero_hooks_events.append(ev)
    fwd_cnt = _parse_int(f.get("forwarded_calls"))
    if fwd_cnt is not None:
        summary.forwarded_calls_reported = fwd_cnt


def _ingest_loader_marker(summary: LoaderFileSummary, ev: LoaderEvent) -> None:
    summary.marker_events.append(ev)
    f = ev.fields
    if f.get("source"):
        summary.marker_source = f["source"].lower()
    elif not _falsy(f.get("valid")) and f.get("status", "ok").lower() in ("ok", "valid", "read", "loaded"):
        summary.marker_source = summary.marker_source or "file"
    _apply_step_and_log_only(summary, f)
    if f.get("run_id"):
        summary.run_id = f["run_id"]


def _ingest_loader_fingerprint(summary: LoaderFileSummary, ev: LoaderEvent) -> None:
    summary.fingerprint_events.append(ev)
    f = ev.fields
    if f.get("target_build") or f.get("build"):
        summary.target_build = f.get("target_build") or f.get("build")
    if _truthy(f.get("matched")) or _truthy(f.get("build_match")):
        summary.fingerprint_matched = True
    elif _falsy(f.get("matched")) or _falsy(f.get("build_match")):
        summary.fingerprint_matched = False


def _ingest_loader_module(summary: LoaderFileSummary, ev: LoaderEvent) -> None:
    f = ev.fields
    if ev.event == "MODULE_REFUSED" or f.get("status", "").lower() == "refused":
        summary.module_refusals.append(ev)
        if "abi" in f.get("reason", "").lower():
            summary.abi_mismatch_events.append(ev)
        return
    if ev.event == "MODULE_READY":
        summary.module_ready_events.append(ev)
        if f.get("hooks") == "0" or f.get("hooks_installed") == "0" or _truthy(f.get("zero_hooks")):
            summary.explicit_zero_hooks_events.append(ev)
        return
    summary.module_loads.append(ev)
    if f.get("hooks") == "0" or f.get("hooks_installed") == "0" or _truthy(f.get("zero_hooks")):
        summary.explicit_zero_hooks_events.append(ev)


def _ingest_loader_forward(summary: LoaderFileSummary, ev: LoaderEvent) -> None:
    f = ev.fields
    summary.proxy_forward_events.append(ev)
    calls = _parse_int(f.get("calls") or f.get("forwarded_calls"))
    if calls is not None:
        summary.forwarded_calls_reported = max(summary.forwarded_calls_reported or 0, calls)
    if _falsy(f.get("ok")) or _falsy(f.get("forwarded")) or f.get("status", "").lower() in ("failed", "error"):
        summary.proxy_forward_failed.append(ev)


_SIMPLE_LOADER_LIST_ATTRS = {
    "MAP_TABLE_LOAD": "map_table_loads",
    "BRIDGE_ATTACH": "bridge_attaches",
    "BRIDGE_DETACH": "bridge_detaches",
    "BRIDGE_LOCALG_MT": "bridge_localg_mts",
    "BRIDGE_LOG": "bridge_logs",
    "BRIDGE_KV": "bridge_kvs",
    "HEARTBEAT": "heartbeats",
    "ZERO_HOOKS": "explicit_zero_hooks_events",
    "HOOKS_DISABLED": "explicit_zero_hooks_events",
}


def _ingest_hook_check(summary: LoaderFileSummary, ev: LoaderEvent) -> None:
    f = ev.fields
    if f.get("status", "").lower() == "installed":
        summary.hooks_installed.append(ev)
        return
    summary.hooks_refused.append(ev)
    if f.get("reason", "").lower() in ("placeholder_rva", "zero_hooks", "step0_disabled"):
        summary.explicit_zero_hooks_events.append(ev)


def _ingest_shutdown_event(summary: LoaderFileSummary, ev: LoaderEvent) -> None:
    f = ev.fields
    summary.shutdown_events.append(ev)
    reason = f.get("reason", "ok").lower()
    if f.get("hooks_removed") == "0" and f.get("hook_calls") == "0":
        summary.explicit_zero_hooks_events.append(ev)
    if not any(tok in reason for tok in ("refused", "crash", "error", "fail")):
        summary.clean_shutdown_events.append(ev)


def _ingest_loader_hooks_and_lifecycle(summary: LoaderFileSummary, ev: LoaderEvent) -> None:
    f = ev.fields
    if ev.event == "HOOK_CHECK":
        _ingest_hook_check(summary, ev)
    elif (list_attr := _SIMPLE_LOADER_LIST_ATTRS.get(ev.event)) is not None:
        getattr(summary, list_attr).append(ev)
    elif ev.event == "HOOK_CALL":
        summary.hook_calls.append(
            HookCallRecord(
                event=ev,
                hook_id=f.get("hook_id", ""),
                mode=f.get("mode", ""),
                engine_read=f.get("engine_read", "ok"),
                reverse_call=_truthy(f.get("reverse_call")),
                region=f.get("region", ""),
                depth=f.get("depth", ""),
                faction=f.get("faction", ""),
                stock_map=f.get("stock_map", ""),
                chosen_map=f.get("chosen_map", ""),
                override=_truthy(f.get("override")),
                reason=f.get("reason", ""),
            )
        )
    elif ev.event.startswith(("CARRYOVER_", "DF_")) or ev.event == "TACTICAL_RETURN":
        summary.carryover_events.append(ev)
    elif ev.event in ("SHUTDOWN", "CLOSE", "STEP0_CLOSE", "HOST_SHUTDOWN", "LOG_CLOSED"):
        _ingest_shutdown_event(summary, ev)
    if ev.level == "ERROR":
        summary.error_events.append(ev)


def validate_archived_marker(marker_path: Path, expected_step: int) -> list[str]:
    """Validate an optional archived tgwv2_run.marker file against the loader marker contract."""
    issues: list[str] = []
    raw = marker_path.read_bytes()
    if raw.startswith(b"\xef\xbb\xbf"):
        issues.append("tgwv2_run.marker contains UTF-8 BOM (ASCII without BOM required)")
    if b"\r" in raw:
        issues.append("tgwv2_run.marker contains CR/CRLF (LF only required)")
    try:
        text = raw.decode("ascii")
    except UnicodeDecodeError:
        issues.append("tgwv2_run.marker contains non-ASCII bytes")
        return issues

    kv: dict[str, str] = {}
    for line in text.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if "=" not in line:
            issues.append(f"malformed marker line: {line!r}")
            continue
        k, v = line.split("=", 1)
        kv[k.strip()] = v.strip()

    if kv.get("enable") != "1":
        issues.append(f"marker enable={kv.get('enable')!r} (expected '1')")
    if "step" in kv and kv["step"] != str(expected_step):
        issues.append(f"marker step={kv['step']!r} != --step {expected_step}")
    log_dir_val = kv.get("log_dir", "")
    if ".." in log_dir_val or (len(log_dir_val) > MIN_DRIVE_PREFIX_LEN and ":" in log_dir_val[MIN_DRIVE_PREFIX_LEN:]):
        issues.append(f"marker log_dir contains traversal or alternate stream: {log_dir_val!r}")
    return issues


def parse_loader_logs(evidence_dir: Path, cfg: CheckConfig) -> LoaderTrace:
    """Discover and parse all loader logs and minidumps under <evidence>/loader/."""
    loader_dir, exists = resolve_loader_dir(evidence_dir, cfg.loader_dir)
    trace = LoaderTrace(loader_dir=loader_dir)
    if not exists or loader_dir is None:
        return trace

    is_dedicated_dir = loader_dir != evidence_dir
    for child in sorted(loader_dir.iterdir()):
        if not child.is_file():
            continue
        low = child.name.lower()
        if low.endswith(".dmp"):
            trace.minidump_files.append(child)
        elif low == "tgwv2_run.marker":
            trace.marker_file_path = child
            trace.marker_file_issues = validate_archived_marker(child, cfg.step)
        elif low.endswith(".log") and (is_dedicated_dir or LOADER_FILENAME_PID_RE.search(child.name)):
            rel = f"{loader_dir.name}/{child.name}" if is_dedicated_dir else child.name
            trace.files.append(parse_loader_file(child, rel))

    if trace.marker_file_path is None and (evidence_dir / "tgwv2_run.marker").is_file():
        mpath = evidence_dir / "tgwv2_run.marker"
        trace.marker_file_path = mpath
        trace.marker_file_issues = validate_archived_marker(mpath, cfg.step)
    return trace


# ---------------------------------------------------------------------------
# Shared criterion evaluators
# ---------------------------------------------------------------------------


def _select_active_server_loader(bundle: RunBundle) -> LoaderFileSummary | None:
    """Return the loader log matching the final active server PID (or last valid server log)."""
    non_client = [f for f in bundle.loader.files if not f.is_w90_client_name]
    server_files = [f for f in non_client if (f.process_name or "").upper() == EXPECTED_SERVER_EXE]
    if not server_files:
        return non_client[-1] if non_client else None
    launcher_srv_pids = [p.pid for p in bundle.launcher.spawned_processes if p.exe_name.upper() == EXPECTED_SERVER_EXE]
    if launcher_srv_pids:
        final_pid = launcher_srv_pids[-1]
        for lf in server_files:
            if final_pid in (lf.pid, lf.filename_pid):
                return lf
    return server_files[-1]


def _select_tactical_sessions(server: ServerTrace) -> list[InstanceSession]:
    return [inst for inst in server.instances if not inst.is_strategic]


def _select_authoritative_hook_call(
    loader_file: LoaderFileSummary,
    tactical: InstanceSession | None,
) -> HookCallRecord | None:
    """Pick the launch-authoritative forward HOOK_CALL matching the engaged battle."""
    forward = [hc for hc in loader_file.hook_calls if not hc.reverse_call]
    if not forward:
        return None
    if tactical is None or tactical.begin_line.ts is None:
        return forward[-1]
    cutoff = tactical.begin_line.ts + dt.timedelta(seconds=HOOK_CORRELATION_AFTER_S)
    in_time = [hc for hc in forward if hc.event.line.ts is None or hc.event.line.ts <= cutoff]
    return in_time[-1] if in_time else forward[-1]


def _collect_engine_crashes(bundle: RunBundle, reasons: list[str], ev: list[str]) -> None:
    if bundle.crash_in_win:
        reasons.append(f"CrashLog.txt recorded {len(bundle.crash_in_win)} crash(es)")
        for ll in bundle.crash_in_win[:3]:
            _add_evidence(ev, ll)
    if bundle.launcher.exception_lines:
        reasons.append(f"ClientLauncher_0.txt recorded {len(bundle.launcher.exception_lines)} exception/dump line(s)")
        for ll in bundle.launcher.exception_lines[:2]:
            _add_evidence(ev, ll)
    if bundle.launcher.nonzero_exit_lines:
        reasons.append("non-zero process exit in ClientLauncher_0.txt")
        _add_evidence(ev, bundle.launcher.nonzero_exit_lines[0])
    if bundle.server.timeout_disconnects:
        reasons.append(f"server timeout disconnect (TO:1) x{len(bundle.server.timeout_disconnects)}")
        _add_evidence(ev, bundle.server.timeout_disconnects[0])


def _collect_loader_and_abrupt_crashes(bundle: RunBundle, reasons: list[str], ev: list[str]) -> None:
    for lf in bundle.loader.files:
        if lf.crash_events:
            reasons.append(f"loader crash event in {lf.rel_name} ({lf.crash_events[0].event})")
            for cev in lf.crash_events[:2]:
                _add_evidence(ev, cev.line)
    if bundle.loader.minidump_files:
        names = ", ".join(p.name for p in bundle.loader.minidump_files[:3])
        reasons.append(f"crash minidump file(s) present: {names}")
    if not reasons and bundle.client.present and bundle.client.main_loop_exit is None and bundle.client.phases:
        last_phase = bundle.client.phases[-1]
        if last_phase.deactivate_line is None and 0 <= last_phase.max_load_state < LOAD_STATE_PRELOAD:
            reasons.append(
                f"LogFile_0.txt ended abruptly at LoadServiceState: {last_phase.max_load_state} without Deactivate"
            )
            _add_evidence(ev, bundle.client.last_line)


def eval_c0_crash(bundle: RunBundle) -> CriterionResult:
    """C0: Zero crashes, exceptions, minidumps, or timeout disconnects across engine & loader."""
    reasons: list[str] = []
    ev: list[str] = []
    _collect_engine_crashes(bundle, reasons, ev)
    _collect_loader_and_abrupt_crashes(bundle, reasons, ev)

    if reasons:
        return CriterionResult("C0", "No crash, dump, or fatal disconnect", "FAIL", "CRASH", "; ".join(reasons), ev)

    has_any_log = any(
        (bundle.client.present, bundle.launcher.present, bundle.server.present, bool(bundle.loader.files))
    )
    if not has_any_log:
        return CriterionResult(
            "C0", "No crash, dump, or fatal disconnect", "INCONCLUSIVE", "NO_LOGS", "No log files found"
        )

    _add_evidence(ev, bundle.launcher.exiting_line)
    _add_evidence(ev, bundle.client.main_loop_exit)
    return CriterionResult(
        "C0",
        "No crash, dump, or fatal disconnect",
        "PASS",
        "OK",
        "Zero crashes, exceptions, minidumps, or TO:1 disconnects in run window",
        ev,
    )


def _check_single_loader_file(
    lf: LoaderFileSummary,
    own_pids: set[int],
    other_pids: set[int],
    seen_pids: set[int],
    ev: list[str],
) -> tuple[str, str] | None:
    err: tuple[str, str] | None = None
    expected_exe = EXPECTED_CLIENT_EXE if lf.is_w90_client_name else EXPECTED_SERVER_EXE
    expected_label = "ClientG64.exe" if lf.is_w90_client_name else "InstanceServerG64.exe"
    if lf.malformed_lines:
        _add_evidence(ev, lf.malformed_lines[0])
        err = ("MALFORMED_LOADER_LOG", f"{lf.rel_name} has {len(lf.malformed_lines)} malformed line(s)")
    elif not lf.startup_events:
        err = ("LOADER_NO_BANNER", f"{lf.rel_name} missing startup/load banner")
    else:
        _add_evidence(ev, lf.startup_events[0].line)
        if len(lf.startup_events) > 1:
            _add_evidence(ev, lf.startup_events[1].line)
            err = ("DUPLICATE_LOAD", f"{lf.rel_name} logged {len(lf.startup_events)} startup banners in one process")
        elif (lf.process_name or "").upper() != expected_exe:
            err = (
                "WRONG_PROCESS",
                f"loader attached to wrong process '{lf.process_name}' (expected {expected_label})",
            )
        elif lf.pid is not None and lf.filename_pid is not None and lf.pid != lf.filename_pid:
            err = ("PID_MISMATCH", f"{lf.rel_name} filename PID {lf.filename_pid} != logged PID {lf.pid}")
        else:
            err = _check_loader_pid_crossref(lf, own_pids, other_pids, seen_pids)
    return err


def _check_loader_pid_crossref(
    lf: LoaderFileSummary,
    own_pids: set[int],
    other_pids: set[int],
    seen_pids: set[int],
) -> tuple[str, str] | None:
    eff_pid = lf.pid if lf.pid is not None else lf.filename_pid
    if eff_pid is None:
        return None
    role = "client" if lf.is_w90_client_name else "server"
    if eff_pid in seen_pids:
        return ("DUPLICATE_LOAD", f"multiple loader logs for {role} PID {eff_pid}")
    seen_pids.add(eff_pid)
    if eff_pid in other_pids:
        return ("WRONG_PROCESS", f"loader PID {eff_pid} matches non-{role} process in ClientLauncher_0.txt")
    if own_pids and eff_pid not in own_pids:
        return ("PID_MISMATCH", f"loader PID {eff_pid} not found among {role} PIDs {sorted(own_pids)}")
    return None


def _check_loader_process_and_multiplicity(bundle: RunBundle, ev: list[str]) -> tuple[str, str] | None:
    """Validate process name, single-load per PID, and PID cross-check against ClientLauncher."""
    all_pids = {p.pid for p in bundle.launcher.spawned_processes}
    launcher_srv_pids = {p.pid for p in bundle.launcher.spawned_processes if p.exe_name.upper() == EXPECTED_SERVER_EXE}
    launcher_cli_pids = {p.pid for p in bundle.launcher.spawned_processes if p.exe_name.upper() == EXPECTED_CLIENT_EXE}
    seen_srv_pids: set[int] = set()
    seen_cli_pids: set[int] = set()
    srv_count = 0
    cli_count = 0

    for lf in bundle.loader.files:
        if lf.is_w90_client_name:
            cli_count += 1
            own_pids, other_pids, seen = launcher_cli_pids, all_pids - launcher_cli_pids, seen_cli_pids
        else:
            srv_count += 1
            own_pids, other_pids, seen = launcher_srv_pids, all_pids - launcher_srv_pids, seen_srv_pids
        err = _check_single_loader_file(lf, own_pids, other_pids, seen, ev)
        if err is not None:
            return err

    if srv_count > max(1, len(launcher_srv_pids)):
        return (
            "DUPLICATE_LOAD",
            f"saw {srv_count} server loader logs vs {max(1, len(launcher_srv_pids))} server launch(es)",
        )
    if cli_count > max(1, len(launcher_cli_pids)):
        return (
            "DUPLICATE_LOAD",
            f"saw {cli_count} client loader logs vs {max(1, len(launcher_cli_pids))} client launch(es)",
        )
    return None


def _check_loader_marker_rules(bundle: RunBundle, lf: LoaderFileSummary) -> tuple[str, str] | None:
    checks: tuple[tuple[bool, str, str], ...] = (
        (lf.marker_source is None, "MARKER_NOT_READ", f"{lf.rel_name} did not confirm reading tgwv2_run.marker"),
        (
            bundle.cfg.step == STEP_LOAD_ONLY and lf.marker_source == "env",
            "ENV_ACTIVATION_FORBIDDEN",
            "Step 0 forbids environment activation (marker_source=env)",
        ),
        (
            lf.step_declared is not None and lf.step_declared != bundle.cfg.step,
            "STEP_MISMATCH",
            f"loader logged step={lf.step_declared} != requested --step {bundle.cfg.step}",
        ),
        (
            lf.filename_step is not None and lf.step_declared is not None and lf.filename_step != lf.step_declared,
            "STEP_MISMATCH",
            f"{lf.rel_name} filename step={lf.filename_step} != logged step={lf.step_declared}",
        ),
        (
            bool(lf.is_w90_step0_name and lf.run_id and not W90_RUN_ID_RE.match(lf.run_id)),
            "INVALID_RUN_ID",
            f"step0 log run_id={lf.run_id!r} does not match P[1-9][0-9]*[a-z]?",
        ),
        (bool(bundle.loader.marker_file_issues), "MARKER_INVALID", "; ".join(bundle.loader.marker_file_issues)),
    )
    for failed, code, msg in checks:
        if failed:
            return (code, msg)
    return None


def _check_loader_build_and_module_rules(bundle: RunBundle, lf: LoaderFileSummary) -> tuple[str, str] | None:
    if lf.is_w90_client_name:
        expected_mod = EXPECTED_CLIENT_MODULE_NAME
    else:
        expected_mod = EXPECTED_BRIDGE_MODULE_NAME if bundle.cfg.step == STEP_LUA_BRIDGE else EXPECTED_MODULE_NAME
    fp_reason = lf.fingerprint_events[0].fields.get("reason", "mismatch") if lf.fingerprint_events else "mismatch"
    ref_reason = lf.module_refusals[0].fields.get("reason", "refused") if lf.module_refusals else "refused"
    loaded_names = {m.fields.get("name", "").upper() for m in lf.module_loads}
    checks: tuple[tuple[bool, str, str], ...] = (
        (lf.fingerprint_matched is False, "FINGERPRINT_MISMATCH", f"build fingerprint check failed ({fp_reason})"),
        (lf.fingerprint_matched is not True, "NO_FINGERPRINT_CHECK", f"{lf.rel_name} missing fingerprint confirmation"),
        (
            lf.target_build is not None and lf.target_build != EXPECTED_BUILD_ID,
            "WRONG_BUILD_PIN",
            f"loader target_build={lf.target_build} != expected {EXPECTED_BUILD_ID}",
        ),
        (bool(lf.abi_mismatch_events), "ABI_MISMATCH", "host/module ABI version mismatch"),
        (bool(lf.module_refusals), "MODULE_REFUSED", f"module refused by host ({ref_reason})"),
        (
            not lf.module_loads or (bool(loaded_names) and expected_mod not in loaded_names),
            "MODULE_NOT_LOADED",
            f"{expected_mod} module load not recorded in {lf.rel_name}",
        ),
    )
    for failed, code, msg in checks:
        if failed:
            return (code, msg)
    return None


def _check_loader_marker_build_module(
    bundle: RunBundle, lf: LoaderFileSummary, ev: list[str]
) -> tuple[str, str] | None:
    """Validate marker read, build fingerprint match, and module/ABI load on active loader log."""
    if lf.marker_events:
        _add_evidence(ev, lf.marker_events[0].line)
    if lf.fingerprint_events:
        _add_evidence(ev, lf.fingerprint_events[0].line)
    if lf.module_loads:
        _add_evidence(ev, lf.module_loads[0].line)
    if lf.module_refusals:
        _add_evidence(ev, lf.module_refusals[0].line)

    marker_err = _check_loader_marker_rules(bundle, lf)
    return marker_err if marker_err is not None else _check_loader_build_and_module_rules(bundle, lf)


def _check_client_loader_files(
    bundle: RunBundle,
    client_files: list[LoaderFileSummary],
    ev: list[str],
) -> tuple[str, str] | None:
    for clf in client_files:
        cli_err = _check_loader_marker_rules(bundle, clf) or _check_loader_build_and_module_rules(bundle, clf)
        if cli_err is not None:
            if clf.module_refusals:
                _add_evidence(ev, clf.module_refusals[0].line)
            return cli_err
        if clf.hooks_refused:
            _add_evidence(ev, clf.hooks_refused[0].line)
            reason = clf.hooks_refused[0].fields.get("reason", "refused")
            return ("CLIENT_NOT_ARMED", f"{clf.rel_name} client hooks refused ({reason})")
        if not any(h.fields.get("hook_id") == EXPECTED_CLIENT_HOOK_ID for h in clf.hooks_installed):
            if clf.startup_events:
                _add_evidence(ev, clf.startup_events[0].line)
            return ("CLIENT_NOT_ARMED", f"{clf.rel_name} missing installed {EXPECTED_CLIENT_HOOK_ID}")
    return None


def eval_c1_loader_attach(bundle: RunBundle) -> CriterionResult:
    """C1: Loader attached once in InstanceServerG64.exe, read marker, matched build 17044257, loaded module."""
    name = "Loader attached once in right process (marker, build pin, module)"
    ev: list[str] = []
    if not bundle.loader.files:
        loc = str(bundle.loader.loader_dir) if bundle.loader.loader_dir else "<evidence>/loader/"
        has_engine = bundle.server.present or bundle.client.present or bundle.launcher.present
        if not has_engine:
            return CriterionResult("C1", name, "INCONCLUSIVE", "NO_LOGS", f"No engine logs and no loader logs in {loc}")
        return CriterionResult(
            "C1",
            name,
            "FAIL",
            "LOADER_NOT_LOADED",
            f"Game ran, but zero loader logs found in {loc} (DLL did not attach or WINEDLLOVERRIDES not active)",
        )

    proc_err = _check_loader_process_and_multiplicity(bundle, ev)
    if proc_err is not None:
        return CriterionResult("C1", name, "FAIL", proc_err[0], proc_err[1], ev)

    lf = _select_active_server_loader(bundle)
    if lf is None:
        return CriterionResult("C1", name, "FAIL", "LOADER_NOT_LOADED", "No valid server loader log selected", ev)

    client_files = [f for f in bundle.loader.files if f.is_w90_client_name]
    detail_err = _check_loader_marker_build_module(bundle, lf, ev) or _check_client_loader_files(
        bundle, client_files, ev
    )
    if detail_err is not None:
        return CriterionResult("C1", name, "FAIL", detail_err[0], detail_err[1], ev)

    expected_mod = EXPECTED_BRIDGE_MODULE_NAME if bundle.cfg.step == STEP_LUA_BRIDGE else EXPECTED_MODULE_NAME
    server_count = len(bundle.loader.files) - len(client_files)
    restart_note = f"; {server_count} server PIDs across restart" if server_count > 1 else ""
    client_note = f"; {len(client_files)} client log(s)" if client_files else ""
    return CriterionResult(
        "C1",
        name,
        "PASS",
        "OK",
        f"Attached once in {lf.process_name} (PID {lf.pid}), marker={lf.marker_source}, "
        f"build={lf.target_build or EXPECTED_BUILD_ID} matched, {expected_mod} loaded{restart_note}{client_note}",
        ev,
    )


def _check_loader_shutdown_outcome(
    bundle: RunBundle, lf: LoaderFileSummary | None, code: str, name: str, ev: list[str]
) -> CriterionResult:
    if lf is None:
        return CriterionResult(code, name, "FAIL", "LOADER_NOT_LOADED", "No loader log to verify shutdown", ev)
    if lf.clean_shutdown_events:
        reason = lf.clean_shutdown_events[-1].fields.get("reason", "clean")
        return CriterionResult(code, name, "PASS", "OK", f"Clean game exit and loader shutdown ({reason})", ev)
    if lf.shutdown_events:
        bad_reason = lf.shutdown_events[-1].fields.get("reason", "unclean")
        return CriterionResult(
            code, name, "FAIL", "LOADER_UNCLEAN_SHUTDOWN", f"Loader shutdown reason={bad_reason}", ev
        )

    launcher_killed_cleanly = (
        bundle.launcher.server_terminated_by_launcher is not None
        and bool(bundle.launcher.server_exit0_lines)
        and bundle.client.main_loop_exit is not None
    )
    if launcher_killed_cleanly:
        _add_evidence(ev, bundle.launcher.server_terminated_by_launcher)
        armed_steps = (STEP_WATCH_ONLY, STEP_MAP_SWAP, STEP_LUA_BRIDGE, STEP_CARRYOVER)
        if (lf.armed_observer and bundle.cfg.step in armed_steps) or bundle.cfg.allow_launcher_terminate:
            step_labels = {
                STEP_WATCH_ONLY: "Step 1 observer",
                STEP_MAP_SWAP: "Step 2 swapper",
                STEP_LUA_BRIDGE: "Step 3 Lua bridge",
                STEP_CARRYOVER: "Step 4 carry-over stack",
            }
            step_label = step_labels.get(bundle.cfg.step, f"Step {bundle.cfg.step}")
            detail = (
                f"Clean game exit; armed {step_label} flushed all records before launcher termination (0x0)"
                if lf.armed_observer and bundle.cfg.step in armed_steps
                else "Clean game exit; ClientLauncher terminated server (0x0) (--allow-launcher-terminate)"
            )
            return CriterionResult(code, name, "PASS", "OK", detail, ev)
        return CriterionResult(
            code,
            name,
            "INCONCLUSIVE",
            "TERMINATED_NO_LOADER_SHUTDOWN",
            "Loader log lacks SHUTDOWN/CLOSE line; ClientLauncher terminated server (0x0) after clean client exit "
            "(TerminateProcess skips atexit/DLL_PROCESS_DETACH; verify host close path or --allow-launcher-terminate)",
            ev,
        )
    return CriterionResult(
        code,
        name,
        "FAIL",
        "LOADER_NO_SHUTDOWN",
        f"{lf.rel_name} ended without SHUTDOWN/CLOSE event (hung or killed abnormally)",
        ev,
    )


def eval_loader_and_game_shutdown(bundle: RunBundle, code: str) -> CriterionResult:
    """Verify clean game exit (Main_Loop + launcher code 0) and clean loader shutdown."""
    name = "Clean game exit & loader shutdown"
    ev: list[str] = []
    lf = _select_active_server_loader(bundle)
    has_engine = bundle.client.present or bundle.launcher.present

    _add_evidence(ev, bundle.client.main_loop_exit)
    _add_evidence(ev, bundle.launcher.exiting_line)
    if lf is not None and lf.shutdown_events:
        _add_evidence(ev, lf.shutdown_events[-1].line)

    if not has_engine:
        return CriterionResult(
            code,
            name,
            "INCONCLUSIVE",
            "MISSING_ENGINE_LOGS",
            "Engine logs (LogFile_0.txt / ClientLauncher_0.txt) absent; cannot verify clean game exit",
            ev,
        )

    engine_issues: list[str] = []
    if bundle.client.present and bundle.client.main_loop_exit is None:
        engine_issues.append("LogFile_0.txt missing Main_Loop -- Falling out of Main_Loop")
    if bundle.launcher.present and bundle.launcher.exiting_line is None:
        engine_issues.append("ClientLauncher_0.txt missing ClientLauncher -- Exiting")
    if bundle.launcher.present and not bundle.launcher.server_exit0_lines:
        engine_issues.append("ClientLauncher_0.txt missing InstanceServerG64 exit code 0")
    if engine_issues:
        return CriterionResult(code, name, "FAIL", "UNCLEAN_EXIT", "; ".join(engine_issues), ev)

    return _check_loader_shutdown_outcome(bundle, lf, code, name, ev)


def eval_hygiene(bundle: RunBundle, code: str) -> CriterionResult:
    """Verify zero unexpected engine/loader errors and zero outbound crash uploads."""
    name = "Error & safety hygiene"
    ev: list[str] = []
    if not bundle.errors.any_present and not bundle.launcher.present and not bundle.loader.files:
        return CriterionResult(code, name, "INCONCLUSIVE", "NO_LOGS", "No error or launcher logs found")

    issues: list[str] = []
    if bundle.errors.srv_errors:
        issues.append(f"{len(bundle.errors.srv_errors)} unexpected InstanceErrorLog_16000 line(s)")
        for ll in bundle.errors.srv_errors[:MAX_ERRORS_SHOWN]:
            _add_evidence(ev, ll)
    if bundle.errors.cli_errors:
        issues.append(f"{len(bundle.errors.cli_errors)} severe LogFileErrors_0 line(s)")
        for ll in bundle.errors.cli_errors[:MAX_ERRORS_SHOWN]:
            _add_evidence(ev, ll)
    if bundle.launcher.upload_contact_lines:
        issues.append("outbound crash upload detected in ClientLauncher_0.txt")
        _add_evidence(ev, bundle.launcher.upload_contact_lines[0])
    for lf in bundle.loader.files:
        if lf.error_events:
            issues.append(f"{len(lf.error_events)} loader ERROR event(s) in {lf.rel_name}")
            _add_evidence(ev, lf.error_events[0].line)

    if issues:
        return CriterionResult(code, name, "FAIL", "HYGIENE_ERROR", "; ".join(issues), ev)

    _add_evidence(ev, bundle.launcher.exiting_line)
    return CriterionResult(
        code,
        name,
        "PASS",
        "OK",
        "Zero unexpected engine/loader errors and zero outbound crash uploads",
        ev,
    )


# ---------------------------------------------------------------------------
# Step 0 evaluators (load only)
# ---------------------------------------------------------------------------


def eval_s0_c2_proxy_forward(bundle: RunBundle) -> CriterionResult:
    """Step 0 C2: Verify proxy version.dll forwarded calls safely."""
    name = "Proxy version.dll forwarded calls safely"
    ev: list[str] = []
    lf = _select_active_server_loader(bundle)

    if lf is None:
        return CriterionResult(
            "C2",
            name,
            "FAIL",
            "LOADER_NOT_LOADED",
            "No loader log found; cannot verify proxy version.dll was loaded or forwarded calls",
        )

    if lf.proxy_forward_failed:
        _add_evidence(ev, lf.proxy_forward_failed[0].line)
        return CriterionResult("C2", name, "FAIL", "PROXY_FORWARD_FAILED", "Loader reported proxy forward failure", ev)

    direct_ok = False
    if lf.proxy_forward_events or (lf.forwarded_calls_reported or 0) > 0:
        direct_ok = True
        if lf.proxy_forward_events:
            _add_evidence(ev, lf.proxy_forward_events[0].line)
        elif lf.startup_events:
            _add_evidence(ev, lf.startup_events[0].line)

    srv_ver = [v for v in bundle.launcher.version_checks if v.exe_name.upper() == EXPECTED_SERVER_EXE]
    if srv_ver:
        _add_evidence(ev, srv_ver[-1].line)
    if bundle.server.instances:
        _add_evidence(ev, bundle.server.instances[0].begin_line)

    if direct_ok:
        extra = f"; engine also reported Version {srv_ver[-1].version}" if srv_ver else ""
        return CriterionResult("C2", name, "PASS", "OK", f"Direct proxy forwarding confirmed in loader log{extra}", ev)

    if srv_ver and (bundle.server.present or bundle.client.present):
        return CriterionResult(
            "C2",
            name,
            "PASS",
            "OK",
            f"Indirect proof: loader attached and server booted past version query (Version {srv_ver[-1].version}) "
            "without export failure (loader log did not emit explicit forward-call counter)",
            ev,
        )

    if bundle.server.instances and bundle.client.present:
        return CriterionResult(
            "C2",
            name,
            "PASS",
            "OK",
            "Indirect proof: loader attached and server/client booted normally (no explicit forward counter)",
            ev,
        )

    return CriterionResult(
        "C2",
        name,
        "INCONCLUSIVE",
        "NO_FORWARD_PROOF",
        "Neither explicit loader forward event nor ClientLauncher/server startup evidence found",
        ev,
    )


def _check_s0_unexpected_hooks(lf: LoaderFileSummary, ev: list[str]) -> tuple[str, str] | None:
    if lf.hooks_installed:
        _add_evidence(ev, lf.hooks_installed[0].line)
        hid = lf.hooks_installed[0].fields.get("hook_id")
        return ("STEP0_UNEXPECTED_HOOK", f"Step 0 must install 0 hooks, saw HOOK_CHECK status=installed ({hid})")
    if lf.hook_calls:
        _add_evidence(ev, lf.hook_calls[0].event.line)
        return ("STEP0_UNEXPECTED_HOOK", f"Step 0 must not invoke hooks, saw {len(lf.hook_calls)} HOOK_CALL(s)")
    for hb in lf.heartbeats:
        if (_parse_int(hb.fields.get("hooks_installed")) or 0) > 0 or (
            _parse_int(hb.fields.get("hook_calls")) or 0
        ) > 0:
            _add_evidence(ev, hb.line)
            return ("STEP0_UNEXPECTED_HOOK", "Heartbeat reported non-zero hooks/calls in Step 0")
    return None


def _check_s0_gameplay_divergence(bundle: RunBundle, ev: list[str]) -> tuple[str, str] | None:
    if bundle.server.all_lua_switches:
        _add_evidence(ev, bundle.server.all_lua_switches[0][1])
        return ("GAMEPLAY_DIVERGENCE", "Unexpected LuaAPI_Switch_Instance in Step 0 run")
    for tac in _select_tactical_sessions(bundle.server):
        if tac.set_region_info is not None and tac.set_region_info[3] != tac.instance_name:
            _add_evidence(ev, tac.set_region_line)
            _add_evidence(ev, tac.begin_line)
            return ("GAMEPLAY_DIVERGENCE", f"Step 0 loaded {tac.instance_name} != requested {tac.set_region_info[3]}")
        if (
            tac.set_region_info is not None
            and tac.player_loads
            and not any(p.player.upper() == "AIPLAYER" for p in tac.player_loads)
        ):
            _add_evidence(ev, tac.player_loads[0].line)
            return ("GAMEPLAY_DIVERGENCE", f"Campaign battle {tac.instance_name} in Step 0 lost AIPLAYER")
    return None


def eval_s0_c3_zero_hooks_stock(bundle: RunBundle) -> CriterionResult:
    """Step 0 C3: Confirm explicit zero hooks, zero calls, and no gameplay divergence."""
    name = "Zero hooks installed & no gameplay change"
    ev: list[str] = []
    lf = _select_active_server_loader(bundle)
    if lf is None:
        return CriterionResult("C3", name, "FAIL", "LOADER_NOT_LOADED", "No loader log to verify zero hooks")

    err = _check_s0_unexpected_hooks(lf, ev) or _check_s0_gameplay_divergence(bundle, ev)
    if err is not None:
        return CriterionResult("C3", name, "FAIL", err[0], err[1], ev)

    if lf.explicit_zero_hooks_events:
        _add_evidence(ev, lf.explicit_zero_hooks_events[0].line)
        return CriterionResult(
            "C3", name, "PASS", "OK", "Explicit zero-hooks evidence recorded; zero hook calls or gameplay changes", ev
        )
    if lf.hooks_refused:
        _add_evidence(ev, lf.hooks_refused[0].line)
        return CriterionResult(
            "C3", name, "PASS", "OK", "Zero hooks installed (all hook entries refused/disabled); zero calls", ev
        )
    return CriterionResult(
        "C3",
        name,
        "FAIL",
        "NO_ZERO_HOOKS_PROOF",
        "Loader log lacked explicit zero-hooks confirmation (expected ZERO_HOOKS, hooks=0, or refused placeholder_rva)",
        ev,
    )


# ---------------------------------------------------------------------------
# Step 1 evaluators (watch only / spy mode)
# ---------------------------------------------------------------------------


def _check_spy_mode_flags(lf: LoaderFileSummary) -> tuple[str, str] | None:
    for mr in lf.module_ready_events:
        mode = mr.fields.get("mode", "").lower()
        if mode and mode != "spy":
            return ("NOT_SPY_MODE", f"MODULE_READY reported mode={mode!r} (Step 1 requires spy)")
        if _falsy(mr.fields.get("log_only")):
            return ("NOT_SPY_MODE", "MODULE_READY reported log_only=no in Step 1")
        if mr.fields.get("engine_binding", "ready").lower() != "ready":
            return ("ENGINE_BINDING_UNAVAILABLE", "engine_binding not ready in Step 1")
    for ml in lf.module_loads:
        if ml.fields.get("name", "").upper() == EXPECTED_MODULE_NAME and _falsy(ml.fields.get("log_only")):
            return ("NOT_SPY_MODE", "MODULE_LOAD reported log_only=no in Step 1")
    return None


def _select_loader_with_hook_evidence(
    bundle: RunBundle,
    name: str,
) -> tuple[LoaderFileSummary | None, list[str], CriterionResult | None]:
    ev: list[str] = []
    lf = _select_active_server_loader(bundle)
    if lf is None:
        return None, ev, CriterionResult("C2", name, "FAIL", "LOADER_NOT_LOADED", "No loader log found")
    if lf.hooks_installed:
        _add_evidence(ev, lf.hooks_installed[0].line)
    elif lf.hooks_refused:
        _add_evidence(ev, lf.hooks_refused[0].line)
    return lf, ev, None


def eval_s1_c2_spy_hook_installed(bundle: RunBundle) -> CriterionResult:
    """Step 1 C2: Watch hook installed in log-only spy mode."""
    name = "Watch hook installed in spy (log-only) mode"
    lf, ev, missing = _select_loader_with_hook_evidence(bundle, name)
    if missing is not None or lf is None:
        return missing or CriterionResult("C2", name, "FAIL", "LOADER_NOT_LOADED", "No loader log found")
    if lf.module_ready_events:
        _add_evidence(ev, lf.module_ready_events[0].line)
    if lf.map_table_loads:
        _add_evidence(ev, lf.map_table_loads[0].line)

    installed_ids = {h.fields.get("hook_id", "") for h in lf.hooks_installed}
    if EXPECTED_HOOK_ID not in installed_ids:
        reason = lf.hooks_refused[0].fields.get("reason", "missing") if lf.hooks_refused else "not_logged"
        return CriterionResult(
            "C2", name, "FAIL", "HOOK_NOT_INSTALLED", f"{EXPECTED_HOOK_ID} not installed ({reason})", ev
        )

    mode_err = _check_spy_mode_flags(lf)
    if mode_err is not None:
        return CriterionResult("C2", name, "FAIL", mode_err[0], mode_err[1], ev)

    return CriterionResult("C2", name, "PASS", "OK", f"{EXPECTED_HOOK_ID} installed in log-only spy mode", ev)


def _check_s1_forward_calls(
    lf: LoaderFileSummary, ev: list[str]
) -> tuple[list[HookCallRecord], tuple[str, str] | None]:
    overridden = [hc for hc in lf.hook_calls if hc.override or hc.reason == "override_applied"]
    if overridden:
        _add_evidence(ev, overridden[0].event.line)
        return [], ("STEP1_UNEXPECTED_OVERRIDE", f"Step 1 altered map -> {overridden[0].chosen_map}")
    forward = [hc for hc in lf.hook_calls if not hc.reverse_call]
    if not forward:
        _add_evidence(ev, lf.hook_calls[0].event.line)
        return [], ("ONLY_REVERSE_CALLS", "Saw only Call-3 reverse passthrough calls, no forward lookup")
    bad_read = [hc for hc in forward if hc.engine_read.lower() != "ok"]
    if bad_read:
        _add_evidence(ev, bad_read[0].event.line)
        return [], ("ENGINE_READ_FAILED", f"Forward HOOK_CALL failed engine read ({bad_read[0].engine_read})")
    missing_map = [
        hc for hc in forward if not hc.stock_map or hc.stock_map.lower() in ("null", "unknown", "unreadable")
    ]
    if missing_map:
        _add_evidence(ev, missing_map[0].event.line)
        return [], ("STOCK_MAP_UNREADABLE", f"Forward HOOK_CALL unreadable stock_map ({missing_map[0].stock_map!r})")
    return forward, None


def eval_s1_c3_watch_logged_no_change(bundle: RunBundle) -> CriterionResult:
    """Step 1 C3: Loader logged requested map(s) via HOOK_CALL with zero overrides."""
    name = "Loader logged requested map with zero changes made"
    ev: list[str] = []
    lf = _select_active_server_loader(bundle)
    if lf is None:
        return CriterionResult("C3", name, "FAIL", "LOADER_NOT_LOADED", "No loader log found")
    if not lf.hook_calls:
        return CriterionResult(
            "C3",
            name,
            "INCONCLUSIVE",
            "NO_HOOK_CALL",
            "Watch hook installed, but zero HOOK_CALL events fired (no Engage/preview reached Get_Instance_Data)",
        )

    forward, err = _check_s1_forward_calls(lf, ev)
    if err is not None:
        return CriterionResult("C3", name, "FAIL", err[0], err[1], ev)

    for hc in forward[:3]:
        _add_evidence(ev, hc.event.line)
    rev_count = len(lf.hook_calls) - len(forward)
    return CriterionResult(
        "C3",
        name,
        "PASS",
        "OK",
        f"Logged {len(forward)} forward HOOK_CALL(s) (+{rev_count} rev), "
        f"stock_map={forward[-1].stock_map}, 0 overrides",
        ev,
    )


def _check_s1_region_fields(tac: InstanceSession, auth_hc: HookCallRecord, logged_stock: str) -> tuple[str, str] | None:
    if tac.set_region_info is None:
        return None
    _, srv_region, srv_front, srv_inst, srv_marker = tac.set_region_info
    f = auth_hc.event.fields
    checks: tuple[tuple[bool, str, str], ...] = (
        (srv_inst != logged_stock, "MAP_MISMATCH", f"Set_Current_Tactical_Region logged {srv_inst} != {logged_stock}"),
        (
            bool(f.get("rida")) and _parse_int(f["rida"]) not in (None, srv_region),
            "REGION_MISMATCH",
            f"Loader rida={f.get('rida')} != server STRATEGIC_REGION_{srv_region}",
        ),
        (
            bool(f.get("front")) and _parse_int(f["front"]) not in (None, srv_front),
            "FRONT_MISMATCH",
            f"Loader front={f.get('front')} != server Front {srv_front}",
        ),
        (
            srv_marker is not None and bool(f.get("marker")) and _parse_int(f["marker"]) not in (None, srv_marker),
            "MARKER_MISMATCH",
            f"Loader marker={f.get('marker')} != server MarkerIndex {srv_marker}",
        ),
    )
    for failed, code, msg in checks:
        if failed:
            return (code, msg)
    return None


def _check_s1_map_equality(
    bundle: RunBundle, tac: InstanceSession, auth_hc: HookCallRecord, ev: list[str]
) -> tuple[str, str] | None:
    logged_stock = auth_hc.stock_map.upper()
    if bundle.cfg.expected_stock_map and logged_stock != bundle.cfg.expected_stock_map.upper():
        return ("MAP_MISMATCH", f"Loader stock_map {logged_stock} != expected {bundle.cfg.expected_stock_map.upper()}")
    if tac.instance_name != logged_stock:
        return ("MAP_MISMATCH", f"Loader logged stock_map={logged_stock}, but server loaded {tac.instance_name}")
    reg_err = _check_s1_region_fields(tac, auth_hc, logged_stock)
    if reg_err is not None:
        return reg_err
    if bundle.client.present:
        tac_phases = [p for p in bundle.client.phases if p.kind == "tactical"]
        if not tac_phases:
            return ("CLIENT_LOAD_FAILED", "Client LogFile_0.txt never loaded a tactical map")
        _add_evidence(ev, tac_phases[0].start_line)
        _add_evidence(ev, tac_phases[0].done_line)
        if tac_phases[0].deactivate_line is None or tac_phases[0].done_line is None:
            return ("CLIENT_LOAD_FAILED", "Client tactical map load did not reach Deactivate/Done!")
    return None


def eval_s1_c4_map_matches_game(bundle: RunBundle) -> CriterionResult:
    """Step 1 C4: Logged stock_map matches the map the game logs actually loaded."""
    name = "Logged map matches game's loaded map (no change)"
    ev: list[str] = []
    if not bundle.server.present:
        return CriterionResult("C4", name, "INCONCLUSIVE", "MISSING_ENGINE_LOGS", "InstanceLog_16000.txt missing")

    tacticals = _select_tactical_sessions(bundle.server)
    if not tacticals:
        return CriterionResult(
            "C4", name, "INCONCLUSIVE", "NO_TACTICAL_BATTLE", "No tactical battle began in InstanceLog_16000.txt"
        )
    if bundle.server.all_lua_switches or len(tacticals) > 1:
        if bundle.server.all_lua_switches:
            _add_evidence(ev, bundle.server.all_lua_switches[0][1])
        if len(tacticals) > 1:
            _add_evidence(ev, tacticals[1].begin_line)
        return CriterionResult(
            "C4", name, "FAIL", "MID_BATTLE_SWITCH", f"Unexpected {len(tacticals)} tactical load(s) or switch", ev
        )

    tac = tacticals[0]
    _add_evidence(ev, tac.set_region_line)
    _add_evidence(ev, tac.begin_line)

    lf = _select_active_server_loader(bundle)
    auth_hc = _select_authoritative_hook_call(lf, tac) if lf is not None else None
    if auth_hc is None:
        return CriterionResult(
            "C4", name, "FAIL", "NO_HOOK_CALL", "No forward HOOK_CALL available to compare against game log", ev
        )
    _add_evidence(ev, auth_hc.event.line)

    logged_stock = auth_hc.stock_map.upper()
    eq_err = _check_s1_map_equality(bundle, tac, auth_hc, ev)
    if eq_err is not None:
        return CriterionResult("C4", name, "FAIL", eq_err[0], eq_err[1], ev)

    return CriterionResult(
        "C4",
        name,
        "PASS",
        "OK",
        f"Loader stock_map {logged_stock} matches server Begin instance & Set_Current_Tactical_Region (no change)",
        ev,
    )


# ---------------------------------------------------------------------------
# Step 2 evaluators (map swap / live override)
# ---------------------------------------------------------------------------


def _check_s2_override_decision(
    bundle: RunBundle, lf: LoaderFileSummary, auth_hc: HookCallRecord, ev: list[str]
) -> tuple[str, str] | None:
    rev_overrode = [hc for hc in lf.hook_calls if hc.reverse_call and hc.override]
    if rev_overrode:
        _add_evidence(ev, rev_overrode[0].event.line)
        return ("REVERSE_CALL_OVERRIDDEN", "Call-3 reverse lookup was illegally overridden")
    low_depth_overrode = [
        hc
        for hc in lf.hook_calls
        if hc.override and (_parse_int(hc.depth) is not None and _parse_int(hc.depth) < MIN_SWAP_DEPTH)
    ]
    if low_depth_overrode:
        _add_evidence(ev, low_depth_overrode[0].event.line)
        return (
            "DEPTH_LT_1_OVERRIDDEN",
            f"Illegal override at depth={low_depth_overrode[0].depth} (< {MIN_SWAP_DEPTH})",
        )
    checks: tuple[tuple[bool, str, str], ...] = (
        (
            auth_hc.engine_read.lower() != "ok",
            "ENGINE_READ_FAILED",
            f"HOOK_CALL engine read failed ({auth_hc.engine_read})",
        ),
        (
            not auth_hc.override,
            "OVERRIDE_NOT_APPLIED",
            f"HOOK_CALL did not override (override=no, reason={auth_hc.reason})",
        ),
        (
            not auth_hc.chosen_map or auth_hc.chosen_map.upper() == auth_hc.stock_map.upper(),
            "OVERRIDE_SAME_MAP",
            f"chosen_map ({auth_hc.chosen_map}) is empty or identical to stock_map ({auth_hc.stock_map})",
        ),
        (
            bool(
                bundle.cfg.expected_chosen_map and auth_hc.chosen_map.upper() != bundle.cfg.expected_chosen_map.upper()
            ),
            "CHOSEN_MAP_MISMATCH",
            f"DLL chose {auth_hc.chosen_map.upper()} != expected {(bundle.cfg.expected_chosen_map or '').upper()}",
        ),
    )
    for failed, code, msg in checks:
        if failed:
            return (code, msg)
    return None


def eval_s2_c1_loader_override(bundle: RunBundle) -> CriterionResult:
    """Step 2 C1: Loader attached once in server, installed hook, and applied map override."""
    base = eval_c1_loader_attach(bundle)
    name = "Loader attached once & applied deeper-map override"
    if base.status != "PASS":
        return CriterionResult("C1", name, base.status, base.reason_code, base.detail, base.evidence)

    ev = list(base.evidence)
    lf = _select_active_server_loader(bundle)
    assert lf is not None

    installed_ids = {h.fields.get("hook_id", "") for h in lf.hooks_installed}
    if EXPECTED_HOOK_ID not in installed_ids:
        if lf.hooks_refused:
            _add_evidence(ev, lf.hooks_refused[0].line)
        return CriterionResult("C1", name, "FAIL", "HOOK_NOT_INSTALLED", f"{EXPECTED_HOOK_ID} was not installed", ev)
    _add_evidence(ev, lf.hooks_installed[0].line)

    bad_table = [t for t in lf.map_table_loads if _falsy(t.fields.get("loaded"))]
    if bad_table:
        _add_evidence(ev, bad_table[0].line)
        err_txt = bad_table[0].fields.get("error", "unknown")
        return CriterionResult("C1", name, "FAIL", "MAP_TABLE_FAILED", f"Map table failed to load ({err_txt})", ev)

    tacticals = _select_tactical_sessions(bundle.server)
    auth_hc = _select_authoritative_hook_call(lf, tacticals[0] if tacticals else None)
    if auth_hc is None:
        return CriterionResult("C1", name, "FAIL", "NO_HOOK_CALL", "No forward HOOK_CALL in Step 2 loader log", ev)
    _add_evidence(ev, auth_hc.event.line)

    ov_err = _check_s2_override_decision(bundle, lf, auth_hc, ev)
    if ov_err is not None:
        return CriterionResult("C1", name, "FAIL", ov_err[0], ov_err[1], ev)

    return CriterionResult(
        "C1",
        name,
        "PASS",
        "OK",
        f"Attached once in {lf.process_name} (PID {lf.pid}), overrode "
        f"{auth_hc.stock_map} -> {auth_hc.chosen_map} ({auth_hc.reason})",
        ev,
    )


def _target_chosen_map(bundle: RunBundle) -> tuple[str | None, str | None]:
    """Return (expected_chosen_map_upper, stock_map_upper) from CLI or loader HOOK_CALL."""
    lf = _select_active_server_loader(bundle)
    tacticals = _select_tactical_sessions(bundle.server)
    auth_hc = _select_authoritative_hook_call(lf, tacticals[0] if tacticals else None) if lf is not None else None
    chosen = bundle.cfg.expected_chosen_map.upper() if bundle.cfg.expected_chosen_map else None
    stock = bundle.cfg.expected_stock_map.upper() if bundle.cfg.expected_stock_map else None
    if auth_hc is not None:
        if chosen is None and auth_hc.chosen_map:
            chosen = auth_hc.chosen_map.upper()
        if stock is None and auth_hc.stock_map:
            stock = auth_hc.stock_map.upper()
    return chosen, stock


def _check_no_mid_battle_switch(
    bundle: RunBundle, tacticals: list[InstanceSession], ev: list[str]
) -> tuple[str, str] | None:
    if bundle.server.all_lua_switches:
        _add_evidence(ev, bundle.server.all_lua_switches[0][1])
        inst = bundle.server.all_lua_switches[0][0]
        return ("MID_BATTLE_SWITCH", f"Forbidden LuaAPI_Switch_Instance called ({inst}); requires first-load swap")
    if len(tacticals) > 1:
        _add_evidence(ev, tacticals[0].begin_line)
        _add_evidence(ev, tacticals[1].begin_line)
        return (
            "MID_BATTLE_SWITCH",
            f"Expected 1 tactical Begin instance, saw {len(tacticals)} ({tacticals[0].instance_name} -> "
            f"{tacticals[1].instance_name})",
        )
    if len(bundle.server.server_switch_sends) > 1:
        _add_evidence(ev, bundle.server.server_switch_sends[0])
        _add_evidence(ev, bundle.server.server_switch_sends[1])
        return (
            "MID_BATTLE_SWITCH",
            f"Saw {len(bundle.server.server_switch_sends)} SERVER_TO_CLIENT_SWITCH_INSTANCE events (expected <= 1)",
        )
    prior_tac_caches = [c for c in bundle.server.tactical_caches if c.line.line_no < tacticals[0].begin_line.line_no]
    if prior_tac_caches:
        _add_evidence(ev, prior_tac_caches[0].line)
        return ("MID_BATTLE_SWITCH", "Intermediate tactical Cache_Data occurred before battle load")
    return None


def _check_server_chosen_map(tac: InstanceSession, chosen: str | None, stock: str | None) -> tuple[str, str] | None:
    if chosen is None:
        return (
            "NO_CHOSEN_MAP_REF",
            f"Loaded {tac.instance_name}, but no loader chosen_map or --expected-chosen-map to confirm swap",
        )
    if tac.instance_name != chosen:
        return ("WRONG_MAP_LOADED", f"Server loaded {tac.instance_name}, expected DLL chosen map {chosen}")
    if tac.set_region_info is not None and tac.set_region_info[3] != chosen:
        return ("WRONG_MAP_LOADED", f"Set_Current_Tactical_Region recorded {tac.set_region_info[3]} != {chosen}")
    if stock is not None and tac.instance_name == stock:
        return ("WRONG_MAP_LOADED", f"Server loaded stock map {stock} instead of a deeper map")
    return None


def eval_s2_c2_first_load_no_switch(bundle: RunBundle) -> CriterionResult:
    """Step 2 C2: Deeper map loaded on FIRST load (zero mid-battle switch, zero 2nd Switch_Instance)."""
    name = "Deeper map loaded on first load (no mid-battle switch)"
    ev: list[str] = []
    if not bundle.server.present:
        return CriterionResult("C2", name, "INCONCLUSIVE", "MISSING_ENGINE_LOGS", "InstanceLog_16000.txt missing")

    tacticals = _select_tactical_sessions(bundle.server)
    if not tacticals:
        return CriterionResult(
            "C2", name, "INCONCLUSIVE", "NO_TACTICAL_BATTLE", "No tactical battle began in InstanceLog_16000.txt"
        )

    sw_err = _check_no_mid_battle_switch(bundle, tacticals, ev)
    if sw_err is not None:
        return CriterionResult("C2", name, "FAIL", sw_err[0], sw_err[1], ev)

    tac = tacticals[0]
    _add_evidence(ev, tac.set_region_line)
    _add_evidence(ev, tac.begin_line)
    chosen, stock = _target_chosen_map(bundle)
    lf = _select_active_server_loader(bundle)
    auth_hc = _select_authoritative_hook_call(lf, tac) if lf is not None else None

    map_err = _check_server_chosen_map(tac, chosen, stock)
    if map_err is None and auth_hc is not None and chosen is not None:
        map_err = _check_s1_region_fields(tac, auth_hc, chosen)
    if map_err is None:
        map_err = _check_client_first_load(bundle, tac, chosen, ev)
    if map_err is not None:
        return CriterionResult("C2", name, "FAIL", map_err[0], map_err[1], ev)

    return CriterionResult(
        "C2",
        name,
        "PASS",
        "OK",
        f"Single first-load battle {tac.instance_name} with 0 Lua switches and <=1 SERVER_TO_CLIENT_SWITCH_INSTANCE",
        ev,
    )


def _check_client_first_load_phase(
    bundle: RunBundle, first_phase: ClientPhase, chosen: str | None
) -> tuple[str, str] | None:
    if bundle.cfg.expected_chosen_ted and bundle.cfg.expected_chosen_ted.upper() not in first_phase.map_name.upper():
        return ("WRONG_MAP_LOADED", f"Client loaded {first_phase.map_name}, expected {bundle.cfg.expected_chosen_ted}")
    if chosen and chosen.endswith("_1918") and "_1916" in first_phase.map_name.upper():
        return ("WRONG_MAP_LOADED", f"Client loaded 1916 terrain ({first_phase.map_name}) for 1918 instance {chosen}")
    if first_phase.deactivate_line is None or first_phase.done_line is None:
        return (
            "CLIENT_LOAD_FAILED",
            f"Client tactical load did not reach Deactivate/Done! (max state {first_phase.max_load_state})",
        )
    return None


def _check_client_first_load(
    bundle: RunBundle,
    tac: InstanceSession,
    chosen: str | None,
    ev: list[str],
) -> tuple[str, str] | None:
    if not bundle.client.present:
        return None
    tac_switches = [(inst, ll) for inst, ll in bundle.client.switch_instances if "STRATEGIC" not in inst]
    if len(tac_switches) > 1:
        _add_evidence(ev, tac_switches[0][1])
        _add_evidence(ev, tac_switches[1][1])
        return ("MID_BATTLE_SWITCH", f"Client saw {len(tac_switches)} tactical Begin_Switch_Instance calls")
    if tac_switches:
        _add_evidence(ev, tac_switches[0][1])
        if tac_switches[0][0] != tac.instance_name:
            return (
                "WRONG_MAP_LOADED",
                f"Client Begin_Switch_Instance targeted {tac_switches[0][0]} != {tac.instance_name}",
            )

    tac_phases = [p for p in bundle.client.phases if p.kind == "tactical"]
    if not tac_phases:
        return ("CLIENT_LOAD_FAILED", "Client LogFile_0.txt never loaded tactical terrain .TED")
    if len(tac_phases) > 1:
        _add_evidence(ev, tac_phases[0].start_line)
        _add_evidence(ev, tac_phases[1].start_line)
        return ("MID_BATTLE_SWITCH", f"Client loaded {len(tac_phases)} tactical maps in one battle")

    first_phase = tac_phases[0]
    _add_evidence(ev, first_phase.start_line)
    _add_evidence(ev, first_phase.deactivate_line)
    _add_evidence(ev, first_phase.done_line)
    return _check_client_first_load_phase(bundle, first_phase, chosen)


def _select_graded_battle(bundle: RunBundle) -> InstanceSession | None:
    """Select the target tactical battle (last tactical if a mid-battle switch occurred)."""
    tacticals = _select_tactical_sessions(bundle.server)
    if not tacticals:
        return None
    chosen, _ = _target_chosen_map(bundle)
    if chosen is not None:
        for tac in reversed(tacticals):
            if tac.instance_name == chosen:
                return tac
    return tacticals[-1]


def _audit_battle_players(
    tac: InstanceSession, ev: list[str]
) -> tuple[list[PlayerLoadRecord], list[PlayerLoadRecord], tuple[str, str] | None]:
    ai_loads = [p for p in tac.player_loads if p.player.upper() == "AIPLAYER"]
    human_loads = [
        p for p in tac.player_loads if p.player.upper() not in NON_PLAYABLE_PLAYERS and p.player.upper() != "AIPLAYER"
    ]
    added_ai = [a for a in tac.added_players if a[0].upper() == "AIPLAYER"]
    if not ai_loads or not added_ai:
        return (
            human_loads,
            ai_loads,
            (
                "MISSING_AI",
                f"N5 hard FAIL: campaign AIPLAYER never created on {tac.instance_name} "
                f"(On_Player_Created_Or_Loaded AI={len(ai_loads)}, Added AIPLAYER={len(added_ai)})",
            ),
        )
    if not human_loads:
        return human_loads, ai_loads, ("MISSING_HUMAN", f"Human campaign player missing on {tac.instance_name}")
    bad_ctx = [p for p in (*ai_loads, *human_loads) if p.in_region != 1]
    if bad_ctx:
        _add_evidence(ev, bad_ctx[0].line)
        return (
            human_loads,
            ai_loads,
            (
                "LOST_CAMPAIGN_CONTEXT",
                f"Player {bad_ctx[0].player} lost campaign context (In_Region={bad_ctx[0].in_region})",
            ),
        )
    factions = {p.faction for p in (*ai_loads, *human_loads)}
    if len(factions) < MIN_PLAYERS_BOTH_SIDES:
        return human_loads, ai_loads, ("SAME_FACTION", f"Human and AIPLAYER shared faction {sorted(factions)}")
    return human_loads, ai_loads, None


def eval_s2_c3_both_players(bundle: RunBundle) -> CriterionResult:
    """Step 2 C3: Both campaign players (Human + AIPLAYER) created on chosen map with In_Region=1."""
    name = "Both campaign players created on chosen map (Human + AI)"
    ev: list[str] = []
    if not bundle.server.present:
        return CriterionResult("C3", name, "INCONCLUSIVE", "MISSING_ENGINE_LOGS", "InstanceLog_16000.txt missing")

    tac = _select_graded_battle(bundle)
    if tac is None:
        return CriterionResult(
            "C3", name, "INCONCLUSIVE", "NO_TACTICAL_BATTLE", "No tactical battle began in InstanceLog_16000.txt"
        )

    _add_evidence(ev, tac.instance_loaded_line)
    for rec in tac.player_loads[:3]:
        _add_evidence(ev, rec.line)
    if tac.reserved_locations:
        _add_evidence(ev, tac.reserved_locations[0][2])
    if tac.assigning_random_team_lines:
        _add_evidence(ev, tac.assigning_random_team_lines[0])

    human_loads, ai_loads, err = _audit_battle_players(tac, ev)
    if err is not None:
        return CriterionResult("C3", name, "FAIL", err[0], err[1], ev)

    notes: list[str] = []
    if any(pid == 0 for pid, _, _ in tac.reserved_locations):
        notes.append("AI start reserved")
    if tac.assigning_random_team_lines:
        notes.append("Loop-1 Assign_Team")
    if tac.fort_turret_lines:
        notes.append(f"{len(tac.fort_turret_lines)} fort turrets")
    extra = f" ({', '.join(notes)})" if notes else ""
    return CriterionResult(
        "C3",
        name,
        "PASS",
        "OK",
        f"Both human ({human_loads[0].player}, Faction {human_loads[0].faction}) and AIPLAYER "
        f"(Faction {ai_loads[0].faction}) created on {tac.instance_name} with In_Region=1{extra}",
        ev,
    )


def eval_s2_c4_supply(bundle: RunBundle) -> CriterionResult:
    """Step 2 C4: Pre-battle supply lines present for both sides and match expected campaign values."""
    name = "Pre-battle supply matches expected campaign values"
    ev: list[str] = []
    if not bundle.server.present:
        return CriterionResult("C4", name, "INCONCLUSIVE", "MISSING_ENGINE_LOGS", "InstanceLog_16000.txt missing")

    tac = _select_graded_battle(bundle)
    if tac is None:
        return CriterionResult(
            "C4", name, "INCONCLUSIVE", "NO_TACTICAL_BATTLE", "No tactical battle began in InstanceLog_16000.txt"
        )

    by_fac = {s.faction: s for s in tac.supply_records}
    for s in tac.supply_records[:2]:
        _add_evidence(ev, s.line)
    _add_evidence(ev, tac.attack_fee_line)

    missing = [
        label
        for fac, label in ((FACTION_ALLIES_STRAT, "Allies (11)"), (FACTION_CENTRAL_STRAT, "Central (12)"))
        if fac not in by_fac
    ]
    if missing:
        return CriterionResult(
            "C4",
            name,
            "FAIL",
            "MISSING_SUPPLY",
            f"Missing pre-battle supply line on {tac.instance_name} for {', '.join(missing)}",
            ev,
        )

    issues = _validate_supply_values(bundle.cfg, tac, by_fac)
    if issues:
        return CriterionResult("C4", name, "FAIL", "SUPPLY_MISMATCH", "; ".join(issues), ev)

    s11, s12 = by_fac[FACTION_ALLIES_STRAT], by_fac[FACTION_CENTRAL_STRAT]
    return CriterionResult(
        "C4",
        name,
        "PASS",
        "OK",
        f"Both sides' pre-battle supply valid: Allies(11)={s11.available} (global {s11.global_supply}, "
        f"{s11.region_supply}+{s11.corps_supply}-{s11.reserve_supply}), Central(12)={s12.available} "
        f"(global {s12.global_supply}, {s12.region_supply}+{s12.corps_supply}-{s12.reserve_supply})",
        ev,
    )


def _validate_supply_values(
    cfg: CheckConfig,
    tac: InstanceSession,
    by_fac: dict[int, SupplyRecord],
) -> list[str]:
    issues: list[str] = []
    for fac, label in ((FACTION_ALLIES_STRAT, "Allies (11)"), (FACTION_CENTRAL_STRAT, "Central (12)")):
        rec = by_fac[fac]
        if rec.available <= 0:
            issues.append(f"{label} available supply <= 0 ({rec.available})")
        if rec.available + rec.reserve_supply != rec.region_supply + rec.corps_supply:
            issues.append(
                f"{label} supply math broken: "
                f"{rec.available}+{rec.reserve_supply} != {rec.region_supply}+{rec.corps_supply}"
            )

    exp_11 = cfg.expected_supply_allies if cfg.expected_supply_allies is not None else cfg.expected_supply
    exp_12 = cfg.expected_supply_central if cfg.expected_supply_central is not None else cfg.expected_supply
    if exp_11 is not None and by_fac[FACTION_ALLIES_STRAT].available != exp_11:
        issues.append(f"Allies (11) supply {by_fac[FACTION_ALLIES_STRAT].available} != expected {exp_11}")
    if exp_12 is not None and by_fac[FACTION_CENTRAL_STRAT].available != exp_12:
        issues.append(f"Central (12) supply {by_fac[FACTION_CENTRAL_STRAT].available} != expected {exp_12}")
    if tac.attack_fee_values is not None:
        _cost, _orig, rem = tac.attack_fee_values
        globals_seen = (by_fac[FACTION_ALLIES_STRAT].global_supply, by_fac[FACTION_CENTRAL_STRAT].global_supply)
        if rem not in globals_seen:
            issues.append(f"post-fee remaining supply {rem} not reflected in tactical global supplies {globals_seen}")

    is_may1916_pilot = (
        tac.set_region_info is not None
        and tac.set_region_info[1] == MAY1916_ATTACK_REGION
        and tac.set_region_info[2] == MAY1916_FRONT_ID
        and tac.attack_fee_values == (MAY1916_ATTACK_FEE, MAY1916_ORIG_SUPPLY, MAY1916_REM_SUPPLY)
        and exp_11 is None
        and exp_12 is None
    )
    if is_may1916_pilot:
        s11, s12 = by_fac[FACTION_ALLIES_STRAT], by_fac[FACTION_CENTRAL_STRAT]
        if (s11.available, s11.global_supply, s11.region_supply, s11.corps_supply, s11.reserve_supply) != (
            MAY1916_PRE_SUPPLY,
            MAY1916_ALLIES_GLOBAL,
            MAY1916_REGION_SUPPLY,
            MAY1916_CORPS_SUPPLY,
            MAY1916_RESERVE_SUPPLY,
        ):
            issues.append(f"Allies (11) May 1916 Thionville supply mismatch: got {s11.available}/{s11.global_supply}")
        if (s12.available, s12.global_supply, s12.region_supply, s12.corps_supply, s12.reserve_supply) != (
            MAY1916_PRE_SUPPLY,
            MAY1916_CENTRAL_GLOBAL,
            MAY1916_REGION_SUPPLY,
            MAY1916_CORPS_SUPPLY,
            MAY1916_RESERVE_SUPPLY,
        ):
            issues.append(f"Central (12) May 1916 Thionville supply mismatch: got {s12.available}/{s12.global_supply}")
    return issues


def eval_s2_c5_battle_began(bundle: RunBundle) -> CriterionResult:
    """Step 2 C5: Confirm the tactical battle actually entered GAME_PHASE_TACTICAL_BATTLE."""
    name = "Battle actually began (GAME_PHASE_TACTICAL_BATTLE)"
    ev: list[str] = []
    if not bundle.server.present:
        return CriterionResult("C5", name, "INCONCLUSIVE", "MISSING_ENGINE_LOGS", "InstanceLog_16000.txt missing")

    tac = _select_graded_battle(bundle)
    if tac is None:
        return CriterionResult(
            "C5", name, "INCONCLUSIVE", "NO_TACTICAL_BATTLE", "No tactical battle began in InstanceLog_16000.txt"
        )

    for _phase, ll in tac.game_phases[:4]:
        _add_evidence(ev, ll)
    battle_phase = next((ll for phase, ll in tac.game_phases if phase == "GAME_PHASE_TACTICAL_BATTLE"), None)
    if battle_phase is None:
        seen = [phase for phase, _ in tac.game_phases]
        return CriterionResult(
            "C5",
            name,
            "FAIL",
            "BATTLE_NOT_STARTED",
            f"{tac.instance_name} never reached GAME_PHASE_TACTICAL_BATTLE (phases seen: {seen or ['none']})",
            ev,
        )
    _add_evidence(ev, battle_phase)
    return CriterionResult("C5", name, "PASS", "OK", f"{tac.instance_name} entered GAME_PHASE_TACTICAL_BATTLE", ev)


def eval_s2_c6_strategic_return(bundle: RunBundle) -> CriterionResult:
    """Step 2 C6: Confirm clean return to strategic campaign map with settlement."""
    name = "Clean return to campaign map with settlement"
    ev: list[str] = []
    if not bundle.server.present:
        return CriterionResult("C6", name, "INCONCLUSIVE", "MISSING_ENGINE_LOGS", "InstanceLog_16000.txt missing")

    tac = _select_graded_battle(bundle)
    if tac is None:
        return CriterionResult("C6", name, "INCONCLUSIVE", "NO_TACTICAL_BATTLE", "No tactical battle began")

    srv = bundle.server
    _add_evidence(ev, tac.exit_cache.line if tac.exit_cache else None)
    _add_evidence(ev, srv.return_turn_load)
    for rec in srv.return_players[:2]:
        _add_evidence(ev, rec.line)
    if srv.return_post_tactical is not None:
        _add_evidence(ev, srv.return_post_tactical[4])
    _add_evidence(ev, srv.return_combat_finished)
    _add_evidence(ev, srv.return_supply_spent)

    if tac.exit_cache is None and srv.return_turn_load is None and not srv.return_players:
        return CriterionResult(
            "C6",
            name,
            "FAIL",
            "NO_STRATEGIC_RETURN",
            f"Run never settled or returned to strategic campaign map after {tac.instance_name}",
            ev,
        )

    issues = _audit_step2_return(bundle, tac, ev)
    if issues:
        return CriterionResult("C6", name, "FAIL", "RETURN_BROKEN", "; ".join(issues), ev)

    client_note = " (server verified; LogFile_0.txt absent)" if not bundle.client.present else ""
    return CriterionResult(
        "C6",
        name,
        "PASS",
        "OK",
        f"Clean return to strategic campaign map: ResumingStrategicFromTactical=1 for both sides, "
        f"combat settled{client_note}",
        ev,
    )


def _audit_step2_return(bundle: RunBundle, tac: InstanceSession, ev: list[str]) -> list[str]:
    srv = bundle.server
    issues: list[str] = []
    if tac.exit_cache is None:
        issues.append(f"missing post-battle Cache_Data for {tac.instance_name}")
    elif tac.exit_cache.was_reset != 0 or tac.exit_cache.in_region != 1:
        issues.append(
            f"tactical Cache_Data anomaly (WasReset={tac.exit_cache.was_reset}, In_Region={tac.exit_cache.in_region})"
        )

    if srv.return_turn_load is None:
        issues.append("missing TURN TRACKER - LOAD GAME ROUND on strategic return")

    resumed_factions = {p.faction for p in srv.return_players if p.resuming_strategic == 1 and p.in_region == 1}
    if len(resumed_factions) < MIN_PLAYERS_BOTH_SIDES:
        issues.append(
            f"ResumingStrategicFromTactical=1 (In_Region=1) missing for side(s) (saw {sorted(resumed_factions)})"
        )

    if srv.return_combat_finished is None:
        issues.append("missing SERVER_TO_CLIENT_STRATEGIC_REGION_COMBAT_FINISHED")
    if srv.return_post_tactical is None:
        issues.append("missing Post tactical settlement line")
    elif tac.set_region_info is not None:
        _taken, atk, _plr, _enemy, _ll = srv.return_post_tactical
        if atk != tac.set_region_info[1]:
            issues.append(f"Post tactical attacking id {atk} != engaged region {tac.set_region_info[1]}")

    if bundle.client.present:
        strat_phases = [p for p in bundle.client.phases if p.kind == "strategic"]
        if len(strat_phases) < MIN_STRATEGIC_LOADS_FOR_RETURN:
            issues.append("client did not reload strategic map after battle")
        else:
            ret_phase = strat_phases[-1]
            _add_evidence(ev, ret_phase.start_line)
            _add_evidence(ev, ret_phase.done_line)
            if ret_phase.deactivate_line is None or ret_phase.done_line is None:
                issues.append("client strategic return load did not finish Deactivate/Done!")
    return issues


# ---------------------------------------------------------------------------
# Step 3 & Step 4 evaluators (Lua bridge & Deep Front carry-over)
# ---------------------------------------------------------------------------


def _check_bridge_receipts(bundle: RunBundle, lf: LoaderFileSummary, ev: list[str]) -> tuple[str, str] | None:
    if bundle.cfg.expected_log_only is not None and lf.log_only_declared is not None:
        want = bool(bundle.cfg.expected_log_only)
        if lf.log_only_declared != want:
            return (
                "LOG_ONLY_MISMATCH",
                f"loader logged log_only={int(lf.log_only_declared)} != expected {bundle.cfg.expected_log_only}",
            )
    if not bundle.cfg.require_bridge_logs:
        return None
    logged_msgs = [b.fields.get("msg", "") for b in lf.bridge_logs]
    for needle in bundle.cfg.require_bridge_logs:
        match = next((b for b in lf.bridge_logs if needle in b.fields.get("msg", "")), None)
        if match is None:
            msg = f"required bridge_log substring not found: {needle!r} (saw {len(logged_msgs)})"
            return ("MISSING_BRIDGE_LOG", msg)
        _add_evidence(ev, match.line)
    return None


def _check_vm_attaches_and_receipts(
    bundle: RunBundle,
    lf: LoaderFileSummary,
    step_label: str,
    ev: list[str],
) -> tuple[str, str] | None:
    if not lf.bridge_attaches:
        return ("NO_VM_ATTACH", f"{step_label} armed, but zero bridge_attach events recorded")
    no_bl = [b for b in lf.bridge_attaches if b.fields.get("blacklist") != "1"]
    if no_bl:
        _add_evidence(ev, no_bl[0].line)
        return ("BLACKLIST_MISSING", "bridge_attach recorded blacklist!=1 (SaveLoad guard inactive)")
    return _check_bridge_receipts(bundle, lf, ev)


def eval_s3_c2_bridge_armed(bundle: RunBundle) -> CriterionResult:
    """Step 3 C2: Lua bridge armed (2 hooks, hook_err=none) and attached to Lua VMs."""
    name = "Lua bridge armed & attached to Lua VMs"
    lf, ev, missing = _select_loader_with_hook_evidence(bundle, name)
    if missing is not None or lf is None:
        return missing or CriterionResult("C2", name, "FAIL", "LOADER_NOT_LOADED", "No loader log found")
    for ba in lf.bridge_attaches[:3]:
        _add_evidence(ev, ba.line)

    installed_ids = {h.fields.get("hook_id", "") for h in lf.hooks_installed}
    if EXPECTED_BRIDGE_HOOK_ID not in installed_ids:
        reason = lf.hooks_refused[0].fields.get("reason", "missing") if lf.hooks_refused else "not_armed"
        return CriterionResult("C2", name, "FAIL", "BRIDGE_NOT_ARMED", f"Step 3 bridge hooks not armed ({reason})", ev)
    vm_err = _check_vm_attaches_and_receipts(bundle, lf, "Step 3 bridge", ev)
    if vm_err is not None:
        return CriterionResult("C2", name, "FAIL", vm_err[0], vm_err[1], ev)

    lo_str = "log_only=1" if lf.log_only_declared else "log_only=0"
    return CriterionResult(
        "C2",
        name,
        "PASS",
        "OK",
        f"Armed (hooks={EXPECTED_BRIDGE_HOOKS}, {lo_str}), attached {len(lf.bridge_attaches)} VM(s) "
        f"(blacklist=1, detaches={len(lf.bridge_detaches)}, localg_mt={len(lf.bridge_localg_mts)}, "
        f"logs={len(lf.bridge_logs)}, kvs={len(lf.bridge_kvs)})",
        ev,
    )


def _check_s4_swaps(lf: LoaderFileSummary, ev: list[str]) -> tuple[str, str] | None:
    for hc in lf.hook_calls:
        if hc.engine_read == "reverse_call_overridden" or (hc.reverse_call and hc.override):
            _add_evidence(ev, hc.event.line)
            return ("REVERSE_CALL_OVERRIDDEN", "Step 4 swap illegally overrode a reverse-direction call")
        if hc.engine_read == "depth_lt_1_overridden":
            _add_evidence(ev, hc.event.line)
            return ("DEPTH_LT_1_OVERRIDDEN", "Step 4 swap overrode a battle with depth < 1")
        if hc.engine_read != "ok":
            _add_evidence(ev, hc.event.line)
            return ("BAD_SWAP_READ", f"Step 4 swap recorded invalid read ({hc.engine_read})")
    return None


def eval_s4_c2_carryover_armed(bundle: RunBundle) -> CriterionResult:
    """Step 4 C2: Combined carry-over stack armed (hooks, table loaded, VMs attached)."""
    name = "Carry-over stack armed (hooks, map table, Lua VMs)"
    lf, ev, missing = _select_loader_with_hook_evidence(bundle, name)
    if missing is not None or lf is None:
        return missing or CriterionResult("C2", name, "FAIL", "LOADER_NOT_LOADED", "No loader log found")
    bad_table = [t for t in lf.map_table_loads if _falsy(t.fields.get("loaded"))]
    if bad_table:
        _add_evidence(ev, bad_table[0].line)
        return CriterionResult(
            "C2", name, "FAIL", "MAP_TABLE_FAILED", f"Map table failed to load ({bad_table[0].fields.get('error')})", ev
        )
    installed_ids = {h.fields.get("hook_id", "") for h in lf.hooks_installed}
    if EXPECTED_CARRYOVER_HOOK_ID not in installed_ids:
        reason = lf.hooks_refused[0].fields.get("reason", "missing") if lf.hooks_refused else "not_armed"
        return CriterionResult(
            "C2", name, "FAIL", "CARRYOVER_NOT_ARMED", f"Step 4 carry-over hooks not armed ({reason})", ev
        )
    fail_err = _check_vm_attaches_and_receipts(bundle, lf, "Step 4", ev) or _check_s4_swaps(lf, ev)
    if fail_err is not None:
        return CriterionResult("C2", name, "FAIL", fail_err[0], fail_err[1], ev)

    for ba in lf.bridge_attaches[:2]:
        _add_evidence(ev, ba.line)
    for ce in lf.carryover_events[:2]:
        _add_evidence(ev, ce.line)
    lo_str = "log_only=1" if lf.log_only_declared else "log_only=0"
    obs_hooks = next(
        (h.fields.get("hooks") for h in lf.hooks_installed if h.fields.get("hook_id") == EXPECTED_CARRYOVER_HOOK_ID),
        str(EXPECTED_CARRYOVER_HOOKS),
    )
    return CriterionResult(
        "C2",
        name,
        "PASS",
        "OK",
        f"Armed (hooks={obs_hooks}, {lo_str}), attached {len(lf.bridge_attaches)} VM(s), "
        f"swaps={len(lf.hook_calls)}, carryover_events={len(lf.carryover_events)}, logs={len(lf.bridge_logs)}",
        ev,
    )


def eval_s3_c3_save_completed(bundle: RunBundle) -> CriterionResult:
    """Step 3/4 C3: Every requested campaign save completed cleanly (IPC_SAVE_INSTANCE -> IPC_INSTANCE_SAVED)."""
    name = "Campaign save completes cleanly"
    ev: list[str] = []
    if not bundle.client.present:
        return CriterionResult("C3", name, "INCONCLUSIVE", "MISSING_ENGINE_LOGS", "LogFile_0.txt missing")

    reqs = bundle.client.save_requests
    dones = bundle.client.save_completions
    loads = bundle.client.save_load_resumes
    for ll in (*reqs[:2], *dones[:2], *loads[:2]):
        _add_evidence(ev, ll)

    if len(dones) < len(reqs):
        return CriterionResult(
            "C3",
            name,
            "FAIL",
            "SAVE_INCOMPLETE",
            f"Campaign save requested {len(reqs)} time(s) but only {len(dones)} completed "
            f"(server crashed or stalled during Save)",
            ev,
        )
    if dones:
        load_note = f"; {len(loads)} save reload(s) resumed cleanly" if loads else ""
        return CriterionResult(
            "C3",
            name,
            "PASS",
            "OK",
            f"All {len(dones)}/{len(reqs)} requested campaign save(s) completed cleanly{load_note}",
            ev,
        )
    if bundle.cfg.require_save:
        return CriterionResult(
            "C3", name, "FAIL", "NO_SAVE_RECORDED", "No campaign save occurred (--require-save was set)", ev
        )
    if loads:
        msg = f"Reload-only run: {len(loads)} save reload(s) resumed cleanly with 0 failed saves"
        return CriterionResult("C3", name, "PASS", "OK", msg, ev)
    if bundle.cfg.step == STEP_CARRYOVER and bundle.server.tactical_caches:
        caches = len(bundle.server.tactical_caches)
        msg = f"Tactical carry-over run: {caches} battle cache(s) completed with 0 failed saves"
        status, code = "PASS", "OK"
    else:
        msg = "No campaign save or save-reload event observed in LogFile_0.txt"
        status, code = "INCONCLUSIVE", "NO_SAVE_OR_LOAD"
    return CriterionResult("C3", name, status, code, msg, ev)


# ---------------------------------------------------------------------------
# Verdict synthesis & diagnostics
# ---------------------------------------------------------------------------


def synthesize_verdict(step: int, criteria: list[CriterionResult]) -> tuple[str, str, str]:
    """Combine ordered criteria into top-level (verdict, reason_code, summary)."""
    by_code = {c.code: c for c in criteria}

    if step == STEP_LOAD_ONLY:
        fail_order = ("C0", "C1", "C2", "C3", "C4", "C5")
        inc_order = ("C0", "C1", "C2", "C4", "C5")
        pass_code = "STEP0_PASS"
        pass_msg = "Step 0 passed: DLL loaded once in server with zero hooks, clean exit, and zero crashes"
    elif step == STEP_WATCH_ONLY:
        fail_order = ("C0", "C1", "C2", "C3", "C4", "C5", "C6")
        inc_order = ("C0", "C1", "C3", "C4", "C5", "C6")
        pass_code = "STEP1_PASS"
        pass_msg = "Step 1 passed: watch hook logged requested map matching game load with zero changes"
    elif step == STEP_LUA_BRIDGE:
        fail_order = ("C0", "C3", "C1", "C2", "C4", "C5")
        inc_order = ("C0", "C1", "C3", "C4", "C5")
        pass_code = "STEP3_PASS"
        pass_msg = "Step 3 passed: Lua bridge armed, attached cleanly, campaign save completed, zero crashes or errors"
    elif step == STEP_CARRYOVER:
        fail_order = ("C0", "C3", "C1", "C2", "C4", "C5")
        inc_order = ("C0", "C1", "C3", "C4", "C5")
        pass_code = "STEP4_PASS"
        pass_msg = "Step 4 passed: carry-over stack armed cleanly, saves completed, zero crashes or errors"
    else:
        # Step 2 puts MISSING_AI (C3) right after CRASH (C0) so missing-AI runs are unmistakable.
        fail_order = ("C0", "C3", "C2", "C1", "C4", "C5", "C6", "C7", "C8")
        inc_order = ("C0", "C2", "C3", "C7", "C8")
        pass_code = "STEP2_PASS"
        pass_msg = (
            "Step 2 passed: deeper map loaded on first load with both armies, valid supply, battle start, and return"
        )

    if by_code["C0"].reason_code == "NO_LOGS":
        return ("INCONCLUSIVE", "NO_LOGS", "No engine or loader log files found in evidence directory")

    for code in fail_order:
        res = by_code[code]
        if res.status == "FAIL":
            return ("FAIL", res.reason_code, f"{res.name}: {res.detail}")

    for code in inc_order:
        res = by_code[code]
        if res.status == "INCONCLUSIVE":
            return ("INCONCLUSIVE", res.reason_code, f"{res.name}: {res.detail}")

    return ("PASS", pass_code, pass_msg)


def build_diagnostics(bundle: RunBundle) -> list[str]:
    """Collect crash-upload safety, stale-log, and loader privacy diagnostics."""
    notes: list[str] = []
    if bundle.launcher.present:
        if bundle.launcher.crashserver_disabled:
            notes.append("CRASHSERVER=disabled confirmed in ClientLauncher_0.txt.")
        else:
            notes.append("WARNING: CRASHSERVER=disabled not seen in ClientLauncher_0.txt command line.")
        if bundle.launcher.upload_contact_lines:
            ref = bundle.launcher.upload_contact_lines[0].format_ref()
            notes.append(f"SAFETY ALERT: Outbound crash upload observed ({ref}).")
        elif bundle.launcher.upload_blocked_lines:
            notes.append(f"Crash upload blocked locally ({bundle.launcher.upload_blocked_lines[0].format_ref()}).")
    if bundle.crash_out_win:
        notes.append(f"Ignored {len(bundle.crash_out_win)} older CrashLog.txt entry(ies) outside this run's window.")
    if bundle.loader.marker_file_path is not None:
        status = (
            "valid"
            if not bundle.loader.marker_file_issues
            else f"issues: {'; '.join(bundle.loader.marker_file_issues)}"
        )
        notes.append(f"Archived marker {bundle.loader.marker_file_path.name}: {status}.")
    for lf in bundle.loader.files:
        notes.extend(lf.privacy_warnings)
    return notes


def _collect_checked_files(bundle: RunBundle) -> list[str]:
    present: list[str] = []
    if bundle.crash_present:
        present.append("CrashLog.txt")
    if bundle.launcher.present:
        present.append("ClientLauncher_0.txt")
    if bundle.client.present:
        present.append("LogFile_0.txt")
    if bundle.server.present:
        present.append("InstanceLog_16000.txt")
    for extra in ("InstanceErrorLog_16000.txt", "LogFileErrors_0.txt"):
        if (bundle.log_dir / extra).is_file():
            present.append(extra)
    present.extend(lf.rel_name for lf in bundle.loader.files)
    present.extend(f"loader/{p.name}" for p in bundle.loader.minidump_files)
    return present


# ---------------------------------------------------------------------------
# Main analysis entry point
# ---------------------------------------------------------------------------


def check_evidence_dir(evidence_dir: Path, cfg: CheckConfig) -> CheckReport:
    """Run step-specific read-only DLL run checks against <evidence_dir>."""
    log_dir = resolve_log_dir(evidence_dir)
    launcher = parse_launcher(log_dir)
    client = parse_client_log(log_dir)
    window = determine_run_window(client, launcher, cfg.full_server_log)
    crash_present, crash_in_win, crash_out_win = parse_crash_log(log_dir, window)
    server = parse_server_log(log_dir, window)
    errors = parse_error_logs(log_dir, window)
    loader = parse_loader_logs(evidence_dir, cfg)

    bundle = RunBundle(
        evidence_dir=evidence_dir,
        log_dir=log_dir,
        cfg=cfg,
        window=window,
        launcher=launcher,
        client=client,
        server=server,
        errors=errors,
        crash_present=crash_present,
        crash_in_win=crash_in_win,
        crash_out_win=crash_out_win,
        loader=loader,
    )

    if cfg.step == STEP_LOAD_ONLY:
        criteria = [
            eval_c0_crash(bundle),
            eval_c1_loader_attach(bundle),
            eval_s0_c2_proxy_forward(bundle),
            eval_s0_c3_zero_hooks_stock(bundle),
            eval_loader_and_game_shutdown(bundle, "C4"),
            eval_hygiene(bundle, "C5"),
        ]
    elif cfg.step == STEP_WATCH_ONLY:
        criteria = [
            eval_c0_crash(bundle),
            eval_c1_loader_attach(bundle),
            eval_s1_c2_spy_hook_installed(bundle),
            eval_s1_c3_watch_logged_no_change(bundle),
            eval_s1_c4_map_matches_game(bundle),
            eval_loader_and_game_shutdown(bundle, "C5"),
            eval_hygiene(bundle, "C6"),
        ]
    elif cfg.step == STEP_LUA_BRIDGE:
        criteria = [
            eval_c0_crash(bundle),
            eval_c1_loader_attach(bundle),
            eval_s3_c2_bridge_armed(bundle),
            eval_s3_c3_save_completed(bundle),
            eval_loader_and_game_shutdown(bundle, "C4"),
            eval_hygiene(bundle, "C5"),
        ]
    elif cfg.step == STEP_CARRYOVER:
        criteria = [
            eval_c0_crash(bundle),
            eval_c1_loader_attach(bundle),
            eval_s4_c2_carryover_armed(bundle),
            eval_s3_c3_save_completed(bundle),
            eval_loader_and_game_shutdown(bundle, "C4"),
            eval_hygiene(bundle, "C5"),
        ]
    else:
        criteria = [
            eval_c0_crash(bundle),
            eval_s2_c1_loader_override(bundle),
            eval_s2_c2_first_load_no_switch(bundle),
            eval_s2_c3_both_players(bundle),
            eval_s2_c4_supply(bundle),
            eval_s2_c5_battle_began(bundle),
            eval_s2_c6_strategic_return(bundle),
            eval_loader_and_game_shutdown(bundle, "C7"),
            eval_hygiene(bundle, "C8"),
        ]

    verdict, code, summary = synthesize_verdict(cfg.step, criteria)
    return CheckReport(
        step=cfg.step,
        evidence_dir=str(evidence_dir),
        log_dir=str(log_dir),
        loader_dir=str(loader.loader_dir) if loader.loader_dir else "(none)",
        verdict=verdict,
        code=code,
        summary=summary,
        window=window,
        files_checked=_collect_checked_files(bundle),
        criteria=criteria,
        diagnostics=build_diagnostics(bundle),
        screen_checks=list(ON_SCREEN_CHECKS_BY_STEP[cfg.step]),
    )


# ---------------------------------------------------------------------------
# Output formatters & CLI
# ---------------------------------------------------------------------------


def format_text_report(report: CheckReport) -> str:
    """Format a CheckReport with one top verdict line plus per-criterion file:line evidence."""
    verdict_line = (
        f"VERDICT: {report.verdict}" if report.verdict == "PASS" else f"VERDICT: {report.verdict} ({report.code})"
    )
    lines = [
        verdict_line,
        f"Step:     {report.step}",
        f"Summary:  {report.summary}",
        f"Evidence: {report.evidence_dir} (logs: {report.log_dir}; loader: {report.loader_dir})",
        f"Window:   {fmt_ts(report.window.start)} .. {fmt_ts(report.window.end)} [{report.window.basis}]",
        f"Files:    {', '.join(report.files_checked) if report.files_checked else '(none found)'}",
        "",
        "Criteria:",
    ]
    for crit in report.criteria:
        tag = f"{crit.status}" if crit.status == "PASS" else f"{crit.status}/{crit.reason_code}"
        lines.append(f"  [{tag:28s}] {crit.code} {crit.name}: {crit.detail}")
        for ev in crit.evidence:
            lines.append(f"                                 -> {ev}")

    if report.diagnostics:
        lines.append("")
        lines.append("Diagnostics & safety:")
        for note in report.diagnostics:
            lines.append(f"  - {note}")

    lines.append("")
    lines.append("On-screen / runner checks required (cannot be proven from logs):")
    for idx, item in enumerate(report.screen_checks, 1):
        lines.append(f"  {idx}. {item}")

    return "\n".join(lines)


def report_to_dict(report: CheckReport) -> dict[str, Any]:
    """Convert CheckReport to JSON-serializable dict."""
    return {
        "step": report.step,
        "evidence_dir": report.evidence_dir,
        "log_dir": report.log_dir,
        "loader_dir": report.loader_dir,
        "verdict": report.verdict,
        "code": report.code,
        "summary": report.summary,
        "window": {
            "start": fmt_ts(report.window.start),
            "end": fmt_ts(report.window.end),
            "basis": report.window.basis,
        },
        "files_checked": report.files_checked,
        "criteria": [dataclasses.asdict(c) for c in report.criteria],
        "diagnostics": report.diagnostics,
        "screen_checks": report.screen_checks,
    }


def build_arg_parser() -> argparse.ArgumentParser:
    """Create CLI argument parser."""
    parser = argparse.ArgumentParser(
        prog="dllcheck.py",
        description="Read-only offline pass/fail checker for Deep Front DLL game runs (Steps 0-4).",
    )
    parser.add_argument(
        "evidence_dir",
        type=Path,
        help="Path to evidence run directory (containing log/ and loader/, or logs directly).",
    )
    parser.add_argument(
        "--step",
        type=int,
        choices=(0, 1, 2, 3, 4),
        required=True,
        help="DLL rollout step to grade: 0 (load only), 1 (watch), 2 (map swap), 3 (Lua bridge), 4 (carry-over).",
    )
    parser.add_argument("--json", action="store_true", help="Emit JSON instead of human-readable text.")
    parser.add_argument(
        "--full-server-log", action="store_true", help="Scan all of InstanceLog_16000.txt without run-window scoping."
    )
    parser.add_argument(
        "--loader-dir", type=Path, default=None, help="Explicit loader log directory (default: <evidence-dir>/loader/)."
    )
    parser.add_argument("--expected-stock-map", default=None, help="Expected stock tactical instance name.")
    parser.add_argument(
        "--expected-chosen-map", default=None, help="Expected overridden deeper tactical instance name (Step 2)."
    )
    parser.add_argument(
        "--expected-chosen-ted", default=None, help="Expected tactical .TED filename loaded by client (Step 2)."
    )
    parser.add_argument(
        "--expected-supply", type=int, default=None, help="Expected pre-battle supply for both sides (Step 2)."
    )
    parser.add_argument(
        "--expected-supply-allies",
        type=int,
        default=None,
        help="Expected pre-battle supply for Allies faction 11 (Step 2).",
    )
    parser.add_argument(
        "--expected-supply-central",
        type=int,
        default=None,
        help="Expected pre-battle supply for Central faction 12 (Step 2).",
    )
    parser.add_argument(
        "--expected-log-only",
        type=int,
        choices=(0, 1),
        default=None,
        help="Require Step 3/4 header log_only to equal 0 or 1.",
    )
    parser.add_argument(
        "--require-save",
        action="store_true",
        help="Require at least one completed campaign save in Step 3/4.",
    )
    parser.add_argument(
        "--require-bridge-log",
        action="append",
        default=[],
        help="Require substring in a Step 3/4 bridge_log msg= line (repeatable).",
    )
    parser.add_argument(
        "--allow-launcher-terminate",
        action="store_true",
        help=(
            "Treat missing loader SHUTDOWN as PASS when ClientLauncher cleanly terminated server (0x0) "
            "after client Main_Loop exit."
        ),
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    """CLI entry point."""
    args = build_arg_parser().parse_args(argv)
    if not args.evidence_dir.exists():
        print(f"ERROR: evidence directory not found: {args.evidence_dir}", file=sys.stderr)
        return EXIT_INCONCLUSIVE

    cfg = CheckConfig(
        step=args.step,
        full_server_log=args.full_server_log,
        loader_dir=args.loader_dir,
        expected_stock_map=args.expected_stock_map,
        expected_chosen_map=args.expected_chosen_map,
        expected_chosen_ted=args.expected_chosen_ted,
        expected_supply=args.expected_supply,
        expected_supply_allies=args.expected_supply_allies,
        expected_supply_central=args.expected_supply_central,
        expected_log_only=args.expected_log_only,
        require_save=args.require_save,
        require_bridge_logs=tuple(args.require_bridge_log),
        allow_launcher_terminate=args.allow_launcher_terminate,
    )
    report = check_evidence_dir(args.evidence_dir, cfg)
    if args.json:
        print(json.dumps(report_to_dict(report), indent=2))
    else:
        print(format_text_report(report))

    if report.verdict == "PASS":
        return EXIT_PASS
    if report.verdict == "FAIL":
        return EXIT_FAIL
    return EXIT_INCONCLUSIVE


if __name__ == "__main__":
    raise SystemExit(main())
