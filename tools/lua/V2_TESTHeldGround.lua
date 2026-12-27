-- Private Held Ground TEST setup only. Loads the full player V2_MarchOrders entry first.
-- Acts ONLY on Battle 1 of Verdun 19:2 (V2_VERDUN_D1_BOIS_DES_CAURES_1916) when no closing
-- Held Ground packet (df.hg.19.2) exists yet (never checks border battle_count): shortens
-- Battle 1 clock 1800 -> 45 s and wraps MainObjectiveTimerComplete outside V2_MarchOrders so
-- at battle timer expiry it flips A1 -> F2 and G1 -> F1, logs an immediate owner read-back,
-- waits 1 s on a one-shot settle timer (so any 1-tick-delayed ownership write lands before the
-- adjacent garrison can recapture A1), logs a second owner read-back, and then calls the prior
-- MainObjectiveTimerComplete (V2_MarchOrders decision freeze + stock battle end) exactly once.
-- On any flip or timer error, calls the prior MainObjectiveTimerComplete immediately and once.
-- On Battle 2 (whether same border or differing approach such as Metz->Verdun), df.hg.19.2
-- is present and this script stays 100% silent so pure unmodified player code runs.
local armed = require('MapScripts.V2_MarchOrders')

local VERDUN_D1 = 'V2_VERDUN_D1_BOIS_DES_CAURES_1916'
local VERDUN_D1_KEY = 'df.hg.19.2'
local BATTLE1_TIMER_S = 45
local SETTLE_DELAY_S = 1

local function emit(text)
    if type(V2Engine) == 'table' and type(V2Engine.Log) == 'function' then
        pcall(V2Engine.Log, 'INFO', 'HG TEST ' .. text)
    end
end

local function stop(reason, need, got)
    emit('stop reason=' .. reason .. ' need=' .. need .. ' got=' .. tostring(got):sub(1, 64))
end

local function missing_saved_hg()
    if type(V2Engine) ~= 'table' or type(V2Engine.KV_Get) ~= 'function' then
        stop('kv_api', 'V2Engine.KV_Get', type(V2Engine) == 'table' and type(V2Engine.KV_Get) or type(V2Engine))
        return false
    end
    local ok, val, err = pcall(V2Engine.KV_Get, VERDUN_D1_KEY)
    if not ok or err ~= nil then
        stop('kv_read', 'nil_or_packet', ok and err or val)
        return false
    end
    if val == nil then
        return true
    end
    if type(val) == 'string' and #val > 0 then
        return false
    end
    stop('kv_value', 'nil_or_nonempty_string', type(val))
    return false
end

local function battle1_eligible()
    if not PG or PG.IsLoad or Get_Is_Campaign() ~= true then
        return false
    end
    if MapData.CurrentModeStringCheck ~= 'CAMPAIGN' or Get_Is_Human_Attacker() ~= true then
        return false
    end
    if Get_Instance_Name():upper() ~= VERDUN_D1 then
        return false
    end
    if PGServer.Get_Current_Defender_Strategic_Region() ~= 19 then
        return false
    end
    return missing_saved_hg()
end

local function resolve_factions()
    local a, b = MapData.SideAInfo, MapData.SideBInfo
    if type(a) ~= 'table' or type(b) ~= 'table' or not a.PlayerRef or not b.PlayerRef then
        return nil, nil
    end
    local allied, german
    if a.FactionRef == 'Faction1' and b.FactionRef == 'Faction2' then
        allied, german = a, b
    elseif a.FactionRef == 'Faction2' and b.FactionRef == 'Faction1' then
        allied, german = b, a
    else
        return nil, nil
    end
    if Is_Player_Human(german.PlayerRef) ~= true or Is_Player_Human(allied.PlayerRef) ~= false then
        return nil, nil
    end
    return allied, german
end

local function shorten_timer()
    if not battle1_eligible() then
        return false
    end
    if not resolve_factions() then
        stop('seats', 'human_f2_ai_f1', 'mismatch')
        return false
    end
    local obj = Phase01_ObjectiveObjects and Phase01_ObjectiveObjects.MainObjective or nil
    if type(obj) ~= 'table' or obj.main_timer_count ~= 1800 then
        stop('timer', '1800', type(obj) == 'table' and obj.main_timer_count or type(obj))
        return false
    end
    obj.main_timer_count = BATTLE1_TIMER_S
    emit('battle1 timer=45')
    return true
end

local function arm_state()
    return type(armed) == 'function' and tostring(armed()) or type(armed)
end

local function team_label(team, allied, german)
    if team == nil then
        return 'nil'
    end
    if allied.TeamRef ~= nil and team == allied.TeamRef then
        return 'F1'
    end
    if german.TeamRef ~= nil and team == german.TeamRef then
        return 'F2'
    end
    return tostring(team)
end

local function read_owner(cp, allied, german)
    if type(PGGame) ~= 'table' or type(PGGame.Get_Capture_Point_Owning_Team) ~= 'function' then
        return 'no_api'
    end
    local ok, team = pcall(PGGame.Get_Capture_Point_Owning_Team, cp)
    if not ok then
        return 'err'
    end
    return team_label(team, allied, german)
