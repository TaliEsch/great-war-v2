-- V2_TEST only. One set per radius; retain no handles or readings across phases.

local function coordinate(n)
    return type(n) == 'number' and n >= -20000 and n <= 20000
end

local function identity(ref)
    if ref and PGGame.Is_Object_Valid(ref) == true then
        local id = PGGame.Get_Object_ID(ref)
        if type(id) == 'number' and id > 0 and id < 2 ^ 53 and id == math.floor(id) then
            return id
        end
    end
end

-- Only these exact building types support the trench getters. A novel firing
-- variant must not look like a clean patch of ground.
local function kind(ref)
    local name = PGGame.Get_Object_Type_Name(ref)
    assert(type(name) == 'string' and #name <= 128 and name:match('^[%w_][%w_ %-]*$'), 'type')
    name = name:upper()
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

local function owner(ref)
    local player = PGGame.Get_Object_Owner_Player(ref)
    return player and identity(player) and faction(player) or '?'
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
        return tostring(math.floor(angle + 0.5))
    end
    return '?'
end

local function describe(ref, centre)
    local known, side = pcall(owner, ref)
    local measured, amounts = pcall(occupation, ref)
    local bits = flag(ref, 'Dead') .. flag(ref, 'Damaged') .. flag(ref, 'CanGarrison')
    return table.concat(
        { centre, '@' .. facing(ref), known and side or '?', bits, measured and amounts or '?/?' },
        ' '
    )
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

local function result(commands, matches, witness, centre)
    if commands and next(commands) then
        return '?hq'
    end
    if matches == 0 then
        return 'none'
    elseif matches > 1 then
        return 'multi'
    end
    return describe(witness, centre)
end

local function inspect(set, x, y, radius, commands)
    local seen, refs, size, matches = {}, {}, 0, 0
    local witness, centre
    for ref in PGGame.ObjectSet_Values(set) do
        size = size + 1
        if size > (commands and 512 or 128) then
            return '?cap'
        end
        local id = identity(ref)
        if not id or seen[id] or refs[ref] then
            return id and '?dup' or '?id'
        end
        seen[id], refs[ref] = true, true
        if commands then
            commands[id] = nil
        end
        local ok, found = pcall(position, ref, x, y, radius)
        if not ok then
            return '?pos'
        end
        if found then
            matches = matches + 1
            witness, centre = ref, found
        end
    end
    return result(commands, matches, witness, centre)
end

local function sample(x, y, radius)
    local set = PGGame.Create_ObjectSet()
    if not set or PGGame.Collect_Objects_In_Range_Of_Point(set, x, y, radius) ~= nil then
        return '?set'
    end
    return inspect(set, x, y, radius)
end

-- Player dig control: search every returned building, not a chosen position or owner.
-- Require both named command trenches in the same snapshot as positive controls.
local function census(low, high)
    local left = identity(PGGame.Get_Object_By_Name('PLAYER_COMMAND_TRENCH'))
    local right = identity(PGGame.Get_Object_By_Name('GERMAN_COMMAND_TRNCH'))
    if not left or not right or left == right then
        return '?hq'
    end
    local set = PGGame.Create_ObjectSet()
    if not set or PGGame.Collect_Objects_By_Classification(set, 'Building') ~= nil then
        return '?set'
    end
    return inspect(set, low, high, nil, { [left] = true, [right] = true })
end

local function scan(x, y, radius)
    local ok, row = pcall(sample, x, y, radius)
    return ok and row or '?api'
end

return function(x, y, dig)
    if not coordinate(x) or not coordinate(y) then
        return '?'
    end
    if dig then
        if x >= y then
            return '?'
        end
        local ok, row = pcall(census, x, y)
        return ok and row or '?api'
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
