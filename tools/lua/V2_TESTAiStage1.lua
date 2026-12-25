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

---Create a TEST-only witness for the Stage 1 Skirmish run (thresholds lowered, readings real).
---@param emit fun(name: string): any
---@return table
function M.create(emit)
    local emitted = {}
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
            if
                st.last_action == 'HOLD'
                and (st.last_pressure or 0) == 0
                and snap.tank_threat ~= true
                and snap.forward_contested ~= true
                and (snap.losses_per_min or 0) == 0
            then
                emit_pair(emit, emitted, 'hold_quiet')
            end
            if st.last_action == 'YIELD_TO_NEXT_LINE' then
                if snap.tank_threat == true then
                    emit_pair(emit, emitted, 'trigger_tank')
                end
                if snap.forward_contested == true then
                    emit_pair(emit, emitted, 'trigger_contest')
                end
                if (snap.losses_per_min or 0) > 0 then
                    emit_pair(emit, emitted, 'trigger_losses')
                end
            end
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
