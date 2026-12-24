-- Injected, independent command anchors and local identities. There is one
-- detached Advanced after the linked pair, so a refusal need not end a push.
local function addWork(rule, visit, dir)
    local defender = dir == 1 and 'F2' or 'F1'
    for _, report in ipairs({ visit.pair.opening, visit.pair.report }) do
        report.count = report.count + 1
        report.rows[report.count] = rule.row(
            12,
            'A03',
            defender,
            '011',
            false,
            4000,
            dir * 9200,
            90,
            799.25,
            800
        ) .. '#'
        report.rows[4] = rule.row(4, 'C', defender, '010', false, -3600, dir * 9400, 270, 212, 600) .. '#1:3:0'
    end
end

local function fake(rule, target, side, fault)
    local rows, log = {}, {}
    local t = { creates = 0, checks = 0, hits = 0, funds = 1100, log = log, open = true, rows = rows }
    rows[51] = rule.row(51, 'H', 'F1', '001', false, target.homeX, target.homeY, 90, 2000, 2000) .. '#'
    rows[52] = rule.row(52, 'H', 'F2', '001', false, target.awayX, target.awayY, 90, 2000, 2000) .. '#'
    local host = {}
    function host.guard(field, arm)
        local valid = arm == side and field.instance == target.instance and field.region == target.region
        return valid and t.open, t.funds, 700
    end
    function host.log(text)
        log[#log + 1] = text
        return true
    end
    function host.read(id)
        return rows[id]
    end
    function host.census()
        local list = {}
        for _, line in pairs(rows) do
            list[#list + 1] = line
        end
        return {
            instance = target.instance,
            age = target.age,
            region = target.region,
            depth = target.depth,
            previous = target.previous,
            count = #list,
            rows = list,
        }
    end
    function host.preview(arm, tag, x, y, angle)
        t.checks = t.checks + 1
        t.request = table.concat({ arm, tag, x, y, angle }, ':')
        if fault == 'orphan' or fault == 'blocked' and tag == 'C' then
            return false, 'Not Snapped'
        end
        if fault == 'unknown' then
            return nil, 'API error'
        end
        if fault == 'release' then
            t.open = false
        end
        return true
    end
    function host.create(arm, tag, x, y, angle)
        assert(t.request == table.concat({ arm, tag, x, y, angle }, ':'), 'not previewed')
        t.creates = t.creates + 1
        local id = ({ B = 81, C = 83, A03 = 85 })[tag]
        assert(id and not rows[id], 'unexpected creation')
        if fault == 'refused' and tag == 'C' then
            return false, 'collision'
        end
        if fault == 'ambiguous' then
            return nil, 'unknown'
        end
        if fault == 'charge' then
            t.funds = t.funds - 1
        end
        if fault == 'snap' then
            x = x + 0.05
        end
        if tag == 'C' then
            if fault ~= 'broken' then
                rows[81] = rows[81] .. '0:83:1'
            end
            rows[id] = rule.row(id, tag, arm, '000', false, x, y, angle, 600, 600) .. '#1:81:0'
        else
            rows[id] = rule.row(id, tag, arm, '001', false, x + 0.03, y, angle, 800, 800) .. '#'
        end
        if fault == 'ghost' then
            return false, 'claimed refusal'
        end
        if fault == 'nested' then
            t.tick()
        end
        return id
    end
    function host.wound(id, hp)
        t.hits = t.hits + 1
        local full = id == 83 and 600 or 800
        local old = rows[id]
        assert(old:find('|' .. full .. '|' .. full .. '#', 1, true))
        if fault ~= 'heal' then
            rows[id] = old:gsub('|00', '|01', 1):gsub('|' .. full .. '|', '|' .. hp .. '|')
        end
        return true
    end
    return t, host
end

local function attempt(confirm, fixture, source, setup, region, fault)
    local _, visit, field, target, rule, dir, side = setup(fixture, source, region)
    local _, _, rt, lib = fixture.mechanic('carry', source)
    addWork(rule, visit, dir)
    local t, host = fake(rule, target, side, fault)
    local env = { carry = rule, frontier = lib('Frontier'), util = rt.util }
    local push = lib('Push')
    confirm(not push.open(false, env, host, field, visit, target))
    t.open = false
    confirm(not push.open(true, env, host, field, visit, target))
    t.open = true
    t.tick = assert(push.open(true, env, host, field, visit, target))
    for i = 1, 30 do
        local before = t.creates + t.hits
        if i == 2 and fault == 'lost' then
            t.open = false
        end
        if i == 11 and fault == 'drift' then
            t.rows[81] = t.rows[81]:gsub('4699.97', '4699.98')
        end
        local status, result = t.tick()
        confirm(t.creates + t.hits <= before + 1)
        if status ~= 'pending' then
            confirm(t.tick() == 'stopped' and t.creates + t.hits <= before + 1)
            return status, result, t, i
        end
    end
    error('unbounded push')
end

local function crossings(confirm, fixture, source, setup)
    for _, region in ipairs({ 32, 19 }) do
        local status, receipt, t, ticks = attempt(confirm, fixture, source, setup, region)
        confirm(status == 'complete' and ticks == 18 and t.hits == 3 and t.creates == 3, tostring(receipt))
        confirm(receipt.ids[3] == 81 and receipt.ids[4] == 83 and receipt.ids[12] == 85)
        confirm(t.rows[81]:find('318.5|800#0:83:1', 1, true) and t.rows[83]:find('212|600#1:81:0', 1, true))
        for _, fault in ipairs({ 'blocked', 'refused' }) do
            local phase, partial, test = attempt(confirm, fixture, source, setup, region, fault)
            confirm(phase == 'partial' and not partial.ids[4] and partial.missing[4] and test.checks == 3)
            confirm(test.hits == 2 and partial.ids[12] == 85 and test.rows[81]:sub(-1) == '#')
            confirm(test.log[3]:match('omitted 4'))
        end
    end
end

return function(confirm, fixture, source, setup)
    crossings(confirm, fixture, source, setup)
    for fault, n in pairs({
        lost = 1,
        orphan = 0,
        broken = 2,
        charge = 1,
        release = 0,
        ghost = 1,
        ambiguous = 1,
        unknown = 0,
        nested = 1,
        drift = 3,
        heal = 3,
        snap = 1,
    }) do
        local phase, why, t = attempt(confirm, fixture, source, setup, 19, fault)
        confirm(phase == 'stopped' and type(why) == 'string' and t.creates == n, fault)
        confirm(t.log[#t.log]:find('stopped', 1, true))
    end
end
