-- C2 only. Read terrain at the actual centres; never infer a work's side
-- from paint or the paint from a fort's current garrison. Flags from P110.
local references = {
    { 'AL1', -9569, -11572 },
    { 'AL2', 9614, -390 },
    { 'DE1', 2890, 12417 },
    { 'DE2', -4780, -361 },
}

local function mask(x, y)
    local n = PGGame.Get_Terrain_Region_Bits_At_Location(x, y)
    assert(type(n) == 'number' and n >= -(2 ^ 31) and n < 2 ^ 32 and n == math.floor(n), 'invalid mask')
    return n % (2 ^ 32)
end

local function label(bit)
    local name = PGGame.Get_Terrain_Region_Name(bit)
    assert(type(name) == 'string' and #name <= 96 and name:match('^[%w_][%w_ %-]*$'), 'invalid region')
    return name
end

-- Mask zero is an observation too. List names once for every bit in use,
-- including non-capturable regions. The high bit may arrive signed.
return function(works, log)
    local used, masks, labels = {}, {}, {}
    local function point(id, x, y)
        local n = mask(x, y)
        masks[id] = n
        log('mask ' .. id .. ' ' .. string.format('%.0f', n))
        for i = 0, 31 do
            if math.floor(n / 2 ^ i) % 2 == 1 then
                used[i] = true
            end
        end
    end
    for _, ref in ipairs(references) do
        point(ref[1], ref[2], ref[3])
    end
    for _, work in ipairs(works) do
        point(work.id, work.x, work.rawY)
    end
    for bit = 0, 31 do
        if used[bit] then
            labels[bit] = label(bit)
            log('region ' .. bit .. ' ' .. labels[bit])
        end
    end
    log('centres ' .. #works)
    return { masks = masks, labels = labels }
end
