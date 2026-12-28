-- Stand-in orders and receipts; only the two public field descriptions supply coordinates.
local function setup(fixture, source, region, shape, first)
    local rule, base, rt, lib = fixture.mechanic('carry', source)
    local depth, data = lib('Mechanics/depth'), lib('Mechanics/depthData')
    if shape and shape.campaign then
        data = lib('Mechanics/V2_CampaignFields')(data)
    elseif shape then
        data = rt.util.copy(data)
        local route = data.routes[region]
        route.frame = shape.frame
        for i, xy in ipairs(shape.anchors) do
            local site = data.sites[route.sites[i + 1]]
            site.homeX, site.homeY, site.awayX, site.awayY = unpack(xy)
        end
    end
    local function field(level)
        local map = assert(depth.field(data, region, level))
        return rule.battle(base, map, 15, level, rt.util)
    end
    first = first or 2
    local from, target = field(first), field(first + 1)
    local allied = ({
        [20] = true,
        [21] = true,
        [32] = true,
        [33] = true,
        [40] = true,
        [43] = true,
        [85] = true,
    })[region] == true
    local dir, side, other = allied and 1 or -1, allied and 'F2' or 'F1', allied and 'F1' or 'F2'
    if shape then
        dir = shape.direction
    end
    local function roster(late)
        local function command(home, x, y)
            local sm = home and 'F1' or 'F2'
            if late and sm == side then
                sm = other
            end
            return rule.row(home and 1 or 2, 'H', sm, '001', late, x, y, 90, 2000, 2000) .. '#'
        end
        local function trench(id, tag, owner, y, links)
            local hit = late and id == 3
            local fired = late and id == 9
            local maximum = ({ C = 600 })[tag] or 800
            local hp = hit and 318.5 or fired and 0 or maximum
            local flags = hit and '011' or fired and '100' or tag == 'C' and '000' or '001'
            return rule.row(id, tag, owner, flags, hit, id * 1100 - 8000, dir * y, 270, hp, maximum)
                .. '#'
                .. (links or '')
        end
        local rows = {
            command(true, from.homeX, from.homeY),
            command(false, from.awayX, from.awayY),
            trench(3, 'B', late and other or side, 9100, '0:4:1,1:5:0'),
            trench(4, 'C', side, 9400, '1:3:0'),
            trench(5, 'A', side, 8120, '0:3:1'),
            trench(6, 'A', other, 9430),
            trench(7, 'M', side, 10200),
            trench(8, 'M', other, -10600),
            trench(9, 'B', side, 8400),
            trench(10, 'O', side, -9400),
            trench(11, 'T', side, 5800),
        }
        return {
            instance = from.instance,
            region = region,
            depth = from.depth,
            age = from.age,
            previous = from.previous,
            count = #rows,
            rows = rows,
        }
    end
    local facts = {
        seq = 4,
        ticket = 'push4',
        result = 'battle',
        confirmed = true,
        continuous = true,
        age = 15,
        previous = 2,
        holder = allied and 'Faction1_Strategic' or 'Faction2_Strategic',
    }
    facts.before = {
        dest = region,
        defender = from.defender,
        attacker = facts.holder,
        stars = from.maximum + 1 - first,
        maximum = from.maximum,
    }
    facts.settled = rt.util.copy(facts.before)
    facts.settled.stars = from.maximum - first
    local visit = {
        pair = { opening = roster(false), report = roster(true) },
        battle = facts,
        latest = rt.util.copy(facts),
    }
    local frontier = lib('Frontier')
    local function cross()
        return frontier.cross(rule, from, visit, target, rt.util)
    end
    return cross, visit, from, target, rule, dir, other, data
