-- No battle result. The same surface has to work from either approach.
local function fixture_for(fixture, source, region, depth, routes)
    local carry, base, rt, lib = fixture.mechanic('carry', source)
    local env = {
        rt = rt,
        carry = carry,
        carryData = base,
        depth = lib('Mechanics/depth'),
        depthData = routes or lib('Mechanics/depthData'),
    }
    local survey = lib('Survey')
    local map = assert(env.depth.field(env.depthData, region, depth))
    local route = env.depthData.routes[region]
    local values = { ['df.in'] = 'DF_3_1', foreign = 'keep' }
    local facts = {
        confirmed = true,
        campaign = true,
        fresh = true,
        region = region,
        depth = depth,
        year = route.year,
        age = 18,
        previous = 1,
        instance = map.instance,
        defender = route.defender,
        attacker = route.attacker,
    }
    local host = { link = {}, messages = {}, facts = facts, values = values, reads = 0, rt = rt }
    local link = host.link
    function link.KV_Get(k)
        return values[k]
    end
    function link.KV_Del(k)
        values[k] = nil
        return true
    end
    function link.KV_Set(k, v)
        values[k] = v
        return true
    end
    function link.On_Before_Cache_Tactical(callback)
        host.final = callback
        return true
    end
    function link.Log(_, msg)
        host.messages[#host.messages + 1] = msg
        return true
    end
    function host.field()
        return facts
    end
    function host.open()
        return survey.open(env, host)
    end
    function host.census(field)
        host.reads = host.reads + 1
        local rows = {
            carry.row(1, 'H', 'F1', '001', false, map.homeX, map.homeY, 90, 2000, 2000) .. '#',
            carry.row(2, 'H', 'F2', '001', false, map.awayX, map.awayY, 90, 2000, 2000) .. '#',
        }
        return {
            region = region,
            instance = field.instance,
            depth = depth,
            age = field.age,
            previous = field.previous,
            count = #rows,
            rows = rows,
        }
    end
    rt.config.enabled = true
    return host
end

local function return_to(confirm, host)
    local m = host.values
    local begin = assert(host.open())
    confirm(not m['df.in'] and host.reads == 0 and not host.final)
    confirm(begin() and not begin() and host.reads == 1 and not m['df.begin'])
    host.final()
    host.final()
    local f = host.facts
    confirm(m['df.field'] == f.region .. ':' .. f.depth .. ':18:1' and host.reads == 2 and m.foreign == 'keep')
    m['df.prior'], m['df.field'] = m['df.field'], nil
    m['df.in'] = 'DF_9_2'
    for phase, key in pairs({ begin = 'oldBegin', ['end'] = 'oldEnd' }) do
        local k = 'df.' .. phase
        m['df.' .. key], m[k] = m[k]:gsub('DF_3_1', m['df.in']), nil
    end
    f.age, f.previous = 20, 2
    if f.depth == 1 then
        f.instance = 'FAR_20X25_MAP_02_000_ALLIED_1918'
    end
    host.final = nil
end

local function later(confirm, host)
    return_to(confirm, host)
    local begin = assert(host.open())
    local m = host.values
    confirm(host.reads == 3 and host.messages[#host.messages] == 'Field native DF_9_2 matched 2 healed 0')
    confirm(host.messages[#host.messages - 3]:match('^Field deployment 2 2|H|F2'))
    confirm(not (m['df.in'] or m['df.oldBegin'] or m['df.oldEnd'] or m['df.prior']))
    confirm(begin())
    host.final()
    confirm(host.reads == 5 and m['df.field']:match(':20:2$') and m['df.end']:find('DF_9_2'))
end

-- June on Ornes: the AI's Basic reappears as an Advanced before our
-- deployment read. Keep observing that visit, including the new label.
local function upgraded(confirm, host)
    local census = host.census
    function host.census(field)
        local report = census(field)
        report.count = 3
        local before = field.previous == 1
        report.rows[3] = (before and '77|B03' or '88|A03')
            .. '|F1|001|1|-11499.98828125|-3579.97265625|90.022003173828125|800|800#'
        return report
    end
    return_to(confirm, host)
    local begin = assert(host.open())
    confirm(table.concat(host.messages, ';'):find('Field upgraded 77 88', 1, true))
    confirm(begin())
    host.final()
    confirm(host.values['df.field'] == '19:2:20:2')
    for _, key in ipairs({ 'df.begin', 'df.end' }) do
        confirm(host.values[key]:find('88|A03|F1', 1, true))
    end
end

local function different(confirm, fixture, source, make)
    for _, target in ipairs({ { 19, 2 }, { 32, 3 } }) do
        local original = make()
        return_to(confirm, original)
        local function nextVisit()
            local host = fixture_for(fixture, source, target[1], target[2])
            for key, value in pairs(original.values) do
                host.values[key] = value
            end
            return host
        end
        local host = nextVisit()
        local begin = assert(host.open())
        confirm(host.reads == 0 and host.messages[2] == 'Field not compared 32:2:18:1 different field')
        confirm(begin())
        host.final()
        confirm(host.values['df.field'] == table.concat(target, ':') .. ':18:1' and host.reads == 2)
        host = nextVisit()
        host.values['df.oldBegin'] = host.values['df.oldBegin'] .. ' '
        confirm(not host.open() and not host.final and host.reads == 0)
    end
end

local function refusals(confirm, make)
    for _, ticket in ipairs({ 'DF_1_10001', 'DF_4294967296_1', 'DF_0_1', 'DF_9_0002' }) do
        local host = make()
        host.values['df.in'] = ticket
        confirm(not host.open() and not host.values['df.in'] and not host.final)
    end
    for k, v in pairs({
        campaign = false,
        fresh = false,
        confirmed = false,
        year = 1917,
        region = 19,
        depth = 4,
        instance = 'OTHER',
        attacker = '?',
        defender = '?',
        age = 0,
        previous = -1,
    }) do
        local host = make()
        host.facts[k] = v
        confirm(not host.open() and not host.values['df.in'] and host.reads == 0 and not host.final, k)
    end
    for _, break_it in ipairs({
        function(h)
            h.values['df.prior'] = '32:2:018:1'
        end,
        function(h)
            h.values['df.oldBegin'] = nil
        end,
        function(h)
            h.values['df.oldEnd'] = h.values['df.oldEnd']:sub(2)
        end,
        function(h)
            h.facts.previous = 3
        end,
        function(h)
            h.facts.age = 17
        end,
        function(h)
            h.values['df.in'] = 'DF_3_02'
        end,
        function(h)
            h.values['df.in'] = 'DF_3_1'
        end,
        function(h)
            h.census = error
        end,
    }) do
        local host = make()
        return_to(confirm, host)
        break_it(host)
        confirm(not host.open() and not host.final and not host.values['df.prior'])
    end
end

local function failed_writes(confirm, make)
    for _, key in ipairs({ 'df.begin', 'df.end', 'df.field' }) do
        local host = make()
        local m = host.values
        confirm(host.open()())
        function host.link.KV_Set(k, v)
            m[k] = v
            return k ~= key
        end
        host.final()
        confirm(next(m) == 'foreign' and not next(m, 'foreign'))
    end
    local host = make()
    confirm(host.open()())
    function host.link.KV_Set(key, value)
        host.values[key] = value:sub(1, -2)
        return true
    end
    host.final()
    confirm(not host.values['df.begin'] and host.values.foreign == 'keep', 'truncated write')
    host = make()
    host.rt.config.effects = true
    confirm(not host.open() and host.values['df.in'])
    host.rt.config.effects = false
    host.rt.config.enabled = false
    confirm(not host.open() and host.values['df.in'] == 'DF_3_1')
    host.rt.config.enabled = true
    host.link.KV_Del = function()
        return true
    end
    confirm(not host.open() and not host.final)
    host = make()
    local begin = host.open()
    function host.link.On_Before_Cache_Tactical(cb)
        cb()
        return true
    end
    confirm(not begin() and not host.values['df.begin'])
    host = make()
    confirm(host.open()())
    host.values['df.end'] = 'other'
    host.final()
    confirm(host.values['df.end'] == 'other' and not host.values['df.begin'] and not host.values['df.field'])
end

-- A retaken region keeps its geography, not its original defending army.
local function retaken(confirm, fixture, source, data)
    for _, region in ipairs({ 19, 32, 91 }) do
        local h = fixture_for(fixture, source, region, 2, data)
        local f, route = h.facts, data.routes[region]
        f.attacker, f.defender = f.defender, f.attacker
        local census = h.census
        function h.census(field)
            confirm(field.holder == route.attacker and field.defender == route.defender)
            return census(field)
        end
        confirm(h.open()())
        h.final()
        confirm(h.reads == 2 and h.values['df.field'] == region .. ':2:18:1')
        confirm(h.messages[1]:match(' ' .. route.attacker .. '$') ~= nil)
        local bad = fixture_for(fixture, source, region, 2, data)
        bad.facts.attacker = bad.facts.defender
        confirm(not bad.open() and bad.reads == 0)
    end
    local pilot = fixture_for(fixture, source, 32, 2)
    local f = pilot.facts
    f.attacker, f.defender = f.defender, f.attacker
    confirm(not pilot.open() and pilot.reads == 0)
end

return function(confirm, fixture, source)
    for _, region in ipairs({ 19, 32 }) do
        for depth = region == 32 and 1 or 2, 3 do
            later(confirm, fixture_for(fixture, source, region, depth))
        end
    end
    local function make()
        return fixture_for(fixture, source, 32, 2)
    end
    local _, _, _, lib = fixture.mechanic('depth', source)
    local data = lib('Mechanics/V2_CampaignFields')(lib('Mechanics/depthData'))
    retaken(confirm, fixture, source, data)
    local function opening()
        local host = fixture_for(fixture, source, 32, 1, data)
        host.facts.age, host.facts.previous = 0, 0
        return host
    end
    local wrong = opening()
    confirm(not wrong.open() and wrong.reads == 0 and not wrong.final)
    local early = opening()
    early.facts.instance = data.sites.opening.early
    confirm(early.open()())
    early.final()
    confirm(early.values['df.field'] == '32:1:0:0' and early.reads == 2)
    for _, region in ipairs({ 16, 20, 23, 33, 40 }) do
        for _, visit in ipairs({ { 0, 0, '1914' }, { 1, 1, '1916' }, { 4, 3, '1918' } }) do
            local h = fixture_for(fixture, source, region, 1, data)
            local f = h.facts
            f.age, f.previous = visit[1], visit[2]
            f.instance = f.instance:gsub('1916$', visit[3])
            confirm(h.open()())
            h.final()
            confirm(h.values['df.field'] == region .. ':1:' .. visit[1] .. ':' .. visit[2])
            local stale = fixture_for(fixture, source, region, 1, data)
            stale.facts.instance = f.instance
            stale.facts.age, stale.facts.previous = visit[3] == '1914' and 12 or 0, 0
            confirm(not stale.open() and stale.reads == 0 and not stale.final)
        end
    end
    local same = make()
    return_to(confirm, same)
    same.facts.age = 18
    confirm(same.open() and same.reads == 3, 'same month, next battle')
    upgraded(confirm, fixture_for(fixture, source, 19, 2))
    different(confirm, fixture, source, make)
    refusals(confirm, make)
    failed_writes(confirm, make)
    return fixture_for
end
