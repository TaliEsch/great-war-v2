-- Pure `stds.v2` battle takeover layer for the new Battle Commander.
-- Silences all 13 stock tactical Lua AI parts on normal battles, leaves Historical Battles
-- and Tutorials untouched stock (zero hooks installed), enforces fair Supply, binds only
-- caller-supplied zero-upvalue entry wrappers (build-17044257 SaveLoad-safe), supports
-- mid-battle Save/Load state export/hydration, and NEVER hands a normal battle back to stock AI:
-- every fault route enters our own Emergency Mode (with timed full-commander recovery),
-- compute overruns throttle ticks instead of giving up, wrapper-install failures retry loudly,
-- and late human seat joins silence both our commander and stock AI.

local M = {}

local MAX_SAVE_STR = 240
local DEFAULT_LIVENESS_S = 45.0
local DEFAULT_OVERRUN_MS = 8.0
local DEFAULT_OVERRUN_STREAK = 3
local EMERGENCY_BACKOFF_S = { 25.0, 45.0, 60.0 }

local SUPPLEMENT_KEYS = {
    'Currency_CampaignMinimumSupplement',
    'Currency_TrenchPurchaseMinimumSupplement',
    'Currency_SpurPurchaseMinimumSupplement',
    'Currency_CommunicationsTrenchPurchaseMinimumSupplement',
}

local DISABLE_FLAG_KEYS = { 'PreBattleBombardmentOn', 'UnderminingOn' }

local TGWAI_METHODS = { 'Initialize', 'CheckUnderminingAndPrebattleBombardment' }

local ORDER_LEAK_METHODS = {
    'Order_Company_With_Target_Position',
    'Order_Company_With_Target_Object',
    'Order_Company_Garrison_Trench',
    'Order_Company_Ungarrison',
    'Retreat_Company',
}

local ORDER_LEAK_SET = {
    Order_Company_With_Target_Position = true,
    Order_Company_With_Target_Object = true,
    Order_Company_Garrison_Trench = true,
    Order_Company_Ungarrison = true,
    Retreat_Company = true,
}

local ORDER_LEAK_STATUS_PERIOD = 30

local PGSERVER_METHODS = {
    'Set_Player_Currency',
    'Queue_Pre_Battle_Artillery_Event',
    'Order_Company_With_Target_Position',
    'Order_Company_With_Target_Object',
    'Order_Company_Garrison_Trench',
    'Order_Company_Ungarrison',
    'Retreat_Company',
}

-- AllocateDefenses is handled separately in prebattle/deploy dispatch (never double-wrapped).
local DEFENSE_METHODS = {
    'Init',
    'SpawnDefenders',
    'SendDefenders',
    'AllocateTrenches',
    'AdjustDefenses',
}

local OFFENSE_METHODS = {
    'Init',
    'GamePhase_Start',
    'CoordinateAttackers',
    'Director',
    'Director_CheckCeaseFireOrSurrender',
    'ScoutCheck',
    'Rally',
    'IsRallyComplete',
    'AttackWithRalliedForces',
    'Attack',
    'SendAttackForce',
    'ManualAttack',
    'RallyUnits',
    'ReturnToDefense',
    'ContinueAttacking',
    'ConductUndermining',
    'RedirectRally',
    'ReturnAttackers',
}

local ABILITY_METHODS = {
    'Init',
    'GamePhase_Start',
    'ObjectCreated',
    'CounterBatteryFire',
    'BalloonRaised',
    'RequestArtillery',
    'FireArtillery',
    'LaunchAirMission',
    'AdjustBalloons',
}

local EVENT_FN_METHODS = {
    'FireActions',
    'FireAction',
    'FireActionDelayed',
    'FireActionRepeat',
    'FireActionsWithDelay',
}

local RPC_NAMES = {
    'AIReturnToDefense',
    'AIContinueAttacking',
    'AIRallyUnits',
    'AISendAttack',
    'AISetEventEnabled',
    'AISetTargetingPriorities',
    'AIDisableSurrender',
    'LoadGameplayData',
}

local CB_SPECS = {
    {
        id = 'cb_capture',
        getter = 'GetCaptureControlPoint',
        alt_getter = 'GetCaptureCP',
        sub = 'STATE_IDLE',
        key = 'ENTER',
    },
    { id = 'cb_combat', getter = 'GetEngageCombat', sub = 'STATE_IDLE', key = 'ENTER' },
    { id = 'cb_combat_state', getter = 'GetEngageCombat', sub = 'STATE_COMBAT', key = 'ENTER' },
    { id = 'cb_control', getter = 'GetControlArea', sub = 'STATE_IDLE', key = 'ENTER' },
    { id = 'cb_arty', getter = 'GetArtilleryTargeting', sub = 'STATE_IDLE', key = 'ENTER' },
    { id = 'cb_help', getter = 'GetCallForHelpListen', sub = nil, key = 'HelpTimer' },
}

local function trim_str(val)
    local s = tostring(val or '')
    if #s > MAX_SAVE_STR then
        return string.sub(s, 1, MAX_SAVE_STR)
    end
    return s
end

local function fresh_saved()
    return {
        pbm = {},
        dm = {},
        om = {},
        am = {},
        em = {},
        em_fns = {},
        tm = {},
        rpcs = {},
        cb = {},
        tgwai = {},
        pgs = {},
    }
end

local function make_state(opts)
    return {
        enabled = opts.enabled == true,
        rolled_back = false,
        human_seat_silenced = false,
        install_pending = false,
        install_failures = 0,
        fallback_reason = '',
        fallback_stage = '',
        emergency_mode = false,
        emergency_reason = '',
        emergency_stage = '',
        emergency_entered_t = -1,
        emergency_retry_at_t = -1,
        emergency_entries = 0,
        emergency_recoveries = 0,
        emergency_backoff_step = 0,
        side_matched = true,
        is_normal_battle = true,
        battle_started = false,
        needs_rebuild = false,
        ticks = 0,
        stock_suppressed_calls = 0,
        stock_order_leaks = 0,
        stock_order_unresolved = 0,
        order_leak_wrapped = 0,
        am_init_suppressed = false,
        prebattle_handled = false,
        deploy_handled = false,
        last_valid_order_t = 0,
        idle_threat_since_t = -1,
        liveness_timeout_s = tonumber(opts.liveness_timeout_s) or DEFAULT_LIVENESS_S,
        overrun_streak = 0,
        overrun_throttles = 0,
        throttle_skip_ticks = 0,
        overrun_ceiling_ms = tonumber(opts.overrun_ceiling_ms) or DEFAULT_OVERRUN_MS,
        overrun_max_streak = tonumber(opts.overrun_max_streak) or DEFAULT_OVERRUN_STREAK,
    }
end

local function emit_log(inst, msg)
    local fn = inst.opts.on_log
    if type(fn) == 'function' then
        pcall(fn, msg)
    end
end

local function emit_stop(inst, stage, got)
    emit_log(
        inst,
        string.format(
            'stop reason=takeover_fallback stage=%s need=ok got=%s',
            trim_str(stage or 'unknown'),
            trim_str(got or 'error')
        )
    )
end

local function lookup_tutorial_region(inst, gd)
    if gd.TutorialRegion ~= nil then
        return gd.TutorialRegion
    end
    local pgs = inst.env.PGServer
    if type(pgs) == 'table' and type(pgs.Get_Current_Defender_Strategic_Region) == 'function' then
        local ok_r, r = pcall(pgs.Get_Current_Defender_Strategic_Region)
        if ok_r then
            return r
        end
    end
    return nil
end

local function is_normal_battle(inst)
    if inst.opts.preserve_historical_and_tutorial == false then
        return true
    end
    local gd = inst.env.AIData
    if type(gd) ~= 'table' then
        return true
    end
    if gd.IsNotHistorical == false or gd.TutorialActive == true then
        return false
    end
    local pgg = inst.env.PGGame
    local hum = gd.HumanPlayer
    if hum == nil and type(inst.env.TGWAI) == 'table' then
        hum = inst.env.TGWAI.human_player
    end
    if hum ~= nil and type(pgg) == 'table' and type(pgg.Is_Object_In_State) == 'function' then
        local ok_t, in_tut = pcall(pgg.Is_Object_In_State, hum, 'TutorialAIModifier')
        if ok_t and in_tut == true then
            local region = lookup_tutorial_region(inst, gd)
            if region == 15 or region == 16 then
                return false
            end
        end
    end
    return true
