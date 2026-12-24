-- One fresh deployment. No exclusive lease, registration, engine handles,
-- persistence or authority to suppress native transfer in this module.
---@class V2PushHost
---@field guard fun(field:table,side:string):boolean # Exact leaf, side, suppression and live deployment.
---@field commands fun():integer,integer # Named F1 and F2 handles.
---@field read fun(id:integer):string?,boolean? # Direct Carry row and continued custody; false releases this ID.
---@field balances fun():integer,integer
---@field preview fun(side:string,tag:string,x:number,y:number,angle:number):boolean?,string?
---@field create fun(side:string,tag:string,x:number,y:number,angle:number):integer|false|nil,string?,boolean?
---@field wound fun(id:integer,hp:number,preimage:string):boolean?,string? # Recheck binding and empty row.
---@field notice fun(message:string):boolean
---@field log fun(message:string):boolean
local push = {}

local function guard(t)
    assert(t.host.guard(t.util.copy(t.target), t.plan.side) == true and not t.closed, 'lost custody')
end

local function log(t, text)
    assert(t.host.log('Push ' .. text) == true, 'missing receipt')
end

local function balances(t)
    local a, b = t.host.balances()
    -- Same bounded tactical Supply readings as a player turn.
    assert(t.util.integer(a, 0, 999999) and t.util.integer(b, 0, 999999), 'missing wallets')
    return a, b
end

-- Check our own synchronous effect even on refusal or a raised call. Ordinary
-- orders before or after this interval have no bearing on the proof.
local function free(t, write, ...)
    guard(t)
    local a, b = balances(t)
    assert(not t.closed, 'interrupted')
    local ok, result, reason, untouched = pcall(write, ...)
    local x, y = balances(t)
    assert(a == x and b == y, 'supply changed')
    guard(t)
    assert(ok, 'uncertain write')
    return result, reason, untouched
end

