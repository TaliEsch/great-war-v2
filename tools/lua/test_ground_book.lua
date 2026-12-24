-- No strategic result is inferred from the order, age or battle count.
-- Count plain payload, not game serializer overhead. Synthetic centres here
-- test storage, not physical placement on an actual battlefield.
local function bytes(item)
    if type(item) ~= 'table' then
        return type(item) == 'string' and #item or 8
    end
    local total = 0
    for key, value in pairs(item) do
        total = total + bytes(key) + bytes(value)
    end
    return total
end

local function capacity(confirm, book, env, transport)
    local session = book.open(env)
    local ticket = 'DF_31_1'
    local function record(region, level)
        local box = transport.mailbox()
        box.values['df.in'] = ticket
        local field = transport.deliver(env, box, region, 17, 3, 192, level)
        local function report(key)
            return env.carry.decode(box.values[key], ticket, field, env.rt.util)
        end
        session.record(field, { opening = report('df.begin'), report = report('df.end') })
    end
    for region, route in pairs(env.depthData.routes) do
        for depth in pairs(route.sites) do
            record(region, depth)
        end
    end
    local saved = session.save()
    local size, maximum = bytes(saved), 0
    for _, entry in pairs(saved.fields) do
        maximum = math.max(maximum, bytes(entry))
    end
    local restored = book.open(env, saved)
    confirm(saved.serial == 5 and maximum <= 16384 and bytes(restored.save()) == size)
    confirm(size <= 60 * 1024 and maximum < 12 * 1024)
    saved.fields['32:2'].rows[4] = string.rep('x', 254)
    local partial = book.open(env, saved)
    confirm(partial.visit(32, 2).report.count == 191 and partial.visit(19, 2).report.count == 192)
    confirm(partial.save().fields['32:2'].count == 191)
end

local function refusals(confirm, env, book, run, other)
    for _, bad in ipairs({ false, 1, {}, { version = 1, serial = -1, fields = {} } }) do
        confirm(not pcall(book.open, env, bad))
    end
    local session = book.open(env)
    confirm(not session.latest(32) and not session.latest(999))
    for _, key in ipairs({ 'ordinary', 'defender', 'homeY', 'maximum', 'instance' }) do
        local field = env.rt.util.copy(run.here)
        field[key] = false
        confirm(not pcall(session.record, field, run.first))
    end
    session.record(run.here, run.first)
    session.record(other.here, other.first)
    local saved = session.save()
    saved.fields['32:1'].rows[1] = 'damaged HQ'
    local cold = book.open(env, saved)
    confirm(not cold.latest(32) and cold.latest(19) == 2)
end

return function(confirm, fixture, source, observed, transport)
    local carry, base, rt, lib = fixture.mechanic('carry', source)
    local notes = {}
    local env = {
        carry = carry,
        carryData = base,
        rt = rt,
        frontier = lib('Frontier'),
        depth = lib('Mechanics/depth'),
        depthData = lib('Mechanics/depthData'),
        log = function(line)
            notes[#notes + 1] = line
        end,
    }
    local book = lib('V2_Front_GroundBook')
    capacity(confirm, book, env, transport)
    dofile('tools/lua/test_ground_paths.lua')(env, book)
    local session = book.open(env)
    local _, north = observed(fixture, source, 32, 1, 'preTurn')
    local _, south = observed(fixture, source, 19, 2, 'dead')
    refusals(confirm, env, book, north, south)
    session.record(north.here, north.first)
    session.record(south.here, south.first)
    session.record(north.there, north.second)
    session.record(south.there, south.second)
    local _, deep = observed(fixture, source, 32, 2, 'upgrade')
    session.record(deep.there, deep.second)
    local saved = session.save()
    confirm(saved.serial == 5 and session.latest(19) == 3 and session.latest(32) == 3)
    session = book.open(env, saved)
    local before = session.visit(32, 1)
    confirm(before.serial == 1 and before.report.count == 6)
    local works = carry.census(before.report, before.field, rt.util)
    confirm(works[3].side == 'F2' and not works[3].occupied and works[3].hp == 318.5)
    confirm(works[3].connections == '0:4:1,1:5:0' and works[5].connections == '0:3:1')
    before.report.rows[3] = 'changed'
    confirm(session.visit(32, 1).report.rows[3] ~= 'changed')
    saved.fields['32:1'].rows[3] = saved.fields['32:1'].rows[3]:gsub('318%.5', '319.5')
    saved.fields['19:2'] = saved.fields['32:2']
    session = book.open(env, saved)
    local after = session.visit(32, 1)
    works = carry.census(after.report, after.field, rt.util)
    confirm(#works == 5 and works[3].id == 4 and works[3].connections == '' and works[4].connections == '')
    confirm(not session.visit(19, 2) and session.latest(19) == 3 and session.latest(32) == 3)
    confirm(table.concat(notes, '\n'):match('Ground partial 32:1 omit row 3'))
    local cold = book.open(env, session.save())
    confirm(cold.visit(32, 1).report.count == 5)
    cold.record(north.there, north.second)
    cold.record(north.there, north.second)
    confirm(cold.latest(32) == 2 and cold.visit(32, 2).serial == 7 and cold.visit(32, 3).serial == 5)
    confirm(cold.visit(19, 3).serial == 4 and cold.visit(32, 1).serial == 1)
end
