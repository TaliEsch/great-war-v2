-- For A → B → A: reconcile two proven tactical pairs and the later quiet
-- recovery. Produce a census, not build orders. Nothing here touches the map.
---@class V2RecoverCarry: V2HistoryCarry
---@field fieldworks fun(report:table,field:V2RuleData,util:V2Util):table[]
---@field row fun(i:integer,t:string,s:string,f:string,o:boolean,x:number,y:number,a:number,h:number,m:number):string
---@field holdover fun(pair:table,field:V2RuleData,battle:table,util:V2Util):table?,string?

---@class V2RecoverEnv: V2HistoryEnv
---@field carry V2RecoverCarry
local recover = {}

local function field(env, region, depth, when)
    local map = assert(env.depth.field(env.depthData, region, depth))
    return env.carry.battle(env.carryData, map, when.age, when.previous, env.rt.util)
end

-- Auto-resolve can reverse a second recovery without advancing the
-- tactical counter. Check the whole region, including terminal capture.
local function uninterrupted(history, target, seq)
    local function prior(depth)
        local entry, reason = history.read(target.region, depth)
        if entry then
            assert(entry.latest.seq < seq, 'superseded return')
        else
            assert(reason == 'no settlement', 'unreadable history')
        end
    end
    prior(nil)
    for depth = 1, target.maximum do
        if depth ~= target.depth and depth ~= target.depth + 1 then
            prior(depth)
        end
    end
end

local function journey(env, history, target)
    local region, depth = target.region, target.depth
    local earlier = assert(history.read(region, depth))
    local deeper = assert(history.read(region, depth + 1))
    local push, hold, quiet = earlier.battle, deeper.battle, earlier.latest
    assert(push and hold, 'missing battle')
    uninterrupted(history, target, push.seq)
    assert(push.seq < hold.seq and hold.seq < quiet.seq and hold.seq == deeper.latest.seq, 'other settlement')
    assert(hold.age <= quiet.age and quiet.age <= target.age and quiet.lower == target.previous, 'stale return')
    local here = field(env, region, depth, push)
    local there = field(env, region, depth + 1, hold)
    assert(hold.holder == quiet.holder and hold.previous + 1 == target.previous, 'missed battle')
    assert(
        quiet.before.stars == hold.settled.stars and quiet.settled.stars == push.before.stars,
        'not recovered'
    )
    return here, earlier, there, deeper
end

-- World positions may snap once when the line is built. A coincident firing
-- trench can be upgraded, and a paid turn reverses BOTH of its old contacts.
local function near(a, x, y)
    return math.abs(a.x - x) <= 0.04 and math.abs(a.rawY - y) <= 0.04
end
local function facing(old, new)
    assert(old.maximum == new.maximum, 'changed durability')
    if old.tag == new.tag and old.angle == new.angle then
        return false
    end
    assert(old.tag:match('^[AB]') and new.tag:match('^[AB]'), 'changed support')
    assert(not old.tag:match('^A') or new.tag:match('^A'), 'downgraded site')
    if old.tag:sub(2) == new.tag:sub(2) and old.angle == new.angle then
        return false
    end
    -- Stock’s 269.978° and 90.022° are 0.044° shy of an exact half turn.
    local suffix = { [''] = '03', ['03'] = '' }
    assert(
        suffix[old.tag:sub(2)] == new.tag:sub(2) and math.abs(math.abs(old.angle - new.angle) - 180) < 0.06,
        'changed axis'
    )
    return true
end

local function old_site(plan, work)
    local found
    for _, site in ipairs(plan.sites.works) do
        if near(work, site.original.x, site.y) then
            assert(not found, 'ambiguous site')
            found = site.original
        end
    end
    return found
end

local function socket(flipped, id, s)
    return flipped[id] and 1 - tonumber(s) or s
end
-- Before using the shared history, account for every internal contact on
-- arrival (including the opposite socket of a turned neighbour). Additional
-- player contacts are expected. The closing list supersedes this opening.
local function landing(plan, start)
    local used, turned = {}, {}
    for _, work in ipairs(start) do
        local old = old_site(plan, work)
        if old then
            assert(not used[old.id] and work.side == plan.side, 'unproven landing')
            used[old.id] = work
            turned[old.id] = facing(old, work)
        end
    end
    for id in pairs(plan.selected) do
        assert(used[id], 'missing landing')
    end
    for _, key in ipairs(plan.sites.inside) do
        local a, here, b, there = key:match('^(%d+):(%d)>(%d+):(%d)$')
        local id, peer = tonumber(a), tonumber(b)
        local edge = socket(turned, id, here) .. ':' .. used[peer].id .. ':' .. socket(turned, peer, there)
        assert((',' .. used[id].connections .. ','):find(',' .. edge .. ',', 1, true), 'lost landing joint')
    end
    return used
end

