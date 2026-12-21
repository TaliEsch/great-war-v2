-- Read the actual attachment grid. Never pass native objects or this VM's IDs to
-- placement on a later field. Outboard branches are evidence, not permission to turn.
return function(phase, runtime, sites)
    local ids, readings = {}, {}
    local function emit(text)
        assert(V2Engine.Log('INFO', 'Line ' .. phase .. ' ' .. text) == true, 'missing attachment receipt')
    end
    for i, site in ipairs(sites) do
        local id = site.id
        ids[i] = id
        local points, why = V2Engine.Get_Trench_Links(id)
        if not points or why then
            emit('unreadable ' .. id)
            error('no links')
        end
        readings[i] = points
        for _, point in ipairs(points) do
            local contacts = {}
            for j, other in ipairs(point.links) do
                contacts[j] = other.id .. ':' .. other.point
            end
            emit(id .. ':' .. point.point .. '>' .. table.concat(contacts, ','))
        end
    end
    local key, outside = runtime.modules[1].rule.joints(ids, readings, runtime.util)
    emit('joins ' .. key .. ' outside=' .. #outside)
    return key, table.concat(outside, ',')
end
