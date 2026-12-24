-- One fresh, exclusive deployment. No registration, engine handles, new
-- persistence or authority to turn off the native transfer in this module.
-- preview/create: false + reason only for a definite refusal without a write.
-- nil is ambiguous and terminal. Create is free and persistent.
---@class V2PushHost
---@field guard fun(field:table,side:string):boolean,integer,integer # Exclusive suppression and both wallets.
---@field census fun():table # Independent full Roster packet.
---@field read fun(id:integer):string # Direct Carry row including both ends.
---@field preview fun(side:string,tag:string,x:number,y:number,angle:number):boolean?,string?
---@field create fun(side:string,tag:string,x:number,y:number,angle:number):integer|false|nil,string?
---@field wound fun(id:integer,hp:number):boolean?,string?
---@field log fun(message:string):boolean
local push = {}

local function guard(t)
    local ok, a, b = t.host.guard(t.util.copy(t.target), t.plan.side)
    assert(ok == true and not t.closed, 'lost custody')
    -- Use the same bounded Supply readings as a player turn.
    assert(t.util.integer(a, 0, 999999) and t.util.integer(b, 0, 999999), 'missing wallets')
    if t.a == nil then
        t.a, t.b = a, b
    end
    assert(a == t.a and b == t.b, 'supply changed')
end

local function log(t, text)
    assert(t.host.log('Push ' .. text) == true, 'missing receipt')
end

-- As in P109n, allow one native grid snap, never a second rounding.
local function near(x, y, work)
    return math.abs(x - work.x) <= 0.04 and math.abs(y - work.rawY) <= 0.04
end

local function anchor(t, live)
    local f = t.target
    local x, y = f.homeX, f.homeY
    if live.side == 'F2' then
        x, y = f.awayX, f.awayY
    end
    assert(live.tag == 'H' and near(x, y, live) and not live.occupied and live.hp > 0, 'wrong command')
    assert(live.connections == '' and live.flags:sub(1, 1) == '0', 'unclear command')
    if live.side ~= t.plan.side then
        t.other = live
        return
    end
    local key = t.plan.sites.command
    local site = t.sites[key]
    local old = site.original
    assert(
        near(old.x, site.y, live) and old.angle == live.angle and old.maximum == live.maximum,
        'command pose'
    )
    t.ids[key], t.byID[live.id], t.fixed[key] = live.id, key, live
    log(t, 'native HQ ' .. key .. ' ' .. old.hp .. ' -> ' .. live.id .. ' ' .. live.hp)
end

local function measure(t, work)
    if work.id == t.other.id then
        assert(work.line == t.other.line, 'other command changed')
        return
    end
    local key = assert(t.byID[work.id], 'extra work')
    local site = t.sites[key]
    local old, first = site.original, t.fixed[key]
    assert(work.side == t.plan.side and not work.occupied, 'wrong owner or occupied')
    assert(work.tag == old.tag and work.angle == old.angle and work.maximum == old.maximum, 'changed design')
    if first then
        assert(work.x == first.x and work.rawY == first.rawY, 'drift')
    else
        assert(near(old.x, site.y, work), 'missed landing')
        t.fixed[key] = work
    end
    local hp, flags = old.maximum, '00' .. old.flags:sub(3)
    if old.tag == 'H' then
        hp, flags = first.hp, first.flags
    elseif t.restored[key] or old.hp == old.maximum then
        hp, flags = old.hp, old.flags
    end
    assert(work.hp == hp and work.flags == flags, 'changed condition')
    assert(work.connections == t.carry.present(old, t.ids), 'wrong joint')
end

