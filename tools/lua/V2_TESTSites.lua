-- Keep the two named command anchors separate from flag types and spawn magnets.
-- All are Building objects in this field. Never sort sides from the camera view.
local flags = {
    CAPTURE_POINT_ALLIED_01 = 'AL1',
    CAPTURE_POINT_ALLIED_02 = 'AL2',
    CAPTURE_POINT_GERMAN_01 = 'DE1',
    CAPTURE_POINT_GERMAN_02 = 'DE2',
}
-- Map 02 is 745 × 838 cells at 40 units each, centred on the origin.
local function point(x, y)
    assert(math.abs(x) <= 14900 and math.abs(y) <= 16760, 'outside field')
    return string.format('%d,%d', math.floor(x + 0.5), math.floor(y + 0.5))
end

local function survey(read)
    local sites, magnets = {}, {}
    local function visit(_, name, x, y, command)
        local label = command or flags[name]
        if label then
            assert(not sites[label] and not (command and flags[name]), 'conflicting site')
            sites[label] = point(x, y)
        elseif name == 'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT' then
            magnets[#magnets + 1] = { x, y, point(x, y) }
        end
    end
    -- Use Work's full, bounded census. Never accept a prefix on failure.
    local result = read(-20000, 20000, true, visit)
    assert(result:sub(1, 1) ~= '?', 'incomplete census')
    table.sort(magnets, function(a, b)
        return a[2] < b[2] or (a[2] == b[2] and a[1] < b[1])
    end)
    return sites, magnets
end

return function(read, bounds)
    local valid, rect = pcall(bounds, 'Map02')
    local ok, sites, magnets = pcall(survey, read)
    local rows = { 'Sites ?', valid and rect or '?' }
    if not ok then
        return rows
    end
    rows[1] = 'Sites M' .. #magnets
    for _, key in ipairs({ 'P', 'G', 'AL1', 'AL2', 'DE1', 'DE2' }) do
        rows[#rows + 1] = key .. ' ' .. (sites[key] or '?')
    end
    -- P103b's opening had ten. A different count invalidates that comparison.
    if #magnets == 10 then
        for i, magnet in ipairs(magnets) do
            rows[#rows + 1] = 'M' .. i .. ' ' .. magnet[3]
        end
    end
    return rows
end
