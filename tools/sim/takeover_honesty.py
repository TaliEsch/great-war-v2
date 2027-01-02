"""Automated Takeover Honesty Gate for V2_BattleCmd_Takeover.lua (real Lua 5.1).

Executes the live `V2_BattleCmd_Entry.lua` and `V2_BattleCmd_Takeover.lua` modules
under `lua5.1` against stubbed stock-manager tables, diffs every actual runtime
function/AIData mutation and stopped stock timer against pre-load snapshots (never
trusting self-reported hook lists alone), and validates every step against
`takeover_manifest.json`.

Run `python3 -m tools.sim.takeover_honesty --strict` for the strict parity gate:
it stays RED (exit 1) until every switched-off step is either fully replaced
(zero open `partial_gaps`) or explicitly approved as `on_purpose` with an owner ruling.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
MOD_LUA_ROOT = REPO_ROOT / "mod" / "Data" / "luaversions" / "current" / "lua"
COMMANDER_DIR = MOD_LUA_ROOT / "AI" / "Commander"
MANIFEST_PATH = Path(__file__).with_name("takeover_manifest.json")
VALID_STATUSES = frozenset({"replaced", "on_purpose", "unreplaced_gap"})

_DISCOVERY_LUA = """
local lua_root = arg[1]
local extra_lua = arg[2] or ''
package.path = lua_root .. '/?.lua;' .. lua_root .. '/?/init.lua;' .. package.path

local stopped_timers = {}
local ai_player = { _player = true, valid = true, id = 2, team = 2, name = 'AI_PLAYER' }
local human_player = { _player = true, valid = true, id = 1, team = 1, name = 'HUMAN_PLAYER' }

