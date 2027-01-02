-- One closing line per battlefield. The serial orders tactical observations
-- within this campaign; it is not a front's native battle counter.
local book = {}

local function address(region, depth)
    return region .. ':' .. depth
end

local function binding(env, region, depth, age, previous)
    local map = assert(env.depth.field(env.depthData, region, depth, age, previous))
    return env.carry.battle(env.carryData, map, age, previous, env.rt.util)
end

local function header(name, record)
    return table.concat({ name, record.serial, record.age, record.previous, record.count }, ':')
end

local function digest(carry, prefix, i, row)
    return carry.checksum(prefix .. ':' .. i .. ':' .. row)
end

-- Remove both ends of every lost contact. Never carry a soldier, an ID as
-- a handle, or a change of allegiance due solely to ceasefire occupation.
local function packet(env, field, list, ids)
    local rows = {}
    for _, work in ipairs(list) do
        local body = env.carry.row(
            work.id,
            work.tag,
            work.side,
            work.flags,
            false,
            work.x,
            work.rawY,
            work.angle,
            work.hp,
            work.maximum
        )
        rows[#rows + 1] = body .. '#' .. env.carry.present(work, ids)
    end
    local report = {
        region = field.region,
        depth = field.depth,
        instance = field.instance,
        age = field.age,
        previous = field.previous,
        count = #rows,
        rows = rows,
    }
    env.carry.census(report, field, env.rt.util)
    return report
end

local function close(env, field, pair)
    local works, live, opening = env.carry.survivors(pair, field, env.rt.util)
    local list, ids = {}, {}
    for _, work in ipairs(works) do
        local owner = env.frontier.origin(opening, work)
        if owner and live[work.id] and work.tag:match('^[ABCH]') then
            work.side = owner
            ids[work.id] = work.id
            list[#list + 1] = work
        else
            local reason = not live[work.id] and 'wreck' or not owner and 'unknown origin' or 'emplacement'
            env.log('Ground omit ' .. work.id .. ' ' .. work.tag .. ' ' .. reason)
        end
    end
    return packet(env, field, list, ids)
end

local function seal(env, report, serial)
    local name = address(report.region, report.depth)
    local record = {
        serial = serial,
        age = report.age,
        previous = report.previous,
        count = report.count,
        rows = report.rows,
        checks = {},
    }
    local prefix = header(name, record)
    record.stamp = env.carry.checksum(prefix)
    for i, row in ipairs(report.rows) do
        record.checks[i] = digest(env.carry, prefix, i, row)
    end
    return env.rt.util.copy(record)
end

local function readable(env, field, record, prefix, i)
    local row = record.rows[i]
    assert(
        type(row) == 'string' and #row <= 128 and record.checks[i] == digest(env.carry, prefix, i, row),
        'damaged row'
    )
    return env.carry.read_work(row, field, env.rt.util)
end

local function read(env, region, depth, raw, serial)
    local name, util = address(region, depth), env.rt.util
    -- Copy only decoded scalars. A single oversize string must not prevent
    -- reading sound neighbours, and unused keys never reach the next save.
    local record = raw
    assert(type(record.rows) == 'table' and type(record.checks) == 'table', 'missing rows')
    local field = binding(env, region, depth, record.age, record.previous)
    assert(util.integer(record.serial, 1, serial) and util.integer(record.count, 2, field.limit), 'record size')
    local prefix = header(name, record)
    assert(record.stamp == env.carry.checksum(prefix), 'wrong field record')
    local list, ids = {}, {}
    for i = 1, record.count do
        local ok, work = pcall(readable, env, field, record, prefix, i)
        if ok then
            list[#list + 1] = work
            ids[work.id] = work.id
        else
            env.log('Ground partial ' .. name .. ' omit row ' .. i)
        end
    end
    return { serial = record.serial, field = field, report = packet(env, field, list, ids) }
end

-- Limit iteration to the installed data, never the number of entries or
-- depths claimed by a save. Validate each independently under its own budget.
local function restore(env, state)
    local index = {}
    for region, route in pairs(env.depthData.routes) do
        for depth in pairs(route.sites) do
            local name = address(region, depth)
            local raw = state.fields[name]
            if raw ~= nil then
                local ok, visit = pcall(read, env, region, depth, raw, state.serial)
                if ok then
                    index[name] = visit
                else
                    local why = type(visit) == 'string' and visit:match('([%a][%a ]*)$') or 'read failed'
                    env.log('Ground unreadable ' .. name .. ' ' .. why:sub(1, 96))
                end
            end
        end
    end
    return index
end

---@param env table
---@param saved? table # Plain strategic data, never a reference to another VM.
---@return table
function book.open(env, saved)
    local state = saved
    if state == nil then
        state = { version = 1, serial = 0, fields = {} }
    end
    assert(
        type(state) == 'table'
            and state.version == 1
            and env.rt.util.integer(state.serial, 0, 2147483647)
            and type(state.fields) == 'table',
        'invalid ground book'
    )
    local index, serial = restore(env, state), state.serial
    local function record(field, pair)
        local ground = binding(env, field.region, field.depth, field.age, field.previous)
        assert(field.ordinary == true and serial < 2147483647, 'wrong closing field')
        for key, value in pairs(ground) do
            assert(type(value) == 'table' or field[key] == value, 'changed field')
        end
        local report = close(env, ground, pair)
        serial = serial + 1
        index[address(ground.region, ground.depth)] = { field = ground, report = report, serial = serial }
    end
    local function save()
        local fields = {}
        for name, visit in pairs(index) do
            fields[name] = seal(env, visit.report, visit.serial)
        end
        return { version = 1, fields = fields, serial = serial }
    end
    local function visit(region, depth)
        local item = index[address(region, depth)]
        return item and env.rt.util.copy(item)
    end
    local function latest(region)
        local last, level = 0, nil
        local route = env.depthData.routes[region]
        if not route then
            return nil
        end
        for depth in pairs(route.sites) do
            local item = index[address(region, depth)]
            if item and item.serial > last then
                last, level = item.serial, depth
            end
        end
        return level
    end
    return { record = record, save = save, visit = visit, latest = latest }
end

-- A support branch with no path to a command or firing trench cannot be
-- placed. Losing one damaged row must not prevent restoring the other army.
local function connected(env, field, report, captured)
    local works = env.carry.census(report, field, env.rt.util)
    local queue, index, ids, list = {}, {}, {}, {}
    local function add(work)
        if not ids[work.id] then
            ids[work.id] = work.id
            queue[#queue + 1] = work
        end
    end
    for _, work in ipairs(works) do
        index[work.id] = work
        if not work.tag:match('^C') then
            add(work)
        end
    end
    for _, work in ipairs(queue) do
        for _, edge in ipairs(work.peers) do
            local peer = index[edge.peer]
            assert(work.side == peer.side, 'cross-army joint')
            add(peer)
        end
    end
    for _, work in ipairs(works) do
        if ids[work.id] then
            list[#list + 1] = work
        else
            env.log('Ground omit isolated support ' .. work.id)
            captured[work.id] = nil
        end
    end
    for id in pairs(captured) do
        if not ids[id] then
            captured[id] = nil
        end
    end
    return packet(env, field, list, ids)
end

-- Both commands are native anchors. Push will check their exact live sites
-- before writing anything. Nothing here authorizes creating a command.
local function base(env, target, visit)
    if visit then
        local report = visit.report
        report.instance, report.age, report.previous = target.instance, target.age, target.previous
        return report
    end
    local function command(id, x, y)
        -- Both native HQs face quantized north (P218b), not exactly 90 degrees.
        local north = 90.022003173828125
        return env.carry.row(id, 'H', 'F' .. id, '001', false, x, y, north, 2000, 2000) .. '#'
    end
    return {
        region = target.region,
        depth = target.depth,
        instance = target.instance,
        age = target.age,
        previous = target.previous,
        count = 2,
        rows = { command(1, target.homeX, target.homeY), command(2, target.awayX, target.awayY) },
    }
end

-- An opening can begin one star short. After recovery the only record
-- touching an unvisited outer field may be the next field inland.
---@param env table
---@param session table
---@param region number
---@param depth number
---@return table?,table?
function book.source(env, session, region, depth)
    local here = session.visit(region, depth)
    local from = here or session.visit(region, depth - 1)
    if not from and env.depthData.fixedBanks == true then
        from = session.visit(region, depth + 1)
    end
    return from, here
end

local function plan(env, session, field)
    local region, depth = field.region, field.depth
    local target = binding(env, region, depth, field.age, field.previous)
    assert(target.instance == field.instance and field.ordinary, 'wrong landing field')
    local from, here = book.source(env, session, region, depth)
    local prior = session.latest(region)
    assert(depth ~= prior, 'native hold')
    assert(from, 'no previous battlefield')
    local report, captured = base(env, target, here), {}
    -- Only a newer neighbour can supersede this field's shared strip.
    -- Two newer neighbours replace disjoint ends, never the central ground.
    for _, level in ipairs({ depth - 1, depth + 1 }) do
        local nextVisit = session.visit(region, level)
        if nextVisit and (not here or nextVisit.serial > here.serial) then
            local changed, labels = env.recover.strip(env, target, report, nextVisit, captured)
            report = changed
            for id, side in pairs(labels) do
                captured[id] = side
            end
        end
    end
    report = connected(env, target, report, captured)
    local rules = { carry = env.carry, frontier = env.frontier, util = env.rt.util }
    local count = assert(env.push.check(rules, target, report))
    return { report = report, captured = captured, count = count, returning = here ~= nil }
end

---@param env table
---@param session table
---@param field table
---@return table?,string?
function book.plan(env, session, field)
    local ok, result = pcall(plan, env, session, field)
    if ok then
        return result
    end
    return nil, tostring(result)
end
return book
