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

return function(confirm, fixture, source, make)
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