end
local function spurs(confirm, cross, visit)
    local last = visit.pair.report.rows
    local original = last[7]
    for _, tag in ipairs({ 'K', 'L', 'D' }) do
        last[7] = original:gsub('|M|', '|' .. tag .. '|')
        confirm(assert(cross()).withdrawn[1].tag == tag)
    end
    last[7] = original:gsub('|M|', '|R|')
    local bunker = assert(cross())
    confirm(bunker.withdrawn[1].tag == 'R' and not bunker.selected[7] and #bunker.order == 2)
    last[7] = original
end
local function crossing(confirm, fixture, source, region)
    local cross, visit, _, _, rule, dir, other = setup(fixture, source, region)
    spurs(confirm, cross, visit)
    local raw = visit.pair.report.rows[3]
    local outcome = assert(cross())
    confirm(outcome.side == other)
    confirm(outcome.sites.command == (dir == 1 and 2 or 1))
    confirm(#outcome.sites.works == 3 and #outcome.order == 2 and #outcome.left == 3)
    confirm(#outcome.sites.inside == 1 and #outcome.sites.outside == 1)
    confirm(#outcome.withdrawn == 4 and #outcome.wrecks == 1 and outcome.wrecks[1].id == 9)
    confirm(outcome.left[2].id == 5 and outcome.left[3].id == 6 and outcome.withdrawn[2].id == 8)
    local seed, branch = outcome.order[1], outcome.order[2]
    confirm(seed.original.id == 3 and seed.final.hp == 318.5 and seed.y == dir * (9100 - 22400))
    confirm(branch.original.id == 4 and branch.y == dir * (9400 - 22400))
    confirm(
        rule.present(seed.final, outcome.selected) == '0:4:1'
            and rule.present(branch.final, outcome.selected) == '1:3:0'
    )
    confirm(raw == visit.pair.report.rows[3] and rule.present(seed.final, { [5] = 5 }) == '1:5:0')
end
local function frames(confirm, fixture, source)
    -- Actual command anchors: Vionville → Rezonville, Étrépilly → Chambry,
    -- Monthiers → Belleau. The trench network and settlements are stand-ins.
    local cases = {
        {
            frame = 'standard',
            region = 32,
            direction = 1,
            margin = 11080,
            anchors = {
                { -1420, -10780, 5300, 11620 },
                { 5300, -10780, -6220, 11620 },
            },
        },
        {
            frame = 'standard',
            region = 19,
            direction = 1,
            margin = 11080,
            anchors = {
                { 7220, 11620, -9100, -10780 },
                { -5740, 12420, 7220, -10780 },
            },
        },
        {
            frame = 'compact',
            region = 19,
            direction = 1,
            margin = 11580,
            anchors = {
                { -9580, 10820, 1460, -9180 },
                { 6260, 10020, -9580, -8380 },
            },
        },
    }
    for _, shape in ipairs(cases) do
        local cross, _, from, target, _, _, other = setup(fixture, source, shape.region, shape)
        local plan = assert(cross())
        local compact = shape.frame == 'compact'
        confirm(from.clearX == shape.margin and from.clearY == (compact and -12820 or -14480))
        confirm(plan.side == other and plan.sites.command == (shape.region == 19 and 1 or 2))
        confirm(plan.order[1].y == 9100 - (compact and 19200 or 22400))
        confirm((plan.selected[5] and true or false) == compact)
        for _, key in ipairs({ 'width', 'height', 'clearX', 'clearY', 'advance', 'shift' }) do
            target[key] = target[key] + 40
            confirm(not cross(), 'accepted changed ' .. key)
            target[key] = target[key] - 40
        end
        target.homeY = target.awayY
        confirm(not cross(), 'accepted two commands on one bank')
        shape.frame = 'unmeasured'
        confirm(not pcall(setup, fixture, source, shape.region, shape))
    end
end
local function errors(confirm, fixture, source)
    local cross, visit, from, target = setup(fixture, source, 32)
    local function refused(t, k, v, reason)
        local saved = t[k]
        t[k] = v
        local plan, why = cross()
        confirm(not plan and why:find(reason), why or reason)
        t[k] = saved
    end
    refused(visit, 'latest', { result = 'quiet' }, 'superseded push')
    refused(visit.battle.settled, 'stars', 3, 'wrong settlement')
    refused(visit.battle, 'previous', 1, 'wrong receipt')
    refused(visit.battle, 'holder', from.defender, 'superseded push')
    visit.latest.holder = from.defender
    refused(visit.battle, 'holder', from.defender, 'uncertain capture')
    visit.latest.holder = visit.battle.holder
    refused(from, 'depth', from.maximum, 'last star')
    refused(visit.battle, 'result', 'auto', 'unconfirmed tactical')
    refused(target, 'region', 19, 'wrong region')
    refused(target, 'depth', 4, 'wrong depth')
    refused(target, 'age', 1000, 'invalid destination')
    refused(target, 'previous', 4, 'missed battle')
    refused(target, 'homeX', target.homeX + 40, 'wrong home anchor')
    local a, b = visit.pair.opening, visit.pair.report
    local function move(y, reason)
        local r, s = a.rows[3], b.rows[3]
        a.rows[3], b.rows[3] = r:gsub('9100', y), s:gsub('9100', y)
        local result, why = cross()
        confirm(not result and why:find(reason), why or reason)
        a.rows[3], b.rows[3] = r, s
    end
    move('8170', 'uncertain back edge')
    move('8020', 'unanchored branch')
    move('15400', 'unsupported landing')
    b.count = b.count + 1
    b.rows[b.count] = '12|A|F2|001|0|2050|8900|270|800|800#'
    local plan, why = cross()
    confirm(not plan and why:find('unknown shared origin'), why)
    b.rows[b.count] = b.rows[b.count]:gsub('|A|', '|M|')
    plan, why = cross()
    confirm(not plan and why:find('unknown emplacement origin'), why)
end

local function replacement(confirm, fixture, source)
    local cross, visit = setup(fixture, source, 32)
    local a, b = visit.pair.opening.rows, visit.pair.report.rows
    local function rotate(row, tag, angle)
        return row:gsub('|[BC]%d*|', '|' .. tag .. '|'):gsub('|270|', '|' .. angle .. '|')
    end
    local old, c = a[3], a[4]
    -- Upgrade on the opening footprint with a new ID and unchanged neighbours.
    b[3] = b[3]:gsub('^3|', '12|')
    for i = 4, 5 do
        b[i] = b[i]:gsub(':3:', ':12:')
    end
    local trench, joint = b[3], b[4]
    for suffix, angle in pairs({ ['01'] = 329, ['02'] = 31, ['04'] = 149, ['05'] = 211 }) do
        a[3], a[4] = rotate(old, 'B' .. suffix, angle), rotate(c, 'C' .. suffix, angle)
        b[3], b[4] = rotate(trench, 'B' .. suffix, angle), rotate(joint, 'C' .. suffix, angle)
        local plan = assert(cross())
        confirm(plan.selected[12] == 12 and not plan.selected[3] and #plan.sites.inside == 1)
    end
    b[3] = rotate(trench, 'B02', 270)
    local plan, why = cross()
    confirm(not plan and why:find('unknown footprint'), why)
    b[3] = rotate(trench, 'B02', 31)
    for _, ticket in ipairs({ '', false, 'bad! ', string.rep('X', 33) }) do
        visit.latest.ticket, visit.battle.ticket = ticket, ticket
        confirm(not cross(), 'invalid ticket accepted')
    end
end
local function exclusions(confirm, frontier, env, from, visit, target, check)
    local carry, rt, pair = env.carry, env.rt, visit.pair
    -- Both with and without named deployments, bunkers and both armies' gun posts
    -- withdraw. Neither the forecast nor the actual cut loses the line.
    for _, census in ipairs({ pair.opening, pair.report }) do
        census.rows[4] = census.rows[4]:gsub('#1:3:0', '#0:10:0,1:3:0')
        census.rows[10] = census.rows[10]:gsub('|O|', '|R|') .. '0:4:0'
    end
    local prior = assert(frontier.cross(carry, from, visit, target, rt.util))
    confirm(#prior.order == assert(check()).count and #prior.withdrawn == 4 and prior.withdrawn[3].tag == 'R')
    visit.battle.before.instance, visit.battle.settled.instance = from.instance, target.instance
    visit.battle.before.age, visit.battle.before.previous = from.age, from.previous
    visit.battle.settled.age, visit.battle.settled.previous = target.age, target.previous
    local actual = assert(frontier.cross(carry, from, visit, target, rt.util))
    confirm(#actual.order == 2 and #actual.withdrawn == 4 and actual.withdrawn[3].tag == 'R')
    confirm(#actual.sites.inside == 1 and #actual.sites.outside == 1)
    local known = table.remove(pair.opening.rows, 8)
    pair.opening.count = pair.opening.count - 1
    local missing, why = frontier.cross(carry, from, visit, target, rt.util)
    confirm(not missing and why:find('unknown emplacement origin') and not check(), why or 'unverified post')
    table.insert(pair.opening.rows, 8, known)
    pair.opening.count = pair.opening.count + 1
end
local function forecast(confirm, fixture, source, region)
    local _, visit, from, target, carry = setup(fixture, source, region)
    local _, data, rt, lib = fixture.mechanic('carry', source)
    local env = {
        rt = rt,
        carry = carry,
        carryData = data,
        depth = lib('Mechanics/depth'),
        depthData = lib('Mechanics/depthData'),
    }
    local frontier = lib('Frontier')
    local pair = visit.pair
    local function check()
        return frontier.forecast(env, from, pair)
    end
    exclusions(confirm, frontier, env, from, visit, target, check)
    visit.latest, visit.battle = nil, nil -- no assumed campaign settlement
    local offer = assert(check())
    confirm(offer.region == region and offer.depth == target.depth and offer.previous == from.previous + 1)
    confirm(offer.side == (region == 32 and 'ALLIED' or 'GERMAN'))
    confirm(offer.count == 2 and not offer.order and not offer.sites)
    local function reject(t, k, v)
        local old = t[k]
        t[k] = v
        local result, reason = check()
        confirm(result == nil and type(reason) == 'string' and reason ~= '')
        t[k] = old
    end
    reject(from, 'ordinary', false)
    reject(from, 'instance', target.instance)
    reject(from, 'defender', 'unknown')
    reject(from, 'previous', 9999)
    reject(pair, 'extra', true)
    reject(pair.report.rows, 3, 'lost')
    reject(env.depthData.routes[region].sites, 3, nil)
    for _, census in ipairs({ pair.opening, pair.report }) do
        census.rows = { census.rows[1], census.rows[2] }
        census.count = 2
    end
    confirm(carry.valid(pair, from, 0, rt.util))
    local result, reason = check()
    confirm(not result and reason:find('no viable crossing', 1, true))
end

return function(confirm, fixture, source)
    for _, region in ipairs({ 32, 19 }) do
        crossing(confirm, fixture, source, region)
        forecast(confirm, fixture, source, region)
    end
    -- A confirmed win on the second field transfers the command at the
    -- north edge to different armies. Meaux has three stars, not four.
    for _, region in ipairs({ 20, 91 }) do
        local cross, visit = setup(fixture, source, region, { campaign = true, direction = 1 })
        local plan = assert(cross())
        confirm(plan.side == (region == 91 and 'F2' or 'F1'))
        confirm(plan.sites.command == (region == 91 and 1 or 2))
        confirm(visit.battle.settled.stars == (region == 91 and 1 or 2))
        confirm(plan.order[1].y == 9100 - 22400)
    end
    frames(confirm, fixture, source)
    errors(confirm, fixture, source)
    replacement(confirm, fixture, source)
end,
    setup
