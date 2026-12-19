-- Deep Front: decide a translation at settlement, not during play or after reconstruction.
---@class V2Offset: V2Rule
local rule = { id = 'offset', version = 1, events = { offset_hold = true, offset_sweep = true } }

---@class V2OffsetState: V2RuleState
---@field delta? integer

---@class V2OffsetEvent: V2Event
---@field expired? boolean
---@field accepted? boolean
---@field home integer
---@field away integer
---@field isolated boolean
---@field x? number
---@field y? number
---@field angle? number
---@field tag string
---@field flags string
---@field owner string
---@field companies string

---@param state V2OffsetState
---@param cfg V2OffsetData
---@param round integer
---@return boolean
function rule.valid(state, cfg, round)
    if round ~= 0 or type(state) ~= 'table' or cfg.x ~= 8660 or cfg.y ~= -8380 or cfg.delta ~= -1600 then
        return false
    end
    local key = next(state)
    return key == nil
        or key == 'delta' and (state.delta == 0 or state.delta == cfg.delta) and next(state, key) == nil
end

---@param e V2OffsetEvent
---@param cfg V2OffsetData
---@return boolean
local function eligible(e, cfg)
    return e.isolated == true
        and e.tag == 'B03'
        and e.owner == 'F1'
        and e.flags == '001'
        and e.companies == '0/0'
        and type(e.x) == 'number'
        and math.abs(e.x - cfg.x) <= 1
        and type(e.y) == 'number'
        and math.abs(e.y - cfg.y) <= 1
        and type(e.angle) == 'number'
        and math.abs(e.angle - 90) < 0.5
end

---@param e V2OffsetEvent
local function settled(e)
    if e.kind == 'offset_sweep' then
        return e.accepted == true and e.home == 6 and e.away == 0
    end
    return e.kind == 'offset_hold' and e.expired == true and e.home == 3 and e.away == 3
end

---@param state V2OffsetState
---@param event V2OffsetEvent
---@param cfg V2OffsetData
---@return V2OffsetState
---@return V2RegionIntent[]
function rule.step(state, event, cfg)
    if state.delta == nil then
        state.delta = settled(event) and eligible(event, cfg) and cfg.delta or 0
    end
    return state, {}
end

return rule
