-- Read the actual attachment grid. Never pass native objects or this VM's IDs to
-- placement on a later field. Outboard branches are evidence, not permission to turn.
return function(phase, runtime, sites)
    local ids, readings = {}, {}
    local function emit(text)
        assert(V2Engine.Log('INFO', 'Line ' .. phase .. ' ' .. text) == true, 'missing attachment receipt')
    end
    local function inspect(i)
        local id = sites[i].id
        ids[i] = id
        local points, why = V2Engine.Get_Trench_Links(id)
        if not points or why then
            local code = type(why) == 'string' and why:match('^(ERR_[A-Z_]+)')
            emit('unreadable ' .. id .. ' ' .. (code and #code <= 32 and code or 'UNKNOWN'))
            if phase == 'roster' then
                emit('rejected ' .. sites[i].row)
            end
            error('no links')
        end
        readings[i] = points
        if phase == 'roster' then
            return
        end
        for _, point in ipairs(points) do
            local contacts = {}
            for j, other in ipairs(point.links) do
                contacts[j] = other.id .. ':' .. other.point
            end
            emit(id .. ':' .. point.point .. '>' .. table.concat(contacts, ','))
        end
    end
    local rule = runtime.modules[1].rule
    if phase == 'roster' then
        local site = sites[1]
        if site.tag == 'O' then
            -- The CP balloon has no ConnectorPoints in the stock definition.
            -- Do not interpret failed reads on any other type as zero ends.
            return rule.ends(site.id, {}, runtime.util, site.tag)
        end
        inspect(1)
        return rule.ends(ids[1], readings[1], runtime.util, site.tag)
    end
    if phase == 'centre' or phase == 'west' then
        inspect(2)
        if phase == 'west' then
            inspect(1)
        end
        local key = rule.partial(ids, readings, runtime.util)
        emit('joins ' .. (key ~= '' and key or 'none') .. ' outside=0')
        return key, ''
    end
    for i = 1, 3 do
        inspect(i)
    end
    local key, outside = rule.joints(ids, readings, runtime.util)
    emit('joins ' .. key .. ' outside=' .. #outside)
    return key, table.concat(outside, ',')
end
