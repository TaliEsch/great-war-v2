local function setup(confirm, fixture, source, make, reverse, both)
    local carry, base, rt, lib = fixture.mechanic('carry', source)
    rt.config.enabled = true
    local env = { carry = carry, rt = rt, roster = lib('Roster') }
    local map = lib('Mechanics/depth').field(lib('Mechanics/depthData'), reverse and 19 or 32, 2)
    local field = carry.battle(base, map, 18, 1, rt.util)
    local host = make(reverse, map)
    local g, u = host.game, host.units
    local side = reverse and 'F2' or 'F1'
    local player = host.sides()
    local unit = u[3]
    unit.player = player
    function g.Get_Object_By_ID(id)
        return u[id]
    end
    function g.Get_Player_Supply(ref)
        return ref == host.blue and 205 or 115
    end
    function host.preview(name, id, x, y, angle)
        confirm(id == player.id and x == unit.x and y == 0 and angle == 90)
        if name == 'COMMUNICATION_TRENCH_TRIANGLE_TEST' then
            return false, 'No socket', 1
        end
        confirm(name == 'FIRING_TRENCH_BASIC_03')
        return true, 'Success', 0
    end
    function host.place(ref, name, x, y, angle, cost, persist)
        confirm(ref == player and name == unit.name:upper() and x == unit.x and y == 0 and angle == 90)
        confirm(cost == false and persist == true)
        host.made = true
        return unit, ''
    end
    function host.wound(id, hp)
        confirm(id == 3 and hp == 401.5)
        host.wounded = true
        return true
    end
    function host.locate()
        return field
    end
    function host.guard()
        return not host.closed
    end
    function host.notice()
        error('unexpected notice')
    end
    local landing = lib('Landing')
    confirm(not landing.bind(false, env, {}, field, side))
    local adapter = assert(landing.bind(true, env, host, field, both and 'both' or side))
    return adapter, host, field, unit, side, env, landing
end

local function happy(confirm, a, h, f, u, side)
    local b, c = a.commands()
    confirm(b == 1 and c == 2)
    confirm(a.read(1):match('^1|H|F1|') and a.read(2):match('^2|H|F2|'))
    confirm(a.guard(f, side))
    confirm(not a.guard(f, 'invalid'))
    local blue, red = a.balances()
    confirm(blue == 205 and red == 115 and a.log('test') and h.trace == 'test')
    local ok, why = a.preview(side, 'C', u.x, 0, 90)
    confirm(ok == false and why == 'No socket')
    confirm(not pcall(a.create, side, 'C', u.x, 0, 90) and not h.made)
    confirm(a.preview(side, 'B03', u.x, 0, 90) and a.create(side, 'B03', u.x, 0, 90) == 3)
    confirm(not pcall(a.create, side, 'B03', u.x, 0, 90))
    local row, bound = a.read(3)
    confirm(bound and row:find('3|B03|' .. side, 1, true) and row:match('#0:4:1$'))
    confirm(not pcall(a.wound, 3, 401.5, row .. '!') and not h.wounded)
    confirm(a.wound(3, 401.5, row) and h.wounded and not pcall(a.wound, 3, 401.5, row))
    h.units[3] = { id = 3 }
    local absent, held = a.read(3)
    confirm(absent == nil and held == false)
    h.units[1] = { id = 1 }
    confirm(not pcall(a.commands))
end

local function denied(confirm, fresh)
    local a, h, field, u, side, env, landing = fresh()
    confirm(not landing.bind(true, env, h, field, 'other'))
    confirm(not landing.bind(true, env, h, { ordinary = true }, side))
    env.rt.config.enabled = false
    confirm(not landing.bind(true, env, h, field, side))
    env.rt.config.enabled = true
    confirm(not a.guard(nil, side) and not pcall(a.preview, 'F2', 'B03', u.x, 0, 90))
    h.locate = function()
        return nil
    end
    confirm(not a.guard(field, side))
    h.units[7], h.units[1].id = h.units[1], 7
    confirm(not pcall(a.commands))
    local row, known = a.read(7)
    confirm(row == nil and known == nil)
    for _, bad in ipairs({ 'nil', 'error', 32767, 1 }) do
        local adapter, host, _, unit = fresh()
        host.place = function()
            if bad == 'nil' then
                return nil
            end
            if bad == 'error' then
                return unit, 'blocked'
            end
            unit.id = bad
            return unit, ''
        end
        confirm(adapter.preview('F1', 'B03', unit.x, 0, 90))
        confirm(not pcall(adapter.create, 'F1', 'B03', unit.x, 0, 90))
    end
