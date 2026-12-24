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

-- The AI improved its line in place; the old label no longer exists.
local function upgrade(visit)
    local rows = visit.pair.report.rows
    rows[3] = rows[3]:gsub('^3|B|', '88|A|')
    -- Include the actual B03 -> A03 orientation from P216, but in the
    -- crossing strip. In that battle the upgraded site was left behind.
    local first = visit.pair.opening.rows
    first[12] = first[12]:gsub('^12|A03|', '77|B03|')
    for i = 4, 5 do
        rows[i] = rows[i]:gsub(':3:', ':88:')
    end
end

local function fake(rule, target, side, fault)
    local rows, log = {}, {}
    local t = { creates = 0, checks = 0, hits = 0, funds = 1100, log = log, open = true, rows = rows }
    rows[51] = rule.row(51, 'H', 'F1', '001', false, target.homeX, target.homeY, 90, 2000, 2000) .. '#'
    rows[52] = rule.row(52, 'H', 'F2', '001', false, target.awayX, target.awayY, 90, 2000, 2000) .. '#'
    local enemy = side == 'F1' and 'F2' or 'F1'
    rows[91] = rule.row(91, 'B03', enemy, '001', false, 3300, 140, 90, 800, 800) .. '#'
    t.otherWork = rows[91]
    local host = {}
    function host.guard(field, arm)
        local valid = arm == side and field.instance == target.instance and field.region == target.region
        return valid and t.open
    end
    function host.balances()
        t.samples = (t.samples or 0) + 1
        return t.funds, t.enemy or 700
    end
    function host.notice(message)
        assert(#message <= 38 and not t.notified, 'duplicate or oversized notice')
        t.notified = message
        return fault ~= 'silent'
    end
    function host.commands()
        return 51, t.other or 52
    end
    function host.log(text)
        log[#log + 1] = text
        return true
    end
    function host.read(id)
        if id == 91 then
            t.looked = true
            error('read enemy')
        end
        if fault == 'unseen' and id == 83 then
            error('no contacts')
        end
        if fault == 'badRow' and id == 85 then
            return rows[id] .. '0:6:2', true
        end
        if fault == 'unbound' and id == 81 then
            return rows[51], true
        end
        if fault == 'orphanRead' and id == 81 then
            return nil, true
        end
        assert(id ~= 89 and id ~= 90, 'read player work')
        if t.unknown == id then
            return rows[id], nil
        end
        return rows[id], rows[id] ~= nil and id ~= t.replaced
    end
    function host.preview(arm, tag, x, y, angle)
        t.checks = t.checks + 1
        t.request = table.concat({ arm, tag, x, y, angle }, ':')
        if fault == 'orphan' or fault == 'blocked' and tag == 'C' then
            return false, 'Not Snapped'
        end
        if fault == 'emptyLabel' and tag == 'C' then
            return false, 'preview:17: '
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
        local id = ({ B = 81, A = 81, C = 83, A03 = 85 })[tag]
        assert(id and not rows[id], 'unexpected creation')
        if fault == 'refused' and tag == 'C' then
            return false, 'collision', true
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
        if fault == 'released' and t.creates == 3 then
            rows[81], rows[83], rows[85] = nil, nil, nil
        end
        if fault == 'ghost' then
            return false, 'claimed refusal'
        end
        if fault == 'nested' then
            t.tick()
        end
        return id
    end
    function host.wound(id, hp, preimage)
        assert(preimage == rows[id], 'stale wound')
        t.hits = t.hits + 1
        assert(id ~= t.replaced and id ~= 89 and id ~= 90, 'wounded player work')
        if fault == 'fee' then
            t.enemy = 699
        end
        local full = id == 83 and 600 or 800
        local old = rows[id]
        assert(old:find('|' .. full .. '|' .. full .. '#', 1, true), 'not full')
        assert(not old:match('^%d+|%w+|F[12]|%d%d%d|1|'), 'staffed wound')
        if fault ~= 'heal' then
            rows[id] = old:gsub('|00', '|01', 1):gsub('|' .. full .. '|', '|' .. hp .. '|')
        end
        return true
    end
    return t, host
end

-- The player owns these actions, not the observer. A release is different
-- from a failed read even if the old row happens to be byte-for-byte equal.
local function orders(t, fault)
    local rows = t.rows
    if fault == 'lost' then
        t.open = false
    elseif fault == 'unknownID' then
        t.unknown = 81
    elseif fault == 'missingHQ' then
        t.unknown = 52
    elseif fault == 'replaced' then
        t.replaced = 81
    elseif fault == 'sold' then
        rows[81] = nil
        rows[83] = rows[83]:gsub('1:81:0', '1:89:0')
    elseif fault == 'altered' then
        rows[85] = rows[85]:gsub('800|800', '720|800')
    elseif fault == 'staffed' then
        rows[81] = rows[81]:gsub('|001|0|', '|001|1|')
    elseif fault == 'traffic' then
        rows[81] = rows[81] .. ',1:89:0'
        rows[51] = rows[51]:gsub('|001|0|', '|001|1|') .. '0:90:1'
        rows[89], rows[90] = 'player trench', 'player spur'
        t.funds, t.enemy = 1095, 695
    end
end

local function after(t, fault)
    if fault == 'drift' then
        t.rows[81] = t.rows[81]:gsub('4699.97', '4699.98')
    elseif fault == 'traffic' then
        t.funds, t.enemy = 1080, 690
        t.rows[81] = t.rows[81]:gsub('|011|0|', '|011|1|')
    elseif fault == 'begin' then
        t.open = false
    elseif fault == 'lateSale' then
        t.replaced = 83
    elseif fault == 'anchor' then
        t.other = 53
    end
end

local function exercise(confirm, t, fault)
    local status, result = t.tick()
    if status ~= 'stopped' then
        confirm(status == 'pending' and t.hits == 0 and t.checks == 3)
        confirm((t.notified ~= nil) == (fault ~= 'released'))
        orders(t, fault)
        status, result = t.tick()
    end
    if status == 'ready' then
        t.ready = result
        local writes, samples = t.creates + t.hits, t.samples
        for i = 2, 11 do
            if i == 11 then
                after(t, fault)
            end
            status, result = t.tick()
            confirm(t.creates + t.hits == writes and t.samples == samples)
            confirm(i == 11 or status == 'audit')
        end
    end
    local total = t.creates + t.hits
    confirm(t.tick() == 'stopped' and t.creates + t.hits == total)
    return status, result, t
end

local function attempt(confirm, fixture, source, setup, region, fault)
    local _, visit, field, target, rule, dir, side = setup(fixture, source, region)
    local _, _, rt, lib = fixture.mechanic('carry', source)
    addWork(rule, visit, dir)
    if fault == 'upgrade' then
        upgrade(visit)
    end
    local original = table.concat(visit.pair.report.rows, ';')
    local t, host = fake(rule, target, side, fault)
    local env = { carry = rule, frontier = lib('Frontier'), util = rt.util }
    local push = lib('Push')
    confirm(not push.open(false, env, host, field, visit, target))
    t.open = false
    confirm(not push.open(true, env, host, field, visit, target))
    t.open = true
    local notice = host.notice
    host.notice = nil
    confirm(not push.open(true, env, host, field, visit, target) and t.creates == 0)
    confirm(#t.log == 2 and t.log[2]:find('Push landing refused: no damage path', 1, true))
    t.log[1], t.log[2] = nil, nil
    host.notice = notice
    t.tick = assert(push.open(true, env, host, field, visit, target))
    local status, result = exercise(confirm, t, fault)
    confirm(original == table.concat(visit.pair.report.rows, ';'), 'edited battle evidence')
    confirm(not t.looked and t.rows[91] == t.otherWork, 'enemy work')
    return status, result, t
end

local function refusals(confirm, fixture, source, setup, region)
    for _, fault in ipairs({ 'blocked', 'refused' }) do
        local phase, partial, test = attempt(confirm, fixture, source, setup, region, fault)
        confirm(phase == 'partial' and not partial.ids[4] and partial.missing[4] and test.checks == 3)
        confirm(test.hits == 2 and partial.ids[12] == 85 and test.rows[81]:sub(-1) == '#')
        local expected = fault == 'blocked' and 'preview omitted 4 Not Snapped' or 'create omitted 4 collision'
        confirm(test.log[3]:find(expected, 1, true))
    end
end

-- Moving the only linked pair south of the shared strip leaves no order.
local function empty(confirm, fixture, source, setup)
    local _, visit, field, target, rule, _, side = setup(fixture, source, 32)
    for _, roster in ipairs({ visit.pair.opening, visit.pair.report }) do
        roster.rows[3] = roster.rows[3]:gsub('9100', '5300')
        roster.rows[4] = roster.rows[4]:gsub('9400', '5600')
    end
    local _, _, rt, lib = fixture.mechanic('carry', source)
    local t, host = fake(rule, target, side)
    local env = { carry = rule, frontier = lib('Frontier'), util = rt.util }
    local tick, why = lib('Push').open(true, env, host, field, visit, target)
    confirm(not tick and why:find('empty crossing') and t.creates == 0 and t.checks == 0)
end

local function crossings(confirm, fixture, source, setup)
    for _, region in ipairs({ 32, 19 }) do
        local status, receipt, t = attempt(confirm, fixture, source, setup, region)
        confirm(status == 'complete' and t.samples == 12 and t.hits == 3 and t.creates == 3, tostring(receipt))
        confirm(receipt.ids[3] == 81 and receipt.ids[4] == 83 and receipt.ids[12] == 85)
        confirm(t.rows[81]:find('318.5|800#0:83:1', 1, true) and t.rows[83]:find('212|600#1:81:0', 1, true))
        local state, current, advanced = attempt(confirm, fixture, source, setup, region, 'upgrade')
        confirm(state == 'complete' and current.ids[88] == 81 and not current.ids[3])
        confirm(advanced.rows[81]:match('^81|A|') and advanced.rows[81]:find('318.5|800#0:83:1', 1, true))
        confirm(advanced.rows[83]:find('212|600#1:81:0', 1, true))
        confirm(current.ids[12] == 85 and not current.ids[77] and advanced.rows[85]:match('^85|A03|'))
        refusals(confirm, fixture, source, setup, region)
    end
end

local function players(confirm, fixture, source, setup)
    local status, ready, t = attempt(confirm, fixture, source, setup, 19, 'traffic')
    confirm(status == 'complete' and t.ready.ids[3] == 81 and ready.ids[4] == 83)
    confirm(t.hits == 3 and t.rows[81]:find('|011|1|', 1, true) and t.funds == 1080)
    for fault, key in pairs({ sold = 3, replaced = 3, staffed = 3, altered = 12, drift = 3, lateSale = 4 }) do
        local phase, receipt, test = attempt(confirm, fixture, source, setup, 32, fault)
        confirm(phase == 'partial' and not receipt.ids[key] and receipt.missing[key], fault)
        local late = fault == 'drift' or fault == 'lateSale'
        confirm(test.hits == (late and 3 or 2) and test.creates == 3, fault)
        confirm((test.ready.ids[key] ~= nil) == late and test.log[#test.log - 1]:find('left ' .. key))
        for other in pairs(receipt.missing) do
            confirm(other == key)
        end
    end
end

return function(confirm, fixture, source, setup)
    empty(confirm, fixture, source, setup)
    crossings(confirm, fixture, source, setup)
    players(confirm, fixture, source, setup)
    local partial, lost, noNotice = attempt(confirm, fixture, source, setup, 19, 'released')
    confirm(
        partial == 'partial' and noNotice.hits == 0 and lost.missing[3] and lost.missing[4] and lost.missing[12]
    )
    local _, refused = attempt(confirm, fixture, source, setup, 19, 'emptyLabel')
    confirm(refused.missing[4] == 'unknown')
    for fault, key in pairs({ unseen = 4, badRow = 12, unknownID = 3 }) do
        local status, receipt, trial = attempt(confirm, fixture, source, setup, 19, fault)
        confirm(status == 'partial' and not receipt.ids[key] and trial.hits == 2, fault)
        confirm(receipt.missing[key]:find('unreadable') and trial.creates == 3, fault)
        for _, label in ipairs({ 3, 4, 12 }) do
            confirm((receipt.ids[label] ~= nil) == (label ~= key), fault)
        end
        confirm(table.concat(trial.log, ';'):find('left ' .. key .. ' ', 1, true))
    end
    for fault, n in pairs({
        lost = 3,
        begin = 3,
        silent = 3,
        unbound = 1,
        orphanRead = 1,
        missingHQ = 3,
        anchor = 3,
        fee = 3,
        orphan = 0,
        broken = 2,
        charge = 1,
        release = 0,
        ghost = 1,
        ambiguous = 1,
        unknown = 0,
        nested = 1,
        heal = 3,
        snap = 1,
    }) do
        local phase, why, t = attempt(confirm, fixture, source, setup, 19, fault)
        confirm(phase == 'stopped' and type(why) == 'string' and t.creates == n, fault)
        confirm(t.log[#t.log]:find('stopped', 1, true))
        if fault == 'silent' then
            confirm(t.log[#t.log] == 'Push notice stopped - missing notice')
        end
    end
end
