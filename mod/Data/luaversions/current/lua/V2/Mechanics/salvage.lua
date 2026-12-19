-- Only an intact or damaged, empty enemy firing trench inside the captured strip.
---@class V2Salvage: V2Rule
local rule = { id = 'salvage', version = 1, events = { salvage_sweep = true } }

---@class V2SalvageState: V2RuleState
---@field take? boolean

---@class V2SalvageEvent: V2Event
---@field control integer
---@field lost integer
---@field accepted boolean
---@field x? number
---@field y? number
---@field tag string
---@field angle? number
---@field flags string
---@field owner string
---@field companies string

---@param state V2SalvageState
---@param cfg V2SalvageData
---@param round integer
---@return boolean
function rule.valid(state, cfg, round)
    if round ~= 0 or type(state) ~= 'table' or cfg.x ~= 3380 or cfg.y ~= 13220 then
        return false
    end
    local key = next(state)
    return key == nil or (key == 'take' and type(state.take) == 'boolean' and next(state, key) == nil)
end

---@param e V2SalvageEvent
---@param cfg V2SalvageData
---@return boolean
local function site(e, cfg)
    -- The copied rows in the Bezonvaux pilot span Y [3680,15160); see docs/designs/deep-front.md.
    return e.tag == 'B'
        and type(e.x) == 'number'
        and type(e.y) == 'number'
        and type(e.angle) == 'number'
        and math.abs(e.x - cfg.x) <= 1
        and math.abs(e.y - cfg.y) <= 1
        and e.y >= 3680
        and e.y < 15160
        and (math.abs(e.angle - 270) < 0.5 or math.abs(e.angle + 90) < 0.5)
end

---@param state V2SalvageState
---@param event V2SalvageEvent
---@param cfg V2SalvageData
---@return V2SalvageState
---@return V2RegionIntent[]
function rule.step(state, event, cfg)
    if state.take == nil then
        state.take = event.accepted == true
            and event.control == 6
            and event.lost == 0
            and site(event, cfg)
            and event.owner == 'F2'
            and event.companies == '0/0'
            and (event.flags == '001' or event.flags == '011')
    end
    return state, {}
end

return rule
