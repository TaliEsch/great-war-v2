"""Automated Takeover Honesty Gate for V2_BattleCmd_Takeover.lua (real Lua 5.1).

Executes the live `V2_BattleCmd_Entry.lua` and `V2_BattleCmd_Takeover.lua` modules
under `lua5.1` against minimal stock-manager stubs, discovers every switched-off
original battle AI step (hook keys, zeroed/disabled AIData keys, stopped stock
timers), and validates every step against `takeover_manifest.json`.

Run `python3 -m tools.sim.takeover_honesty --strict` for the strict parity gate:
it stays RED (exit 1) until every switched-off step is either replaced by verified
live commander code or explicitly approved as `on_purpose` with an owner ruling.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
MOD_LUA_ROOT = REPO_ROOT / "mod" / "Data" / "luaversions" / "current" / "lua"
COMMANDER_DIR = MOD_LUA_ROOT / "AI" / "Commander"
MANIFEST_PATH = Path(__file__).with_name("takeover_manifest.json")

_DISCOVERY_LUA = """
local lua_root = arg[1]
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

AIReturnToDefense = function() end
AIContinueAttacking = function() end
AIRallyUnits = function() end
AISendAttack = function() end
AISetEventEnabled = function() end
AISetTargetingPriorities = function() end
AIDisableSurrender = function() end
InitializeAI = function() end
package.loaded['AI.TGWAI'] = true

local pre_aidata = {}
for k, v in pairs(AIData) do
    if type(v) == 'number' or type(v) == 'boolean' then
        pre_aidata[k] = v
    end
end

require('AI.Commander.V2_BattleCmd_Entry')
local takeover = require('AI.Commander.V2_BattleCmd_Takeover')

for _, entry in ipairs(takeover.hook_keys()) do
    print('SWITCH:' .. tostring(entry.name))
end

InitializeAI(2)
TGWAI:Initialize()
PreBattleManager:Init(AIData)
DefenseManager:Init(nil, AIData)
OffenseManager:Init(nil, AIData)
EventManager:Init(AIData)

for k, old_v in pairs(pre_aidata) do
    local new_v = AIData[k]
    if new_v ~= old_v then
        if type(old_v) == 'number' and new_v == 0 then
            print('SWITCH:supplement_' .. k)
        elseif type(old_v) == 'boolean' and new_v == false then
            print('SWITCH:flag_' .. k)
        else
            print('SWITCH:aidata_' .. k)
        end
    end
end

for _, tname in ipairs(stopped_timers) do
    print('SWITCH:timer_' .. tname)
end
"""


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


def discover_takeover_switches(lua_root: Path = MOD_LUA_ROOT) -> set[str]:
    """Run real V2_BattleCmd_Takeover.lua in Lua 5.1 and return every switched-off step."""
    lua_bin = find_lua51()
    proc = subprocess.run(
        [str(lua_bin), "-", str(lua_root)],
        input=_DISCOVERY_LUA,
        text=True,
        capture_output=True,
        check=True,
    )
    switches: set[str] = set()
    for line in proc.stdout.splitlines():
        if line.startswith("SWITCH:"):
            switches.add(line.split(":", 1)[1].strip())
    return switches


def load_manifest(path: Path = MANIFEST_PATH) -> dict[str, dict[str, Any]]:
    """Load the takeover manifest entries mapping switch key -> metadata."""
    data = json.loads(path.read_text(encoding="utf-8"))
    return dict(data["entries"])


def evaluate_honesty(
    discovered_switches: set[str],
    manifest: dict[str, dict[str, Any]],
) -> tuple[list[str], list[str], list[str]]:
    """Return `(unclassified, unreplaced_gaps, stale_manifest_entries)`."""
    manifest_keys = set(manifest.keys())
    unclassified = sorted(discovered_switches - manifest_keys)
    stale = sorted(manifest_keys - discovered_switches)
    unreplaced = sorted(
        k for k in discovered_switches if k in manifest and manifest[k].get("status") not in ("replaced", "on_purpose")
    )
    return unclassified, unreplaced, stale


def find_missing_replaced_symbols(
    manifest: dict[str, dict[str, Any]],
    commander_dir: Path = COMMANDER_DIR,
) -> list[str]:
    """Verify every `replaced` entry points to an existing `File.lua:symbol` in commander source."""
    missing: list[str] = []
    cache: dict[Path, str] = {}
    for key, entry in sorted(manifest.items()):
        if entry.get("status") != "replaced":
            continue
        loc = str(entry.get("our_location") or "")
        if ":" not in loc:
            missing.append(f"{key} -> missing 'File.lua:symbol'")
            continue
        filename, symbol = loc.split(":", 1)
        path = commander_dir / filename
        if not path.is_file():
            missing.append(f"{key} -> missing file {filename}")
            continue
        src = cache.get(path)
        if src is None:
            src = path.read_text(encoding="utf-8")
            cache[path] = src
        if not re.search(rf"\b{re.escape(symbol)}\b", src):
            missing.append(f"{key} -> {loc}")
    return missing


def find_undocumented_on_purpose(manifest: dict[str, dict[str, Any]]) -> list[str]:
    """Verify every `on_purpose` entry cites a concrete owner/Claude decision."""
    return sorted(
        k
        for k, entry in manifest.items()
        if entry.get("status") == "on_purpose" and not str(entry.get("documented_source") or "").strip()
    )


def run_gate(
    strict: bool = False,
    manifest: dict[str, dict[str, Any]] | None = None,
    discovered: set[str] | None = None,
    commander_dir: Path = COMMANDER_DIR,
) -> tuple[int, list[str]]:
    """Run the takeover honesty gate; returns `(exit_code, report_lines)`."""
    disc = discovered if discovered is not None else discover_takeover_switches()
    man = manifest if manifest is not None else load_manifest()
    unclassified, unreplaced, stale = evaluate_honesty(disc, man)
    missing_syms = find_missing_replaced_symbols(man, commander_dir)
    undoc = find_undocumented_on_purpose(man)

    errors: list[str] = []
    if unclassified:
        errors.append(f"Unclassified Takeover switches ({len(unclassified)}): {', '.join(unclassified)}")
    if stale:
        errors.append(f"Stale manifest entries ({len(stale)}): {', '.join(stale)}")
    if missing_syms:
        errors.append(f"Missing replaced symbols ({len(missing_syms)}): {', '.join(missing_syms)}")
    if undoc:
        errors.append(f"Undocumented on_purpose entries ({len(undoc)}): {', '.join(undoc)}")
    if strict and unreplaced:
        lines = [f"  - {k}: {man[k].get('reason', 'unreplaced')}" for k in unreplaced]
        errors.append(f"STRICT GATE FAILED — {len(unreplaced)} unreplaced switched-off step(s):\n" + "\n".join(lines))

    if errors:
        return 1, errors
    summary = (
        f"OK: {len(disc)} switches verified "
        f"({len(unreplaced)} unreplaced_gap remaining; strict={'ON' if strict else 'OFF'})"
    )
    return 0, [summary]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Verify V2_BattleCmd_Takeover.lua honesty manifest.")
    parser.add_argument(
        "--strict",
        action="store_true",
        help="Fail (exit 1) while any switched-off original AI step remains unreplaced.",
    )
    args = parser.parse_args(argv)
    code, lines = run_gate(strict=args.strict)
    stream = sys.stderr if code != 0 else sys.stdout
    for line in lines:
        print(line, file=stream)
    return code


if __name__ == "__main__":
    raise SystemExit(main())
