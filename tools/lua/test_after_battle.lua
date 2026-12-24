-- Generated sites only. Two commands, any other works, no proof-kit orders.
local function scene(fixture, source, north, depth)
    local rule, base, rt = fixture.mechanic('carry', source)
    local map = {
        instance = north and base.route.next or base.route.finish,
        region = (depth == 2) == north and 19 or 32,
        depth = depth or 3,
        maximum = 4,
        homeX = north and 4820 or -7660,
        homeY = -9980,
        awayX = north and 6740 or 4820,
        awayY = 12420,
    }
    map.defender = map.region == 32 and 'Faction2_Strategic' or 'Faction1_Strategic'
    local field = rule.battle(base, map, 23, 7, rt.util)
    rt.config.enabled = true
    rt.modules = { { rule = rule, data = field } }
    local function packet(...)
        local rows = { ... }
        return {
            instance = map.instance,
            region = map.region,
            depth = map.depth,
            age = 23,
            previous = 7,
            count = #rows,
            rows = rows,
        }
    end
    local function command(home, lost)
        local side = home ~= lost and 'F1' or 'F2'
        local x = home and map.homeX or map.awayX
        local y = home and map.homeY or map.awayY
        return rule.row(home and 13 or 14, 'H', side, '001', lost, x, y, 90, 2000, 2000) .. '#'
    end
    local allies = map.region == 32
    local before = {
        dest = map.region,
        defender = map.defender,
        attacker = allies and 'Faction1_Strategic' or 'Faction2_Strategic',
        stars = 5 - map.depth,
        maximum = 4,
    }
    local facts = {
        result = 'battle',
        confirmed = true,
        continuous = true,
        before = before,
        settled = rt.util.copy(before),
    }
    return rule, field, rt, command, packet, facts
end

local function save(confirm, rt, first, last)
    local rule, field = rt.modules[1].rule, rt.modules[1].data
    local root = rt.store.start(rt, 0)
    local event = { kind = 'carry_return', round = 0, confirmed = true, opening = first, payload = last }
    rt.core.dispatch(rt, root, event)
    confirm(not root.slots.carry.disabled and not next(root.active))
    local firstStamp, lastStamp = rule.stamps(root.slots.carry.data, 'local_pair', field, rt.util)
    for _ = 1, 2 do
        root = rt.store.start(rt, 0, root, true)
    end
    -- A repeated return cannot swap in the unoccupied opening.
    rt.core.dispatch(
        rt,
        root,
        { kind = 'carry_return', round = 0, confirmed = true, opening = rt.util.copy(first), payload = first }
    )
    local pair = root.slots.carry.data
    local a, b = rule.stamps(pair, 'local_pair', field, rt.util)
    confirm(firstStamp == a and lastStamp == b and a ~= b)
    return pair
end

local function commands(confirm, fixture, source, north)
    local rule, field, rt, hq, packet, facts = scene(fixture, source, north)
    local first = packet(hq(true, false), hq(false, false))
    local last = packet(hq(true, north), hq(false, not north))
    confirm(not rule.witness and not rule.recover)
    if north then
        local expected = 'C2:local_pair:V2_THIONVILLE_EXT_SLICE3_ALLIED_1916:32:3:23:7:2:78:1064042455\n'
            .. '13|H|F2|001|1|4820|-9980|90|2000|2000#\n14|H|F2|001|0|6740|12420|90|2000|2000#\n'
        confirm(rule.encode(last, 'local_pair', field, rt.util) == expected)
    end
    local pair = save(confirm, rt, first, last)
    local kept = assert(rule.holdover(pair, field, facts, rt.util))
    confirm(kept.count == 2 and kept.rows[1] == first.rows[1] and kept.rows[2] == first.rows[2])
    confirm(pair.report.rows[1] == last.rows[1] and pair.report.rows[2] == last.rows[2])
    for key, value in pairs({ stars = 1, maximum = 3, dest = 5, attacker = '?', defender = '?' }) do
        local broken = rt.util.copy(facts)
        broken.settled[key] = value
        local line, why = rule.holdover(pair, field, broken, rt.util)
        confirm(not line and type(why) == 'string')
    end
    facts.result = 'auto'
    confirm(not rule.holdover(pair, field, facts, rt.util))
    facts.result = 'battle'
    facts.continuous = false
    confirm(not rule.holdover(pair, field, facts, rt.util))
    facts.continuous = true
    facts.before.attacker, facts.before.defender = facts.before.defender, facts.before.attacker
    confirm(not rule.holdover(pair, field, facts, rt.util))
    facts.settled = rt.util.copy(facts.before)
    confirm(not rule.holdover(pair, field, facts, rt.util))
end

