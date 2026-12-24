-- An unanswered question, an interrupted sequence or a stale quote can never authorize work.
---@class ParapetState: V2RuleState
---@field phase? string
---@field funds? integer
---@class ParapetEvent: V2Event
---@field funds? integer
---@field unchanged? boolean
---@field button? string
local rule = { id = 'parapet', version = 1, events = { offer = true, answer = true, cancel = true } }
local phases = { quoted = true, turn = true, keep = true, ordered = true, kept = true }

---@param data ParapetData
local function configuration(data)
    if data.price ~= 1 or data.north ~= 90.022003173828125 then
        return false
    end
    -- A matching Continue from the other card must never confirm this one.
    if data.card == 'V2_REVERSE_PARAPET' then
        return data.south == 269.97802734375
            and data.turn == 'V2_REVERSE_TURN'
            and data.leave == 'V2_REVERSE_KEEP'
            and data.confirmTurn == 'V2_REVERSE_TURN_CONFIRM'
            and data.confirmLeave == 'V2_REVERSE_KEEP_CONFIRM'
    end
    return data.south == nil
        and data.card == 'V2_TURN_AT_X'
        and data.turn == 'V2_X_TURN'
        and data.leave == 'V2_X_KEEP'
        and data.confirmTurn == 'V2_X_TURN_CONFIRM'
        and data.confirmLeave == 'V2_X_KEEP_CONFIRM'
end

---@param state ParapetState
---@param data ParapetData
---@param round integer
---@param util V2Util
---@return boolean
function rule.valid(state, data, round, util)
    if type(state) ~= 'table' or round ~= 0 or not configuration(data) then
        return false
    end
    for k in pairs(state) do
        if k ~= 'funds' and k ~= 'phase' then
            return false
        end
    end
    if state.phase == nil or state.phase == 'closed' then
        return state.funds == nil
    end
    return phases[state.phase] == true and util.integer(state.funds, data.price, 999999)
end

---@param s ParapetState
---@param e ParapetEvent
---@param c ParapetData
local function nextPhase(s, e, c)
    if e.kind == 'offer' and s.phase == nil then
        return 'quoted'
    end
    if e.kind ~= 'answer' or e.funds ~= s.funds then
        return
    end
    if s.phase == 'quoted' then
        if e.button == c.turn then
            return 'turn'
        end
        if e.button == c.leave then
            return 'keep'
        end
    elseif s.phase == 'turn' and e.button == c.confirmTurn then
        return 'ordered'
    elseif s.phase == 'keep' and e.button == c.confirmLeave then
        return 'kept'
    end
end

---@param state ParapetState
---@param event ParapetEvent
---@param cfg ParapetData
---@return ParapetState, V2RegionIntent[]
function rule.step(state, event, cfg)
    if
        event.unchanged == true
        and event.object_type == cfg.card
        and type(event.funds) == 'number'
        and event.funds >= cfg.price
    then
        local phase = nextPhase(state, event, cfg)
        if phase then
            return { phase = phase, funds = event.funds }, {}
        end
    end
    return { phase = 'closed' }, {}
end
return rule