-- Carry.ends already validated both numbered ends. Keep only the subgraph
-- induced by our live IDs. A player's spur or new neighbour is not ours.
local function owned(row, byID)
    local body, ends = row:match('^([^#]+)#([%d:,]*)$')
    assert(body and ends, 'missing ends')
    if ends == '' then
        return row
    end
    local keep, last = {}, ''
    for edge in (ends .. ','):gmatch('([^,]*),') do
        local id = assert(tonumber(edge:match('^[01]:([1-9]%d*):[01]$')), 'bad joint')
        assert(edge > last, 'unsorted ends')
        last = edge
        if byID[id] then
            keep[#keep + 1] = edge
        end
    end
    return body .. '#' .. table.concat(keep, ',')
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
    assert(live.tag == 'H' and near(x, y, live) and live.hp > 0, 'wrong command')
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

local function direct(t, id)
    local row, held = t.host.read(id)
    if held == false then
        return nil
    end
    assert(held == true and row and row:match('^(%d+)|') == tostring(id), 'unknown handle')
    return row
end

-- A scoped packet for Carry's canonical pose, centre and reciprocal graph
-- checks. Never pass this subset to History as a field observation.
local function prefix(t)
    local rows = {}
    for id in pairs(t.byID) do
        rows[#rows + 1] = owned(assert(direct(t, id), 'missing handle'), t.byID)
    end
    local f = t.target
    return t.carry.census({
        instance = f.instance,
        age = f.age,
        region = f.region,
        depth = f.depth,
        previous = f.previous,
        rows = rows,
        count = #rows,
    }, f, t.util)
end

local function expected(t, key, occupied)
    local first = t.fixed[key]
    local old = t.sites[key].original
    local hp, flags = old.maximum, '00' .. old.flags:sub(3)
    if old.tag == 'H' then
        hp, flags = first.hp, first.flags
    elseif t.restored[key] or old.hp == old.maximum then
        hp, flags = old.hp, old.flags
    end
    local row = t.carry.row(
        first.id, old.tag, t.plan.side, flags, occupied, first.x, first.rawY, old.angle, hp, old.maximum
    )
    return row .. '#' .. t.carry.present(old, t.ids)
end

-- Staffing is allowed throughout. Only the empty, full-health preimage is
-- eligible for a wound; neither the native HQ nor its occupants are ours.
local function staffed(row)
    return row:match('^%d+|%w+|F[12]|%d%d%d|1|') ~= nil
end

local function command(t, id, row)
    local first = t.other
    if id == first.id then
        local body = t.carry.row(
            id, 'H', first.side, first.flags, staffed(row), first.x, first.rawY, first.angle, first.hp, first.maximum
        )
        assert(row == body .. '#', 'other command')
    else
        local key = t.plan.sites.command
        assert(row == expected(t, key, staffed(row)), 'changed command')
    end
end

-- Synchronous burst: confirm the new handle and the entire built prefix
-- before the next write. No same-tick enumeration of all buildings.
local function verify(t)
    for _, work in ipairs(prefix(t)) do
        local key = t.byID[work.id]
        if work.id == t.other.id or key == t.plan.sites.command then
            command(t, work.id, work.line)
        else
            if not t.fixed[key] then
                local site = t.sites[key]
                assert(near(site.original.x, site.y, work) and not work.occupied, 'missed landing')
                t.fixed[key] = work
            end
            assert(work.line == expected(t, key, work.occupied), 'wrong work or joint')
        end
    end
    guard(t)
end

local function omit(t, key, reason)
    assert(type(reason) == 'string' and reason ~= '', 'ambiguous refusal')
    log(t, 'omitted ' .. key .. ' ' .. reason)
    t.missing[key] = reason
    verify(t)
    -- Communication trenches cannot start their own line. Never improvise
    -- a new order around a missing anchor or queue an orphan.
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
    local id, reason, untouched = free(t, t.host.create, side, w.tag, w.x, site.y, w.angle)
    if id == false and untouched == true then
        return omit(t, w.id, reason)
    end
    -- SetupPGGlobals reserves 32767 even within the signed handle range.
    assert(t.util.integer(id, 1, 2147483647) and id ~= 32767, 'uncertain placement')
    assert(reason == nil and untouched == nil, 'conflicting receipt')
    assert(not t.byID[id], 'reused ID')
    t.ids[w.id], t.byID[id] = id, w.id
    verify(t)
    log(t, 'placed ' .. w.id .. ' ' .. t.fixed[w.id].line)
    if w.hp < w.maximum then
        t.damage[#t.damage + 1] = w
    end
end

local function release(t, key, reason)
    local id = t.ids[key]
    assert(key ~= t.plan.sites.command, 'lost command')
    t.ids[key], t.byID[id], t.missing[key] = nil, nil, reason
    log(t, 'left ' .. key .. ' ' .. id .. ' ' .. reason)
end

-- Drop retired IDs first so a replacement is not also attributed to its
-- surviving neighbours. A new outboard joint never licenses editing that peer.
local function audit(t)
    local home, away = t.host.commands()
    assert(home == t.home and away == t.away, 'changed anchors')
    local rows = {}
    for id, key in pairs(t.byID) do
        local row = direct(t, id)
        if row then
            rows[id] = row
        else
            assert(id ~= t.other.id, 'missing command')
            release(t, key, 'replaced')
        end
    end
    local changed = {}
    for id, row in pairs(rows) do
        local key = t.byID[id]
        local live = owned(row, t.byID)
        if id == t.other.id or key == t.plan.sites.command then
            command(t, id, live)
        elseif live ~= expected(t, key, staffed(live)) then
            changed[key] = true
        end
    end
    for key in pairs(changed) do
        release(t, key, 'changed')
    end
    guard(t)
end

local function restore(t, work)
    local key = work.id
    local id = t.ids[key]
    if not id then
        return
    end
    local row = direct(t, id)
    if not row or owned(row, t.byID) ~= expected(t, key, false) then
        return release(t, key, 'changed or staffed')
    end
    local ok, reason = free(t, t.host.wound, id, work.hp, row)
    assert(ok == true and reason == nil, 'health refused')
    t.restored[key] = true
    local after = assert(direct(t, id), 'lost wound')
    assert(owned(after, t.byID) == expected(t, key, false), 'damage mismatch')
end

local function receipt(t)
    guard(t)
    return { ids = t.util.copy(t.ids), missing = t.util.copy(t.missing), side = t.plan.side }
end

local function step(t)
    guard(t)
    local tick = t.tick
    t.tick = tick + 1
    if tick == 0 then
        local home, away = t.host.commands()
        assert(home == t.home and away == t.away, 'changed anchors')
        verify(t)
        for i, site in ipairs(t.plan.order) do
            t.cursor = i + 1
            build(t, site)
        end
        if #t.damage > 0 then
            assert(t.host.notice('Restoring trench damage...') == true, 'missing notice')
        end
        guard(t)
        return 'pending'
    elseif tick == 1 then
        -- P109n: first completed stock deployment callback after the burst.
        audit(t)
        for _, work in ipairs(t.damage) do
            restore(t, work)
        end
        audit(t)
        return 'ready', receipt(t)
    elseif tick == 11 then
        -- A single read-only audit ten callbacks after ready. Never re-wound.
        audit(t)
        local status = next(t.missing) and 'partial' or 'complete'
        log(t, 'background audit')
        return status, receipt(t)
    end
    return 'audit'
end

local function start(env, host, field, visit, target)
    local plan = assert(env.frontier.cross(env.carry, field, visit, target, env.util))
    for _, site in ipairs(plan.order) do
        assert(type(host.preview) == 'function' and type(host.create) == 'function', 'no placement')
        if site.original.hp < site.original.maximum then
            assert(type(host.notice) == 'function' and type(host.wound) == 'function', 'no damage path')
        end
    end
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
        tick = 0,
    }
    guard(t)
    for _, site in ipairs(plan.sites.works) do
        t.sites[site.original.id] = site
    end
    t.home, t.away = host.commands()
    t.byID[t.home], t.byID[t.away] = true, true
    assert(#plan.order + 2 <= target.limit, 'over capacity')
    for _, work in ipairs(prefix(t)) do
        assert(work.id == (work.side == 'F1' and t.home or t.away), 'wrong anchor')
        anchor(t, work)
    end
    assert(t.other and t.ids[plan.sites.command], 'missing anchor')
    guard(t)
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
        t.closed = t.tick > 11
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
