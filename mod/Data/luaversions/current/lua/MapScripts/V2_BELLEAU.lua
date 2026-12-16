local install = require('MapScripts.V2_Field')
local duration = 60
local intro = 'Bonus: take an enemy point and hold for 60s (not HQ)'

local function begin(field)
    if #field.away == 0 then
        return field.finish('Bonus unavailable: no opposing points')
    end
    -- One game timer per point. The HUD tick and the stock countdown (which can
    -- pause while a point is contested) do not measure possession.
    local holds = {}
    local function startHold(ref)
        holds[ref] = field.after(duration, function()
            holds[ref] = nil
            if field.owns(ref) then
                field.finish('Bonus complete: foothold held for 60s')
            end
        end)
    end
    function field.update(event)
        local best = -1
        for _, ref in ipairs(field.away) do
            if not field.owns(ref, event) then
                field.cancel(holds[ref])
                holds[ref] = nil
            else
                if not holds[ref] then
                    startHold(ref)
                end
                local remaining = Get_Timer_Remaining_Time(holds[ref])
                if remaining then
                    best = math.max(best, math.min(59, duration - math.ceil(remaining)))
                end
            end
        end
        if best >= 0 then
            field.show('Bonus: hold your foothold  ' .. best .. '/60s (longest)')
        else
            field.show(intro)
        end
    end
end
install({ base = 'FAR_20X22_MAP_04_1917', tag = 'TEXT_V2_BELLEAU', intro = intro, begin = begin })