local function match(plan, start, live)
    local used, ids, flipped = landing(plan, start), {}, {}
    for _, work in ipairs(live) do
        local old = old_site(plan, work)
        if old then
            local opened = assert(used[old.id], 'duplicated site')
            assert(opened.x == work.x and opened.rawY == work.rawY, 'shifted since deployment')
            assert(not facing(opened, work), 'turn after deployment')
            used[old.id] = nil
            ids[work.id] = old.id
            flipped[old.id] = facing(old, work)
        end
    end
    return ids, flipped
end

local function join(rows, id, a, peer, b)
    local list = rows[id].ends
    list[#list + 1] = a .. ':' .. peer .. ':' .. b
end
-- Contacts among carried works are replaced, never unioned. At the cut,
-- restore each old joint only once, from its still-present outside end.
local function stitch(rows, plan, ids, flipped, live)
    for _, work in ipairs(plan.left) do
        for _, edge in ipairs(work.peers) do
            if rows[edge.peer] then
                local a, b = edge.key:match(':(%d)>%d+:(%d)$')
                b = socket(flipped, edge.peer, b)
                join(rows, work.id, a, edge.peer, b)
                if plan.selected[edge.peer] then
                    join(rows, edge.peer, b, work.id, a)
                end
            end
        end
    end
    for _, work in ipairs(live) do
        if ids[work.id] then
            for _, edge in ipairs(work.peers) do
                local peer = ids[edge.peer]
                if peer then
                    local a, b = edge.key:match(':(%d)>%d+:(%d)$')
                    join(rows, ids[work.id], a, peer, b)
                end
            end
        end
    end
end

local function packet(carry, util, rows, order, target)
    local report = {
        region = target.region,
        depth = target.depth,
        instance = target.instance,
        age = target.age,
        previous = target.previous,
        count = #order,
        rows = {},
    }
    for i, id in ipairs(order) do
        local row = rows[id]
        table.sort(row.ends)
        report.rows[i] = row.line .. '#' .. table.concat(row.ends, ',')
    end
    carry.fieldworks(report, target, util)
    return report
end

local function assemble(env, frontier, here, there, first, target, plan, live, start)
    local carry, util = env.carry, env.rt.util
    local ids, flipped = match(plan, start, live)
    local rows, order, oldIDs = {}, {}, {}
    for _, work in ipairs(carry.fieldworks(first.pair.report, here, util)) do
        oldIDs[work.id] = true
    end
    local fresh, dir = 0, plan.side == 'F1' and 1 or -1
    local function add(id, work, side, x, y)
        assert(not rows[id], 'duplicate label')
        local line = carry.row(id, work.tag, side, work.flags, false, x, y, work.angle, work.hp, work.maximum)
        rows[id] = { line = line, ends = {} }
        order[#order + 1] = id
    end
    for _, work in ipairs(plan.left) do
        local side = work.tag == 'H' and plan.side or work.side
        add(work.id, work, side, work.x, work.rawY)
    end
    local owner = dir == 1 and 'F2' or 'F1'
    for _, work in ipairs(live) do
        -- Same stock bunker and gun variants as Frontier.split on the outward crossing.
        assert(not work.tag:match('^R'), 'unmeasured bunker footprint')
        if ids[work.id] then
            local old = assert(old_site(plan, work), 'unknown crossing')
            add(old.id, work, owner, old.x, old.rawY)
        elseif not work.tag:match('^[MTOKLD]') and frontier.shared(work, there, -dir) then
            assert(work.tag ~= 'H' and frontier.origin(start, work) == plan.side, 'unknown return owner')
            repeat
                fresh = fresh + 1
            until not oldIDs[fresh]
            ids[work.id] = fresh
            local y = work.rawY + dir * here.shift
            assert(y - dir * here.shift == work.rawY, 'lossy return')
            add(fresh, work, owner, work.x, y)
        end
    end
    stitch(rows, plan, ids, flipped, live)
    return packet(carry, util, rows, order, target)
end

local function reconcile(env, frontier, history, current)
    local carry, util = env.carry, env.rt.util
    local target = field(env, current.region, current.depth, current)
    assert(current.ordinary == true, 'not a player field')
    for key, value in pairs(target) do
        if type(value) ~= 'table' then
            assert(value == current[key], 'wrong field')
        end
    end
    local here, first, there, nextVisit = journey(env, history, target)
    local plan = assert(frontier.retrace(carry, here, first, there, util))
    local held = assert(carry.holdover(nextVisit.pair, there, nextVisit.battle, util))
    local start = carry.fieldworks(nextVisit.pair.opening, there, util)
    local live = carry.fieldworks(held, there, util)
    return assemble(env, frontier, here, there, first, target, plan, live, start)
end

---@param env V2RecoverEnv
---@param frontier table
---@param history V2HistorySession
---@param current V2RuleData
---@return table?, string?
function recover.line(env, frontier, history, current)
    local ok, result = pcall(reconcile, env, frontier, history, current)
    if not ok then
        return nil, tostring(result)
    end
    return result
end
return recover
