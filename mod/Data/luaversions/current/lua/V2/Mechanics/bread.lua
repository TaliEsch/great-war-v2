-- Only remember progress through the two reports. Never infer a choice or collect a debt.
---@class BreadEvent: V2Event
---@field opening? string
---@field month? integer
---@field year? integer
---@field gold? integer
---@field supply? integer
---@class BreadData: V2RuleData
---@field reports string[]
---@field card string
---@field round integer
---@field opening string
---@field month integer
---@field year integer
---@field gold integer
---@field supply integer

local bread = { id = 'bread', version = 1, events = { shown = true, closed = true, ready = true } }

---@param state BreadState
---@param data BreadData
---@param round integer
---@param util V2Util
---@return boolean
function bread.valid(state, data, round, util)
    if type(state) ~= 'table' or round ~= data.round then
        return false
    end
    for k in pairs(state) do
        if k ~= 'phase' and k ~= 'request' then
            return false
        end
    end
    if state.phase == nil then
        return state.request == nil
    end
    return util.integer(state.phase, 1, 5)
        and (state.request == nil or state.phase == 5 and state.request == data.card)
end

---@param event BreadEvent
---@param cfg BreadData
local function opening(event, cfg)
    return event.opening == cfg.opening
        and event.month == cfg.month
        and event.year == cfg.year
        and event.gold == cfg.gold
        and event.supply == cfg.supply
end

---@param state BreadState
---@param event BreadEvent
---@param cfg BreadData
---@return BreadState, V2RegionIntent[]
function bread.step(state, event, cfg)
    local n = state.phase or 0
    if
        n < 4
        and event.kind == (n % 2 == 0 and 'shown' or 'closed')
        and event.object_type == cfg.reports[math.floor(n / 2) + 1]
    then
        return { phase = n + 1 }, {}
    end
    -- A fifth UI notice, an early timer or a changed economy closes the opportunity.
    if n == 4 and event.kind == 'ready' and opening(event, cfg) then
        return { phase = 5, request = cfg.card }, {}
    end
    return { phase = 5 }, {}
end
return bread
