-- Keep the complete trench census from one battle. No spatial filter on the old depth.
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

-- Each row: battle-local ID, exact variant, faction, three states,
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

---@class V2CarryWork
---@field id integer
---@field line string
---@field tag string
---@field side string
---@field flags string
---@field occupied boolean
---@field hp number
---@field maximum number
---@field x number
---@field connections? string
---@field peers {peer:integer, key:string}[]
---@field rawY number
---@field angle number

local function known(id, tag, cfg, util)
    return util.integer(id, 1, 2 ^ 31 - 1)
        and id ~= 32767
        and (#tag == 1 or tag:match('^.0[1-5]$'))
        and (cfg.roster or tag:match('^[AB]'))
        and (cfg.ordinary or not tag:match('^[KLDRU]'))
        and (tag:sub(1, 1) ~= 'O' or tag == 'O')
end

-- Share the census key with native revisits. Signed zero is one centre.
local function centre_key(x, y)
    return decimal(x + 0) .. ',' .. decimal(y + 0)
end

---@param row string
---@param cfg V2CarryData
---@param util V2Util
---@return V2CarryWork?
---@return string?
local function check(row, cfg, util)
    if type(row) ~= 'string' or #row >= 128 then
        return nil
    end
    local body, links = row, nil
    if cfg.roster then
        body, links = row:match('^([^#]+)#([%d:,]*)$')
        if not body then
            return nil
        end
    end
    local key, tag, side, flags, occupied, u, v, face, left, full = body:match(
        '^(%d+)|([ABCHMTOKLDRU]%d*)|(F[12])|([01][01][01])|([01])|([^|]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)$'
    )
    local id = tonumber(key) or 0
    -- 32767 is the invalid object handle. No object IDs survive as live references.
    if not known(id, tag, cfg, util) then
        return nil
    end
    local x, y, angle = tonumber(u) or math.huge, tonumber(v) or math.huge, tonumber(face) or math.huge
    local hp, maximum = tonumber(left) or -1, tonumber(full) or -1
    if not measurements(x, y, angle, hp, maximum, cfg) then
        return nil
    end
    if body == rule.row(math.floor(id), tag, side, flags, occupied == '1', x, y, angle, hp, maximum) then
        return {
            id = math.floor(id),
            line = row,
            connections = links,
            peers = {},
            tag = tag,
            side = side,
            flags = flags,
            occupied = occupied == '1',
            hp = hp,
            maximum = maximum,
            x = x,
            rawY = y,
            angle = angle,
        },
            centre_key(x, y)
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

-- Include empty ends explicitly: an absent record is not a free point.
-- Every in-battle local ID remains a label, never a handle in the next VM.
local function edge_key(id, here, peer, there)
    return id .. ':' .. here .. '>' .. peer .. ':' .. there
end

-- Only roster packets include the adjoining emplacements.
local function point_count(tag)
    if tag == 'O' then
        return 0
    end
    return tag:match('^[MTKLDU]') and 1 or 2
end

local function read_edges(work, graph, util)
    local text = assert(work.connections, 'no ends')
    if text == '' then
        return
    end
    local last, seen, degree = '', {}, { [0] = 0, [1] = 0 }
    for edge in (text .. ','):gmatch('([^,]*),') do
        local a, id, b = edge:match('^([01]):([1-9]%d*):([01])$')
        local peer = assert(tonumber(id), 'missing destination')
        assert(util.integer(peer, 1, 2 ^ 31 - 1) and peer ~= work.id and not seen[peer], 'bad neighbour')
        local here = assert(tonumber(a), 'missing end')
        assert(here < point_count(work.tag), 'absent socket')
        degree[here] = degree[here] + 1
        assert(degree[here] <= 8 and edge > last, 'bad order')
        seen[peer], last = true, edge
        local key = edge_key(work.id, a, peer, b)
        graph[key] = edge_key(peer, b, work.id, a)
        work.peers[#work.peers + 1] = { peer = peer, key = key }
    end
end

-- E62: the north-west HQ can change sides in a sweep. The site, not its
-- current owner, identifies the command. Only the opening fixes allegiance.
local function command_site(work, cfg)
    local x, y = math.floor(work.x + 0.5), math.floor(work.rawY + 0.5)
    if x == cfg.homeX and y == cfg.homeY then
        return 'F1'
    end
    assert(x == cfg.awayX and y == cfg.awayY, 'unknown command site')
    return 'F2'
end

local function network(works, util, cfg)
    local graph, commands, comms, firing = {}, {}, 0, 0
    for _, work in ipairs(works) do
        read_edges(work, graph, util)
        local kind = work.tag:sub(1, 1)
        if kind == 'H' then
            local origin = command_site(work, cfg)
            assert(work.tag == 'H' and not commands[origin], 'extra command')
            commands[origin] = true
        elseif kind == 'C' then
            comms = comms + 1
        elseif kind == 'A' or kind == 'B' then
            firing = firing + 1
        end
    end
    assert(commands.F1 and commands.F2, 'partial network')
    -- Only the command crossed to Ornes. Two detached digs need no joints.
    if cfg.depth ~= 3 and not cfg.verdun and not cfg.ordinary then
        assert(comms > 0 and firing > 0 and next(graph), 'partial network')
    end
    for edge, reverse in pairs(graph) do
        assert(graph[reverse] == edge, 'missing return link')
    end
end

---@param report V2CarryReport
---@param cfg V2CarryData
---@param util V2Util
---@param works V2CarryWork[]
local function validate_census(report, cfg, util, works)
    assert(type(report) == 'table' and type(report.rows) == 'table', 'missing census rows')
    assert(util.integer(report.count, 1, cfg.limit), 'invalid work count')
    assert(identity(report, cfg), 'wrong field identity')
    local seen, places, count = {}, {}, 0
    for index, line in pairs(report.rows) do
        assert(util.integer(index, 1, report.count), 'invalid work index')
        local work, point = check(line, cfg, util)
        assert(work and point, 'invalid work row')
        assert(not seen[work.id], 'duplicate work')
        assert(not places[point], 'duplicate centre')
        count, seen[work.id], places[point] = count + 1, true, true
        works[index] = work
    end
    assert(count == report.count, 'missing work row')
    if cfg.roster then
        network(works, util, cfg)
    end
end

-- State and deployment checks need only a verdict. When mailing a packet,
-- let Survey distinguish a broken joint from a missing command or bad row.
local function complete(report, cfg, util, works)
    return (pcall(validate_census, report, cfg, util, works or {}))
end

local function shared(cfg, util)
    return util.integer(cfg.shift, cfg.height + 1, 2 * cfg.height - 2)
        and cfg.shift % 1600 == 0
        and util.integer(cfg.siteX, 1 - cfg.width, cfg.width - 1)
        and util.integer(cfg.siteY, cfg.shift - cfg.height + 1, cfg.height - 1)
end

local function anchors(cfg, util)
    -- F1 and F2 are permanent sites. The Allied command can be north of
    -- the German one; the historical controls below still run south to north.
    if cfg.ordinary then
        return util.integer(cfg.homeX, 1 - cfg.width, cfg.width - 1)
            and util.integer(cfg.awayX, 1 - cfg.width, cfg.width - 1)
            and util.integer(cfg.homeY, 1 - cfg.height, cfg.height - 1)
            and util.integer(cfg.awayY, 1 - cfg.height, cfg.height - 1)
            and cfg.homeY * cfg.awayY < 0
    end
    return util.integer(cfg.homeX, 1 - cfg.width, cfg.width - 1)
        and util.integer(cfg.awayX, 1 - cfg.width, cfg.width - 1)
        and util.integer(cfg.homeY, 1 - cfg.height, -1)
        and util.integer(cfg.awayY, 1, cfg.height - 1)
        and util.integer(cfg.nextX, 1 - cfg.width, cfg.width - 1)
        and util.integer(cfg.nextY, 1 - cfg.height, -1)
        and util.integer(cfg.northX, 1 - cfg.width, cfg.width - 1)
        and util.integer(cfg.northY, 1, cfg.height - 1)
end

-- A German campaign uses the same files backwards. This is a separate
-- first battle, not the old second-field return protocol.
local function reverse_sites(cfg)
    return cfg.shift == 22400
        and cfg.height == 15520
        and cfg.homeX == 4820
        and cfg.homeY == -9980
        and cfg.awayX == 6740
        and cfg.awayY == 12420
        and cfg.nextX == -7660
        and cfg.nextY == -9980
        and cfg.northX == 4820
        and cfg.northY == 12420
end

local function reverse_rules(cfg)
    return cfg.roster == true
        and cfg.limit == 192
        and cfg.restart == true
        and not cfg.held
        and not cfg.recovery
        and not cfg.ornes
        and not cfg.connected
        and cfg.controlHP == 317.5
end

local function reverse(cfg)
    return type(cfg.route) == 'table'
        and cfg.route.start == cfg.instance
        and cfg.route.may == cfg.age
        and cfg.region == 19
        and cfg.depth == 2
        and cfg.previous == 0
        and cfg.age == 17
        and cfg.instance == 'V2_THIONVILLE_EXT_SLICE3_ALLIED_1916'
        and cfg.route.finish == 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916'
        and cfg.route.region == cfg.region
        and cfg.route.june == 18
        and reverse_sites(cfg)
        and reverse_rules(cfg)
end

local function size(cfg)
    if cfg.roster == false then
        return cfg.limit == 128
    end
    if cfg.roster ~= true or cfg.limit ~= 192 or cfg.restart or cfg.connected then
        return false
    end
    -- The old survey has no wound. Only the full three-step network
    -- accepts one, and never with the straight-line or restart protocols.
    return cfg.controlHP == 800 or cfg.controlHP == 401.5 and cfg.shift == 22400 and cfg.shift == cfg.advance
end

local function control(cfg)
    return (cfg.controlHP == 800 or cfg.controlHP == 401.5)
        and (cfg.held == false or cfg.held == true and cfg.restart == true)
        and (cfg.restart == false or cfg.restart == true and cfg.controlHP == 401.5)
        and (
            cfg.connected == false
            or cfg.connected == true and cfg.controlHP == 401.5 and cfg.restart == false
        )
end

local function same_anchors(cfg)
    return cfg.homeX == cfg.nextX
        and cfg.homeY == cfg.nextY
        and cfg.awayX == cfg.northX
        and cfg.awayY == cfg.northY
end

local function later_stage(cfg, route)
    if cfg.depth == 2 then
        return cfg.instance == route.finish and cfg.age == route.june
    end
    return cfg.depth == 3 and cfg.ornes == true and cfg.instance == route.next and cfg.age == route.july
end

-- A separate Store root for the second battle. Its row labels and socket
-- numbers are local to June. Never accept May packets at this boundary.
local function stage(cfg)
    local route = cfg.route
    if type(route) ~= 'table' or route.region ~= cfg.region or route.start == route.finish then
        return false
    end
    if cfg.depth == 1 then
        return cfg.previous == 0 and cfg.instance == route.start and cfg.age == route.may
    end
    return later_stage(cfg, route)
        and cfg.previous == cfg.depth - 1
        and cfg.recovery == true
        and cfg.roster
        and cfg.controlHP == 401.5
        and same_anchors(cfg)
end

-- The paid-turn archive is the second battle, not a second advance.
-- Never let the receiving shape qualify a flipped or stale May packet.
local function held_route(cfg)
    return cfg.instance == 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916'
        and type(cfg.route) == 'table'
        and cfg.route.finish == cfg.instance
        and cfg.route.region == cfg.region
        and cfg.route.june == cfg.age
        and cfg.route.start == 'V2_THIONVILLE_EXT_SLICE3_ALLIED_1916'
        and cfg.route.may == 17
        and cfg.route.july == 19
end

local function returned_field(cfg)
    return cfg.verdun == true
        and cfg.occupation == true
        and cfg.remember == true
        and cfg.depth == 1
        and cfg.previous == 1
        and cfg.age == 18
        and cfg.region == 19
        and cfg.shift == 22400
        and held_route(cfg)
        and cfg.homeX == -7660
        and cfg.homeY == -9980
        and cfg.awayX == 4820
        and cfg.awayY == 12420
        and same_anchors(cfg)
        and reverse_rules(cfg)
end

local function setting(cfg)
    if cfg.verdun == true then
        return reverse(cfg) or returned_field(cfg)
    end
    return not cfg.verdun and stage(cfg) and size(cfg) and control(cfg)
end

-- Player fields come from the matched campaign order. No TEST kit opens
-- this path. Keep each one-shot pair local to its battle, not its month.
local function trial(cfg)
    return cfg.controlHP ~= 800
        or cfg.held
        or cfg.restart
        or cfg.connected
        or cfg.recovery
        or cfg.ornes
        or cfg.verdun
        or cfg.occupation
        or cfg.turning
        or cfg.remember
end

-- Playable half-extents and inner strip edges, not the full terrain raster.
-- The 20x22 fields advance two fewer 1,600-unit lattice periods.
local frames = {
    wide = { width = 13660, height = 15520, clearX = 12540, clearY = -14480, advance = 22400 },
    standard = { width = 12440, height = 15520, clearX = 11080, clearY = -14480, advance = 22400 },
    compact = { width = 12620, height = 13860, clearX = 11580, clearY = -12820, advance = 19200 },
    panoramic = { width = 18620, height = 13660, clearX = 17300, clearY = -12620, advance = 19200 },
    broad = { width = 15740, height = 13860, clearX = 14420, clearY = -12820, advance = 19200 },
    inset = { width = 12620, height = 13860, clearX = 11540, clearY = -12820, advance = 19200 },
    narrow = { width = 12420, height = 15520, clearX = 11060, clearY = -14480, advance = 22400 },
}
local function framed(cfg)
    local bounds = frames[cfg.frame]
    if not bounds then
        return false
    end
    for key, value in pairs(bounds) do
        if cfg[key] ~= value then
            return false
        end
    end
    return cfg.shift == bounds.advance
end

local function campaign(cfg, util)
    if cfg.ordinary == nil then
        return setting(cfg)
    end
    return cfg.ordinary == true
        and not trial(cfg)
        and framed(cfg)
        and cfg.roster == true
        and cfg.limit == 192
        and (cfg.defender == 'Faction1_Strategic' or cfg.defender == 'Faction2_Strategic')
        and util.integer(cfg.maximum, 1, 5)
        and util.integer(cfg.depth, 1, cfg.maximum)
        and util.integer(cfg.previous, 0, 9999)
end

local function configured(cfg, util)
    return type(cfg.instance) == 'string'
        and #cfg.instance <= 64
        and cfg.instance:match('^[A-Z0-9_]+$') ~= nil
        and util.integer(cfg.region, 1, 999)
        and campaign(cfg, util)
        and util.integer(cfg.age, cfg.ordinary and cfg.newBorders == true and 0 or 1, 999)
        and util.integer(cfg.width, 1, 20000)
        and util.integer(cfg.height, 1, 20000)
        and anchors(cfg, util)
        and (cfg.ordinary == true or shared(cfg, util))
end

---@param field table
---@param util V2Util
---@return boolean
function rule.ordinary(field, util)
    return type(field) == 'table' and field.ordinary == true and configured(field, util)
end

---@param defaults V2CarryData
---@param map table
---@param age integer
---@param previous integer
---@param util V2Util
---@return V2CarryData
function rule.battle(defaults, map, age, previous, util)
    assert(not defaults.roster and not defaults.ordinary and not trial(defaults), 'trial field')
    local field = util.copy(defaults)
    field.ordinary, field.roster, field.limit = true, true, 192
    field.instance, field.region, field.depth, field.maximum = map.instance, map.region, map.depth, map.maximum
    field.frame = map.frame == nil and 'wide' or map.frame
    for key, value in pairs(assert(frames[field.frame], 'unknown field size')) do
        field[key] = value
    end
    field.defender, field.shift = map.defender, field.advance
    field.homeX, field.homeY = map.homeX, map.homeY
    field.awayX, field.awayY = map.awayX, map.awayY
    field.age, field.previous = age, previous
    field.newBorders = map.newBorders
    field.early = map.early
    assert(configured(field, util), 'unknown battlefield')
    return field
end

-- Only the temporary transfer may use a long string. Only short header copies may accompany the saved root.
-- A rolling check detects accidental substitutions even when count and length still match.
---@param body string
---@return integer
local function checksum(body)
    local sum = 0
    for i = 1, #body do
        sum = (sum * 257 + body:byte(i)) % 2147483647
    end
    return sum
end

-- Per-row receipts let a damaged save lose one site rather than both armies.
rule.checksum = checksum

-- A completed deployment, not a zero-length list guessed from a missing
-- receipt. Bind the known omissions to this trip in both directions. These
-- rolling sums detect accidental substitutions; they are not authentication.
---@param ticket string
---@param origin string
---@param target string
---@param missing table
---@param util V2Util
---@return string,integer
function rule.gaps(ticket, origin, target, missing, util)
    local ids = {}
    for id, value in pairs(missing) do
        assert(#ids < 192 and value == true and util.integer(id, 1, 2147483647) and id ~= 32767, 'bad omission')
        ids[#ids + 1] = id
    end
    table.sort(ids)
    local payload = table.concat({ ticket, origin, target, table.concat(ids, ',') }, '|')
    local stamp = checksum(payload)
    return stamp .. '|' .. payload, stamp
end

---@param text string
---@param ticket string
---@param origin string
---@param target string
---@param util V2Util
---@return table
function rule.omissions(text, ticket, origin, target, util)
    assert(type(text) == 'string' and #text <= 2300, 'missing landing receipt')
    local tail = assert(text:match('|([%d,]*)$'), 'bad landing receipt')
    local missing = {}
    for token in tail:gmatch('%d+') do
        missing[tonumber(token)] = true
    end
    assert(rule.gaps(ticket, origin, target, missing, util) == text, 'changed landing receipt')
    return missing
end

local function header(report, ticket, body)
    assert(type(ticket) == 'string' and #ticket <= 32 and ticket:match('^[%w_]+$'), 'invalid ticket')
    local sum = checksum(body)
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

local MAX_CHUNK = 16384

local function packet_limit(cfg)
    -- 192-work ordinary rosters with quantized floats and links can exceed 16 KiB;
    -- allow up to two 16 KiB KV chunks while keeping 128-work trials at 16 KiB.
    return cfg.limit == 192 and (MAX_CHUNK * 2) or MAX_CHUNK
end

---@param name string
---@return string
function rule.chunk_key(name)
    return name .. '.2'
end

---@param text string
---@return string, string?
function rule.split(text)
    assert(type(text) == 'string' and #text <= MAX_CHUNK * 2, 'packet too large')
    if #text <= MAX_CHUNK then
        return text, nil
    end
    return text:sub(1, MAX_CHUNK), text:sub(MAX_CHUNK + 1)
end

---@param first string?
---@param second string?
---@return string?
function rule.join(first, second)
    if second == nil then
        return first
    end
    assert(
        type(first) == 'string'
            and type(second) == 'string'
            and #first == MAX_CHUNK
            and #second > 0
            and #second <= MAX_CHUNK,
        'missing or partial packet'
    )
    return first .. second
end

---@param report V2CarryReport
---@param ticket string
---@param cfg V2CarryData
---@param util V2Util
---@return string
function rule.encode(report, ticket, cfg, util)
    assert(configured(cfg, util), 'invalid census configuration')
    validate_census(report, cfg, util, {})
    local body = table.concat(report.rows, '\n') .. '\n'
    local text = header(report, ticket, body) .. '\n' .. body
    assert(#text <= packet_limit(cfg), 'packet too large')
    return text
end

-- Two field receipts, not a second copy of either packet. Bind both halves to
-- one return ticket. The rolling checks are for accidental changes only.
---@param state V2CarryState
---@param ticket string
---@param cfg V2CarryData
---@param util V2Util
---@return string, string
function rule.stamps(state, ticket, cfg, util)
    assert(
        (cfg.ordinary or cfg.restart or cfg.roster and cfg.controlHP == 401.5)
            and state.opening
            and state.report,
        'missing restart field'
    )
    local function stamp(report)
        local line = rule.encode(report, ticket, cfg, util):match('^[^\n]+')
        assert(line and #line < 128, 'oversized header')
        return line
    end
    return stamp(state.opening), stamp(state.report)
end

---@param text string
---@param ticket string
---@param cfg V2CarryData
---@param util V2Util
---@return V2CarryReport
function rule.decode(text, ticket, cfg, util)
    assert(
        type(text) == 'string' and #text <= packet_limit(cfg) and text:sub(-1) == '\n',
        'missing or partial packet'
    )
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

---@param report V2CarryReport
---@param cfg V2CarryData
---@param util V2Util
---@return V2CarryWork[]
local function census(report, cfg, util)
    local works = {}
    assert(configured(cfg, util) and complete(report, cfg, util, works), 'incomplete battle')
    return works
end
rule.census = census

-- Examine explicit attachment records only. A straight Basic has two points,
-- numbered in native order. Its endpoints may have branches, not just a pair.
local function dense(rows, limit, util)
    assert(type(rows) == 'table', 'unknown links')
    local count = 0
    for index in pairs(rows) do
        assert(util.integer(index, 1, limit), 'bad link index')
        count = count + 1
    end
    for index = 1, count do
        assert(type(rows[index]) == 'table', 'missing link record')
    end
    return count
end

local function contacts(rows, source, util, expected)
    assert(dense(rows, 2, util) == (expected or 2), 'missing endpoint')
    local result = {}
    for index, point in ipairs(rows) do
        assert(point.point == index - 1, 'wrong order')
        local count = dense(point.links, 8, util)
        for _, other in ipairs(point.links) do
            local id = other.id
            assert(util.integer(id, 1, 2 ^ 31 - 1) and id ~= 32767 and id ~= source, 'bad attachment')
            assert(not result[id] and util.integer(other.point, 0, 7), 'ambiguous attachment')
            result[id] = { here = point.point, there = other.point, count = count }
        end
    end
    return result
end

-- Canonical per-work point list. Reverse edges are checked once the whole field is present.
---@param id integer
---@param rows table
---@param util V2Util
---@param tag? string
---@return string
function rule.ends(id, rows, util, tag)
    local edges = {}
    for other, edge in pairs(contacts(rows, id, util, point_count(tag or 'B'))) do
        assert(edge.there <= 1, 'unsupported point')
        edges[#edges + 1] = edge.here .. ':' .. other .. ':' .. edge.there
    end
    table.sort(edges)
    return '#' .. table.concat(edges, ',')
end

-- Only the player reader can discard an individually refused work. Never
-- turn a missing closing object into a death or relax packet validation.
---@param line string
---@param field V2CarryData
---@param util V2Util
---@return V2CarryWork
function rule.read_work(line, field, util)
    local work = assert(check(line, field, util), 'bad measurements')
    read_edges(work, {}, util)
    return work
end

-- During a rebuild inspect only the centre, then the centre and west.
-- The other end must stay free for the next work. A complete line always
-- goes through joints(), including the outboard attachment check.
---@param ids table<integer, integer>
---@param readings table<integer, table>
---@param util V2Util
---@return string
function rule.partial(ids, readings, util)
    local function ends(i)
        local id = ids[i]
        assert(util.integer(id, 1, 2 ^ 31 - 1) and id ~= 32767, 'unknown new work')
        return contacts(readings[i], id, util)
    end
    local centre = ends(2)
    assert(not ids[3], 'complete line')
    if ids[1] == nil then
        assert(next(centre) == nil, 'blocked centre')
        return ''
    end
    local west = ends(1)
    local a, b = centre[ids[1]], west[ids[2]]
    assert(a and b and a.here == b.there and b.here == a.there, 'wrong first joint')
    centre[ids[1]], west[ids[2]] = nil, nil
    assert(next(centre) == nil and next(west) == nil, 'new branch')
    return a.here .. ':' .. a.there
end

-- Compare the joints, not the neighbouring IDs (those change between fields).
-- Keep the outside attachments separate. Never mistake this three-work control
-- for permission to disconnect the rest of a defender's network.
---@param ids integer[]
---@param readings table[]
---@param util V2Util
---@return string
---@return string[]
function rule.joints(ids, readings, util)
    local points = {}
    for i = 1, 3 do
        local id = ids[i]
        assert(util.integer(id, 1, 2 ^ 31 - 1) and id ~= 32767 and not points[id], 'bad source')
        points[id] = contacts(readings[i], id, util)
    end
    local centre = points[ids[2]]
    local joints, outside = {}, {}
    for _, i in ipairs({ 1, 3 }) do
        local wing = points[ids[i]]
        local a, b = centre[ids[i]], wing[ids[2]]
        assert(a and b and a.count == 1 and b.count == 1, 'absent or branched joint')
        assert(a.here == b.there and b.here == a.there, 'one-way joint')
        joints[#joints + 1] = a.here .. ':' .. a.there
        for id, edge in pairs(wing) do
            if id ~= ids[2] then
                assert(not points[id], 'loop in line')
                outside[#outside + 1] = i .. ':' .. edge.here .. '>' .. id .. ':' .. edge.there
            end
        end
    end
    table.sort(outside)
    return table.concat(joints, '/'), outside
end

-- First push only. Match by local ID within this battle, never between fields.
-- The opening side is the origin even if an enemy company later takes the work.
local function same_design(first, last)
    return last
        and first.tag == last.tag
        and first.x == last.x
        and first.rawY == last.rawY
        and first.angle == last.angle
        and first.maximum == last.maximum
end

local function same_site(first, last)
    return same_design(first, last) and first.connections == last.connections
end

local function dead(work)
    local destroyed = work.flags:sub(1, 1) == '1'
    assert(destroyed == (work.hp == 0), 'uncertain destruction')
    assert(not destroyed or not work.occupied and work.flags:sub(3) == '0', 'inhabited ruin')
    return destroyed
end

---@class V2CarryCrossing
---@field original V2CarryWork
---@field final V2CarryWork
---@field y number
---@field destroyed boolean

---@class V2SharedGround
---@field works V2CarryCrossing[]
---@field inside string[]
---@field outside string[]
---@field command integer
---@field hostile? integer
---@field withdrawn? table<integer,string>

local function returning(cfg)
    return cfg.depth == 2 and not cfg.verdun
end

local function arrival(cfg)
    if cfg.verdun then
        return cfg.northX, cfg.northY
    end
    return cfg.nextX, cfg.nextY
end

---@param works V2CarryCrossing[]
---@param selected table<integer,integer|boolean>
---@param command integer
---@param hostile? integer
---@param omitted? table
---@return V2SharedGround
function rule.boundary(works, selected, command, hostile, omitted)
    -- Both directed records have already been checked. Keep one copy per
    -- joint, starting inside C. An outside edge is never a free socket.
    local inside, outside = {}, {}
    for _, site in ipairs(works) do
        local work = site.original
        for _, edge in ipairs(work.peers) do
            if not selected[edge.peer] then
                if not (omitted and omitted[edge.peer]) then
                    outside[#outside + 1] = edge.key
                end
            elseif work.id < edge.peer then
                inside[#inside + 1] = edge.key
            end
        end
    end
    table.sort(inside)
    table.sort(outside)
    return { works = works, inside = inside, outside = outside, command = command, hostile = hostile }
end

-- First grow from the captured command. A disconnected firing line needs
-- its own seed. Communications need a real neighbour, not a coordinate guess.
local function priority(work, built)
    assert(point_count(work.tag) == 2, 'withdrawn work')
    for _, edge in ipairs(work.peers) do
        if built[edge.peer] then
            return work.tag:match('^C') and 2 or 1
        end
    end
    if work.tag:match('^[AB]') then
        return 4
    end
end

---@param sites V2SharedGround
---@return V2CarryCrossing[]
local function sequence(sites)
    local order, built = {}, { [sites.command] = true }
    local remaining = {}
    for _, site in ipairs(sites.works) do
        if site.original.id == sites.hostile then
            built[site.original.id] = true
        elseif site.original.id ~= sites.command then
            remaining[#remaining + 1] = site
        end
    end
    while #remaining > 0 do
        local choice, best = nil, 6
        for i, site in ipairs(remaining) do
            local rank = priority(site.original, built)
            if rank and rank < best then
                choice, best = i, rank
            end
        end
        assert(choice, 'unanchored branch')
        local site = table.remove(remaining, choice)
        order[#order + 1] = site
        built[site.original.id] = true
    end
    return order
end
rule.sequence = sequence

-- Compare the entire live prefix, including free ends and both directions of
-- every established connection. May IDs are labels, never placement handles.
---@param work V2CarryWork
---@param ids table<integer,integer>
---@return string
local function present(work, ids)
    local expected = {}
    for _, edge in ipairs(work.peers) do
        local other = ids[edge.peer]
        if other then
            local a, b = edge.key:match(':(%d)>' .. edge.peer .. ':(%d)$')
            expected[#expected + 1] = a .. ':' .. other .. ':' .. b
        end
    end
    table.sort(expected)
    return table.concat(expected, ',')
end

rule.present = present

local function file_command(live, x, y)
    assert(live, 'missing work')
    assert(math.abs(live.x - x) <= 0.04 and math.abs(live.rawY - y) <= 0.04, 'missed file HQ')
end

local function condition(work, live, state, pristine)
    local hp, flags = state.hp, state.flags
    if pristine and hp < work.maximum then
        hp, flags = work.maximum, '00' .. state.flags:sub(3)
    end
    assert(live.hp == hp and live.maximum == work.maximum and live.flags == flags, 'wrong damage')
end

-- Only after pristine can stock deployment man a restored German work
-- or build onto it. A fresh peer must be in this census of northern orders.
local function defending(cfg, side, phase)
    return returning(cfg) and side == 'F2' and phase ~= 'build' and phase ~= 'pristine'
end

local function inherited(live, extra, util)
    if not extra then
        return live.connections
    end
    read_edges(live, {}, util)
    local prior = {}
    for _, edge in ipairs(live.peers) do
        if not extra[edge.peer] then
            prior[#prior + 1] = edge.key:match('^%d+:(.+)$'):gsub('>', ':')
        end
    end
    return table.concat(prior, ',')
end

local function garrison(work, live, cfg, phase)
    local side = cfg.verdun and 'F2' or returning(cfg) and work.side or 'F1'
    local guarded = cfg.verdun and work.tag == 'H' and (phase == 'begin' or phase == 'battle')
        or cfg.recovery and (phase == 'battle' or defending(cfg, side, phase))
    assert(live.side == side and (guarded or not live.occupied), 'wrong garrison')
end

-- One quantisation on landing, never again. Keep the first observed centre
-- only in this validator. The original unrounded request stays in the packet.
local function compare(site, live, first, damaged, cfg, phase)
    local work = site.original
    local state = damaged and site.final or work
    local dx, dy = live.x - work.x, live.rawY - site.y
    assert(math.abs(dx) <= 0.04 and math.abs(dy) <= 0.04, 'missed site')
    assert(not first or live.id == first.id and live.x == first.x and live.rawY == first.rawY, 'drift')
    assert(live.tag == work.tag and live.angle == work.angle, 'changed design')
    garrison(work, live, cfg, phase)
    if phase == 'battle' and cfg.depth == 3 and work.tag == 'H' then
        assert(not dead(live) and live.maximum == work.maximum, 'lost command')
    else
        condition(work, live, state, (cfg.verdun or returning(cfg)) and not damaged)
    end
    return dx, dy
end

-- The pristine census fixes both the identity and every free end. Later,
-- only a *new* northern order may attach. Missing restored contacts and
-- subsequent changes to German trenches require separate order evidence.
local function compare_later(t, site, live, first, ids)
    local work = site.original
    local prior = present(work, ids)
    local different = not live
    if live then
        assert(first.id == live.id and live.side == 'F2', 'changed defender')
        local kept = inherited(live, t.extra or {}, t.util)
        if kept ~= prior then
            for edge in kept:gmatch('[^,]+') do
                assert((',' .. prior .. ','):find(',' .. edge .. ',', 1, true), 'new internal joint')
            end
            different = true
        end

        -- Extra contacts and occupation alone are not replacements.
        different = different
            or not same_design(first, live)
            or first.hp ~= live.hp
            or first.flags ~= live.flags
    end
    if different then
        t.note(first.line, live and live.line or '-')
    end
end

-- Only after the strict June handover can a real fight change the two
-- restored Basics. Record losses separately, never forgive drift or repair.
local function combat(live, first, note)
    if live then
        assert(live.id == first.id and same_site(first, live), 'drift')
        assert(live.hp <= first.hp, 'healed dig')
        if first.line == live.line then
            return
        end
    end
    note(first.line, live and live.line or '-')
end

-- Feed back one row per May label, not just the last handle returned. After
-- the direct reads, require five independent field censuses. Spend the check
-- before parsing so a mismatch cannot be repaired by retrying it.
---@param sites V2SharedGround
---@param cfg V2CarryData
---@param util V2Util
---@param note? fun(before:string, after:string)
---@return fun(phase:string, rows:table<integer,string>, extra?:table<integer,boolean>):integer?, number?, number?
function rule.muster(sites, cfg, util, note)
    assert(configured(cfg, util) and cfg.roster, 'not a roster')
    local order = sequence(sites)
    local function prepend(key)
        for _, site in ipairs(sites.works) do
            if site.original.id == key then
                table.insert(order, 1, site)
                return
            end
        end
        error('no such command')
    end
    if returning(cfg) then
        prepend(assert(sites.hostile, 'missing German command'))
    end
    prepend(sites.command)
    assert(
        #order == #sites.works
            and (#order > 1 or cfg.depth == 3)
            and #sites.outside == 0
            and order[1].original.id == sites.command,
        'open network'
    )
    local restored = { immediate = true, settled = true, begin = true, battle = true }
    local after = {
        pristine = 'ready',
        ready = 'immediate',
        immediate = 'settled',
        settled = cfg.verdun and 'begin' or 'battle',
        begin = 'battle',
    }
    ---@type string?
    local expected = 'build'
    local count, first = 0, {}
    local changed, largest = 0, 0
    local function readings(rows, additions, later)
        local n, current, ids, used = 0, {}, {}, {}
        for key, row in pairs(rows) do
            local live = assert(check(row, cfg, util), 'bad reading')
            assert(not used[live.id] and not (additions and additions[live.id]), 'duplicate handle')
            current[key], ids[key], used[live.id] = live, live.id, true
            n = n + 1
        end
        assert(later or n == count, 'wrong count')
        if later then
            for key, old in pairs(first) do
                assert(not (additions and additions[old.id]), 'reused ID')
                ids[key] = old.id
            end
        end
        return current, ids, n
    end
    local function enemy_order(later, site, wound, phase)
        return later
            and site.original.side == 'F2'
            and not (wound and (phase == 'immediate' or phase == 'ready'))
    end
    local function anchor(key, live)
        if key == sites.command then
            file_command(live, arrival(cfg))
        elseif key == sites.hostile then
            file_command(live, cfg.northX, cfg.northY)
        end
    end
    local function verify(phase, additions, later, current, ids)
        local dx, dy
        for i = 1, count do
            local site = order[i]
            local key = site.original.id
            local live = current[key]
            current[key] = nil
            anchor(key, live)
            local wound = (cfg.ornes or cfg.verdun) and site.final.hp < site.final.maximum
            if cfg.verdun and later and key ~= sites.command then
                combat(live, first[key], note)
            elseif enemy_order(later, site, wound, phase) then
                if key == sites.hostile then
                    compare(site, live, first[key], restored[phase], cfg, phase)
                end
                compare_later({ note = note, extra = additions, util = util }, site, live, first[key], ids)
            else
                assert(live, 'missing work')
                dx, dy = compare(site, live, first[key], restored[phase], cfg, phase)
                local extra = defending(cfg, live.side, phase) and additions or nil
                assert(inherited(live, extra, util) == present(site.original, ids), 'changed joint')
            end
            if not first[key] or phase == 'pristine' or wound and phase == 'immediate' then
                first[key] = live
            end
        end
        assert(not next(current), 'wrong count')
        return dx, dy
    end
    return function(phase, rows, additions)
        local pending = expected
        expected = nil
        assert(pending and phase == pending, 'wrong census')
        local building = phase == 'build'
        if building then
            count = count + 1
        end
        local later = note and (defending(cfg, 'F2', phase) or cfg.verdun and phase == 'battle')
        local current, ids, n = readings(rows, additions, later)
        local dx, dy = verify(phase, additions, later, current, ids)
        if building then
            if dx ~= 0 or dy ~= 0 then
                changed = changed + 1
                largest = math.max(largest, math.abs(dx), math.abs(dy))
            end
            expected = count == #order and 'pristine' or 'build'
            return order[count].original.id, dx, dy
        end
        expected = after[phase]
        if phase == 'settled' or phase == 'battle' then
            return n, changed, largest
        end
    end
end

-- Only the stock east-west pairs. Oblique variants remain in the survey,
-- but their opposite footprints and socket order have not been confirmed.
---@param work V2CarryWork
---@param heading string
---@param chain {south:number, north:number}
---@return string?, number?
function rule.opposite(work, heading, chain)
    if work.occupied ~= false or work.maximum ~= 800 or work.hp <= 0 or work.hp > work.maximum then
        return
    end
    local base = work.tag:match('^([AB])')
    if base and heading == 'north' and work.tag == base and work.angle == chain.south then
        return base .. '03', chain.north
    end
    if base and heading == 'south' and work.tag == base .. '03' and work.angle == chain.north then
        return base, chain.south
    end
end

local function near(work, x, y, margin)
    return math.abs(work.x - x) <= margin and math.abs(work.rawY - y) <= margin
end

-- Deployment-only receipts. Facing determines whether a paid order was
-- honoured, never whether the player captured this work in the first place.
local function receipt(old, measured, turned, heading, chain)
    assert(not measured.occupied and old.side == measured.side, 'wrong custodian')
    condition(old, measured, old, false)
    -- Only the creation may snap. Begin uses this exact measurement.
    assert(near(measured, old.x, old.rawY, 0.04), 'moved work')
    if turned == false then
        assert(old.tag == measured.tag and old.angle == measured.angle, 'failed restoration')
        return
    end
    local tag, angle = rule.opposite(old, heading, chain)
    assert(turned == true and measured.tag == tag, 'wrong tier')
    assert(measured.angle == angle, 'not reversed')
end

-- Links are directed. A turned neighbour also swaps *its* socket number.
local function preserved(old, current, slots)
    local expected = {}
    for _, edge in ipairs(old.peers) do
        local other = assert(slots[edge.peer], 'unknown original')
        local a, b = edge.key:match(':(%d)>%d+:(%d)$')
        if current.turned then
            a = 1 - tonumber(a)
        end
        if other.turned then
            b = 1 - tonumber(b)
        end
        expected[edge_key(current.work.id, a, other.work.id, b)] = true
    end
    return expected
end

---@param cfg V2CarryData
---@param util V2Util
---@return V2CarryData
function rule.receiving(cfg, util)
    -- The receiving VM reports its new instance/age; it cannot submit the
    -- source report even if the game happens to recycle every object ID.
    local field = util.copy(cfg)
    field.instance, field.depth = cfg.route.finish, cfg.verdun and 1 or 2
    field.previous, field.age = cfg.previous + 1, cfg.route.june
    field.homeX, field.homeY = cfg.nextX, cfg.nextY
    field.awayX, field.awayY = cfg.northX, cfg.northY
    return field
end

---@param report V2CarryReport
---@param field V2CarryData
---@param util V2Util
---@return V2CarryWork[]
function rule.fieldworks(report, field, util)
    local measured = {}
    assert(complete(report, field, util, measured), 'incomplete deployment')
    return measured
end

local function continuity(slot, slots, measured)
    local links = preserved(slot.original, slot, slots)
    for _, edge in ipairs(measured.peers) do
        links[edge.key] = nil
    end
    assert(not next(links), 'lost contact')
end

-- Crossing and recapture have their own rules. Here the same ground was
-- held, and stock has already rebuilt it. Ignore battle-local IDs, manning
-- and stock healing; never prescribe a health change, placement or fee.
local function held_site(work, field)
    if work.tag == 'H' then
        assert(command_site(work, field) == work.side, 'disputed command')
    end
    return centre_key(work.x, work.rawY)
end

local function health_change(previous, live)
    assert(not dead(previous) and not dead(live), 'unsupported ruin')
    if previous.hp == live.hp then
        condition(previous, live, previous, false)
        return false
    end
    condition(previous, live, previous, true)
    return true
end

local function stock_heal(previous, live)
    assert(live and same_design(previous, live) and previous.side == live.side, 'changed site')
    return health_change(previous, live)
end

-- Caller must first prove continuity, settled stars and both campaign ages.
-- Compare complete rosters *before* purchasing anything on the next visit.
---@param closing V2CarryReport
---@param opening V2CarryReport
---@param field V2CarryData
---@param age integer
---@param util V2Util
---@return integer matched
---@return integer healed
function rule.repeat_visit(closing, opening, field, age, util)
    assert(not field.ordinary or configured(field, util), 'invalid source field')
    local earliest = field.ordinary and field.age or field.age + 1
    assert(field.roster and util.integer(age, earliest, field.ordinary and 999 or 9999), 'not a later visit')
    local incoming = util.copy(field)
    incoming.previous, incoming.age = field.previous + 1, age
    assert(not field.ordinary or configured(incoming, util), 'out of campaign range')
    local prior = rule.fieldworks(closing, field, util)
    local current = rule.fieldworks(opening, incoming, util)
    assert(#prior == #current, 'changed roster')
    local places, slots, healed = {}, {}, 0
    for _, work in ipairs(current) do
        places[held_site(work, incoming)] = work
    end
    for _, old in ipairs(prior) do
        local live = places[held_site(old, field)]
        if stock_heal(old, live) then
            healed = healed + 1
        end
        slots[old.id] = { original = old, work = live }
    end
    for _, slot in pairs(slots) do
        assert(#slot.original.peers == #slot.work.peers, 'changed ends')
        continuity(slot, slots, slot.work)
    end
    return #prior, healed
end

-- P212a: a fully healed *paid* work may need its damage reapplied at
-- Begin. Never accept a partial heal, or relax a quote or an unpaid site.
local function opening_damage(slot, w, manned)
    local expected = slot.work
    if manned == expected.id then
        assert(slot.turned and w.occupied and #w.peers == 0, 'not a manned turn')
        stock_heal(expected, w)
    else
        condition(expected, w, expected, false)
    end
end

local function deployed(slots, report, cfg, util, manned)
    local field = rule.receiving(cfg, util)
    local measured = rule.fieldworks(report, field, util)
    local index, captured = {}, {}
    for _, work in ipairs(measured) do
        if work.tag == 'H' then
            assert(command_site(work, field) == work.side, 'wrong opening command')
        end
        index[work.id] = work
    end
    for _, slot in pairs(slots) do
        local expected = slot.work
        assert(slot.original == expected or not index[slot.original.id], 'retired ID in use')
        local w = index[expected.id]
        assert(w and same_design(expected, w) and expected.side == w.side, 'lost capture')
        opening_damage(slot, w, manned)
        continuity(slot, slots, w)
        if slot.captured then
            captured[w.id] = w
        end
    end
    return captured, index
end

local function handover(sites, cfg, rows, util, player)
    local side = cfg.verdun and 'F2' or 'F1'
    local heading = cfg.verdun and 'south' or 'north'
    local slots, used, offered = {}, {}, {}
    for _, site in ipairs(sites.works) do
        local old = site.original
        local w = assert(check(rows[old.id], cfg, util), 'no transfer')
        used[w.id] = true
        read_edges(w, {}, util)
        local slot = { original = w, work = w, captured = false, turned = false }
        slots[w.id] = slot
        if old.side ~= side and not site.destroyed and rule.opposite(w, heading, cfg.chain) then
            assert(not dead(w) and w.side == side and not w.occupied, 'not delivered')
            slot.captured, offered[w.id] = true, util.copy(w)
        end
    end
    local open = true
    local function replacement(id, measured, turned)
        local slot = slots[id]
        assert(slot and slot.captured and slot.work == slot.original, 'not captured')
        assert(type(measured) == 'table', 'bad receipt')
        local new = assert(check(measured.line, cfg, util), 'bad receipt')
        assert(not used[new.id] and new.id == measured.id, 'reused handle')
        receipt(slot.original, new, turned, heading, cfg.chain)
        return { original = slot.original, work = new, captured = true, turned = turned }
    end
    local function survey(report, id, measured, turned)
        assert(open, 'closed transfer')
        local pending = slots
        if id then
            -- Do not mutate custody on a quote, failed census or failed debit.
            pending = {}
            for key, slot in pairs(slots) do
                pending[key] = slot
            end
            pending[id] = replacement(id, measured, turned)
        end
        local _, index = deployed(pending, report, cfg, util)
        return index
    end
    local function changed(id, measured, turned)
        assert(open, 'closed transfer')
        open = false
        local slot = replacement(id, measured, turned)
        slots[id], used[slot.work.id] = slot, true
        open = true
        return true
    end
    local function manned(report, id)
        assert(open and cfg.remember and id, 'not a held deployment')
        local captured = deployed(slots, report, cfg, util, id)
        return assert(captured[id], 'missing manned site')
    end
    local function begin(report)
        assert(open, 'closed transfer')
        open = false
        return (deployed(slots, report, cfg, util))
    end
    return {
        player = player,
        side = side,
        heading = heading,
        works = offered,
        changed = changed,
        survey = survey,
        manned = manned,
        begin = begin,
    }
end

---@class V2CarrySeat
---@field player integer
---@field side string
---@field heading string
---@field works table<integer,V2CarryWork>
---@field changed fun(id:integer, measured:{id:integer,line:string}, turned:boolean):boolean
---@field survey fun(report:V2CarryReport, id?:integer, measured?:table, turned?:boolean):table<integer,V2CarryWork>
---@field manned fun(report:V2CarryReport,id:integer):V2CarryWork
---@field begin fun(report:V2CarryReport):table<integer,V2CarryWork>

-- Separate path for a human deployment. Settlement spends the old muster;
-- after a sale its stable-ID battle check would refer to the retired work.
---@param sites V2SharedGround
---@param cfg V2CarryData
---@param util V2Util
---@param player integer
---@return fun(phase:string, rows:table<integer,string>):integer?, number?, number?, V2CarrySeat?
function rule.delivery(sites, cfg, util, player)
    assert(cfg.verdun or cfg.depth == 1 and cfg.shift == cfg.advance, 'not an advance')
    -- A player also has a signed engine handle with the invalid sentinel.
    assert(util.integer(player, 1, 2 ^ 31 - 1) and player ~= 32767, 'wrong seat')
    -- This is an ephemeral graph, larger than a Store root. Each work fits
    -- independently, and only a closed network can pass muster.
    local ground_copy = { works = {}, command = sites.command, inside = {}, outside = util.copy(sites.outside) }
    for i, site in ipairs(sites.works) do
        ground_copy.works[i] = util.copy(site)
    end
    sites, cfg = ground_copy, util.copy(cfg)
    local verify = rule.muster(sites, cfg, util)
    local sealed = false
    return function(phase, rows)
        assert(not sealed, 'already delivered')
        local id, x, y = verify(phase, rows)
        if phase == 'settled' then
            sealed = true
            return id, x, y, handover(sites, cfg, rows, util, player)
        end
        return id, x, y
    end
end

local function shape(state)
    for name in pairs(state) do
        if name ~= 'opening' and name ~= 'report' then
            return false
        end
    end
    return true
end

-- The campaign decides who holds a region. A company in an enemy HQ at
-- ceasefire changes the raw census, not the home side of that anchor.
local function archive(state, field, util)
    local first, last = census(state.opening, field, util), census(state.report, field, util)
    local started, centres, survivors = {}, {}, {}
    for _, work in ipairs(first) do
        if work.tag == 'H' then
            assert(command_site(work, field) == work.side and not dead(work), 'invalid opening command')
        end
        started[work.id] = work
        centres[centre_key(work.x, work.rawY)] = work
    end
    for _, work in ipairs(last) do
        local prior = started[work.id]
        local point = centre_key(work.x, work.rawY)
        local old = centres[point]
        local lost = dead(work)
        if prior then
            assert(prior == old, 'moved work')
        end
        if work.tag == 'H' or old and old.tag == 'H' then
            assert(prior and same_design(prior, work) and not lost, 'missing command')
        end
        if old then
            assert(not dead(old) or lost, 'revived wreck')
            -- An upgrade may have a fresh ID. Its final centre is present;
            -- never infer a wreck from a gap in either list.
            centres[point] = nil
        end
        if not lost then
            survivors[work.id] = work.id
        end
    end
    assert(not next(centres), 'unaccounted work')
    return last, survivors, first
end

-- Read the two checked censuses without assuming anyone won. No destination,
-- settlement, authority to place or state change follows from this read.
---@param state V2CarryState
---@param field V2CarryData
---@param util V2Util
---@return V2CarryWork[],table<integer,integer>,V2CarryWork[]
function rule.survivors(state, field, util)
    assert(field.ordinary == true and configured(field, util), 'invalid source field')
    assert(shape(state), 'unexpected records')
    return archive(state, field, util)
end

local function settled_side(reading, field, loss)
    assert(reading.dest == field.region and reading.maximum == field.maximum, 'unrelated battle')
    assert(reading.stars == field.maximum - field.depth + 1 - loss, 'wrong settlement')
    assert(reading.defender == field.defender, 'wrong defender')
    local attacker = field.defender == 'Faction1_Strategic' and 'Faction2_Strategic' or 'Faction1_Strategic'
    assert(reading.attacker == attacker, 'wrong attacker')
end

local function tactical(state, field, facts, util, loss)
    assert(shape(state), 'unexpected records')
    assert(field.ordinary == true and facts.continuous == true, 'missing history')
    assert(facts.result == 'battle' and facts.confirmed == true, 'unconfirmed tactical battle')
    settled_side(facts.before, field, 0)
    settled_side(facts.settled, field, loss)
    return archive(state, field, util)
end

-- Only a real one-star advance. Auto-resolve never supplies a new trench list.
---@param state V2CarryState
---@param field V2CarryData
---@param facts table
---@param target V2CarryData
---@param util V2Util
---@return V2CarryWork[],table<integer,integer>,V2CarryWork[]
function rule.departure(state, field, facts, target, util)
    assert(target.ordinary and configured(target, util), 'invalid destination')
    assert(facts.age == field.age and facts.previous == field.previous, 'wrong receipt')
    local a, b = facts.before, facts.settled
    if a.instance ~= nil or b.instance ~= nil then
        assert(
            a.instance == field.instance and a.age == field.age and a.previous == field.previous,
            'unmatched source'
        )
        assert(
            b.instance == target.instance and b.age == target.age and b.previous == target.previous,
            'unmatched arrival'
        )
    end
    assert(facts.holder == facts.before.attacker, 'uncertain capture')
    assert(field.depth < field.maximum, 'last star')
    return tactical(state, field, facts, util, 1)
end

local function retained_line(state, field, util, works, ids)
    local result = util.copy(state.report)
    local rows = {}
    for _, work in ipairs(works) do
        if ids[work.id] then
            local side = work.tag == 'H' and command_site(work, field) or work.side
            local body = rule.row(
                work.id,
                work.tag,
                side,
                work.flags,
                false,
                work.x,
                work.rawY,
                work.angle,
                work.hp,
                work.maximum
            )
            rows[#rows + 1] = body .. '#' .. present(work, ids)
        end
    end
    result.rows, result.count = rows, #rows
    census(result, field, util)
    return result
end

local function hold(state, field, facts, util)
    return retained_line(state, field, util, tactical(state, field, facts, util, 0))
end

-- Centre identifies an old work, not the ID assigned by this battle. A
-- possible move is a diagnostic only: never adopt an extra as a survivor.
local function assign(prior, current)
    local sites, now, old = {}, {}, {}
    for _, w in ipairs(prior) do
        sites[centre_key(w.x, w.rawY)] = w.id
    end
    local extras = {}
    for _, w in ipairs(current) do
        local id = sites[centre_key(w.x, w.rawY)]
        if id then
            now[id], old[w.id] = w, id
        else
            extras[#extras + 1] = w
        end
    end
    return now, old, extras
end

local function compare_site(before, after, labels)
    local old, new = before.tag:sub(1, 1), after.tag:sub(1, 1)
    local upgrade = old == 'B' and new == 'A' and before.maximum == 800
    if (old ~= new and not upgrade) or before.maximum ~= after.maximum then
        return 'changed'
    elseif before.tag:sub(2) ~= after.tag:sub(2) or before.angle ~= after.angle then
        return 'turned'
    elseif before.side ~= after.side then
        return 'side'
    end
    local ok, healed = pcall(health_change, before, after)
    if not ok then
        return 'damage'
    end
    -- Ignore links to new works only. Every contact between survivors must
    -- still have the same endpoints (and no new old-to-old link).
    if before.connections ~= present(after, labels) then
        return 'joint'
    end
    return upgrade and 'upgraded' or healed and 'healed' or 'matched', healed
end

local function missing(lines, w, extras)
    lines[#lines + 1] = 'missing ' .. w.id
    local alternative
    for _, extra in ipairs(extras) do
        if extra.tag == w.tag and extra.side == w.side and extra.angle == w.angle then
            if alternative then
                return
            end
            alternative = extra.id
        end
    end
    if alternative then
        lines[#lines + 1] = 'moved? ' .. w.id .. ' ' .. alternative
    end
end

-- No inference from count alone. A cold return can include new enemy orders
-- alongside the restored network. Produce all differences before deciding.
---@param pair V2CarryState
---@param field V2CarryData
---@param live V2CarryReport
---@param util V2Util
---@param target? V2CarryData # Rebound from the verified route by Survey, never from the report.
---@return {expected:integer,matched:integer,healed:integer,notes:string[]}
function rule.audit(pair, field, live, util, target)
    assert(shape(pair) and field.ordinary and live.age >= field.age, 'not a later observation')
    local line = retained_line(pair, field, util, archive(pair, field, util))
    local incoming = util.copy(field)
    incoming.age, incoming.previous = live.age, field.previous + 1
    if target then
        assert(
            target.region == field.region and target.depth == field.depth and target.defender == field.defender,
            'different field'
        )
        assert(target.age == incoming.age and target.previous == incoming.previous, 'wrong visit')
        incoming.instance = target.instance
    end
    local prior = census(line, field, util)
    local now, labels, extras = assign(prior, census(live, incoming, util))
    local notes, matched, healed = {}, 0, 0
    for _, w in ipairs(prior) do
        local after = now[w.id]
        if after then
            local status, full = compare_site(w, after, labels)
            notes[#notes + 1] = status .. ' ' .. w.id .. ' ' .. after.id
            if full then
                healed = healed + 1
            end
            if status == 'matched' or status == 'healed' or status == 'upgraded' then
                matched = matched + 1
            end
        else
            missing(notes, w, extras)
        end
    end
    for _, extra in ipairs(extras) do
        notes[#notes + 1] = 'extra ' .. extra.id
    end
    return { expected = #prior, matched = matched, healed = healed, notes = notes }
end

-- A native redeployment can be observed without knowing the strategic result.
-- Do not return a roster or a receipt: there is no authority to rebuild here.
---@param pair V2CarryState
---@param field V2CarryData
---@param live V2CarryReport
---@param util V2Util
---@return integer matched
---@return integer healed
function rule.observe(pair, field, live, util)
    local result = rule.audit(pair, field, live, util)
    assert(result.matched == result.expected, 'changed survivor')
    return result.matched, result.healed
end

-- A failed prediction leaves the native field alone. This rule never
-- constructs a second line, charges for a turn or replays a garrison.
---@param state V2CarryState
---@param field V2CarryData
---@param facts table
---@param util V2Util
---@return V2CarryReport?, string?
function rule.holdover(state, field, facts, util)
    local ok, report = pcall(hold, state, field, facts, util)
    if not ok then
        return nil, tostring(report)
    end
    return report
end

local function valid(state, cfg, round, util, drill_pair)
    if type(state) ~= 'table' or round ~= 0 or not configured(cfg, util) then
        return false
    end
    if state.opening ~= nil then
        if not shape(state) then
            return false
        end
        if cfg.ordinary then
            return (pcall(archive, state, cfg, util))
        end
        return drill_pair ~= nil and drill_pair(state, cfg, util)
    end
    local key = next(state)
    return key == nil
        or not cfg.held
            and not cfg.roster
            and key == 'report'
            and next(state, key) == nil
            and complete(state.report, cfg, util)
end

---@param state V2CarryState
---@param cfg V2CarryData
---@param round integer
---@param util V2Util
---@return boolean
function rule.valid(state, cfg, round, util)
    return valid(state, cfg, round, util)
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

-- Keep cached campaign and breach imports bare. Only the private adapter
-- supplies the two factories; their methods and validator live on its copy.
---@param advance fun(copy:table, helpers:table):table
---@param recovery fun(copy:table, helpers:table, crossing:table):function
---@return V2CarryRule
function rule.with_drills(advance, recovery)
    local copy = {}
    for key, value in pairs(rule) do
        copy[key] = value
    end
    local helpers = {
        dead = dead,
        same_site = same_site,
        command_site = command_site,
        arrival = arrival,
        returning = returning,
        point_count = point_count,
        header = header,
        check = check,
        read_edges = read_edges,
        near = near,
        compare = compare,
        configured = configured,
        returned_field = returned_field,
    }
    local crossing = advance(copy, helpers)
    local drill_pair = recovery(copy, helpers, crossing)
    function copy.valid(state, cfg, round, util)
        return valid(state, cfg, round, util, drill_pair)
    end
    return copy
end

return rule
