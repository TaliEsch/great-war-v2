-- TEST-only Stage 1 witness: forces ELASTIC_COUNTERPUNCHER in defence mode, triggers the
-- yield-ground/artillery/counterattack path deterministically after live battle start (no
-- dependence on combat outcome), and emits paired require/_ack receipts.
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

---Create a deterministic TEST-only witness for the Stage 1 Skirmish run.
---@param emit fun(name: string): any
---@return table
function M.create(emit)
    local emitted = {}
    local done_yield = false
    local done_counter = false
    return {
        forced_persona = 'ELASTIC_COUNTERPUNCHER',
        force_defense = true,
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
        on_activate = function(persona, st, gd)
            local valid = type(persona) == 'table'
                and persona.key == 'elastic'
                and type(st) == 'table'
                and st.free_vision == false
                and st.fog_honest == true
                and supplements_zero(gd)
            if valid and st.mode == 'defend' then
                emit_pair(emit, emitted, 'defend_elastic')
            elseif valid and st.mode == 'attack' then
                emit_pair(emit, emitted, 'attack_elastic')
            else
                emit_pair(emit, emitted, 'defend_fault')
            end
        end,
        adjust_snapshot = function(snap, st, fwd, rear)
            if not done_yield and not st.yielded and st.live_ticks >= 2 and fwd ~= nil and rear ~= nil then
                snap.losses_per_min = 4.0
                snap.tank_threat = true
                snap.forward_contested = true
                snap.reserves = 1
            elseif
                done_yield
                and not done_counter
                and st.yielded
                and st.arty_prep_done
                and st.live_ticks >= (st.yield_tick + 2)
            then
                snap.tank_threat = false
                snap.reserves = 4
                snap.elapsed_since_yield = 20
            end
            return snap
        end,
        on_yield_fallback = function(moved, trench_id)
            if type(moved) == 'number' and moved >= 1 and trench_id ~= nil then
                done_yield = true
                emit_pair(emit, emitted, 'yield_fallback')
            else
                emit_pair(emit, emitted, 'yield_fault')
            end
        end,
        on_def_arty = function()
            emit_pair(emit, emitted, 'def_arty')
        end,
        on_counterattack = function(sent)
            if type(sent) == 'number' and sent >= 1 then
                done_counter = true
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
