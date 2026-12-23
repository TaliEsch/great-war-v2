-- Battle Craters. No new save data: take the union again from settled Carry
-- pairs on each visit. IDs match rows *within* one pair, never across battles.
local offsets = {
    V2_THIONVILLE_EXT_SLICE2_ALLIED_1916 = 0,
    V2_THIONVILLE_EXT_SLICE3_ALLIED_1916 = 22400,
}

-- Open verges on the two fields, in Bezonvaux coordinates. The middle two
-- are clear on BOTH sides of the join. Keep the same scatter and bearings
-- through a retreat. Signs reflect the pattern between sites, not visits.
local patches = {
    { -3480, 2160, 1, -1 },
    { 840, 4080, -1, 1 },
    { -3240, 10440, 1, 1 },
    { 2400, 12120, -1, -1 },
    { -9600, 17480, 1, -1 },
    { -5640, 26960, -1, 1 },
}
local scatter = {
    { 'pr_ob_craterMesh_04', -249, -138, 31 },
    { 'pr_ob_craterMesh_06', 26, 93, 158 },
    { 'pr_ob_craterMesh_02', 301, 12, 274 },
}

local function visible(site, shift)
    return math.abs(site[2] - shift) <= 14480
end

local function nearest(work, shift)
    local index, best = nil, 2500 ^ 2
    for i, site in ipairs(patches) do
        local distance = (work.x - site[1]) ^ 2 + (work.rawY + shift - site[2]) ^ 2
        if visible(site, shift) and distance < best then
            best, index = distance, i
        end
    end
    return index
end

local function loss(first, last)
    return first
        and first.tag:match('^[AB]')
        and first.tag == last.tag
        and first.x == last.x
        and first.rawY == last.rawY
        and first.angle == last.angle
        and first.maximum == last.maximum
        and last.hp < first.hp
end

-- These are the only settled packet shapes on the two pilot leaves.
local function origin(cfg, shift)
    if cfg.verdun then
        return cfg.region == 19 and shift == 22400
    end
    return cfg.region == 32 and ((cfg.depth == 2 and shift == 0) or (cfg.depth == 3 and shift == 22400))
end

local function collect(rule, util, pair, region, age, marked)
    local cfg, state = pair.cfg, pair.state
    local shift = assert(offsets[cfg.instance], 'unknown ground')
    assert(origin(cfg, shift), 'wrong route')
    assert(cfg.region == region and cfg.age < age and cfg.shift == 22400, 'wrong battle')
    assert(state.opening and state.report and rule.valid(state, cfg, 0, util), 'unsettled line')
    local before = {}
    for _, work in ipairs(rule.census(state.opening, cfg, util)) do
        before[work.id] = work
    end
    -- The July pilot inflicts this artificial wound AFTER capturing Begin.
    -- Count only additional loss. May (reverse) already records it at Begin.
    if cfg.depth == 3 then
        local _, east = rule.purchases(state.opening, cfg, util)
        before[east.id].hp = 317.5
    end
    for _, work in ipairs(rule.census(state.report, cfg, util)) do
        local index = loss(before[work.id], work) and nearest(work, shift)
        if index then
            marked[index] = true
        end
    end
end

local function clear(game, x, y)
    local set = assert(game.Create_ObjectSet(), 'no survey')
    assert(game.Collect_Objects_In_Range_Of_Point(set, x, y, 1350) == nil, 'survey failed')
    return game.ObjectSet_Values(set)() == nil
end

local function check(game, ref, owner, name, x, y, made)
    assert(ref and game.Is_Object_Valid(ref) == true, 'no crater')
    local id = game.Get_Object_ID(ref)
    assert(id > 0 and id < 2147483648 and id ~= 32767 and id == math.floor(id), 'bad crater ID')
    assert(not made[id] and game.Get_Object_By_ID(id) == ref, 'ambiguous crater')
    made[id] = ref
    assert(
        game.Get_Object_Owner_Player(ref) == owner
            and game.Get_Object_Classification(ref):upper() == 'DECORATION',
        'not neutral scenery'
    )
    assert(game.Get_Object_Type_Name(ref):upper() == name:upper(), 'wrong mesh')
    assert(
        math.abs(game.Get_Object_X(ref) - x) <= 0.04 and math.abs(game.Get_Object_Y(ref) - y) <= 0.04,
        'moved crater'
    )
end

local function scatter_at(host, site, shift, made)
    local game, server = host.game, host.server
    local x, y = site[1], site[2] - shift
    if not clear(game, x, y) then
        return 0
    end
    local owner = assert(game.Get_Environment_Player(), 'no neutral player')
    assert(game.Is_Object_Valid(owner) == true, 'invalid neutral player')
    for _, hole in ipairs(scatter) do
        local u, v = x + site[3] * hole[2], y + site[4] * hole[3]
        assert(host.fresh() == true, 'deployment ended')
        local ref = server.Create_Object(owner, hole[1], u, v, hole[4], false)
        check(game, ref, owner, hole[1], u, v, made)
    end
    return #scatter
end

local function place(host, rule, util, ...)
    local game, server = host.game, host.server
    assert(
        host.fresh() == true and game.Get_Is_Campaign() == true and game.Get_Is_Human_Attacker() == true,
        'wrong mode'
    )
    local shift = assert(offsets[game.Get_Instance_Name():upper()], 'wrong leaf')
    local region, age = server.Get_Current_Defender_Strategic_Region(), server.Get_Current_Front_Age()
    assert(region == 19 or region == 32, 'wrong front')
    assert(
        util.integer(age, 1, 999) and util.integer(server.Get_Current_Front_Battle_Count(), 1, 999),
        'not a return'
    )
    local marked, made, count = {}, {}, 0
    for i = 1, select('#', ...) do
        collect(rule, util, (select(i, ...)), region, age, marked)
    end
    for i, site in ipairs(patches) do
        if marked[i] and visible(site, shift) then
            count = count + scatter_at(host, site, shift, made)
        end
    end
    for id, ref in pairs(made) do
        assert(game.Is_Object_Valid(ref) == true and game.Get_Object_By_ID(id) == ref, 'lost crater')
    end
    return count
end

-- One closure per deployment. Consume before any host calls; even a thrown
-- native call may have placed a prop. Never retry or delete ambiguous scenery.
---@param host {game:table, server:table, fresh:fun():boolean} # original deployment only, not a load
---@param rule table # Carry, from the same runtime as the settled pairs
---@param util V2Util
---@return fun(...:table):boolean,integer|string # {cfg,state} pairs in; hole count or fault out
return function(host, rule, util)
    local used = false
    return function(...)
        if used then
            return false, 'already attempted'
        end
        used = true
        return pcall(place, host, rule, util, ...)
    end
end