local function additions(confirm, rule, field, rt, incoming, pair)
    local more = rt.util.copy(incoming)
    more.count = 6
    more.rows[6] = '71|B|F2|001|0|50|170|270|800|800#1:41:0'
    more.rows[4] = more.rows[4] .. ',0:71:1'
    confirm(rule.observe(pair, field, more, rt.util) == 5)
    local function reasons(i, pattern, replacement, event)
        local changed = rt.util.copy(more)
        changed.rows[i] = changed.rows[i]:gsub(pattern, replacement)
        local a = rule.audit(pair, field, changed, rt.util)
        local out = table.concat(a.notes, ';')
        confirm(a.matched < a.expected and out:find(event, 1, true) and out:find('extra 71', 1, true), out)
        confirm(not pcall(rule.observe, pair, field, changed, rt.util))
    end
    reasons(5, '|960|', '|958|', 'moved? 40 43')
    reasons(5, '|B02|', '|B05|', 'turned 40 43')
    reasons(5, '|F2|', '|F1|', 'side 40 43')
    reasons(4, '|000|', '|001|', 'damage 17 41')
    reasons(3, '|A03|', '|B03|', 'changed 32 42') -- downgrades are not improvements
    reasons(5, '|B02|', '|A05|', 'turned 40 43')
    local improved = rt.util.copy(more)
    improved.rows[5] = improved.rows[5]:gsub('|B02|', '|A02|')
    local result = rule.audit(pair, field, improved, rt.util)
    confirm(result.matched == result.expected and result.healed == 0 and result.notes[5] == 'upgraded 40 43')
    for _, ruleChange in ipairs({
        { '|90|', '|91|' },
        { '|F2|', '|F1|' },
        { '|800|800#', '|800|900#' },
        { '|800|800#', '|700|800#' },
    }) do
        local bad = rt.util.copy(improved)
        bad.rows[5] = bad.rows[5]:gsub(ruleChange[1], ruleChange[2])
        confirm(not pcall(rule.observe, pair, field, bad, rt.util), 'invalid upgrade')
    end
end

local function repaired_upgrade(confirm, rule, field, rt, incoming, pair)
    local damaged = rt.util.copy(pair)
    damaged.report.rows[3] = damaged.report.rows[3]:gsub('|A03|', '|B03|')
    local result = rule.audit(damaged, field, incoming, rt.util)
    confirm(result.matched == 5 and result.healed == 1 and result.notes[3] == 'upgraded 32 42')
    for _, invalid in ipairs({ '|011|0|60|40|270|400|', '|000|0|60|40|270|800|' }) do
        local bad = rt.util.copy(incoming)
        bad.rows[3] = bad.rows[3]:gsub('|001|0|60|40|270|800|', invalid)
        confirm(not pcall(rule.observe, damaged, field, bad, rt.util), 'invalid repair during upgrade')
    end
end

local function revisit(confirm, rule, field, rt, kept, pair)
    local incoming = rt.util.copy(kept)
    incoming.age, incoming.previous = 30, 8
    local numbers = { [13] = 27, [14] = 36, [17] = 41, [32] = 42, [40] = 43 }
    for i, text in ipairs(incoming.rows) do
        local id = text:match('^%d+')
        incoming.rows[i] = text:gsub('^%d+', tostring(numbers[tonumber(id)])):gsub(':(%d+):', function(n)
            return ':' .. numbers[tonumber(n)] .. ':'
        end)
    end
    additions(confirm, rule, field, rt, incoming, pair)
    local function compare()
        return rule.observe(pair, field, incoming, rt.util)
    end
    local n, healed = compare()
    confirm(n == 5 and healed == 0)
    local trial = rt.util.copy(field)
    trial.ordinary = nil
    confirm(not pcall(rule.observe, pair, trial, incoming, rt.util), 'test field')
    confirm(not pcall(rule.observe, { report = pair.report }, field, incoming, rt.util), 'no opening')
    local sparse = rt.util.copy(incoming)
    sparse.rows[5], sparse.count = nil, 4
    confirm(not pcall(rule.observe, pair, field, sparse, rt.util), 'lost intact trench')
    incoming.age = field.age
    confirm(compare() == 5, 'same month')
    confirm(rule.repeat_visit(kept, incoming, field, field.age, rt.util) == 5)
    incoming.age = field.age - 1
    confirm(not pcall(compare), 'older')
    confirm(not pcall(rule.repeat_visit, kept, incoming, field, incoming.age, rt.util))
    incoming.age = 30
    local wound = incoming.rows[3]
    incoming.rows[3] = wound:gsub('011', '001'):gsub('317%.5', '800')
    n, healed = compare()
    confirm(n == 5 and healed == 1)
    repaired_upgrade(confirm, rule, field, rt, incoming, pair)
    for _, bad in ipairs({ '400', '0' }) do
        incoming.rows[3] = wound:gsub('317%.5', bad)
        confirm(not pcall(compare))
    end
    incoming.rows[3] = wound
    incoming.previous = 9
    confirm(not pcall(compare))
    incoming.previous = 8
    -- A different reciprocal joint is a different graph even if degrees agree.
    incoming.rows[3] = wound:gsub('1:41:0', '0:41:0')
    incoming.rows[4] = incoming.rows[4]:gsub('0:42:1', '0:42:0')
    confirm(not pcall(compare))
