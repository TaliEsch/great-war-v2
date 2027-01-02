-- Preserve the cut edges of a captured line, even after a paid turn.
local start, facts, push
-- On the Clignon the shorter advance carries the third trench too.
local function arrivalLinks(first, turn, shift)
    if shift == 19200 then
        return turn and '0:55:0,1:54:1' or '0:54:1,1:55:0'
    end
    return first .. ':54:1'
end
local function third(trench, side, dir, shift, label, turn, cut)
    local link = not cut and '0:' .. label .. (turn and ':0' or ':1')
    trench(55, 'A', side, -5800, dir * (8120 - shift), 270, link)
end
local function arrivals(trench, side, dir, shift, option)
    local turn = option == 'turned'
    if option ~= 'absent' then
        local first = ({ turned = '1', wrongEnd = '1' })[option] or '0'
        local pose = ({ turned = 'B03', upgrade = 'A', advanced = 'A' })[option] or 'B'
        local label = option == 'upgrade' and 65 or 53
        local cut = option == 'cut'
        local ends = arrivalLinks(first, turn, shift)
        trench(
            label,
            pose,
            side,
            -4700,
            dir * (9100 - shift),
            turn and 90 or 270,
            not cut and ends,
            (option == 'dead' or option == 'nearWreck') and 0 or 317.5
        )
        trench(54, 'C', side, -3600, dir * (9400 - shift), 270, not cut and '1:' .. label .. ':' .. first)
        if shift == 19200 then
            third(trench, side, dir, shift, label, turn, cut)
        end
    end
end
local function next_field(rule, map, side, dir, option)
    local rows = {}
    local function trench(id, kind, owner, x, y, angle, ends, hp)
        local maximum = kind == 'H' and 2000 or kind == 'C' and 600 or 800
        rows[#rows + 1] = rule.row(
            id,
            kind,
            owner,
            hp == 0 and '100' or hp and '011' or kind == 'C' and '000' or '001',
            false,
            x,
            y,
            angle,
            hp or maximum,
            maximum
        ) .. '#' .. (ends or '')
    end
    trench(68, 'H', 'F1', map.homeX, map.homeY, 90)
    trench(70, 'H', 'F2', map.awayX, map.awayY, 90)
    arrivals(trench, side, dir, map.shift, option)
    -- A new trench next to a wreck can still fit the initial snap radius.
    if option == 'nearWreck' or option == 'clone' then
        trench(56, 'B', side, -4700.01, dir * (9100 - map.shift), 270)
    end
    if option ~= 'new' then
        trench(3, 'B03', side, 4080, dir * -9800, 90, '1:62:0')
        trench(62, 'C', side, 5180, dir * -9800, 270, '0:3:1')
    end
    trench(63, 'T', side, 6600, dir * -9700, 270)
    trench(64, 'K', side, 7000, dir * -10300, 270)
    trench(66, 'D', side, 7800, dir * -11300, 270)
    trench(67, 'L', side, 8100, dir * -12500, 270)
    if option == 'bunker' then
        trench(71, 'R', side, 9900, dir * -12300, 270)
    end
    local opening = {
        instance = map.instance,
        region = map.region,
        depth = map.depth,
        age = map.age,
        previous = map.previous,
        count = #rows,
        rows = rows,
    }
    return opening
end
local function route(fixture, source, region, option)
    local env, open = start(fixture, source)
    local _, _, _, lib = fixture.mechanic('carry', source)
    local frontier, recover = lib('Frontier'), lib('Recover')
    local _, visit, here, there, rule, dir, side = push(fixture, source, region)
    there.age = 16
    local landing = {
        absent = 'absent',
        downgrade = 'advanced',
        clone = 'clone',
        cut = 'cut',
        wrongEnd = 'wrongEnd',
        preTurn = 'turned',
        unknown = 'new',
    }
    local opening = next_field(rule, there, side, dir, landing[option])
    local report = next_field(rule, there, side, dir, option == 'preTurn' and 'turned' or option)
    local h = assert(open())
    assert(h.record(1, 15, 2, facts(env, region, 'battle', 3, 2), visit.pair))
    assert(h.record(2, 16, 3, facts(env, region, 'battle', 2, 2), { opening = opening, report = report }))
    if option ~= 'early' then
        assert(h.record(3, 17, nil, facts(env, region, 'quiet', 2, 3)))
    end
    if option == 'auto' then
        assert(h.record(4, 17, nil, facts(env, region, 'auto', 3, 2)))
    end
    if region == 32 and (option == 'superseded' or option == 'reversed') then
        assert(h.record(4, 18, nil, facts(env, region, 'quiet', 3, 4)))
        if option == 'reversed' then
            assert(h.record(5, 18, nil, facts(env, region, 'auto', 4, 3)))
        end
    end
    local cold = assert(open(assert(h.save())))
    here.age, here.previous = 18, 4
    local function restore()
        local fields, why = recover.line(env, frontier, cold, here)
        if not fields then
            return nil, why
        end
        local byID = {}
        for _, work in ipairs(rule.fieldworks(fields, here, env.rt.util)) do
            assert(not work.occupied, 'garrison carried into the new battle')
            byID[work.id] = work
        end
        return byID, fields.count
    end
    return restore, here, side