end

local function is_active(inst)
    local s = inst.state
    if
        not s.enabled
        or s.rolled_back
        or s.human_seat_silenced
        or not s.is_normal_battle
        or inst.in_fallback
    then
        return false
    end
    if not is_normal_battle(inst) then
        s.is_normal_battle = false
        return false
    end
    return s.side_matched == true
end

local function note_suppressed(inst)
    inst.state.stock_suppressed_calls = (inst.state.stock_suppressed_calls or 0) + 1
end

local function resolve_ai_player(inst)
    if type(inst.opts.get_player) == 'function' then
        local ok, p = pcall(inst.opts.get_player)
        if ok and p ~= nil then
            return p
        end
    end
    local gd = inst.env.AIData
    if type(gd) == 'table' and gd.AIPlayer ~= nil then
        return gd.AIPlayer
    end
    local pgai = inst.env.PGAI
    if type(pgai) == 'table' and type(pgai.Get_Local_Player) == 'function' then
        local ok, p = pcall(pgai.Get_Local_Player)
        if ok and p ~= nil then
            return p
        end
    end
    return nil
end

local function is_ai_player_ref(inst, ref)
    if ref == nil then
        return false
    end
    local ai_p = resolve_ai_player(inst)
    if ai_p == nil then
        return false
    end
    if ref == ai_p then
        return true
    end
    local pgg = inst.env.PGGame
    if type(pgg) == 'table' and type(pgg.Get_Object_ID) == 'function' then
        local ok1, id1 = pcall(pgg.Get_Object_ID, ref)
        local ok2, id2 = pcall(pgg.Get_Object_ID, ai_p)
        return ok1 and ok2 and id1 ~= nil and id1 == id2
    end
    return false
end

local function is_seat_human(inst)
    local pgg = inst.env.PGGame
    if type(pgg) ~= 'table' or type(pgg.Is_Player_Human) ~= 'function' then
        return false
    end
    local ai_p = resolve_ai_player(inst)
    if ai_p == nil then
        return false
    end
    local ok, is_h = pcall(pgg.Is_Player_Human, ai_p)
    return ok and is_h == true
end

local function override_aidata_keys(inst, gd, orig_ai, keys, target_val)
    for i = 1, #keys do
        local k = keys[i]
        if inst.saved_aidata[k] == nil then
            local cur = gd[k]
            if (cur == nil or cur == target_val) and type(orig_ai) == 'table' and orig_ai[k] ~= nil then
                inst.saved_aidata[k] = orig_ai[k]
            else
                inst.saved_aidata[k] = cur
            end
        end
        gd[k] = target_val
    end
end

local function save_and_zero_supplements(inst)
    local gd = inst.env.AIData
    if type(gd) ~= 'table' then
        return
    end
    local orig_ai = type(inst.originals) == 'table' and inst.originals.aidata or nil
    override_aidata_keys(inst, gd, orig_ai, SUPPLEMENT_KEYS, 0)
    override_aidata_keys(inst, gd, orig_ai, DISABLE_FLAG_KEYS, false)
end

local function restore_table_methods(tbl, saved)
    if type(tbl) ~= 'table' then
        return
    end
    for k, fn in pairs(saved) do
        tbl[k] = fn
    end
end