PGGame = {
    Get_Game_Time = function() return 0.0 end,
    Get_Is_Campaign = function() return true end,
    Get_Is_Historical_Battle = function() return false end,
    Get_Player_Currency = function() return 1500 end,
    Get_Player_Team_ID = function(p) return (type(p) == 'table' and p.team) or 2 end,
    Get_Player_Faction = function(p) return p == ai_player and 'Faction2' or 'Faction1' end,
    Get_Players = function() return { human_player, ai_player } end,
    Is_Object_Valid = function(o) return type(o) == 'table' and o.valid == true end,
    Get_Object_ID = function(o) return type(o) == 'table' and o.id or nil end,
    Is_Object_In_State = function() return false end,
    Create_ObjectSet = function() return { items = {} } end,
    Collect_Player_Objects = function() end,
    ObjectSet_Values = function() return function() return nil end end,
    Register_Global_Signal = function() end,
    Create_Timer = function(cb, dur, rep)
        return { active = false, cb = cb, dur = dur, rep = rep, Stop = function(self) self.active = false end }
    end,
    Start_Timer = function(t)
        if type(t) == 'table' then t.active = true; return t end
        return { active = true, Stop = function(self) self.active = false end }
    end,
    Stop_Timer = function(t)
        if type(t) == 'table' then t.active = false end
        if type(t) == 'string' then
            stopped_timers[#stopped_timers + 1] = t
        elseif type(t) == 'table' and type(t.name) == 'string' then
            stopped_timers[#stopped_timers + 1] = t.name
        end
    end,
}

PGServer = {
    Set_Player_Currency = function() end,
    Queue_Pre_Battle_Artillery_Event = function() return true end,
    Can_See_Position = function() return true end,
}

PGAI = {
    Get_AI_Player = function() return ai_player end,
    Get_Local_Player = function() return ai_player end,
}

Misc = {
    IsObjectValid = function(o) return PGGame.Is_Object_Valid(o) end,
    StartTacticalStrategicGameEvent = function() return true end,
}

AIData = {
    AIPlayer = ai_player,
    HumanPlayer = human_player,
    OffensiveMode = false,
    IsNotHistorical = true,
    TutorialActive = false,
    PreBattleBombardmentOn = true,
    UnderminingOn = true,
    Currency_CampaignMinimumSupplement = 1000,
    Currency_TrenchPurchaseMinimumSupplement = 500,
    Currency_SpurPurchaseMinimumSupplement = 300,
    Currency_CommunicationsTrenchPurchaseMinimumSupplement = 200,
    Assets = { DefensiveTrenches = {}, ARTILLERY_LIGHT = {}, ARTILLERY_HEAVY = {}, BALLOON = {} },
    ObjectsToTrack = {},
    MyControlPoints = {},
    EnemyControlPoints = {},
}

local function noop() end
local function stub_table(keys)
    local t = {}
    for _, name in ipairs(keys) do
        t[name] = noop
    end
    return t
end

TGWAI = stub_table({ 'Initialize', 'CheckUnderminingAndPrebattleBombardment' })
TGWAI.GameplayData = AIData

PreBattleManager = stub_table({ 'Init', 'PurchaseTrenches', 'Supplement', 'SpawnAsset' })
PreBattleManager.GetBaseObjectType = function(_, asset) return asset end

DefenseManager = stub_table({ 'Init', 'AllocateDefenses', 'SendDefenders', 'AllocateTrenches', 'AdjustDefenses' })
DefenseManager.SpawnDefenders = function() return {} end
DefenseManager.UpdateTimer = {
    name = 'DefenseManager.UpdateTimer',
    Stop = function() stopped_timers[#stopped_timers + 1] = 'DefenseManager.UpdateTimer' end,
}
DefenseManager.Assets = { DefensiveCompanies = { Add = noop, GetList = function() return {} end } }

OffenseManager = stub_table({
    'Init', 'CoordinateAttackers', 'Director', 'Director_CheckCeaseFireOrSurrender',
    'ScoutCheck', 'Rally', 'IsRallyComplete', 'AttackWithRalliedForces', 'Attack',
    'SendAttackForce', 'ManualAttack', 'RallyUnits', 'ReturnToDefense',
    'ContinueAttacking', 'ConductUndermining', 'RedirectRally', 'ReturnAttackers',
})
OffenseManager.UpdateTimer = {
    name = 'OffenseManager.UpdateTimer',
    Stop = function() stopped_timers[#stopped_timers + 1] = 'OffenseManager.UpdateTimer' end,
}

AbilityManager = stub_table({ 'RequestArtillery', 'FireArtillery', 'LaunchAirMission', 'AdjustBalloons' })
EventManager = {
    EventFunctions = stub_table({
        'FireActions', 'FireAction', 'FireActionDelayed', 'FireActionRepeat', 'FireActionsWithDelay',
    }),
    Init = noop,
}
TrenchManager = { EnterTrench = noop }

local cb_capture = { STATE_IDLE = { ENTER = function() end } }
local cb_combat = { STATE_IDLE = { ENTER = function() end }, STATE_COMBAT = { ENTER = function() end } }
local cb_control = { STATE_IDLE = { ENTER = function() end } }
local cb_arty = { STATE_IDLE = { ENTER = function() end } }
local cb_help = { HelpTimer = function() end }

CompanyBehaviors = {
    GetCaptureControlPoint = function() return cb_capture end,
    GetEngageCombat = function() return cb_combat end,
    GetControlArea = function() return cb_control end,
    GetArtilleryTargeting = function() return cb_arty end,
    GetCallForHelpListen = function() return cb_help end,
    SetBehaviors = function() return {} end,
}

local rpc_names = {
    'AIReturnToDefense', 'AIContinueAttacking', 'AIRallyUnits', 'AISendAttack',
    'AISetEventEnabled', 'AISetTargetingPriorities', 'AIDisableSurrender',
}
for _, rname in ipairs(rpc_names) do
    _G[rname] = function() end
end
InitializeAI = function() end
package.loaded['AI.TGWAI'] = true

local function copy_table_refs(tbl)
    local snap = {}
    for k, v in pairs(tbl) do
        snap[k] = v
    end
    return snap
end

local watched_tables = {
    { prefix = 'pbm', tbl = PreBattleManager },
    { prefix = 'dm', tbl = DefenseManager },
    { prefix = 'om', tbl = OffenseManager },
    { prefix = 'am', tbl = AbilityManager },
    { prefix = 'em', tbl = EventManager },
    { prefix = 'em_fn', tbl = EventManager.EventFunctions },
    { prefix = 'tm', tbl = TrenchManager },
    { prefix = 'tgwai', tbl = TGWAI },
    { prefix = 'pgs', tbl = PGServer },
}
local pre_tables = {}
for i, w in ipairs(watched_tables) do
    pre_tables[i] = copy_table_refs(w.tbl)
end

local pre_cb = {
    cb_capture = cb_capture.STATE_IDLE.ENTER,
    cb_combat = cb_combat.STATE_IDLE.ENTER,
    cb_combat_state = cb_combat.STATE_COMBAT.ENTER,
    cb_control = cb_control.STATE_IDLE.ENTER,
    cb_arty = cb_arty.STATE_IDLE.ENTER,
    cb_help = cb_help.HelpTimer,
}
local pre_rpcs = {}
for _, rname in ipairs(rpc_names) do
    pre_rpcs[rname] = _G[rname]
end
local pre_init_ai = InitializeAI
local pre_aidata = copy_table_refs(AIData)

require('AI.Commander.V2_BattleCmd_Entry')
local takeover = require('AI.Commander.V2_BattleCmd_Takeover')

for _, entry in ipairs(takeover.hook_keys()) do
    print('DECLARED:' .. tostring(entry.name))
end

InitializeAI(2)
TGWAI:Initialize()
PreBattleManager:Init(AIData)
DefenseManager:Init(nil, AIData)
OffenseManager:Init(nil, AIData)
EventManager:Init(AIData)

if extra_lua ~= '' then
    assert(loadstring(extra_lua))()
end

if InitializeAI ~= pre_init_ai then
    print('ENTRY_HOOK:entry_InitializeAI')
end

for i, w in ipairs(watched_tables) do
    local before = pre_tables[i]
    local emitted = {}
    for k, v in pairs(w.tbl) do
        if type(v) == 'function' and v ~= before[k] then
            print('MUTATED_HOOK:' .. w.prefix .. '_' .. tostring(k))
            emitted[k] = true
        end
    end
    for k, old_v in pairs(before) do
        if type(old_v) == 'function' and not emitted[k] and w.tbl[k] ~= old_v then
            print('MUTATED_HOOK:' .. w.prefix .. '_' .. tostring(k))
        end
    end
end

local post_cb = {
    cb_capture = cb_capture.STATE_IDLE.ENTER,
    cb_combat = cb_combat.STATE_IDLE.ENTER,
    cb_combat_state = cb_combat.STATE_COMBAT.ENTER,
    cb_control = cb_control.STATE_IDLE.ENTER,
    cb_arty = cb_arty.STATE_IDLE.ENTER,
    cb_help = cb_help.HelpTimer,
}
for k, old_fn in pairs(pre_cb) do
    if post_cb[k] ~= old_fn then
        print('MUTATED_HOOK:' .. k)
    end
end

for _, rname in ipairs(rpc_names) do
    if _G[rname] ~= pre_rpcs[rname] then
        print('MUTATED_HOOK:rpc_' .. rname)
    end
end

local aidata_emitted = {}
for k, new_v in pairs(AIData) do
    local old_v = pre_aidata[k]
    if new_v ~= old_v then
        if type(old_v) == 'number' and new_v == 0 then
            print('MUTATED_AIDATA:supplement_' .. tostring(k))
            aidata_emitted[k] = true
        elseif type(old_v) == 'boolean' and new_v == false then
            print('MUTATED_AIDATA:flag_' .. tostring(k))
            aidata_emitted[k] = true
        elseif old_v == nil and (type(new_v) == 'boolean' or type(new_v) == 'number' or type(new_v) == 'function') then
            print('MUTATED_AIDATA:aidata_' .. tostring(k))
            aidata_emitted[k] = true
        elseif type(old_v) == 'number' or type(old_v) == 'boolean' or type(old_v) == 'function' then
            print('MUTATED_AIDATA:aidata_' .. tostring(k))
            aidata_emitted[k] = true
        end
    end
end
for k, old_v in pairs(pre_aidata) do
    if not aidata_emitted[k] and AIData[k] == nil then
        if type(old_v) == 'boolean' or type(old_v) == 'number' or type(old_v) == 'function' then
            print('MUTATED_AIDATA:aidata_' .. tostring(k))
        end
    end
end

for _, tname in ipairs(stopped_timers) do
    print('STOPPED_TIMER:timer_' .. tname)
end
"""


@dataclass(frozen=True)
class DiscoveryResult:
    """Runtime discovery output from executing real `V2_BattleCmd_Takeover.lua` in Lua 5.1."""

    switches: frozenset[str]
    declared_hooks: frozenset[str]
    mutated_hooks: frozenset[str]


def find_lua51() -> Path:
    """Locate the repo's pinned Lua 5.1 binary (supports main checkout, worktrees, and CI)."""
    env = os.environ.get("TWWF_CHECK_ENV")
    if env:
        cand = Path(env) / "usr/bin/lua5.1"
        if cand.is_file():
            return cand
    direct = REPO_ROOT / "work/checks/usr/bin/lua5.1"
    if direct.is_file():
        return direct
    res = subprocess.run(
        ["git", "-C", str(REPO_ROOT), "rev-parse", "--path-format=absolute", "--git-common-dir"],
        capture_output=True,
        text=True,
        check=False,
    )
    if res.returncode == 0 and res.stdout.strip():
        cand = Path(res.stdout.strip()).parent / "work/checks/usr/bin/lua5.1"
        if cand.is_file():
            return cand
    which = shutil.which("lua5.1")
    if which:
        return Path(which)
    msg = "Unable to locate lua5.1 binary (checked TWWF_CHECK_ENV, work/checks, and PATH)"
    raise FileNotFoundError(msg)


def discover_takeover_state(lua_root: Path = MOD_LUA_ROOT, extra_lua: str = "") -> DiscoveryResult:
    """Run real V2_BattleCmd_Takeover.lua in Lua 5.1 and diff every actual runtime mutation."""
    lua_bin = find_lua51()
    proc = subprocess.run(
        [str(lua_bin), "-", str(lua_root), extra_lua],
        input=_DISCOVERY_LUA,
        text=True,
        capture_output=True,
        check=True,
    )
    switches: set[str] = set()
    declared_hooks: set[str] = set()
    mutated_hooks: set[str] = set()
    for line in proc.stdout.splitlines():
        if line.startswith("DECLARED:"):
            declared_hooks.add(line.split(":", 1)[1].strip())
        elif line.startswith("MUTATED_HOOK:"):
            key = line.split(":", 1)[1].strip()
            mutated_hooks.add(key)
            switches.add(key)
        elif line.startswith(("ENTRY_HOOK:", "MUTATED_AIDATA:", "STOPPED_TIMER:")):
            switches.add(line.split(":", 1)[1].strip())
    return DiscoveryResult(
        switches=frozenset(switches),
        declared_hooks=frozenset(declared_hooks),
        mutated_hooks=frozenset(mutated_hooks),
    )


def discover_takeover_switches(lua_root: Path = MOD_LUA_ROOT) -> set[str]:
    """Return every runtime-discovered switched-off step."""
    return set(discover_takeover_state(lua_root).switches)


def load_manifest(path: Path = MANIFEST_PATH) -> dict[str, dict[str, Any]]:
    """Load the takeover manifest entries mapping switch key -> metadata."""
    data = json.loads(path.read_text(encoding="utf-8"))
    return dict(data["entries"])


def find_invalid_statuses(manifest: dict[str, dict[str, Any]]) -> list[str]:
    """Return entries whose `status` is not in `VALID_STATUSES`."""
    return sorted(
        f"{k}={entry.get('status')!r}" for k, entry in manifest.items() if entry.get("status") not in VALID_STATUSES
    )


def evaluate_honesty(
    discovered_switches: set[str] | frozenset[str],
    manifest: dict[str, dict[str, Any]],
) -> tuple[list[str], list[str], list[str]]:
    """Return `(unclassified, unreplaced_gaps, stale_manifest_entries)`."""
    disc = set(discovered_switches)
    manifest_keys = set(manifest.keys())
    unclassified = sorted(disc - manifest_keys)
    stale = sorted(manifest_keys - disc)
    unreplaced = sorted(k for k in disc if k in manifest and manifest[k].get("status") == "unreplaced_gap")
    return unclassified, unreplaced, stale


def find_open_partial_gaps(
    discovered_switches: set[str] | frozenset[str],
    manifest: dict[str, dict[str, Any]],
) -> list[tuple[str, list[str]]]:
    """Return `(switch_key, partial_gaps)` for every `replaced` entry that still lists open gaps."""
    open_gaps: list[tuple[str, list[str]]] = []
    for k in sorted(discovered_switches):
        entry = manifest.get(k)
        if not entry or entry.get("status") != "replaced":
            continue
        raw = entry.get("partial_gaps")
        if isinstance(raw, list) and raw:
            open_gaps.append((k, [str(g) for g in raw]))
    return open_gaps


def _strip_lua_comments(src: str) -> str:
    """Remove Lua block comments (`--[[...]]`) and line comments (`--...`) for symbol verification."""
    no_block = re.sub(r"--\[\[.*?\]\]", "", src, flags=re.DOTALL)
    return re.sub(r"--[^\n]*", "", no_block)


def _defines_lua_symbol(code: str, symbol: str) -> bool:
    """Return True iff `symbol` is defined as a Lua function, local, table field, or global in `code`."""
    esc = re.escape(symbol)
    patterns = (
        rf"\bfunction\s+(?:[A-Za-z_][A-Za-z0-9_]*[.:])*{esc}\s*\(",
        rf"\blocal\s+{esc}\b",
        rf"(?:^|[^A-Za-z0-9_]){esc}\s*=(?!=)",
    )
    return any(re.search(pat, code, flags=re.MULTILINE) for pat in patterns)


def find_missing_replaced_symbols(
    manifest: dict[str, dict[str, Any]],
    commander_dir: Path = COMMANDER_DIR,
) -> list[str]:
    """Verify every `replaced` entry points to a defined `File.lua:symbol` outside comments."""
    missing: list[str] = []
    cache: dict[Path, str] = {}
    for key, entry in sorted(manifest.items()):
        if entry.get("status") != "replaced":
            continue
        loc = str(entry.get("our_location") or "").strip()
        if ":" not in loc:
            missing.append(f"{key} -> missing 'File.lua:symbol'")
            continue
        filename, symbol = (part.strip() for part in loc.split(":", 1))
        if not filename or not symbol:
            missing.append(f"{key} -> empty filename or symbol in {loc!r}")
            continue
        path = commander_dir / filename
        if not path.is_file():
            missing.append(f"{key} -> missing file {filename}")
            continue
        code = cache.get(path)
        if code is None:
            code = _strip_lua_comments(path.read_text(encoding="utf-8"))
            cache[path] = code
        if not _defines_lua_symbol(code, symbol):
            missing.append(f"{key} -> {loc}")
    return missing


def find_undocumented_on_purpose(manifest: dict[str, dict[str, Any]]) -> list[str]:
    """Verify every `on_purpose` entry cites a concrete owner/Claude decision."""
    return sorted(
        k
        for k, entry in manifest.items()
        if entry.get("status") == "on_purpose" and not str(entry.get("documented_source") or "").strip()
    )


def _format_hook_drift_errors(discovery: DiscoveryResult) -> list[str]:
    errors: list[str] = []
    undeclared = sorted(discovery.mutated_hooks - discovery.declared_hooks)
    unapplied = sorted(discovery.declared_hooks - discovery.mutated_hooks)
    if undeclared:
        errors.append(
            f"Runtime hooks mutated outside Takeover.hook_keys() ({len(undeclared)}): {', '.join(undeclared)}"
        )
    if unapplied:
        errors.append(
            f"Takeover.hook_keys() entries never mutated at runtime ({len(unapplied)}): {', '.join(unapplied)}"
        )
    return errors


def _format_strict_errors(
    unreplaced: list[str],
    open_partials: list[tuple[str, list[str]]],
    man: dict[str, dict[str, Any]],
) -> list[str]:
    errors: list[str] = []
    if unreplaced:
        lines = [f"  - {k}: {man[k].get('reason', 'unreplaced')}" for k in unreplaced]
        errors.append(f"STRICT GATE FAILED — {len(unreplaced)} unreplaced switched-off step(s):\n" + "\n".join(lines))
    if open_partials:
        plines = [f"  - {k}: {', '.join(gaps)}" for k, gaps in open_partials]
        errors.append(
            f"STRICT GATE FAILED — {len(open_partials)} replaced step(s) still have open partial_gaps:\n"
            + "\n".join(plines)
        )
    return errors


def run_gate(
    strict: bool = False,
    manifest: dict[str, dict[str, Any]] | None = None,
    discovered: set[str] | frozenset[str] | None = None,
    commander_dir: Path = COMMANDER_DIR,
    discovery: DiscoveryResult | None = None,
) -> tuple[int, list[str]]:
    """Run the takeover honesty gate; returns `(exit_code, report_lines)`."""
    disc_res = discovery
    if discovered is None:
        if disc_res is None:
            disc_res = discover_takeover_state()
        disc: set[str] | frozenset[str] = disc_res.switches
    else:
        disc = discovered
    man = manifest if manifest is not None else load_manifest()

    errors: list[str] = []
    if disc_res is not None:
        errors.extend(_format_hook_drift_errors(disc_res))
    invalid = find_invalid_statuses(man)
    if invalid:
        errors.append(f"Invalid manifest statuses ({len(invalid)}): {', '.join(invalid)}")
    unclassified, unreplaced, stale = evaluate_honesty(disc, man)
    if unclassified:
        errors.append(f"Unclassified Takeover switches ({len(unclassified)}): {', '.join(unclassified)}")
    if stale:
        errors.append(f"Stale manifest entries ({len(stale)}): {', '.join(stale)}")
    missing_syms = find_missing_replaced_symbols(man, commander_dir)
    if missing_syms:
        errors.append(f"Missing replaced symbols ({len(missing_syms)}): {', '.join(missing_syms)}")
    undoc = find_undocumented_on_purpose(man)
    if undoc:
        errors.append(f"Undocumented on_purpose entries ({len(undoc)}): {', '.join(undoc)}")
    open_partials = find_open_partial_gaps(disc, man)
    if strict:
        errors.extend(_format_strict_errors(unreplaced, open_partials, man))

    if errors:
        return 1, errors
    summary = (
        f"OK: {len(disc)} runtime switches verified "
        f"({len(unreplaced)} unreplaced_gap, {len(open_partials)} partial_gaps remaining; "
        f"strict={'ON' if strict else 'OFF'})"
    )
    return 0, [summary]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Verify V2_BattleCmd_Takeover.lua honesty manifest.")
    parser.add_argument(
        "--strict",
        action="store_true",
        help="Fail (exit 1) while any switched-off original AI step remains unreplaced or has open partial_gaps.",
    )
    args = parser.parse_args(argv)
    code, lines = run_gate(strict=args.strict)
    stream = sys.stderr if code != 0 else sys.stdout
    for line in lines:
        print(line, file=stream)
    return code


if __name__ == "__main__":
    raise SystemExit(main())
