-- local totals = dofile('tools/lua/history_paths.lua')(step)
-- step(saved, event) -> newSave, snapshot. saved is nil on the first turn;
-- treat it as immutable (the other branches load that same manual save).
-- event = {region=32 or 19, depth=1..3, side='F1'|'F2' (attacking side),
--          role='attacker'|'defender' (human), auto=boolean, marker=integer or nil for auto}.
-- Save and manually reload. Return snapshot[region] = {last=lastTacticalDepth,
-- [1]=marker1, [2]=marker2, [3]=marker3} read back for BOTH regions. Missing
-- entries are nil. Driver owns movement; no battle count or native callbacks.

-- W/T/L are from the attacker's perspective. Distinct outcomes can select
-- the same next field at a boundary. Count all of them, but load each
-- distinct input prefix just once per scenario. The final outcome has no
-- effect on the callback: it would select the field for battle seven.
local destinations = {
    { 2, 1, 1 },
    { 3, 2, 1 },
    { 3, 3, 2 },
}
local regions = { 32, 19 }
local keys = { 'last', 1, 2, 3 }
local opposite = { F1 = 'F2', F2 = 'F1' }

local function check(snapshot, expected, path)
    for _, id in ipairs(regions) do
        local row = snapshot[id] or {}
        for _, key in ipairs(keys) do
            local actual, want = row[key], expected[id][key]
            if actual ~= want then
                error(
                    string.format(
                        '%s: region %d %s expected %s, got %s',
                        table.concat(path, ' '),
                        id,
                        tostring(key),
                        tostring(want),
                        tostring(actual)
                    )
                )
            end
        end
    end
end

local function region(c, turn)
    return c.split and turn % 2 == 0 and 19 or 32
end

local advance
local function visit(c, saved, turn, weight, auto)
    local even = turn % 2 == 0
    local id = region(c, turn)
    local side = c.switch and even and opposite[c.first] or c.first
    local depth = c.depth[id]
    local role = side == c.human and 'attacker' or 'defender'
    local event = { region = id, depth = depth, side = side, role = role, auto = auto }
    local row = c.expected[id]
    local old, last = row[depth], row.last
    if not auto then
        event.marker = turn
        row[depth], row.last = turn, depth
    end
    c.path[turn] = string.format('%d:D%d:%s:%s:%s', id, depth, side, role, auto and 'auto' or 'fight')
    local nextSave, snapshot = c.step(saved, event)
    if not nextSave or not snapshot then
        error('missing save or snapshot: ' .. table.concat(c.path, ' '))
    end
    check(snapshot, c.expected, c.path)
    local totals = c.totals
    totals.steps = totals.steps + 1
    totals.prefixes = totals.prefixes + weight * 3
    if auto then
        totals.auto = totals.auto + 1
    end
    if turn < 6 then
        advance(c, nextSave, turn, weight)
    end
    c.path[turn] = nil
    row[depth], row.last = old, last
end

function advance(c, saved, turn, weight)
    -- Defer movement until the same front is next visited. On the first
    -- switch, all three outcomes on A lead to B's chosen starting field.
    if c.split and turn == 1 then
        visit(c, saved, 2, weight * 3, false)
        visit(c, saved, 2, weight * 3, true)
        return
    end
    local id = region(c, turn + 1)
    local depth = c.depth[id]
    local choices = destinations[depth]
    for index, target in ipairs(choices) do
        if target ~= choices[index - 1] then
            c.depth[id] = target
            local count = target == choices[index + 1] and weight * 2 or weight
            visit(c, saved, turn + 1, count, false)
            visit(c, saved, turn + 1, count, true)
        end
    end
    c.depth[id] = depth
end

local function scenario(c, switch, split)
    c.switch, c.split = switch, split
    for a = 1, 3 do
        for b = 1, split and 3 or 1 do
            c.depth = { [32] = a, [19] = b }
            visit(c, nil, 1, 1, false)
            visit(c, nil, 1, 1, true)
        end
    end
end

return function(step)
    local totals = { steps = 0, auto = 0, prefixes = 0 }
    local c = { step = step, totals = totals, path = {}, expected = { [32] = {}, [19] = {} } }
    for _, first in ipairs({ 'F1', 'F2' }) do
        c.first = first
        for _, human in ipairs({ first, opposite[first] }) do
            c.human = human
            scenario(c, false, false) -- one attacker
            scenario(c, true, false) -- opposite attackers, same region
            scenario(c, true, true) -- alternating fronts, independent control
        end
    end
    -- 60 starts (two attackers x two humans x (3 + 3 + 3x3 depths)),
    -- each with 6 + 6^2 + ... + 6^6 outcome/auto prefixes.
    assert(
        totals.steps == 247560 and totals.auto == 123780 and totals.prefixes == 3359160,
        'incomplete campaign paths'
    )
    return totals
end
