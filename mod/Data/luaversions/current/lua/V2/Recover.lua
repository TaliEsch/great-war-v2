-- Reconcile A → B → A by observed deployments or a confirmed quiet recovery.
-- Produce a census, not build orders. Nothing here touches the map.
---@class V2RecoverCarry: V2HistoryCarry
---@field fieldworks fun(report:table,field:V2RuleData,util:V2Util):table[]
---@field row fun(i:integer,t:string,s:string,f:string,o:boolean,x:number,y:number,a:number,h:number,m:number):string
---@field holdover fun(pair:table,field:V2RuleData,battle:table,util:V2Util):table?,string?
---@field survivors fun(pair:table,field:V2RuleData,util:V2Util):table[],table,table[]
---@field present fun(work:table,ids:table):string

---@class V2RecoverEnv: V2HistoryEnv
---@field carry V2RecoverCarry

---@class V2BackEnv: V2RecoverEnv
---@field book table
---@field frontier table
---@field log? fun(message:string)
local recover = {}

local function field(env, region, depth, when)
    local map = assert(env.depth.field(env.depthData, region, depth, when.age, when.previous))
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
local function contacts(plan, used, turned)
    local labels, expected = {}, 0
    for id in pairs(plan.selected) do
        if not plan.skip or not plan.skip[id] then
            local work = assert(used[id], 'missing landing')
            labels[work.id] = true
        end
    end
    for _, key in ipairs(plan.sites.inside) do
        local a, here, b, there = key:match('^(%d+):(%d)>(%d+):(%d)$')
        local id, peer = tonumber(a), tonumber(b)
        if used[id] and used[peer] then
            local edge = socket(turned, id, here) .. ':' .. used[peer].id .. ':' .. socket(turned, peer, there)
            assert((',' .. used[id].connections .. ','):find(',' .. edge .. ',', 1, true), 'lost landing joint')
            expected = expected + 2
        end
    end
    if plan.skip then
        for _, work in pairs(used) do
            for _, edge in ipairs(work.peers) do
                if labels[edge.peer] then
                    expected = expected - 1
                end
            end
        end
        assert(expected == 0, 'extra landing joint')
    end
end

local function omit(env, fieldName, work, reason)
    if env.log then
        env.log('Recover ' .. fieldName .. ' omit ' .. work.id .. ' ' .. work.tag .. ': ' .. reason)
    end
end

-- A paid upgrade before Begin can restore a wounded Basic to full strength.
-- A mere change of facing cannot explain a heal.
local function landed_damage(old, work)
    if old.hp == work.hp and old.flags == work.flags then
        return true
    end
    return old.tag:match('^B')
        and work.tag:match('^A')
        and old.hp < 800
        and work.maximum == 800
        and work.hp == 800
        and work.flags == '001'
        and old.flags:sub(3) == '1'
end

local function landing(env, plan, start)
    local used, turned, seen = {}, {}, {}
    for _, work in ipairs(start) do
        local old = old_site(plan, work)
        if old then
            assert(not seen[old.id], 'duplicate landing')
            seen[old.id] = true
            if not plan.skip or not plan.skip[old.id] then
                assert(work.side == plan.side, 'unproven landing')
                turned[old.id] = facing(old, work)
                -- An isolated wound discrepancy must not hide a different pose or army.
                if plan.skip and old.tag ~= 'H' and not landed_damage(old, work) then
                    omit(env, 'B', work, 'unconfirmed landing damage')
                    plan.skip[old.id] = true
                else
                    used[old.id] = work
                end
            end
        end
    end
    contacts(plan, used, turned)
    return used
end

