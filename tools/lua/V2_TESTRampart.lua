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
    w.row = row
    t.log(row)
    local state = w.hp == 800 and '001' or '011'
    assert(row == rule.row(w.id, w.tag, 'F1', state, false, w.u, w.v, w.angle, w.hp, 800), 'changed work')
end
local function read(t, w, ref)
    local fresh = ref ~= nil
    ref = ref or PGGame.Get_Object_By_ID(w.id)
    assert(ref and PGGame.Is_Object_Valid(ref), 'missing direct work')
    local function record(id, tag, x, y, ...)
        if fresh then
            -- One engine snap per creation, always against the request, never the last snap.
            assert(math.abs(x - w.x) <= 0.04 and math.abs(y - t.y) <= 0.04, 'placement offset')
            w.u, w.v = x, y
        end
        work(t, w, id, tag, x, y, ...)
    end
    t.read(nil, nil, false, nil, record, ref)
end
local function direct(t, phase, fresh)
    for _, w in ipairs(t.sites) do
        if w.id then
            t.observe(read, w, fresh and w == fresh.site and fresh.ref or nil)
        end
    end
    if not t.pending then
        t.observe(ends, phase)
    end
end
local function gap(t)
    local seen = {}
    for _, i in ipairs({ 1, 3 }) do
        local w = t.sites[i]
        read(t, w)
        assert(links('roster', runtime, { w }) == '#', 'still attached')
        local point = t.inner[i == 1 and 2 or 3]
        local function loose(id, name, x, y)
            t.log('gap ' .. item(id, name, x, y))
            assert(name:match('^TRENCH_CONNECTOR_01_0[1-5]$') and not seen[id], 'not a loose end')
            seen[id], t.used[id] = true, true
        end
        assert(t.read(point.x, point.y, false, loose, 'socket') == 'socket', 'missing loose end')
    end
end
-- One observation at or after +10 after a failed order.
local function trace(t)
    local function visit(id, name, x, y, role)
        if y < 0 and name:find('TRENCH') then
            t.log('stopped ' .. item(id, name, x, y, role))
        end
    end
    local status =
        t.read(-20000, 20000, true, visit, { record = function() end, inventory = t.bare, keys = {} })
    t.log('stopped scan ' .. status)
    -- Do not query a sold X, even for diagnostics.
    if t.vacant then
        for _, i in ipairs({ 1, 3 }) do
            local ok, points = pcall(links, 'roster', runtime, { t.sites[i] })
            t.log('flank ' .. t.sites[i].id .. ' ' .. (ok and points or 'unreadable'))
        end
    else
        links('stopped', runtime, t.sites)
    end
end
local function verify(t, rows, kind)
    for id, row in pairs(rows) do
        local ref = PGGame.Get_Object_By_ID(id)
        assert(
            ref and PGGame.Is_Object_Valid(ref) and PGGame.Get_Object_ID(ref) == id,
            'lost ' .. kind .. ' ' .. id
        )
        local actual = item(
            id,
            PGGame.Get_Object_Type_Name(ref):upper(),
            PGGame.Get_Object_X(ref),
            PGGame.Get_Object_Y(ref)
        )
        t.log(kind .. ' ' .. actual)
        assert(actual == row, kind .. ' moved ' .. actual)
    end
end
-- A same-tick global Building scan could truncate at a deleted French object.
-- Compare the German player's own set instead, plus known neutral northern ends.
local function north(t)
    local set = assert(PGGame.Create_ObjectSet(), 'missing enemy set')
    PGGame.Collect_Player_Objects(set, t.b)
    local buildings = {}
    for ref in PGGame.ObjectSet_Values(set) do
        local class = PGGame.Get_Object_Classification(ref)
        if type(class) == 'string' and class:upper() == 'BUILDING' then
            local id = PGGame.Get_Object_ID(ref)
            assert(id and not buildings[id] and PGGame.Is_Object_Valid(ref), 'enemy ID')
            local name = PGGame.Get_Object_Type_Name(ref):upper()
            if not t.bare[id] and not name:match('^TRENCH_CONNECTOR_') then
                buildings[id] = item(id, name, PGGame.Get_Object_X(ref), PGGame.Get_Object_Y(ref))
            end
        end
    end
    equal(t.north, buildings)
    equal(buildings, t.north)
    verify(t, t.ends, 'north')