end

local function boundaries(confirm, fixture, source)
    local rule, field, rt, hq, p = scene(fixture, source, true, 2)
    local first = p(hq(true, false), hq(false, false))
    local more = rt.util.copy(first)
    more.age, more.previous = 24, 8
    for _, bounds in ipairs({ { 0, 7 }, { 23, -1 }, { 23, 9999 } }) do
        field.age, field.previous = bounds[1], bounds[2]
        first.age, first.previous, more.previous = field.age, field.previous, field.previous + 1
        local expected = bounds[2] == 9999 and 'out of campaign range' or 'invalid source field'
        local ok, reason = pcall(rule.repeat_visit, first, more, field, more.age, rt.util)
        confirm(not ok and tostring(reason):find(expected), 'source bounds')
    end
    local _, defaults = fixture.mechanic('carry', source)
    defaults.controlHP = 401.5
    local clean, problem = pcall(rule.battle, defaults, field, 24, 8, rt.util)
    confirm(not clean and tostring(problem):find('trial field'), 'wound kit')
end

local function losses(confirm, fixture, source)
    local rule, field, rt, hq, p, facts = scene(fixture, source, true, 2)
    -- Detached trial predicates must not be necessary on either depth.
    local home, away = hq(true, false), hq(false, false)
    local first = p(
        home,
        away,
        '16|B|F1|001|0|60|40|90|800|800#1:17:0',
        '17|C|F1|000|0|90|80|90|600|600#0:16:1,1:18:1',
        '18|B03|F1|001|0|120|60|270|800|800#1:17:1'
    )
    local last = p(
        home,
        hq(false, true),
        '32|A03|F1|011|1|60|40|270|317.5|800#1:17:0',
        '17|C|F1|000|0|90|80|90|600|600#0:32:1,1:18:1',
        '18|B03|F1|110|0|120|60|270|0|800#1:17:1',
        '40|B02|F2|001|1|960|20|90|800|800#'
    )
    local pair = save(confirm, rt, first, last)
    local kept = assert(rule.holdover(pair, field, facts, rt.util))
    confirm(kept.count == 5 and kept.rows[2] == away)
    confirm(kept.rows[3] == '32|A03|F1|011|0|60|40|270|317.5|800#1:17:0')
    confirm(kept.rows[4] == '17|C|F1|000|0|90|80|90|600|600#0:32:1')
    confirm(kept.rows[5] == '40|B02|F2|001|0|960|20|90|800|800#')
    revisit(confirm, rule, field, rt, kept, pair)
    local function reject(bad)
        confirm(not rule.valid(bad, field, 0, rt.util))
        confirm(not rule.holdover(bad, field, facts, rt.util))
    end
    local extra = rt.util.copy(pair)
    extra.ready = true
    reject(extra)
    local trial = rt.util.copy(field)
    trial.turning = true
    confirm(not rule.valid(pair, trial, 0, rt.util))
    confirm(not rule.holdover(pair, trial, facts, rt.util))
    local revived = rt.util.copy(pair)
    revived.opening.rows[3] = revived.opening.rows[3]:gsub('001', '110'):gsub('800|800', '0|800')
    reject(revived)
    local absent = rt.util.copy(pair)
    table.remove(absent.report.rows, 5)
    absent.report.count = 5
    absent.report.rows[4] = absent.report.rows[4]:gsub(',1:18:1', '')
    reject(absent)
    for _, edit in ipairs({
        { 5, '110', '010' },
        { 5, '110|0', '110|1' },
        { 5, '|0|800', '|1|800' },
        { 3, '1:17:0', '' },
        { 4, '|90|80', '|91|80' },
        { 2, '^14', '15' },
    }) do
        local bad = rt.util.copy(pair)
        bad.report.rows[edit[1]] = bad.report.rows[edit[1]]:gsub(edit[2], edit[3])
        reject(bad)
    end
end

return function(confirm, fixture, source)
    commands(confirm, fixture, source, true)
    commands(confirm, fixture, source, false)
    boundaries(confirm, fixture, source)
    losses(confirm, fixture, source)
end
