-- TEST-only Stage 1 witness: forces ELASTIC_COUNTERPUNCHER in defence mode and lowers
-- decision thresholds (never fabricating perception readings) so ordinary forward contact
-- trips the real V2/Core yield-ground decision, and emits paired require/_ack receipts.
local M = {}

local function supplements_zero(gd)
    return type(gd) == 'table'
        and gd.Currency_CampaignMinimumSupplement == 0
        and gd.Currency_SpurPurchaseMinimumSupplement == 0
        and gd.Currency_TrenchPurchaseMinimumSupplement == 0
        and gd.Currency_CommunicationsTrenchPurchaseMinimumSupplement == 0
end

local function emit_pair(emit, emitted, name)
    if emitted[name] then
        return true
    end
    local ok, ack = pcall(emit, 'AI.V2_TEST_' .. name)
    if ok and ack == true then
        emitted[name] = true
        return true
    end
    return false
end

local function bit(flag)
    return flag and 1 or 0
end

local function format_lines(snap, st)
    local line1 = string.format(
        'AI1 T%d %s p=%.2f w=%.2f',
        st.live_ticks or 0,
        st.last_action or 'NONE',
        st.last_pressure or 0,
        st.last_willingness or 0
    )
    local probe = type(snap.hp_probe) == 'table' and snap.hp_probe or nil
    local sample_str = probe and (tostring(probe.id or 0) .. ':' .. tostring(probe.hp)) or 'none'
    local line2 = string.format(
        'r=%d fc=%d l=%.2f bf=%.2f tk=%d ct=%d ar=%d ap=%d sh=%s ds=%d',
        snap.reserves or 0,
        snap.field_count or 0,
        snap.losses_per_min or 0,
        snap.bleeding_elsewhere or 0,
        bit(snap.tank_threat),
        bit(snap.forward_contested),
        bit(snap.arty_ready),
        bit(st.arty_prep_done),
        sample_str,
        snap.dmg_sig_hits or 0
    )
    return line1, line2
end

local function write_telemetry(server, snap, st)
    local line1, line2 = format_lines(snap, st)
    if type(server) == 'table' and type(server.Console_Log) == 'function' then
        pcall(server.Console_Log, line1 .. ' ' .. line2)
    end
end

local function emit_quiet_holds(emit, emitted, ticks)
    emit_pair(emit, emitted, 'hold_quiet')
    if ticks >= 10 then
        emit_pair(emit, emitted, 'hold_20s')
    end
    if ticks >= 20 then
        emit_pair(emit, emitted, 'hold_40s')
    end
    if ticks >= 28 then
        emit_pair(emit, emitted, 'hold_56s')
    end
end

local TICK_MARKS = {
    { 10, 'tick_20s', 't020' },
    { 20, 'tick_40s', 't040' },
    { 30, 'tick_60s', 't060' },
    { 40, 'tick_80s', 't080' },
    { 50, 'tick_100s', 't100' },
    { 60, 'tick_120s', 't120' },
    { 70, 'tick_140s', 't140' },
    { 80, 'tick_160s', 't160' },
    { 90, 'tick_180s', 't180' },
    { 100, 'tick_200s', 't200' },
    { 110, 'tick_220s', 't220' },
    { 120, 'tick_240s', 't240' },
    { 130, 'tick_260s', 't260' },
    { 140, 'tick_280s', 't280' },
    { 150, 'tick_300s', 't300' },
}

local ACTION_RECEIPTS = {
    HOLD = 'act_hold',
    HOLD_NO_REAR = 'act_hold',
    STOP_FEEDING = 'act_stop_feed',
    YIELD_TO_NEXT_LINE = 'act_yield',
    HOLD_REAR_KILLBOX = 'act_killbox',
    COUNTERATTACK = 'act_retake',
}

local function pressure_band(pressure)
    if pressure >= 0.60 then
        return 'p60'
    elseif pressure >= 0.40 then
        return 'p40'
    elseif pressure > 0 then
        return 'p20'
    end
    return 'p00'
end

local function emit_reading_bands(emit, emitted, snap, st)
    emit_pair(emit, emitted, 'read_' .. pressure_band(st.last_pressure or 0))
    local reserves = snap.reserves or 0
    if reserves <= 2 then
        emit_pair(emit, emitted, 'read_r_low')
    elseif reserves < 6 then
        emit_pair(emit, emitted, 'read_r_mid')
    else
        emit_pair(emit, emitted, 'read_r_high')
    end
    emit_pair(emit, emitted, (snap.losses_per_min or 0) > 0 and 'read_l1' or 'read_l0')
    local act_tag = ACTION_RECEIPTS[st.last_action]
    if act_tag then
        emit_pair(emit, emitted, act_tag)
    end
end

local function count_band(n, prefix)
    if (n or 0) >= 4 then
        return prefix .. '4'
    elseif (n or 0) >= 1 then
        return prefix .. '1'
    end
    return prefix .. '0'
end

local function emit_tick_snapshot(emit, emitted, prefix, snap, st)
    emit_pair(emit, emitted, snap.has_can_see == true and 'in_see_y' or 'in_see_n')
    emit_pair(emit, emitted, prefix .. '_' .. pressure_band(st.last_pressure or 0))
    emit_pair(emit, emitted, prefix .. '_' .. ((snap.losses_per_min or 0) > 0 and 'l1' or 'l0'))
    emit_pair(emit, emitted, prefix .. '_' .. count_band(snap.visible_enemies, 'e'))
    emit_pair(emit, emitted, prefix .. '_' .. count_band(snap.field_count, 'c'))
    if snap.tank_threat == true then
        emit_pair(emit, emitted, prefix .. '_tank')
    end
    if snap.forward_contested == true then
        emit_pair(emit, emitted, prefix .. '_contest')
    end
    if (snap.bleeding_elsewhere or 0) > 0 then
        emit_pair(emit, emitted, 'in_bleed_far')
        emit_pair(emit, emitted, prefix .. '_bf1')
    end
