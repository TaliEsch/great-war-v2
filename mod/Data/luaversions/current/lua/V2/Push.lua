-- One fresh deployment. No exclusive lease, registration, engine handles,
-- persistence or authority to suppress native transfer in this module.
---@class V2PushHost
---@field guard fun(field:table,side:string):boolean # Exact leaf, side, suppression and live deployment.
---@field commands fun():integer,integer # Named F1 and F2 handles.
---@field read fun(id:integer):string?,boolean? # Direct Carry row and continued custody; false releases this ID.
---@field snapshot? fun():table,string # Fresh strict return census and confirmed AI side; no bindings.
---@field balances fun():integer,integer
---@field preview fun(side:string,tag:string,x:number,y:number,angle:number):boolean?,string?
---@field create fun(side:string,tag:string,x:number,y:number,angle:number):integer|false|nil,string?,boolean?
---@field wound fun(id:integer,hp:number,preimage:string):boolean?,string? # Recheck binding and empty row.
---@field notice fun(message:string):boolean
---@field log fun(message:string):boolean
local push = {}

local function owner(t, work)
    return t.plan.side == 'both' and work.side or t.plan.side
end

local function guard(t, side)
    local function check(arm)
        assert(t.host.guard(t.util.copy(t.target), arm) == true and not t.closed, 'lost custody')
    end
    if t.plan.side == 'both' then
        -- Require both leases. Recheck the actual writer last.
        check(side == 'F1' and 'F2' or 'F1')
        check(side or 'F2')
    else
        check(t.plan.side)
    end
end

local function brief(reason)
    -- Leave room in the receipt for phase, source label and live ID.
    local text = type(reason) == 'string' and reason or 'unreadable'
    text = text:gsub('^.-:%d+: ', ''):gsub('%c', ' '):sub(1, 80)
    return text ~= '' and text or 'unknown'
end

local function log(t, text)
    assert(t.host.log('Push ' .. t.phase .. ' ' .. text) == true, 'missing receipt')
end

local function balances(t)
    local a, b = t.host.balances()
    -- Same bounded tactical Supply readings as a player turn.
    assert(t.util.integer(a, 0, 999999) and t.util.integer(b, 0, 999999), 'missing wallets')
    return a, b
end

-- Check our own synchronous effect even on refusal or a raised call. Ordinary
-- orders before or after this interval have no bearing on the proof.
local function free(t, side, write, ...)
    guard(t, side)
    local a, b = balances(t)
    assert(not t.closed, 'interrupted')
    local ok, result, reason, untouched = pcall(write, ...)
    local x, y = balances(t)
    assert(a == x and b == y, 'supply changed')
    guard(t, side)
    assert(ok, 'uncertain write: ' .. brief(result))
    return result, reason, untouched
end

-- Keep only contacts between tracked objects, never a player's new spur.
local function owned(t, work)
    return work.line:match('^.-#') .. t.carry.present(work, t.live)
end

-- As in P109n, allow one native grid snap, never a second rounding.
local function near(x, y, work)
    return math.abs(x - work.x) <= 0.04 and math.abs(y - work.rawY) <= 0.04
end

local function atCommand(f, work)
    if work.side == 'F1' then
        return near(f.homeX, f.homeY, work)
    end
    return near(f.awayX, f.awayY, work)
end

local function anchor(t, live)
    local f = t.target
    assert(live.tag == 'H' and atCommand(f, live) and live.hp > 0, 'wrong command')
    assert(live.connections == '' and live.flags:sub(1, 1) == '0', 'unclear command')
    local key = t.plan.commands[live.side]
    if not key then
        t.other = live
        return
    end
    local site = t.sites[key]
    local old = site.original
    assert(
        near(old.x, site.y, live) and old.angle == live.angle and old.maximum == live.maximum,
        'command pose'
    )
    t.ids[key], t.byID[live.id], t.fixed[key] = live.id, key, live
    log(t, 'native HQ ' .. key .. ' ' .. old.hp .. ' -> ' .. live.id .. ' ' .. live.hp)
