-- V2_TEST only. One set per radius; retain no handles or readings across phases.

local function coordinate(n)
    return type(n) == 'number' and n >= -20000 and n <= 20000
end

local function identity(ref)
    if ref and PGGame.Is_Object_Valid(ref) == true then
        -- SetupPGGlobals reserves 32767 as the invalid object ID.
        local id = PGGame.Get_Object_ID(ref)
        if type(id) == 'number' and id > 0 and id ~= 32767 and id < 2 ^ 31 and id == math.floor(id) then
            return id
        end
    end
end

-- Only these exact building types support the trench getters. A novel firing
-- variant must not look like a clean patch of ground.
local function type_name(ref)
    local name = PGGame.Get_Object_Type_Name(ref)
    assert(type(name) == 'string' and #name <= 128 and name:match('^[%w_][%w_ %-]*$'), 'type')
    return name:upper()
end

local function kind(ref)
    local name = type_name(ref)
    if not name:match('^FIRING_TRENCH') then
        return
    end
    local class = PGGame.Get_Object_Classification(ref)
    assert(type(class) == 'string' and class:upper() == 'BUILDING', 'class')
    local suffix = name:match('_(0[1-5])$') or ''
    local base = name:gsub('_0[1-5]$', '')
    if base == 'FIRING_TRENCH_BASIC' then
        return 'B' .. suffix
    end
    assert(base == 'FIRING_TRENCH_ADVANCED', 'variant')
    return 'A' .. suffix
end

local function faction(player)
    local side = PGGame.Get_Player_Faction(player)
    if side == 'Faction1' then
        return 'F1'
    elseif side == 'Faction2' then
        return 'F2'
    end
    return '?'
end

local function owner(ref, strict, reverse)
    local player = PGGame.Get_Object_Owner_Player(ref)
    local id = identity(player)
    if not id then
        return '?'
    end
    local side = faction(player)
    if strict then
        local a, b = MapData.SideAInfo, MapData.SideBInfo
        if reverse then
            a, b = b, a
        end
        local team = side == 'F1' and a or b
        if team.PlayerRef ~= player or identity(team.PlayerRef) ~= id then
            return '?'
        end
    end
    return side
end

local function count(ref, player, limit)
    local ok, n = pcall(PGGame.Get_Trench_Occupation, ref, player)
    if ok and type(n) == 'number' and n >= 0 and n <= limit and n == math.floor(n) then
        return n == 0 and '0' or tostring(n)
    end
    return '?'
end

local function occupation(ref)
    local a, b = MapData.SideAInfo.PlayerRef, MapData.SideBInfo.PlayerRef
    local first, second = identity(a), identity(b)
    if not first or not second or first == second or a == b then
        return '?/?'
    end
    local left, right = faction(a), faction(b)
    if left == 'F2' and right == 'F1' then
        a, b = b, a
    elseif left ~= 'F1' or right ~= 'F2' then
        return '?/?'
    end
    local limit = PGGame.Get_Trench_Max_Occupation(ref)
    if limit ~= 1 and limit ~= 2 then
        return '?/?'
    end
    return count(ref, a, limit) .. '/' .. count(ref, b, limit)
end

local function flag(ref, name)
    local ok, value = pcall(PGGame.Is_Object_In_State, ref, name)
    if ok and type(value) == 'boolean' then
        return value and '1' or '0'
    end
    return '?'
end

local function facing(ref)
    local ok, angle = pcall(PGGame.Get_Object_Facing, ref)
    if ok and type(angle) == 'number' and angle >= -360 and angle <= 360 then
        return tostring(math.floor(angle + 0.5)), angle
    end
    return '?'
end

local function states(ref)
    return flag(ref, 'Dead') .. flag(ref, 'Damaged') .. flag(ref, 'CanGarrison')
end

local function describe(ref, centre, visit)
    local known, side = pcall(owner, ref, visit ~= nil)
    local measured, amounts = pcall(occupation, ref)
    local bits = states(ref)
    local degree, angle = facing(ref)
    local tier, companies = known and side or '?', measured and amounts or '?/?'
    local text = table.concat({ centre, '@' .. degree, tier, bits, companies }, ' ')
    if visit then
        local id = assert(identity(ref), 'stale')
        visit(ref, id, {
            tag = kind(ref),
            x = PGGame.Get_Object_X(ref),
            y = PGGame.Get_Object_Y(ref),
            degree = tonumber(degree),
            angle = angle,
            flags = bits,
            owner = tier,
            companies = companies,
        })
    end
    return text
end

local function position(ref, x, y, radius)
    local tag = kind(ref)
    if tag then
        local u, v = PGGame.Get_Object_X(ref), PGGame.Get_Object_Y(ref)
        assert(coordinate(u) and coordinate(v), 'centre')
        -- Dig searches the whole opening strip (both lateral sectors and home).
        if radius and (u - x) ^ 2 + (v - y) ^ 2 <= radius ^ 2 or not radius and v >= x and v < y then
            return string.format('%s %d,%d', tag, math.floor(u + 0.5), math.floor(v + 0.5))
        end
    end
end

local function result(commands, matches, witness, centre, visit)
    if commands then
        if next(commands) then
            return '?hq'
        end
        visit = nil -- the layout visitor already saw the full census
    end
    if matches == 0 then
        return 'none'
    elseif matches > 1 then
        return 'multi'
    end
    return describe(witness, centre, visit)
end

-- Never expose a handle to the layout visitor. Callers must check the final
-- result too (both positive controls, no duplicates, no partial reads).
local spurs = { TRENCH_SPUR_MG_GERMAN = 'M', TRENCH_SPUR_MORTAR_GERMAN = 'T' }
local function roster(ref, command, verdun)
    if command then
        return 'H'
    end
    local name = type_name(ref)
    if name:match('^COMMUNICATION_TRENCH') then
        local variant = name:match('^COMMUNICATION_TRENCH_TRIANGLE_TEST_(0[1-5])$')
        assert(variant or name == 'COMMUNICATION_TRENCH_TRIANGLE_TEST', 'communication variant')
        return 'C' .. (variant or '')
    end
    if name == 'TRENCH_SPUR_OBS_BALLOON_CP' or verdun and name == 'TRENCH_SPUR_OBS_BALLOON_ALLIES' then
        return 'O'
    end
    if name:match('^TRENCH_SPUR_') then
        local base = name:gsub('_0[1-5]$', '')
        local tag = spurs[base]
        if verdun then
            tag = tag or ({ TRENCH_SPUR_MG_VICKERS = 'M', TRENCH_SPUR_MORTAR_STOKES = 'T' })[base]
        end
        return assert(tag, 'spur variant') .. (name:match('_(0[1-5])$') or '')
    end
    return kind(ref)
end

local function building(ref, id, visit, command, report)
    local x, y = PGGame.Get_Object_X(ref), PGGame.Get_Object_Y(ref)
    assert(coordinate(x) and coordinate(y), 'unknown building position')
    if report then
        local tag
        local reverse = type(report) == 'table' and report.verdun
        if type(report) == 'table' then
            -- The receiving line is identified by its own placement handles.
            -- Read foreign defences by name and side, not by trench getters.
            if report.inventory and not command and not report.keys[id] then
                local name = type_name(ref)
                local side
                if not report.inventory[id] and not name:match('^TRENCH_CONNECTOR_') then
                    side = owner(ref, true, reverse)
                end
                return visit(id, name, x, y, command, side)
            end
            tag = roster(ref, command, report.verdun)
            if not tag and report.external and not report.external[id] then
                local name = type_name(ref)
                if not name:match('^TRENCH_CONNECTOR_') then
                    return visit(id, name, x, y, command, owner(ref, true, reverse))
                end
            end
            report = report.record
        else
            tag = kind(ref)
        end
        if tag then
            local _, angle = facing(ref)
            report(id, tag, x, y, angle, owner(ref, true, reverse), states(ref))
        end
    end
    visit(id, type_name(ref), x, y, command)
end

local function inventory_mode(report)
    return type(report) == 'table' and report.inventory
end

local function inspect(set, x, y, radius, commands, visit, report)
    local seen, refs, size, matches = {}, {}, 0, 0
    local witness, centre
    local inventory = inventory_mode(report)
    local limit = commands and 512 or 128
    for ref in PGGame.ObjectSet_Values(set) do
        size = size + 1
        if size > limit then
            return '?cap'
        end
        local id = identity(ref)
        if not id or seen[id] or refs[ref] then
            return id and '?dup' or '?id'
        end
        seen[id], refs[ref] = true, true
        if commands then
            if visit then
                building(ref, id, visit, commands[id], report)
            end
            commands[id] = nil
        end
        -- Inventory uses the visitor for every building, never the optional
        -- firing-trench search (which only recognises the stock variants).
        if not inventory then
            local ok, found = pcall(position, ref, x, y, radius)
            if not ok then
                return '?pos'
            end
            if found then
                matches = matches + 1
                witness, centre = ref, found
            end
        end
    end
    return result(commands, matches, witness, centre, visit)
end

local function sample(x, y, radius, visit, socket)
    local set = PGGame.Create_ObjectSet()
    if not set or PGGame.Collect_Objects_In_Range_Of_Point(set, x, y, radius) ~= nil then
        return '?set'
    end
    if socket then
        -- A deleted joint can truncate the global Building set in a sale
        -- callback. Require a positive local witness; never infer an empty slot.
        local found, size = nil, 0
        for ref in PGGame.ObjectSet_Values(set) do
            size = size + 1
            assert(size <= 128, 'socket overflow')
            local id = assert(identity(ref), 'socket ID')
            if assert(PGGame.Get_Object_Classification(ref), 'socket class'):upper() == 'BUILDING' then
                local u, v = PGGame.Get_Object_X(ref), PGGame.Get_Object_Y(ref)
                assert(u and v and coordinate(u) and coordinate(v), 'socket position')
                if (u - x) ^ 2 + (v - y) ^ 2 <= radius ^ 2 then
                    assert(not found and u == x and v == y, 'duplicate or moved socket')
                    found = true
                    visit(id, type_name(ref), u, v)
                end
            end
        end
        return found and 'socket' or 'none'
    end
    return inspect(set, x, y, radius, nil, visit)
end

-- Player dig control: search every returned building, not a chosen position or owner.
-- Require both named command trenches in the same snapshot as positive controls.
local function census(low, high, visit, report)
    local left = identity(PGGame.Get_Object_By_Name('PLAYER_COMMAND_TRENCH'))
    local right = identity(PGGame.Get_Object_By_Name('GERMAN_COMMAND_TRNCH'))
    if not left or not right or left == right then
        return '?hq'
    end
    local set = PGGame.Create_ObjectSet()
    if not set or PGGame.Collect_Objects_By_Classification(set, 'Building') ~= nil then
        return '?set'
    end
    return inspect(set, low, high, nil, { [left] = 'P', [right] = 'G' }, visit, report)
end

local function full(x, y, visit, report)
    local ok, row = pcall(census, x, y, visit, report)
    if not ok and inventory_mode(report) and type(row) == 'string' then
        return '?api ' .. row:sub(-64)
    end
    return ok and row or '?api'
end

local function scan(x, y, radius, visit, socket)
    local ok, row = pcall(sample, x, y, radius, visit, socket)
    return ok and row or '?api'
end

return function(x, y, dig, visit, report, fresh)
    -- P108q: a dead end-cap can truncate the Building set inside the create
    -- callback. Read that callback's own return value, never a retained handle.
    if fresh == 'G' then
        return PGGame.Get_Object_By_Name('GERMAN_COMMAND_TRNCH')
    end
    if fresh then
        local id = assert(identity(fresh), 'stale placement')
        if type(report) == 'table' then
            local command = fresh == PGGame.Get_Object_By_Name('PLAYER_COMMAND_TRENCH') and 'P' or nil
            if not command and fresh == PGGame.Get_Object_By_Name('GERMAN_COMMAND_TRNCH') then
                command = 'G'
            end
            return building(fresh, id, visit, command, report)
        end
        local tag = assert(kind(fresh), 'not a firing trench')
        local u, v = PGGame.Get_Object_X(fresh), PGGame.Get_Object_Y(fresh)
        assert(coordinate(u) and coordinate(v), 'unknown building position')
        local _, angle = facing(fresh)
        return report(id, tag, u, v, angle, owner(fresh, true), states(fresh))
    end
    if not coordinate(x) or not coordinate(y) then
        return '?'
    end
    if dig then
        if x >= y then
            return '?'
        end
        return full(x, y, visit, report)
    end
    if visit then
        -- The capture rule needs only the exact site. A wide query can overflow
        -- on nearby infantry; never infer anything about the surrounding sector.
        return scan(x, y, 80, visit, report == 'socket')
    end
    local row = scan(x, y, 1000)
    if row:sub(1, 1) ~= '?' then
        return row
    end
    -- Keep the first failure visible. A smaller independent query cannot
    -- clear the original radius or establish uniqueness outside its own disc.
    local narrow = scan(x, y, 80)
    return row .. '/' .. narrow
end