local function merge_bucket_originals(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            dst[k] = v
        end
    end
end

local function preserve_saved_into_originals(inst)
    if type(inst.originals) ~= 'table' then
        inst.originals = fresh_saved()
        inst.originals.aidata = {}
    end
    local keys = { 'pbm', 'dm', 'om', 'am', 'em', 'em_fns', 'tm', 'rpcs', 'tgwai', 'pgs' }
    for i = 1, #keys do
        local k = keys[i]
        inst.originals[k] = inst.originals[k] or {}
        merge_bucket_originals(inst.originals[k], inst.saved[k])
    end
    inst.originals.cb = inst.originals.cb or {}
    for i = 1, #inst.saved.cb do
        local entry = inst.saved.cb[i]
        local found = false
        for j = 1, #inst.originals.cb do
            if inst.originals.cb[j].id == entry.id then
                found = true
                break
            end
        end
        if not found then
            inst.originals.cb[#inst.originals.cb + 1] = entry
        end
    end
    inst.originals.aidata = inst.originals.aidata or {}
    merge_bucket_originals(inst.originals.aidata, inst.saved_aidata)
end

local function restore_rpc_methods(env, saved)
    if type(env.rpc_table) == 'table' then
        restore_table_methods(env.rpc_table, saved)
        return
    end
    local acc = env.rpc_access
    if type(acc) == 'table' and type(acc.set) == 'function' then
        for k, fn in pairs(saved) do
            acc.set(k, fn)
        end
    end
end

local function restore_skirmish_debug_guard(inst)
    local g = type(inst) == 'table' and inst.skirmish_debug_guard or nil
    if type(g) ~= 'table' then
        return
    end
    inst.skirmish_debug_guard = nil
    if type(g.gd) == 'table' then
        g.gd.DebugOffensiveOn = g.prev
    end
end

local function restore_all_hooks(inst)
    local env = inst.env
    restore_skirmish_debug_guard(inst)
    preserve_saved_into_originals(inst)
    restore_table_methods(env.PreBattleManager, inst.saved.pbm)
    restore_table_methods(env.DefenseManager, inst.saved.dm)
    restore_table_methods(env.OffenseManager, inst.saved.om)
    restore_table_methods(env.AbilityManager, inst.saved.am)
    restore_table_methods(env.EventManager, inst.saved.em)
    restore_table_methods(inst.saved_em_fn_tbl, inst.saved.em_fns)
    restore_table_methods(env.TrenchManager, inst.saved.tm)
    restore_rpc_methods(env, inst.saved.rpcs)
    restore_table_methods(env.TGWAI, inst.saved.tgwai)
    restore_table_methods(env.PGServer, inst.saved.pgs)
    for i = #inst.saved.cb, 1, -1 do
        local entry = inst.saved.cb[i]
        entry.tbl[entry.key] = entry.fn
    end
    if type(env.AIData) == 'table' then
        for k, v in pairs(inst.saved_aidata) do
            env.AIData[k] = v
        end
    end
    inst.saved_aidata = {}
    inst.saved_em_fn_tbl = nil
    inst.saved = fresh_saved()
    inst.installed = false
end

local function read_live_aidata(inst)
    local fn = type(inst.opts) == 'table' and inst.opts.get_aidata or nil
    if type(fn) == 'function' then
        local ok, gd = pcall(fn)
        if ok and type(gd) == 'table' then
            return gd
        end
    end
    return inst.env.AIData
end

local function ensure_defensive_companies(inst, self_dm)
    if type(self_dm) ~= 'table' then
        return
    end
    if type(self_dm.Assets) ~= 'table' then
        local gd = (type(self_dm.GameplayData) == 'table' and self_dm.GameplayData) or read_live_aidata(inst)
        self_dm.Assets = (type(gd) == 'table' and type(gd.Assets) == 'table') and gd.Assets or {}
    end
    local co_lib = inst.env.Companies
    if
        self_dm.Assets.DefensiveCompanies == nil
        and type(co_lib) == 'table'
        and type(co_lib.NewList) == 'function'
    then
        self_dm.Assets.DefensiveCompanies = co_lib:NewList('Defense')
    end
end

local function resolve_ai_player_id(inst)
    local ai_p = resolve_ai_player(inst)
    local pgg = inst.env.PGGame
    if ai_p ~= nil and type(pgg) == 'table' and type(pgg.Get_Object_ID) == 'function' then
        local ok, pid = pcall(pgg.Get_Object_ID, ai_p)
        if ok and pid ~= nil then
            return pid
        end
    end
    local gd = read_live_aidata(inst)
    return type(gd) == 'table' and gd.AIPlayerID or nil
end

local function firewall_set(inst, mode)
    local cb = inst.opts.set_order_firewall
    if type(cb) == 'function' then
        local pid = resolve_ai_player_id(inst)
        if pid ~= nil then
            pcall(cb, pid, mode)
        end
    end
end

local function firewall_bracket(inst, enter)
    local cb = enter and inst.opts.begin_commander_orders or inst.opts.end_commander_orders
    if type(cb) == 'function' then
        local pid = resolve_ai_player_id(inst)
        if pid ~= nil then
            pcall(cb, pid)
        end
    end
end

local function count_wrapped_order_apis(inst)
    local saved_pgs = inst.saved and inst.saved.pgs or nil
    local n = 0
    if type(saved_pgs) == 'table' then
        for i = 1, #ORDER_LEAK_METHODS do
            if type(saved_pgs[ORDER_LEAK_METHODS[i]]) == 'function' then
                n = n + 1
            end
        end
    end
    inst.state.order_leak_wrapped = n
    return n
end

local function resolve_player_id_str(inst)
    local ai_p = resolve_ai_player(inst)
    if ai_p == nil then
        return '?'
    end
    local pgg = inst.env.PGGame
    if type(pgg) == 'table' and type(pgg.Get_Object_ID) == 'function' then
        local ok, pid = pcall(pgg.Get_Object_ID, ai_p)
        if ok and pid ~= nil then
            return tostring(pid)
        end
    end
    return '?'
end

local function emit_order_leak_status(inst, stage, active_override)
    local s = inst.state
    local active_flag = active_override
    if active_flag == nil then
        active_flag = (inst.installed and is_active(inst)) and 1 or 0
    end
    emit_log(
        inst,
        string.format(
            'V2_BC_STOCK_LEAK_STATUS active=%d wrapped=%d/%d total=%d unresolved=%d player=%s stage=%s tick=%d',
            active_flag,
            tonumber(s.order_leak_wrapped) or 0,
            #ORDER_LEAK_METHODS,
            tonumber(s.stock_order_leaks) or 0,
            tonumber(s.stock_order_unresolved) or 0,
            resolve_player_id_str(inst),
            trim_str(stage or 'status'),
            tonumber(s.ticks) or 0
        )
    )
end

-- Permanent owner rule (Tali, 2 Jan 14:46): NO normal battle ever hands our side back to
-- stock battle AI. Every fault route enters our own Emergency Mode, keeps all stock hooks
-- suppressed and the order firewall active, logs reason + second, and schedules a timed
-- retry back to the full commander after a short pause.
local function enter_emergency(inst, reason, stage, now_s)
    local s = inst.state
    if s.human_seat_silenced or not s.is_normal_battle then
        return
    end
    restore_skirmish_debug_guard(inst)
    local t = tonumber(now_s)
    if t == nil then
        t = tonumber(s.last_valid_order_t) or 0
    end
    local step = math.min(#EMERGENCY_BACKOFF_S, (s.emergency_backoff_step or 0) + 1)
    local delay_s = EMERGENCY_BACKOFF_S[step]
    s.emergency_mode = true
    s.emergency_reason = trim_str(reason or 'commander_error')
    s.emergency_stage = trim_str(stage or 'unknown')
    s.emergency_entered_t = t
    s.emergency_retry_at_t = t + delay_s
    s.emergency_entries = (s.emergency_entries or 0) + 1
    s.emergency_backoff_step = step
    s.fallback_reason = s.emergency_reason
    s.fallback_stage = s.emergency_stage
    s.idle_threat_since_t = -1
    s.overrun_streak = 0
    emit_log(
        inst,
        string.format(
            'V2_BC_EMERGENCY_ENTER stage=%s reason=%s t=%.1f retry_at=%.1f entries=%d',
            s.emergency_stage,
            s.emergency_reason,
            t,
            s.emergency_retry_at_t,
            s.emergency_entries
        )
    )
    if type(inst.opts.on_emergency_enter) == 'function' then
        pcall(inst.opts.on_emergency_enter, s.emergency_reason, s.emergency_stage, t)
    end
end

-- When a human takes over an AI seat (late_join), silence BOTH our commander AND stock AI:
-- turn off the order firewall so the human's own orders pass freely, but keep all stock AI
-- hooks installed and suppressed so stock DefenseManager/OffenseManager never wake up.
local function silence_for_human_seat(inst)
    local s = inst.state
    if s.human_seat_silenced then
        return
    end
    restore_skirmish_debug_guard(inst)
    s.human_seat_silenced = true
    s.rolled_back = false
    s.emergency_mode = false
    s.fallback_reason = 'human_joined_seat'
    s.fallback_stage = 'late_join'
    emit_stop(inst, 'late_join', 'human_joined_seat')
    emit_log(inst, 'V2_BC_HUMAN_SEAT_SILENCED stock_kept_suppressed=1')
    firewall_set(inst, 'off')
    if type(inst.commander) == 'table' and type(inst.commander.on_fallback) == 'function' then
        pcall(inst.commander.on_fallback, s.fallback_reason, s.fallback_stage)
    end
end

local function rollback(inst, reason, stage, now_s)
    if stage == 'late_join' then
        silence_for_human_seat(inst)
        return
    end
    enter_emergency(inst, reason, stage, now_s)
end

local function build_ctx(inst, now_s)
    return {
        env = inst.env,
        state = inst.state,
        now = tonumber(now_s) or 0,
        note_valid_order = function(t)
            inst.state.last_valid_order_t = tonumber(t) or tonumber(now_s) or inst.state.last_valid_order_t
            inst.state.idle_threat_since_t = -1
        end,
        fallback = function(reason, stage)
            rollback(inst, reason or 'voluntary_fallback', stage or 'commander', now_s)
        end,
        log = function(msg)
            emit_log(inst, msg)
        end,
    }
end

function M.run_scoped(inst, fn, ...)
    if type(inst) ~= 'table' or type(fn) ~= 'function' then
        return false, 'bad_args'
    end
    inst.cmd_depth = (inst.cmd_depth or 0) + 1
    if inst.cmd_depth == 1 then
        firewall_bracket(inst, true)
    end
    local ok, res = pcall(fn, ...)
    inst.cmd_depth = math.max(0, (inst.cmd_depth or 1) - 1)
    if inst.cmd_depth == 0 then
        firewall_bracket(inst, false)
    end
    return ok, res
end

local function run_commander(inst, stage, method, now_s, ...)
    local cmd = inst.commander
    if type(cmd) ~= 'table' or type(cmd[method]) ~= 'function' then
        return true, nil
    end
    local before_entries = inst.state.emergency_entries or 0
    local ctx = build_ctx(inst, now_s)
    local ok, res = M.run_scoped(inst, cmd[method], ctx, ...)
    if not ok then
        enter_emergency(inst, res, stage, now_s)
        return false, res
    end
    if inst.state.human_seat_silenced or (inst.state.emergency_entries or 0) > before_entries then
        return false, inst.state.fallback_reason
    end
    return true, res
end

local function copy_methods(tbl, keys)
    local out = {}
    if type(tbl) ~= 'table' then
        return out
    end
    for i = 1, #keys do
        local k = keys[i]
        if type(tbl[k]) == 'function' then
            out[k] = tbl[k]
        end
    end
    return out
end

local function resolve_cb_getter(cb, spec)
    if type(cb[spec.getter]) == 'function' then
        return cb[spec.getter]
    end
    if spec.alt_getter and type(cb[spec.alt_getter]) == 'function' then
        return cb[spec.alt_getter]
    end
    return nil
end

local function capture_cb_originals(cb)
    local out = {}
    if type(cb) ~= 'table' then
        return out
    end
    for i = 1, #CB_SPECS do
        local spec = CB_SPECS[i]
        local getter = resolve_cb_getter(cb, spec)
        if type(getter) == 'function' then
            local ok, tbl = pcall(getter)
            if ok and type(tbl) == 'table' then
                local target = spec.sub and tbl[spec.sub] or tbl
                if type(target) == 'table' and type(target[spec.key]) == 'function' then
                    out[#out + 1] = { id = spec.id, tbl = target, key = spec.key, fn = target[spec.key] }
                end
            end
        end
    end
    return out
end

local function copy_rpc_originals(env)
    if type(env.rpc_table) == 'table' then
        return copy_methods(env.rpc_table, RPC_NAMES)
    end
    local out = {}
    local acc = env.rpc_access
    if type(acc) == 'table' and type(acc.get) == 'function' then
        for i = 1, #RPC_NAMES do
            local k = RPC_NAMES[i]
            local fn = acc.get(k)
            if type(fn) == 'function' then
                out[k] = fn
            end
        end
    end
    return out
end

local function get_event_functions_table(em)
    if type(em) ~= 'table' then
        return nil
    end
    if type(em.EventFunctions) == 'table' then
        return em.EventFunctions
    end
    if type(em.GetEventFunctions) == 'function' then
        local ok, got = pcall(em.GetEventFunctions, em)
        if ok and type(got) == 'table' then
            return got
        end
    end
    return nil
end

-- Snapshot stock manager functions and supplement defaults once at script load (before Save/Load).
function M.capture_originals(env)
    env = type(env) == 'table' and env or {}
    local orig = fresh_saved()
    orig.pbm = copy_methods(env.PreBattleManager, { 'Init', 'PurchaseTrenches', 'Supplement' })
    orig.dm = copy_methods(env.DefenseManager, DEFENSE_METHODS)
    if type(env.DefenseManager) == 'table' and type(env.DefenseManager.AllocateDefenses) == 'function' then
        orig.dm.AllocateDefenses = env.DefenseManager.AllocateDefenses
    end
    orig.om = copy_methods(env.OffenseManager, OFFENSE_METHODS)
    orig.am = copy_methods(env.AbilityManager, ABILITY_METHODS)
    orig.em = copy_methods(env.EventManager, { 'Init' })
    local ef = get_event_functions_table(env.EventManager)
    if type(ef) == 'table' then
        orig.em_fns = copy_methods(ef, EVENT_FN_METHODS)
    end
    orig.tm = copy_methods(env.TrenchManager, { 'EnterTrench' })
    orig.rpcs = copy_rpc_originals(env)
    orig.tgwai = copy_methods(env.TGWAI, TGWAI_METHODS)
    orig.pgs = copy_methods(env.PGServer, PGSERVER_METHODS)
    orig.cb = capture_cb_originals(env.CompanyBehaviors)
    orig.aidata = {}
    if type(env.AIData) == 'table' then
        for i = 1, #SUPPLEMENT_KEYS do
            local k = SUPPLEMENT_KEYS[i]
            orig.aidata[k] = env.AIData[k]
        end
        for i = 1, #DISABLE_FLAG_KEYS do
            local k = DISABLE_FLAG_KEYS[i]
            orig.aidata[k] = env.AIData[k]
        end
    end
    return orig
end

local function pick_original_fn(tbl, saved, orig_bucket, key, wrapper_fn)
    if type(saved[key]) == 'function' and saved[key] ~= wrapper_fn then
        return saved[key]
    end
    if type(tbl[key]) == 'function' and tbl[key] ~= wrapper_fn then
        return tbl[key]
    end
    if
        type(orig_bucket) == 'table'
        and type(orig_bucket[key]) == 'function'
        and orig_bucket[key] ~= wrapper_fn
    then
        return orig_bucket[key]
    end
    return nil
end

local function bind_wrapper(tbl, saved, orig_bucket, key, wrapper_fn)
    if type(tbl) ~= 'table' or type(wrapper_fn) ~= 'function' then
        return
    end
    local orig_fn = pick_original_fn(tbl, saved, orig_bucket, key, wrapper_fn)
    if orig_fn ~= nil then
        saved[key] = orig_fn
        tbl[key] = wrapper_fn
    end
end

local function bind_list(tbl, saved, orig_bucket, keys, wrappers, prefix)
    if type(tbl) ~= 'table' then
        return
    end
    for i = 1, #keys do
        local key = keys[i]
        bind_wrapper(tbl, saved, orig_bucket, key, wrappers[prefix .. '_' .. key])
    end
end

local function cb_already_saved(cb_list, tbl, key)
    for i = 1, #cb_list do
        if cb_list[i].tbl == tbl and cb_list[i].key == key then
            return true
        end
    end
    return false
end

local function find_cb_in_list(cb_list, id)
    if type(cb_list) ~= 'table' then
        return nil
    end
    for i = 1, #cb_list do
        if cb_list[i].id == id then
            return cb_list[i].fn
        end
    end
    return nil
end

local function bind_one_cb_hook(inst, cb, orig_cb, spec, w)
    local getter = resolve_cb_getter(cb, spec)
    if type(getter) ~= 'function' or type(w) ~= 'function' then
        return
    end
    local ok, tbl = pcall(getter)
    local target = (ok and type(tbl) == 'table') and (spec.sub and tbl[spec.sub] or tbl) or nil
    if type(target) ~= 'table' or cb_already_saved(inst.saved.cb, target, spec.key) then
        return
    end
    local cur = target[spec.key]
    local orig_fn = (type(cur) == 'function' and cur ~= w) and cur or find_cb_in_list(orig_cb, spec.id)
    if type(orig_fn) == 'function' and orig_fn ~= w then
        inst.saved.cb[#inst.saved.cb + 1] = { id = spec.id, tbl = target, key = spec.key, fn = orig_fn }
        target[spec.key] = w
    end
end

local function pick_rpc_original(saved_fn, cur_fn, orig_rpcs, key, w)
    if type(saved_fn) == 'function' and saved_fn ~= w then
        return saved_fn
    end
    if type(cur_fn) == 'function' and cur_fn ~= w then
        return cur_fn
    end
    if type(orig_rpcs) == 'table' and type(orig_rpcs[key]) == 'function' and orig_rpcs[key] ~= w then
        return orig_rpcs[key]
    end
    return nil
end

local function bind_rpc_hooks(inst, orig_rpcs, wrappers)
    local env = inst.env
    if type(env.rpc_table) == 'table' then
        bind_list(env.rpc_table, inst.saved.rpcs, orig_rpcs, RPC_NAMES, wrappers, 'rpc')
        return
    end
    local acc = env.rpc_access
    if type(acc) ~= 'table' or type(acc.get) ~= 'function' or type(acc.set) ~= 'function' then
        return
    end
    for i = 1, #RPC_NAMES do
        local key = RPC_NAMES[i]
        local w = wrappers['rpc_' .. key]
        if type(w) == 'function' then
            local orig_fn = pick_rpc_original(inst.saved.rpcs[key], acc.get(key), orig_rpcs, key, w)
            if orig_fn ~= nil then
                inst.saved.rpcs[key] = orig_fn
                acc.set(key, w)
            end
        end
    end
end

local function bind_cb_hooks(inst, wrappers)
    local cb = inst.env.CompanyBehaviors
    if type(cb) ~= 'table' then
        return
    end
    local orig_cb = type(inst.originals) == 'table' and inst.originals.cb or nil
    for i = 1, #CB_SPECS do
        local spec = CB_SPECS[i]
        bind_one_cb_hook(inst, cb, orig_cb, spec, wrappers[spec.id])
    end
end

local function hook_event_functions(inst, em)
    if type(inst.opts.wrappers) ~= 'table' then
        return
    end
    local ef = get_event_functions_table(em)
    if type(ef) == 'table' and inst.saved_em_fn_tbl ~= ef then
        inst.saved_em_fn_tbl = ef
        local orig = type(inst.originals) == 'table' and inst.originals.em_fns or nil
        bind_list(ef, inst.saved.em_fns, orig, EVENT_FN_METHODS, inst.opts.wrappers, 'em_fn')
    end
end

-- Only caller-supplied top-level zero-upvalue wrappers are bound onto stock manager tables
-- so build-17044257 SaveLoad serialization never sees closures with upvalues.
local function install_all_hooks(inst)
    if inst.installed then
        return true
    end
    local wrappers = inst.opts.wrappers
    if type(wrappers) ~= 'table' then
        return false
    end
    local env = inst.env
    local orig = type(inst.originals) == 'table' and inst.originals or {}
    bind_wrapper(env.PreBattleManager, inst.saved.pbm, orig.pbm, 'Init', wrappers.pbm_Init)
    bind_wrapper(
        env.PreBattleManager,
        inst.saved.pbm,
        orig.pbm,
        'PurchaseTrenches',
        wrappers.pbm_PurchaseTrenches
    )
    bind_wrapper(env.PreBattleManager, inst.saved.pbm, orig.pbm, 'Supplement', wrappers.pbm_Supplement)
    bind_wrapper(env.DefenseManager, inst.saved.dm, orig.dm, 'AllocateDefenses', wrappers.dm_AllocateDefenses)
    bind_list(env.DefenseManager, inst.saved.dm, orig.dm, DEFENSE_METHODS, wrappers, 'dm')
    bind_list(env.OffenseManager, inst.saved.om, orig.om, OFFENSE_METHODS, wrappers, 'om')
    bind_list(env.AbilityManager, inst.saved.am, orig.am, ABILITY_METHODS, wrappers, 'am')
    bind_wrapper(env.EventManager, inst.saved.em, orig.em, 'Init', wrappers.em_Init)
    hook_event_functions(inst, env.EventManager)
    bind_wrapper(env.TrenchManager, inst.saved.tm, orig.tm, 'EnterTrench', wrappers.tm_EnterTrench)
    bind_rpc_hooks(inst, orig.rpcs, wrappers)
    bind_list(env.TGWAI, inst.saved.tgwai, orig.tgwai, TGWAI_METHODS, wrappers, 'tgwai')
    bind_list(env.PGServer, inst.saved.pgs, orig.pgs, PGSERVER_METHODS, wrappers, 'pgs')
    count_wrapped_order_apis(inst)
    bind_cb_hooks(inst, wrappers)
    inst.installed = true
    return true
end

-- Returns the canonical wrapper keys an entry script binds as zero-upvalue top-level functions.
function M.hook_keys()
    local keys = {
        { group = 'pbm', key = 'Init', name = 'pbm_Init' },
        { group = 'pbm', key = 'PurchaseTrenches', name = 'pbm_PurchaseTrenches' },
        { group = 'pbm', key = 'Supplement', name = 'pbm_Supplement' },
        { group = 'dm', key = 'AllocateDefenses', name = 'dm_AllocateDefenses' },
        { group = 'em', key = 'Init', name = 'em_Init' },
        { group = 'tm', key = 'EnterTrench', name = 'tm_EnterTrench' },
    }
    local lists = {
        { 'dm', DEFENSE_METHODS },
        { 'om', OFFENSE_METHODS },
        { 'am', ABILITY_METHODS },
        { 'em_fn', EVENT_FN_METHODS },
        { 'rpc', RPC_NAMES },
        { 'tgwai', TGWAI_METHODS },
        { 'pgs', PGSERVER_METHODS },
    }
    for i = 1, #lists do
        local grp, arr = lists[i][1], lists[i][2]
        for j = 1, #arr do
            keys[#keys + 1] = { group = grp, key = arr[j], name = grp .. '_' .. arr[j] }
        end
    end
    for i = 1, #CB_SPECS do
        keys[#keys + 1] = { group = 'cb', key = CB_SPECS[i].id, name = CB_SPECS[i].id }
    end
    return keys
end

local function lookup_in_bag(bag, group, key)
    if type(bag) ~= 'table' then
        return nil
    end
    if group == 'cb' then
        return find_cb_in_list(bag.cb, key)
    end
    local map = {
        pbm = bag.pbm,
        dm = bag.dm,
        om = bag.om,
        am = bag.am,
        em = bag.em,
        em_fn = bag.em_fns,
        tm = bag.tm,
        rpc = bag.rpcs,
        tgwai = bag.tgwai,
        pgs = bag.pgs,
    }
    local bucket = map[group]
    return bucket and bucket[key] or nil
end

local function lookup_saved(inst, group, key)
    local fn = lookup_in_bag(inst.saved, group, key)
    if type(fn) == 'function' then
        return fn
    end
    return lookup_in_bag(inst.originals, group, key)
end

local function stop_stock_timer(inst, timer_obj)
    if type(timer_obj) == 'table' and type(timer_obj.Stop) == 'function' then
        pcall(timer_obj.Stop, timer_obj)
    elseif
        timer_obj ~= nil
        and type(inst.env.PGGame) == 'table'
        and type(inst.env.PGGame.Stop_Timer) == 'function'
    then
        pcall(inst.env.PGGame.Stop_Timer, timer_obj)
    end
end

local function restore_saved_aidata(inst)
    local prev = inst.env.AIData
    if type(prev) == 'table' then
        for k, v in pairs(inst.saved_aidata) do
            prev[k] = v
        end
    end
    inst.saved_aidata = {}
end

local function bind_live_gameplay_data(inst, gd)
    if type(gd) ~= 'table' then
        return is_active(inst)
    end
    if inst.env.AIData ~= gd then
        restore_saved_aidata(inst)
        inst.env.AIData = gd
    end
    if not is_normal_battle(inst) then
        inst.state.is_normal_battle = false
        firewall_set(inst, 'off')
        restore_all_hooks(inst)
        return false
    end
    save_and_zero_supplements(inst)
    return true
end

local function extract_init_gd(group, ...)
    if group == 'pbm' or group == 'em' then
        local _, gd = ...
        return gd
    end
    local _, _, gd = ...
    return gd
end

local function call_orig_if_fn(orig, ...)
    if type(orig) == 'function' then
        return orig(...)
    end
    return nil
end

local function dispatch_init(inst, group, orig, ...)
    local gd = extract_init_gd(group, ...)
    if not bind_live_gameplay_data(inst, gd) then
        return true, call_orig_if_fn(orig, ...)
    end
    if group == 'em' then
        local self_em = ...
        hook_event_functions(inst, self_em or inst.env.EventManager)
    end
    local res = call_orig_if_fn(orig, ...)
    if group == 'pbm' then
        restore_skirmish_debug_guard(inst)
        save_and_zero_supplements(inst)
    elseif group == 'em' then
        local self_em = ...
        hook_event_functions(inst, self_em or inst.env.EventManager)
    elseif group == 'dm' then
        local mgr = ...
        inst.defense_mgr = mgr
        if type(mgr) == 'table' then
            stop_stock_timer(inst, mgr.UpdateTimer)
        end
    elseif group == 'om' then
        local mgr = ...
        inst.offense_mgr = mgr
        if type(mgr) == 'table' then
            stop_stock_timer(inst, mgr.UpdateTimer)
        end
        if type(inst.opts.on_om_init) == 'function' then
            pcall(inst.opts.on_om_init, inst)
        end
    end
    return true, res
end

function M.sync_aidata(inst, gd)
    if type(inst) ~= 'table' or type(gd) ~= 'table' then
        return true
    end
    if not is_active(inst) then
        return false
    end
    if inst.env.AIData ~= nil and gd == inst.last_synced_global_aidata then
        return true
    end
    inst.last_synced_global_aidata = gd
    return bind_live_gameplay_data(inst, gd)
end

local function should_guard_skirmish_offensive(inst, gd, active)
    if not active or not is_active(inst) or type(gd) ~= 'table' then
        return false
    end
    if gd.OffensiveMode ~= true or gd.DisableAttack == true then
        return false
    end
    local pgg = inst.env.PGGame
    if type(pgg) ~= 'table' or type(pgg.Get_Is_Campaign) ~= 'function' then
        return false
    end
    local ok, is_camp = pcall(pgg.Get_Is_Campaign)
    return ok and is_camp == false
end

local function dispatch_load_gameplay_data(inst, orig, ...)
    restore_skirmish_debug_guard(inst)
    local ok, res = pcall(call_orig_if_fn, orig, ...)
    if not ok then
        error(res)
    end
    local gd = read_live_aidata(inst)
    local active = bind_live_gameplay_data(inst, gd)
    if should_guard_skirmish_offensive(inst, gd, active) then
        inst.skirmish_debug_guard = { gd = gd, prev = gd.DebugOffensiveOn }
        gd.DebugOffensiveOn = true
    end
    return true, res
end

local function dispatch_tgwai(inst, key, orig, ...)
    if key ~= 'Initialize' then
        return true, nil
    end
    local self_tgw = ...
    local gd = (type(self_tgw) == 'table' and type(self_tgw.GameplayData) == 'table') and self_tgw.GameplayData
        or inst.env.AIData
    local active = bind_live_gameplay_data(inst, gd)
    local already_guarded = type(inst.skirmish_debug_guard) == 'table' and inst.skirmish_debug_guard.gd == gd
    local guard = (not already_guarded) and should_guard_skirmish_offensive(inst, gd, active)
    local prev_debug
    if guard then
        prev_debug = gd.DebugOffensiveOn
        gd.DebugOffensiveOn = true
    end
    local ok, res = pcall(call_orig_if_fn, orig, ...)
    if guard then
        gd.DebugOffensiveOn = prev_debug
    elseif already_guarded then
        restore_skirmish_debug_guard(inst)
    end
    if not ok then
        error(res)
    end
    if active and is_active(inst) then
        save_and_zero_supplements(inst)
    end
    return true, res
end

local function should_suppress_currency_topup(inst, p, val)
    if (inst.cmd_depth or 0) ~= 0 or inst.state.battle_started or type(val) ~= 'number' then
        return false
    end
    if not is_ai_player_ref(inst, p) then
        return false
    end
    local pgg = inst.env.PGGame
    if type(pgg) ~= 'table' or type(pgg.Get_Player_Currency) ~= 'function' then
        return false
    end
    local ok_c, cur = pcall(pgg.Get_Player_Currency, p)
    return ok_c and type(cur) == 'number' and val > cur
end

local function resolve_comp_id_str(pgg, comp)
    if type(pgg.Get_Object_ID) == 'function' then
        local ok_i, got_id = pcall(pgg.Get_Object_ID, comp)
        if ok_i and got_id ~= nil then
            return tostring(got_id)
        end
    end
    return '?'
end

local function observe_pgs_order_call(inst, key, comp)
    if (inst.cmd_depth or 0) ~= 0 then
        return
    end
    local pgg = inst.env.PGGame
    if type(pgg) ~= 'table' or type(pgg.Get_Object_Owner_Player) ~= 'function' then
        inst.state.stock_order_unresolved = (inst.state.stock_order_unresolved or 0) + 1
        return
    end
    local ok_o, owner = pcall(pgg.Get_Object_Owner_Player, comp)
    if not ok_o or owner == nil or resolve_ai_player(inst) == nil then
        inst.state.stock_order_unresolved = (inst.state.stock_order_unresolved or 0) + 1
        return
    end
    if not is_ai_player_ref(inst, owner) then
        return
    end
    inst.state.stock_order_leaks = (inst.state.stock_order_leaks or 0) + 1
    emit_log(
        inst,
        string.format(
            'V2_BC_STOCK_LEAK api=%s unit=%s player=%s total=%d tick=%d',
            key,
            resolve_comp_id_str(pgg, comp),
            resolve_player_id_str(inst),
            inst.state.stock_order_leaks,
            tonumber(inst.state.ticks) or 0
        )
    )
end

local function dispatch_pgs(inst, key, orig, ...)
    if key == 'Set_Player_Currency' then
        local p, val = ...
        if should_suppress_currency_topup(inst, p, val) then
            return true, nil
        end
        return true, call_orig_if_fn(orig, ...)
    end
    if key == 'Queue_Pre_Battle_Artillery_Event' and (inst.cmd_depth or 0) > 0 then
        return true, call_orig_if_fn(orig, ...)
    end
    if ORDER_LEAK_SET[key] then
        local comp = ...
        observe_pgs_order_call(inst, key, comp)
        return true, call_orig_if_fn(orig, ...)
    end
    return true, nil
end

function M.order_leak_counts(inst)
    local st = type(inst) == 'table' and inst.state or nil
    if type(st) ~= 'table' then
        return 0, 0
    end
    return st.stock_order_leaks or 0, st.stock_order_unresolved or 0
end

function M.should_persist_dispatch(inst, group, key, prev_leaks, prev_unresolved)
    if type(inst) == 'table' and (inst.cmd_depth or 0) > 0 then
        return false
    end
    if group == 'pgs' and ORDER_LEAK_SET[key] then
        local cur_l, cur_u = M.order_leak_counts(inst)
        return cur_l ~= (prev_leaks or 0) or cur_u ~= (prev_unresolved or 0)
    end
    return true
end

local function dispatch_am_init(inst, orig, ...)
    local self_am, gd = ...
    if not bind_live_gameplay_data(inst, gd) then
        return true, call_orig_if_fn(orig, ...)
    end
    inst.ability_mgr = self_am
    inst.state.am_init_suppressed = true
    if type(self_am) == 'table' then
        self_am.GameplayData = gd
        self_am.Player = type(gd) == 'table' and gd.AIPlayer or nil
    end
    return true, nil
end

local function dispatch_pbm_special(inst, key, ...)
    if key == 'Supplement' then
        return true, 0
    end
    if key == 'PurchaseTrenches' then
        inst.state.prebattle_handled = true
        local self_pbm, player, supply, layout = ...
        local ok, res = run_commander(inst, 'on_prebattle', 'on_prebattle', 0, self_pbm, player, supply, layout)
        -- Never fall back to stock PurchaseTrenches on error; emergency mode holds control.
        return true, ok and (tonumber(res) or 0) or 0
    end
    return true, nil
end

local function dispatch_dm_special(inst, key, ...)
    if key == 'AllocateDefenses' then
        inst.state.deploy_handled = true
        local self_dm, trenches = ...
        ensure_defensive_companies(inst, self_dm)
        local ok = run_commander(inst, 'on_deploy', 'on_deploy', 0, trenches)
        if not ok and inst.state.emergency_mode and type(inst.opts.emergency_tick) == 'function' then
            M.run_scoped(inst, inst.opts.emergency_tick, 0.0, 1.0)
        end
        -- Never fall back to stock AllocateDefenses on error; emergency mode deploys our companies.
        return true, nil
    end
    if key == 'SpawnDefenders' then
        return true, {}
    end
    return true, nil
end

local function dispatch_special(inst, group, key, orig, ...)
    if group == 'tgwai' then
        return dispatch_tgwai(inst, key, orig, ...)
    end
    if group == 'pgs' then
        return dispatch_pgs(inst, key, orig, ...)
    end
    if key == 'Init' and (group == 'pbm' or group == 'em' or group == 'dm' or group == 'om') then
        return dispatch_init(inst, group, orig, ...)
    end
    if group == 'am' and key == 'Init' then
        return dispatch_am_init(inst, orig, ...)
    end
    if group == 'pbm' then
        return dispatch_pbm_special(inst, key, ...)
    end
    if group == 'dm' then
        return dispatch_dm_special(inst, key, ...)
    end
    if group == 'rpc' then
        if key == 'LoadGameplayData' then
            return dispatch_load_gameplay_data(inst, orig, ...)
        end
        local data = ...
        run_commander(inst, 'on_rpc:' .. key, 'on_rpc', 0, key, data)
        -- Never fall back to stock RPC handlers in a normal battle.
        return true, nil
    end
    return true, nil
end

-- Entry-point dispatcher invoked by the entry script's zero-upvalue top-level hook functions.
-- Safe when `inst` is nil (e.g. a restored SaveLoad callback firing before hydration binds the slot).
function M.dispatch(inst, group, key, ...)
    if type(inst) ~= 'table' then
        return nil
    end
    local orig = lookup_saved(inst, group, key)
    -- Human took over the seat (late_join): pass human PGServer calls through, keep stock AI silent.
    if inst.state.human_seat_silenced then
        if group == 'pgs' and type(orig) == 'function' then
            return orig(...)
        end
        return nil
    end
    if not is_active(inst) then
        if type(orig) == 'function' then
            return orig(...)
        end
        return nil
    end
    if not (group == 'pgs' and ORDER_LEAK_SET[key]) then
        note_suppressed(inst)
    end
    local _, ret = dispatch_special(inst, group, key, orig, ...)
    return ret
end

-- Dispatch via a runtime slot with pre-captured stock originals fallback when `slot.inst` is nil.
function M.dispatch_slot(slot, originals, group, key, ...)
    local inst = type(slot) == 'table' and slot.inst or nil
    if type(inst) == 'table' then
        return M.dispatch(inst, group, key, ...)
    end
    local orig = lookup_in_bag(originals, group, key)
    if type(orig) == 'function' then
        return orig(...)
    end
    return nil
end

local function defer_missing_wrappers(inst, stage)
    local s = inst.state
    s.install_pending = true
    s.install_failures = (s.install_failures or 0) + 1
    emit_log(
        inst,
        string.format(
            'V2_BC_INSTALL_RETRY stage=%s reason=missing_wrappers attempts=%d',
            trim_str(stage or 'unknown'),
            s.install_failures
        )
    )
    enter_emergency(inst, 'missing_wrappers', stage, 0)
end

local function maybe_retry_install(inst, stage)
    if type(inst) ~= 'table' or not inst.state.install_pending or not is_active(inst) then
        return false
    end
    if install_all_hooks(inst) then
        inst.state.install_pending = false
        save_and_zero_supplements(inst)
        firewall_set(inst, 'block_non_commander')
        emit_log(inst, 'V2_BC_INSTALL_RECOVERED stage=' .. trim_str(stage or 'retry'))
        return true
    end
    inst.state.install_failures = (inst.state.install_failures or 0) + 1
    emit_log(
        inst,
        string.format(
            'V2_BC_INSTALL_RETRY stage=%s reason=missing_wrappers attempts=%d',
            trim_str(stage or 'retry'),
            inst.state.install_failures
        )
    )
    return false
end

local function normalize_opts(opts)
    opts = type(opts) == 'table' and opts or {}
    return {
        enabled = opts.enabled == true,
        preserve_historical_and_tutorial = opts.preserve_historical_and_tutorial ~= false,
        liveness_timeout_s = tonumber(opts.liveness_timeout_s) or DEFAULT_LIVENESS_S,
        overrun_ceiling_ms = tonumber(opts.overrun_ceiling_ms) or DEFAULT_OVERRUN_MS,
        overrun_max_streak = tonumber(opts.overrun_max_streak) or DEFAULT_OVERRUN_STREAK,
        on_log = opts.on_log,
        on_handoff = opts.on_handoff,
        on_bind = opts.on_bind,
        emergency_enabled = opts.emergency_enabled ~= false,
        emergency_tick = opts.emergency_tick,
        on_emergency_enter = opts.on_emergency_enter,
        on_om_init = opts.on_om_init,
        get_player = opts.get_player,
        get_aidata = opts.get_aidata,
        set_order_firewall = opts.set_order_firewall,
        begin_commander_orders = opts.begin_commander_orders,
        end_commander_orders = opts.end_commander_orders,
        wrappers = opts.wrappers,
        originals = type(opts.originals) == 'table' and opts.originals or nil,
        commander = type(opts.commander) == 'table' and opts.commander or nil,
    }
end

function M.new(env, opts)
    local norm_opts = normalize_opts(opts)
    local env_tbl = type(env) == 'table' and env or {}
    local inst = {
        env = env_tbl,
        opts = norm_opts,
        commander = norm_opts.commander,
        state = make_state(norm_opts),
        saved = fresh_saved(),
        originals = norm_opts.originals,
        saved_aidata = {},
        last_synced_global_aidata = env_tbl.AIData,
        saved_em_fn_tbl = nil,
        installed = false,
        in_fallback = false,
        cmd_depth = 0,
    }
    if type(norm_opts.on_bind) == 'function' then
        norm_opts.on_bind(inst)
    end
    if is_active(inst) then
        if not install_all_hooks(inst) then
            defer_missing_wrappers(inst, 'on_init')
        else
            save_and_zero_supplements(inst)
            firewall_set(inst, 'block_non_commander')
            run_commander(inst, 'on_init', 'on_init', 0)
        end
    end
    return inst
end

function M.retry_install(inst, wrappers)
    if type(inst) ~= 'table' then
        return false
    end
    if type(wrappers) == 'table' then
        inst.opts.wrappers = wrappers
    end
    return maybe_retry_install(inst, 'manual_retry')
end

function M.is_active(inst)
    return is_active(inst)
end

function M.is_emergency(inst)
    return type(inst) == 'table' and is_active(inst) and inst.state.emergency_mode == true
end

function M.check_human_seat(inst)
    if not is_active(inst) then
        return false
    end
    if is_seat_human(inst) then
        silence_for_human_seat(inst)
        return true
    end
    return false
end

function M.battle_start(inst, now_s)
    if not is_active(inst) or M.check_human_seat(inst) then
        return false
    end
    maybe_retry_install(inst, 'battle_start')
    local dm = inst.defense_mgr or inst.env.DefenseManager
    local om = inst.offense_mgr or inst.env.OffenseManager
    if type(dm) == 'table' then
        stop_stock_timer(inst, dm.UpdateTimer)
    end
    if type(om) == 'table' then
        stop_stock_timer(inst, om.UpdateTimer)
    end
    inst.state.battle_started = true
    inst.state.last_valid_order_t = tonumber(now_s) or 0
    inst.state.idle_threat_since_t = -1
    firewall_set(inst, 'block_non_commander')
    emit_order_leak_status(inst, 'battle_start', inst.installed and 1 or 0)
    run_commander(inst, 'on_battle_start', 'on_battle_start', now_s)
    return is_active(inst)
end

-- Overrun = do less per tick (throttle/shed work), NEVER hand back to stock AI.
local function check_overrun_guard(inst, act)
    local ms = tonumber(act.tick_ms)
    if ms ~= nil and ms > (inst.state.overrun_ceiling_ms or DEFAULT_OVERRUN_MS) then
        inst.state.overrun_streak = (inst.state.overrun_streak or 0) + 1
        if inst.state.overrun_streak >= (inst.state.overrun_max_streak or DEFAULT_OVERRUN_STREAK) then
            local streak = inst.state.overrun_streak
            inst.state.overrun_streak = 0
            inst.state.overrun_throttles = (inst.state.overrun_throttles or 0) + 1
            inst.state.throttle_skip_ticks = 1
            emit_log(
                inst,
                string.format(
                    'V2_BC_OVERRUN_THROTTLE streak=%d throttles=%d skip=1',
                    streak,
                    inst.state.overrun_throttles
                )
            )
        end
    else
        inst.state.overrun_streak = 0
    end
    return true
end

local function maybe_emit_tick_leak_status(inst)
    local ticks = inst.state.ticks or 0
    if ticks == 1 or (ticks % ORDER_LEAK_STATUS_PERIOD) == 0 then
        emit_order_leak_status(inst, 'tick', inst.installed and 1 or 0)
    end
end

local function step_emergency_tick(inst, t, dt)
    if type(inst.opts.emergency_tick) ~= 'function' then
        emit_log(inst, string.format('V2_BC_EMERGENCY_FAULT stage=emergency_tick reason=missing_cb t=%.1f', t))
        return true, { action = 'EMERGENCY_HOLD', issued = 0, planned_wait = true }
    end
    local ok, res = M.run_scoped(inst, inst.opts.emergency_tick, t, dt)
    if not ok then
        emit_log(
            inst,
            string.format('V2_BC_EMERGENCY_FAULT stage=emergency_tick reason=%s t=%.1f', trim_str(res), t)
        )
        return true, { action = 'EMERGENCY_HOLD', issued = 0, planned_wait = true }
    end
    if type(res) == 'table' and res.all_parts_disabled == true then
        emit_log(
            inst,
            string.format('V2_BC_EMERGENCY_FAULT stage=emergency_tick reason=all_parts_disabled t=%.1f', t)
        )
        return true, { action = 'EMERGENCY_HOLD', issued = 0, planned_wait = true }
    end
    return true, res
end

local function try_emergency_recovery(inst, t, dt)
    local s = inst.state
    if s.install_pending or not s.battle_started then
        return false, nil
    end
    local retry_at = tonumber(s.emergency_retry_at_t) or -1
    if retry_at < 0 or t < retry_at then
        return false, nil
    end
    local ok, res = run_commander(inst, 'on_tick', 'on_tick', t, dt, true)
    if ok and not s.human_seat_silenced then
        s.emergency_mode = false
        s.emergency_recoveries = (s.emergency_recoveries or 0) + 1
        s.emergency_backoff_step = 0
        s.emergency_retry_at_t = -1
        s.idle_threat_since_t = -1
        emit_log(
            inst,
            string.format('V2_BC_EMERGENCY_RECOVERED t=%.1f recoveries=%d', t, s.emergency_recoveries)
        )
        return true, res
    end
    return false, nil
end

local function run_tick_step(inst, t, dt)
    maybe_retry_install(inst, 'tick')
    if (inst.state.throttle_skip_ticks or 0) > 0 then
        inst.state.throttle_skip_ticks = inst.state.throttle_skip_ticks - 1
        return true, { action = 'OVERRUN_THROTTLE_SKIP', issued = 0, planned_wait = true }
    end
    if inst.state.emergency_mode == true then
        local recovered, rec_res = try_emergency_recovery(inst, t, dt)
        if recovered then
            return true, rec_res
        end
        return step_emergency_tick(inst, t, dt)
    end
    local ok, res = run_commander(inst, 'on_tick', 'on_tick', t, dt, inst.state.needs_rebuild)
    inst.state.needs_rebuild = false
    if not ok and inst.state.emergency_mode == true then
        return step_emergency_tick(inst, t, dt)
    end
    return ok, res
end

local function check_liveness_watchdog(inst, act, t)
    if act.issued_valid_order then
        inst.state.last_valid_order_t = t
        inst.state.idle_threat_since_t = -1
        return true
    end
    if act.planned_wait == true then
        inst.state.idle_threat_since_t = -1
        return true
    end
    if act.has_idle_or_threat then
        if inst.state.idle_threat_since_t < 0 then
            inst.state.idle_threat_since_t = t
        elseif (t - inst.state.idle_threat_since_t) >= inst.state.liveness_timeout_s then
            local idle_s = math.floor(t - inst.state.idle_threat_since_t + 0.5)
            enter_emergency(inst, 'idle_' .. tostring(idle_s) .. 's', 'liveness_watchdog', t)
            return true
        end
    else
        inst.state.idle_threat_since_t = -1
    end
    return true
end

-- Runs one commander tick and enforces the overrun throttle and silent-failure emergency guard.
function M.tick(inst, now_s, dt, activity)
    if not is_active(inst) or M.check_human_seat(inst) then
        return false
    end
    local t = tonumber(now_s) or 0
    inst.state.ticks = (inst.state.ticks or 0) + 1
    local ok, res = run_tick_step(inst, t, dt)
    if not ok then
        return is_active(inst)
    end
    maybe_emit_tick_leak_status(inst)
    local act = type(activity) == 'table' and activity or (type(res) == 'table' and res or {})
    check_overrun_guard(inst, act)
    return check_liveness_watchdog(inst, act, t)
end

function M.rollback(inst, reason, stage, now_s)
    rollback(inst, reason or 'manual_rollback', stage or 'manual', now_s)
end

local function export_emergency_fields(out, s)
    out.human_seat_silenced = s.human_seat_silenced == true
    out.install_pending = s.install_pending == true
    out.install_failures = tonumber(s.install_failures) or 0
    out.emergency_mode = s.emergency_mode == true
    out.emergency_reason = trim_str(s.emergency_reason)
    out.emergency_stage = trim_str(s.emergency_stage)
    out.emergency_entered_t = tonumber(s.emergency_entered_t) or -1
    out.emergency_retry_at_t = tonumber(s.emergency_retry_at_t) or -1
    out.emergency_entries = tonumber(s.emergency_entries) or 0
    out.emergency_recoveries = tonumber(s.emergency_recoveries) or 0
    out.emergency_backoff_step = tonumber(s.emergency_backoff_step) or 0
    out.overrun_throttles = tonumber(s.overrun_throttles) or 0
    out.throttle_skip_ticks = tonumber(s.throttle_skip_ticks) or 0
end

-- SaveLoad-safe plain-table export (no functions, no metatables, short strings <= 240 B).
function M.export_state(inst)
    local s = inst.state
    local out = {
        enabled = s.enabled == true,
        rolled_back = s.rolled_back == true,
        fallback_reason = trim_str(s.fallback_reason),
        fallback_stage = trim_str(s.fallback_stage),
        side_matched = s.side_matched == true,
        is_normal_battle = s.is_normal_battle == true,
        battle_started = s.battle_started == true,
        ticks = tonumber(s.ticks) or 0,
        stock_suppressed_calls = tonumber(s.stock_suppressed_calls) or 0,
        stock_order_leaks = tonumber(s.stock_order_leaks) or 0,
        stock_order_unresolved = tonumber(s.stock_order_unresolved) or 0,
        order_leak_wrapped = tonumber(s.order_leak_wrapped) or 0,
        am_init_suppressed = s.am_init_suppressed == true,
        prebattle_handled = s.prebattle_handled == true,
        deploy_handled = s.deploy_handled == true,
        last_valid_order_t = tonumber(s.last_valid_order_t) or 0,
        idle_threat_since_t = tonumber(s.idle_threat_since_t) or -1,
        liveness_timeout_s = tonumber(s.liveness_timeout_s) or DEFAULT_LIVENESS_S,
        overrun_streak = tonumber(s.overrun_streak) or 0,
        overrun_ceiling_ms = tonumber(s.overrun_ceiling_ms) or DEFAULT_OVERRUN_MS,
        overrun_max_streak = tonumber(s.overrun_max_streak) or DEFAULT_OVERRUN_STREAK,
    }
    export_emergency_fields(out, s)
    return out
end

local function hydrate_emergency_counters(s, saved)
    s.overrun_throttles = tonumber(saved.overrun_throttles) or 0
    s.throttle_skip_ticks = tonumber(saved.throttle_skip_ticks) or 0
    s.install_failures = tonumber(saved.install_failures) or 0
    s.emergency_entered_t = tonumber(saved.emergency_entered_t) or -1
    s.emergency_retry_at_t = tonumber(saved.emergency_retry_at_t) or -1
    s.emergency_entries = tonumber(saved.emergency_entries) or 0
    s.emergency_recoveries = tonumber(saved.emergency_recoveries) or 0
    s.emergency_backoff_step = tonumber(saved.emergency_backoff_step) or 0
end

local function hydrate_counters(s, saved, opts)
    s.ticks = tonumber(saved.ticks) or 0
    s.stock_suppressed_calls = tonumber(saved.stock_suppressed_calls) or 0
    s.stock_order_leaks = tonumber(saved.stock_order_leaks) or 0
    s.stock_order_unresolved = tonumber(saved.stock_order_unresolved) or 0
    s.order_leak_wrapped = tonumber(saved.order_leak_wrapped) or 0
    s.last_valid_order_t = tonumber(saved.last_valid_order_t) or 0
    s.idle_threat_since_t = tonumber(saved.idle_threat_since_t) or -1
    s.liveness_timeout_s = tonumber(saved.liveness_timeout_s) or opts.liveness_timeout_s
    s.overrun_streak = tonumber(saved.overrun_streak) or 0
    s.overrun_ceiling_ms = tonumber(saved.overrun_ceiling_ms) or opts.overrun_ceiling_ms
    s.overrun_max_streak = tonumber(saved.overrun_max_streak) or opts.overrun_max_streak
    hydrate_emergency_counters(s, saved)
end

function M.hydrate_state(inst, saved)
    if type(saved) ~= 'table' then
        return false
    end
    local s = make_state(inst.opts)
    s.enabled = saved.enabled == true
    s.rolled_back = saved.rolled_back == true
    s.human_seat_silenced = saved.human_seat_silenced == true
    s.install_pending = saved.install_pending == true
    s.fallback_reason = trim_str(saved.fallback_reason)
    s.fallback_stage = trim_str(saved.fallback_stage)
    s.emergency_mode = saved.emergency_mode == true
    s.emergency_reason = trim_str(saved.emergency_reason)
    s.emergency_stage = trim_str(saved.emergency_stage)
    s.side_matched = saved.side_matched ~= false
    s.is_normal_battle = saved.is_normal_battle ~= false
    s.battle_started = saved.battle_started == true
    s.am_init_suppressed = saved.am_init_suppressed == true
    s.prebattle_handled = saved.prebattle_handled == true
    s.deploy_handled = saved.deploy_handled == true
    hydrate_counters(s, saved, inst.opts)
    s.needs_rebuild = true
    inst.state = s
    if is_active(inst) or s.human_seat_silenced then
        if not install_all_hooks(inst) then
            if not s.human_seat_silenced then
                defer_missing_wrappers(inst, 'hydrate')
            end
        elseif not s.human_seat_silenced then
            s.install_pending = false
            save_and_zero_supplements(inst)
            firewall_set(inst, 'block_non_commander')
        else
            firewall_set(inst, 'off')
        end
    else
        if inst.installed then
            restore_all_hooks(inst)
        end
        firewall_set(inst, 'off')
    end
    return true
end

return M