end

local function release(t, key, reason)
    local id = t.ids[key]
    assert(id and id ~= t.home and id ~= t.away, 'lost command')
    t.ids[key], t.byID[id], t.live[id], t.missing[key] = nil, nil, nil, reason
    local first = t.fixed[key]
    if t.plan.side == 'both' and reason == 'replaced' and first and first.tag:match('^B') then
        t.retired[key] = id
        return log(t, 'retired ' .. key .. ' ' .. id)
    end
    log(t, 'left ' .. key .. ' ' .. id .. ' ' .. reason)
end

local function inspect(t, id)
    local row, held = t.host.read(id)
    if held == false then
        return nil, 'replaced'
    end
    assert(held == true, 'unknown binding')
    return t.carry.read_work(row, t.target, t.util)
end

-- An unreadable work leaves live tracking only. Never mark it destroyed,
-- touch it again, or substitute a neighbour. Neither command is optional.
local function direct(t, id)
    local ok, work, reason = pcall(inspect, t, id)
    if ok and work then
        assert(work.id == id, 'conflicting ID ' .. id)
        return work
    end
    assert(id ~= t.home and id ~= t.away, 'missing command ' .. id)
    release(t, t.byID[id], reason or ('unreadable: ' .. brief(work)))
end

-- Drop retired IDs before filtering contacts on the surviving neighbours.
local function readings(t)
    local home, away = t.host.commands()
    assert(home == t.home and away == t.away, 'changed anchors')
    local live = {}
    for id in pairs(t.byID) do
        live[id] = direct(t, id)
    end
    return live
end

-- A scoped packet for Carry's centre and reciprocal graph checks. Never
-- pass this subset to History as a field observation.
local function prefix(t)
    local rows = {}
    for _, work in pairs(readings(t)) do
        rows[#rows + 1] = owned(t, work)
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
        first.id,
        old.tag,
        owner(t, old),
        flags,
        occupied,
        first.x,
        first.rawY,
        old.angle,
        hp,
        old.maximum
    )
    return row .. '#' .. t.carry.present(old, t.ids)
end

local function command(t, work, row)
    local id = work.id
    local first = t.other
    if first and id == first.id then
        local body = t.carry.row(
            id,
            'H',
            first.side,
            first.flags,
            work.occupied,
            first.x,
            first.rawY,
            first.angle,
            first.hp,
            first.maximum
        )
        assert(row == body .. '#', 'other command')
    else
        local key = t.byID[id]
        assert(row == expected(t, key, work.occupied), 'changed command')
    end
end

-- Synchronous burst: confirm the new handle and the entire built prefix
-- before the next write. No same-tick enumeration of all buildings.
local function verify(t)
    for _, work in ipairs(prefix(t)) do
        local key = t.byID[work.id]
        if work.id == t.home or work.id == t.away then
            command(t, work, work.line)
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
    t.missing[key] = brief(reason)
    log(t, 'omitted ' .. key .. ' ' .. t.missing[key])
    verify(t)
end

