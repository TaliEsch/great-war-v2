-- Only the named successful May completion can put a choice on the June manifest.
---@class BreadOrder: BreadState
---@field seat? integer
---@field choice? integer
---@field intro? string
---@class BreadEvent: V2Event
---@field seat? integer
---@field context? string
---@field start? integer
---@field opening? string
---@field month? integer
---@field year? integer
---@field gold? integer
---@field supply? integer
---@class BreadData: V2RuleData
---@field reports string[]
---@field intro_alt? string
---@field card string
---@field carts 'EVENT_V2_AMIENS_CARTS'
---@field stores 'EVENT_V2_AMIENS_STORES'
---@field round integer
---@field opening string
---@field month integer
---@field year integer
---@field gold integer
---@field supply integer

local bread = {
    id = 'bread',
    version = 2,
    events = { bind = true, success = true, round = true, shown = true, closed = true, ready = true },
}

local function matches_report(name, cfg, slot)
    if name == cfg.reports[slot] then
        return true
    end
    return slot == 1 and cfg.intro_alt ~= nil and name == cfg.intro_alt
end

local function valid_intro(state, data)
    if state.phase == 1 then
        return matches_report(state.intro, data, 1)
    end
    return state.intro == nil
end

local function valid_phase(state, data, round, util)
    -- Phase 6 is a paid May choice. Only advancing to June can arm delivery (7).
    if state.phase == 6 or state.phase == 7 then
        return round == data.round + state.phase - 6
            and state.request == nil
            and state.intro == nil
            and util.integer(state.choice, 0, 1)
    end
    return round == data.round
        and state.choice == nil
        and (state.phase == nil or util.integer(state.phase, 1, 5))
        and valid_intro(state, data)
        and (state.request == nil or state.phase == 5 and state.request == data.card)
end

---@param state BreadOrder
---@param data BreadData
---@param round integer
---@param util V2Util
---@return boolean
function bread.valid(state, data, round, util)
    if type(state) ~= 'table' then
        return false
    end
    for k in pairs(state) do
        if k ~= 'phase' and k ~= 'request' and k ~= 'seat' and k ~= 'choice' and k ~= 'intro' then
            return false
        end
    end
    if next(state) == nil then
        return round == data.round
    end
    -- SetupPGGlobals reserves 32767 as the invalid object ID.
    if not util.integer(state.seat, 1, 2147483647) or state.seat == 32767 then
        return false
    end
    return valid_phase(state, data, round, util)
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

local function settle(state, event, cfg)
    if event.kind == 'success' then
        assert(
            event.object_type == cfg.card and event.start == cfg.round and event.round == cfg.round,
            'wrong event'
        )
        assert(type(event.context) == 'string' and string.upper(event.context) == 'SUCCESS', 'not successful')
        assert(event.count == 0 or event.count == 1, 'unknown choice')
        assert(state.request == cfg.card or state.choice == event.count, 'missing or conflicting order')
        return { phase = 6, seat = state.seat, choice = event.count }, {}
    end
    assert(state.phase == 6 and event.round == cfg.round + 1, 'missed choice')
    return { phase = 7, seat = state.seat, choice = state.choice }, {}
end

local function report_matches(state, event, cfg, n)
    if n == 0 then
        return matches_report(event.object_type, cfg, 1)
    end
    if n == 1 then
        return state.intro ~= nil and event.object_type == state.intro
    end
    return event.object_type == cfg.reports[2]
end

---@param state BreadOrder
---@param event BreadEvent
---@param cfg BreadData
---@return BreadOrder, V2RegionIntent[]
function bread.step(state, event, cfg)
    if event.kind == 'bind' then
        assert(next(state) == nil and event.seat ~= nil, 'invalid seat binding')
        return { seat = event.seat }, {}
    end
    if event.kind == 'success' or event.kind == 'round' then
        return settle(state, event, cfg)
    end
    assert(state.choice == nil, 'already settled')
    local n = state.phase or 0
    if
        n < 4
        and event.kind == (n % 2 == 0 and 'shown' or 'closed')
        and report_matches(state, event, cfg, n)
    then
        ---@type BreadOrder
        local next_state = { seat = state.seat, phase = n + 1 }
        if n == 0 then
            next_state.intro = event.object_type
        end
        return next_state, {}
    end
    -- A fifth UI notice, an early timer or a changed economy closes the opportunity.
    if n == 4 and event.kind == 'ready' and opening(event, cfg) then
        return { seat = state.seat, phase = 5, request = cfg.card }, {}
    end
    return { seat = state.seat, phase = 5 }, {}
end
return bread
