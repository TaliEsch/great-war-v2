"""Objective Stage 1, 2, 5, and 6 AI run grader across all rotated damage, error, and mod logs.

Parses every rotated ``InstanceLog_Damage_16000.txt*`` file in chronological order,
filters strictly to the run's UTC window and AI owner avatar (Skirmish ``TEXT_AI_NAME_*``
or Campaign ``AIPLAYER`` / ``AIPLAYER_*`` — never by faction name string), pairs
``Found file`` ``V2_TEST_*.lua`` (Stage 1), ``V2_TEST2_*.lua`` (Stage 2),
``V2_TEST5_*.lua`` (Stage 5 tactical trench siting), or ``V2_TEST6_*.lua``
(Stage 6 strategic Campaign) / ``*_ack.lua`` receipts from ``Mod_Log_16000.txt*``,
checks the Stage 2 ``0-120 s`` ``atk_prep_fired`` to close-contact ``atk_wave_arrived``
timing window (or bounded ``0-240 s`` ``atk_called_off`` to Wave 2 ``atk_wave_arrived``
window when an intervening ``HOLD_REBUILD`` occurred), requires paired ``ax_*``/``vg_*``
coordinate receipts with vanguard arrival within the axis sector, enforces the mandatory
``>= 10`` post-arrival AI mobile-unit contact hits gate against player units and
``atk_fallback`` rejection (``--stage auto|1|2|5|6``), enforces Stage 5 siting E1/E2
receipts and zero faults, enforces Stage 6 strategic receipts and zero cap/reload/overcap
faults, scans ``InstanceErrorLog_16000.txt*`` and ``InstanceLog_16000.txt*`` for Lua
errors and bad-state assertions, and emits a repeatable PASS/FAIL/INCONCLUSIVE verdict
with raw evidence counts.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import sys
from collections import Counter, deque
from dataclasses import dataclass, field
from datetime import UTC, datetime
from pathlib import Path

AI_OWNER_PREFIX = "TEXT_AI_NAME_"
# Engine logs 1,000,000+ HP damage on despawn/cleanup kills; exclude from combat attrition.
CLEANUP_DAMAGE_THRESHOLD = 1_000_000.0
# Minimum AI unit hits or actual HP lost inside the run window to count as real contact.
MIN_CONTACT_HITS = 10
MIN_CONTACT_HP = 50.0

_LOG_TS_RE = re.compile(r"(\d{2})-(\d{2})-(\d{4}) (\d{2}):(\d{2}):(\d{2}),(\d{3})\|")
_PHASE_TS_RE = re.compile(r"^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2}):(\d{2})Z\b")
_DAMAGE_RE = re.compile(
    r"(\d{2}-\d{2}-\d{4} \d{2}:\d{2}:\d{2},\d{3})\|\s+"
    r"\[(\d+) \(([^)]+)\) -> (\d+) \(([^)]+)\)\]\s+"
    r"Process_Take_Damage_As_Damage:\s+(.*)"
)
_RECEIPT_RE = re.compile(r"Found file\b.*V2_TEST_([A-Za-z0-9_]+)\.lua\b", re.IGNORECASE)
_RECEIPT2_RE = re.compile(r"Found file\b.*V2_TEST2_([A-Za-z0-9_]+)\.lua\b", re.IGNORECASE)
_RECEIPT5_RE = re.compile(r"Found file\b.*V2_TEST5_([A-Za-z0-9_]+)\.lua\b", re.IGNORECASE)
_RECEIPT6_RE = re.compile(r"Found file\b.*V2_TEST6_([A-Za-z0-9_]+)\.lua\b", re.IGNORECASE)
_TACTICAL_SCRIPT_RE = re.compile(r"Found file\b.*V2_BESTAI_TACTICAL\.lua\b", re.IGNORECASE)
_STRATEGIC_SCRIPT_RE = re.compile(r"Found file\b.*V2_BESTAI_STRATEGIC\.lua\b", re.IGNORECASE)
_DELEGATE_BOOT_RE = re.compile(
    r"Found file\b.*(?:V2_TEST2?_(?:atk_)?delegate_ok|V2_TEST5_siting_init)\.lua\b", re.IGNORECASE
)
_STRAT_BOOT_RE = re.compile(r"Found file\b.*V2_TEST6_strat_init\.lua\b", re.IGNORECASE)
_LUA_ERROR_RE = re.compile(
    r"(?:Lua error|LUA_ERROR|\bScript error|stack traceback|attempt to (?:index|call|perform)|"
    r"BAD DATA|InWire|invalid state)",
    re.IGNORECASE,
)
_KNOWN_ENGINE_BAD_DATA_HEAD = "*** BAD DATA ***"
# Known unmodded build-17044257 C++ EnumConverter assertion emitted on Turn 1 structure queries
# across all stock and modded campaign runs since P100; counted separately as known_engine_bad_data.
_KNOWN_ENGINE_BAD_DATA_PROBLEM = (
    "EnumConverterClass::Parse_Single_Enum_Value - "
    "Failed to find value 4294967295 in enum StrategicStructureCategoryType."
)
_AVATAR_RE = re.compile(r"Avatar \(([^)]+)\) notified of owned object damage")
_UNIT_PREFIXES = ("UNIT_", "COMPANY_", "MK4_TANK_", "TANK_")
_STRUCTURE_PREFIXES = (
    "TRENCH_",
    "FIRING_TRENCH_",
    "COMMUNICATION_TRENCH_",
    "STRUCTURE_",
    "TURRET_",
    "GRID_PLACE_RAZORWIRE_",
)
_IGNORED_SUBSTRINGS = ("_DESTROYABLE", "INVISIBLE_")
# Aligned with tools/twwf/package.py STAGE1_AI_RECEIPTS and STAGE2_AI_RECEIPTS.
_TICK_PREFIXES = tuple(f"t{s:03d}" for s in range(20, 301, 20))
_SENSING_EXACT = frozenset(
    {"read_l1", "read_p20", "read_p40", "read_p60", "trigger_losses", "trigger_tank", "trigger_contest"}
)
_SENSING_TICK_TAGS = ("_l1", "_tank", "_contest", "_p20", "_p40", "_p60")
_QUIET_FORBIDDEN_EXACT = frozenset(
    {
        "read_l1",
        "read_p20",
        "read_p40",
        "read_p60",
        "trigger_losses",
        "trigger_tank",
        "trigger_contest",
        "act_stop_feed",
        "act_yield",
        "yield_fallback",
        "def_arty",
        "act_killbox",
        "hold_killbox",
        "act_retake",
        "counterattack",
    }
)
_QUIET_FORBIDDEN_TICK_TAGS = ("_l1", "_tank", "_contest", "_p20", "_p40", "_p60")
_EXPLICIT_FAULTS = frozenset({"delegate_fallback", "defend_fallback", "atk_fallback", "strat_built_overcap"})
_STAGE5_REQUIRED = (
    "siting_init",
    "siting_no_sup_ok",
    "siting_e1_zero_cost",
    "siting_e2_no_snap_ok",
    "siting_accept_90_ok",
    "siting_comm_ok",
    "siting_done",
)
_STAGE6_REQUIRED = ("strat_init", "strat_turn_1", "strat_floor_ok", "strat_atk_cap_ok", "strat_built_cap2")
_STAGE6_BUILD_ANY = frozenset({"strat_built_depot", "strat_built_hospital", "strat_built_other"})
_STAGE2_REQUIRED = (
    "atk_delegate_ok",
    "atk_mode_on",
    "atk_axis_picked",
    "atk_prep_fired",
    "atk_wave_launched",
    "atk_wave_moving",
    "atk_wave_arrived",
    "in_see_y",
)
# Prep fire triggers at weapon engagement range (2400..4000u); atk_wave_arrived requires close contact (<= 650u).
STAGE2_MAX_PREP_TO_ARRIVAL_S = 120.0
# When Wave 1 calls off (HOLD_REBUILD max 60 ticks = 120s) before Wave 2 arrives, bound post-call-off arrival
# to rebuild_max (120s) + prep-to-arrival (120s) = 240s so indefinite post-call-off stalls still fail.
STAGE2_MAX_REBUILD_TO_ARRIVAL_S = 240.0
# Axis sector radius (3600u, enemy_commander_attackData.lua) + close-contact range (650u):
# allows arrival on a forward spotted enemy company inside the axis sector while rejecting backline stalls.
STAGE2_MAX_AXIS_VANGUARD_DIST = 4250.0
# Opposite-axis receipts from the same emit_coord_pair burst arrive within a few milliseconds.
_COORD_BURST_WINDOW_S = 0.5
_AI_MOBILE_ATTACKER_PREFIXES = (
    "UNIT_INF_",
    "COMPANY_INFANTRY_",
    "UNIT_VEH_",
    "TANK_",
    "MK1_",
    "MK4_",
    "MK5_",
    "FRENCH_HEAVY_TANK_",
    "STURMPANZER",
    "FLAKPANZER",
    "WHIPPET",
    "FT17",
    "STCHAMOND",
    "A7V",
)
_COORD_RECEIPT_RE = re.compile(r"^(ax|vg)_(x|y)_([mp])(\d\d)$")


@dataclass
class DamageSummary:
    """Owner-filtered damage counts across all rotated damage logs in the run window."""

    files_read: list[str] = field(default_factory=list)
    ai_owners: list[str] = field(default_factory=list)
    ai_unit_hits: int = 0
    ai_unit_kills: int = 0
    ai_unit_hp_final: float = 0.0
    ai_unit_hp_actual: float = 0.0
    ai_unit_types: dict[str, int] = field(default_factory=dict)
    ai_structure_hits: int = 0
    ai_structure_hp_final: float = 0.0
    human_unit_hits: int = 0
    human_unit_hp_final: float = 0.0
    ai_infantry_hits_on_human: int = 0
    ai_infantry_hp_on_human: float = 0.0
    ai_rifle_hits_on_human: int = 0
    ai_rifle_hp_on_human: float = 0.0
    ai_infantry_hits_after_arrival: int = 0
    ai_infantry_hp_after_arrival: float = 0.0
    ai_infantry_human_targets: dict[str, int] = field(default_factory=dict)
    first_ai_infantry_hit_utc: str | None = None
    first_ai_hit_utc: str | None = None
    last_ai_hit_utc: str | None = None


@dataclass
class ModLogSummary:
    """Paired receipts and engine Lua/assertion error counts in the run window."""

    paired: list[str] = field(default_factory=list)
    unpaired: list[str] = field(default_factory=list)
    faults: list[str] = field(default_factory=list)
    receipt_times: dict[str, str] = field(default_factory=dict)
    receipt_epoch_s: dict[str, float] = field(default_factory=dict)
    coord_events: list[tuple[float, str]] = field(default_factory=list)
    lua_errors: int = 0
    lua_error_lines: list[str] = field(default_factory=list)
    known_engine_bad_data: int = 0


@dataclass
class GradeReport:
    """Structured Stage 1, 2, 5, or 6 grading verdict and raw evidence counts."""

    evidence_dir: str
    mode: str
    window_start: str
    window_end: str
    first_move_utc: str | None
    verdict: str
    reasons: list[str]
    sensing_receipts: list[str]
    damage: DamageSummary
    mod_log: ModLogSummary
    prep_to_arrival_s: float | None = None
    post_calloff_arrival_s: float | None = None


def parse_log_ts(text: str) -> datetime | None:
    """Parse an engine log timestamp ``MM-DD-YYYY HH:MM:SS,mmm`` into UTC."""
    match = _LOG_TS_RE.search(text)
    if not match:
        return None
    month, day, year, hour, minute, second, ms = (int(g) for g in match.groups())
    return datetime(year, month, day, hour, minute, second, ms * 1000, tzinfo=UTC)


def parse_iso_utc(raw: str) -> datetime:
    """Parse ``YYYY-MM-DD HH:MM:SSZ`` or ISO-8601 UTC string."""
    cleaned = raw.strip().replace("T", " ").rstrip("Z")
    fmt = "%Y-%m-%d %H:%M:%S.%f" if "." in cleaned else "%Y-%m-%d %H:%M:%S"
    return datetime.strptime(cleaned, fmt).replace(tzinfo=UTC)


def fmt_utc(dt: datetime | None) -> str | None:
    """Format a UTC datetime as ``YYYY-MM-DD HH:MM:SSZ``."""
    return dt.strftime("%Y-%m-%d %H:%M:%SZ") if dt is not None else None


def _rotation_sort_key(path: Path, base_name: str) -> tuple[int, str]:
    """Order rotated logs chronologically: highest numeric suffix (oldest) down to base file (newest)."""
    if path.name == base_name:
        return (0, path.name)
    suffix = path.name[len(base_name) + 1 :] if path.name.startswith(base_name + ".") else ""
    if suffix.isdigit():
        return (-int(suffix), path.name)
    return (1, path.name)


def _chronological_logs(log_dir: Path, base_name: str) -> list[Path]:
    matches = [p for p in log_dir.glob(f"{base_name}*") if p.is_file()]
    return sorted(matches, key=lambda p: _rotation_sort_key(p, base_name))


def _parse_phase_log(phase_path: Path) -> tuple[datetime | None, datetime | None, datetime | None]:
    if not phase_path.is_file():
        return None, None, None
    first_ts: datetime | None = None
    last_ts: datetime | None = None
    first_move: datetime | None = None
    with phase_path.open("r", encoding="utf-8", errors="replace") as handle:
        for line in handle:
            match = _PHASE_TS_RE.match(line)
            if not match:
                continue
            ts = datetime(*(int(g) for g in match.groups()), tzinfo=UTC)
            first_ts = ts if first_ts is None else min(first_ts, ts)
            last_ts = ts if last_ts is None else max(last_ts, ts)
            if first_move is None and "FIRST MOVE ORDER" in line.upper():
                first_move = ts
    return first_ts, last_ts, first_move


def _scan_mod_boots(
    log_dir: Path, floor_ts: datetime | None, *, strategic: bool = False
) -> tuple[datetime | None, datetime | None]:
    script_re = _STRATEGIC_SCRIPT_RE if strategic else _TACTICAL_SCRIPT_RE
    boot_re = _STRAT_BOOT_RE if strategic else _DELEGATE_BOOT_RE
    script_boots: list[datetime] = []
    delegate_boots: list[datetime] = []
    last_ts: datetime | None = None
    for path in _chronological_logs(log_dir, "Mod_Log_16000.txt"):
        with path.open("r", encoding="utf-8", errors="replace") as handle:
            for line in handle:
                ts = parse_log_ts(line)
                if ts is None:
                    continue
                if script_re.search(line):
                    script_boots.append(ts)
                elif boot_re.search(line):
                    delegate_boots.append(ts)
                last_ts = ts if last_ts is None else max(last_ts, ts)
    boots = script_boots or delegate_boots
    if not boots:
        return None, last_ts
    if floor_ts is not None:
        in_run = [b for b in boots if b >= floor_ts]
        return (in_run[0] if in_run else boots[-1]), last_ts
    if strategic and delegate_boots:
        init_ts = delegate_boots[-1]
        prior_scripts = [b for b in script_boots if b <= init_ts]
        return (prior_scripts[-1] if prior_scripts else init_ts), last_ts
    return boots[-1], last_ts


def _last_instance_ts(log_dir: Path, start: datetime) -> datetime | None:
    best: datetime | None = None
    for path in _chronological_logs(log_dir, "InstanceLog_16000.txt"):
        with path.open("r", encoding="utf-8", errors="replace") as handle:
            for line in handle:
                ts = parse_log_ts(line)
                if ts is not None and ts >= start:
                    best = ts if best is None else max(best, ts)
    return best


def resolve_window(
    ev_dir: Path,
    start_override: str | None = None,
    end_override: str | None = None,
    *,
    strategic: bool = False,
) -> tuple[datetime, datetime, datetime | None]:
    """Infer the run UTC window anchored to phase.log and latest AI boot."""
    p_start, p_end, first_move = _parse_phase_log(ev_dir / "phase.log")
    log_dir = ev_dir / "log"
    m_start, m_end = _scan_mod_boots(log_dir, p_start, strategic=strategic)
    start = parse_iso_utc(start_override) if start_override else (m_start or p_start)
    if start is None:
        raise ValueError(f"Could not determine run start UTC in {ev_dir}")
    if end_override:
        end = parse_iso_utc(end_override)
    else:
        inst_end = _last_instance_ts(log_dir, start)
        candidates = [t for t in (m_end, p_end, inst_end) if t is not None and t >= start]
        end = max(candidates) if candidates else start
    return start, end, first_move


def _classify_target(target_type: str) -> str | None:
    upper = target_type.upper()
    if any(tok in upper for tok in _IGNORED_SUBSTRINGS):
        return None
    if upper.startswith(_STRUCTURE_PREFIXES):
        return "structure"
    if upper.startswith(_UNIT_PREFIXES):
        return "unit"
    return None


def _is_mobile_combat_attacker(attacker_type: str) -> bool:
    upper = attacker_type.upper()
    if any(tok in upper for tok in _IGNORED_SUBSTRINGS) or upper.startswith(_STRUCTURE_PREFIXES):
        return False
    return upper.startswith(_AI_MOBILE_ATTACKER_PREFIXES) or upper.endswith("_HARDPOINT_UNIT")


@dataclass
class _DamageCollector:
    window_start: datetime
    window_end: datetime
    ai_prefix: str
    contact_after_epoch_s: float | None = None
    summary: DamageSummary = field(default_factory=DamageSummary)
    unit_counts: Counter[str] = field(default_factory=Counter)
    human_target_counts: Counter[str] = field(default_factory=Counter)
    ai_owners: set[str] = field(default_factory=set)
    known_owners: dict[str, str] = field(default_factory=dict)
    pending: dict[tuple[str, str], dict[str, object]] = field(default_factory=dict)

    def _flush_pending_key(self, key: tuple[str, str]) -> None:
        block = self.pending.pop(key, None)
        if not block or block.get("final") is None:
            return
        owner = self.known_owners.get(key[1])
        ts = block.get("ts")
        if owner and isinstance(ts, datetime):
            self.record(block, ts, str(block.get("attacker", "")), str(block.get("target", "")), owner)

    def flush_all(self) -> None:
        for key in list(self.pending):
            self._flush_pending_key(key)

    def _record_human_unit_hit(self, ts: datetime, attacker_type: str, target_type: str, final_dmg: float) -> None:
        self.summary.human_unit_hits += 1
        self.summary.human_unit_hp_final += final_dmg
        if not _is_mobile_combat_attacker(attacker_type):
            return
        self.summary.ai_infantry_hits_on_human += 1
        self.summary.ai_infantry_hp_on_human += final_dmg
        if attacker_type.upper().startswith("UNIT_INF_"):
            self.summary.ai_rifle_hits_on_human += 1
            self.summary.ai_rifle_hp_on_human += final_dmg
        if self.contact_after_epoch_s is not None and ts.timestamp() >= self.contact_after_epoch_s:
            self.summary.ai_infantry_hits_after_arrival += 1
            self.summary.ai_infantry_hp_after_arrival += final_dmg
            self.human_target_counts[target_type] += 1
        ts_str = fmt_utc(ts)
        if self.summary.first_ai_infantry_hit_utc is None or (
            ts_str and ts_str < self.summary.first_ai_infantry_hit_utc
        ):
            self.summary.first_ai_infantry_hit_utc = ts_str

    def record(
        self,
        block: dict[str, object],
        ts: datetime,
        attacker_type: str,
        target_type: str,
        owner: str,
    ) -> None:
        final_val = block.get("final")
        final_dmg = float(final_val) if isinstance(final_val, (int, float)) else 0.0
        if final_dmg <= 0.0 or final_dmg >= CLEANUP_DAMAGE_THRESHOLD:
            return
        kind = _classify_target(target_type)
        if kind is None:
            return
        is_ai = owner.startswith(self.ai_prefix) or (
            self.ai_prefix == AI_OWNER_PREFIX and (owner == "AIPLAYER" or owner.startswith("AIPLAYER_"))
        )
        if is_ai:
            self.ai_owners.add(owner)
        if kind == "structure":
            if is_ai:
                self.summary.ai_structure_hits += 1
                self.summary.ai_structure_hp_final += final_dmg
            return
        if not is_ai:
            self._record_human_unit_hit(ts, attacker_type, target_type, final_dmg)
            return
        before_raw = block.get("before")
        after_raw = block.get("after")
        before_hp = float(before_raw) if isinstance(before_raw, (int, float)) else None
        after_hp = float(after_raw) if isinstance(after_raw, (int, float)) else None
        actual = max(0.0, before_hp - after_hp) if before_hp is not None and after_hp is not None else final_dmg
        self.summary.ai_unit_hits += 1
        self.summary.ai_unit_hp_final += final_dmg
        self.summary.ai_unit_hp_actual += actual
        if after_hp is not None and after_hp <= 0.0 and (before_hp is None or before_hp > 0.0):
            self.summary.ai_unit_kills += 1
        self.unit_counts[target_type] += 1
        ts_str = fmt_utc(ts)
        if self.summary.first_ai_hit_utc is None or (ts_str and ts_str < self.summary.first_ai_hit_utc):
            self.summary.first_ai_hit_utc = ts_str
        if self.summary.last_ai_hit_utc is None or (ts_str and ts_str > self.summary.last_ai_hit_utc):
            self.summary.last_ai_hit_utc = ts_str

    def scan_file(self, path: Path) -> None:
        with path.open("r", encoding="utf-8", errors="replace") as handle:
            for line in handle:
                if "Process_Take_Damage_As_Damage:" not in line:
                    continue
                match = _DAMAGE_RE.search(line)
                if not match:
                    continue
                ts = parse_log_ts(match.group(1) + "|")
                if ts is None or ts < self.window_start or ts > self.window_end:
                    continue
                key = (match.group(2), match.group(4))
                attacker_type = match.group(3)
                target_type = match.group(5)
                body = match.group(6)
                if body.startswith("target health before damage calculations:"):
                    self._flush_pending_key(key)
                    self.pending[key] = {
                        "before": float(body.rsplit(":", 1)[1].strip()),
                        "final": None,
                        "after": None,
                        "ts": ts,
                        "attacker": attacker_type,
                        "target": target_type,
                    }
                    continue
                block = self.pending.setdefault(
                    key,
                    {
                        "before": None,
                        "final": None,
                        "after": None,
                        "ts": ts,
                        "attacker": attacker_type,
                        "target": target_type,
                    },
                )
                if body.startswith("Final damage amount:"):
                    block["final"] = float(body.rsplit(":", 1)[1].strip())
                    block["ts"] = ts
                elif body.startswith("target health after damage calculations:"):
                    block["after"] = float(body.rsplit(":", 1)[1].strip())
                else:
                    av = _AVATAR_RE.search(body)
                    if av:
                        owner = av.group(1)
                        self.known_owners[key[1]] = owner
                        self.record(block, ts, attacker_type, target_type, owner)
                        self.pending.pop(key, None)


def parse_damage_logs(
    log_dir: Path,
    window_start: datetime,
    window_end: datetime,
    ai_owner_prefix: str = AI_OWNER_PREFIX,
    contact_after_epoch_s: float | None = None,
) -> DamageSummary:
    """Scan all rotated ``InstanceLog_Damage_16000.txt*`` files chronologically inside the run window."""
    collector = _DamageCollector(
        window_start=window_start,
        window_end=window_end,
        ai_prefix=ai_owner_prefix,
        contact_after_epoch_s=contact_after_epoch_s,
    )
    for path in _chronological_logs(log_dir, "InstanceLog_Damage_16000.txt"):
        collector.summary.files_read.append(path.name)
        collector.scan_file(path)
    collector.flush_all()
    summary = collector.summary
    summary.ai_owners = sorted(collector.ai_owners)
    summary.ai_unit_types = dict(collector.unit_counts.most_common())
    summary.ai_infantry_human_targets = dict(collector.human_target_counts.most_common())
    summary.ai_unit_hp_final = round(summary.ai_unit_hp_final, 2)
    summary.ai_unit_hp_actual = round(summary.ai_unit_hp_actual, 2)
    summary.ai_structure_hp_final = round(summary.ai_structure_hp_final, 2)
    summary.human_unit_hp_final = round(summary.human_unit_hp_final, 2)
    summary.ai_infantry_hp_on_human = round(summary.ai_infantry_hp_on_human, 2)
    summary.ai_rifle_hp_on_human = round(summary.ai_rifle_hp_on_human, 2)
    summary.ai_infantry_hp_after_arrival = round(summary.ai_infantry_hp_after_arrival, 2)
    return summary


def _iter_window_lines(log_dir: Path, base_name: str, window: tuple[datetime, datetime]):
    window_start, window_end = window
    last_ts: datetime | None = None
    for path in _chronological_logs(log_dir, base_name):
        with path.open("r", encoding="utf-8", errors="replace") as handle:
            for line in handle:
                ts = parse_log_ts(line)
                if ts is not None:
                    last_ts = ts
                if last_ts is not None and window_start <= last_ts <= window_end:
                    yield last_ts, line


def _scan_error_series(
    log_dir: Path,
    base_name: str,
    window: tuple[datetime, datetime],
    out: list[str],
) -> int:
    known_bad = 0
    lines = (line for _, line in _iter_window_lines(log_dir, base_name, window))
    buf: deque[str] = deque()
    for _ in range(2):
        nxt = next(lines, None)
        if nxt is None:
            break
        buf.append(nxt)
    while buf:
        line = buf.popleft()
        nxt = next(lines, None)
        if nxt is not None:
            buf.append(nxt)
        if not _LUA_ERROR_RE.search(line):
            continue
        if _KNOWN_ENGINE_BAD_DATA_HEAD in line and _KNOWN_ENGINE_BAD_DATA_PROBLEM in "".join(buf):
            known_bad += 1
            continue
        out.append(line.strip())
    return known_bad


def _is_fault_receipt(name: str) -> bool:
    return name in _EXPLICIT_FAULTS or name.endswith(("_fault", "_error"))


def parse_mod_log(
    log_dir: Path,
    window_start: datetime,
    window_end: datetime,
    prefix: str = "V2_TEST",
) -> ModLogSummary:
    """Extract paired ``Found file`` receipts and Lua/assertion errors.

    Matches ``V2_TEST_*`` (Stage 1), ``V2_TEST2_*`` (Stage 2), ``V2_TEST5_*`` (Stage 5),
    or ``V2_TEST6_*`` (Stage 6).
    """
    summary = ModLogSummary()
    base_seen: dict[str, tuple[str, float]] = {}
    acks: set[str] = set()
    raw_coords: list[tuple[float, str]] = []
    receipt_re = {
        "V2_TEST": _RECEIPT_RE,
        "V2_TEST2": _RECEIPT2_RE,
        "V2_TEST5": _RECEIPT5_RE,
        "V2_TEST6": _RECEIPT6_RE,
    }[prefix]
    window = (window_start, window_end)
    for last_ts, line in _iter_window_lines(log_dir, "Mod_Log_16000.txt", window):
        if _LUA_ERROR_RE.search(line):
            summary.lua_error_lines.append(line.strip())
        m = receipt_re.search(line)
        if not m:
            continue
        tag = m.group(1).lower()
        if tag.endswith("_ack"):
            acks.add(tag[:-4])
        else:
            if tag not in base_seen:
                base_seen[tag] = (fmt_utc(last_ts) or "", last_ts.timestamp())
            if _COORD_RECEIPT_RE.match(tag):
                raw_coords.append((last_ts.timestamp(), tag))
    summary.known_engine_bad_data += _scan_error_series(
        log_dir, "InstanceLog_16000.txt", window, summary.lua_error_lines
    )
    summary.known_engine_bad_data += _scan_error_series(
        log_dir, "InstanceErrorLog_16000.txt", window, summary.lua_error_lines
    )
    summary.paired = sorted(name for name in base_seen if name in acks)
    orphan_base = [name for name in base_seen if name not in acks]
    orphan_ack = [f"{name}_ack" for name in acks if name not in base_seen]
    summary.unpaired = sorted(orphan_base + orphan_ack)
    summary.faults = sorted(name for name in base_seen if _is_fault_receipt(name))
    summary.receipt_times = {name: base_seen[name][0] for name in summary.paired}
    summary.receipt_epoch_s = {name: base_seen[name][1] for name in summary.paired}
    paired_set = set(summary.paired)
    summary.coord_events = [(ts_s, tag) for ts_s, tag in raw_coords if tag in paired_set]
    summary.lua_errors = len(summary.lua_error_lines)
    return summary


def _is_sensing_receipt(name: str) -> bool:
    return name in _SENSING_EXACT or (
        name.startswith(_TICK_PREFIXES) and any(name.endswith(tag) for tag in _SENSING_TICK_TAGS)
    )


def _is_quiet_false_trigger(name: str) -> bool:
    return name in _QUIET_FORBIDDEN_EXACT or (
        name.startswith(_TICK_PREFIXES) and any(name.endswith(tag) for tag in _QUIET_FORBIDDEN_TICK_TAGS)
    )


def _collect_common_log_failures(mod_log: ModLogSummary) -> list[str]:
    reasons: list[str] = []
    if mod_log.lua_errors > 0:
        reasons.append(f"lua_errors={mod_log.lua_errors}")
    if mod_log.unpaired:
        reasons.append(f"unpaired_receipts={','.join(mod_log.unpaired)}")
    if mod_log.faults:
        reasons.append(f"fault_receipts={','.join(mod_log.faults)}")
    return reasons


def _collect_base_failures(mod_log: ModLogSummary) -> list[str]:
    reasons = _collect_common_log_failures(mod_log)
    paired = set(mod_log.paired)
    if "delegate_ok" not in paired:
        reasons.append("missing_delegate_ok")
    if not any(r.startswith("fortify_") for r in paired):
        reasons.append("missing_fortify")
    if not any(r.startswith("defend_") for r in paired):
        reasons.append("missing_defend")
    if "tick_20s" not in paired and "hold_20s" not in paired:
        reasons.append("missing_tick_loop")
    return reasons


def _evaluate_gates(
    mode: str,
    damage: DamageSummary,
    mod_log: ModLogSummary,
    sensing: list[str],
) -> tuple[str, list[str]]:
    reasons = _collect_base_failures(mod_log)
    if mode == "quiet":
        false_triggers = sorted(r for r in mod_log.paired if _is_quiet_false_trigger(r))
        if false_triggers:
            reasons.append(f"quiet_false_triggers={','.join(false_triggers)}")
        return ("PASS" if not reasons else "FAIL (quiet)"), reasons
    if not damage.files_read:
        reasons.append("missing_damage_logs")
    real_ai_damage = damage.ai_unit_hits >= MIN_CONTACT_HITS or damage.ai_unit_hp_actual >= MIN_CONTACT_HP
    if real_ai_damage and not sensing:
        reasons.append(f"unnoticed_ai_combat_losses(hits={damage.ai_unit_hits},actual_hp={damage.ai_unit_hp_actual})")
        return "FAIL (sensing)", reasons
    if not reasons and not sensing:
        reasons.append("no_contact_evidence")
        return "INCONCLUSIVE (no_contact_evidence)", reasons
    return ("PASS" if not reasons else "FAIL"), reasons


def grade_stage1(
    ev_dir: Path,
    mode: str = "auto",
    start_override: str | None = None,
    end_override: str | None = None,
    ai_owner_prefix: str = AI_OWNER_PREFIX,
) -> GradeReport:
    """Grade a Stage 1 play-evidence folder objectively across all rotated logs."""
    window_start, window_end, first_move = resolve_window(ev_dir, start_override, end_override)
    if mode == "quiet" and end_override is None and first_move is not None and first_move >= window_start:
        window_end = first_move
    log_dir = ev_dir / "log"
    damage = parse_damage_logs(log_dir, window_start, window_end, ai_owner_prefix)
    mod_log = parse_mod_log(log_dir, window_start, window_end)
    resolved_mode = mode
    if mode == "auto":
        has_contact = (
            first_move is not None
            or damage.ai_unit_hits >= MIN_CONTACT_HITS
            or damage.ai_unit_hp_actual >= MIN_CONTACT_HP
        )
        resolved_mode = "contact" if has_contact else "quiet"
    sensing = sorted(r for r in mod_log.paired if _is_sensing_receipt(r))
    verdict, reasons = _evaluate_gates(resolved_mode, damage, mod_log, sensing)
    return GradeReport(
        evidence_dir=str(ev_dir),
        mode=resolved_mode,
        window_start=fmt_utc(window_start) or "",
        window_end=fmt_utc(window_end) or "",
        first_move_utc=fmt_utc(first_move),
        verdict=verdict,
        reasons=reasons,
        sensing_receipts=sensing,
        damage=damage,
        mod_log=mod_log,
    )


def _extract_coord_series(mod_log: ModLogSummary) -> tuple[list[tuple[int, int]], list[tuple[int, int]]]:
    raw = mod_log.coord_events or [
        (mod_log.receipt_epoch_s.get(tag, 0.0), tag)
        for tag in sorted(mod_log.paired, key=lambda t: (mod_log.receipt_epoch_s.get(t, 0.0), t))
        if _COORD_RECEIPT_RE.match(tag)
    ]
    by_prefix: dict[str, list[tuple[float, str, int]]] = {"ax": [], "vg": []}
    for ts_s, tag in raw:
        m = _COORD_RECEIPT_RE.match(tag)
        if not m:
            continue
        prefix, axis, sign, mag = m.groups()
        val = int(mag) * 1000
        by_prefix[prefix].append((ts_s, axis, -val if sign == "m" else val))
    out: dict[str, list[tuple[int, int]]] = {"ax": [], "vg": []}
    for prefix, items in by_prefix.items():
        cur: dict[str, int] = {}
        for idx, (ts_s, axis, val) in enumerate(items):
            cur[axis] = val
            has_burst_pair = (
                idx + 1 < len(items)
                and items[idx + 1][1] != axis
                and 0.0 <= (items[idx + 1][0] - ts_s) <= _COORD_BURST_WINDOW_S
            )
            if not has_burst_pair and "x" in cur and "y" in cur:
                out[prefix].append((cur["x"], cur["y"]))
    return out["ax"], out["vg"]


def _decode_coord_receipts(mod_log: ModLogSummary) -> dict[str, int]:
    axes, vanguards = _extract_coord_series(mod_log)
    coords: dict[str, int] = {}
    if axes:
        coords["ax_x"], coords["ax_y"] = axes[-1]
    if vanguards:
        coords["vg_x"], coords["vg_y"] = vanguards[-1]
    return coords


def _check_stage2_coords(mod_log: ModLogSummary, damage: DamageSummary) -> list[str]:
    axes, vanguards = _extract_coord_series(mod_log)
    if not axes or not vanguards:
        return ["missing_coord_receipts"]
    min_dist = min(math.hypot(vx - ax, vy - ay) for ax, ay in axes for vx, vy in vanguards)
    all_zero_origin = all(pt == (0, 0) for pt in axes)
    has_post_contact = damage.ai_infantry_hits_after_arrival >= MIN_CONTACT_HITS
    if all_zero_origin and (min_dist > STAGE2_MAX_AXIS_VANGUARD_DIST or not has_post_contact):
        return ["zero_origin_axis"]
    if min_dist > STAGE2_MAX_AXIS_VANGUARD_DIST:
        return [f"vanguard_far_from_axis(min_dist={round(min_dist)}u)"]
    return []


def _check_stage2_timing(mod_log: ModLogSummary) -> tuple[list[str], float | None, float | None]:
    if "atk_prep_fired" not in mod_log.receipt_epoch_s or "atk_wave_arrived" not in mod_log.receipt_epoch_s:
        return [], None, None
    prep_ts = mod_log.receipt_epoch_s["atk_prep_fired"]
    arr_ts = mod_log.receipt_epoch_s["atk_wave_arrived"]
    prep_to_arrival = round(arr_ts - prep_ts, 3)
    if prep_to_arrival < 0.0:
        return [f"prep_to_arrival_out_of_window({prep_to_arrival}s)"], prep_to_arrival, None
    call_off_ts = mod_log.receipt_epoch_s.get("atk_called_off")
    if call_off_ts is not None and prep_ts <= call_off_ts <= arr_ts:
        post_co = round(arr_ts - call_off_ts, 3)
        if post_co > STAGE2_MAX_REBUILD_TO_ARRIVAL_S:
            return [f"post_calloff_arrival_out_of_window({post_co}s)"], prep_to_arrival, post_co
        return [], prep_to_arrival, post_co
    if prep_to_arrival > STAGE2_MAX_PREP_TO_ARRIVAL_S:
        return [f"prep_to_arrival_out_of_window({prep_to_arrival}s)"], prep_to_arrival, None
    return [], prep_to_arrival, None


def _evaluate_stage2_gates(
    damage: DamageSummary, mod_log: ModLogSummary
) -> tuple[str, list[str], float | None, float | None]:
    reasons = _collect_common_log_failures(mod_log)
    paired = set(mod_log.paired)
    for req in _STAGE2_REQUIRED:
        if req not in paired:
            reasons.append(f"missing_{req}")
    if not any(r.startswith(_TICK_PREFIXES) and "_e" in r for r in paired):
        reasons.append("missing_tick_enemy_bucket")
    if not any(r.startswith(_TICK_PREFIXES) and "_c" in r for r in paired):
        reasons.append("missing_tick_company_bucket")
    reasons.extend(_check_stage2_coords(mod_log, damage))
    if not damage.files_read:
        reasons.append("missing_damage_logs")
    elif "atk_wave_arrived" in mod_log.receipt_epoch_s:
        if damage.ai_infantry_hits_after_arrival < MIN_CONTACT_HITS:
            reasons.append(
                f"missing_post_arrival_contact(hits={damage.ai_infantry_hits_after_arrival},"
                f"total={damage.ai_infantry_hits_on_human})"
            )
    elif damage.ai_infantry_hits_on_human < MIN_CONTACT_HITS:
        reasons.append(f"missing_ai_infantry_contact(hits={damage.ai_infantry_hits_on_human})")
    timing_reasons, prep_to_arrival, post_calloff = _check_stage2_timing(mod_log)
    reasons.extend(timing_reasons)
    return ("PASS" if not reasons else "FAIL (stage2)"), reasons, prep_to_arrival, post_calloff


def grade_stage2(
    ev_dir: Path,
    start_override: str | None = None,
    end_override: str | None = None,
    ai_owner_prefix: str = AI_OWNER_PREFIX,
) -> GradeReport:
    """Grade a Stage 2 AI ATTACKING play-evidence folder against STAGE2-SPEC.md gates."""
    window_start, window_end, first_move = resolve_window(ev_dir, start_override, end_override)
    log_dir = ev_dir / "log"
    mod_log = parse_mod_log(log_dir, window_start, window_end, prefix="V2_TEST2")
    arrival_epoch_s = mod_log.receipt_epoch_s.get("atk_wave_arrived")
    damage = parse_damage_logs(
        log_dir,
        window_start,
        window_end,
        ai_owner_prefix,
        contact_after_epoch_s=arrival_epoch_s,
    )
    verdict, reasons, prep_to_arrival, post_calloff = _evaluate_stage2_gates(damage, mod_log)
    sensing = sorted(
        r
        for r in mod_log.paired
        if r.startswith(("atk_", "in_", "hp_", "dmg_", "ax_", "vg_")) or r.startswith(_TICK_PREFIXES)
    )
    return GradeReport(
        evidence_dir=str(ev_dir),
        mode="stage2",
        window_start=fmt_utc(window_start) or "",
        window_end=fmt_utc(window_end) or "",
        first_move_utc=fmt_utc(first_move),
        verdict=verdict,
        reasons=reasons,
        sensing_receipts=sensing,
        damage=damage,
        mod_log=mod_log,
        prep_to_arrival_s=prep_to_arrival,
        post_calloff_arrival_s=post_calloff,
    )


def _evaluate_stage5_gates(mod_log: ModLogSummary) -> tuple[str, list[str]]:
    reasons = _collect_common_log_failures(mod_log)
    paired = set(mod_log.paired)
    for req in _STAGE5_REQUIRED:
        if req not in paired:
            reasons.append(f"missing_{req}")
    return ("PASS" if not reasons else "FAIL (stage5)"), reasons


def grade_stage5(
    ev_dir: Path,
    start_override: str | None = None,
    end_override: str | None = None,
) -> GradeReport:
    """Grade a Stage 5 Design-C tactical trench siting play-evidence folder objectively."""
    window_start, window_end, first_move = resolve_window(ev_dir, start_override, end_override)
    log_dir = ev_dir / "log"
    mod_log = parse_mod_log(log_dir, window_start, window_end, prefix="V2_TEST5")
    verdict, reasons = _evaluate_stage5_gates(mod_log)
    sensing = sorted(r for r in mod_log.paired if r.startswith("siting_"))
    return GradeReport(
        evidence_dir=str(ev_dir),
        mode="stage5",
        window_start=fmt_utc(window_start) or "",
        window_end=fmt_utc(window_end) or "",
        first_move_utc=fmt_utc(first_move),
        verdict=verdict,
        reasons=reasons,
        sensing_receipts=sensing,
        damage=DamageSummary(),
        mod_log=mod_log,
    )


def _evaluate_stage6_gates(mod_log: ModLogSummary) -> tuple[str, list[str]]:
    reasons = _collect_common_log_failures(mod_log)
    paired = set(mod_log.paired)
    for req in _STAGE6_REQUIRED:
        if req not in paired:
            reasons.append(f"missing_{req}")
    if not (paired & _STAGE6_BUILD_ANY):
        reasons.append("missing_strat_built")
    return ("PASS" if not reasons else "FAIL (stage6)"), reasons


def grade_stage6(
    ev_dir: Path,
    start_override: str | None = None,
    end_override: str | None = None,
) -> GradeReport:
    """Grade a Stage 6a+6b Strategic Campaign AI play-evidence folder objectively."""
    window_start, window_end, first_move = resolve_window(ev_dir, start_override, end_override, strategic=True)
    log_dir = ev_dir / "log"
    mod_log = parse_mod_log(log_dir, window_start, window_end, prefix="V2_TEST6")
    verdict, reasons = _evaluate_stage6_gates(mod_log)
    sensing = sorted(r for r in mod_log.paired if r.startswith("strat_"))
    return GradeReport(
        evidence_dir=str(ev_dir),
        mode="stage6",
        window_start=fmt_utc(window_start) or "",
        window_end=fmt_utc(window_end) or "",
        first_move_utc=fmt_utc(first_move),
        verdict=verdict,
        reasons=reasons,
        sensing_receipts=sensing,
        damage=DamageSummary(),
        mod_log=mod_log,
    )


def format_report(report: GradeReport) -> str:
    """Format a GradeReport as a concise plain-text evidence table."""
    top_types = ", ".join(f"{name}={cnt}" for name, cnt in list(report.damage.ai_unit_types.items())[:5]) or "none"
    first_receipt = min(report.mod_log.receipt_times.values(), default="none")
    human_targets = (
        ", ".join(f"{name}={cnt}" for name, cnt in list(report.damage.ai_infantry_human_targets.items())[:4]) or "none"
    )
    post_arr_str = (
        f", post_arrival_hits={report.damage.ai_infantry_hits_after_arrival} ({human_targets})"
        if report.mode == "stage2"
        else ""
    )
    lines = [
        f"VERDICT: {report.verdict} (mode={report.mode})",
        f"Window:  {report.window_start} .. {report.window_end}"
        + (f" (first_move={report.first_move_utc})" if report.first_move_utc else ""),
        f"Logs:    {', '.join(report.damage.files_read) or 'none'}",
        f"Owners:  {', '.join(report.damage.ai_owners) or 'none'}",
        f"AI unit damage:      hits={report.damage.ai_unit_hits}, kills={report.damage.ai_unit_kills}, "
        f"final_hp={report.damage.ai_unit_hp_final}, actual_hp={report.damage.ai_unit_hp_actual} ({top_types})",
        f"AI structure damage: hits={report.damage.ai_structure_hits}, final_hp={report.damage.ai_structure_hp_final}",
        f"Human unit damage:   hits={report.damage.human_unit_hits}, final_hp={report.damage.human_unit_hp_final} "
        f"(ai_infantry_hits={report.damage.ai_infantry_hits_on_human}, "
        f"ai_infantry_hp={report.damage.ai_infantry_hp_on_human}, "
        f"ai_rifle_hits={report.damage.ai_rifle_hits_on_human}, "
        f"ai_rifle_hp={report.damage.ai_rifle_hp_on_human}{post_arr_str})",
        f"Mod log: paired={len(report.mod_log.paired)}, unpaired={len(report.mod_log.unpaired)}, "
        f"faults={len(report.mod_log.faults)}, lua_errors={report.mod_log.lua_errors}, "
        f"known engine BAD DATA: {report.mod_log.known_engine_bad_data} (first={first_receipt})",
        f"Sensing receipts:    {', '.join(report.sensing_receipts) or 'none'}",
    ]
    coords = _decode_coord_receipts(report.mod_log)
    if "ax_x" in coords and "ax_y" in coords:
        vg_str = (
            f", Vanguard@arrival: (~{coords['vg_x']}, ~{coords['vg_y']})"
            if "vg_x" in coords and "vg_y" in coords
            else ""
        )
        lines.append(f"Axis coords:         (~{coords['ax_x']}, ~{coords['ax_y']}){vg_str}")
    if report.prep_to_arrival_s is not None:
        if report.post_calloff_arrival_s is not None:
            lines.append(
                f"Prep->arrival timing: {report.prep_to_arrival_s:.3f}s "
                f"(post-call-off arrival {report.post_calloff_arrival_s:.3f}s, "
                f"window 0..{int(STAGE2_MAX_REBUILD_TO_ARRIVAL_S)}s)"
            )
        else:
            lines.append(
                f"Prep->arrival timing: {report.prep_to_arrival_s:.3f}s "
                f"(window 0..{int(STAGE2_MAX_PREP_TO_ARRIVAL_S)}s)"
            )
    if report.reasons:
        lines.append(f"Reasons: {', '.join(report.reasons)}")
    return "\n".join(lines)


def _detect_stage(ev_dir: Path, start_override: str | None, end_override: str | None) -> str:
    try:
        s_start, s_end, _ = resolve_window(ev_dir, start_override, end_override, strategic=True)
        mod6 = parse_mod_log(ev_dir / "log", s_start, s_end, prefix="V2_TEST6")
        if mod6.paired or mod6.unpaired:
            return "6"
    except ValueError:
        pass
    window_start, window_end, _ = resolve_window(ev_dir, start_override, end_override)
    mod5 = parse_mod_log(ev_dir / "log", window_start, window_end, prefix="V2_TEST5")
    if mod5.paired or mod5.unpaired:
        return "5"
    mod2 = parse_mod_log(ev_dir / "log", window_start, window_end, prefix="V2_TEST2")
    return "2" if mod2.paired or mod2.unpaired else "1"


def main(argv: list[str] | None = None) -> int:
    """CLI entry point for grading an evidence folder."""
    parser = argparse.ArgumentParser(description="Grade a Stage 1, 2, 5, or 6 AI play-evidence folder objectively.")
    parser.add_argument("evidence_dir", type=Path, help="Path to evidence folder containing log/ and phase.log")
    parser.add_argument("--stage", choices=("auto", "1", "2", "5", "6"), default="auto")
    parser.add_argument("--mode", choices=("auto", "contact", "quiet"), default="auto")
    parser.add_argument("--start", default=None, help="Optional UTC start override (YYYY-MM-DD HH:MM:SSZ)")
    parser.add_argument("--end", default=None, help="Optional UTC end override (YYYY-MM-DD HH:MM:SSZ)")
    parser.add_argument("--json", action="store_true", dest="as_json", help="Emit JSON instead of text")
    args = parser.parse_args(argv)
    stage = _detect_stage(args.evidence_dir, args.start, args.end) if args.stage == "auto" else args.stage
    if stage == "6":
        report = grade_stage6(args.evidence_dir, start_override=args.start, end_override=args.end)
    elif stage == "5":
        report = grade_stage5(args.evidence_dir, start_override=args.start, end_override=args.end)
    elif stage == "2":
        report = grade_stage2(args.evidence_dir, start_override=args.start, end_override=args.end)
    else:
        report = grade_stage1(args.evidence_dir, mode=args.mode, start_override=args.start, end_override=args.end)
    if args.as_json:
        print(json.dumps(report, default=lambda obj: obj.__dict__, indent=2))
    else:
        print(format_report(report))
    return 0 if report.verdict == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
