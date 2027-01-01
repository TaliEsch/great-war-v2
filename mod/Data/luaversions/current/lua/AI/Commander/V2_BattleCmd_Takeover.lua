-- Pure `stds.v2` battle takeover layer for the new Battle Commander.
-- Silences all 13 stock tactical Lua AI parts on normal battles, preserves Historical Battles
-- and Tutorials 100% stock, enforces fair Supply, supports mid-battle Save/Load state export,
-- and falls back cleanly to the base game AI on ANY runtime error OR silent-failure timeout.

local M = {}

local MAX_SAVE_STR = 240

local SUPPLEMENT_KEYS = {
    'Currency_CampaignMinimumSupplement',
    'Currency_TrenchPurchaseMinimumSupplement',
    'Currency_SpurPurchaseMinimumSupplement',
    'Currency_CommunicationsTrenchPurchaseMinimumSupplement',
}

local DEFENSE_METHODS = {
    'Init',
    'AllocateDefenses',
    'SpawnDefenders',
    'SendDefenders',
    'AllocateTrenches',
    'AdjustDefenses',
}

local OFFENSE_METHODS = {
    'Init',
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

local ABILITY_METHODS = { 'RequestArtillery', 'FireArtillery', 'LaunchAirMission', 'AdjustBalloons' }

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
}

local function trim_str(val)
    local s = tostring(val or '')
    if #s > MAX_SAVE_STR then
        return string.sub(s, 1, MAX_SAVE_STR)
    end
    return s
end

local function make_state(enabled, liveness_timeout_s)
    return {
        enabled = enabled == true,
        rolled_back = false,
        fallback_reason = '',
        fallback_stage = '',
        side_matched = true,
        is_normal_battle = true,
        battle_started = false,
        needs_rebuild = false,
        ticks = 0,
        stock_suppressed_calls = 0,
        prebattle_handled = false,
        deploy_handled = false,
        last_valid_order_t = 0,
        idle_threat_since_t = -1,
        liveness_timeout_s = tonumber(liveness_timeout_s) or 20.0,
        overrun_streak = 0,
        overrun_ceiling_ms = 8.0,
        overrun_max_streak = 3,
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
    if gd.HumanPlayer ~= nil and type(pgg) == 'table' and type(pgg.Is_Object_In_State) == 'function' then
        local ok_t, in_tut = pcall(pgg.Is_Object_In_State, gd.HumanPlayer, 'TutorialAIModifier')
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
    if not s.enabled or s.rolled_back or inst.in_fallback then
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

local function save_and_zero_supplements(inst)
    local gd = inst.env.AIData
    if type(gd) ~= 'table' then
        return
    end
    for i = 1, #SUPPLEMENT_KEYS do
        local k = SUPPLEMENT_KEYS[i]
        if inst.saved_aidata[k] == nil then
            inst.saved_aidata[k] = gd[k]
        end
        gd[k] = 0
    end
end

local function restore_table_methods(tbl, saved)
    if type(tbl) ~= 'table' then
        return
    end
    for k, fn in pairs(saved) do
        tbl[k] = fn
    end
end

local function restore_all_hooks(inst)
    local env = inst.env
    restore_table_methods(env.PreBattleManager, inst.saved.pbm)
    restore_table_methods(env.DefenseManager, inst.saved.dm)
    restore_table_methods(env.OffenseManager, inst.saved.om)
    restore_table_methods(env.AbilityManager, inst.saved.am)
    restore_table_methods(env.EventManager, inst.saved.em)
    restore_table_methods(inst.saved_em_fn_tbl, inst.saved.em_fns)
    restore_table_methods(env.TrenchManager, inst.saved.tm)
    restore_table_methods(env.rpc_table, inst.saved.rpcs)
    for i = 1, #inst.saved.cb do
        local entry = inst.saved.cb[i]
        entry.tbl[entry.key] = entry.fn
    end
    if type(env.AIData) == 'table' then
        for k, v in pairs(inst.saved_aidata) do
            env.AIData[k] = v
        end
    end
    inst.saved_aidata = {}
    inst.saved = { pbm = {}, dm = {}, om = {}, am = {}, em = {}, em_fns = {}, tm = {}, rpcs = {}, cb = {} }
    inst.installed = false
end

local function handoff_live_state(inst)
    local dm = inst.env.DefenseManager
    local om = inst.env.OffenseManager
    if type(dm) == 'table' and type(dm.UpdateTimer) == 'table' and type(dm.UpdateTimer.Start) == 'function' then
        pcall(dm.UpdateTimer.Start, dm.UpdateTimer)
    end
    if type(om) == 'table' and type(om.UpdateTimer) == 'function' then
        pcall(om.UpdateTimer, om)
    elseif
        type(om) == 'table'
        and type(om.UpdateTimer) == 'table'
        and type(om.UpdateTimer.Start) == 'function'
    then
        pcall(om.UpdateTimer.Start, om.UpdateTimer)
    end
    if type(inst.opts.on_handoff) == 'function' then
        pcall(inst.opts.on_handoff, inst.env)
    end
end

local function firewall_set(inst, mode)
    local eng = inst.env.V2Engine
    if type(eng) == 'table' and type(eng.AI) == 'table' and type(eng.AI.Set_Order_Firewall) == 'function' then
        local gd = inst.env.AIData
        local pid = type(gd) == 'table' and gd.AIPlayerID or nil
        if pid ~= nil then
            pcall(eng.AI.Set_Order_Firewall, pid, mode)
        end
    end
end

local function rollback(inst, reason, stage, skip_handoff)
    local s = inst.state
    if s.rolled_back then
        return
    end
    inst.in_fallback = true
    s.rolled_back = true
    s.fallback_reason = trim_str(reason or 'error')
    s.fallback_stage = trim_str(stage or 'unknown')
    emit_stop(inst, s.fallback_stage, s.fallback_reason)
    firewall_set(inst, 'off')
    restore_all_hooks(inst)
    if not skip_handoff then
        handoff_live_state(inst)
    end
    if type(inst.commander) == 'table' and type(inst.commander.on_fallback) == 'function' then
        pcall(inst.commander.on_fallback, s.fallback_reason, s.fallback_stage)
    end
    inst.in_fallback = false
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
            rollback(inst, reason or 'voluntary_fallback', stage or 'commander', false)
        end,
        log = function(msg)
            emit_log(inst, msg)
        end,
    }
