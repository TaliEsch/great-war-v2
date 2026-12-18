-- A single optional campaign objective. Stock still owns every order and result.
require('MapScripts.FAR_20x22_MAP_03')

local list = 'designerTextListBox'
local timer, battle

-- Registered at script load so a restored recurring timer can retire itself.
function V2_HandoverTick(_, handle)
    if PG.IsLoad then
        if handle and not timer then
            pcall(Stop_Timer, handle)
        elseif handle == timer and battle then
            battle.close()
        end
        return
    end
    if timer and timer == handle then
        local ok, active = pcall(Is_Timer_Active, handle)
        if not ok or type(active) ~= 'boolean' then
            battle.close()
        elseif not active then
            -- A duplicate delivered after the engine rearmed the timer is not a second.
            battle.tick()
        end
    end
end

local function stop()
    local handle = timer
    timer = nil
    if handle then
        Stop_Timer(handle)
    end
end

local function start()
    assert(type(Stop_Timer) == 'function', 'missing timer stop')
    local handle = assert(Create_Timer(), 'missing timer')
    timer = handle
    Start_Timer(handle, true, 1, V2_HandoverTick)
    assert(Is_Timer_Active(handle) == true, 'timer did not start')
end

local function eligible(cfg)
    return not PG.IsLoad
        and Get_Is_Campaign() == true
        and MapData.CurrentModeStringCheck == 'CAMPAIGN'
        and Get_Is_Human_Attacker() == true
        and string.upper(Get_Instance_Name()) == cfg.instance
        and PGServer.Get_Current_Defender_Strategic_Region() == cfg.defender
        and PGServer.Get_Current_Front_Age() == cfg.age
        and PGServer.Get_Current_Front_Battle_Count() == cfg.battles
end

local function sides(a, b)
    return a.FactionRef == 'Faction1'
        and b.FactionRef == 'Faction2'
        and a.PlayerRef ~= b.PlayerRef
        and Is_Player_Human(a.PlayerRef) == true
        and Is_Player_Human(b.PlayerRef) == false
        and ((a.TeamRef == 0 and b.TeamRef == 1) or (a.TeamRef == 1 and b.TeamRef == 0))
end

-- ObjectDefs interns wrappers, including the cache hit on Get_Object_By_ID.
-- A cache hit alone is not proof the object survived this frame.
local function identity(ref)
    assert(ref and PGGame.Is_Object_Valid(ref) == true, 'invalid object')
    local id = assert(PGGame.Get_Object_ID(ref), 'missing ID')
    -- SetupPGGlobals marks 32767 invalid; Get_Object_By_ID takes a signed int.
    assert(
        type(id) == 'number' and id > 0 and id ~= 32767 and id < 2 ^ 31 and id == math.floor(id),
        'invalid ID'
    )
    assert(PGGame.Get_Object_By_ID(id) == ref, 'stale object')
    return id
end

local function home(cfg, pinned)
    assert(eligible(cfg), 'ineligible field')
    local a, b = MapData.SideAInfo, MapData.SideBInfo
    local hq = a.CTrenchObjRef
    local player, other, trench = identity(a.PlayerRef), identity(b.PlayerRef), identity(hq)
    assert(player ~= other and player ~= trench and other ~= trench and sides(a, b), 'invalid sides')
    assert(PGGame.Get_Object_By_Name(cfg.trench) == hq and PGGame.Get_Object_Name(hq) == cfg.trench, 'wrong HQ')
    if pinned then
        assert(
            pinned.player == player
                and pinned.other == other
                and pinned.trench == trench
                and pinned.team == a.TeamRef,
            'home changed'
        )
    end
    local team = PGGame.Get_Capture_Point_Owning_Team(hq)
    local owner = PGGame.Get_Object_Owner_Player(hq)
    assert((team == 0 or team == 1) and (owner == a.PlayerRef or owner == b.PlayerRef), 'unknown control')
    return { player = player, other = other, trench = trench, team = a.TeamRef },
        team == a.TeamRef and owner == a.PlayerRef
end

local function fit(ref, player, cfg)
    local owner = assert(PGGame.Get_Object_Owner_Player(ref), 'missing owner')
    identity(owner)
    if owner ~= player then
        return false
    end
    local hp = PGGame.Get_Company_Health(ref)
    assert(type(hp) == 'number' and hp >= 0 and hp < math.huge, 'invalid health')
    if hp == 0 then
        return false
    end
    for _, state in ipairs(cfg.unfit) do
        local flag = PGGame.Is_Object_In_State(ref, state)
        assert(type(flag) == 'boolean', 'unknown company state')
        if flag then
            return false
        end
    end
    return true
end

