-- In the create callback the Building set can still contain dead end caps.
-- Check returned works and known sockets directly. Independently census the
-- whole field in deployment, retaining IDs and measurements, not references.
local links = require('MapScripts.V2_TESTLinks')
local rule = require('V2.Mechanics.carry')
local runtime = { modules = { { rule = rule } }, util = require('V2.Util') }
local companies = require('MapScripts.V2_TESTCompanies')
local function equal(before, after)
    for id, row in pairs(before) do
        assert(after[id] == row, 'changed building ' .. id)
    end
end
local function item(id, name, x, y, role)
    return string.format('%d %s %.17g %.17g %s', id, name, x, y, role or '-')
end
local function ends(t, phase)
    local key, outside = links(phase, runtime, t.sites)
    local expected = t.sites[2].tag == 'B03' and '0:0/1:1' or '1:0/0:1'
    if phase == 'centre' or phase == 'west' then
        expected = phase == 'centre' and '' or '1:0'
    end
    assert(key == expected and outside == '', 'changed joints')
end
local function work(t, w, id, tag, x, y, angle, side, flags)
    local hp, maximum = V2Engine.Get_Object_Health(id)
    local row = rule.row(id, tag, side, flags, V2Engine.Get_Trench_Occupied(id), x, y, angle, hp, maximum)
    t.log(row)
    local state = w.hp == 800 and '001' or '011'
    assert(row == rule.row(w.id, w.tag, 'F1', state, false, w.x, t.y, w.angle, w.hp, 800), 'changed work')
end
local function read(t, w, ref)
    ref = ref or PGGame.Get_Object_By_ID(w.id)
    assert(ref and PGGame.Is_Object_Valid(ref), 'missing direct work')
    local function record(...)
        work(t, w, ...)
    end
    t.read(nil, nil, false, nil, record, ref)
end
local function direct(t, phase, fresh)
    for _, w in ipairs(t.sites) do
        if w.id then
            read(t, w, fresh and w == fresh.site and fresh.ref or nil)
        end
    end
    ends(t, phase)
end
local function gap(t)
    for _, i in ipairs({ 1, 3 }) do
        local w = t.sites[i]
        read(t, w)
        assert(links('roster', runtime, { w }) == '#', 'still attached')
    end
end
-- One observation on the next tick after a failed order. A new socket ID
-- is a defect even if the replacement happens to occupy the same position.
local function trace(t)
    local function visit(id, name, x, y, role)
        if y < 0 and name:find('TRENCH') then
            t.log('stopped ' .. item(id, name, x, y, role))
        end
    end
    local status =
        t.read(-20000, 20000, true, visit, { record = function() end, inventory = t.bare, keys = {} })
    t.log('stopped scan ' .. status)
    links('stopped', runtime, t.sites)
end
local function sockets(t)
    for id, row in pairs(t.caps) do
        local ref = PGGame.Get_Object_By_ID(id)
        assert(ref and PGGame.Is_Object_Valid(ref) and PGGame.Get_Object_ID(ref) == id, 'lost socket ' .. id)
        local actual = item(
            id,
            PGGame.Get_Object_Type_Name(ref):upper(),
            PGGame.Get_Object_X(ref),
            PGGame.Get_Object_Y(ref)
        )
        t.log('socket ' .. actual)
        assert(actual == row, 'socket moved ' .. actual)
    end
end
local function locate(t, x, y)
    assert(math.abs(y - t.y) <= 1, 'unexpected socket Y')
    for i, offset in ipairs({ -2880, -960, 960, 2880 }) do
        if math.abs(x - t.sites[2].x - offset) <= 1 then
            return i
        end
    end
    error('unexpected socket X')
end
local function census(t, phase, freeze)
    local keys, found, field, caps, positions = {}, {}, {}, {}, {}
    for _, w in ipairs(t.sites) do
        keys[w.id] = w
    end
    local function record(id, tag, ...)
        if keys[id] then
            work(t, keys[id], id, tag, ...)
            found[id] = true
        else
            assert(tag == 'H' and t.bare[id], 'command changed')
        end
    end
    local function visit(id, name, x, y, role, side)
        if keys[id] then
            assert(found[id], 'unknown line member')
            return
        end
        local row = item(id, name, x, y, role)
        field[id] = row
        if not t.bare[id] then
            local connector = name:match('^TRENCH_CONNECTOR_')
            if y <= 0 then
                assert(connector, 'extra southern work')
                local slot = locate(t, x, y)
                assert(not positions[slot], 'duplicate socket')
                positions[slot], caps[id] = true, row
            else
                assert(connector or side == 'F2', 'unknown northern work')
            end
            if phase ~= 'watch' then
                t.log(phase .. ' ' .. row)
            end
        end
    end
    local status = t.read(-20000, 20000, true, visit, { record = record, inventory = t.bare, keys = keys })
    assert(status == 'none', 'census ' .. status)
    for id in pairs(keys) do
        assert(found[id], 'missing work')
    end
    assert(t.sites[1].id == t.west and t.sites[3].id == t.east, 'changed neighbour')
    ends(t, phase)
    equal(t.bare, field)
    for i = 1, 4 do
        assert(positions[i], 'missing socket')
    end
    for id in pairs(field) do
        t.used[id] = true
    end
    equal(t.caps, caps)
    t.caps = caps
    if t.field then
        equal(t.field, field)
        equal(field, t.field)
    elseif freeze then
        t.field = field
    end
    companies(t.a, function()
        error('early purchase')
    end)
    return t.check(phase)
end
return { runtime = runtime, direct = direct, gap = gap, trace = trace, census = census, sockets = sockets }
