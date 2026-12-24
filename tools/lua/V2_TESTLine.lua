-- Private network deployment: all engine handles stay in the current callback.
local beach = require('MapScripts.V2_TESTBeach')
local function log(link, text)
    assert(link.Log('INFO', 'M1 ' .. text) == true, 'missing line receipt')
end

local function reader(link, runtime, links)
    local rule = runtime.modules[1].rule
    return function(id, tag, x, y, angle, side, flags, pending)
        local hp, maximum = link.Get_Object_Health(id)
        local row = rule.row(id, tag, side, flags, link.Get_Trench_Occupied(id), x, y, angle, hp, maximum)
        if pending then
            return row .. '#'
        end
        return row .. links('roster', runtime, { { id = id, tag = tag, row = row } })
    end
end

local function inventory(t, read, describe, keys, phase, home, north, baseline)
    local link = t.link
    local entries, seen, additions = {}, {}, {}
    local occupied = 0
    local sockets, counted = 0, {}
    local function extra(id, tag, x, y, side)
        if t.cfg.verdun then
            assert(side == 'F1' and y < 0, 'unexpected southern defence')
            log(link, string.format('%s south %d %s %.17g %.17g', phase, id, tag, x, y))
            return
        end
        assert(side == 'F2' and (phase == 'battle' or y > 0), 'additional work')
        assert(y > 0 or not tag:match('^TRENCH_SPUR_'), 'emplacement on captured ground')
        if
            y > 0
            and (
                tag:match('^FIRING_TRENCH')
                or tag:match('^COMMUNICATION_TRENCH')
                or tag:match('^TRENCH_SPUR_')
            )
        then
            additions[id] = true
        end
        local area = y > 0 and 'north' or 'south'
        log(link, string.format('%s %s %d %s %.17g %.17g', phase, area, id, tag, x, y))
    end
    local function record(id, tag, x, y, angle, side, flags)
        counted[id] = true
        if keys[id] then
            local key = keys[id]
            entries[key] = describe(id, tag, x, y, angle, side, flags)
            if side == 'F1' and entries[key]:match('^%d+|%w+|F1|%d%d%d|1|') then
                occupied = occupied + 1
            end
            log(link, phase .. ' ' .. key .. ' ' .. entries[key])
        else
            extra(id, tag, x, y, side)
        end
    end
    local function visit(id, name, x, y, label, side)
        if label then
            assert(
                not seen[label] and (label == (t.cfg.verdun and 'G' or 'P') or t.again) == (keys[id] ~= nil),
                'command identity'
            )
            seen[label] = math.floor(x + 0.5) .. ',' .. math.floor(y + 0.5)
        elseif name:match('^TRENCH_CONNECTOR_') then
            sockets = sockets + 1
        elseif not counted[id] and baseline[id] ~= string.format('%d %s %.17g %.17g -', id, name, x, y) then
            assert(not keys[id], 'work type changed')
            if not ((t.dig == id or t.west == id) and phase == 'battle' and side == 'F1') then
                extra(id, name, x, y, side)
            end
        end
    end
    local status = read(
        -20000,
        20000,
        true,
        visit,
        { record = record, inventory = baseline, keys = keys, verdun = t.cfg.verdun }
    )
    if phase == 'turned' and status == '?hq' then
        log(link, 'turned short HQ')
        return {}, {}, occupied
    end
    assert(status:sub(1, 1) ~= '?', 'census ' .. status)
    assert(seen.P == home and seen.G == north, 'wrong commands')
    log(link, phase .. ' HQ ' .. seen.P .. ' ' .. seen.G .. ' ends=' .. sockets)
    return entries, additions, occupied
end

local function prefix(t, read, describe, refs, inspect, label)
    local link = t.link
    local rows = {}
    for key, ref in pairs(refs) do
        local function record(...)
            rows[key] = describe(...)
        end
        read(nil, nil, false, function() end, { record = record, verdun = t.cfg.verdun }, ref)
        assert(rows[key], 'no direct reading')
    end
    log(link, 'direct ' .. label .. ' ' .. rows[label])
    local id, dx, dy = inspect('build', rows)
    assert(id == label, 'wrong next work')
    log(link, string.format('exact %d dx=%.17g dy=%.17g', id, dx, dy))
