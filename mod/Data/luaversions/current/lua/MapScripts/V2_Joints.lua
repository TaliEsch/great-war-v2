-- Observe the two ends of one straight Basic, not a route through the network.
-- IDs belong to this tactical snapshot only. No retained handles or player orders.
-- SetupPGGlobals reserves 32767 as the invalid object ID.
local function checked(id)
    assert(
        type(id) == 'number' and id > 0 and id < 2 ^ 31 and id ~= 32767 and id == math.floor(id),
        'invalid id'
    )
    return id
end

local function identity(ref)
    assert(ref and PGGame.Is_Object_Valid(ref) == true, 'invalid trench object')
    return checked(PGGame.Get_Object_ID(ref))
end

-- Use a new set for each query. Compare the two point sets with a third,
-- independent all-points query. An empty union alone is not evidence of isolation.
local function attached(ref, index)
    local set = assert(PGGame.Create_ObjectSet(), 'missing object set')
    local result = PGGame.Collect_Trench_Objects_Connected_To_Point(set, ref, index)
    assert(result == nil, 'unexpected collector response')
    local ids, count = {}, 0
    for other in PGGame.ObjectSet_Values(set) do
        local id = identity(other)
        count = count + 1
        -- Bound a suspect collector to 16 hits per query, well above the six expected here.
        assert(count <= 16 and not ids[id], 'duplicate or excess connection')
        ids[id] = true
    end
    return ids
end

-- The two bits are in native point order, not west/east. Preserve even a
-- self-hit or a double attachment so the caller can reject it explicitly.
---@param id integer
---@return table<integer, string>
return function(id)
    local ref = assert(PGGame.Get_Object_By_ID(checked(id)), 'missing Basic')
    assert(identity(ref) == id, 'lost source')
    local name = PGGame.Get_Object_Type_Name(ref)
    assert(name and name:upper() == 'FIRING_TRENCH_BASIC', 'not a straight Basic')
    local first, second = attached(ref, 0), attached(ref, 1)
    local masks = {}
    for other in pairs(attached(ref, nil)) do
        assert(first[other] or second[other], 'missing endpoint')
        masks[other] = (first[other] and '1' or '0') .. (second[other] and '1' or '0')
        first[other], second[other] = nil, nil
    end
    assert(not next(first) and not next(second), 'incomplete union')
    return masks
end