local function build(t, site)
    local w = site.original
    local side = owner(t, w)
    guard(t, side)
    t.phase, t.label = 'preview', w.id
    local ok, why = t.host.preview(side, w.tag, w.x, site.y, w.angle)
    guard(t, side)
    if ok == false then
        return omit(t, w.id, why)
    end
    assert(ok == true and why == nil, 'unknown legality: ' .. brief(why))
    t.phase = 'create'
    local id, reason, untouched = free(t, side, t.host.create, side, w.tag, w.x, site.y, w.angle)
    if id == false and untouched == true then
        return omit(t, w.id, reason)
    end
    -- SetupPGGlobals reserves 32767 even within the signed handle range.
    assert(t.util.integer(id, 1, 2147483647) and id ~= 32767, 'uncertain placement: ' .. brief(reason))
    assert(reason == nil and untouched == nil, 'conflicting receipt')
    assert(not t.used[id], 'reused ID')
    t.used[id], t.live[id] = true, id
    t.ids[w.id], t.byID[id] = id, w.id
    verify(t)
    if not t.ids[w.id] then
        return
    end
    log(t, 'placed ' .. w.id .. ' ' .. t.fixed[w.id].line)
    if w.hp < w.maximum then
        t.damage[#t.damage + 1] = w
    end
end

local function audit(t)
    t.phase, t.label = 'audit', nil
    local changed, live = {}, readings(t)
    for id, work in pairs(live) do
        local key, row = t.byID[id], owned(t, work)
        if id == t.home or id == t.away then
            command(t, work, row)
        elseif row ~= expected(t, key, work.occupied) then
            changed[key] = true
        end
    end
    for key in pairs(changed) do
        release(t, key, 'changed')
    end
    guard(t)
    return live
end

-- P218c: the AI can retire a Basic after placement. Match the actual
-- snapped centre, never the planned position or a nearby free trench.
local function upgraded(t, key, work, enemy)
    local first, old = t.fixed[key], t.sites[key].original
    return not t.used[work.id]
        and first.side == enemy
        and work.side == enemy
        and work.x == first.x
        and work.rawY == first.rawY
        and work.tag == 'A' .. first.tag:sub(2)
        and work.angle == first.angle
        and work.maximum == old.maximum
        and (work.hp == old.hp and work.flags == old.flags or work.hp == 800 and work.flags == '001')
end

-- Census rejects duplicate centres, duplicate IDs and one-way joints.
-- Keep the comparison labels local, including for adjacent upgrades.
local function replacements(t, live)
    local report, enemy = t.host.snapshot()
    local roster = t.carry.census(report, t.target, t.util)
    local current, ids, tracked = {}, t.util.copy(t.ids), t.util.copy(t.live)
    for _, work in ipairs(roster) do
        current[work.id] = work
    end
    for id in pairs(t.live) do
        assert(current[id] and current[id].line == live[id].line, 'roster disagreement')
    end
    local found = {}
    for key, id in pairs(t.retired) do
        if not current[id] then
            for _, work in ipairs(roster) do
                if upgraded(t, key, work, enemy) then
                    found[key], ids[key], tracked[work.id] = work, work.id, work.id
                end
            end
        end
    end
    for key, work in pairs(found) do
        if t.carry.present(work, tracked) ~= t.carry.present(t.sites[key].original, ids) then
            found[key] = nil
        end
    end
    return found
end

local function finalAudit(t)
    local live = audit(t)
    if not next(t.retired) then
        return
    end
    local ok, found = pcall(replacements, t, live)
    guard(t)
    if not ok then
        return log(t, 'unverified upgrade: ' .. brief(found))
    end
    for key, id in pairs(t.retired) do
        if found[key] then
            log(t, 'upgraded ' .. key .. ' ' .. id .. ' -> ' .. found[key].id)
            t.missing[key] = nil
        else
            log(t, 'left ' .. key .. ' ' .. id .. ' replaced')
        end
    end
end

local function restore(t, work)
    local key = work.id
    local id = t.ids[key]
    if not id then
        return
    end
    t.phase, t.label = 'damage', key
    local before = direct(t, id)
    if not before then
        return
    end
    if owned(t, before) ~= expected(t, key, false) then
        return release(t, key, 'changed or staffed')
    end
    local ok, reason = free(t, owner(t, work), t.host.wound, id, work.hp, before.line)
    assert(ok == true and reason == nil, 'health refused: ' .. brief(reason))
    t.restored[key] = true
    local after = direct(t, id)
    assert(not after or owned(t, after) == expected(t, key, false), 'damage mismatch')
end

-- Report audited sites, not handles. An enemy upgrade can pass the final
-- check without giving the replacement any authority over the old site.
local function receipt(t)
    guard(t)
    local result = { ids = t.util.copy(t.ids), missing = t.util.copy(t.missing), side = t.plan.side }
    if result.side == 'both' then
        local trenches, gaps = { F1 = 0, F2 = 0 }, {}
        for key, site in pairs(t.sites) do
            local work = site.original
            if result.missing[key] then
                gaps[work.side] = true
            elseif work.tag ~= 'H' then
                trenches[work.side] = trenches[work.side] + 1
            end
        end
        result.trenches, result.gaps = trenches, gaps
    end
    return result
end

-- Verification of a later placement can release an earlier patient.
local function pending(t)
    for _, work in ipairs(t.damage) do
        if t.ids[work.id] then
            return true
        end
    end
    return false
end

-- A refused seed need not strand the entire line (P218b). Keep the planned
-- order among legal candidates. A communication trench can wait for a real
-- peer reached from its other end, but never retry an attempted placement.
local function available(t, queue)
    for i, site in ipairs(queue) do
        local work = site.original
        if not work.tag:match('^C') or t.carry.present(work, t.ids) ~= '' then
            return i
        end
    end
end

local function burst(t)
    verify(t)
    local queue = t.plan.order
    while #queue > 0 do
        local i = available(t, queue)
        if not i then
            t.phase = 'queue'
            for _, site in ipairs(queue) do
                local work = site.original
                t.label = work.id
                omit(t, work.id, work.tag .. ' stop reason=anchor need=live_peer got=none')
            end
            return
        end
        build(t, table.remove(queue, i))
    end
end

local function step(t)
    guard(t)
    local tick = t.tick
    t.tick = tick + 1
    if tick == 0 then
        burst(t)
        t.phase, t.label = 'notice', nil
        if pending(t) then
            guard(t)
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
        finalAudit(t)
        local status = next(t.missing) and 'partial' or 'complete'
        log(t, 'background audit')
        return status, receipt(t)
    end
    return 'audit'
end

-- Recovered works are already on the target. Check the same oriented
-- footprint as a crossing, without translation, clear of both no-build strips.
local function supported(frontier, bounds, work)
    local id = work.id
    assert(work.tag:match('^[ABCH]'), 'unsupported work ' .. id)
    local comm = work.tag:sub(1, 1) == 'C'
    local maximum = work.tag == 'H' and 2000 or comm and 600 or 800
    local flags = (work.hp < maximum and '01' or '00') .. (comm and '0' or '1')
    assert(work.maximum == maximum and work.hp > 0 and work.flags == flags, 'unsafe condition ' .. id)
    assert(work.tag == 'H' or not work.occupied, 'occupied work ' .. id)
    assert(frontier.shared(work, bounds, work.rawY < 0 and -1 or 1), 'unsafe footprint ' .. id)
end

local function partition(env, target, report)
    assert(env.carry.ordinary(target, env.util), 'unknown ground')
    local bounds = { shift = 0, clearX = target.clearX, clearY = target.clearY, height = -target.clearY }
    local armies, commands, omitted = { F1 = {}, F2 = {} }, {}, {}
    local sites = {}
    for _, work in ipairs(env.carry.census(report, target, env.util)) do
        local id, side = work.id, work.side
        if work.tag:match('^[MTOKLDRU]') then
            omitted[id] = work.tag .. ' withdrawn on capture'
        else
            supported(env.frontier, bounds, work)
            if work.tag == 'H' then
                assert(atCommand(target, work), 'wrong command site ' .. id)
                commands[side] = id
            end
            -- Distinct labels cannot compete for the same native snap.
            for _, prior in ipairs(sites) do
                local old = prior.original
                assert(
                    math.abs(work.x - old.x) > 0.08 or math.abs(work.rawY - old.rawY) > 0.08,
                    'ambiguous centre ' .. id
                )
            end
            local site = { original = work, final = work, y = work.rawY, destroyed = false }
            sites[#sites + 1] = site
            local army = armies[side]
            army[#army + 1] = site
        end
    end
    return armies, commands, sites, omitted
end

-- Reciprocal socket numbers alone cannot prove a joint can reach. Allow
-- Frontier's two units of rounding at each end. Native fit still decides.
local function radius(work)
    return work.tag:sub(1, 1) == 'C' and 480 or 960
end

local function joints(army, selected)
    for _, site in ipairs(army) do
        local a = site.original
        for _, edge in ipairs(a.peers) do
            local other = selected[edge.peer]
            if other and a.id < edge.peer then
                local b = army[other].original
                local x, y = a.x - b.x, a.rawY - b.rawY
                local reach = radius(a) + radius(b) + 4
                assert(x * x + y * y <= reach * reach, 'unreachable joint ' .. edge.key)
            end
        end
    end
end

local function recovery(env, target, report)
    local armies, commands, sites, omitted = partition(env, target, report)
    local order = {}
    for _, side in ipairs({ 'F1', 'F2' }) do
        local selected = {}
        for index, site in ipairs(armies[side]) do
            selected[site.original.id] = index
        end
        local root = assert(commands[side], 'missing ' .. side .. ' command')
        local group = env.carry.boundary(armies[side], selected, root, nil, omitted)
        assert(#group.outside == 0, 'cross-army joint')
        joints(armies[side], selected)
        for _, site in ipairs(env.carry.sequence(group)) do
            order[#order + 1] = site
        end
    end
    assert(#order > 0 and #order + 2 == #sites, 'empty or incomplete recovery')
    return { side = 'both', order = order, commands = commands, sites = { works = sites }, omitted = omitted }
end

---@param env table
---@param target table
---@param report table # Projected ordinary Carry packet on target.
---@return integer?,string?
function push.check(env, target, report)
    local ok, plan = pcall(recovery, env, target, report)
    if ok then
        return #plan.order
    end
    return nil, tostring(plan)
end

local function crossing(env, target, field, visit)
    local plan = assert(env.frontier.cross(env.carry, field, visit, target, env.util))
    assert(#plan.order > 0, 'empty crossing')
    plan.commands = { [plan.side] = plan.sites.command }
    return plan
end

local function start(env, host, target, prepare, ...)
    local plan = prepare(env, target, ...)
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
        retired = {},
        missing = {},
        damage = {},
        tick = 0,
        phase = 'landing',
    }
    guard(t)
    for _, site in ipairs(plan.sites.works) do
        t.sites[site.original.id] = site
    end
    t.home, t.away = host.commands()
    t.byID[t.home], t.byID[t.away] = true, true
    t.used = t.util.copy(t.byID)
    t.live = { [t.home] = t.home, [t.away] = t.away }
    assert(#plan.order + 2 <= target.limit, 'over capacity')
    for _, work in ipairs(prefix(t)) do
        assert(work.id == (work.side == 'F1' and t.home or t.away), 'wrong anchor')
        anchor(t, work)
    end
    for _, key in pairs(plan.commands) do
        assert(t.ids[key], 'missing anchor')
    end
    assert(plan.side == 'both' or t.other, 'missing opposite anchor')
    for key, reason in pairs(plan.omitted or {}) do
        t.missing[key] = reason
        log(t, 'omitted ' .. key .. ' ' .. reason)
    end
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
            pcall(log, t, 'stopped ' .. tostring(t.label or '-') .. ' ' .. brief(reason))
            return 'stopped', reason
        end
        t.closed = t.tick > 11
        return status, result
    end
end

local function launch(enabled, host, env, target, prepare, ...)
    if enabled ~= true then
        return nil, 'disabled'
    end
    local ok, result = pcall(start, env, host, target, prepare, ...)
    if ok then
        return result
    end
    pcall(function()
        host.log('Push landing refused: ' .. brief(result))
    end)
    return nil, tostring(result)
end

---@param enabled boolean
---@param env table # Injected carry, frontier and util.
---@param host V2PushHost
---@param field table
---@param visit table
---@param target table
---@return function?,string?
function push.open(enabled, env, host, field, visit, target)
    return launch(enabled, host, env, target, crossing, field, visit)
end

---@param enabled boolean
---@param env table # Same as Push.open. No deployment authority in a packet.
---@param host V2PushHost
---@param target table
---@param report table # Projected ordinary Carry packet on target.
---@return function?,string?
function push.back(enabled, env, host, target, report)
    return launch(enabled, host, env, target, recovery, report)
end
return push
