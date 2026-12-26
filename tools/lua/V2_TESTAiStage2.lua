-- TEST-only Stage 2 witness: forces AI ATTACKING in Skirmish (Normal 1.0x, Vision OFF)
-- and emits paired require/_ack receipts matching STAGE2-SPEC.md through t300 (5 min).
local M = {}

local SUPP_KEYS = {
    'Currency_CampaignMinimumSupplement',
    'Currency_SpurPurchaseMinimumSupplement',
    'Currency_TrenchPurchaseMinimumSupplement',
    'Currency_CommunicationsTrenchPurchaseMinimumSupplement',
}

local function no_supplements(gd)
    if type(gd) ~= 'table' then
        return false
    end
    for i = 1, #SUPP_KEYS do
        if gd[SUPP_KEYS[i]] ~= 0 then
            return false
        end
    end
    return true
end

local function emit_ack(emit, seen, tag)
    if seen[tag] then
        return true
    end
    local ok, res = pcall(emit, 'AI.V2_TEST2_' .. tag)
    if ok and res == true then
        seen[tag] = true
        return true
    end
    return false
end

local TICK_MARKS = {
    { 10, 't020', 'atk_tick_20s' },
    { 20, 't040', 'atk_tick_40s' },
    { 30, 't060', 'atk_tick_60s' },
    { 40, 't080', 'atk_tick_80s' },
    { 50, 't100', 'atk_tick_100s' },
    { 60, 't120', 'atk_tick_120s' },
    { 70, 't140', 'atk_tick_140s' },
    { 80, 't160', 'atk_tick_160s' },
    { 90, 't180', 'atk_tick_180s' },
    { 100, 't200', 'atk_tick_200s' },
    { 110, 't220', 'atk_tick_220s' },
    { 120, 't240', 'atk_tick_240s' },
    { 130, 't260', 'atk_tick_260s' },
    { 140, 't280', 'atk_tick_280s' },
    { 150, 't300', 'atk_tick_300s' },
}

local function bucket_tag(n, prefix)
    if type(n) ~= 'number' or n <= 0 then
        return prefix .. '0'
    end
    return n >= 4 and (prefix .. '4') or (prefix .. '1')
end

local function coord_bucket(v)
    if type(v) ~= 'number' then
        return nil
    end
    local k = math.floor(v / 2000.0 + 0.5) * 2
    if k < -12 then
        k = -12
    elseif k > 12 then
        k = 12
    end
    if k < 0 then
        return string.format('m%02d', -k)
    end
    return string.format('p%02d', k)
end

local function emit_coord_pair(emit, seen, prefix, x, y)
    local bx = coord_bucket(x)
    local by = coord_bucket(y)
    if bx ~= nil then
        emit_ack(emit, seen, prefix .. '_x_' .. bx)
    end
    if by ~= nil then
        emit_ack(emit, seen, prefix .. '_y_' .. by)
    end
end

local function emit_hp_probe_receipts(emit, seen, payload)
    if type(payload) ~= 'table' then
        return
    end
    emit_ack(emit, seen, payload.has_can_see == true and 'in_see_y' or 'in_see_n')
    local hp_info = type(payload.hp_probe) == 'table' and payload.hp_probe or nil
    if hp_info and type(hp_info.kind) == 'string' then
        emit_ack(emit, seen, 'hp_' .. hp_info.kind)
        if hp_info.dropped == true then
            emit_ack(emit, seen, 'hp_drop')
        end
    end
    if (payload.dmg_sig_hits or 0) > 0 then
        emit_ack(emit, seen, 'dmg_sig')
    end
    if payload.wave_moving == true then
        emit_ack(emit, seen, 'atk_wave_moving')
    end
end

local function emit_ticks(emit, seen, payload, ticks)
    emit_hp_probe_receipts(emit, seen, payload)
    for i = 1, #TICK_MARKS do
        local mark = TICK_MARKS[i]
        if ticks >= mark[1] and not seen[mark[3]] then
            emit_ack(emit, seen, mark[3])
            if type(payload) == 'table' then
                local total_co = (payload.ready_infantry or 0) + (payload.ready_tanks or 0)
                emit_ack(emit, seen, mark[2] .. '_' .. bucket_tag(payload.visible_enemies, 'e'))
                emit_ack(emit, seen, mark[2] .. '_' .. bucket_tag(total_co, 'c'))
            end
        end
    end
end