-- A same-tick global scan may omit new structures. Check the direct prefix
-- after each order, then use independent complete censuses on later ticks.
local function verify(t, direct)
    local packet
    if direct then
        packet = t.util.copy(t.bare)
        local function read(id)
            local row = assert(t.host.read(id), 'missing handle')
            assert(row:match('^(%d+)|') == tostring(id), 'wrong handle')
            return row
        end
        local rows = { read(t.other.id) }
        for _, id in pairs(t.ids) do
            rows[#rows + 1] = read(id)
        end
        packet.rows, packet.count = rows, #rows
    else
        packet = t.host.census()
    end
    local works = t.carry.census(packet, t.target, t.util)
    assert(#works == t.count, 'short line')
    for _, work in ipairs(works) do
        measure(t, work)
    end
    guard(t)
end

local function omit(t, key, reason)
    assert(type(reason) == 'string' and reason ~= '', 'ambiguous refusal')
    log(t, 'omitted ' .. key .. ' ' .. reason)
    t.missing[key] = reason
    verify(t, false)
    -- A communication trench cannot start its own line. Do not improvise
    -- a new order around a missing anchor or leave an orphan in the queue.
    local available = t.util.copy(t.ids)
    for i = t.cursor, #t.plan.order do
        local work = t.plan.order[i].original
        assert(not work.tag:match('^C') or t.carry.present(work, available) ~= '', 'orphan ' .. work.id)
        available[work.id] = work.id
    end
end

local function build(t, site)
    local w, side = site.original, t.plan.side
    local ok, why = t.host.preview(side, w.tag, w.x, site.y, w.angle)
    guard(t)
    if ok == false then
        return omit(t, w.id, why)
    end
    assert(ok == true and why == nil, 'unknown legality')
    local id, reason = t.host.create(side, w.tag, w.x, site.y, w.angle)
    guard(t)
    if id == false then
        return omit(t, w.id, reason)
    end
    -- SetupPGGlobals reserves 32767 even within the signed handle range.
    assert(t.util.integer(id, 1, 2147483647) and id ~= 32767 and reason == nil, 'uncertain placement')
    assert(not t.byID[id] and id ~= t.other.id, 'reused ID')
    t.ids[w.id], t.byID[id], t.count = id, w.id, t.count + 1
    verify(t, true)
    log(t, 'placed ' .. w.id .. ' ' .. t.fixed[w.id].line)
    if w.hp < w.maximum then
        t.damage[#t.damage + 1] = w
    end
end

local function restore(t, work)
    verify(t, true)
    local id = t.ids[work.id]
    local ok, reason = t.host.wound(id, work.hp)
    assert(ok == true and reason == nil, 'health refused')
    t.restored[work.id] = true
    verify(t, false)
end

local function step(t)
    guard(t)
    local site = t.plan.order[t.cursor]
    if site then
        verify(t, true)
        t.cursor = t.cursor + 1
        build(t, site)
    elseif t.audits < 2 then
        -- Pristine and ready are independent reports on distinct ticks.
        verify(t, false)
        t.audits = t.audits + 1
    elseif t.damage[t.nextHit] then
        restore(t, t.damage[t.nextHit])
        t.nextHit = t.nextHit + 1
    else
        verify(t, false)
        -- Ready on a separate deployment tick; settle ten callbacks after
        -- the last correction (or ready if nothing needed restoring).
        t.wait = t.wait + 1
        if t.wait == 10 then
            local status = next(t.missing) and 'partial' or 'complete'
            log(t, status .. ' ' .. (t.count - 1))
            guard(t)
            return status, { ids = t.ids, missing = t.missing, side = t.plan.side }
        end
    end
    return 'pending'
end

local function start(env, host, field, visit, target)
    local plan = assert(env.frontier.cross(env.carry, field, visit, target, env.util))
    local t = {
        host = host,
        util = env.util,
        carry = env.carry,
        target = env.util.copy(target),
        plan = plan,
        sites = {},
        fixed = {},
        ids = {},
        byID = {},
        restored = {},
        missing = {},
        damage = {},
        count = 2,
        audits = 0,
        cursor = 1,
        nextHit = 1,
        wait = 0,
    }
    guard(t)
    for _, site in ipairs(plan.sites.works) do
        t.sites[site.original.id] = site
    end
    t.bare = t.util.copy(host.census())
    local works = t.carry.census(t.bare, t.target, t.util)
    assert(#works == 2 and #plan.order + 2 <= target.limit, 'not bare or over capacity')
    for _, work in ipairs(works) do
        anchor(t, work)
    end
    assert(t.other and t.ids[plan.sites.command], 'missing anchor')
    verify(t, true)
    return function()
        if t.closed or t.busy then
            t.closed = true
            return 'stopped', 'expired'
        end
        t.busy = true
        local ok, status, result = pcall(step, t)
        t.busy = false
        if not ok or t.closed then
            t.closed = true
            local reason = ok and 'interrupted' or tostring(status)
            pcall(log, t, 'stopped ' .. reason)
            return 'stopped', reason
        end
        t.closed = status ~= 'pending'
        return status, result
    end
end

---@param enabled boolean
---@param env table # Injected carry, frontier and util.
---@param host V2PushHost
---@param field table
---@param visit table
---@param target table
---@return function?,string?
function push.open(enabled, env, host, field, visit, target)
    if enabled ~= true then
        return nil, 'disabled'
    end
    local ok, result = pcall(start, env, host, field, visit, target)
    if ok then
        return result
    end
    return nil, tostring(result)
end
return push
