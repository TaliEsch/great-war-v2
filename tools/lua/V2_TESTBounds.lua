-- V2_TEST only. Half-extents of the centred world (maps/editor.json), not the
-- expected playable window. An unexpected but valid rectangle is evidence.
local limit = { MinX = 13660, MaxX = 13660, MinY = 16760, MaxY = 16760 }

local function describe(wide, rect, ...)
    if type(rect) ~= 'table' or select('#', ...) ~= 0 then
        return '?'
    end
    -- TGWUtils constructs exactly four fields. Do not accept inherited values.
    local count = 0
    for key, n in next, rect do
        local edge = limit[key]
        -- Map 02 is 745 cells across, not VALE's 683. Keep VALE strict.
        if wide == 'Map02' and (key == 'MinX' or key == 'MaxX') then
            edge = 14900
        end
        if not edge or type(n) ~= 'number' or math.abs(n) > edge or n ~= math.floor(n) then
            return '?'
        end
        count = count + 1
    end
    if count ~= 4 or rect.MinX >= rect.MaxX or rect.MinY >= rect.MaxY then
        return '?'
    end
    return string.format('X%d:%d Y%d:%d', rect.MinX, rect.MaxX, rect.MinY, rect.MaxY)
end

local function sample(wide)
    local getter = PGGame and PGGame.Get_Map_Playable_Boundary_Coordinates
    if type(getter) ~= 'function' then
        return '?'
    end
    return describe(wide, getter())
end

return function(wide)
    local ok, row = pcall(sample, wide)
    return ok and row or '?'
end