end

local function check_join(confirm, rows, count, side, option)
    if option == 'dead' then
        confirm(count == 7 and not rows[3] and #rows[5].peers == 0 and #rows[4].peers == 0)
    else
        confirm(count == 8 and rows[3].side ~= side and rows[3].hp == 317.5)
        local turn = option == 'preTurn'
        local name = ({ upgrade = 'A', preTurn = 'B03' })[option] or 'B'
        confirm(rows[3].tag == name and #rows[3].peers == 2)
        confirm(rows[5].peers[1].key == (turn and '5:0>3:0' or '5:0>3:1'))
        confirm(rows[4].peers[1].key == (turn and '4:1>3:1' or '4:1>3:0'))
    end
end

local function returning(confirm, fixture, source, region, option)
    local restore, here, side = route(fixture, source, region, option)
    local rows, count = restore()
    assert(rows, count)
    confirm(rows[1].side == 'F1' and rows[2].side == 'F2')
    confirm(rows[5].tag == 'A' and rows[6].side == side and not rows[8])
    confirm(not (rows[7] or rows[9] or rows[10] or rows[11]))
    confirm(rows[12].side ~= side and rows[12].tag == 'B03') -- fresh ID, not the colliding engine ID 3
    confirm(rows[12].peers[1].key == '12:1>13:0' and rows[13].peers[1].key == '13:0>12:1')
    check_join(confirm, rows, count, side, option)
    if region == 32 then
        here.defender = 'Faction1_Strategic'
    else
        here.defender = 'Faction2_Strategic'
    end
    confirm(not restore())
    here.defender = region == 32 and 'Faction2_Strategic' or 'Faction1_Strategic'
    here.previous = 5
    confirm(not restore())
    here.previous, here.age = 4, 16
    confirm(not restore())
    here.age, here.instance = 18, 'another'
    confirm(not restore())
end

-- No result or quiet month. Use the mapped deployments and their two censuses.
local function observed(fixture, source, region, level, option, shape)
    local env, _, history = start(fixture, source)
    local _, _, _, lib = fixture.mechanic('carry', source)
    local recover = lib('Recover')
    env.book, env.frontier = history, lib('Frontier')
    local logs = {}
    env.log = function(message)
        logs[#logs + 1] = message
    end
    local first = shape and shape.campaign and level
    local _, visit, _, _, rule, dir, side, data = push(fixture, source, region, shape, first)
    env.depthData = data
    local function field(depth, age, previous)
        local map = assert(env.depth.field(env.depthData, region, depth, age, previous))
        return rule.battle(env.carryData, map, age, previous, env.rt.util)
    end
    local here, there, target = field(level, 15, 2), field(level + 1, 16, 3), field(level, 18, 4)
    for _, report in pairs(visit.pair) do
        report.instance, report.depth, report.previous = here.instance, level, here.previous
        local rows = report.rows
        rows[1] = rule.row(1, 'H', 'F1', '001', false, here.homeX, here.homeY, 90, 2000, 2000) .. '#'
        rows[2] = rule.row(2, 'H', 'F2', '001', false, here.awayX, here.awayY, 90, 2000, 2000) .. '#'
        -- Both MG posts, mortar and bunker disappear, including their socket records.
        rows[3], rows[7] = rows[3] .. ',1:7:0', rows[7] .. '0:3:1'
        -- Keep 5 within the combined length of two long trenches from 3.
        rows[5] = rows[5]:gsub('|%-2500|', '|-5800|') .. ',1:12:0'
        rows[12] = rule.row(12, 'R', side, '001', false, 4400, dir * 6900, 270, 800, 800) .. '#0:5:1'
        report.count = #rows
    end
    local initial = {
        preTurn = 'turned',
        downgrade = 'advanced',
        unknown = 'new',
        dead = 'plain',
        upgrade = 'plain',
        nearWreck = 'plain',
        turned = 'plain',
    }
    local opening = next_field(rule, there, side, dir, initial[option] or option)
    local report = next_field(rule, there, side, dir, option == 'preTurn' and 'turned' or option)
    opening.rows[3] = opening.rows[3]:gsub('317%.5', '318.5')
    local second = { opening = opening, report = report }
    if option == 'bunker' then
        for _, census in pairs(second) do
            local rows = census.rows
            rows[6] = rows[6] .. ',1:71:0'
            rows[#rows] = rows[#rows] .. '0:62:1'
        end
    end
    local function project(missing)
        local packet, why = recover.back(env, here, visit.pair, there, second, target, missing)
        if not packet then
            return nil, why
        end
        local rows = {}
        for _, work in ipairs(rule.fieldworks(packet, target, env.rt.util)) do
            assert(not work.occupied and not work.tag:match('^[MTOKLDRU]'), 'retained crew or emplacement')
            rows[work.id] = work
        end
        return rows, packet.count
    end
    return project,
        {
            side = side,
            depthData = env.depthData,
            here = here,
            there = there,
            target = target,
            first = visit.pair,
            second = second,
            logs = logs,
        }
end

local function deployed(confirm, fixture, source, region, level)
    for _, option in ipairs({ 'plain', 'dead', 'upgrade', 'preTurn', 'bunker' }) do
        local project, run = observed(fixture, source, region, level, option)
        local side = run.side
        local rows, count = project()
        assert(rows, count)
        confirm(rows[1].side == 'F1' and rows[2].side == 'F2')
        confirm(rows[5].tag == 'A' and rows[6].side == side and not rows[9])
        confirm(rows[13].side ~= side and rows[13].peers[1].key == '13:1>14:0')
        confirm(rows[14].connections == '0:13:1') -- no B bunker joint
        check_join(confirm, rows, count, side, option)
        confirm(#run.logs == ((option == 'dead' or option == 'bunker') and 11 or 10))
        run.target.age = 16 -- prospective check with age fixed at the second deployment
        assert(project())
    end
end

local function gaps(confirm, fixture, source)
    local project = observed(fixture, source, 32, 1, 'absent')
    confirm(not project())
    confirm(not project({ [3] = true }))
    local rows, count = project({ [3] = true, [4] = true })
    assert(rows, count)
    confirm(count == 6 and not rows[3] and not rows[4] and #rows[5].peers == 0)
    local full, run = observed(fixture, source, 32, 1, 'plain')
    for _, missing in ipairs({ false, { [2] = true }, { [5] = true }, { [3] = 'gap' }, { [70] = true } }) do
        confirm(not full(missing))
    end
    rows = assert(full({ [3] = true }))
    confirm(not rows[3] and #rows[4].peers == 0 and #rows[5].peers == 0)
    local opening = run.second.opening.rows
    opening[3] = opening[3]:gsub('318%.5', '800')
    rows = assert(full())
    confirm(not rows[3] and #rows[4].peers == 0 and #rows[5].peers == 0)
end

local function conflicts(confirm, fixture, source)
    local project, run = observed(fixture, source, 32, 1, 'plain')
    -- The new B trench would land exactly on the closing A wreck, even though
    -- it has an unrelated local label. Never assign it a new A label.
    for _, report in pairs(run.second) do
        report.rows[5] = report.rows[5]:gsub('|4080|%-9800|', '|1900|-14000|')
    end
    local rows, why = project()
    confirm(not rows and why:find('occupied return site', 1, true), why)
    -- Within A, neither a changed surviving joint nor a revived wreck is safe.
    local valid, original = observed(fixture, source, 32, 1, 'plain')
    local pair, first = original.first, run.first
    pair.opening.rows[9] = first.report.rows[9]
    pair.report.rows[9] = first.opening.rows[9]
    confirm(not valid())
    pair.opening.rows[9], pair.report.rows[9] = first.opening.rows[9], first.report.rows[9]
    pair.report.rows[3] = pair.report.rows[3]:gsub('1:5:0,', '')
    pair.report.rows[5] = pair.report.rows[5]:gsub('0:3:1,', '')
    confirm(not valid())
end

-- Both source populations fit; the combined return must fit as well.
local function capacity(confirm, fixture, source)
    local project, run = observed(fixture, source, 32, 1, 'plain')
    local rule = fixture.mechanic('carry', source)
    local function add(pair, first, count, y)
        for _, packet in pairs(pair) do
            for i = first, first + count - 1 do
                local body = rule.row(i, 'B', 'F1', '001', false, i, y, 270, 800, 800)
                packet.count = packet.count + 1
                packet.rows[packet.count] = body .. '#'
            end
        end
    end
    add(run.first, 1000, 92, 0)
    add(run.second, 2000, 92, -10500)
    local rows, count = project()
    assert(rows, count)
    confirm(count == 192)
    add(run.second, 3000, 1, -10500)
    local refused, why = project()
    confirm(not refused and why:find('incomplete deployment', 1, true), why)
end

local function ownership(confirm, fixture, source, region)
    local project, run = observed(fixture, source, region, 2, 'plain')
    local first = run.first
    -- An occupying company at ceasefire cannot sever the joint to the cut.
    first.report.rows[5] = first.report.rows[5]:gsub('|F[12]|001|0|', '|' .. run.side .. '|001|1|')
    local rows = assert(project())
    confirm(rows[5].side == rows[3].side and rows[5].side ~= run.side and rows[5].connections == '0:3:1')
    -- Keep both graphs complete but give a rear trench no opening site.
    table.remove(first.opening.rows, 6)
    first.opening.count = first.opening.count - 1
    first.report.rows[6] = first.report.rows[6]:gsub('9430', '6000')
    local refused, reason = project()
    confirm(not refused and reason:find('unknown left origin', 1, true), reason)
end

local function deployment_changes(confirm, fixture, source)
    local project, run = observed(fixture, source, 32, 1, 'upgrade')
    local second = run.second
    second.opening.rows[3] = second.opening.rows[3]:gsub('|B|F1|011|', '|A|F1|001|'):gsub('318%.5', '800')
    local rows = assert(project())
    confirm(rows[3].tag == 'A' and rows[3].hp == 317.5 and #rows[3].peers == 2)
    local function denied(restore, expected)
        local packet, reason = restore()
        confirm(not packet and reason:find(expected, 1, true), reason or expected)
    end
    second.opening.rows[3] = second.opening.rows[3]:gsub('|F1|', '|F2|')
    denied(project, 'unproven landing')
    local changed, extra = observed(fixture, source, 32, 1, 'plain')
    for _, census in pairs(extra.second) do
        census.rows[1] = census.rows[1] .. '0:53:1'
        census.rows[3] = census.rows[3] .. ',1:68:0'
    end
    denied(changed, 'extra landing joint')
    denied(observed(fixture, source, 32, 1, 'turned'), 'turn after deployment')
end

local function unsafe(confirm, fixture, source)
    for _, option in ipairs({ 'clone', 'nearWreck', 'downgrade', 'cut', 'wrongEnd', 'unknown' }) do
        local project = observed(fixture, source, 32, 1, option)
        local rows, why = project()
        confirm(not rows and type(why) == 'string', option)
    end
    local bunker, mixed = observed(fixture, source, 32, 1, 'bunker')
    local opening = mixed.second.opening
    table.remove(opening.rows)
    opening.rows[6] = opening.rows[6]:gsub(',1:71:0', '')
    opening.count = opening.count - 1
    local rejected, reason = bunker()
    confirm(not rejected and reason:find('unknown emplacement origin', 1, true), reason)
    local project, run = observed(fixture, source, 32, 1, 'plain')
    local here, there, current, first, second = run.here, run.there, run.target, run.first, run.second
    local function refused(t, key, value)
        local original = t[key]
        t[key] = value
        local rows, why = project()
        confirm(not rows and type(why) == 'string', key)
        t[key] = original
    end
    refused(here, 'awayY', here.awayY + 1)
    refused(there, 'defender', 'Faction1_Strategic')
    refused(current, 'instance', there.instance)
    refused(current, 'previous', 5)
    refused(current, 'age', 15)
    refused(current, 'region', 19)
    refused(second.opening, 'age', 17)
    refused(second.report, 'count', 193)
    refused(first.report, 'previous', 1)
    refused(first.opening.rows, 9, first.report.rows[9]:gsub('|100|', '|001|'))
    local rows = second.report.rows
    refused(rows, 3, rows[3]:gsub('4700', '4701'))
    refused(rows, 3, rows[3]:gsub('|B|', '|C|'))
    refused(rows, 4, rows[4]:gsub('#.*', '#'))
    refused(rows, 1, rows[2])
    refused(second.opening.rows, 3, rows[3]:gsub('|011|', '|100|'):gsub('317%.5', '0'))
    -- Each graph is reciprocal in isolation, but an old joint disappeared.
    rows[3], rows[4] = rows[3]:gsub('#.*', '#'), rows[4]:gsub('#.*', '#')
    confirm(not project())
end

local function ammo_dump_withdrawal(confirm, fixture, source)
    local env = start(fixture, source)
    local rule, _, _, lib = fixture.mechanic('carry', source)
    local frontier, push_mod = lib('Frontier'), lib('Push')
    local project, run = observed(fixture, source, 32, 1, 'plain')
    -- Append an Ammo Dump ('U') spur linked to trench 62 on both opening and closing of the second battle.
    local u_row = rule.row(72, 'U', run.side, '001', false, 5600, -10200, 270, 800, 800) .. '#0:62:1'
    for _, report in pairs(run.second) do
        report.rows[6] = report.rows[6] .. ',1:72:0'
        report.count = report.count + 1
        report.rows[report.count] = u_row
    end
    -- 1. Recover.back withdraws 'U' cleanly and prunes its joint from trench 62.
    local rows, count = project()
    confirm(rows and count == 8 and not rows[72])
    -- 2. Frontier.cross withdraws 'U' cleanly when crossing from there -> target.
    local cross_plan, cross_why =
        frontier.cross(rule, run.there, { pair = run.second, result = 'attacker_won' }, run.target, env.rt.util)
    confirm(cross_plan and not cross_why, cross_why)
    local saw_withdrawn_u = false
    for _, w in ipairs(cross_plan.withdrawn) do
        if w.id == 72 and w.tag == 'U' then
            saw_withdrawn_u = true
        end
    end
    for _, step in ipairs(cross_plan.order) do
        confirm(step.original.tag ~= 'U')
    end
    confirm(saw_withdrawn_u)
    -- 3. Push.check omits 'U' cleanly and Push.back accepts a report containing 'U' without failing.
    local push_env = { carry = rule, frontier = frontier, util = env.rt.util }
    local checked, why = push_mod.check(push_env, run.there, run.second.report)
    confirm(checked and checked > 0 and not why, why)
    local host = {
        guard = function()
            return true
        end,
        commands = function()
            return '68', '70'
        end,
        read = function()
            return nil
        end,
        preview = function()
            return true
        end,
        create = function()
            return nil, 'dry', true
        end,
        wound = function()
            return true
        end,
        funds = function()
            return 500, 500
        end,
        notice = function() end,
    }
    local pushed = push_mod.back(true, push_env, host, run.there, run.second.report)
    confirm(pushed and pushed.tick)
end

return function(confirm, fixture, source, session, settlement, advance)
    start, facts, push = session, settlement, advance
    deployed(confirm, fixture, source, 32, 1)
    ammo_dump_withdrawal(confirm, fixture, source)
    gaps(confirm, fixture, source)
    conflicts(confirm, fixture, source)
    capacity(confirm, fixture, source)
    deployment_changes(confirm, fixture, source)
    unsafe(confirm, fixture, source)
    for _, region in ipairs({ 19, 32 }) do
        ownership(confirm, fixture, source, region)
        deployed(confirm, fixture, source, region, 2)
        for _, option in ipairs({ 'plain', 'dead', 'upgrade', 'preTurn' }) do
            returning(confirm, fixture, source, region, option)
        end
        for _, option in ipairs({
            'bunker',
            'absent',
            'early',
            'auto',
            'clone',
            'nearWreck',
            'downgrade',
            'cut',
            'wrongEnd',
            'unknown',
            'turned',
        }) do
            local restore = route(fixture, source, region, option)
            local rows, why = restore()
            confirm(not rows and type(why) == 'string')
            if option == 'nearWreck' then
                confirm(why:find('shifted since deployment', 1, true), why)
            end
        end
    end
    for _, option in ipairs({ 'superseded', 'reversed' }) do
        local restore = route(fixture, source, 32, option)
        local rows, why = restore()
        confirm(not rows and why:find('superseded return', 1, true))
    end
    return observed
end
