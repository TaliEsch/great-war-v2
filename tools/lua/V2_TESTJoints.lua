-- One pre-battle snapshot. Do not treat proximity, an exposed socket or a path as an attachment.
-- P118 could not distinguish missing centres from a changed line. Keep the
-- reasons per site, but never use an incomplete census to query a connection.
local function status(previous, tag, angle, owner, flags)
    if previous then
        return 'dup'
    elseif tag ~= 'B' then
        return tag
    elseif owner ~= 'F2' then
        return owner
    elseif flags ~= '001' then
        return flags
    elseif not angle or math.abs(angle - 270) >= 0.5 then
        return 'dir'
    end
    return 'ok'
end

local function layout(read, cfg)
    local buildings, line, checks = {}, {}, {}
    local total, basic = 0, 0
    local function firing(id, tag, x, y, angle, owner, flags)
        total = total + 1
        if tag == 'B' and owner == 'F2' then
            basic = basic + 1
        end
        if math.abs(y - cfg.siteY) > 1 then
            return
        end
        for i, key in ipairs({ 'W', 'X', 'E' }) do
            if math.abs(x - cfg.siteX - (i - 2) * 1920) <= 1 then
                checks[key] = status(checks[key], tag, angle, owner, flags)
                line[key] = id
            end
        end
    end
    local function visit(id, name, x, y)
        buildings[id] =
            { name = name, point = string.format('%d,%d', math.floor(x + 0.5), math.floor(y + 0.5)) }
    end
    local result = read(-20000, 20000, true, visit, firing)
    if result:sub(1, 1) == '?' then
        return nil, nil, { 'D10 Work ' .. result, 'No census' }
    end
    local counts = 'D10 F' .. total .. ' B2 ' .. basic
    local sites = 'W:' .. (checks.W or '-') .. ' X:' .. (checks.X or '-') .. ' E:' .. (checks.E or '-')
    local rows = { counts, sites }
    if checks.W ~= 'ok' or checks.X ~= 'ok' or checks.E ~= 'ok' then
        return nil, nil, rows
    end
    return line, buildings, rows
end

-- Keep the three readings independent. A failed wing must not mask a readable centre.
local function gather(query, line)
    local ends = {}
    for _, key in ipairs({ 'X', 'W', 'E' }) do
        local ok, masks = pcall(query, line[key])
        if ok then
            ends[key] = masks
        end
    end
    return ends
end

local function mask(ends, id)
    if not ends then
        return '??'
    end
    return ends[id] or '00'
end

local function extra(rows, buildings, centre, line)
    local ids = {}
    for id in pairs(centre or {}) do
        if id ~= line.X and id ~= line.W and id ~= line.E then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids)
    rows[1] = 'X links +' .. (centre and tostring(#ids) or '?') .. ' self ' .. mask(centre, line.X)
    if #ids > 4 then
        return -- no prefix in place of the full list
    end
    for i, id in ipairs(ids) do
        local site = buildings[id]
        local tag = site and site.name:match('^COMMUNICATION_TRENCH_TRIANGLE_TEST_(0[1-5])$')
        if site and site.name == 'COMMUNICATION_TRENCH_TRIANGLE_TEST' then
            tag = ''
        end
        rows[#rows + 1] = '+' .. i .. ' #' .. id .. ' X>' .. centre[id]
        rows[#rows + 1] = tag and ('C' .. tag .. ' ' .. site.point) or 'Unknown attachment'
    end
end

local function survey(read, query, cfg)
    local line, buildings, census = layout(read, cfg)
    if not line or not buildings then
        return census
    end
    local ends = gather(query, line)
    local rows = { '', 'X #' .. line.X .. ' ' .. buildings[line.X].point }
    for _, key in ipairs({ 'W', 'E' }) do
        local id = line[key]
        rows[#rows + 1] = key .. ' #' .. id .. ' ' .. buildings[id].point
        rows[#rows + 1] = 'X>'
            .. key
            .. ' '
            .. mask(ends.X, id)
            .. ' '
            .. key
            .. '>X '
            .. mask(ends[key], line.X)
    end
    extra(rows, buildings, ends.X, line)
    rows[#rows + 1], rows[#rows + 2] = census[1], census[2]
    return rows
end

return function(query, cfg)
    return function(read)
        local ok, rows = pcall(survey, read, query, cfg)
        return ok and rows or { 'D10 error', 'Check reader' }
    end
end