local TARGET_KIND_TAG = {
    CONTROL_POINT = 'cp',
    FIRING_TRENCH = 'tr',
    SPUR_MG = 'mg',
    SPUR_MG_CONCRETE = 'mg',
    SPUR_MORTAR = 'mt',
    SPUR_MORTAR_CONCRETE = 'mt',
    FORT_TURRET = 'ft',
    COMPANY = 'co',
    HQ = 'hq',
}

local function kind_tag(kind)
    return (type(kind) == 'string' and TARGET_KIND_TAG[kind]) or 'ot'
end

local function emit_fire_receipt(emit, seen, support)
    emit_ack(emit, seen, 'atk_prep_fired')
    if support == 'light_suppress' then
        emit_ack(emit, seen, 'atk_fire_light')
    elseif support == 'heavy_area' then
        emit_ack(emit, seen, 'atk_fire_heavy')
    elseif support == 'smoke' then
        emit_ack(emit, seen, 'atk_fire_smoke')
    else
        emit_ack(emit, seen, 'atk_fire_other')
    end
end

local function call_off_loss_bucket(losses)
    local v = tonumber(losses) or 0
    if v >= 12.0 then
        return 'atk_col_12'
    elseif v >= 8.0 then
        return 'atk_col_08'
    elseif v >= 5.0 then
        return 'atk_col_05'
    elseif v >= 2.0 then
        return 'atk_col_02'
    end
    return 'atk_col_00'
end

