-- Private setup only. Treat this exactly like the player's accept choice.
-- Do not call the scorer, assign points, or infer delivery from dispatch.
local function level(side)
    local points = side.CPoints
    return points.CPointsOwned == 3 and points.CPointsMax == 6
end

return function(sides, sweep)
    local handler = ServerTacticalStrategicScriptEvent_Handler
    local objective = Phase01_ObjectiveObjects.MainObjective
    local first, second = sides()
    assert(type(handler) == 'function', 'missing accept handler')
    assert(objective.main_timer_count == 1800, 'wrong setup duration')
    local function check()
        local one, two = sides()
        assert(first == one and second == two and first ~= second, 'different sides')
        assert(level(one) and level(two), 'lost point')
        assert(MapData.Override_Victory == true and MapData.Override_Victory_Value == 3, 'already decided')
        assert(Phase01_ObjectiveObjects.MainObjective == objective, 'changed objective')
        assert(ServerTacticalStrategicScriptEvent_Handler == handler, 'changed handler')
    end
    check()
    local spent, sent = false, false
    local function accept()
        assert(not spent, 'duplicate setup')
        spent = true
        check()
        handler({ ScriptString = 'HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue' })
        sent = true
    end
    return accept, function()
        return sent and sweep()
    end
end
