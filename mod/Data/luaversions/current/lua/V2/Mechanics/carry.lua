-- Keep the complete firing-trench census from one battle. No spatial filter on the old depth.
---@class V2CarryRule: V2Rule
local rule = { id = 'carry', version = 1, events = { carry_return = true } }

---@class V2CarryState: V2RuleState
---@field report? V2CarryReport

---@class V2CarryReport
---@field instance string
---@field region integer
---@field depth integer
---@field count integer
---@field rows string[]

---@class V2CarryEvent: V2Event
---@field payload V2CarryReport
---@field confirmed boolean

-- Each row: battle-local ID, Basic/Advanced variant, faction, three states,
-- occupation bit, then logical X, Y, angle, current HP and maximum HP.
-- Require the same canonical decimal spelling on both sides of the boundary.
---@param n number?
---@return string
local function decimal(n)
    assert(type(n) == 'number' and math.abs(n) < math.huge, 'unknown measurement')
    local field = string.format('%.17g', n)
    assert(tonumber(field) == n, 'lossy measurement')
    return field
end

---@param id integer
---@param tag string
---@param side string
---@param flags string
---@param occupied boolean
---@param x number
---@param y number
---@param angle number
---@param hp number
---@param maximum number
---@return string
function rule.row(id, tag, side, flags, occupied, x, y, angle, hp, maximum)
    assert(type(occupied) == 'boolean', 'unknown occupation')
    local line = table.concat({
        tostring(id),
        tag,
        side,
        flags,
        occupied and '1' or '0',
        decimal(x),
        decimal(y),
        decimal(angle),
        decimal(hp),
        decimal(maximum),
    }, '|')
    assert(#line < 128, 'row overflow')
    return line
end

local function measurements(x, y, angle, hp, maximum, cfg)
    return math.abs(x) <= cfg.width
        and math.abs(y) <= cfg.height
        and math.abs(angle) <= 360
        and hp >= 0
        and hp <= maximum
        and maximum > 0
        and maximum < math.huge
end

---@param row string
---@param cfg V2CarryData
---@param util V2Util
---@return integer?
local function check(row, cfg, util)
    if type(row) ~= 'string' or #row >= 128 then
        return nil
    end
    local key, tag, side, flags, occupied, u, v, face, left, full =
        row:match('^(%d+)|([AB]%d*)|(F[12])|([01][01][01])|([01])|([^|]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)$')
    local id = tonumber(key) or 0
    -- 32767 is the invalid object handle. No object IDs survive as live references.
    if not util.integer(id, 1, 2 ^ 31 - 1) or id == 32767 or (#tag > 1 and not tag:match('^.0[1-5]$')) then
        return nil
    end
    local x, y, angle = tonumber(u) or math.huge, tonumber(v) or math.huge, tonumber(face) or math.huge
    local hp, maximum = tonumber(left) or -1, tonumber(full) or -1
    if not measurements(x, y, angle, hp, maximum, cfg) then
        return nil
    end
    if row == rule.row(math.floor(id), tag, side, flags, occupied == '1', x, y, angle, hp, maximum) then
        return math.floor(id)
    end
    return nil
end

local function identity(report, cfg)
    local keys = 0
    for _ in pairs(report) do
        keys = keys + 1
    end
    return keys == 5
        and report.instance == cfg.instance
        and report.region == cfg.region
        and report.depth == cfg.depth
end

---@param report V2CarryReport
---@param cfg V2CarryData
---@param util V2Util
---@return boolean
local function complete(report, cfg, util)
    if
        type(report) ~= 'table'
        or type(report.rows) ~= 'table'
        or not util.integer(report.count, 1, cfg.limit)
    then
        return false
    end
    if not identity(report, cfg) then
        return false
    end
    local seen, count = {}, 0
    for index, line in pairs(report.rows) do
        local ok, id = pcall(check, line, cfg, util)
        if not ok or not id or seen[id] or not util.integer(index, 1, report.count) then
            return false
        end
        count, seen[id] = count + 1, true
    end
    return count == report.count
end

---@param state V2CarryState
---@param cfg V2CarryData
---@param round integer
---@param util V2Util
---@return boolean
function rule.valid(state, cfg, round, util)
    if type(state) ~= 'table' or round ~= 0 or cfg.limit ~= 128 then
        return false
    end
    local key = next(state)
    return key == nil or key == 'report' and next(state, key) == nil and complete(state.report, cfg, util)
end

---@param state V2CarryState
---@param event V2CarryEvent
---@return V2CarryState
---@return V2RegionIntent[]
function rule.step(state, event)
    -- The entry consumes the native one-shot return signal before dispatching the report.
    if not state.report and event.kind == 'carry_return' and event.confirmed == true then
        state.report = event.payload
    end
    return state, {}
end

return rule
