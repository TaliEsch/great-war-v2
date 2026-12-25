-- TEST-only Stage 2 witness: forces AI ATTACKING in Skirmish (Normal 1.0x, Vision OFF)
-- and emits paired require/_ack receipts matching STAGE2-SPEC.md: passiveness suppression,
-- fog-honest axis selection, directed recon, timed fire support, coordinated multi-company
-- waves, wave arrival timing, per-tick input telemetry, and automatic stock fallback.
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
    local ok, ack = pcall(emit, 'AI.V2_TEST2_' .. name)
    if ok and ack == true then
        emitted[name] = true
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
}

local function enemy_bucket(n)
    if type(n) ~= 'number' or n <= 0 then
        return 'e0'
    end
    return n >= 4 and 'e4' or 'e1'
end

local function company_bucket(n)
    if type(n) ~= 'number' or n <= 0 then
        return 'c0'
    end
    return n >= 4 and 'c4' or 'c1'
end

local function emit_ticks(emit, emitted, payload, ticks)
    if type(payload) == 'table' then
        emit_pair(emit, emitted, payload.has_can_see == true and 'in_see_y' or 'in_see_n')
    end
    for i = 1, #TICK_MARKS do
        local mark = TICK_MARKS[i]
        if ticks >= mark[1] and not emitted[mark[3]] then
            emit_pair(emit, emitted, mark[3])
            if type(payload) == 'table' then
                local total_co = (payload.ready_infantry or 0) + (payload.ready_tanks or 0)
                emit_pair(emit, emitted, mark[2] .. '_' .. enemy_bucket(payload.visible_enemies))
                emit_pair(emit, emitted, mark[2] .. '_' .. company_bucket(total_co))
            end
        end
    end
end

local function emit_fire_receipt(emit, emitted, support)
    emit_pair(emit, emitted, 'atk_prep_fired')
    if support == 'light_suppress' then
        emit_pair(emit, emitted, 'atk_fire_light')
    elseif support == 'heavy_area' then
        emit_pair(emit, emitted, 'atk_fire_heavy')
    else
        emit_pair(emit, emitted, 'atk_fire_other')
    end
end

---Create a TEST-only witness for the Stage 2 forced AI ATTACKING Skirmish run.
---@param emit fun(name: string): any
---@return table
function M.create(emit)
    local emitted = {}
    return {
        forced_persona = 'ELASTIC_COUNTERPUNCHER',
        force_attack = true,
        on_delegate = function(stock_ok, deps_ok)
            emit_pair(emit, emitted, (stock_ok and deps_ok) and 'atk_delegate_ok' or 'delegate_fault')
        end,
        on_fortify = function(persona, gd, built, target)
            local ok = type(persona) == 'table'
                and supplements_zero(gd)
                and type(built) == 'number'
                and built >= target
            emit_pair(emit, emitted, ok and 'fortify_ok' or 'fortify_fault')
        end,
        on_fortify_fault = function()
            emit_pair(emit, emitted, 'fortify_fault')
        end,
        on_activate = function(persona, host_state, gd)
            local ok = type(persona) == 'table'
                and type(host_state) == 'table'
                and host_state.mode == 'attack'
                and host_state.free_vision == false
                and host_state.fog_honest == true
                and supplements_zero(gd)
                and (type(gd) ~= 'table' or (gd.DefenseAmbushDelay or 0) == 0)
            emit_pair(emit, emitted, ok and 'atk_mode_on' or 'attack_fault')
        end,
        on_scout_suppressed = function()
            emit_pair(emit, emitted, 'scout_suppressed')
        end,
        on_attack_fallback = function()
            emit_pair(emit, emitted, 'atk_fallback')
        end,
        on_attack_decision = function(payload, st, exec, ticks)
            emit_ticks(emit, emitted, payload, ticks or 0)
            if type(st) ~= 'table' then
                return
            end
            if st.axis_x ~= nil and st.axis_y ~= nil then
                emit_pair(emit, emitted, 'atk_axis_picked')
            end
            local ok = type(exec) == 'table' and exec.executed == true
            if st.last_order == 'RECON' and ok then
                emit_pair(emit, emitted, 'atk_recon_sent')
            elseif st.last_order == 'FIRE_SUPPORT' and ok then
                emit_fire_receipt(emit, emitted, st.last_support)
            elseif st.last_order == 'ADVANCE_WAVE' and ok then
                emit_pair(emit, emitted, 'atk_wave_launched')
            elseif st.last_order == 'WAVE_ARRIVED' or st.wave_arrived == true then
                emit_pair(emit, emitted, 'atk_wave_arrived')
            end
        end,
        on_fault = function()
            emit_pair(emit, emitted, 'attack_fault')
        end,
    }
end

return M
