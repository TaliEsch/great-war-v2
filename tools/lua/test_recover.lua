-- Preserve the cut edges of a captured line, even after a paid turn.
local start, facts, push
local function arrivals(trench, side, dir, shift, option)
    local turn = option == 'turned'
    if option ~= 'absent' then
        local first = (turn or option == 'wrongEnd') and '1' or '0'
        local pose = ({ turned = 'B03', upgrade = 'A', advanced = 'A' })[option] or 'B'
        local label = option == 'upgrade' and 65 or 53
        local cut = option == 'cut'
        trench(
            label,
            pose,
            side,
            -4700,
            dir * (9100 - shift),
            turn and 90 or 270,
            not cut and first .. ':54:1',
            (option == 'dead' or option == 'nearWreck') and 0 or 317.5
        )
        trench(54, 'C', side, -3600, dir * (9400 - shift), 270, not cut and '1:' .. label .. ':' .. first)
    end
end
local function next_field(rule, map, side, dir, option)
    local rows = {}
    local function trench(id, kind, owner, x, y, angle, ends, hp)
        rows[#rows + 1] = rule.row(
            id,
            kind,
            owner,
            hp == 0 and '100' or hp and '011' or '001',
            false,
            x,
            y,
            angle,
            hp or (kind == 'H' and 2000 or 800),
            kind == 'H' and 2000 or 800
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
        confirm(count == 8 and not rows[3] and #rows[5].peers == 0 and #rows[4].peers == 0)
    else
        confirm(count == 9 and rows[3].side ~= side and rows[3].hp == 317.5)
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
    confirm(rows[5].tag == 'A' and rows[6].side == side and rows[8].tag == 'M')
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

return function(confirm, fixture, source, session, settlement, advance)
    start, facts, push = session, settlement, advance
    for _, region in ipairs({ 19, 32 }) do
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
end
