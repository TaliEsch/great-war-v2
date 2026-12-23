-- Private network deployment: all engine handles stay in the current callback.
local beach = require('MapScripts.V2_TESTBeach')
local function log(link, text)
    assert(link.Log('INFO', 'M1 ' .. text) == true, 'missing line receipt')
end

local function reader(link, runtime, links)
    local rule = runtime.modules[1].rule
    return function(id, tag, x, y, angle, side, flags)
        local hp, maximum = link.Get_Object_Health(id)
        local row = rule.row(id, tag, side, flags, link.Get_Trench_Occupied(id), x, y, angle, hp, maximum)
        return row .. links('roster', runtime, { { id = id, tag = tag, row = row } })
    end
end

local function inventory(t, read, describe, keys, phase, home, north, baseline)
    local link = t.link
    local entries, seen, additions = {}, {}, {}
    local occupied = 0
    local sockets, counted = 0, {}
    local function extra(id, tag, x, y, side)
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
            assert(not seen[label] and (label == 'P' or t.again) == (keys[id] ~= nil), 'command identity')
            seen[label] = math.floor(x + 0.5) .. ',' .. math.floor(y + 0.5)
        elseif name:match('^TRENCH_CONNECTOR_') then
            sockets = sockets + 1
        elseif not counted[id] and baseline[id] ~= string.format('%d %s %.17g %.17g -', id, name, x, y) then
            assert(not keys[id], 'work type changed')
            if not (t.dig == id and phase == 'battle' and side == 'F1') then
                extra(id, name, x, y, side)
            end
        end
    end
    local status = read(-20000, 20000, true, visit, { record = record, inventory = baseline, keys = keys })
    assert(status:sub(1, 1) ~= '?', 'census ' .. status)
    assert(seen.P == home and seen.G == north, 'wrong commands')
    log(link, phase .. ' HQ ' .. seen.P .. ' ' .. seen.G .. ' ends=' .. sockets)
    return entries, additions, occupied
end

local function prefix(link, read, describe, refs, inspect, label)
    local rows = {}
    for key, ref in pairs(refs) do
        local function record(...)
            rows[key] = describe(...)
        end
        read(nil, nil, false, function() end, { record = record }, ref)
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

local function assemble(t, ask, read, keys, inspect, describe)
    local link = t.link
    local refs = {}
    local function command(anchor, old)
        assert(anchor and PGGame.Is_Object_Valid(anchor), 'missing command')
        local id = PGGame.Get_Object_ID(anchor)
        assert(id and valid(id) and not keys[id], 'unknown command')
        keys[id], refs[old] = old, anchor
        prefix(link, read, describe, refs, inspect, old)
    end
    command(PGGame.Get_Object_By_Name('PLAYER_COMMAND_TRENCH'), t.sites.command)
    if t.again then
        command(read(nil, nil, false, nil, nil, 'G'), t.sites.hostile)
    end
    local before, a, b = beach.balances(t.again)
    assert(before == t.before, 'supply drift')
    for _, site in ipairs(t.moves) do
        local w = site.original
        local player = t.again and w.side == 'F2' and b or a
        assert(PGGame.Is_Object_Valid(player) == true, 'invalid seat')
        local seat = PGGame.Get_Object_ID(player)
        assert(valid(seat), 'bad seat')
        local ok, name = ask(link, seat, site)
        assert(ok and beach.balances(t.again) == before, 'site refused')
        local created, why = PGServer.Request_Create_Structure(player, name, w.x, site.y, w.angle, false, true)
        local id = created and PGGame.Is_Object_Valid(created) and PGGame.Get_Object_ID(created)
        log(link, 'placed ' .. w.id .. ' id=' .. tostring(id) .. ' supply=' .. beach.balances(t.again))
        assert(
            id and valid(id) and not keys[id] and (not why or why == '') and beach.balances(t.again) == before,
            'lost order'
        )
        keys[id], refs[w.id] = w.id, created
        prefix(link, read, describe, refs, inspect, w.id)
    end
end

local function receiver(link, read, wound, links, t, ask)
    local before, _, _, age = beach.balances(t.again)
    local home = t.cfg.nextX .. ',' .. t.cfg.nextY
    local north = t.cfg.northX .. ',' .. t.cfg.northY
    local baseline = t.grid(link, read, 'empty', home, north)
    local rule = t.runtime.modules[1].rule
    local review
    local inspect = rule.muster(t.sites, t.cfg, t.runtime.util, function(old, new)
        assert(link.Log('INFO', 'M3 changed ' .. old .. ' ' .. new) == true, 'lost change')
        review = true
    end)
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
            assert(occupied == (staffed and 1 or 0), 'wrong French garrison')
        end
        return rows, extra
    end
    local function verify(phase)
        if phase == 'battle' then
            local clock = MapData.MainTimer
            local seconds = clock and Get_Timer_Remaining_Time(clock)
            log(link, 'battle remaining=' .. tostring(seconds))
            assert(seconds and math.abs(seconds - 1740) <= 5, 'wrong clock')
        end
        local rows, extra = scan(phase)
        local after = beach.balances(t.again)
        log(link, phase .. ' supply=' .. after)
        -- The visible reserve is released once. For M3 deduct one French
        -- Infantry, plus one isolated Basic on the first visit only.
        local cost = t.cfg.recovery and (t.again and 3 or 5) or 0
        local release = phase == 'battle' and 375 - cost or 0
        local expected = assert(tonumber(before:match('^%d+'))) + release
        assert(tonumber(after:match('^%d+')) == expected, 'wrong French balance')
        local n, changed, max = inspect(phase, rows, extra)
        if phase == 'settled' or phase == 'battle' then
            log(link, string.format('line %d joints=%d changed=%d max=%.17g', n, #t.sites.inside, changed, max))
        end
        log(link, phase .. (review and ' review' or ' exact'))
    end
    t.link, t.before = link, before
    assemble(t, ask, read, keys, inspect, describe)
    local key
    for _, site in ipairs(t.moves) do
        if site.final.hp == 401.5 then
            key = site.original.id
        end
    end
    local damaged
    for id, old in pairs(keys) do
        if old == key then
            damaged = id
        end
    end
    assert(damaged, 'no wound')
    local journey
    if t.cfg.recovery then
        t.beach = beach
        t.swept = require('MapScripts.V2_TESTSweep')
        t.sides = require('MapScripts.V2_TESTFinish')('return', 11)
        t.offerFactory = require('MapScripts.V2_TESTOffer')
        t.capture, t.collect = require('MapScripts.V2_TESTCarry')(nil, nil, nil, nil, nil, 'recovery')
        t.seconds = function()
            return Get_Timer_Remaining_Time(assert(MapData.MainTimer, 'no timer'))
        end
        journey = require('MapScripts.V2_TESTRecovery')(t, read, links, baseline, keys)
    end
    return function(phase)
        if phase == 'begin' then
            if t.again then
                scan(phase)
            end
            if journey then
                journey(phase)
            end
            return
        elseif phase == 'restore' then
            verify('ready')
            wound('restore', damaged, 401.5)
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

return function(read, packet, ask, grid)
    local function rebuild(link, observe, wound, links)
        local t = packet(link, function(runtime, cfg, sites, moves, ticket)
            return {
                runtime = runtime,
                cfg = cfg,
                sites = sites,
                moves = moves,
                grid = grid,
                ticket = ticket,
                again = cfg.depth == 2,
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
