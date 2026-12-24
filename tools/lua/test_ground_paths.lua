-- Use real tactical reports and deliberately unrelated native battle counts.
-- Each side's firing trench has a wound identifying this particular close.
local function field(env, region, depth, previous)
    local map = assert(env.depth.field(env.depthData, region, depth, 16, previous))
    return env.carry.battle(env.carryData, map, 16, previous, env.rt.util)
end

local function fight(env, e)
    local marker = assert(e.marker, 'tactical marker')
    local site = field(env, e.region, e.depth, e.side == 'F1' and 4 or 0)
    local function roster(last)
        local row = env.carry.row
        local firing = last and '011' or '001'
        local hp = last and 700 + marker or 800
        return {
            region = site.region,
            depth = site.depth,
            age = site.age,
            previous = site.previous,
            instance = site.instance,
            count = 4,
            rows = {
                row(1, 'H', 'F1', '001', false, site.homeX, site.homeY, 90, 2000, 2000) .. '#',
                row(2, 'H', 'F2', '001', false, site.awayX, site.awayY, 90, 2000, 2000) .. '#',
                row(3, 'B', 'F1', firing, false, 100, -10000, 270, hp, 800) .. '#',
                row(4, 'B03', 'F2', firing, false, 200, 10000, 90, hp, 800) .. '#',
            },
        }
    end
    return site, { opening = roster(false), report = roster(true) }
end

local function snapshot(cold)
    local values = {}
    for _, id in ipairs({ 19, 32 }) do
        local row = { last = cold.latest(id) }
        for d = 1, 3 do
            local entry = cold.visit(id, d)
            if entry then
                local hp = assert(entry.report.rows[3]:match('|(7%d%d)|800#$'))
                assert(entry.report.rows[4]:match('|' .. hp .. '|800#$'))
                row[d] = tonumber(hp) - 700
            end
        end
        values[id] = row
    end
    return values
end

-- The history API takes no player seat, auto outcome or map-choice input.
-- Identical saved parent and tactical inputs share the same cold transition.
local function transitions(env, book)
    local root = { save = book.open(env).save() }
    return function(parent, event)
        parent = parent or root
        local key = event.auto and 'auto'
            or table.concat({ event.region, event.depth, event.marker, event.side }, ':')
        if not parent[key] then
            local active = book.open(env, parent.save)
            if not event.auto then
                active.record(fight(env, event))
            end
            local save = active.save()
            local cold = book.open(env, save)
            parent[key] = { save = save, values = snapshot(cold) }
        end
        local nextSave = parent[key]
        return nextSave, nextSave.values
    end
end

return function(fixture, source, drive)
    local carry, base, rt, lib = fixture.mechanic('carry', source)
    local depthData = lib('Mechanics/depthData')
    -- Unmapped in the shipping pair. Mirror one extra command overlap only
    -- in this synthetic data so both regions exercise all three depths.
    local data = rt.util.copy(depthData)
    data.routes[19].sites[1] = 'approach'
    data.sites.approach = {
        instance = 'SYNTHETIC_APPROACH',
        title = 'Approach',
        homeX = 6740,
        homeY = -9980,
        awayX = 3000,
        awayY = 12420,
    }
    local env = {
        carry = carry,
        carryData = base,
        rt = rt,
        frontier = lib('Frontier'),
        depth = lib('Mechanics/depth'),
        depthData = data,
        log = function(why)
            error(why)
        end,
    }
    drive(transitions(env, lib('V2_Front_GroundBook')))
end