end

local function valid(id)
    return type(id) == 'number' and id > 0 and id ~= 32767 and id < 2 ^ 31 and id == math.floor(id)
end

-- May purchases are ordinary defender orders. June alone uses native
-- persistence. Verify each request against both balances in the same call.
local function place(t, player, site, ask, keys)
    local link, w = t.link, site.original
    local function amount()
        return (beach.balances(t.again, t.visit, t.cfg.verdun))
    end
    assert(PGGame.Is_Object_Valid(player) == true, 'invalid seat')
    local seat = PGGame.Get_Object_ID(player)
    assert(valid(seat), 'bad seat')
    local ok, name = ask(link, seat, site)
    assert(ok and amount() == t.before, 'site refused')
    local expected = t.before
    if t.may then
        local a, b = expected:match('^(%d+)/(%d+)$')
        assert(tonumber(b) >= 2, 'not funded')
        expected = a .. '/' .. (tonumber(b) - 2)
    end
    local function create()
        if t.may then
            assert(name == 'FIRING_TRENCH_BASIC_03', 'not a French Basic')
            return require('MapScripts.V2_TESTPurchase')(player, w.x, site.y, w.angle)
        end
        return PGServer.Request_Create_Structure(player, name, w.x, site.y, w.angle, false, true)
    end
    local created, why = create()
    local id = created and PGGame.Is_Object_Valid(created) and PGGame.Get_Object_ID(created)
    local after = amount()
    log(link, 'placed ' .. w.id .. ' id=' .. tostring(id) .. ' supply=' .. after)
    assert(id and valid(id) and not keys[id] and (not why or why == '') and after == expected, 'lost order')
    t.before = after
    return id, created
end

local function assemble(t, ask, read, keys, inspect, describe)
    local refs = {}
    local function command(anchor, old)
        assert(anchor and PGGame.Is_Object_Valid(anchor), 'missing command')
        local id = PGGame.Get_Object_ID(anchor)
        assert(id and valid(id) and not keys[id], 'unknown command')
        keys[id], refs[old] = old, anchor
        prefix(t, read, describe, refs, inspect, old)
    end
    local anchor = PGGame.Get_Object_By_Name('PLAYER_COMMAND_TRENCH')
    if t.cfg.verdun then
        anchor = read(nil, nil, false, nil, nil, 'G')
    end
    command(anchor, t.sites.command)
    if t.again then
        command(read(nil, nil, false, nil, nil, 'G'), t.sites.hostile)
    end
    local before, a, b = beach.balances(t.again, t.visit, t.cfg.verdun)
    assert(before == t.before, 'supply drift')
    for _, site in ipairs(t.moves) do
        local w = site.original
        local player = t.again and w.side == 'F2' and b or a
        local id, created = place(t, player, site, ask, keys)
        keys[id], refs[w.id] = w.id, created
        prefix(t, read, describe, refs, inspect, w.id)
    end
end

local function check_clock(link, phase, visit)
    if phase == 'battle' and visit ~= 1 then
        local clock = MapData.MainTimer
        local seconds = clock and Get_Timer_Remaining_Time(clock)
        log(link, 'battle remaining=' .. tostring(seconds))
        local latest = visit and 1800 or 1745
        assert(seconds and seconds >= 1735 and seconds <= latest, 'wrong clock')
    end
end

local function repairs(t, keys)
    local targets, plan = {}, {}
    for _, site in ipairs(t.moves) do
        if site.final.hp < site.final.maximum then
            assert(site.original.tag:sub(1, 1) == 'B' and site.final.maximum == 800, 'unexpected damage')
            targets[site.original.id] = site.final.hp
        end
    end
    for id, old in pairs(keys) do
        if targets[old] then
            plan[id] = targets[old]
            targets[old] = nil
        end
    end
    assert(not next(targets) and (t.visit == 3 or next(plan)), 'no wound')
    return plan
end