end

local function emit_periodic_ticks(emit, emitted, snap, st)
    local ticks = st.live_ticks or 0
    for i = 1, #TICK_MARKS do
        local mark = TICK_MARKS[i]
        if ticks >= mark[1] and not emitted[mark[2]] then
            emit_pair(emit, emitted, mark[2])
            emit_tick_snapshot(emit, emitted, mark[3], snap, st)
            emit_reading_bands(emit, emitted, snap, st)
        end
    end
end

local function emit_yield_readings(emit, emitted, snap, st)
    emit_reading_bands(emit, emitted, snap, st)
    if (snap.losses_per_min or 0) > 0 then
        emit_pair(emit, emitted, 'trigger_losses')
    end
    if snap.tank_threat == true then
        emit_pair(emit, emitted, 'trigger_tank')
    end
    if snap.forward_contested == true then
        emit_pair(emit, emitted, 'trigger_contest')
    end
end

local function emit_health_diagnostics(emit, emitted, snap)
    local probe = type(snap.hp_probe) == 'table' and snap.hp_probe or nil
    if probe and type(probe.kind) == 'string' then
        emit_pair(emit, emitted, 'hp_' .. probe.kind)
        if probe.dropped == true then
            emit_pair(emit, emitted, 'hp_drop')
        end
    end
    if (snap.dmg_sig_hits or 0) > 0 then
        emit_pair(emit, emitted, 'dmg_sig')
    end
end

local function emit_contact_signals(emit, emitted, snap, st)
    emit_health_diagnostics(emit, emitted, snap)
    if (snap.bleeding_elsewhere or 0) > 0 then
        emit_pair(emit, emitted, 'in_bleed_far')
    end
    if snap.has_unknown_role == true then
        emit_pair(emit, emitted, 'in_role_unknown')
    end
    local has_signal = (st.last_pressure or 0) > 0
        or (snap.losses_per_min or 0) > 0
        or snap.tank_threat == true
        or snap.forward_contested == true
        or (st.last_action ~= nil and st.last_action ~= 'HOLD')
    if has_signal then
        emit_yield_readings(emit, emitted, snap, st)
    end
end

local function emit_decision_receipts(emit, emitted, snap, st)
    if
        st.last_action == 'HOLD'
        and (st.last_pressure or 0) == 0
        and snap.tank_threat ~= true
        and snap.forward_contested ~= true
        and (snap.losses_per_min or 0) == 0
    then
        emit_quiet_holds(emit, emitted, st.live_ticks or 0)
    end
    emit_periodic_ticks(emit, emitted, snap, st)
    emit_contact_signals(emit, emitted, snap, st)
end

---Create a TEST-only witness for the Stage 1 Skirmish run (thresholds lowered, readings real).
---@param emit fun(name: string): any
---@param server table?
---@return table
function M.create(emit, server)
    local emitted = {}
    local srv = server or PGServer
    return {
        forced_persona = 'ELASTIC_COUNTERPUNCHER',
        force_defense = true,
        threshold_overrides = {
            stop_feed_pressure = 0.10,
            withdraw_pressure = 0.20,
            retake_delay_s = 4,
            retake_min_reserves = 1,
        },
        on_delegate = function(stock_ok, deps_ok)
            if stock_ok and deps_ok then
                emit_pair(emit, emitted, 'delegate_ok')
            elseif stock_ok then
                emit_pair(emit, emitted, 'delegate_fallback')
            else
                emit_pair(emit, emitted, 'delegate_fault')
            end
        end,
        on_fortify = function(persona, gd, built, target)
            if
                type(persona) == 'table'
                and persona.key == 'elastic'
                and supplements_zero(gd)
                and type(built) == 'number'
                and built >= target
            then
                emit_pair(emit, emitted, 'fortify_elastic')
            else
                emit_pair(emit, emitted, 'fortify_fault')
            end
        end,
        on_fortify_fault = function()
            emit_pair(emit, emitted, 'fortify_fault')
        end,
        on_activate = function(persona, host_state, gd)
            local valid = type(persona) == 'table'
                and persona.key == 'elastic'
                and type(host_state) == 'table'
                and host_state.free_vision == false
                and host_state.fog_honest == true
                and supplements_zero(gd)
            if valid and host_state.mode == 'defend' then
                emit_pair(emit, emitted, 'defend_elastic')
            elseif valid and host_state.mode == 'attack' then
                emit_pair(emit, emitted, 'attack_elastic')
            else
                emit_pair(emit, emitted, 'defend_fault')
            end
        end,
        on_decision = function(snap, st)
            if type(snap) ~= 'table' or type(st) ~= 'table' then
                return
            end
            write_telemetry(srv, snap, st)
            emit_decision_receipts(emit, emitted, snap, st)
        end,
        on_yield_fallback = function(moved, trench_id)
            if type(moved) == 'number' and moved >= 1 and trench_id ~= nil then
                emit_pair(emit, emitted, 'yield_fallback')
            else
                emit_pair(emit, emitted, 'yield_fault')
            end
        end,
        on_def_arty = function()
            emit_pair(emit, emitted, 'def_arty')
        end,
        on_hold_killbox = function()
            emit_pair(emit, emitted, 'hold_killbox')
        end,
        on_counterattack = function(sent)
            if type(sent) == 'number' and sent >= 1 then
                emit_pair(emit, emitted, 'counterattack')
            else
                emit_pair(emit, emitted, 'counterattack_fault')
            end
        end,
        on_fault = function()
            emit_pair(emit, emitted, 'defend_fallback')
        end,
    }
end

return M
