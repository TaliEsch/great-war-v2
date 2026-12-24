-- Pure projection from a confirmed tactical pair. This is a list of requests,
-- never a placement permit: native fit and the live landing still need proof.
local frontier = {}

-- 17044257: local half extents 875x250 (fire), 320x240 (communication),
-- 700x40 (command). Include sockets at 960 or 480. The six stock rotations
-- give just two absolute projections. Bracket the last unit of grid rounding:
-- never quietly leave a possible survivor behind, or admit a straddler.
local headings = { [''] = 270, ['01'] = 329, ['02'] = 31, ['03'] = 90, ['04'] = 149, ['05'] = 211 }
local function extent(work)
    local kind = work.tag:sub(1, 1)
    local degrees = kind == 'H' and 90 or headings[work.tag:sub(2)]
    assert(math.abs(work.angle - degrees) < 0.06, 'unknown footprint')
    if degrees == 90 or degrees == 270 then
        if kind == 'C' then
            return 480, 240
        end
        return 960, kind == 'H' and 40 or 250
    end
    if kind == 'C' then
        return 372, 412
    end
    return 666, 879
end

---@param work table
---@param field table
---@param direction integer
---@return boolean
local function shared(work, field, direction)
    local distance = direction * work.rawY
    if distance <= field.shift + field.clearY then
        return false
    end
    local x, y = extent(work)
    local space = distance - field.shift - field.clearY
    if space < y - 2 then
        return false
    end
    assert(space > y + 2, 'uncertain back edge')
    assert(math.abs(work.x) + x + 2 < field.clearX and distance + y + 2 < field.height, 'unsupported landing')
    return true
end

local function neighbour(field, target)
    assert(field.region == target.region and field.defender == target.defender, 'wrong region')
    assert(target.maximum == field.maximum and target.depth == field.depth + 1, 'wrong depth')
    assert(target.instance ~= field.instance and target.ordinary, 'wrong destination')
    assert(target.previous == field.previous + 1 and target.age >= field.age, 'missed battle')
    assert(
        field.clearX == 12540
            and field.clearY == -14480
            and target.clearX == field.clearX
            and target.clearY == field.clearY,
        'wrong strip'
    )
    if field.defender == 'Faction2_Strategic' then
        assert(field.awayX == target.homeX and field.awayY - field.shift == target.homeY, 'wrong home anchor')
        return 'F2', 'F1', 1
    end
    assert(field.homeX == target.awayX and field.homeY + field.shift == target.awayY, 'wrong away anchor')
    return 'F1', 'F2', -1
end

-- A replacement can have a fresh local ID. Only a proved opening site gives
-- its origin. Never infer the old owner from the soldiers present at closing.
---@param first table[]
---@param work table
---@return string?
local function origin(first, work)
    for _, old in ipairs(first) do
        if old.x == work.x and old.rawY == work.rawY then
            return old.side
        end
    end
end

local function current(visit, util)
    local latest = assert(visit.latest, 'missing settlement')
    assert(
        util.integer(latest.seq, 1, 2147483647)
            and latest.seq == visit.battle.seq
            and latest.result == 'battle'
            and type(latest.ticket) == 'string'
            and #latest.ticket <= 32
            and latest.ticket:match('^[%w_]+$')
            and latest.ticket == visit.battle.ticket
            and latest.holder == visit.battle.holder,
        'superseded push'
    )
end