local function receiver(link, read, wound, links, t, ask)
    local before, human, _, age = beach.balances(t.again, t.visit, t.cfg.verdun)
    local home = t.cfg.nextX .. ',' .. t.cfg.nextY
    local north = t.cfg.northX .. ',' .. t.cfg.northY
    local baseline = t.grid(link, read, 'empty', home, north)
    local rule = t.runtime.modules[1].rule
    local review
    local inspect, seat
    local function changed(old, new)
        local mark = t.cfg.verdun and 'M4 changed ' or 'M3 changed '
        assert(link.Log('INFO', mark .. old .. ' ' .. new) == true, 'lost change')
        review = true
    end
    if t.order then
        assert(t.cfg.occupation and t.cfg.verdun and PGGame.Is_Object_Valid(human), 'wrong receiving side')
        inspect = rule.delivery(t.sites, t.cfg, t.runtime.util, PGGame.Get_Object_ID(human))
    else
        inspect = rule.muster(t.sites, t.cfg, t.runtime.util, changed)
    end
    local describe = reader(link, t.runtime, links)
    local keys = {}
    log(link, 'initial supply=' .. before)
    if t.again then
        log(link, 'revisit age=' .. age)
    end
    local function scan(phase)
        local rows, extra, occupied = inventory(t, read, describe, keys, phase, home, north, baseline)
        if t.again then
            local staffed = phase == 'begin' or phase == 'battle'
            if t.visit and staffed then
                assert(occupied >= 1 and occupied <= 10, 'missing rear guard')
            else
                assert(occupied == (staffed and 1 or 0), 'wrong French garrison')
            end
        end
        return rows, extra
    end
    local function funds(phase, after)
        -- The visible reserve is released once. Use actual order costs for
        -- defended visits, otherwise the original M3a purchases.
        local cost = t.cost or (t.cfg.recovery and (t.again and 3 or 5) or 0)
        local release = phase == 'battle' and 375 - cost or 0
        local expected = assert(tonumber(before:match('^%d+'))) + release
        if not (t.cfg.verdun and (phase == 'battle' or phase == 'begin')) then
            assert(tonumber(after:match('^%d+')) == expected, 'wrong attacker balance')
        end
    end
    local function verify(phase)
        if not t.cfg.verdun then
            check_clock(link, phase, t.visit)
        end
        local rows, extra = scan(phase)
        local after = beach.balances(t.again, t.visit, t.cfg.verdun)
        log(link, phase .. ' supply=' .. after)
        funds(phase, after)
        local n, count, max, delivered = inspect(phase, rows, extra)
        seat = delivered
        if phase == 'settled' or phase == 'battle' then
            log(link, string.format('line %d joints=%d changed=%d max=%.17g', n, #t.sites.inside, count, max))
        end
        log(link, phase .. (review and ' review' or ' exact'))
    end
    t.link, t.before = link, before
    assemble(t, ask, read, keys, inspect, describe)
    local plan = repairs(t, keys)
    local journey
    if t.turn then
        assert(t.cfg.turning and t.visit == t.cfg.depth and t.visit <= 2, 'wrong deployment')
        journey = t.turn(t, keys, baseline, ask, plan, scan, describe)
    elseif t.cfg.recovery then
        t.beach, t.wound = beach, wound
        t.swept = require('MapScripts.V2_TESTSweep')
        t.sides = require('MapScripts.V2_TESTFinish')('return', 11)
        if t.visit == 1 then
            t.victory = require('MapScripts.V2_TESTVictory')
        elseif not t.visit then
            t.offerFactory = require('MapScripts.V2_TESTOffer')
        end
        t.capture, t.collect = require('MapScripts.V2_TESTCarry')(nil, nil, nil, nil, nil, 'recovery')
        t.seconds = function()
            return Get_Timer_Remaining_Time(assert(MapData.MainTimer, 'no timer'))
        end
        journey = require('MapScripts.V2_TESTRecovery')(t, read, links, baseline, keys)
    end
    local function begin(phase)
        if t.cfg.verdun then
            verify(phase)
        elseif t.again then
            scan(phase)
        end
        if journey then
            journey(phase)
        end
    end
    return function(phase)
        if t.order and phase == 'settled' then
            verify(phase)
            journey = t.order.setup(t, read, links, baseline, assert(seat, 'no custody'), ask, plan)
        elseif (t.turn or t.order) and (phase == 'begin' or phase == 'battle') then
            return journey(phase)
        elseif phase == 'begin' then
            return begin(phase)
        elseif phase == 'restore' then
            verify('ready')
            for id, hp in pairs(plan) do
                wound('restore', id, hp, t.visit and plan or nil)
            end
            verify('immediate')
        else
            verify(phase)
            if journey and (phase == 'settled' or phase == 'battle') then
                return journey(phase)
            end
        end
    end
end

local function snapshot(link, read, why)
    local reason = type(why) == 'string' and why:sub(-92):gsub('[^%w _.:-]', '?') or 'unknown'
    log(link, 'stopped ' .. reason)
    local function report(id, name, x, y)
        if not name:match('^TRENCH_CONNECTOR_') then
            log(link, string.format('diagnostic %d %.96s %.17g %.17g', id, name, x, y))
        end
    end
    local status = read(-20000, 20000, true, report)
    log(link, 'diagnostic done ' .. status:sub(1, 80))
end

local function first_field(link, read, wound, links, ask, grid)
    local runtime, _, cfg = require('MapScripts.V2_TESTSettlement').start(require, 'carry')
    local ticket = link.KV_Get('c2.in')
    assert(
        cfg.verdun
            and ticket
            and ticket:match('^R19_[1-9]%d*$')
            and #ticket <= 32
            and link.KV_Del('c2.in') == true,
        'invalid May'
    )
    local amount, _, defender = beach.balances(false, 3, true)
    local baseline = grid(link, read, 'before', cfg.homeX .. ',' .. cfg.homeY, cfg.awayX .. ',' .. cfg.awayY)
    local first = { ticket = ticket, links = links, baseline = baseline }
    local t = { may = first, link = link, cfg = cfg, runtime = runtime, wound = wound, beach = beach }
    t.visit, t.before = 3, amount
    t.sides = require('MapScripts.V2_TESTFinish')('return', 11)
    t.victory = require('MapScripts.V2_TESTVictory')
    t.swept = require('MapScripts.V2_TESTSweep')
    t.capture, t.collect = require('MapScripts.V2_TESTCarry')(nil, nil, nil, nil, nil, 'recovery')
    local keys = {}
    local function buy(n)
        local site = cfg.purchases[n]
        local pose = { original = { id = n, tag = 'B03', x = site.x, angle = site.angle }, y = site.y }
        local id = place(t, defender, pose, ask, keys)
        keys[id] = n
        return id
    end
    log(link, 'May supply=' .. amount)
    t.west = buy(1)
    t.dig = buy(2)
    return require('MapScripts.V2_TESTRecovery')(t, read, links, baseline, keys)
end

return function(read, packet, ask, grid, may)
    local function rebuild(link, observe, wound, links)
        if may == true then
            return first_field(link, observe, wound, links, ask, grid)
        end
        if type(may) == 'table' then
            local ticket, err = link.KV_Get('hold.ticket')
            assert(not err, 'unreadable hold')
            if ticket then
                return may.revisit(link, observe, links, ticket)
            end
        end
        local t = packet(link, function(runtime, cfg, sites, moves, ticket)
            return {
                runtime = runtime,
                cfg = cfg,
                sites = sites,
                moves = moves,
                turn = type(may) == 'function' and may,
                order = type(may) == 'table' and may,
                grid = grid,
                ticket = ticket,
                again = cfg.depth == 2 and not cfg.verdun,
                visit = cfg.verdun and 1 or cfg.ornes and cfg.depth or nil,
            }
        end)
        return receiver(link, observe, wound, links, t, ask)
    end
    require('MapScripts.V2_TESTPlace')(
        read,
        require('MapScripts.V2_TESTWound'),
        require('MapScripts.V2_TESTDeploy'),
        require('MapScripts.V2_TESTLinks'),
        nil,
        rebuild,
        snapshot
    )
end
