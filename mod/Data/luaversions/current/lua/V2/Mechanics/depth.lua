-- One decision per pending Verdun order. No callback, transition or terrain write.
---@class V2DepthRule: V2Rule
local rule = { id = 'depth', version = 1, events = { depth_order = true } }

---@class V2DepthState: V2RuleState
---@field ground? string|false

---@class V2DepthReading
---@field source string
---@field dest string
---@field attacker string
---@field defender string
---@field origin integer
---@field originMaximum integer
---@field stars integer
---@field maximum integer

---@class V2DepthFacts
---@field order V2DepthReading
---@field before? V2DepthReading
---@field settled? V2DepthReading
---@field continuous boolean
---@field grade? string

---@class V2DepthEvent: V2Event
---@field result string
---@field payload V2DepthFacts

---@param cfg V2DepthData
---@return boolean
local function distinct(cfg)
    local fields = cfg.ground
    return type(fields) == 'table'
        and type(fields[1]) == 'string'
        and fields[1] ~= ''
        and type(fields[2]) == 'string'
        and fields[2] ~= ''
        and fields[1] ~= fields[2]
end

---@param state V2DepthState
---@param cfg V2DepthData
---@param round integer
---@return boolean
function rule.valid(state, cfg, round)
    if round ~= 0 or type(state) ~= 'table' or not distinct(cfg) then
        return false
    end
    local key = next(state)
    return key == nil
        or key == 'ground'
            and next(state, key) == nil
            and (state.ground == false or state.ground == cfg.ground[1] or state.ground == cfg.ground[2])
end

---@param reading V2DepthReading?
---@param cfg V2DepthData
---@return boolean
local function matched(reading, cfg)
    return type(reading) == 'table'
        and reading.source == cfg.source
        and reading.dest == cfg.dest
        and reading.attacker == cfg.attacker
        and reading.defender == cfg.defender
        and reading.origin == cfg.origin
        and reading.originMaximum == cfg.originMaximum
        and reading.maximum == cfg.levels
end

-- Start at full strength. The first return needs the same uninterrupted order history
-- as E11/E27. A quiet recovery, isolated star reading or another approach cannot supply it.
---@param facts V2DepthFacts
---@param cfg V2DepthData
---@return string?
local function returning(facts, cfg)
    if not matched(facts.before, cfg) or not matched(facts.settled, cfg) then
        return nil
    end
    local stars = facts.order.stars
    if facts.before.stars ~= cfg.levels or facts.settled.stars ~= stars then
        return nil
    end
    if stars == cfg.levels and (facts.grade == cfg.loss or facts.grade == cfg.victory) then
        return cfg.ground[1]
    elseif stars == cfg.levels - 1 and facts.grade == cfg.victory then
        return cfg.ground[2]
    end
    return nil
end

---@param event V2DepthEvent
---@param cfg V2DepthData
---@return string?
local function decide(event, cfg)
    local facts = event.payload
    if type(facts) ~= 'table' or facts.continuous ~= true or not matched(facts.order, cfg) then
        return nil
    end
    if event.result == 'opening' then
        if
            facts.before == nil
            and facts.settled == nil
            and facts.grade == nil
            and facts.order.stars == cfg.levels
        then
            return cfg.ground[1]
        end
    elseif event.result == 'return' then
        return returning(facts, cfg)
    end
    return nil
end

---@param state V2DepthState
---@param event V2DepthEvent
---@param cfg V2DepthData
---@return V2DepthState
---@return V2RegionIntent[]
function rule.step(state, event, cfg)
    if state.ground == nil and event.kind == 'depth_order' then
        -- A gap closes this order. A late snapshot must not turn it into an advance.
        state.ground = decide(event, cfg) or false
    end
    return state, {}
end

return rule