local function partition(carry, field, target, adjacent, last, survivors, first)
    local defender, winner, direction = neighbour(field, target)
    local moved, left, withdrawn, wrecks = {}, {}, {}, {}
    local selected, command, omitted = {}, nil, {}
    for _, work in ipairs(last) do
        if not survivors[work.id] then
            omitted[work.id] = true
            wrecks[#wrecks + 1] = work
        else
            local side = origin(first, work)
            assert(adjacent or not work.tag:match('^R'), 'unmeasured bunker footprint')
            if work.tag:match('^[MTOKLDR]') then
                assert(adjacent or side, 'unknown emplacement origin')
                local list = (adjacent or side == defender) and withdrawn or left
                list[#list + 1] = work
                if list == withdrawn then
                    omitted[work.id] = true
                end
            elseif side ~= winner and shared(work, field, direction) then
                assert(side == defender, 'unknown shared origin')
                selected[work.id] = work.id
                if work.tag == 'H' then
                    command = work.id
                end
                assert(
                    work.rawY - direction * field.shift + direction * field.shift == work.rawY,
                    'lossy projection'
                )
                moved[#moved + 1] = {
                    original = work,
                    final = work,
                    y = work.rawY - direction * field.shift,
                    destroyed = false,
                }
            else
                left[#left + 1] = work
            end
        end
    end
    local sites = carry.boundary(moved, selected, assert(command, 'missing captured command'), nil, omitted)
    return {
        sites = sites,
        order = carry.sequence(sites),
        side = winner,
        selected = selected,
        left = left,
        withdrawn = withdrawn,
        wrecks = wrecks,
    }
end

local function split(carry, field, visit, target, util)
    -- Only two observed deployments establish the player capture. Keep the
    -- legacy settlement controls strict about unmeasured bunker footprints.
    local adjacent = visit.battle.before.instance == field.instance
        and visit.battle.settled.instance == target.instance
    return partition(
        carry,
        field,
        target,
        adjacent,
        carry.departure(visit.pair, field, visit.battle, target, util)
    )
end

-- Strategic has the last field but not the next result. Inspect a possible
-- adjacent cut using today's age as a lower bound, never a settlement.
local function forecast(env, field, pair)
    local function mapped(level, previous)
        local map = assert(env.depth.field(env.depthData, field.region, level))
        return env.carry.battle(env.carryData, map, field.age, previous, env.rt.util)
    end
    local source = mapped(field.depth, field.previous)
    assert(
        field.ordinary == true and field.instance == source.instance and field.defender == source.defender,
        'wrong source'
    )
    local target = mapped(source.depth + 1, source.previous + 1)
    local plan = partition(env.carry, source, target, true, env.carry.survivors(pair, source, env.rt.util))
    local count = #plan.order
    assert(count > 0 and count + 2 <= target.limit, 'no viable crossing')
    return {
        region = target.region,
        depth = target.depth,
        side = plan.side == 'F1' and 'ALLIED' or 'GERMAN',
        previous = target.previous,
        count = count,
    }
end

-- No coordinates or work IDs cross this boundary. Recompute at deployment.
---@param env table
---@param field table
---@param pair table
---@return table?,string?
function frontier.forecast(env, field, pair)
    local ok, result = pcall(forecast, env, field, pair)
    if not ok then
        return nil, tostring(result)
    end
    return result
end

---@param carry table # Injected carry rule, no state.
---@param field table # Ordinary source battle.
---@param visit table
---@param target table # Ordinary destination battle.
---@param util V2Util
---@return table?,string?
function frontier.cross(carry, field, visit, target, util)
    local ok, result = pcall(function()
        current(visit, util)
        return split(carry, field, visit, target, util)
    end)
    if not ok then
        return nil, tostring(result)
    end
    return result
end

-- Reconstruct only the earlier cut, never issue a stale forward order.
---@param carry table
---@param field table
---@param visit table
---@param target table
---@param util V2Util
---@return table?,string?
function frontier.retrace(carry, field, visit, target, util)
    local ok, result = pcall(function()
        local quiet = visit.latest
        assert(quiet.result == 'quiet' and quiet.continuous and quiet.confirmed, 'unproven return')
        assert(quiet.seq > visit.battle.seq and quiet.holder == field.defender, 'not retaken')
        return split(carry, field, visit, target, util)
    end)
    if not ok then
        return nil, tostring(result)
    end
    return result
end
frontier.origin = origin
frontier.shared = shared
return frontier