-- Fill a new set, not a player argument or a return list. Require an exact
-- roster in both directions; never interpret a missing company as an exit.
local function occupants(event, cfg, pinned)
    local a, b = MapData.SideAInfo, MapData.SideBInfo
    local hq = a.CTrenchObjRef
    local count = PGGame.Get_Trench_Occupation(hq, a.PlayerRef)
    local other = PGGame.Get_Trench_Occupation(hq, b.PlayerRef)
    assert(
        type(other) == 'number' and other >= 0 and other <= 2 and other == math.floor(other),
        'invalid occupation'
    )
    if other > 0 then
        event.breach = true
        return
    end
    local set, seen = PGGame.Create_ObjectSet(), {}
    PGGame.Get_Companies_Occupying_Trench(hq, set)
    for ref in PGGame.ObjectSet_Values(set) do
        local id = identity(assert(ref, 'missing occupant'))
        assert(
            not seen[id] and id ~= pinned.trench and id ~= pinned.player and id ~= pinned.other,
            'invalid roster'
        )
        seen[id] = true
        assert(PGGame.Get_Trench_Occupied_By_Company(ref) == hq, 'conflicting trench')
        if not fit(ref, a.PlayerRef, cfg) then
            event.breach = true
            return
        end
        local roster = event.roster
        assert(#roster < 2, 'excess occupants')
        roster[#roster + 1] = id
    end
    assert(#event.roster == count, 'count mismatch')
    return seen
end

local function observe(state, cfg, pinned)
    local _, owned = home(cfg, pinned)
    local event = {
        round = 0,
        kind = state.original and 'relief_tick' or 'relief_start',
        roster = {},
        breach = not owned,
    }
    if owned then
        local seen = occupants(event, cfg, pinned)
        if seen and state.original and not seen[state.original] and #event.roster > 0 then
            local original = assert(PGGame.Get_Object_By_ID(state.original), 'missing original')
            assert(identity(original) == state.original, 'original changed')
            if not fit(original, MapData.SideAInfo.PlayerRef, cfg) then
                event.breach = true
            else
                local elsewhere = PGGame.Get_Trench_Occupied_By_Company(original)
                if elsewhere ~= nil then
                    local id = identity(elsewhere)
                    assert(
                        id ~= pinned.trench and id ~= pinned.player and id ~= pinned.other,
                        'invalid destination'
                    )
                    assert(id ~= state.original and not seen[id], 'invalid trench')
                end
                event.outside = state.original
            end
        end
    end
    return event
end

local function adapter(cfg, rule)
    local row, pinned
    local function write(text)
        if row and not PG.IsLoad then
            Misc.ListBoxText_Set_Text(list, row, text, false)
        end
    end
    return {
        setup = function()
            local objects = Phase01_ObjectiveObjects
            assert(
                objects.Bonus_01.Obj == list .. 'row1'
                    and objects.Bonus_02.Obj == list .. 'row2'
                    and objects.MainObjective.Obj == list .. 'row3',
                'unexpected stock rows'
            )
            local snapshot, owned = home(cfg)
            assert(owned, 'not home')
            pinned = snapshot
            local id = Misc.ListBoxText_Add_Text(list, 'Relief: start with 1 at HQ', false)
            assert(id == list .. 'row4', 'unexpected relief row')
            row = id
            Misc.ListBoxText_Set_Hidden('designerTextGroup', false)
        end,
        sample = function(state)
            return observe(state, cfg, pinned)
        end,
        show = function(state)
            write(rule.text(state, cfg))
            return state.result ~= nil
        end,
        cancel = function()
            write('Relief unavailable')
        end,
        start = start,
        stop = stop,
    }
end

local function install()
    ---@type V2Runtime
    local runtime = {
        config = require('V2.Config'),
        core = require('V2.Core'),
        store = require('V2.Store'),
        hooks = require('V2.Hooks'),
        util = require('V2.Util'),
        log = require('V2.Log'),
        modules = {},
    }
    local rule, cfg = require('V2.Mechanics.relief'), require('V2.Mechanics.reliefData')
    runtime.modules[1] = { rule = rule, data = cfg }
    runtime.config = runtime.util.copy(runtime.config)
    runtime.config.enabled = true
    assert(runtime.config.effects == false and runtime.config.receipt == false, 'unsafe config')
    battle = runtime.hooks.battle(runtime, adapter(cfg, rule))
end

if pcall(install) and battle then
    local setup, phase = SetObjectiveText, GamePhaseStarted_Handler
    local expire, choice = MainObjectiveTimerComplete, ServerTacticalStrategicScriptEvent_Handler
    local function after_setup(...)
        battle.setup()
        return ...
    end
    function SetObjectiveText(...)
        return after_setup(setup(...))
    end
    local function after_phase(name, ...)
        battle.phase(name)
        return ...
    end
    function GamePhaseStarted_Handler(data, ...)
        local name = type(data) == 'table' and data.PhaseName
        if name ~= 'GAME_PHASE_TACTICAL_PRE_BATTLE' and name ~= 'GAME_PHASE_TACTICAL_BATTLE' then
            battle.close()
        end
        return after_phase(name, phase(data, ...))
    end
    function MainObjectiveTimerComplete(...)
        battle.close()
        return expire(...)
    end
    function ServerTacticalStrategicScriptEvent_Handler(data, ...)
        battle.choice(type(data) == 'table' and data.ScriptString)
        return choice(data, ...)
    end
end
