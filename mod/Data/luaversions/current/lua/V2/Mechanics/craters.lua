-- One confirmed pair of HP readings per event. Recompute on return, never save a placement request.
---@class V2Craters: V2Rule
local rule = { id = 'craters', version = 1, events = { trench_result = true } }

---@class V2TrenchResult
---@field instance string
---@field region integer
---@field age integer
---@field tag string
---@field x number
---@field y number
---@field before number
---@field after number

---@class V2CraterEvent: V2Event
---@field payload V2TrenchResult
---@field dest string
---@field count integer

---@class V2CraterState: V2RuleState
---@field [integer] boolean

---@param state V2CraterState
---@param cfg V2CraterData
---@param round integer
---@param util V2Util
---@return boolean
function rule.valid(state, cfg, round, util)
    if round ~= 0 or type(state) ~= 'table' then
        return false
    end
    for index, marked in pairs(state) do
        if not util.integer(index, 1, #cfg.patches) or marked ~= true then
            return false
        end
    end
    return true
end

---@param event V2CraterEvent
---@param cfg V2CraterData
---@param row V2TrenchResult
local function settled(event, cfg, row)
    assert(cfg.fronts[row.region] and row.age >= 1 and row.age < event.count, 'not an earlier battle')
    assert(row.age == math.floor(row.age) and cfg.offsets[row.instance], 'unknown ground')
    assert(type(row.x) == 'number' and type(row.y) == 'number', 'missing pose')
    assert(type(row.tag) == 'string' and row.before > 0 and row.after >= 0, 'invalid work')
end

---@param state V2CraterState
---@param event V2CraterEvent
---@param cfg V2CraterData
---@return V2CraterState
---@return V2RegionIntent[]
function rule.step(state, event, cfg)
    local row = event.payload
    settled(event, cfg, row)
    local target = assert(cfg.offsets[event.dest], 'unknown return')
    local origin = cfg.offsets[row.instance]
    if row.after < row.before and (row.tag:match('^[AB]$') or row.tag:match('^[AB]0[1-5]$')) then
        local index, best = nil, cfg.radius ^ 2
        for i, site in ipairs(cfg.patches) do
            local distance = (row.x - site[1]) ^ 2 + (row.y + origin - site[2]) ^ 2
            if math.abs(site[2] - origin) <= cfg.margin and distance < best then
                best, index = distance, i
            end
        end
        -- Never choose a different patch just because the original one is now off-screen.
        if index and math.abs(cfg.patches[index][2] - target) <= cfg.margin then
            state[index] = true
        end
    end
    return state, {}
end

return rule