end

local function patients(confirm, fresh)
    for _, change in ipairs({ 'occupied', 'flag', 'damage', 'owner', 'limits' }) do
        local a, h, _, u, side = fresh()
        confirm(not pcall(a.wound, 3, 401.5, ''))
        confirm(a.preview(side, 'B03', u.x, 0, 90) and a.create(side, 'B03', u.x, 0, 90) == 3)
        if change == 'occupied' then
            h.link.Get_Trench_Occupied = function()
                return true
            end
        elseif change == 'flag' then
            h.game.Is_Object_In_State = function(_, state)
                return state ~= 'Dead'
            end
        elseif change == 'damage' then
            h.link.Get_Object_Health = function()
                return 700, 800
            end
        elseif change == 'owner' then
            u.player = h.units[2].player
        end
        local line = assert(a.read(3))
        for _, hp in ipairs(change == 'limits' and { 0, -1, 800, 801 } or { 401.5 }) do
            confirm(not pcall(a.wound, 3, hp, line) and not h.wounded)
        end
    end
end

-- P218c, reduced to two German neighbours and the native commands. Exercise
-- Deployment through the real Landing and Push rather than injecting an audit.
local function returnField(fixture, source, make)
    local carry, base, rt, lib = fixture.mechanic('carry', source)
    rt.config.enabled = true
    local map = lib('Mechanics/depth').field(lib('Mechanics/depthData'), 32, 1, 20, 2)
    local f = carry.battle(base, map, 20, 2, rt.util)
    local h = make(false, map)
    local units, game = h.units, h.game
    for i = #units, 3, -1 do
        units[i] = nil
    end
    local _, enemy = h.sides()
    h.writes, h.scans, h.logs = 0, 0, {}
    function h.human(player)
        return h.twoHumans or player == h.blue
    end
    function h.guard()
        return true
    end
    function h.locate()
        return f
    end
    function h.link.Log(_, line)
        h.logs[#h.logs + 1] = line
        return true
    end
    function h.notice(text)
        h.hud = text
        return true
    end
    function game.Create_ObjectSet()
        h.scans = h.scans + 1
        return units
    end
    function game.Get_Object_By_ID(id)
        for _, work in ipairs(units) do
            if work.id == id then
                return work
            end
        end
    end
    function game.Get_Object_Facing(ref)
        return ref.angle or (ref.id <= 2 and 90 or 270)
    end
    function game.Get_Player_Supply()
        return 200
    end
    function h.preview()
        return true, 'Success', 0
    end
    function h.place(player, name, x, y)
        assert(player == enemy and name == 'FIRING_TRENCH_BASIC', 'wrong landing')
        h.writes = h.writes + 1
        local id = x < -4000 and 653 or 654
        local ref =
            { id = id, name = 'Firing_Trench_Basic', player = enemy, x = x - 0.011719, y = y + 0.023438 }
        units[#units + 1] = ref
        return ref
    end
    function h.link.Get_Trench_Links(id)
        local points = { { point = 0, links = {} }, { point = 1, links = {} } }
        if id > 2 and units[4] and not h.detached then
            local a, b = units[3].id, units[4].id
            if id == a then
                points[1].links[1] = { point = h.flipped and 0 or 1, id = b }
            elseif id == b then
                points[h.flipped and 1 or 2].links[1] = { point = 0, id = a }
            end
        end
        return points
    end
    local report = lib('Roster').read({ carry = carry, rt = rt }, h, f)
    report.rows[3] = carry.row(601, 'B', 'F2', '001', false, -4780, 1220, 270, 800, 800) .. '#0:602:1'
    report.rows[4] = carry.row(602, 'B', 'F2', '001', false, -2860, 1220, 270, 800, 800) .. '#1:601:0'
    report.count, h.scans = 4, 0
    local pass = { target = f, report = report, guard = h.guard }
    local env = {
        rt = rt,
        carry = carry,
        roster = lib('Roster'),
        landing = lib('Landing'),
        frontier = lib('Frontier'),
        push = lib('Push'),
        crossing = {
            arrive = function()
                return pass
            end,
        },
    }
    local back = env.push.back
    function env.push.back(...)
        local step = assert(back(...))
        return function()
            local status, receipt = step()
            h.receipt = receipt
            return status, receipt
        end
    end
    return h, lib('Deployment').open(true, env, h, {}, 'ALLIED')
end

local function change(h, fault)
    local units = h.units
    local old = units[3]
    local new = { id = 791, name = 'Firing_Trench_Advanced', player = old.player, x = old.x, y = old.y }
    old.alive, units[3] = false, new
    if fault == 'gap' then
        units[3], units[4] = units[4], nil
    elseif fault == 'duplicate' then
        units[5] = { id = 792, name = new.name, player = old.player, x = old.x, y = old.y }
    elseif fault == 'human' then
        h.twoHumans = true
    elseif fault == 'side' then
        new.player = h.blue
    elseif fault == 'basic' then
        new.name = old.name
    elseif fault == 'variant' then
        new.name = new.name .. '_03'
    elseif fault == 'facing' then
        new.angle = 270.001
    elseif fault == 'drift' then
        new.x = -4780
    elseif fault == 'hp' then
        local health = h.link.Get_Object_Health
        h.link.Get_Object_Health = function(id)
            if id == 791 then
                return 799, 800
            end
            return health(id)
        end
    elseif fault == 'reused' then
        new.id = 653
    elseif fault == 'pair' then
        local peer = units[4]
        units[4] = { id = 792, name = new.name, player = peer.player, x = peer.x, y = peer.y }
    end
    h.detached, h.flipped = fault == 'detached', fault == 'flipped'
end

local function recovery(confirm, fixture, source, make)
    for _, fault in ipairs({
        'upgrade',
        'pair',
        'gap',
        'duplicate',
        'human',
        'side',
        'basic',
        'variant',
        'facing',
        'drift',
        'hp',
        'reused',
        'detached',
        'flipped',
    }) do
        local h, controller = returnField(fixture, source, make)
        confirm(controller, table.concat(h.logs, ';'))
        for _ = 1, 10 do
            controller.tick()
        end
        confirm(h.scans == 0 and h.writes == 2 and h.units[3].id == 653)
        change(h, fault)
        controller.tick()
        controller.tick()
        controller.close()
        local restored = fault == 'upgrade' or fault == 'pair'
        local trace = table.concat(h.logs, ';')
        -- Failures on the other bank do not change the player's report.
        confirm(h.hud == 'Your trenches restored: 0', fault .. trace)
        confirm(not h.receipt.gaps.F1 and (not h.receipt.gaps.F2) == restored, fault)
        confirm(
            h.scans == (fault == 'human' and 0 or 1)
                and h.writes == 2
                and h.receipt.side == 'both'
                and not h.receipt.ids[601]
        )
        confirm((h.receipt.missing[601] == nil) == restored, fault)
        confirm(h.receipt.trenches.F1 == 0 and (h.receipt.trenches.F2 == 2) == restored, fault)
        confirm((trace:find('Push audit upgraded 601 653 -> 791', 1, true) ~= nil) == restored, fault)
    end
end

return function(confirm, fixture, source, make)
    recovery(confirm, fixture, source, make)
    local function fresh()
        return setup(confirm, fixture, source, make, false)
    end
    denied(confirm, fresh)
    patients(confirm, fresh)
    for _, reverse in ipairs({ false, true }) do
        happy(confirm, setup(confirm, fixture, source, make, reverse))
        local a, h, field, unit, side = setup(confirm, fixture, source, make, reverse, true)
        local opposite = reverse and 'F1' or 'F2'
        confirm(a.guard(field, opposite) and a.guard(field, 'both'))
        confirm(a.preview(side, 'B03', unit.x, 0, 90))
        confirm(not pcall(a.create, opposite, 'B03', unit.x, 0, 90) and not h.made)
        happy(confirm, a, h, field, unit, side)
    end
    for _, mutate in ipairs({
        function(h, _)
            h.closed = true
        end,
        function(_, f)
            f.previous = 3
        end,
        function(h, _)
            h.blue.id = 91
        end,
        function(h, _)
            h.units[2].alive = false
        end,
    }) do
        local a, h, f, u = setup(confirm, fixture, source, make, false)
        confirm(a.preview('F1', 'B03', u.x, 0, 90))
        mutate(h, f)
        confirm(not pcall(a.create, 'F1', 'B03', u.x, 0, 90) and not h.made)
    end
    local a, h, _, u = setup(confirm, fixture, source, make, false)
    h.preview = function()
        return true, 'Success', 1
    end
    confirm(not pcall(a.preview, 'F1', 'B03', u.x, 0, 90) and not h.made)
end