end

local function log_readback(tag, ctx)
    local a1 = read_owner(ctx.a1, ctx.allied, ctx.german)
    local g1 = read_owner(ctx.g1, ctx.allied, ctx.german)
    emit('battle1 ' .. tag .. ' A1=' .. a1 .. ' G1=' .. g1)
end

local function flip_flank_cps()
    if not battle1_eligible() then
        stop('ineligible', 'verdun_d1_battle1', Get_Instance_Name())
        return nil
    end
    if type(armed) ~= 'function' or armed() ~= true then
        stop('unarmed', 'precache_armed', arm_state())
        return nil
    end
    local allied, german = resolve_factions()
    if not allied or not german then
        stop('seats', 'human_f2_ai_f1', 'mismatch')
        return nil
    end
    local cp_a1 = PGGame.Get_Object_By_Name('CAPTURE_POINT_ALLIED_01_000')
    local cp_g1 = PGGame.Get_Object_By_Name('CAPTURE_POINT_GERMAN_01_000')
    if not cp_a1 or not cp_g1 then
        stop('missing_cp', 'a1_and_g1', (cp_a1 and 'a1' or 'nil') .. ',' .. (cp_g1 and 'g1' or 'nil'))
        return nil
    end
    PGServer.Set_Capture_Point_Owning_Team(cp_a1, german.PlayerRef)
    PGServer.Set_Capture_Point_Owning_Team(cp_g1, allied.PlayerRef)
    local ctx = { a1 = cp_a1, g1 = cp_g1, allied = allied, german = german }
    emit('battle1 flip A1=F2 G1=F1 timer=45 settle=1')
    pcall(log_readback, 'read1', ctx)
    return ctx
end

local function schedule_settle(on_settle)
    if type(Create_Timer) ~= 'function' or type(Start_Timer) ~= 'function' then
        stop('timer_api', 'Create_Timer+Start_Timer', 'missing')
        return nil
    end
    local handle = Create_Timer()
    if not handle then
        stop('timer_handle', 'userdata', type(handle))
        return nil
    end
    Start_Timer(handle, false, SETTLE_DELAY_S, on_settle)
    return handle
end

local function disarm_timer(handle)
    if handle and type(Stop_Timer) == 'function' then
        pcall(Stop_Timer, handle)
    end
end

local function make_complete_runner(state, prior_complete)
    return function(...)
        if not (state.shortened and state.in_battle) then
            return prior_complete(...)
        end
        if state.triggered then
            return
        end
        state.triggered = true
        local argc, args = select('#', ...), { ... }
        local function finish_once()
            if state.completed then
                return
            end
            state.completed = true
            local handle = state.timer_handle
            state.timer_handle = nil
            disarm_timer(handle)
            return prior_complete(unpack(args, 1, argc))
        end
        local ok_flip, ctx = pcall(flip_flank_cps)
        if not ok_flip then
            stop('flip_error', 'ok', ctx)
            return finish_once()
        end
        if type(ctx) ~= 'table' then
            return finish_once()
        end
        local function on_settle()
            if state.completed or not state.in_battle then
                return
            end
            state.timer_handle = nil
            pcall(log_readback, 'read2', ctx)
            finish_once()
        end
        local ok_sched, handle = pcall(schedule_settle, on_settle)
        if not ok_sched or not handle then
            if not ok_sched then
                stop('schedule_error', 'ok', handle)
            end
            return finish_once()
        end
        if not state.completed then
            state.timer_handle = handle
        end
    end
end

local function install()
    local stock_phase = GamePhaseStarted_Handler
    if type(stock_phase) ~= 'function' then
        stop('handler', 'GamePhaseStarted_Handler', type(stock_phase))
        return
    end
    local prior_complete = MainObjectiveTimerComplete
    if type(prior_complete) ~= 'function' then
        stop('complete_handler', 'MainObjectiveTimerComplete', type(prior_complete))
        return
    end
    local state = {
        shortened = false,
        in_battle = false,
        triggered = false,
        completed = false,
        timer_handle = nil,
    }
    local function on_phase(data, ...)
        if type(data) == 'table' then
            local name = data.PhaseName
            if name == 'GAME_PHASE_TACTICAL_PRE_BATTLE' and not state.shortened then
                local ok, done = pcall(shorten_timer)
                if not ok then
                    stop('timer_error', 'ok', done)
                end
                state.shortened = ok and done == true
            elseif name == 'GAME_PHASE_TACTICAL_BATTLE' and state.shortened and not state.triggered then
                state.in_battle = true
            elseif state.in_battle and name ~= 'GAME_PHASE_TACTICAL_BATTLE' then
                state.in_battle = false
                disarm_timer(state.timer_handle)
                state.timer_handle = nil
            end
        end
        return ...
    end
    function GamePhaseStarted_Handler(data, ...)
        return on_phase(data, stock_phase(data, ...))
    end
    MainObjectiveTimerComplete = make_complete_runner(state, prior_complete)
end

if not pcall(install) then
    stop('install_error', 'ok', 'failed')
end
