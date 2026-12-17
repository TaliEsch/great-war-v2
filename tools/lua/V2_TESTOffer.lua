-- TEST only: ask stock to show its final (non-chaining) surrender event.
-- No automation of the player's response or of native scoring and settlement.
---@param side V2Side
local function opening(side)
    return side.CPoints.CPointsOwned == 3 and side.CPoints.CPointsMax == 6
end

return function(a, b, sides)
    local objective = Phase01_ObjectiveObjects.MainObjective
    if objective.main_timer_count ~= 1800 or not opening(a) or not opening(b) then
        return
    end
    local function offer()
        local home, away = sides()
        local left = objective.main_timer_count
        if
            home == a
            and away == b
            and opening(home)
            and opening(away)
            and Phase01_ObjectiveObjects.MainObjective == objective
            and left > 1770
            and left < 1800
        then
            AIEventTest({ event = 'SURRENDER', faction = 'GERMANS' })
        end
    end
    local timer = Create_Timer()
    if timer then
        local spent = false
        Start_Timer(timer, false, 10, function()
            if not spent then
                spent = true
                pcall(offer)
            end
        end)
    end
end
