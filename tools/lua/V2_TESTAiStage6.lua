-- TEST-only Stage 6a + 6b + Stage 4 strategic campaign AI witness.
-- Emits paired require/_ack receipts (V2_TEST6_*) verifying strategic init, turn ticks,
-- Arm C reserve/cap rails, Arm N structure builds & cap<=2, Save/Load re-hydration,
-- Stage 4 active persona & signature building pick, fog-legal habit observation, and cap=3 stacking.
local M = {}

local function emit_ack(emit, seen, tag)
    if seen[tag] then
        return true
    end
    local ok, res = pcall(emit, 'AI.V2_TEST6_' .. tag)
    if ok and res == true then
        seen[tag] = true
        return true
    end
    return false
end

local function check_floor(emit, seen, sd)
    if type(sd) == 'table' and (sd.reserve_inf or 0) >= 500 and (sd.reserve_major or 0) >= 500 then
        emit_ack(emit, seen, 'strat_floor_ok')
    end
end

local function check_caps(emit, seen, ai)
    if type(ai) ~= 'table' then
        return
    end
    local max_atk = ai.Behavior_MaximumAttackCorps
    local min_def = ai.Behavior_MinimumDefenseCorps
    local bad_atk = type(max_atk) == 'number' and max_atk > 12
    local bad_def = type(min_def) == 'number' and (min_def < 1 or min_def > 2)
    if bad_atk or bad_def then
        emit_ack(emit, seen, 'strat_cap_fault')
    elseif type(max_atk) == 'number' and type(min_def) == 'number' then
        emit_ack(emit, seen, 'strat_atk_cap_ok')
    end
end

local function check_rails(emit, seen, ai, sd)
    check_floor(emit, seen, sd)
    check_caps(emit, seen, ai)
end

local PERSONA_TAGS = {
    IRON_BASTION = 'strat_persona_iron_bastion',
    ELASTIC_COUNTERPUNCHER = 'strat_persona_elastic',
    OPERATIONAL_OPPORTUNIST = 'strat_persona_opportunist',
    SIEGE_BREAKER = 'strat_persona_siege',
}

local TURN_TAGS = {
    'strat_turn_1',
    'strat_turn_2',
    'strat_turn_3',
    'strat_turn_4',
    'strat_turn_5',
    'strat_turn_6',
}

---Create a TEST-only witness for the Stage 6a + 6b Campaign strategic AI run.
---@param emit fun(name: string): any
---@return table
function M.create(emit)
    local seen = {}
    local turn_idx = 0
    return {
        on_init = function(ai, sd)
            emit_ack(emit, seen, 'strat_init')
            check_rails(emit, seen, ai, sd)
        end,
        on_turn_cleared = function(ai, sd)
            turn_idx = turn_idx + 1
            local tag = TURN_TAGS[math.min(turn_idx, #TURN_TAGS)]
            emit_ack(emit, seen, tag)
            check_rails(emit, seen, ai, sd)
        end,
        on_end_turn = function(ai, sd)
            emit_ack(emit, seen, 'strat_end_turn')
            check_rails(emit, seen, ai, sd)
        end,
        on_save_loaded = function(ok)
            emit_ack(emit, seen, ok == true and 'strat_reload_ok' or 'strat_reload_fault')
        end,
        on_persona_active = function(pst)
            local tag = type(pst) == 'table' and PERSONA_TAGS[pst.persona_id] or nil
            if tag then
                emit_ack(emit, seen, tag)
            end
        end,
        on_habit_observed = function(tag)
            if type(tag) == 'string' and tag ~= '' then
                emit_ack(emit, seen, 'strat_habit_observed')
            end
        end,
        on_support_stack_cap3 = function()
            emit_ack(emit, seen, 'strat_sup_stack_cap3')
        end,
        on_structure_built = function(cand, built_count, sig_pick)
            local cat = type(cand) == 'table' and cand.Category or nil
            if cat == 'SupplyDepot' then
                emit_ack(emit, seen, 'strat_built_depot')
            elseif cat == 'Hospital' then
                emit_ack(emit, seen, 'strat_built_hospital')
            else
                emit_ack(emit, seen, 'strat_built_other')
            end
            if type(built_count) == 'number' then
                emit_ack(emit, seen, built_count <= 2 and 'strat_built_cap2' or 'strat_built_overcap')
            end
            if sig_pick == true then
                emit_ack(emit, seen, 'strat_persona_signature_pick')
            end
        end,
    }
end

return M