local function match(env, plan, start, live)
    local used, ids, flipped, keep = landing(env, plan, start), {}, {}, {}
    for _, work in ipairs(live) do
        local old = old_site(plan, work)
        if not old or not plan.skip or not plan.skip[old.id] then
            keep[#keep + 1] = work
            if old then
                local opened = assert(used[old.id], 'duplicated site')
                assert(opened.x == work.x and opened.rawY == work.rawY, 'shifted since deployment')
                assert(not facing(opened, work), 'turn after deployment')
                used[old.id] = nil
                ids[work.id] = old.id
                flipped[old.id] = facing(old, work)
            end
        end
    end
    return ids, flipped, keep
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

-- A new B trench must never replace an A wreck (or duplicate a retained
-- site) merely by snapping to its centre on the way back.
local function vacant(plan, original, x, y)
    if plan.skip then
        for _, old in ipairs(original) do
            assert(not near(old, x, y), 'occupied return site')
        end
    end
end

local function append(rows, order, carry)
    return function(id, work, side, x, y)
        assert(not rows[id], 'duplicate label')
        local line = carry.row(id, work.tag, side, work.flags, false, x, y, work.angle, work.hp, work.maximum)
        rows[id] = { line = line, ends = {} }
        order[#order + 1] = id
    end
end

local function assemble(env, frontier, here, there, original, target, plan, works, start)
    local carry, util = env.carry, env.rt.util
    local ids, flipped, live = match(env, plan, start, works)
    local rows, order, oldIDs = {}, {}, {}
    for _, work in ipairs(original) do
        oldIDs[work.id] = true
    end
    local owner, _, dir = frontier.adjacent(here, there)
    local fresh = 0
    local add = append(rows, order, carry)
    for _, work in ipairs(plan.left) do
        -- Ceasefire occupation is not ownership of the original trench.
        local side = assert(frontier.origin(plan.opening, work), 'unknown left origin')
        assert(work.tag ~= 'H' or side == plan.side, 'wrong rear command')
        add(work.id, work, side, work.x, work.rawY)
    end
    for _, work in ipairs(live) do
        -- Only the legacy quiet-return control can reach this refusal. The
        -- observed path has already logged and removed all captured posts.
        assert(not work.tag:match('^R'), 'unmeasured bunker footprint')
        if ids[work.id] then
            local old = assert(old_site(plan, work), 'unknown crossing')
            add(old.id, work, owner, old.x, old.rawY)
        elseif not work.tag:match('^[MTOKLDU]') and frontier.shared(work, there, -dir) then
            assert(work.tag ~= 'H' and frontier.origin(start, work) == plan.side, 'unknown return owner')
            repeat
                fresh = fresh + 1
            until not oldIDs[fresh]
            ids[work.id] = fresh
            local y = work.rawY + dir * here.shift
            assert(y - dir * here.shift == work.rawY, 'lossy return')
            vacant(plan, original, work.x, y)
            add(fresh, work, owner, work.x, y)
        end
    end
    stitch(rows, plan, ids, flipped, live)
    return packet(carry, util, rows, order, target)
end

-- A later close replaces just its shared strip. Unlike a deployment audit,
-- a changed pose or a new site is legitimate. Only proven continuations can
-- inherit an old contact across the seam. Never infer a joint from proximity.
local function seam(env, target, works, side, dir)
    local plan = { left = {}, selected = {}, sites = { works = {} } }
    for _, work in ipairs(works) do
        if work.side == side and env.frontier.shared(work, target, dir) then
            plan.selected[work.id] = true
            local sites = plan.sites.works
            sites[#sites + 1] = { original = work, y = work.rawY }
        else
            plan.left[#plan.left + 1] = work
        end
    end
    return plan
end

local function trim_candidate_order(a, b)
    if a.tier ~= b.tier then
        return a.tier < b.tier
    end
    if a.hp_ratio ~= b.hp_ratio then
        return a.hp_ratio < b.hp_ratio
    end
    if a.deg ~= b.deg then
        return a.deg < b.deg
    end
    if a.toward_seam ~= b.toward_seam then
        return a.toward_seam < b.toward_seam
    end
    return a.id > b.id
end

local function collect_trim_candidates(rows, order, meta, dir)
    local candidates, side_counts, anchor_counts = {}, {}, {}
    for _, id in ipairs(order) do
        local info = meta[id]
        local w = info.work
        if w.tag ~= 'H' then
            local is_comm = w.tag:sub(1, 1) == 'C'
            side_counts[info.side] = (side_counts[info.side] or 0) + 1
            if not is_comm then
                anchor_counts[info.side] = (anchor_counts[info.side] or 0) + 1
            end
            local deg = #rows[id].ends
            local tier = (info.imported and 4 or 0) + (is_comm and 0 or 2) + (deg > 0 and 1 or 0)
            candidates[#candidates + 1] = {
                id = id,
                side = info.side,
                is_comm = is_comm,
                tier = tier,
                hp_ratio = w.hp / w.maximum,
                deg = deg,
                toward_seam = dir * info.y,
            }
        end
    end
    table.sort(candidates, trim_candidate_order)
    return candidates, side_counts, anchor_counts
end

local function prune_dropped_edges(rows, order, dropped)
    local kept = {}
    for _, id in ipairs(order) do
        if not dropped[id] then
            kept[#kept + 1] = id
            local clean = {}
            for _, edge in ipairs(rows[id].ends) do
                local peer = tonumber(edge:match('^%d+:(%d+):%d+$'))
                if not dropped[peer] then
                    clean[#clean + 1] = edge
                end
            end
            rows[id].ends = clean
        end
    end
    return kept
end

local function can_trim(cand, keep_last, side_counts, anchor_counts)
    if not keep_last then
        return true
    end
    if (side_counts[cand.side] or 0) <= 1 then
        return false
    end
    return cand.is_comm or (anchor_counts[cand.side] or 0) > 1
end

-- Cap a dense cross-depth strip merge at target.limit (192) by trimming the
-- least important non-HQ works (comms/unlinked, damaged, farthest rear first)
-- while never dropping an HQ or a side's last non-communication anchor.
local function trim_to_limit(env, rows, order, meta, captured, limit, dir)
    local need = #order - limit
    if need <= 0 then
        return order
    end
    local candidates, side_counts, anchor_counts = collect_trim_candidates(rows, order, meta, dir)
    local dropped = {}
    local function pick(keep_last)
        for _, cand in ipairs(candidates) do
            if need <= 0 then
                break
            end
            if not dropped[cand.id] and can_trim(cand, keep_last, side_counts, anchor_counts) then
                dropped[cand.id] = true
                side_counts[cand.side] = (side_counts[cand.side] or 1) - 1
                if not cand.is_comm then
                    anchor_counts[cand.side] = (anchor_counts[cand.side] or 1) - 1
                end
                omit(env, 'strip', meta[cand.id].work, 'limit')
                rows[cand.id] = nil
                captured[cand.id] = nil
                need = need - 1
            end
        end
    end
    pick(true)
    if need > 0 then
        pick(false)
    end
    return prune_dropped_edges(rows, order, dropped)
end

local function overlay(env, target, plan, source, incoming, owner, dir, already_captured)
    local ids, rows, order, flipped, meta = {}, {}, {}, {}, {}
    local raw_add = append(rows, order, env.carry)
    local function add(id, work, side, x, y, imported)
        raw_add(id, work, side, x, y)
        meta[id] = { work = work, side = side, y = y, imported = imported == true }
    end
    for _, work in ipairs(plan.left) do
        local kept_captured = already_captured ~= nil and already_captured[work.id] ~= nil
        add(work.id, work, work.side, work.x, work.rawY, kept_captured)
    end
    local fresh = 0
    local function import(work)
        local y = work.rawY + dir * source.shift
        assert(y - dir * source.shift == work.rawY, 'lossy import')
        local old = old_site(plan, { x = work.x, rawY = y })
        if old then
            local known, turned = pcall(facing, old, work)
            if known then
                flipped[old.id], ids[work.id] = turned, old.id
                add(old.id, work, owner, old.x, old.rawY, true)
                return
            end
        end
        repeat
            fresh = fresh + 1
        until not rows[fresh] and not plan.selected[fresh]
        ids[work.id] = fresh
        add(fresh, work, owner, work.x, y, true)
    end
    for _, work in ipairs(incoming) do
        if work.side ~= owner and env.frontier.shared(work, source, -dir) then
            import(work)
        end
    end
    stitch(rows, plan, ids, flipped, incoming)
    local captured = {}
    for _, id in pairs(ids) do
        captured[id] = owner
    end
    order = trim_to_limit(env, rows, order, meta, captured, target.limit, dir)
    return packet(env.carry, env.rt.util, rows, order, target), captured
end

---@param env table
---@param target table
---@param report table
---@param visit table
---@param already_captured? table<integer, string>
---@return table,table
function recover.strip(env, target, report, visit, already_captured)
    local neighbour = visit.field
    local owner, _, dir
    if neighbour.depth > target.depth then
        owner, _, dir = env.frontier.adjacent(target, neighbour)
    else
        _, owner, dir = env.frontier.adjacent(neighbour, target)
        dir = -dir
    end
    local works = env.carry.census(report, target, env.rt.util)
    local plan = seam(env, target, works, owner, dir)
    local incoming = env.carry.census(visit.report, neighbour, env.rt.util)
    return overlay(env, target, plan, neighbour, incoming, owner, dir, already_captured)
end

local function mapped(env, current)
    local target = field(env, current.region, current.depth, current)
    assert(current.ordinary == true, 'not a player field')
    for key, value in pairs(target) do
        if type(value) ~= 'table' then
            assert(value == current[key], 'wrong field')
        end
    end
    return target
end

local function reconcile(env, frontier, history, current)
    local carry, util = env.carry, env.rt.util
    local target = mapped(env, current)
    local here, first, there, nextVisit = journey(env, history, target)
    local plan = assert(frontier.retrace(carry, here, first, there, util))
    local held = assert(carry.holdover(nextVisit.pair, there, nextVisit.battle, util))
    local start = carry.fieldworks(nextVisit.pair.opening, there, util)
    local live = carry.fieldworks(held, there, util)
    plan.opening = carry.fieldworks(first.pair.opening, here, util)
    local original = carry.fieldworks(first.pair.report, here, util)
    return assemble(env, frontier, here, there, original, target, plan, live, start)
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

-- Carry already checks exact centres, losses, both HQs and each reciprocal
-- graph. Compare the graphs at surviving sites even after an ID replacement.
local function intact(carry, first, last, survivors)
    local at, before, labels, after = {}, {}, {}, {}
    for _, old in ipairs(first) do
        at[old.x] = at[old.x] or {}
        at[old.x][old.rawY] = old
    end
    for _, work in ipairs(last) do
        local old = at[work.x] and at[work.x][work.rawY]
        if old and survivors[work.id] then
            assert(not facing(old, work), 'turn after deployment')
            before[old.id], labels[work.id], after[old.id] = old.id, old.id, work
        end
    end
    for _, old in ipairs(first) do
        if before[old.id] then
            assert(
                carry.present(old, before) == carry.present(after[old.id], labels),
                'changed surviving joint'
            )
        end
    end
end

local function checked(env, pair, site, name)
    local last, survivors, first = env.carry.survivors(pair, site, env.rt.util)
    intact(env.carry, first, last, survivors)
    local live = {}
    for _, work in ipairs(last) do
        if not survivors[work.id] then
            omit(env, name, work, 'wreck')
        elseif work.tag:match('^[MTOKLDRU]') then
            assert(env.frontier.origin(first, work), 'unknown emplacement origin')
            omit(env, name, work, 'emplacement lost on capture')
        else
            live[#live + 1] = work
        end
    end
    return live, first, last
end

local function gaps(env, plan, missing)
    local skip = {}
    if missing ~= nil then
        assert(type(missing) == 'table', 'bad omissions')
        for id, flag in pairs(missing) do
            assert(flag == true and plan.selected[id] and id ~= plan.sites.command, 'unknown omission')
            skip[id] = true
        end
    end
    for _, site in ipairs(plan.order) do
        local old = site.original
        if skip[old.id] then
            omit(env, 'A', old, 'not retained on arrival')
        end
    end
    return skip
end

-- Only the outward movement gets a ledger entry. Neither B's closing census
-- nor a return to A proves a particular result or any intervening month.
local function observed(env, here, firstPair, there, secondPair, current, missing)
    here, there = mapped(env, here), mapped(env, there)
    local target = mapped(env, current)
    assert(target.region == here.region and target.depth == here.depth, 'not the earlier field')
    assert(target.age >= there.age and target.previous == there.previous + 1, 'stale return')
    local ledger = assert(env.book.open(env, 'return', nil, false))
    local first = assert(env.book.advance(env, ledger, 1, here, firstPair, there))
    local plan = assert(env.frontier.cross(env.carry, here, first, there, env.rt.util))
    local _, opening, original = checked(env, first.pair, here, 'A')
    plan.opening = opening
    local works, start = checked(env, secondPair, there, 'B')
    plan.skip = gaps(env, plan, missing)
    return assemble(env, env.frontier, here, there, original, target, plan, works, start)
end

---@param env V2BackEnv
---@param here V2RuleData
---@param firstPair table
---@param there V2RuleData
---@param secondPair table
---@param current V2RuleData
---@param missing? table<integer,boolean> # Ticket-bound Push omissions by original A label.
---@return table?, string?
function recover.back(env, here, firstPair, there, secondPair, current, missing)
    local ok, result = pcall(observed, env, here, firstPair, there, secondPair, current, missing)
    if not ok then
        return nil, tostring(result)
    end
    return result
end
return recover
