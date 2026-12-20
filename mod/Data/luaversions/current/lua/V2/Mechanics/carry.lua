-- Keep the complete firing-trench census from one battle. No spatial filter on the old depth.
---@class V2CarryRule: V2Rule
local rule = { id = 'carry', version = 1, events = { carry_return = true } }

---@class V2CarryState: V2RuleState
---@field report? V2CarryReport
---@field opening? V2CarryReport

---@class V2CarryReport
---@field instance string
---@field region integer
---@field depth integer
---@field age integer
---@field previous integer
---@field count integer
---@field rows string[]

---@class V2CarryEvent: V2Event
---@field payload V2CarryReport
---@field confirmed boolean
---@field opening? V2CarryReport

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
---@return string?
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
        return math.floor(id), decimal(x + 0) .. ',' .. decimal(y + 0)
    end
    return nil
end

local function identity(report, cfg)
    local keys = 0
    for _ in pairs(report) do
        keys = keys + 1
    end
    return keys == 7
        and report.instance == cfg.instance
        and report.region == cfg.region
        and report.depth == cfg.depth
        and report.age == cfg.age
        and report.previous == cfg.previous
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
    local seen, places, count = {}, {}, 0
    for index, line in pairs(report.rows) do
        local ok, id, point = pcall(check, line, cfg, util)
        if
            not ok
            or not id
            or seen[id]
            or not point
            or places[point]
            or not util.integer(index, 1, report.count)
        then
            return false
        end
        count, seen[id], places[point] = count + 1, true, true
    end
    return count == report.count
end

local function shared(cfg, util)
    return util.integer(cfg.shift, cfg.height + 1, 2 * cfg.height - 2)
        and cfg.shift % 1600 == 0
        and util.integer(cfg.siteX, 1 - cfg.width, cfg.width - 1)
        and util.integer(cfg.siteY, cfg.shift - cfg.height + 1, cfg.height - 1)
end

local function configured(cfg, util)
    return type(cfg.instance) == 'string'
        and #cfg.instance <= 64
        and cfg.instance:match('^[A-Z0-9_]+$') ~= nil
        and util.integer(cfg.region, 1, 999)
        and cfg.depth == 1
        and cfg.previous == 0
        and util.integer(cfg.age, 1, 999)
        and cfg.limit == 128
        and (cfg.controlHP == 800 or cfg.controlHP == 401.5)
        and util.integer(cfg.width, 1, 20000)
        and util.integer(cfg.height, 1, 20000)
        and shared(cfg, util)
end

-- Only the temporary transfer may use a long string. Prefix never enters a saved slot.
-- A rolling check detects accidental substitutions even when count and length still match.
local function header(report, ticket, body)
    assert(type(ticket) == 'string' and #ticket <= 32 and ticket:match('^[%w_]+$'), 'invalid ticket')
    local sum = 0
    for i = 1, #body do
        sum = (sum * 257 + body:byte(i)) % 2147483647
    end
    return table.concat({
        'C2',
        ticket,
        report.instance,
        report.region,
        report.depth,
        report.age,
        report.previous,
        report.count,
        #body,
        sum,
    }, ':')
end

---@param report V2CarryReport
---@param ticket string
---@param cfg V2CarryData
---@param util V2Util
---@return string
function rule.encode(report, ticket, cfg, util)
    assert(configured(cfg, util) and complete(report, cfg, util), 'invalid census')
    local body = table.concat(report.rows, '\n') .. '\n'
    local text = header(report, ticket, body) .. '\n' .. body
    assert(#text <= 16384, 'packet too large')
    return text
end

---@param text string
---@param ticket string
---@param cfg V2CarryData
---@param util V2Util
---@return V2CarryReport
function rule.decode(text, ticket, cfg, util)
    assert(type(text) == 'string' and #text <= 16384 and text:sub(-1) == '\n', 'missing or partial packet')
    local rows, prefix = {}, nil
    for line in text:gmatch('([^\n]*)\n') do
        if not prefix then
            prefix = line
        else
            assert(#rows < cfg.limit and #line > 0 and #line < 128, 'invalid row length or count')
            rows[#rows + 1] = line
        end
    end
    local report = {
        instance = cfg.instance,
        region = cfg.region,
        depth = cfg.depth,
        age = cfg.age,
        previous = cfg.previous,
        count = #rows,
        rows = rows,
    }
    assert(rule.encode(report, ticket, cfg, util) == text, 'mismatched packet')
    return report
end

-- Compare both endpoints of the same battle-local record. Neither a change of
-- occupation nor replacement by a new Basic at identical coordinates counts.
---@class V2CarrySite
---@field id integer
---@field line string
---@field flags string
---@field hp number
---@field x number
---@field rawY number
---@field y number
---@field angle number

---@return V2CarrySite
local function find(rows, cfg, expected)
    local found
    for _, line in ipairs(rows) do
        local key, flags, u, v, angle, health =
            line:match('^(%d+)|B|F2|(0[01]1)|0|([^|]+)|([^|]+)|([^|]+)|([^|]+)|800$')
        if key and math.abs(tonumber(u) - cfg.siteX) <= 1 and math.abs(tonumber(v) - cfg.siteY) <= 1 then
            assert(not found, 'ambiguous X site')
            local face = tonumber(angle)
            assert(math.abs(face - 270) < 0.5 or math.abs(face + 90) < 0.5, 'wrong X facing')
            assert(tonumber(health) == expected and (expected < 800 or flags == '001'), 'wrong X condition')
            found = {
                id = math.floor(assert(tonumber(key))),
                line = line,
                flags = flags,
                hp = tonumber(health),
                x = tonumber(u),
                rawY = tonumber(v),
                y = tonumber(v) - cfg.shift,
                angle = face,
            }
        end
    end
    return assert(found, 'no matching X work')
end

---@param report V2CarryReport
---@param cfg V2CarryData
---@param util V2Util
---@return V2CarrySite
function rule.original(report, cfg, util)
    assert(configured(cfg, util) and complete(report, cfg, util), 'invalid opening')
    return find(report.rows, cfg, 800)
end

---@param opening V2CarryReport
---@param report V2CarryReport
---@param cfg V2CarryData
---@param util V2Util
---@return V2CarrySite
function rule.witness(opening, report, cfg, util)
    local start = rule.original(opening, cfg, util)
    assert(complete(report, cfg, util), 'incomplete battle')
    local target = find(report.rows, cfg, cfg.controlHP)
    -- Reconstruct the closing row using only the permitted change in damage.
    local expected =
        rule.row(start.id, 'B', 'F2', target.flags, false, start.x, start.rawY, start.angle, target.hp, 800)
    assert(target.line == expected, 'changed X work')
    return target
end

---@param state V2CarryState
---@param cfg V2CarryData
---@param round integer
---@param util V2Util
---@return boolean
function rule.valid(state, cfg, round, util)
    if type(state) ~= 'table' or round ~= 0 or not configured(cfg, util) then
        return false
    end
    if state.opening ~= nil then
        for name in pairs(state) do
            if name ~= 'opening' and name ~= 'report' then
                return false
            end
        end
        return (pcall(rule.witness, state.opening, state.report, cfg, util))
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
        state.report = assert(event.payload, 'missing first report')
        state.opening = event.opening
    end
    return state, {}
end

return rule
