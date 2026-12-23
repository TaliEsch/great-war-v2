-- Dormant deployment bridge. No hooks, saved handles or imports from other mechanics.
---@param runtime V2Runtime
---@param cfg V2CraterData
---@param dest string
---@param facts V2TrenchResult[]
---@return V2CraterState
local function select_sites(runtime, cfg, dest, facts)
    local age = PGServer.Get_Current_Front_Age()
    local battles = PGServer.Get_Current_Front_Battle_Count()
    local integer = runtime.util.integer
    assert(cfg.fronts[PGServer.Get_Current_Defender_Strategic_Region()], 'wrong front')
    assert(integer(age, 1, cfg.limit) and integer(battles, 1, cfg.limit), 'not a return')
    local root = runtime.store.start(runtime, 0)
    local slot = root.slots.craters
    for i in pairs(facts) do
        assert(integer(i, 1, #facts), 'sparse history')
    end
    for i = 1, #facts do
        local event = { kind = 'trench_result', round = 0, dest = dest, count = age, payload = facts[i] }
        runtime.core.dispatch(runtime, root, event)
        assert(not slot.disabled, 'invalid trench result')
    end
    -- Store and Core validated this single-rule slot on startup and after each event.
    local marked = slot.data
    ---@cast marked V2CraterState
    return marked
end

local function clear(x, y, radius)
    local set = assert(PGGame.Create_ObjectSet(), 'no survey')
    assert(PGGame.Collect_Objects_In_Range_Of_Point(set, x, y, radius) == nil, 'survey failed')
    return PGGame.ObjectSet_Values(set)() == nil
end

---@class V2PendingCrater
---@field ref userdata
---@field owner userdata
---@field hole V2CraterHole
---@field x number
---@field y number

---@param util V2Util
---@param made table<integer,V2PendingCrater>
---@param pending V2PendingCrater
local function record(util, made, pending)
    local ref = pending.ref
    assert(PGGame.Is_Object_Valid(ref) == true, 'no crater')
    local id = assert(PGGame.Get_Object_ID(ref), 'missing crater ID')
    -- Native positive signed IDs only; 32767 is the invalid-handle sentinel.
    assert(util.integer(id, 1, 2147483647) and id ~= 32767, 'bad crater ID')
    assert(not made[id] and PGGame.Get_Object_By_ID(id) == ref, 'ambiguous crater')
    made[id] = pending
end

---@param ref userdata
---@param owner userdata
---@param hole V2CraterHole
---@param x number
---@param y number
---@param tolerance number
local function check(ref, owner, hole, x, y, tolerance)
    assert(PGGame.Get_Object_Owner_Player(ref) == owner, 'wrong owner')
    assert(assert(PGGame.Get_Object_Classification(ref), 'no class'):upper() == 'DECORATION', 'not scenery')
    assert(assert(PGGame.Get_Object_Type_Name(ref), 'no type'):upper() == hole.mesh:upper(), 'wrong mesh')
    assert(math.abs(assert(PGGame.Get_Object_X(ref), 'no X') - x) <= tolerance, 'moved X')
    assert(math.abs(assert(PGGame.Get_Object_Y(ref), 'no Y') - y) <= tolerance, 'moved Y')
    assert(math.abs(assert(PGGame.Get_Object_Facing(ref), 'no angle') - hole.angle) <= tolerance, 'turned')
end

---@param runtime V2Runtime
---@param cfg V2CraterData
---@param fresh fun():boolean
---@param site integer[]
---@param shift integer
---@param made table<integer,V2PendingCrater>
---@return integer
local function scatter(runtime, cfg, fresh, site, shift, made)
    local x, y = site[1], site[2] - shift
    if not clear(x, y, cfg.clearance) then
        return 0
    end
    local owner = assert(PGGame.Get_Environment_Player(), 'no neutral player')
    assert(PGGame.Is_Object_Valid(owner) == true, 'invalid neutral player')
    for _, hole in ipairs(cfg.scatter) do
        local u, v = x + site[3] * hole.x, y + site[4] * hole.y
        assert(fresh() == true, 'deployment ended')
        local ref = assert(PGServer.Create_Object(owner, hole.mesh, u, v, hole.angle, false), 'create failed')
        record(runtime.util, made, { ref = ref, owner = owner, hole = hole, x = u, y = v })
    end
    return #cfg.scatter
end

---@param runtime V2Runtime
---@param fresh fun():boolean
---@param facts V2TrenchResult[]
---@return integer|fun():integer
local function place(runtime, fresh, facts)
    assert(fresh() == true and PGGame.Get_Is_Campaign() == true, 'wrong mode')
    local item = runtime.modules[1]
    assert(#runtime.modules == 1 and item.rule.id == 'craters', 'not a crater runtime')
    local cfg = item.data
    ---@cast cfg V2CraterData
    local dest = PGGame.Get_Instance_Name():upper()
    local shift = assert(cfg.offsets[dest], 'wrong leaf')
    local marked = select_sites(runtime, cfg, dest, facts)
    local made, count = {}, 0
    for i, site in ipairs(cfg.patches) do
        if marked[i] then
            count = count + scatter(runtime, cfg, fresh, site, shift, made)
        end
    end
    if count == 0 then
        return 0
    end
    -- P208b: a new decoration can have a valid ID but no pose this tick.
    -- Spend the entire batch before reading it back; never recreate on failure.
    local pending = true
    return function()
        assert(pending, 'already verified')
        pending = false
        assert(fresh() == true and PGGame.Get_Is_Campaign() == true, 'deployment ended')
        assert(PGGame.Get_Instance_Name():upper() == dest, 'field changed')
        local owner = assert(PGGame.Get_Environment_Player(), 'no neutral player')
        assert(PGGame.Is_Object_Valid(owner) == true, 'invalid neutral player')
        for id, site in pairs(made) do
            local ref = assert(PGGame.Get_Object_By_ID(id), 'lost crater')
            assert(ref == site.ref and PGGame.Is_Object_Valid(ref) == true, 'changed crater')
            assert(PGGame.Get_Object_ID(ref) == id and owner == site.owner, 'changed identity')
            check(ref, owner, site.hole, site.x, site.y, cfg.tolerance)
        end
        return count
    end
end

-- One closure per deployment. A thrown native call may have placed scenery.
---@param runtime V2Runtime
---@param fresh fun():boolean # original deployment only, not a load
---@return fun(facts:V2TrenchResult[]):boolean,integer|string|(fun():integer)
return function(runtime, fresh)
    local used = false
    return function(facts)
        if used then
            return false, 'already attempted'
        end
        used = true
        return pcall(place, runtime, fresh, facts)
    end
end
