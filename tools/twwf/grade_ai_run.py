"""Objective Stage 1 AI run grader across all rotated damage and mod logs.

Parses every ``InstanceLog_Damage_16000.txt*`` file in an evidence folder,
filters strictly to the run's UTC window and AI owner avatar (``TEXT_AI_NAME_*``
— never by faction name string), pairs ``V2_TEST_*.lua`` / ``*_ack.lua`` receipts
from ``Mod_Log_16000.txt``, checks engine Lua errors, and produces a repeatable
PASS/FAIL verdict with evidence counts.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter
from dataclasses import dataclass, field
from datetime import UTC, datetime
from pathlib import Path

AI_OWNER_PREFIX = "TEXT_AI_NAME_"
CLEANUP_DAMAGE_THRESHOLD = 1_000_000.0
MIN_CONTACT_HITS = 10
MIN_CONTACT_HP = 50.0

_LOG_TS_RE = re.compile(r"(\d{2})-(\d{2})-(\d{4}) (\d{2}):(\d{2}):(\d{2}),(\d{3})\|")
_PHASE_TS_RE = re.compile(r"^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2}):(\d{2})Z\b")
_DAMAGE_RE = re.compile(
    r"(\d{2}-\d{2}-\d{4} \d{2}:\d{2}:\d{2},\d{3})\|\s+"
    r"\[(\d+) \(([^)]+)\) -> (\d+) \(([^)]+)\)\]\s+"
    r"Process_Take_Damage_As_Damage:\s+(.*)"
)
_RECEIPT_RE = re.compile(r"V2_TEST_([A-Za-z0-9_]+)\.lua\b", re.IGNORECASE)
_TACTICAL_BOOT_RE = re.compile(r"V2_BESTAI_TACTICAL\.LUA|V2_TEST_delegate_ok\.lua", re.IGNORECASE)
_LUA_ERROR_RE = re.compile(
    r"(?:Lua error|LUA_ERROR|Script error|attempt to (?:index|call|perform))",
    re.IGNORECASE,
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
_SENSING_EXACT = frozenset({"read_l1", "trigger_losses", "trigger_tank", "trigger_contest", "in_bleed_far"})
_SENSING_SUFFIXES = ("_l1", "_tank", "_bf1", "_p20", "_p40", "_p60", "_p80", "_e1", "_e4")
_FAULT_TOKENS = ("fallback", "fault", "error")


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
    first_ai_hit_utc: str | None = None
    last_ai_hit_utc: str | None = None


@dataclass
class ModLogSummary:
    """Paired receipts and engine Lua error counts in the run window."""

    paired: list[str] = field(default_factory=list)
    unpaired: list[str] = field(default_factory=list)
    faults: list[str] = field(default_factory=list)
    receipt_times: dict[str, str] = field(default_factory=dict)
    lua_errors: int = 0
    lua_error_lines: list[str] = field(default_factory=list)


@dataclass
class GradeReport:
    """Structured Stage 1 grading verdict and raw evidence counts."""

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


def resolve_window(
    ev_dir: Path,
    start_override: str | None = None,
    end_override: str | None = None,
) -> tuple[datetime, datetime, datetime | None]:
    """Infer the run UTC window from Mod_Log_16000.txt and phase.log."""
    p_start, p_end, first_move = _parse_phase_log(ev_dir / "phase.log")
    m_start: datetime | None = None
    m_end: datetime | None = None
    mod_log = ev_dir / "log" / "Mod_Log_16000.txt"
    if mod_log.is_file():
        with mod_log.open("r", encoding="utf-8", errors="replace") as handle:
            for line in handle:
                ts = parse_log_ts(line)
                if ts is None:
                    continue
                if m_start is None and _TACTICAL_BOOT_RE.search(line):
                    m_start = ts
                if m_start is not None:
                    m_end = ts if m_end is None else max(m_end, ts)
    start = parse_iso_utc(start_override) if start_override else (m_start or p_start)
    end = (
        parse_iso_utc(end_override)
        if end_override
        else (max(t for t in (m_end, p_end) if t is not None) if (m_end or p_end) else None)
    )
    if start is None or end is None:
        raise ValueError(f"Could not determine run UTC window in {ev_dir}")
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


@dataclass
class _DamageCollector:
    window_start: datetime
    window_end: datetime
    ai_prefix: str
    summary: DamageSummary = field(default_factory=DamageSummary)
    unit_counts: Counter[str] = field(default_factory=Counter)
    ai_owners: set[str] = field(default_factory=set)

    def record(self, block: dict[str, float | None], ts: datetime, target_type: str, owner: str) -> None:
        final_dmg = float(block.get("final") or 0.0)
        if final_dmg <= 0.0 or final_dmg >= CLEANUP_DAMAGE_THRESHOLD:
            return
        kind = _classify_target(target_type)
        if kind is None:
            return
        is_ai = owner.startswith(self.ai_prefix)
        if is_ai:
            self.ai_owners.add(owner)
        if kind == "structure":
            if is_ai:
                self.summary.ai_structure_hits += 1
                self.summary.ai_structure_hp_final += final_dmg
            return
        if not is_ai:
            self.summary.human_unit_hits += 1
            self.summary.human_unit_hp_final += final_dmg
            return
        before_hp = block.get("before")
        after_hp = block.get("after")
        actual = max(0.0, before_hp - after_hp) if before_hp is not None and after_hp is not None else final_dmg
        self.summary.ai_unit_hits += 1
        self.summary.ai_unit_hp_final += final_dmg
        self.summary.ai_unit_hp_actual += actual
        if after_hp is not None and after_hp <= 0.0:
            self.summary.ai_unit_kills += 1
        self.unit_counts[target_type] += 1
        ts_str = fmt_utc(ts)
        if self.summary.first_ai_hit_utc is None or (ts_str and ts_str < self.summary.first_ai_hit_utc):
            self.summary.first_ai_hit_utc = ts_str
        if self.summary.last_ai_hit_utc is None or (ts_str and ts_str > self.summary.last_ai_hit_utc):
            self.summary.last_ai_hit_utc = ts_str

    def scan_file(self, path: Path) -> None:
        pending: dict[tuple[str, str, str], dict[str, float | None]] = {}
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
                key = (match.group(1), match.group(2), match.group(4))
                target_type = match.group(5)
                body = match.group(6)
                block = pending.setdefault(key, {"before": None, "final": None, "after": None})
                if body.startswith("target health before damage calculations:"):
                    block["before"] = float(body.rsplit(":", 1)[1].strip())
                elif body.startswith("Final damage amount:"):
                    block["final"] = float(body.rsplit(":", 1)[1].strip())
                elif body.startswith("target health after damage calculations:"):
                    block["after"] = float(body.rsplit(":", 1)[1].strip())
                else:
                    av = _AVATAR_RE.search(body)
                    if av:
                        self.record(block, ts, target_type, av.group(1))
                        pending.pop(key, None)


def parse_damage_logs(
    log_dir: Path,
    window_start: datetime,
    window_end: datetime,
    ai_owner_prefix: str = AI_OWNER_PREFIX,
) -> DamageSummary:
    """Scan all ``InstanceLog_Damage_16000.txt*`` files inside ``[window_start, window_end]``."""
    collector = _DamageCollector(window_start=window_start, window_end=window_end, ai_prefix=ai_owner_prefix)
    for path in sorted(log_dir.glob("InstanceLog_Damage_16000.txt*")):
        if not path.is_file():
            continue
        collector.summary.files_read.append(path.name)
        collector.scan_file(path)
    summary = collector.summary
    summary.ai_owners = sorted(collector.ai_owners)
    summary.ai_unit_types = dict(collector.unit_counts.most_common())
    summary.ai_unit_hp_final = round(summary.ai_unit_hp_final, 2)
    summary.ai_unit_hp_actual = round(summary.ai_unit_hp_actual, 2)
    summary.ai_structure_hp_final = round(summary.ai_structure_hp_final, 2)
    summary.human_unit_hp_final = round(summary.human_unit_hp_final, 2)
    return summary


def _scan_lua_errors(path: Path, window_start: datetime, window_end: datetime, out: list[str]) -> None:
    if not path.is_file():
        return
    with path.open("r", encoding="utf-8", errors="replace") as handle:
        for line in handle:
            if not _LUA_ERROR_RE.search(line):
                continue
            ts = parse_log_ts(line)
            if ts is None or window_start <= ts <= window_end:
                out.append(line.strip())


def parse_mod_log(log_dir: Path, window_start: datetime, window_end: datetime) -> ModLogSummary:
    """Extract paired ``V2_TEST_*`` receipts and Lua error lines in the run window."""
    summary = ModLogSummary()
    base_seen: dict[str, str] = {}
    acks: set[str] = set()
    mod_log = log_dir / "Mod_Log_16000.txt"
    if mod_log.is_file():
        with mod_log.open("r", encoding="utf-8", errors="replace") as handle:
            for line in handle:
                ts = parse_log_ts(line)
                if ts is not None and (ts < window_start or ts > window_end):
                    continue
                if _LUA_ERROR_RE.search(line):
                    summary.lua_error_lines.append(line.strip())
                m = _RECEIPT_RE.search(line)
                if not m:
                    continue
                tag = m.group(1).lower()
                if tag.endswith("_ack"):
                    acks.add(tag[:-4])
                elif tag not in base_seen:
                    base_seen[tag] = fmt_utc(ts) or ""
    _scan_lua_errors(log_dir / "InstanceLog_16000.txt", window_start, window_end, summary.lua_error_lines)
    summary.paired = sorted(name for name in base_seen if name in acks)
    summary.unpaired = sorted(name for name in base_seen if name not in acks)
    summary.faults = sorted(name for name in base_seen if any(tok in name for tok in _FAULT_TOKENS))
    summary.receipt_times = {name: base_seen[name] for name in summary.paired}
    summary.lua_errors = len(summary.lua_error_lines)
    return summary


def _is_sensing_receipt(name: str) -> bool:
    return name in _SENSING_EXACT or (name.startswith("t") and any(name.endswith(sfx) for sfx in _SENSING_SUFFIXES))


def _collect_base_failures(mod_log: ModLogSummary) -> list[str]:
    reasons: list[str] = []
    paired = set(mod_log.paired)
    if mod_log.lua_errors > 0:
        reasons.append(f"lua_errors={mod_log.lua_errors}")
    if mod_log.unpaired:
        reasons.append(f"unpaired_receipts={','.join(mod_log.unpaired)}")
    if mod_log.faults:
        reasons.append(f"fault_receipts={','.join(mod_log.faults)}")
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
        false_triggers = sorted(r for r in mod_log.paired if r == "read_l1" or r.startswith("trigger_"))
        if false_triggers:
            reasons.append(f"quiet_false_triggers={','.join(false_triggers)}")
        return ("PASS" if not reasons else "FAIL (quiet)"), reasons
    if not damage.files_read:
        reasons.append("missing_damage_logs")
    real_ai_damage = damage.ai_unit_hits >= MIN_CONTACT_HITS or damage.ai_unit_hp_actual >= MIN_CONTACT_HP
    if real_ai_damage and not sensing:
        reasons.append(f"unnoticed_ai_combat_losses(hits={damage.ai_unit_hits},actual_hp={damage.ai_unit_hp_actual})")
        return "FAIL (sensing)", reasons
    if not reasons:
        return ("PASS" if sensing else "PASS (no_ai_unit_damage)"), reasons
    return "FAIL", reasons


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


def format_report(report: GradeReport) -> str:
    """Format a GradeReport as a concise plain-text evidence table."""
    top_types = ", ".join(f"{name}={cnt}" for name, cnt in list(report.damage.ai_unit_types.items())[:5]) or "none"
    first_receipt = min(report.mod_log.receipt_times.values(), default="none")
    lines = [
        f"VERDICT: {report.verdict} (mode={report.mode})",
        f"Window:  {report.window_start} .. {report.window_end}"
        + (f" (first_move={report.first_move_utc})" if report.first_move_utc else ""),
        f"Logs:    {', '.join(report.damage.files_read) or 'none'}",
        f"Owners:  {', '.join(report.damage.ai_owners) or 'none'}",
        f"AI unit damage:      hits={report.damage.ai_unit_hits}, kills={report.damage.ai_unit_kills}, "
        f"final_hp={report.damage.ai_unit_hp_final}, actual_hp={report.damage.ai_unit_hp_actual} ({top_types})",
        f"AI structure damage: hits={report.damage.ai_structure_hits}, final_hp={report.damage.ai_structure_hp_final}",
        f"Human unit damage:   hits={report.damage.human_unit_hits}, final_hp={report.damage.human_unit_hp_final}",
        f"Mod log: paired={len(report.mod_log.paired)}, unpaired={len(report.mod_log.unpaired)}, "
        f"faults={len(report.mod_log.faults)}, lua_errors={report.mod_log.lua_errors} (first={first_receipt})",
        f"Sensing receipts:    {', '.join(report.sensing_receipts) or 'none'}",
    ]
    if report.reasons:
        lines.append(f"Reasons: {', '.join(report.reasons)}")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    """CLI entry point for grading an evidence folder."""
    parser = argparse.ArgumentParser(description="Grade a Stage 1 AI play-evidence folder objectively.")
    parser.add_argument("evidence_dir", type=Path, help="Path to evidence folder containing log/ and phase.log")
    parser.add_argument("--mode", choices=("auto", "contact", "quiet"), default="auto")
    parser.add_argument("--start", default=None, help="Optional UTC start override (YYYY-MM-DD HH:MM:SSZ)")
    parser.add_argument("--end", default=None, help="Optional UTC end override (YYYY-MM-DD HH:MM:SSZ)")
    parser.add_argument("--json", action="store_true", dest="as_json", help="Emit JSON instead of text")
    args = parser.parse_args(argv)
    report = grade_stage1(args.evidence_dir, mode=args.mode, start_override=args.start, end_override=args.end)
    if args.as_json:
        print(json.dumps(report, default=lambda obj: obj.__dict__, indent=2))
    else:
        print(format_report(report))
    return 0 if report.verdict.startswith("PASS") else 1


if __name__ == "__main__":
    sys.exit(main())
