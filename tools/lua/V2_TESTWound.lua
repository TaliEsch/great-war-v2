-- C4 or held field: the selected empty Basic must be undamaged before this single request.
-- 401.5/800 sits strictly between the stock .33 and .66 model thresholds and
-- exposes integer rounding that a half-health demonstration would miss.
local spent, batch = {}, nil
local function authorize(phase, id, hp, plan)
    assert(type(id) == 'number' and id >= 1 and id < 2 ^ 31 and id == math.floor(id) and id ~= 32767, 'bad id')
    assert(not spent[id] and (phase == 'begin' or phase == 'restore'), 'unexpected damage request')
    assert(not next(spent) or batch and plan == batch, 'unexpected batch')
    spent[id], batch = true, plan
    if plan then
        assert(plan[id] == hp and hp > 0 and hp < 800, 'unplanned wound')
        assert(phase == 'restore' or hp == 317.5, 'wrong new wound')
    else
        assert(hp == 401.5, 'wrong control')
    end
end
local function apply(phase, id, hp, occupied)
    assert(V2Engine and V2Engine.Get_Trench_Occupied(id) == occupied, 'unsafe wound')
    local old, full = V2Engine.Get_Object_Health(id)
    assert(old == 800 and full == 800, 'not intact')
    local label = 'C4 ' .. phase .. ' id=' .. id
    assert(V2Engine.Log('INFO', label .. ' 800->' .. string.format('%.17g', hp)) == true, 'missing baseline')
    local ok, reason = V2Engine.Set_Object_Health(id, hp)
    local now, maximum = V2Engine.Get_Object_Health(id)
    local text = ' hp=unknown'
    if type(now) == 'number' and type(maximum) == 'number' then
        text = string.format(' hp=%.17g/%.17g', now, maximum)
    end
    assert(V2Engine.Log('INFO', label .. ' accepted=' .. tostring(ok == true) .. text) == true, 'no readback')
    assert(ok == true and reason == nil and now == hp and maximum == full, 'damage mismatch')
end

-- Only an already restored, measured empty replacement may get a second
-- write. Its receipt binds the original ID, plan and exact fractional HP.
return function(phase, id, hp, plan, paidTurn)
    authorize(phase, id, hp, plan)
    apply(phase, id, hp, false)
    if paidTurn and phase == 'restore' and plan then
        local used = false
        return function(target, damage)
            assert(not used and target == id and damage == hp and plan[id] == hp, 'wrong correction')
            used = true
            apply('manned', id, hp, true)
        end
    end
end
