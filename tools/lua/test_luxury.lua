-- Exercise the shared objective as fresh stock data, not in an active campaign.
local function shared()
    return {
        EVENT_OBJ_304 = {
            previousResearch = 'TECH_NODE_LUXURY_PROPAGANDA_1',
            eventType = 'SecondaryMission',
            startTurn = 15,
            endTurn = 48,
            delay = 1,
            active = false,
        },
    }
end
local function unchanged(window, confirm)
    local function original(endless, field, value)
        local rules = shared()
        local card = rules.EVENT_OBJ_304
        if field then
            card[field] = value
        end
        window(rules, endless)
        confirm(card.endTurn == (field == 'endTurn' and value or 48) and card == rules.EVENT_OBJ_304)
    end
    original(true)
    original(nil)
    original(false, 'endTurn', 49)
    original(false, 'active', true)
    original(false, 'previousResearch', 'other')
    original(false, 'eventType', 'Choice')
    original(false, 'delay', 2)
    original(false, 'startTurn', 14)
    window({}, false)
    window(nil, false)
end
local function verify(manager, confirm, deadline)
    local card = manager.StrategicEventsShared.EVENT_OBJ_304
    confirm(card.endTurn == deadline and not card.active and card.startTurn == 15 and card.delay == 1)
    if not manager.PoolViableEvents then
        return
    end
    -- Private replays use the real research event, then each inclusive stock ballot.
    local clone = {}
    for key, value in pairs(card) do
        clone[key] = value
    end
    local state = {
        StrategicEventsList = { EVENT_OBJ_304 = clone },
        EventTurnTracker = 15,
        StartingTurn = 1,
        ActiveObjectiveEvents = 0,
        PlayerTurnActive = true,
        Print = function() end,
    }
    local function ballot(turn, eligible)
        state.EventTurnTracker = turn
        local _, _, _, choices = manager.PoolViableEvents(state)
        confirm(#choices == (eligible and 1 or 0) and choices[1] == (eligible and 'EVENT_OBJ_304' or nil))
    end
    ballot(15, false)
    manager.OnStrategicResearchEvent({ Tech = 'TECH_NODE_LUXURY_PROPAGANDA_1' }, { self = state })
    ballot(14, false)
    ballot(15, true)
    ballot(43, true)
    for turn = 44, 48 do
        ballot(turn, turn <= deadline)
    end
    ballot(49, false)
    confirm(card.active == false)
end
return { shared = shared, unchanged = unchanged, verify = verify }
