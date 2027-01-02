-- No native calls or receipts here. The reducer gets only complete first-field packets.
local function projection(confirm, rule, cfg, util, saved)
    local function cross(a, b)
        return rule.strip(a, b, cfg, util)
    end
    local crossing, missing = cross(saved.opening, saved.report)
    confirm(missing == nil)
    confirm(#crossing == 1 and crossing[1].original.id == 208 and crossing[1].final.hp == 401.5)
    confirm(not crossing[1].destroyed and crossing[1].y == -7580.0078125)
    local first = util.copy(saved.opening)
    -- Same ground, opposing origins, contested ownership, both strip edges.
    local function row(id, role, y)
        return rule.row(id, 'A05', role, '001', false, 540 * id, y, -30, 800, 800)
    end
    first.rows[1] = row(1, 'F2', 5280)
    first.rows[2] = row(2, 'F1', 5280)
    first.rows[3] = row(3, 'F2', 5279.9921875)
    first.rows[4] = row(4, 'F2', 15520)
    first.rows[5] = row(5, 'F2', 15519.9921875)
    local last = util.copy(first)
    last.rows[2] = row(2, 'F2', 5280)
    last.rows[5] = rule.row(1, 'A05', 'F1', '011', true, 540, 5280, -30, 12.5, 800)
    last.rows[1] = rule.row(5, 'A05', 'F2', '110', false, 2700, 15519.9921875, -30, 0, 800)
    local list = cross(first, last)
    confirm(#list == 3 and list[3].original.id == 208)
    confirm(list[1].y == -15520 and list[1].original.side == 'F2' and list[1].final.side == 'F1')
    confirm(list[1].final.hp == 12.5 and list[1].final.occupied and list[1].final.angle == -30)
    confirm(list[2].y == -5280.0078125 and list[2].destroyed and list[2].final.line == last.rows[1])
    confirm(not pcall(cross, last, first), 'ruin revived')
    local fewer = util.copy(last)
    fewer.count, fewer.rows[127] = 127, fewer.rows[128]
    fewer.rows[128] = nil
    confirm(not pcall(cross, first, fewer) and not pcall(cross, fewer, first), 'unmatched outside work')
    local function reject(index, pattern, replacement)
        local bad = util.copy(last)
        bad.rows[index] = bad.rows[index]:gsub(pattern, replacement)
        confirm(not pcall(cross, first, bad), pattern .. ' -> ' .. replacement)
    end
    reject(1, '110', '010')
    reject(1, '110', '111')
    reject(1, '110|0', '110|1')
    reject(1, '|0|800$', '|1|800')
    reject(5, '^1|', '912|')
    reject(5, 'A05', 'B05')
    reject(5, '540', '541')
    reject(5, '5280', '5279')
    reject(5, '%-30', '30')
    reject(5, '800$', '801')
    local drift = util.copy(first)
    drift.rows[1] = row(1, 'F2', 5280 + 2 ^ -40)
    confirm(not pcall(cross, drift, drift), 'lossy shift')
    list[1].final.line = 'changed'
    confirm(last.rows[5] ~= 'changed' and #cross(first, last) == 3)
end

local function saved_headers(confirm, rule, cfg, util, data)
    confirm(not pcall(rule.stamps, data, 'R32_2', cfg, util))
    local changed = util.copy(cfg)
    changed.restart = true
    local function pair(slot, ticket)
        return rule.stamps(slot, ticket or 'R32_2', changed, util)
    end
    local a, b = pair(data)
    confirm(#a < 128 and #b < 128 and a ~= b)
    confirm(a == 'C2:R32_2:FAR_20X25_MAP_02_000_ALLIED_1916:32:1:17:0:128:7087:772062025')
    confirm(b == 'C2:R32_2:FAR_20X25_MAP_02_000_ALLIED_1916:32:1:17:0:128:7089:2045185194')
    local x, y = pair(util.copy(data))
    confirm(x == a and y == b)
    x, y = pair(data, 'R32_5')
    confirm(x ~= a and y ~= b)
    local modified = util.copy(data)
    modified.report.rows[1], modified.report.rows[2] = data.report.rows[2], data.report.rows[1]
    x, y = pair(modified)
    confirm(x == a and y ~= b)
    modified.opening = nil
    confirm(not pcall(pair, modified))
end

local function line_cases(confirm, rule, cfg, util, saved)
    local first, last = util.copy(saved.opening), util.copy(saved.report)
    for i, x in ipairs({ 1460.0234375, 5300.03125 }) do
        local row = rule.row(i, 'B', 'F2', '001', false, x, 13219.9921875, -90, 800, 800)
        first.rows[i], last.rows[3 - i] = row, row
    end
    local function read(before, after)
        return rule.line(before, after, cfg, util)
    end
    local begin = read(first)
    confirm(begin[2].hp == 800 and begin[2].id == 208)
    local sites = read(first, last)
    confirm(#sites == 3 and sites[1].id == 1 and sites[2].hp == 401.5 and sites[3].id == 2)
    confirm(sites[3].y == -7580.0078125 and sites[1].x == 1460.0234375)
    local function reject(index, pattern, replacement)
        local bad = util.copy(last)
        bad.rows[index] = bad.rows[index]:gsub(pattern, replacement)
        confirm(not pcall(read, first, bad), pattern .. ' -> ' .. replacement)
    end
    reject(1, '001|0', '001|1')
    reject(2, '^1|', '999|')
    reject(1, '5300', '5302')
    reject(128, '011', '001')
    reject(2, 'F2', 'F1')
    reject(1, '|800|', '|799|')
    reject(1, '13219', '13220')
    first.rows[1] = first.rows[1]:gsub('%-90', '270')
    confirm(not pcall(read, first))
end

local function joint_cases(confirm, rule, util)
    local function edge(id, point)
        return { id = id, point = point }
    end
    local function points(w, e)
        return { { point = 0, links = w }, { point = 1, links = e } }
    end
    local function fresh()
        return {
            points({}, { edge(2, 0) }),
            points({ edge(1, 1) }, { edge(3, 0) }),
            points({ edge(2, 1) }, { edge(4, 2), edge(5, 1) }),
        }
    end
    local function read(rows, ids)
        return rule.joints(ids or { 1, 2, 3 }, rows, util)
    end
    local function partial(centre, west)
        local ids = { west and 1, 2 }
        return rule.partial(ids, { west, centre }, util)
    end
    local rows = fresh()
    confirm(partial(points({}, {})) == '')
    confirm(not pcall(partial, rows[2]))
    confirm(not pcall(partial, rows[2], rows[1]))
    confirm(partial(points({ edge(1, 1) }, {}), rows[1]) == '0:1')
    confirm(not pcall(partial, points({ edge(1, 0) }, {}), rows[1]))
    local key, outside = read(rows)
    confirm(key == '0:1/1:0' and #outside == 2 and outside[1] == '3:1>4:2' and outside[2] == '3:1>5:1')
    rows[3][2].links = {}
    local free, ends = read(rows)
    confirm(free == key and #ends == 0)
    confirm(not pcall(read, rows, { 1, 1, 2 }))
    confirm(not pcall(read, rows, { 1, 2, 32767 }))
    for i, bad in ipairs({
        {},
        { edge(2, 1) },
        { edge(2, 0), edge(4, 0) },
        { edge(3, 0) },
        { edge(1, 0) },
        { edge(2, 0), edge(2, 0) },
        { [2] = edge(2, 0) },
    }) do
        local changed = fresh()
        changed[1][2].links = bad
        confirm(not pcall(read, changed), 'accepted wrong W joint ' .. i)
    end
    rows[2][1].point = 1
    confirm(not pcall(read, rows))
    rows[2] = points({ edge(1, 1), edge(3, 0) }, {})
    confirm(not pcall(read, rows))
    rows[2] = {}
    confirm(not pcall(read, rows))
    for _, bad in ipairs({ edge(1, 0), edge(4, 8), edge(0, 1), edge(32767, 1), edge(7, -1), edge(1.5, 0) }) do
        local changed = fresh()
        changed[3][2].links = { bad }
        confirm(not pcall(read, changed))
    end
end

local function claim_packet(confirm, rule, graph, util, first, last, paint)
    local function pack()
        return rule.pack_claims(first, last, paint, 'R32_5', graph, util)
    end
    local function read(text, ticket)
        return rule.landing(text, first, last, ticket or 'R32_5', graph, util)
    end
    paint.labels[31], paint.masks[3] = 'High bit', 2 ^ 31 + 17
    local text = pack()
    local result = read(text)
    confirm(#result.works == 5 and result.command == 2 and result.works[5].destroyed)
    confirm(not pcall(read, text, 'R32_6'))
    confirm(not pcall(read, text:sub(1, -2)))
    confirm(not pcall(read, text .. 'M3:2147483665\n'))
    confirm(not pcall(read, (text:gsub('High bit', 'Roadside'))))
    confirm(not pcall(read, (text:gsub('M3:2147483665', 'M3:16'))))
    confirm(not pcall(read, text:rep(16)))
    paint.labels[31] = 'bad\nlabel'
    confirm(not pcall(pack))
    paint.labels[31], paint.masks[3] = nil, 17
    text = pack()
    local original = last.rows[3]
    last.rows[3] = original:gsub('|001|0|', '|001|1|')
    confirm(text ~= pack() and not pcall(read, text))
    last.rows[3] = original
end

-- Roster order and all IDs can change at once. Socket identity cannot.
local function revisit(confirm, rule, field, util, report)
    local current = util.copy(report)
    current.age, current.previous = 20, report.previous + 1
    for i, line in ipairs(report.rows) do
        local function swap(id)
            return '1' .. id
        end
        current.rows[1 + report.count - i] = line:gsub('^%d+', swap):gsub(':(%d+):', function(id)
            return ':' .. swap(id) .. ':'
        end)
    end
    local function compare(packet)
        return rule.repeat_visit(report, packet, field, 20, util)
    end
    local next_field = util.copy(field)
    next_field.age, next_field.previous = current.age, current.previous
    local count, healed = compare(current)
    confirm(count == report.count and healed == 0 and not pcall(compare, report))
    local function reject(transform)
        local altered = util.copy(current)
        transform(altered)
        confirm(not pcall(compare, altered))
    end
    reject(function(p)
        p.depth = p.depth + 1
    end)
    reject(function(p)
        p.previous = 9
    end)
    reject(function(p)
        p.rows[p.count] = p.rows[1]
    end)
    if report.count == 4 then
        reject(function(p)
            table.remove(p.rows, 1)
            p.count = 3
            confirm(#rule.fieldworks(p, next_field, util) == 3)
        end)
        reject(function(p)
            p.rows[5] = rule.row(819, 'B', 'F2', '001', false, 12000, 14200, 90, 800, 800) .. '#'
            p.count = 5
            confirm(#rule.fieldworks(p, next_field, util) == 5)
        end)
        local original = current.rows[1]
        current.rows[1] = original:gsub('011', '001', 1):gsub('317.5|800#', '800|800#')
        count, healed = compare(current)
        confirm(count == 4 and healed == 1)
        for _, change in ipairs({ { 'F2', 'F1' }, { '|B|', '|A|' }, { '800|800', '725|800' } }) do
            reject(function(p)
                p.rows[1] = p.rows[1]:gsub(change[1], change[2])
            end)
        end
        reject(function(p)
            p.rows[1] = p.rows[1]:gsub('|[^|]+|800|800#', '|0|800|800#')
        end)
    else
        reject(function(p)
            p.rows[6] = p.rows[6]:gsub('0:1123:1', '0:1123:0')
            p.rows[5] = p.rows[5]:gsub('1:1120:0', '0:1120:0')
            confirm(#rule.fieldworks(p, next_field, util) == 9)
        end)
    end
end

-- Two reversals meet at a branch. A new work joins after the second
-- settlement. The reverse of an already reversed edge must also change.
local function adjacent(confirm, rule, util, cfg, run, network)
    local a, b = network.works[3].original, network.works[4].original
    local old, angle, second = a.tag, a.angle, b.angle
    a.tag, a.angle, b.angle = 'A', cfg.chain.south, cfg.chain.south
    local function test(broken)
        run(nil, nil, nil, function(seat, rows)
            local function turn(key, id, new, tag, links)
                local w = seat.works[id]
                local line = rule.row(new, tag, 'F1', '001', false, w.x, w.rawY, cfg.chain.north, 800, 800)
                rows[key] = line .. '#' .. links
                confirm(seat.changed(id, { id = new, line = rows[key] }, true))
            end
            turn(4, 920, 120, 'A03', '0:23:0,0:71:0')
            turn(5, 23, 123, 'B03', '1:120:0,1:71:0')
            rows[3] = rows[3]:gsub('#.*', '#0:120:0,0:123:1,1:6:0')
            rows[4] = rows[4]:gsub('0:23:0', '0:123:1') .. ',1:80:0'
            rows[9] = rule.row(80, 'C', 'F1', '001', false, -7160, -10020, 90, 800, 800) .. '#0:120:1'
            if broken then
                rows[4] = rows[4]:gsub('0:123:1', '0:123:0')
                rows[5] = rows[5]:gsub('1:120:0', '0:120:0')
            end
            rows[1] = rule.row(63, 'H', 'F2', '001', false, cfg.northX, cfg.northY, 90, 2000, 2000) .. '#'
            local packet = {
                region = cfg.region,
                depth = 2,
                age = cfg.route.june,
                instance = cfg.route.finish,
                previous = 1,
                count = 9,
                rows = rows,
            }
            local ok, captured = pcall(seat.begin, packet)
            if broken then
                confirm(not ok and tostring(captured):find('lost contact', 1, true))
            else
                assert(ok, captured)
                revisit(confirm, rule, rule.receiving(cfg, util), util, packet)
                confirm(#captured[120].peers == 3 and #captured[123].peers == 2 and not captured[80])
            end
        end)
    end
    test(false)
    test(true)
    a.tag, a.angle, b.angle = old, angle, second
    local field = util.copy(cfg)
    field.recovery = true
    confirm(not pcall(rule.delivery, network, rule.second(field, util), util, 23))
    for _, player in ipairs({ 0, 32767, -1, 2.5 }) do
        confirm(not pcall(rule.delivery, network, cfg, util, player))
    end
end

-- Receipts are observations after the turner's independent verification.
-- A lost connection can still be reciprocal if *both* ends vanished.
local function transfer_cases(confirm, rule, util, cfg, run)
    local data = util.copy(cfg)
    data.recovery = true
    local field = rule.second(data, util)
    local function observe(seat)
        confirm(seat.player == 23 and seat.side == 'F1' and seat.heading == 'north')
        confirm(not seat.works[6] and not seat.works[44] and not seat.works[46])
        confirm(not seat.works[920] and not seat.works[23])
        local w = seat.works[45]
        confirm(w.tag == 'B' and w.hp == 401.5 and w.peers[1].peer == 44)
        return w
    end
    local function replace(w, fault)
        local id = fault == 'reuse' and 46 or 56
        local tag = fault == 'tier' and 'A03' or 'B03'
        local hp = fault == 'heal' and 800 or 401.5
        local north =
            rule.row(id, tag, 'F1', '011', false, w.x + 0.03125, w.rawY - 0.03125, cfg.chain.north, hp, 800)
        local turn = fault ~= 'restore'
        local line = turn and north .. '#1:44:0' or w.line:gsub('^45|', '56|')
        local measured = { id = id, line = line }
        return measured, turn
    end
    local function refusal(reason, edit)
        run(nil, nil, nil, function(seat)
            local w = observe(seat)
            local measured = replace(w)
            local ok, why = pcall(seat.changed, 45, edit(measured, w), true)
            confirm(not ok and tostring(why):find(reason, 1, true), tostring(why))
            confirm(not pcall(seat.begin, {}))
        end)
    end
    refusal('bad receipt', function()
        return nil
    end)
    refusal('wrong custodian', function(m)
        m.line = m.line:gsub('F1', 'F2')
        return m
    end)
    refusal('wrong custodian', function(m)
        m.line = m.line:gsub('|011|0|', '|011|1|')
        return m
    end)
    refusal('not reversed', function(m)
        m.line = m.line:gsub('|90%.022[^|]*|', '|90|')
        return m
    end)
    refusal('moved work', function(m, w)
        m.line = rule.row(56, 'B03', 'F1', '011', false, w.x, w.rawY + 0.05, cfg.chain.north, 401.5, 800)
            .. '#1:44:0'
        return m
    end)
    run(nil, nil, nil, function(seat)
        local measured = replace(observe(seat))
        local ok, why = pcall(seat.changed, 45, measured, false)
        confirm(not ok and tostring(why):find('failed restoration', 1, true))
    end)
    local function start(rows, line, turn, fault)
        local report = {
            region = field.region,
            depth = 2,
            instance = field.instance,
            age = field.age,
            previous = 1,
            rows = rows,
            count = 8,
        }
        rows[1] = rule.row(63, 'H', 'F2', '001', false, field.awayX, field.awayY, 90, 2000, 2000) .. '#'
        rows[7] = line:gsub('|011|0|', '|011|1|')
        rows[6] = rows[6]:gsub('0:45:0', turn and '0:56:1' or '0:56:0')
        if fault == 'resnap' then
            rows[7] = rows[7]:gsub('3380%.03125', '3380')
        elseif fault == 'break' then
            rows[6], rows[7] = rows[6]:gsub('#.*', '#'), rows[7]:gsub('#.*', '#')
        elseif fault == 'drift' then
            rows[8] = rows[8]:gsub('5300', '5301')
        elseif fault == 'retired' then
            report.count = 9
            rows[9] = rule.row(45, 'B', 'F1', '001', false, 9000, -8000, 90, 800, 800) .. '#'
        elseif fault == 'foreign' then
            report.region = 19
        elseif fault == 'command' then
            rows[1] = rows[1]:gsub('F2', 'F1')
        end
        return report
    end
    local function bind(seat, report, fault)
        local valid, captured = pcall(seat.begin, report)
        if not fault or fault == 'restore' then
            assert(valid, captured)
            confirm(captured[56].occupied and not captured[45] and captured[56].hp == 401.5)
            confirm(captured[56].tag == (fault == 'restore' and 'B' or 'B03'))
        else
            confirm(not valid)
        end
        confirm(not pcall(seat.begin, report) and not pcall(seat.changed, 46, {}, true))
    end
    local function check(fault)
        run(nil, nil, nil, function(seat, rows)
            local w = observe(seat)
            local measured, turn = replace(w, fault)
            -- The UI receives private copies, not the authoritative pose.
            w.hp = 800
            local ok = pcall(seat.changed, fault == 'comms' and 44 or 45, measured, turn)
            if fault == 'comms' or fault == 'reuse' or fault == 'tier' or fault == 'heal' then
                confirm(not ok and not pcall(seat.changed, 45, measured, turn))
                return
            end
            confirm(ok)
            if fault == 'again' then
                confirm(not pcall(seat.changed, 45, measured, turn))
                return
            end
            bind(seat, start(rows, measured.line, turn, fault), fault)
        end)
    end
    check()
    for _, fault in ipairs({
        'comms',
        'reuse',
        'tier',
        'heal',
        'again',
        'restore',
        'break',
        'drift',
        'retired',
        'resnap',
        'command',
        'foreign',
    }) do
        check(fault)
    end
end

-- No game geometry here. Exercise disconnected lines, a branch, an
-- isolated trench, a free end and a different closing order/ownership.
local function muster_cases(confirm, rule, cfg, util, network, moves)
    -- IDs change, including relative order. The new HQ takes an old trench's
    -- number. At a fork the canonical contact string also changes order.
    local ids = { [2] = 6, [3] = 71, [4] = 920, [5] = 23, [6] = 44, [7] = 45, [8] = 46 }
    local invalid = util.copy(cfg)
    invalid.roster = false
    confirm(not pcall(rule.muster, network, invalid, util))
    local orphan = util.copy(network)
    orphan.command = 999
    confirm(not pcall(rule.muster, orphan, cfg, util))
    local function run(fault, message, origin, receive)
        local may = origin or -7660
        network.works[1].original.x = may
        local visit = receive and rule.delivery(network, cfg, util, 23) or rule.muster(network, cfg, util)
        local rows, last = {}, nil
        local function feed(phase, k)
            last = phase
            if fault then
                fault(rows, phase, k)
            end
            return visit(phase, rows)
        end
        local function read()
            for i, key in ipairs({ 2, 3, 4, 5, 7, 6, 8 }) do
                local site = network.works[key - 1]
                local w = site.original
                local dx = key == 2 and -0.03125 or 0
                local dy = key == 7 and 0.0078125 or 0
                rows[key] = rule.row(
                    ids[key],
                    w.tag,
                    'F1',
                    w.flags,
                    false,
                    w.x + dx,
                    site.y + dy,
                    w.angle,
                    w.hp,
                    w.maximum
                ) .. '#'
                if i == 2 then
                    rows[2], rows[3] = rows[2] .. '0:71:1', rows[3] .. '1:6:0'
                elseif i == 3 then
                    rows[3], rows[4] = rows[3]:gsub('#', '#0:920:1,'), rows[4] .. '1:71:0'
                elseif i == 4 then
                    rows[3], rows[4] = rows[3]:gsub('#', '#0:23:0,'), rows[4]:gsub('#', '#1:23:0,')
                    rows[5] = rows[5] .. '0:71:0,0:920:1'
                elseif i == 6 then
                    rows[6], rows[7] = rows[6] .. '0:45:0', rows[7] .. '0:44:0'
                end
                local old, x, y = feed('build', key)
                confirm(old == key and x == dx and y == dy)
            end
            feed('pristine')
            feed('ready')
            rows[7] = rows[7]:gsub('|001|', '|011|'):gsub('|800|800#', '|401.5|800#')
            feed('immediate')
            local count, changed, largest, seat = feed('settled')
            confirm(count == 7 and changed == 2 and largest == 0.03125)
            if receive then
                receive(seat, rows)
                return
            end
            local a, b, c = feed('battle')
            confirm(a == count)
            confirm(b == changed)
            confirm(c == largest)
        end
        local ok, why = pcall(read)
        if message then
            confirm(not ok and tostring(why):find(message, 1, true), message .. ': ' .. tostring(why))
        else
            assert(ok, why)
        end
        confirm(not pcall(visit, last, rows), 'repeated check')
        confirm(moves[4].y == -9180 and network.works[1].original.x == may)
    end
    local saved = network.works[6].original
    local angle = saved.angle
    saved.angle = cfg.chain.south
    transfer_cases(confirm, rule, util, cfg, run)
    saved.angle = angle
    adjacent(confirm, rule, util, cfg, run, network)
    -- Only misses the file centre, then only misses the captured centre.
    run(nil, 'missed file HQ', -7660.0234375)
    run(function(rows)
        rows[2] = rows[2]:gsub('7660.0546875', '7659.9765625')
    end, 'missed site', -7660.0234375)
    run()
    local function reject(phase, key, pattern, replacement, message)
        run(function(rows, at, k)
            if phase == (k or at) then
                rows[key] = rows[key]:gsub(pattern, replacement)
            end
        end, message)
    end
    reject(2, 2, '7660.03125', '7660.046875', 'missed file HQ')
    reject(3, 2, '7660.03125', '7660', 'drift')
    reject(3, 3, 'C01', 'C02', 'changed design')
    reject(4, 4, '%-90|', '-89|', 'changed design')
    reject(5, 4, '1:23:0,', '', 'changed joint')
    reject(5, 3, '0:23:0', '0:23:1', 'changed joint')
    reject(7, 7, '#', '#0:44:0', 'changed joint')
    reject(6, 6, '^44|', '45|', 'duplicate handle')
    reject(8, 8, 'F1', 'F2', 'wrong garrison')
    reject('pristine', 4, '|001|0|', '|001|1|', 'wrong garrison')
    reject('ready', 8, '^46|', '47|', 'drift')
    reject('immediate', 7, '011', '001', 'wrong damage')
    reject('settled', 7, '401.5', '800', 'wrong damage')
    reject('battle', 7, '401.5', '800', 'wrong damage')
    reject('battle', 3, '0:23:0,', '', 'changed joint')
    reject('battle', 2, '7660.03125', '7660', 'drift')
    reject(7, 7, '9179.9921875', '9180.0625', 'missed site')
    run(function(rows, _, k)
        if k == 7 then
            rows[4] = nil
        end
    end, 'wrong count')
    local visit = rule.muster(network, cfg, util)
    confirm(not pcall(visit, 'ready', {}))
    confirm(not pcall(visit, 'build', {}))
end

local function march_config(confirm, rule, graph, util)
    local cfg = util.copy(graph)
    cfg.controlHP = 401.5
    confirm(not rule.valid({}, cfg, 0, util))
    cfg.shift, cfg.nextY = cfg.advance, cfg.awayY - cfg.advance
    confirm(rule.valid({}, cfg, 0, util))
    for _, key in ipairs({ 'connected', 'restart', 'held' }) do
        cfg[key] = true
        confirm(not rule.valid({}, cfg, 0, util))
        cfg[key] = false
    end
    return cfg
end

local function fallback_cases(confirm, rule, cfg, util, first, paint, add, plan)
    local saved = util.copy(first.rows)
    local savedMasks = util.copy(paint.masks)
    add(8, 'B', 1460, cfg.siteY, '', 32)
    add(10, 'B', 5300, cfg.siteY, '', 32)
    for _, id in ipairs({ 7, 8, 10 }) do
        confirm(rule.original(first, cfg, util).id == id)
        local _, fallback = plan(nil, nil, id)
        local selected
        for _, move in ipairs(assert(fallback, 'no fallback')) do
            if move.final.hp == 401.5 then
                selected = move.original.id
            end
        end
        confirm(selected == id)
        first.rows[id] = first.rows[id]:gsub('|001|0|', '|001|1|')
    end
    confirm(not pcall(rule.original, first, cfg, util))
    first.rows, paint.masks = saved, savedMasks
end

local function socket_cases(confirm, rule, cfg, first, packet, add, plan)
    -- Emplacements disappear regardless of orientation and reserve contact.
    for _, sign in ipairs({ 1, -1 }) do
        for _, kind in ipairs({ 'M05', 'T05', 'O' }) do
            local free = kind == 'O'
            local id, reach, tail = 6, 350, '#0:7:0'
            if free then
                id, reach, tail = 8, 700, '#'
            end
            local function position(gap, angle)
                first.rows[id] = rule.row(
                    id,
                    kind,
                    'F2',
                    '001',
                    false,
                    sign * (cfg.clearX - gap),
                    9540,
                    angle,
                    800,
                    800
                ) .. tail
            end
            local face = free and 90 or 90 - sign * 90
            position(reach + 1, face)
            confirm(#assert(plan(), 'no plan').works == 5)
            position(reach, face)
            local subset, _, old, omitted = plan()
            assert(subset and old and omitted, 'missing exclusions')
            confirm(#subset.works == 5)
            confirm(#old == 1)
            confirm(omitted[id] == 'captured')
            position(reach, free and 0 or 180 - face)
            confirm(#assert(plan(), 'no plan').works == 5)
            first.rows[id] = packet.rows[id]
            add(6, 'M05', -6200, 9540, '0:7:0', 32)
        end
    end
end

local function withdrawal_cases(confirm, cfg, add, plan)
    -- Guns can touch each other or share a trench end. Neither counts.
    add(6, 'M05', -12450, 9540, '0:7:0,0:8:0', 32)
    add(8, 'T', -12010, 9540, '0:6:0', 32)
    confirm(#assert(plan(), 'spur pair').works == 5)
    add(8, 'T', -12010, 9540, '0:6:0,0:7:0', 32)
    add(7, 'B', cfg.siteX, cfg.siteY, '0:6:0,0:8:0', 32)
    local shared, _, _, left = plan()
    assert(shared and left, 'missing shared end')
    confirm(left[6] and left[8] and #shared.works == 5 and #shared.inside == 4)
    add(7, 'B', cfg.siteX, cfg.siteY, '0:6:0', 32)
    add(8, 'O', -5300, 9540, '', 32)
    add(6, 'T05', -5200, 6000, '0:7:0', 64)
    local _, _, old, back = plan()
    assert(back and old, 'no back exclusion')
    confirm(back[6] == 'back' and #old == 1)
    add(6, 'M05', -6200, 9540, '0:7:0', 32)
    add(8, 'O', -5300, 7960, '', 32)
    local _, _, _, balloon = plan()
    assert(balloon, 'no balloon')
    confirm(balloon[8] == 'captured')
    add(8, 'O', -5300, 9540, '', 32)
end

local function withdrawals(confirm, plan)
    local reduced, _, back, gone = plan()
    assert(reduced and back and gone, 'no withdrawal')
    confirm(#reduced.works == 5 and #reduced.inside == 4 and #back == 1)
    confirm(gone[6] == 'captured' and gone[8] == 'captured' and not gone[7])
end

local function survivors(confirm, rule, cfg, util, add, plan)
    withdrawals(confirm, plan)
    add(6, 'C', -6200, 9540, '0:7:0', 32)
    add(8, 'A', -5300, 9540, '', 32)
    local network, moves, prior = plan()
    assert(network and moves and prior, 'missing construction plan')
    muster_cases(confirm, rule, cfg, util, network, moves)
    confirm(network.command == 2 and #moves == 6 and #network.inside == 5)
    for index, id in ipairs({ 3, 4, 5, 7, 6, 8 }) do
        confirm(moves[index].original.id == id)
    end
    confirm(moves[4].final.hp == 401.5 and moves[4].y == -9180)
    confirm(#prior == 1 and prior[1].side == 'F1' and prior[1].hp == 110 and prior[1].rawY == 6020)
end

-- May and June can have the very same local IDs. Only their actual packet
-- headers and configuration distinguish a June save from the first one.
local function detachment(confirm, rule, field, util)
    local cfg = util.copy(field)
    cfg.ornes, cfg.turning = true, true
    local function sample(id, x, y, staffed)
        local turned = id ~= 2
        local function row(n, u, v, joints)
            local centre = n == id
            local role = centre and turned and 'B03' or 'B'
            local angle = role == 'B' and cfg.chain.south or cfg.chain.north
            return rule.row(
                n,
                role,
                'F1',
                centre and '011' or '001',
                centre and staffed or false,
                u,
                v,
                angle,
                centre and 401.5 or 800,
                800
            ) .. '#' .. joints
        end
        return {
            row(1, 1460.0234375, -9179.9765625, '0:' .. id .. (turned and ':0' or ':1')),
            row(id, x, y, turned and '0:1:0,1:3:1' or '0:3:1,1:1:0'),
            row(3, 5300.03125, -9180.03125, '1:' .. id .. (turned and ':1' or ':0')),
            rule.row(4, 'H', 'F1', '001', false, -7660, -9980, 90, 2000, 2000) .. '#',
        }
    end
    local original = sample(2, 3380.03125, -9180.0078125)
    local function offer()
        local line, check = rule.detachment(original, cfg, util)
        confirm(line[2].id == 2)
        check('offer', original, 2)
        check('order', original, 2)
        return check
    end
    local function ready()
        local check = offer()
        local paid = sample(5, 3380.0625, -9179.9765625)
        local pending = util.copy(paid)
        for i = 1, 3 do
            pending[i] = pending[i]:gsub('#.*$', '#')
        end
        local bad = offer()
        bad('paid', pending, 5)
        confirm(not pcall(bad, 'settled', pending, 5))
        check('paid', pending, 5)
        check('settled', paid, 5)
        return check
    end
    local check, manned = ready(), sample(5, 3380.0625, -9179.9765625, true)
    check('begin', manned, 5)
    check('battle', manned, 5)
    confirm(not pcall(check, 'battle', manned, 5))
    manned[4] = nil
    local ok, why = pcall(ready(), 'begin', manned, 5)
    confirm(not ok and why:find('line changed'))
    local moved = sample(5, 3380.078125, -9180)
    for i = 1, 3 do
        moved[i] = moved[i]:gsub('#.*$', '#')
    end
    local refused, reason = pcall(offer(), 'paid', moved, 5)
    confirm(not refused and reason:find('bad turn'))
    confirm(not pcall(offer(), 'paid', sample(2, 3380, -9180), 2))
    confirm(pcall(rule.detachment, sample(2, 3380, -9180.046875), cfg, util))
    confirm(not pcall(rule.detachment, sample(2, 3380, -9180.109375), cfg, util))
    original[5] = original[2]:gsub('^2|', '7|')
    confirm(not pcall(rule.detachment, original, cfg, util))
end

local function recovery(confirm, rule, cfg, util, build)
    local first = util.copy(cfg)
    first.northY = 12420
    first.recovery = true
    local field = rule.second(first, util)
    detachment(confirm, rule, field, util)
    confirm(first.depth == 1 and not pcall(rule.second, field, util))
    local opening = build(rule, field)
    local deployment = util.copy(opening)
    table.remove(deployment.rows, 5)
    deployment.count = 5
    confirm(not pcall(rule.dug, deployment, opening, field, util))
    opening.rows[1] = opening.rows[1]:gsub('|001|0|', '|001|1|')
    confirm(rule.dug(deployment, opening, field, util).id == 5)
    opening.rows[1] = deployment.rows[1]
    local wire = rule.encode(opening, 'R32_2', field, util)
    confirm(not pcall(rule.decode, wire, 'R32_2', first, util))
    local final = rule.decode(wire, 'R32_2', field, util)
    final.rows[2] = final.rows[2]:gsub('F2', 'F1')
    local state = { opening = opening, report = final }
    local function valid()
        return rule.valid(state, field, 0, util)
    end
    confirm(valid() and not rule.valid(state, first, 0, util))
    local plan, orders = rule.recover(opening, final, field, util)
    confirm(plan.hostile == 2 and plan.command == 1 and #orders == 4 and #plan.inside == 2)
    local function reject(index, pattern, replacement)
        local saved = final.rows[index]
        final.rows[index] = saved:gsub(pattern, replacement)
        confirm(not valid(), pattern .. ' -> ' .. replacement)
        final.rows[index] = saved
    end
    reject(4, '401%.5', '800')
    reject(6, 'F2', 'F1')
    reject(3, 'C01', 'C02')
    reject(5, '8440', '8439')
    reject(5, '|90|', '|270|')
    reject(2, '4820', '4819')
    reject(2, 'F1', 'F2')
    local function both(index, pattern, replacement)
        local saved = opening.rows[index]
        opening.rows[index] = saved:gsub(pattern, replacement)
        reject(index, pattern, replacement)
        opening.rows[index] = saved
    end
    both(3, '%-9180', '6880')
    both(5, 'B03', 'B02')
    both(5, '8440', '6800')
    both(4, '401%.5', '400')
    both(4, '9180', '6800')
    both(6, '1100|1100', '1010|1100')
    local linked = util.copy(state)
    for _, item in ipairs({ linked.opening, linked.report }) do
        item.count = 7
        item.rows[7] = rule.row(7, 'B03', 'F1', '001', false, 4000, -9140, 90, 800, 800) .. '#0:4:1'
        item.rows[4] = item.rows[4] .. ',1:7:0'
    end
    confirm(rule.valid(linked, field, 0, util), 'linked captured variant')
    local edited = util.copy(final)
    edited.rows[6] = rule.row(9, 'B', 'F2', '001', false, 2000, 5000, 90, 800, 800) .. '#1:2:0'
    edited.rows[2] = edited.rows[2] .. '0:9:1'
    local changes = {}
    local revised, built = rule.recover(opening, edited, field, util, function(a, b)
        changes[a] = b
    end)
    confirm(changes[opening.rows[6]] == '-' and changes['-'] == edited.rows[6])
    confirm(changes[opening.rows[2]] == edited.rows[2] and #revised.inside == 3 and #built == 4)
    confirm(revised.works[6].original.id == 9 and revised.works[2].original.side == 'F2')
    edited.rows[2] = final.rows[2]
    confirm(not pcall(rule.recover, opening, edited, field, util))
    local function read(fault, step, note)
        local visit = rule.muster(plan, field, util, note)
        local rows = {}
        for i, key in ipairs({ 1, 2, 3, 4, 5, 6 }) do
            rows[key] = opening.rows[key]:gsub('401%.5', '800'):gsub('|011|', '|001|')
            if i == 1 then
                rows[key] = rows[key]:gsub('#.*', '#')
            end
            if i == 3 then
                rows[1] = opening.rows[1]
                rows[3] = rows[3]:gsub('0:4:1,', '')
            end
            if i == 4 then
                rows[3] = opening.rows[3]
            end
            confirm(visit('build', rows) == key)
        end
        for _, phase in ipairs({ 'pristine', 'ready', 'immediate', 'settled', 'battle' }) do
            if phase == 'immediate' then
                rows[4] = opening.rows[4]
            end
            if phase == 'battle' then
                rows[5] = rows[5]:gsub('|001|0|', '|001|1|')
            end
            if phase == step then
                fault(rows)
            end
            local n = visit(phase, rows, { [100] = true })
            if phase == 'battle' then
                confirm(n == (rows[6] and 6 or 5))
            end
        end
    end
    read()
    local count = 0
    local function note(old, new)
        confirm(old == opening.rows[6] and (new == '-' or new:find('|A01|', 1, true)))
        count = count + 1
    end
    local function remove(t)
        t[6] = nil
    end
    confirm(not pcall(read, remove, 'pristine', note))
    read(remove, 'settled', note)
    read(function(t)
        t[6] = t[6]:gsub('|A|', '|A01|')
    end, 'battle', note)
    confirm(count == 3)
    confirm(not pcall(read, function(t)
        t[6] = t[6] .. '0:2:0'
    end, 'ready', note))
    confirm(not pcall(read, function(t)
        t[6] = t[6] .. '0:101:0'
    end, 'ready', note))
    confirm(not pcall(read, function(t)
        t[5] = nil
    end, 'ready', note))
    local function order(t)
        t[2] = t[2] .. '0:100:1'
        t[6] = t[6]:gsub('|001|0|', '|001|1|')
    end
    read(order, 'ready')
    confirm(not pcall(read, order, 'pristine'))
    confirm(not pcall(read, function(t)
        t[6] = t[6] .. '0:2:0'
    end, 'ready'))
    confirm(not pcall(read, function(t)
        t[6] = t[6] .. '0:101:0'
    end, 'ready'))
    confirm(not pcall(read, function(t)
        t[5] = t[5] .. '0:100:0'
    end, 'battle'))
    confirm(not pcall(read, function(t)
        t[2] = final.rows[2]
    end, 'battle'))
    confirm(not pcall(read, function(t)
        t[6] = nil
    end, 'settled'))
    confirm(not pcall(read, function(t)
        t[4] = opening.rows[4]
    end, 'pristine'))
    confirm(not pcall(read, function(t)
        t[5] = t[5]:gsub('|001|0|', '|001|1|')
    end, 'ready'))
end

local function march_cases(confirm, rule, graph, util, packet, paint)
    local cfg = march_config(confirm, rule, graph, util)
    local first = util.copy(packet)
    local function add(id, tag, x, y, links, mask)
        first.rows[id] = rule.row(id, tag, 'F2', '001', false, x, y, -90, 800, 800) .. '#' .. links
        paint.masks[id] = mask
    end
    add(6, 'M05', -6200, 9540, '0:7:0', 32)
    add(7, 'B', cfg.siteX, cfg.siteY, '0:6:0', 32)
    add(9, 'A', 1900, 6020, '', 64)
    local function plan(change, fault, witness)
        local last = util.copy(first)
        local control = witness or 7
        last.rows[2] = last.rows[2]:gsub('F2', 'F1')
        last.rows[control] = last.rows[control]:gsub('|001|', '|011|'):gsub('800|800', '401.5|800')
        last.rows[9] = last.rows[9]:gsub('F2', 'F1'):gsub('800|800', '110|800')
        if change then
            change(last.rows)
        end
        last.rows[2], last.rows[9] = last.rows[9], last.rows[2]
        local text = rule.pack_claims(first, last, paint, 'R32_5', cfg, util)
        if fault then
            local ok, message = pcall(rule.march, text, first, last, 'R32_5', cfg, util)
            confirm(not ok and tostring(message):find(fault, 1, true), fault)
            return
        end
        return rule.march(text, first, last, 'R32_5', cfg, util)
    end
    survivors(confirm, rule, cfg, util, add, plan)
    local function reject(key, pattern, replacement)
        local saved = first.rows[key]
        first.rows[key] = saved:gsub(pattern, replacement)
        confirm(not pcall(plan), replacement)
        first.rows[key] = saved
    end
    reject(8, '9540', '15260') -- level firing trench touches the far edge
    reject(9, '6020', '7921') -- ineligible sector contains a possible survivor
    reject(4, '7660', '11540') -- firing trench touches side margin
    reject(8, '|A|', '|C|') -- no foundation
    reject(7, '|0|', '|1|') -- X occupied
    reject(7, '3380', '3378')
    reject(4, '800|800', '799|800')
    add(6, 'M05', -6200, 9540, '0:7:0', 32)
    add(8, 'O', -5300, 9540, '', 32)
    fallback_cases(confirm, rule, cfg, util, first, paint, add, plan)
    socket_cases(confirm, rule, cfg, first, packet, add, plan)
    -- Closing-only mutations must pass the packet encoder first.
    plan(function(rows)
        rows[2] = first.rows[2]
    end, 'command not captured')
    plan(function(rows)
        rows[4] = rows[4]:gsub('001', '110'):gsub('800|800', '0|800')
    end, 'work 4: unsupported work')
    plan(function(rows)
        rows[4] = rows[4]:gsub('001', '011'):gsub('800|800', '700|800')
    end, 'extra wound')
    withdrawal_cases(confirm, cfg, add, plan)
    -- Even with a reciprocal link to #6, a spur is not a foundation.
    add(6, 'M05', -6200, 9540, '0:7:0,0:8:0', 32)
    add(8, 'C', -5300, 9540, '0:6:0', 32)
    plan(nil, 'unanchored branch')
    add(6, 'M05', -6200, 9540, '0:7:0', 32)
    add(8, 'O', -5300, 9540, '', 32)
    for _, band in ipairs({ { 4, 9060, 260 }, { 3, 10500, 480 }, { 8, 9540, 1000 } }) do
        local key, y, reach = band[1], band[2], band[3]
        if key == 8 then
            add(8, 'A', -5300, y, '', 32)
            first.rows[key] = first.rows[key]:gsub('%-90', '45')
        end
        local original = first.rows[key]
        for _, direction in ipairs({ 1, -1 }) do
            local edge = direction == 1 and cfg.clearY + cfg.shift + reach or cfg.height - reach
            first.rows[key] = original:gsub(tostring(y), tostring(edge))
            plan(nil, 'work on boundary')
            first.rows[key] = original:gsub(tostring(y), tostring(edge + direction))
            plan()
        end
        first.rows[key] = original
    end
    cfg.shift, cfg.nextY = graph.shift, graph.nextY
    confirm(not pcall(plan))
end

local function rear_cases(confirm, rule, graph, util, packet, after)
    local labels = { [0] = 'Road' }
    for i, name in ipairs({ 'Allied_Home', 'Allied_01', 'Allied_02', 'German_Home', 'German_01', 'German_02' }) do
        labels[i] = 'Capturable_Region_' .. name
    end
    local masks = { 2, 16, 17, 32, 32, 64, 64, 32 }
    masks.AL1, masks.AL2, masks.DE1, masks.DE2 = 4, 8, 32, 64
    for i = 9, packet.count do
        masks[i] = 4
    end
    local paint = { labels = labels, masks = masks }
    local function rear()
        return rule.rear(packet, after, paint, graph, util)
    end
    march_cases(confirm, rule, graph, util, packet, util.copy(paint))
    claim_packet(confirm, rule, graph, util, packet, after, paint)
    local candidate = rear()
    confirm(
        #candidate.works == 5 and candidate.command == 2 and #candidate.inside == 4 and #candidate.outside == 0
    )
    confirm(candidate.works[5].original.id == 8 and candidate.works[5].destroyed)
    masks[6], masks[7] = 32, 16
    local gun = rear().works[5]
    confirm(gun.original.id == 6 and gun.final.side == 'F1' and gun.final.hp == 123.5 and gun.final.occupied)
    local function reject(t, key, value)
        local saved = t[key]
        t[key] = value
        confirm(not pcall(rear), tostring(key))
        t[key] = saved
    end
    reject(masks, 6, 64) -- one end left in German 02
    reject(masks, 1, 4)
    reject(masks, 2, 32)
    reject(masks, 4, 48)
    reject(masks, 5, 4)
    reject(masks, 7, 0)
    reject(masks, 8, 1)
    reject(masks, 9, nil)
    reject(masks, 10, 128)
    reject(masks, 11, 32)
    reject(masks, 12, 4.5)
    reject(masks, 13, 2 ^ 32 + 4)
    reject(masks, 14, -1)
    reject(masks, 'DE2', 16)
    reject(masks, 'extra', 32)
    reject(labels, 5, labels[1])
    reject(labels, 1, 'Capturable_Region_Allied_03')
    reject(labels, 0, nil)
    reject(graph, 'nextY', graph.nextY + 1)
    reject(graph, 'roster', false)
    local lower = packet.rows[8]:gsub('9540', '5000')
    reject(packet.rows, 8, lower)
    packet.rows[8] = lower
    reject(after.rows, 8, after.rows[8]:gsub('9540', '5000'))
end

local function shared_cases(confirm, rule, graph, util, packet)
    local after = util.copy(packet)
    after.rows[6] = rule.row(6, 'M05', 'F1', '011', true, -6200, 9540, -90, 123.5, 800) .. '#0:7:0'
    after.rows[8] = rule.row(8, 'O', 'F2', '110', false, -5300, 9540, -90, 0, 800) .. '#'
    after.rows[2], after.rows[5] = after.rows[5], after.rows[2]
    rear_cases(confirm, rule, graph, util, util.copy(packet), after)
    local trenches, sites = rule.strip(packet, after, graph, util)
    assert(sites, 'missing whole strip')
    confirm(#trenches == 3 and #sites.works == 7 and sites.command == 2)
    confirm(table.concat(sites.inside, ',') == '2:0>3:1,3:0>4:1,3:0>5:0,4:1>5:0,6:0>7:0')
    confirm(#sites.outside == 0 and sites.works[1].y == -8380)
    local gun = sites.works[5]
    confirm(gun.original.side == 'F2' and gun.final.hp == 123.5 and gun.final.occupied and gun.y == -11260)
    confirm(sites.works[7].destroyed and sites.works[7].final.tag == 'O')
    confirm(not pcall(rule.strip, after, packet, graph, util), 'revived balloon')
    local bad = util.copy(graph)
    bad.nextY = bad.nextY + 1
    confirm(not pcall(rule.strip, packet, after, bad, util), 'wrong receiving command')
    -- The centre of a defender work outside the strip stays behind. So does a
    -- former attacker position even if settlement changes its ownership.
    local first = util.copy(packet)
    first.rows[4] = first.rows[4]:gsub('9060', '5279.9921875')
    first.rows[7] = first.rows[7]:gsub('|F2|', '|F1|')
    after.rows[4] = first.rows[4]
    local subset, split = rule.strip(first, after, graph, util)
    assert(split, 'missing split strip')
    confirm(#subset == 2 and #split.works == 5 and #split.inside == 2)
    confirm(table.concat(split.outside, ',') == '3:0>4:1,5:0>4:1,6:0>7:0')
    confirm(split.works[4].original.id == 6 and split.works[5].destroyed)
    after.rows[8] = after.rows[8]:gsub('110', '111')
    confirm(not pcall(rule.strip, first, after, graph, util), 'live balloon ruin')
end

-- Here the campaign depth falls but the count of battles still increases.
local function receiving_checks(confirm, rule, cfg, util, report, seat)
    local field = rule.receiving(cfg, util)
    confirm(field ~= cfg and field.previous == 1 and cfg.previous == 0 and field.depth == 1 and cfg.depth == 2)
    confirm(#rule.fieldworks(report, field, util) == 4 and not pcall(rule.fieldworks, report, cfg, util))
    local stale = util.copy(report)
    stale.previous = 0
    confirm(not pcall(rule.fieldworks, stale, field, util) and not pcall(seat.survey, stale))
    return stale
end
local function reverse_delivery(confirm, rule, util, source)
    local cfg = util.copy(source)
    cfg.verdun, cfg.restart, cfg.controlHP = true, true, 317.5
    cfg.region, cfg.route.region, cfg.depth = 19, 19, 2
    cfg.instance, cfg.route.start = cfg.route.next, cfg.route.next
    cfg.homeX, cfg.homeY, cfg.awayX = 4820, -9980, 6740
    cfg.nextY, cfg.northY, cfg.shift = -9980, 12420, cfg.advance
    local function row(id, tag, side, x, y, hp, angle)
        local full = tag == 'H' and 2000 or 800
        return rule.row(
            id,
            tag,
            side,
            hp and hp < full and '011' or '001',
            false,
            x,
            y,
            angle or cfg.chain.north,
            hp or full,
            full
        ) .. '#'
    end
    local packet = {
        region = 19,
        instance = cfg.instance,
        depth = 2,
        age = 17,
        previous = 0,
        count = 4,
        rows = { row(1, 'H', 'F1', cfg.homeX, cfg.homeY), row(2, 'H', 'F2', cfg.awayX, cfg.awayY) },
    }
    for i, p in ipairs(cfg.purchases) do
        packet.rows[i + 2] = row(i + 2, 'B03', 'F1', p.x, p.y, i == 2 and 317.5 or 800)
    end
    local final = util.copy(packet)
    final.rows[1] = final.rows[1]:gsub('F1', 'F2')
    local ground = rule.southward(packet, final, cfg, util)
    local visit = rule.delivery(ground, cfg, util, 12)
    local rows = { [1] = row(17, 'H', 'F2', cfg.northX, cfg.northY) }
    visit('build', rows)
    for i, p in ipairs(cfg.purchases) do
        rows[i + 2] = row(i + 17, 'B03', 'F2', p.x, p.y + cfg.shift)
        visit('build', rows)
    end
    visit('pristine', rows)
    visit('ready', rows)
    rows[4] = rows[4]:gsub('001', '011', 1):gsub('800|800#', '317.5|800#')
    visit('immediate', rows)
    local _, _, _, seat = visit('settled', rows)
    confirm(seat.player == 12 and seat.side == 'F2' and seat.heading == 'south' and not seat.works[17])
    rows[2] = row(20, 'H', 'F1', cfg.nextX, cfg.nextY)
    local report = {
        region = 19,
        instance = cfg.route.finish,
        depth = 1,
        age = 18,
        previous = 1,
        count = 4,
        rows = rows,
    }
    local stale = receiving_checks(confirm, rule, cfg, util, report, seat)
    for i = 1, 2 do
        local w = seat.works[i + 17]
        local before = util.copy(report)
        rows[i + 2] = row(i + 20, 'B', 'F2', w.x, w.rawY, w.hp, cfg.chain.south)
        local proposed = { id = i + 20, line = rows[i + 2] }
        confirm(not pcall(seat.survey, stale, w.id, proposed, true))
        confirm(seat.survey(report, w.id, proposed, true)[proposed.id].hp == w.hp)
        -- No debit receipt yet: the original deployment must still validate.
        confirm(seat.survey(before)[w.id] and not pcall(seat.survey, report))
        confirm(seat.changed(w.id, proposed, true) and seat.survey(report)[proposed.id])
    end
    local measured = seat.begin(report)
    confirm(not pcall(seat.survey, report))
    revisit(confirm, rule, rule.receiving(cfg, util), util, report)
    confirm(measured[21].hp == 800 and measured[22].hp == 317.5 and measured[22].tag == 'B')
end

local function roster_cases(confirm, rule, cfg, util, sample)
    local graph = util.copy(cfg)
    graph.roster, graph.limit = true, 192
    reverse_delivery(confirm, rule, util, graph)
    local packet = util.copy(sample)
    local function add(id, tag, side, x, y, links)
        packet.rows[id] = rule.row(id, tag, side, '001', false, x, y, -90, 800, 800) .. '#' .. links
    end
    add(1, 'H', 'F1', 8180, -12380, '')
    add(2, 'H', 'F2', -7660, 12420, '0:3:1')
    add(3, 'C01', 'F2', -7660, 10500, '0:4:1,0:5:0,1:2:0')
    add(4, 'B01', 'F2', -7660, 9060, '1:3:0,1:5:0')
    add(5, 'B', 'F2', -6700, 9540, '0:3:0,0:4:1')
    add(6, 'M05', 'F2', -6200, 9540, '0:7:0')
    add(7, 'T', 'F2', -5900, 9540, '0:6:0')
    add(8, 'O', 'F2', -5300, 9540, '')
    for i = 9, graph.limit do
        add(i, 'B', 'F1', i, -10000, '')
    end
    packet.count = graph.limit
    local function accepts(t)
        return rule.valid({ opening = packet, report = t }, graph, 0, util)
    end
    for key, value in pairs({
        homeX = graph.width,
        homeY = 0,
        awayX = 0.5,
        awayY = -1,
        nextX = -graph.width,
        nextY = 0,
        northX = graph.width,
        northY = 0,
    }) do
        local invalid = util.copy(graph)
        invalid[key] = value
        confirm(not rule.valid({}, invalid, 0, util))
    end
    local bytes = rule.encode(packet, 'R32_1', graph, util)
    shared_cases(confirm, rule, graph, util, packet)
    local closing = rule.decode(bytes, 'R32_1', graph, util)
    confirm(accepts(closing) and #rule.strip(packet, closing, graph, util) == 3)
    closing.rows[2] = closing.rows[2]:gsub('|F2|', '|F1|')
    confirm(accepts(closing) and #rule.strip(packet, closing, graph, util) == 3)
    confirm(not rule.valid({ opening = closing, report = packet }, graph, 0, util))
    confirm(not rule.valid({ report = closing }, graph, 0, util))
    confirm(not rule.valid({ opening = packet, report = closing }, cfg, 0, util))
    local function reject(index, pattern, value)
        local broken = util.copy(packet)
        broken.rows[index] = broken.rows[index]:gsub(pattern, value)
        confirm(not pcall(rule.encode, broken, 'R32_1', graph, util), value)
    end
    reject(1, '8180', '8181')
    reject(2, 'H', 'H01')
    reject(2, '#.*', '#')
    reject(2, '#.*', '#0:3:1,')
    reject(2, '#.*', '#0:3:1,0:3:1')
    reject(2, '#.*', '#0:03:1')
    reject(3, '#.*', '#0:5:0,0:4:1,1:2:0')
    reject(4, '#.*', '#1:3:0,1:5:1')
    reject(6, '#', '')
    reject(6, 'M05', 'O')
    reject(8, '|O|', '|O01|')
    local bad = util.copy(packet)
    bad.rows[6] = bad.rows[6]:gsub('#0:', '#1:')
    bad.rows[7] = bad.rows[7]:gsub('6:0$', '6:1')
    confirm(not pcall(rule.encode, bad, 'R32_1', graph, util))
    -- Both packets are internally valid, but an outboard link moved.
    closing.rows[2] = closing.rows[2]:gsub('#0:', '#1:')
    closing.rows[3] = closing.rows[3]:gsub('1:2:0$', '1:2:1')
    confirm(rule.encode(closing, 'R32_1', graph, util) and not accepts(closing))
    packet.count = packet.count + 1
    add(packet.count, 'B', 'F1', 0, 0, '')
    confirm(not pcall(rule.encode, packet, 'R32_1', graph, util))
end

local function held_cases(confirm, rule, cfg, util, sample)
    local home = util.copy(cfg)
    home.held, home.restart, home.controlHP = true, true, 401.5
    local function packet(...)
        local data = util.copy(sample)
        data.rows, data.count = { ... }, select('#', ...)
        return data
    end
    local a, b = sample.rows[1], sample.rows[2]
    local function man(row)
        return (row:gsub('001|0', '001|1'))
    end
    local site = rule.row(9, 'B03', 'F1', '001', false, 600, -5281, 90, 800, 800)
    local hurt = rule.row(9, 'B03', 'F1', '011', false, 600, -5281, 90, 401.5, 800)
    local initial, start, final = packet(a, b), packet(site, b, man(a)), packet(man(a), b, hurt)
    confirm(rule.dug(initial, start, home, util).line == site)
    confirm(rule.held(start, final, home, util).line == hurt)
    confirm(rule.revisit(hurt, packet((site:gsub('^9|', '28|'))), home, util).id == 28)
    confirm(rule.revisit(hurt, final, home, util).hp == 401.5)
    confirm(not pcall(rule.dug, initial, start, cfg, util))
    confirm(not pcall(rule.held, start, final, cfg, util))
    confirm(not pcall(rule.revisit, hurt, final, cfg, util))
    confirm(rule.valid({ opening = start, report = final }, home, 0, util))
    confirm(not rule.valid({ report = final }, home, 0, util))
    confirm(not rule.valid({ opening = start }, home, 0, util))
    local function refuse(extra, first, second)
        confirm(not pcall(rule.dug, initial, packet(first or a, second or b, extra), home, util))
    end
    confirm(not pcall(rule.dug, initial, initial, home, util))
    refuse(site, man(a), man(b))
    refuse(site, (man(a):gsub('001', '011')))
    refuse(site, (man(a):gsub('|100|', '|90|')))
    for pattern, value in pairs({ B03 = 'B02', ['%-5281'] = '-5280', ['|90|'] = '|91|', ['001'] = '011' }) do
        refuse((site:gsub(pattern, value)))
    end
    for _, changed in ipairs({ start, packet(hurt, b), packet(hurt, man(a), b, sample.rows[3]) }) do
        confirm(not pcall(rule.held, start, changed, home, util))
        confirm(not rule.valid({ opening = start, report = changed }, home, 0, util))
    end
    confirm(not pcall(rule.revisit, hurt, initial, home, util))
    confirm(not pcall(rule.revisit, hurt, packet(hurt, (site:gsub('^9|', '28|'))), home, util))
end

local function oversized_packet(confirm, rule, cfg, rt, copy)
    -- Ordinary 192-work roster with quantized floats and links can exceed 16 KiB;
    -- encode/decode and 2-chunk split/join must carry it cleanly within <= 16,384 B KV chunks.
    local big = copy(cfg)
    big.ordinary, big.roster, big.limit = true, true, 192
    big.frame, big.shift = 'wide', big.advance
    big.defender, big.maximum = 'Faction2_Strategic', 4
    local big_rows = {
        rule.row(1, 'H', 'F1', '001', false, big.homeX, big.homeY, 90.022003173828125, 2000, 2000) .. '#',
        rule.row(2, 'H', 'F2', '001', false, big.awayX, big.awayY, 90.022003173828125, 2000, 2000) .. '#',
    }
    for i = 3, 165 do
        local x = -10000.123456789 + i * 95.3333333333333
        local y = -5000.8765432109 + (i % 10) * 800.111111111111
        local links = {}
        if i > 3 then
            links[#links + 1] = '0:' .. (i - 1) .. ':1'
        end
        if i < 165 then
            links[#links + 1] = '1:' .. (i + 1) .. ':0'
        end
        big_rows[i] = rule.row(i, 'A01', 'F1', '011', false, x, y, 329.022003173828125, 612.3333333333334, 800)
            .. '#'
            .. table.concat(links, ',')
    end
    local big_rep = {
        instance = big.instance,
        region = big.region,
        depth = big.depth,
        age = big.age,
        previous = big.previous,
        count = #big_rows,
        rows = big_rows,
    }
    local big_wire = rule.encode(big_rep, 'DF_1_1', big, rt.util)
    confirm(#big_wire > 16384 and #big_wire <= 32768)
    local p1, p2 = rule.split(big_wire)
    confirm(#p1 == 16384 and type(p2) == 'string' and #p2 > 0 and #p2 <= 16384)
    confirm(rule.join(p1, p2) == big_wire)
    confirm(rule.decode(rule.join(p1, p2), 'DF_1_1', big, rt.util).count == 165)
    local s1, s2 = rule.split('small')
    confirm(s1 == 'small' and s2 == nil and rule.join(s1, s2) == 'small')
    confirm(not pcall(rule.join, 'short', 'tail'))
end

return function(confirm, fixture, source)
    local rule, cfg, rt = fixture.mechanic('carry', source, 'drills')
    local roster = rt.util.copy(cfg)
    roster.roster = true
    for _, tag in ipairs({ 'K', 'L', 'D', 'R', 'M' }) do
        local row = rule.row(7, tag, 'F1', '000', false, 0, 0, 90, 600, 600) .. '#'
        local ok = pcall(rule.read_work, row, roster, rt.util)
        confirm(ok == (tag == 'M'))
    end
    rt.config.enabled = true
    rt.modules = { { rule = rule, data = cfg } }
    local function restore(root)
        return rt.store.start(rt, 0, root, true)
    end
    local function record(report, confirmed)
        return { kind = 'carry_return', round = 0, confirmed = confirmed, payload = report }
    end
    local function dispatch(payload, confirmed)
        local root = rt.store.start(rt, 0)
        rt.core.dispatch(rt, root, record(payload, confirmed))
        confirm(not next(root.active))
        return root, root.slots.carry
    end
    local function copy(t)
        return rt.util.copy(t)
    end
    local rows = {}
    for i = 1, 128 do
        rows[i] = rule.row(i, 'A01', 'F1', '001', false, 8659.9921875 - i * 120, -8380.0234375, -90, 100, 100)
    end
    local last = rule.row(208, 'B', 'F2', '011', true, 3380, 13219.9921875, 270, 57.125, 100)
    confirm(last == '208|B|F2|011|1|3380|13219.9921875|270|57.125|100')
    rows[128] = last
    local report =
        { instance = cfg.instance, region = 32, depth = 1, age = 17, previous = 0, count = 128, rows = rows }
    local ticket = 'R32_17_2'
    local wire = rule.encode(report, ticket, cfg, rt.util)
    local function receive(text, pending)
        return rule.decode(text, pending, cfg, rt.util)
    end
    local header = 'C2:R32_17_2:FAR_20X25_MAP_02_000_ALLIED_1916:32:1:17:0:128:7090:166090540'
    confirm(wire == header .. '\n' .. table.concat(rows, '\n') .. '\n')
    confirm(#wire > 4096 and #wire < 16384 and not pcall(copy, wire))
    confirm(rule.encode(receive(wire, ticket), ticket, cfg, rt.util) == wire)
    confirm(not pcall(receive, wire, 'R32_17_3'))
    for _, bad in ipairs({
        wire .. '\n',
        wire:sub(1, -2),
        wire:sub(1, -#last - 2),
        wire:gsub('^C2', 'C3'),
        wire:gsub(':32:1:17:0:', ':32:1:17:1:'),
        wire:gsub(':128:', ':127:'),
        wire:gsub('57.125', '57.126'),
        wire:gsub('|F2|', '|F1|'),
        wire:gsub('\n', '\r\n'),
        string.rep('a', 16384) .. '\n',
    }) do
        confirm(not pcall(receive, bad, ticket))
    end
    for _, bad in ipairs({ 'a:b', '', string.rep('a', 33) }) do
        confirm(not pcall(rule.encode, report, bad, cfg, rt.util))
    end
    local empty, missing = dispatch(nil, true)
    confirm(missing.disabled and not next(missing.data))
    rt.core.dispatch(rt, empty, record(report, true))
    confirm(not next(missing.data), 'second battle filled a missing first report')
    local _, noSignal = dispatch(report, false)
    confirm(not noSignal.disabled and not next(noSignal.data))
    local root, slot = dispatch(receive(wire, ticket), true)
    confirm(not slot.disabled and slot.data.report.rows ~= rows)
    local resumed = restore(root)
    local old = resumed.slots.carry.data.report
    confirm(old.rows ~= slot.data.report.rows and old.rows[128] == last)
    for i = 1, 128 do
        confirm(old.rows[i] == rows[i])
    end
    local change = copy(report)
    change.rows[1] = change.rows[1]:gsub('A01', 'B03')
    rt.core.dispatch(rt, resumed, record(change, true))
    confirm(resumed.slots.carry.data.report.rows[1] == rows[1], 'second report replaced the field')
    local function refuse(mutate)
        local bad = copy(report)
        mutate(bad)
        local _, rejected = dispatch(bad, true)
        confirm(rejected.disabled and not next(rejected.data), 'incomplete report')
        local restored = copy(root)
        restored.slots.carry.data.report = bad
        confirm(not pcall(restore, restored), 'accepted invalid save')
    end
    for key, value in pairs({
        instance = 'wrong',
        region = 20,
        depth = 2,
        age = 18,
        previous = 1,
        count = 129,
        extra = true,
    }) do
        refuse(function(t)
            t[key] = value
        end)
    end
    for _, i in ipairs({ 1, 64, 128 }) do
        refuse(function(t)
            t.rows[i] = nil
        end)
    end
    for _, row in ipairs({
        false,
        rows[1],
        rows[1]:gsub('^1|', '208|'),
        last:gsub('^208|', '1|'),
        '',
        last .. '|0',
        last .. '\n',
        last .. string.char(0),
        string.rep('a', 129),
        last:gsub('^208', '32767'),
        last:gsub('^208', '0208'),
        last:gsub('B', 'B06'),
        last:gsub('F2', 'F0'),
        last:gsub('011', '0?1'),
        last:gsub('3380', '15000'),
        last:gsub('270', '361'),
        last:gsub('57.125', '101'),
        last:gsub('57.125', '1e999'),
        (last:gsub('57.125', '57.1250')),
    }) do
        refuse(function(t)
            t.rows[128] = row
        end)
    end
    refuse(function(t)
        t.rows.zero = t.rows[1]
    end)
    refuse(function(t)
        t.rows[0], t.rows[128] = t.rows[128], nil
    end)
    local function config()
        for _, key in ipairs({
            'age',
            'previous',
            'depth',
            'limit',
            'instance',
            'region',
            'width',
            'height',
            'siteX',
            'siteY',
            'shift',
            'controlHP',
            'restart',
            'connected',
            'held',
            'roster',
        }) do
            local broken = copy(cfg)
            broken[key] = nil
            confirm(not rule.valid({}, broken, 0, rt.util))
        end
        local controls = copy(cfg)
        controls.held = true
        confirm(not rule.valid({}, controls, 0, rt.util))
        controls.held, controls.connected = false, true
        confirm(not rule.valid({}, controls, 0, rt.util))
        controls.controlHP, controls.restart = 401.5, true
        confirm(not rule.valid({}, controls, 0, rt.util))
        for key, value in pairs({ siteX = -13660, siteY = 5200, shift = 20801, restart = true }) do
            local bad = copy(cfg)
            bad[key] = value
            confirm(not rule.valid({}, bad, 0, rt.util))
        end
    end
    config()
    held_cases(confirm, rule, cfg, rt.util, report)
    roster_cases(confirm, rule, cfg, rt.util, report)
    local graph = rt.util.copy(cfg)
    graph.roster, graph.limit = true, 192
    recovery(confirm, rule, march_config(confirm, rule, graph, rt.util), rt.util, fixture.return_field)
    local function witness()
        local function packet(facing)
            local t = copy(report)
            t.rows[128] = rule.row(208, 'B', 'F2', '001', false, 3380, 13219.9921875, facing, 800, 800)
            return t
        end
        local function valid(state)
            return rule.valid(state, cfg, 0, rt.util)
        end
        local opening, closing = packet(-90), packet(-90)
        local site = rule.witness(opening, closing, cfg, rt.util)
        confirm(site.x == 3380 and site.y == -7580.0078125 and site.angle == -90)
        local bare = fixture.mechanic('carry', source)
        local pair = { opening = opening, report = closing }
        confirm(valid(pair))
        confirm(not bare.valid(pair, cfg, 0, rt.util))
        confirm(not valid({ opening = opening }))
        confirm(not valid({ opening = opening, report = closing, stray = true }))
        confirm(not valid({ opening = opening, report = packet(270) }))
        confirm(not valid({ opening = opening, report = report }))
        confirm(not valid({ opening = packet(90), report = packet(90) }))
        local duplicate = packet(-90)
        duplicate.rows[1] = rule.row(1, 'B', 'F2', '001', false, 3381, 13220, -90, 800, 800)
        confirm(not valid({ opening = duplicate, report = copy(duplicate) }))
        local session = rt.store.start(rt, 0)
        local event = record(closing, true)
        event.opening = opening
        rt.core.dispatch(rt, session, event)
        local data = restore(session).slots.carry.data
        confirm(valid(data) and data.opening.rows[128] == site.line and data.report.rows[128] == site.line)
        local function damaged()
            local expected = copy(cfg)
            expected.controlHP = 401.5
            rt.modules[1].data = expected
            local function capture(hp, flags, id)
                local rows2 = copy(closing)
                rows2.rows[128] =
                    rule.row(id or 208, 'B', 'F2', flags, false, 3380, 13219.9921875, -90, hp, 800)
                return rows2
            end
            local hurt = capture(401.5, '011')
            confirm(not valid({ opening = opening, report = hurt }))
            local function accepts(recent)
                return rule.valid({ opening = opening, report = recent }, expected, 0, rt.util)
            end
            confirm(accepts(hurt) and accepts(capture(401.5, '001')))
            confirm(not accepts(capture(401.5, '101')) and not accepts(capture(401.5, '010')))
            confirm(not accepts(capture(401.5, '011', 501)) and not accepts(closing))
            confirm(not accepts(capture(402, '011')) and not accepts(capture(401, '011')))
            confirm(not pcall(restore, session), 'intact save passed as wounded')
            local wounded = rt.store.start(rt, 0)
            event.payload = hurt
            rt.core.dispatch(rt, wounded, event)
            local slot2 = restore(wounded).slots.carry.data
            projection(confirm, rule, expected, rt.util, slot2)
            saved_headers(confirm, rule, expected, rt.util, slot2)
            line_cases(confirm, rule, expected, rt.util, slot2)
            joint_cases(confirm, rule, rt.util)
            local work = rule.witness(slot2.opening, slot2.report, expected, rt.util)
            confirm(work.hp == 401.5 and work.flags == '011' and work.id == 208 and work.y == site.y)
            rt.modules[1].data = cfg
            confirm(not pcall(restore, wounded), 'wounded save passed as intact')
        end
        damaged()
    end
    witness()
    oversized_packet(confirm, rule, cfg, rt, copy)
    confirm(not pcall(rule.row, 1, 'A', 'F1', '001', nil, 0, 0, 0, 1, 1))
    confirm(not pcall(rule.row, 1, 'B', 'F2', '001', true, 0, 0, math.huge, 1, 1))
end
