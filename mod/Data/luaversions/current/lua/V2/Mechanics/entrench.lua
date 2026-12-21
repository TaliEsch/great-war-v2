-- A displaced defender must dig on new ground. The allowance follows the role,
-- not the commander or the number of trenches the other army captured.
---@class EntrenchRule: V2Rule
local rule = { id = 'entrench', version = 1, events = { new_ground = true } }

---@class EntrenchState: V2RuleState
---@field allowance? integer
---@class EntrenchEvent: V2Event
---@field displaced boolean
---@field bare boolean
---@field attacker string
---@field defender string
---@field funds integer

---@param state EntrenchState
---@param cfg EntrenchData
---@param round integer
---@return boolean
function rule.valid(state, cfg, round)
    if round ~= 0 or type(state) ~= 'table' or cfg.lines ~= 2 or cfg.width ~= 6 or cfg.price ~= 2 then
        return false
    end
    local key = next(state)
    if key == nil then
        return true
    end
    return key == 'allowance' and next(state, key) == nil and (state.allowance == 0 or state.allowance == 24)
end

---@param state EntrenchState
---@param event EntrenchEvent
---@param cfg EntrenchData
---@return EntrenchState, V2RegionIntent[]
function rule.step(state, event, cfg)
    local amount = cfg.lines * cfg.width * cfg.price
    local opposed = event.attacker == 'Faction1' and event.defender == 'Faction2'
        or event.attacker == 'Faction2' and event.defender == 'Faction1'
    if
        state.allowance == nil
        and event.kind == 'new_ground'
        and opposed
        and event.displaced == true
        and event.bare == true
        and type(event.funds) == 'number'
        and event.funds >= 0
        and event.funds <= 999999 - amount
        and event.funds == math.floor(event.funds)
    then
        return { allowance = amount }, {}
    end
    return { allowance = 0 }, {}
end
return rule