end
local function sockets(t)
    verify(t, t.caps, 'socket')
    if t.locked then
        north(t)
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
local function socket(t, positions, caps, id, row, x, y)
    local slot = locate(t, x, y)
    assert(not positions[slot], 'duplicate socket')
    positions[slot] = true
    if slot == 1 or slot == 4 then
        caps[id] = row
    else
        -- P201a: sale swaps shared joints for loose ends, not in place
        -- updates of the same IDs. Pin both coordinates to the first census.
        local point = t.inner[slot] or { x = x, y = y }
        assert(point.x == x and point.y == y, 'moved joint')
        t.inner[slot] = point
    end
end
local function missing(rows, seen)
    for id in pairs(rows) do
        if not seen[id] then
            return id
        end
    end
end
local function incomplete(t, keys, found, field, positions)
    return missing(keys, found)
        or missing(t.bare, field)
        or missing(t.caps, field)
        or not (positions[1] and positions[2] and positions[3] and positions[4])
end
local function survey(t, phase)
    t.north, t.ends = {}, {}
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
                if t.campaign then
                    if not connector then
                        assert(t.inherited[id] and side == 'F1', 'foreign work')
                        return
                    end
                    if math.abs(y - t.y) > 1 or math.abs(x - t.sites[2].x) > 2881 then
                        caps[id] = row
                        return
                    end
                end
                assert(connector, 'extra southern work')
                socket(t, positions, caps, id, row, x, y)
            else
                assert(connector or side == 'F2', 'unknown northern work')
                local entries = connector and t.ends or t.north
                entries[id] = row
            end
            if phase ~= 'watch' then
                t.log(phase .. ' ' .. row)
            end
        end
    end
    local status = t.read(-20000, 20000, true, visit, { record = record, inventory = t.bare, keys = keys })
    if
        phase == 'paid settled'
        and (status == '?hq' or status == 'none' and incomplete(t, keys, found, field, positions))
    then
        t.short = true
        return
    end
    assert(status == 'none', 'census ' .. status)
    for id in pairs(keys) do
        assert(found[id], 'missing work')
    end
    assert(t.sites[1].id == t.west and t.sites[3].id == t.east, 'changed neighbour')
    equal(t.bare, field)
    assert(positions[1] and positions[4], 'missing outer socket')
    assert(positions[2] and positions[3], 'missing joint')
    ends(t, phase)
    for id in pairs(field) do
        t.used[id] = true
    end
    if next(t.caps) then
        equal(caps, t.caps)
    end
    equal(t.caps, caps)
    t.caps = caps
    companies(t.a, function()
        error('early purchase')
    end)
end
local function census(t, phase)
    t.short = false
    t.observe(survey, phase)
    local funds, player = t.check(phase)
    if not t.short then
        return funds, player
    end
end
local function all(keys, describe, before)
    local rows = {}
    local observe = require('MapScripts.V2_TESTWork')
    for id, key in pairs(keys) do
        if before[key] then
            local ref = PGGame.Get_Object_By_ID(id)
            assert(ref and PGGame.Is_Object_Valid(ref) and PGGame.Get_Object_ID(ref) == id, 'missing old work')
            local function record(...)
                rows[key] = describe(...)
            end
            observe(nil, nil, false, function() end, { record = record }, ref)
            assert(rows[key], 'lost direct reading')
        end
    end
    return rows
end
return {
    all = all,
    runtime = runtime,
    direct = direct,
    gap = gap,
    trace = trace,
    census = census,
    sockets = sockets,
}