end

local function run_commander(inst, stage, method, now_s, a1, a2, a3)
    local cmd = inst.commander
    if type(cmd) ~= 'table' or type(cmd[method]) ~= 'function' then
        return true, nil
    end
    local ctx = build_ctx(inst, now_s)
    local ok, res = pcall(cmd[method], ctx, a1, a2, a3)
    if not ok then
        rollback(inst, res, stage, stage == 'on_deploy')
        return false, res
    end
    return true, res
end

local function wrap_method(tbl, saved, key, fn)
    if type(tbl) == 'table' and type(tbl[key]) == 'function' then
        saved[key] = tbl[key]
        tbl[key] = fn
    end
end

local function silence_list(inst, tbl, saved, keys)
    if type(tbl) ~= 'table' then
        return
    end
    for i = 1, #keys do
        local key = keys[i]
        if type(tbl[key]) == 'function' then
            local orig = tbl[key]
            saved[key] = orig
            tbl[key] = function(...)
                if is_active(inst) then
                    note_suppressed(inst)
                    return nil
                end
                return orig(...)
            end
        end
    end
end

local function wrap_cb_field(inst, tbl, key)
    if type(tbl) ~= 'table' or type(tbl[key]) ~= 'function' then
        return
    end
    local orig = tbl[key]
    inst.saved.cb[#inst.saved.cb + 1] = { tbl = tbl, key = key, fn = orig }
    tbl[key] = function(...)
        if is_active(inst) then
            note_suppressed(inst)
            return nil
        end
        return orig(...)
    end
end

local function install_cb_hooks(inst)
    local cb = inst.env.CompanyBehaviors
    if type(cb) ~= 'table' then
        return
    end
    local getters = {
        { 'GetCaptureCP', 'STATE_IDLE', 'ENTER' },
        { 'GetEngageCombat', 'STATE_IDLE', 'ENTER' },
        { 'GetControlArea', 'STATE_IDLE', 'ENTER' },
        { 'GetArtilleryTargeting', 'STATE_IDLE', 'ENTER' },
        { 'GetCallForHelpListen', nil, 'HelpTimer' },
    }
    for i = 1, #getters do
        local spec = getters[i]
        if type(cb[spec[1]]) == 'function' then
            local ok, tbl = pcall(cb[spec[1]])
            if ok and type(tbl) == 'table' then
                local target = spec[2] and tbl[spec[2]] or tbl
                wrap_cb_field(inst, target, spec[3])
            end
        end
    end
end

local function install_prebattle_and_deploy(inst)
    local pbm = inst.env.PreBattleManager
    if type(pbm) == 'table' then
        local orig_init = pbm.Init
        wrap_method(pbm, inst.saved.pbm, 'Init', function(self, ...)
            if is_active(inst) then
                note_suppressed(inst)
                save_and_zero_supplements(inst)
                return nil
            end
            return orig_init(self, ...)
        end)
        local orig_buy = pbm.PurchaseTrenches
        wrap_method(pbm, inst.saved.pbm, 'PurchaseTrenches', function(self, player, supply, layout)
            if is_active(inst) then
                note_suppressed(inst)
                inst.state.prebattle_handled = true
                local ok = run_commander(inst, 'on_prebattle', 'on_prebattle', 0, player, supply, layout)
                if not ok then
                    return orig_buy(self, player, supply, layout)
                end
                return nil
            end
            return orig_buy(self, player, supply, layout)
        end)
        local orig_sup = pbm.Supplement
        wrap_method(pbm, inst.saved.pbm, 'Supplement', function(self, ...)
            if is_active(inst) then
                note_suppressed(inst)
                return 0
            end
            return orig_sup(self, ...)
        end)
    end
    local dm = inst.env.DefenseManager
    if type(dm) == 'table' and type(dm.AllocateDefenses) == 'function' then
        local orig_alloc = dm.AllocateDefenses
        inst.saved.dm.AllocateDefenses = orig_alloc
        dm.AllocateDefenses = function(self, trenches)
            if is_active(inst) then
                note_suppressed(inst)
                inst.state.deploy_handled = true
                local ok = run_commander(inst, 'on_deploy', 'on_deploy', 0, trenches)
                if not ok then
                    local res = orig_alloc(self, trenches)
                    handoff_live_state(inst)
                    return res
                end
                return nil
            end
            return orig_alloc(self, trenches)
        end
    end
end

local function install_all_hooks(inst)
    if inst.installed then
        return
    end
    local env = inst.env
    silence_list(inst, env.DefenseManager, inst.saved.dm, DEFENSE_METHODS)
    silence_list(inst, env.OffenseManager, inst.saved.om, OFFENSE_METHODS)
    silence_list(inst, env.AbilityManager, inst.saved.am, ABILITY_METHODS)
    silence_list(inst, env.EventManager, inst.saved.em, { 'Init' })
    if type(env.EventManager) == 'table' and type(env.EventManager.EventFunctions) == 'table' then
        inst.saved_em_fn_tbl = env.EventManager.EventFunctions
        silence_list(inst, inst.saved_em_fn_tbl, inst.saved.em_fns, EVENT_FN_METHODS)
    end
    silence_list(inst, env.TrenchManager, inst.saved.tm, { 'EnterTrench' })
    if type(env.rpc_table) == 'table' then
        for i = 1, #RPC_NAMES do
            local name = RPC_NAMES[i]
            if type(env.rpc_table[name]) == 'function' then
                local orig = env.rpc_table[name]
                inst.saved.rpcs[name] = orig
                env.rpc_table[name] = function(data)
                    if is_active(inst) then
                        note_suppressed(inst)
                        run_commander(inst, 'on_rpc:' .. name, 'on_rpc', 0, name, data)
                        return nil
                    end
                    return orig(data)
                end
            end
        end
    end
    install_prebattle_and_deploy(inst)
    install_cb_hooks(inst)
    inst.installed = true
end

function M.new(env, opts)
    opts = type(opts) == 'table' and opts or {}
    local inst = {
        env = type(env) == 'table' and env or {},
        opts = {
            enabled = opts.enabled == true,
            preserve_historical_and_tutorial = opts.preserve_historical_and_tutorial ~= false,
            liveness_timeout_s = tonumber(opts.liveness_timeout_s) or 20.0,
            overrun_ceiling_ms = tonumber(opts.overrun_ceiling_ms) or 8.0,
            overrun_max_streak = tonumber(opts.overrun_max_streak) or 3,
            on_log = opts.on_log,
            on_handoff = opts.on_handoff,
        },
        commander = type(opts.commander) == 'table' and opts.commander or nil,
        state = make_state(opts.enabled == true, opts.liveness_timeout_s),
        saved = { pbm = {}, dm = {}, om = {}, am = {}, em = {}, em_fns = {}, tm = {}, rpcs = {}, cb = {} },
        saved_aidata = {},
        saved_em_fn_tbl = nil,
        installed = false,
        in_fallback = false,
    }
    inst.state.overrun_ceiling_ms = inst.opts.overrun_ceiling_ms
    inst.state.overrun_max_streak = inst.opts.overrun_max_streak
    if inst.opts.enabled then
        install_all_hooks(inst)
        if is_active(inst) then
            save_and_zero_supplements(inst)
            firewall_set(inst, 'block_non_commander')
            run_commander(inst, 'on_init', 'on_init', 0)
        end
    end
    return inst
end

function M.is_active(inst)
    return is_active(inst)
end

function M.battle_start(inst, now_s)
    if not is_active(inst) then
        return false
    end
    inst.state.battle_started = true
    inst.state.last_valid_order_t = tonumber(now_s) or 0
    inst.state.idle_threat_since_t = -1
    return run_commander(inst, 'on_battle_start', 'on_battle_start', now_s)
end

local function check_overrun_guard(inst, act)
    local ms = tonumber(act.tick_ms)
    if ms ~= nil and ms > (inst.state.overrun_ceiling_ms or 8.0) then
        inst.state.overrun_streak = (inst.state.overrun_streak or 0) + 1
        if inst.state.overrun_streak >= (inst.state.overrun_max_streak or 3) then
            rollback(inst, 'overrun_' .. tostring(inst.state.overrun_streak) .. 'x', 'overrun_guard', false)
            return false
        end
    else
        inst.state.overrun_streak = 0
    end
    return true
end

-- Runs one commander tick and enforces the overrun guard and silent-failure liveness watchdog.
-- `activity` optional table: { has_idle_or_threat = bool, issued_valid_order = bool, tick_ms = number }.
function M.tick(inst, now_s, dt, activity)
    if not is_active(inst) then
        return false
    end
    local t = tonumber(now_s) or 0
    inst.state.ticks = (inst.state.ticks or 0) + 1
    local ok, res = run_commander(inst, 'on_tick', 'on_tick', t, dt, inst.state.needs_rebuild)
    inst.state.needs_rebuild = false
    if not ok then
        return false
    end
    local act = type(activity) == 'table' and activity or (type(res) == 'table' and res or {})
    if not check_overrun_guard(inst, act) then
        return false
    end
    if act.issued_valid_order then
        inst.state.last_valid_order_t = t
        inst.state.idle_threat_since_t = -1
        return true
    end
    if act.has_idle_or_threat then
        if inst.state.idle_threat_since_t < 0 then
            inst.state.idle_threat_since_t = t
        elseif (t - inst.state.idle_threat_since_t) >= inst.state.liveness_timeout_s then
            local idle_s = math.floor(t - inst.state.idle_threat_since_t + 0.5)
            rollback(inst, 'idle_' .. tostring(idle_s) .. 's', 'liveness_watchdog', false)
            return false
        end
    else
        inst.state.idle_threat_since_t = -1
    end
    return true
end

function M.rollback(inst, reason, stage)
    rollback(inst, reason or 'manual_rollback', stage or 'manual', false)
end

-- SaveLoad-safe plain-table export (no functions, no metatables, short strings <= 240 B).
function M.export_state(inst)
    local s = inst.state
    return {
        enabled = s.enabled == true,
        rolled_back = s.rolled_back == true,
        fallback_reason = trim_str(s.fallback_reason),
        fallback_stage = trim_str(s.fallback_stage),
        side_matched = s.side_matched == true,
        is_normal_battle = s.is_normal_battle == true,
        battle_started = s.battle_started == true,
        ticks = tonumber(s.ticks) or 0,
        stock_suppressed_calls = tonumber(s.stock_suppressed_calls) or 0,
        prebattle_handled = s.prebattle_handled == true,
        deploy_handled = s.deploy_handled == true,
        last_valid_order_t = tonumber(s.last_valid_order_t) or 0,
        idle_threat_since_t = tonumber(s.idle_threat_since_t) or -1,
        liveness_timeout_s = tonumber(s.liveness_timeout_s) or 45.0,
    }
end

function M.hydrate_state(inst, saved)
    if type(saved) ~= 'table' then
        return false
    end
    local s = make_state(saved.enabled == true, saved.liveness_timeout_s)
    s.rolled_back = saved.rolled_back == true
    s.fallback_reason = trim_str(saved.fallback_reason)
    s.fallback_stage = trim_str(saved.fallback_stage)
    s.side_matched = saved.side_matched ~= false
    s.is_normal_battle = saved.is_normal_battle ~= false
    s.battle_started = saved.battle_started == true
    s.ticks = tonumber(saved.ticks) or 0
    s.stock_suppressed_calls = tonumber(saved.stock_suppressed_calls) or 0
    s.prebattle_handled = saved.prebattle_handled == true
    s.deploy_handled = saved.deploy_handled == true
    s.last_valid_order_t = tonumber(saved.last_valid_order_t) or 0
    s.idle_threat_since_t = tonumber(saved.idle_threat_since_t) or -1
    s.needs_rebuild = true
    inst.state = s
    if s.enabled and not s.rolled_back then
        install_all_hooks(inst)
    end
    return true
end

return M