local function format_polled_hp(hp_map, peak_map)
    if type(hp_map) ~= 'table' or next(hp_map) == nil then
        return 'none'
    end
    local ids = {}
    for id in pairs(hp_map) do
        if type(id) == 'number' then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids)
    local parts = {}
    local limit = math.min(#ids, 12)
    for i = 1, limit do
        local id = ids[i]
        local hp = tonumber(hp_map[id]) or 0
        local pk = type(peak_map) == 'table' and tonumber(peak_map[id]) or nil
        local frac = (type(pk) == 'number' and pk > 1.0) and (hp / pk) or hp
        parts[#parts + 1] = string.format('%d:%.2f', id, frac)
    end
    return table.concat(parts, ',')
end

local function log_call_off(server, payload, st)
    if (st.hold_ticks or 1) > 1 or type(server) ~= 'table' or type(server.Console_Log) ~= 'function' then
        return
    end
    local hp_map = type(payload) == 'table' and payload.polled_hp or nil
    local peak_map = type(payload) == 'table' and payload.polled_peak_hp or nil
    local line = string.format(
        'V2_CALL_OFF reason=%s loss=%.2f thr=%.2f hp=%s',
        tostring(st.call_off_reason or 'loss'),
        tonumber(st.call_off_losses) or 0,
        tonumber(st.call_off_threshold) or 0,
        format_polled_hp(hp_map, peak_map)
    )
    pcall(server.Console_Log, line)
end

local function emit_call_off_receipt(emit, seen, payload, st, server)
    emit_ack(emit, seen, 'atk_called_off')
    log_call_off(server, payload, st)
    if st.call_off_reason == 'stall' then
        emit_ack(emit, seen, 'atk_co_stll')
    elseif st.call_off_reason == 'collapse' then
        emit_ack(emit, seen, 'atk_co_col')
    elseif st.call_off_reason == 'loss' then
        emit_ack(emit, seen, 'atk_co_loss')
        if type(st.call_off_threshold) == 'number' then
            emit_ack(emit, seen, st.call_off_threshold >= 7.0 and 'atk_thr_08' or 'atk_thr_05')
        end
    end
    if type(st.call_off_losses) == 'number' then
        emit_ack(emit, seen, call_off_loss_bucket(st.call_off_losses))
    end
end

local function emit_wave_size_receipt(emit, seen, exec)
    if type(exec) == 'table' and exec.executed == true then
        if (exec.sent or 0) >= 8 then
            emit_ack(emit, seen, 'atk_wave_big')
        end
        if (exec.engaged or 0) > 0 then
            emit_ack(emit, seen, 'atk_eng_obj')
        end
        if (exec.stormed or 0) > 0 then
            emit_ack(emit, seen, 'atk_storm')
        end
    end
end

local COPY_BUDGET = 2048

local function count_copy_nodes(val, skip_root_witness)
    local total = 0
    local function visit(x, is_root)
        total = total + 1
        if type(x) ~= 'table' or total > COPY_BUDGET then
            return
        end
        for k, v in pairs(x) do
            if not (is_root and skip_root_witness and (k == 'polled_hp' or k == 'polled_peak_hp')) then
                visit(k, false)
                visit(v, false)
            end
        end
    end
    visit(val, true)
    -- Include the outer `{ kind = ..., round = 0, payload = ... }` dispatch wrapper (7 nodes).
    return total + 7
end

local function emit_copy_budget(emit, seen, payload)
    if type(payload) ~= 'table' then
        return
    end
    local nodes = count_copy_nodes(payload, true)
    if nodes >= 1024 then
        emit_ack(emit, seen, 'atk_cpy_50')
    end
    if nodes >= 1536 then
        emit_ack(emit, seen, 'atk_cpy_75')
    end
    if nodes >= 1843 then
        emit_ack(emit, seen, 'atk_cpy_90')
    end
end

local function emit_order_receipt(emit, seen, payload, st, exec, server)
    local ok = type(exec) == 'table' and exec.executed == true
    emit_wave_size_receipt(emit, seen, exec)
    if st.last_order == 'CALL_OFF_HOLD' or st.called_off == true then
        emit_call_off_receipt(emit, seen, payload, st, server)
    elseif st.last_order == 'RECON' and ok then
        emit_ack(emit, seen, 'atk_recon_sent')
    elseif st.last_order == 'FIRE_SUPPORT' and ok then
        emit_fire_receipt(emit, seen, st.last_support)
    elseif st.last_order == 'ADVANCE_WAVE' and ok then
        emit_ack(emit, seen, 'atk_wave_launched')
    elseif st.last_order == 'WAVE_ARRIVED' or st.wave_arrived == true then
        emit_ack(emit, seen, 'atk_wave_arrived')
        if type(payload) == 'table' then
            emit_coord_pair(emit, seen, 'vg', payload.wave_x, payload.wave_y)
        end
    end
end

---Create a TEST-only witness for the Stage 2 forced AI ATTACKING Skirmish run.
---@param emit fun(name: string): any
---@return table
function M.create(emit)
    local seen = {}
    return {
        forced_persona = 'ELASTIC_COUNTERPUNCHER',
        force_attack = true,
        on_delegate = function(stock_ok, deps_ok)
            emit_ack(emit, seen, (stock_ok and deps_ok) and 'atk_delegate_ok' or 'delegate_fault')
        end,
        on_fortify = function(persona, gd, built, target, exhausted)
            -- Tight Campaign pre-battle budgets or layouts with < 4 anchored comm slots pass only when
            -- Fortify.run reports exhausted == true with zero free-Supply supplements.
            local ok = type(persona) == 'table'
                and no_supplements(gd)
                and type(built) == 'number'
                and built >= 0
                and (built >= target or exhausted == true)
            emit_ack(emit, seen, ok and 'fortify_ok' or 'fortify_fault')
        end,
        on_fortify_fault = function()
            emit_ack(emit, seen, 'fortify_fault')
        end,
        on_activate = function(persona, host_state, gd)
            local ok = type(persona) == 'table'
                and type(host_state) == 'table'
                and host_state.mode == 'attack'
                and host_state.free_vision == false
                and host_state.fog_honest == true
                and no_supplements(gd)
                and (type(gd) ~= 'table' or (gd.DefenseAmbushDelay or 0) == 0)
            emit_ack(emit, seen, ok and 'atk_mode_on' or 'attack_fault')
        end,
        on_scout_suppressed = function()
            emit_ack(emit, seen, 'scout_suppressed')
        end,
        on_attack_fallback = function()
            emit_ack(emit, seen, 'atk_fallback')
        end,
        on_attack_decision = function(payload, st, exec, ticks, server)
            emit_ticks(emit, seen, payload, ticks or 0)
            emit_copy_budget(emit, seen, payload)
            if type(st) ~= 'table' then
                return
            end
            if st.axis_x ~= nil and st.axis_y ~= nil then
                emit_ack(emit, seen, 'atk_axis_picked')
                emit_ack(emit, seen, 'atk_tgt_' .. kind_tag(st.axis_kind))
                emit_coord_pair(emit, seen, 'ax', st.axis_x, st.axis_y)
            end
            if st.handed_on == true then
                emit_ack(emit, seen, 'atk_axis_next')
                emit_ack(emit, seen, 'atk_from_' .. kind_tag(st.handed_from_kind))
                emit_ack(emit, seen, 'atk_to_' .. kind_tag(st.handed_to_kind))
            end
            emit_order_receipt(emit, seen, payload, st, exec, server)
        end,
        on_fault = function()
            emit_ack(emit, seen, 'attack_fault')
        end,
    }
end

return M
