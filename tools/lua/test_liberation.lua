-- Exercise the whole stock ownership callback when the private source is present.
-- CI models only its two independent books and the one-time award.
return function(e, confirm, registered)
    local roster = e.TGWStrategicEventManager
    local award = 'EVENT_PLAYER_F1_25'
    local regions = { 61, 54, 55, 53, 119, 52, 96, 74, 49, 141, 142, 143, 144, 147, 148, 46 }
    local function fixture(data, params)
        local m = params.self
        local id = data.RegionID
        local won = data.FactionType == 0
        m.ConqueredRegions[id] = won
        if m.BelgianRegions[id] then
            m.BelgianRegions[id] = not won
            for _, missing in pairs(m.BelgianRegions) do
                if missing then
                    return
                end
            end
            if not m.PlayerActionEventsTriggered[award] then
                m:StartStrategicEvent(award)
                m.PlayerActionEventsTriggered[award] = true
            end
        end
    end
    confirm(roster.OnRegionOwnershipChanged == e.V2_ZonedRegion)
    confirm(not debug.getupvalue(e.V2_ZonedRegion, 1))
    if e.V2_ZonedStockRegion then
        confirm(registered == e.V2_ZonedRegion)
        local count = 0
        for _ in pairs(roster.BelgianRegions) do
            count = count + 1
        end
        confirm(count == #regions)
        for _, id in ipairs(regions) do
            confirm(roster.BelgianRegions[id])
        end
    else
        e.V2_ZonedStockRegion = fixture
    end
    local function play(lost)
        local payouts = 0
        local m = {
            PlayerFaction = 'Faction1_Strategic',
            ConqueredRegions = {},
            BelgianRegions = {},
            PlayerActionEventsTriggered = {},
            StartStrategicEvent = function(_, name)
                if name == award then
                    payouts = payouts + 1
                end
            end,
        }
        local function change(id, side)
            roster.OnRegionOwnershipChanged({ RegionID = id, FactionType = side }, { self = m })
        end
        for _, id in ipairs(regions) do
            m.BelgianRegions[id] = true
        end
        change(lost, 0)
        change(lost, 1)
        change(19, 1)
        confirm(m.BelgianRegions[19] == nil and m.BelgianRegions[lost] == true)
        for _, id in ipairs(regions) do
            if id ~= lost then
                change(id, 0)
            end
        end
        confirm(payouts == 0 and m.ConqueredRegions[lost] == false)
        change(lost, 0)
        confirm(payouts == 1 and m.PlayerActionEventsTriggered[award])
        change(lost, 1)
        change(lost, 0)
        confirm(payouts == 1)
    end
    for _, id in ipairs(regions) do
        play(id)
    end
end
