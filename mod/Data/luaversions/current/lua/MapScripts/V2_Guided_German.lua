-- The stock 17044257 German pool gives two different routes the same final key.
-- Install the two original destinations before Main_NoLoad builds the active list.
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
V2_GuidedStart = Main

function Main()
    local instance = PGGame.Get_Instance_Name()
    local german_campaign = instance == 'CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01'
        or instance == 'CAMPAIGN_STRATEGIC_CENTRAL_POWERS_00'
    if not PG.IsLoad and german_campaign then
        local window = require('V2.Mechanics.luxury')
        window(TGWStrategicEventManager.StrategicEventsShared, PGGame.Get_Campaign_Custom_Difficulty_Endless())
        local german = TGWStrategicEventManager.StrategicEventsFaction2
        local last = german.EVENT_GUIDED_F2_CALAIS_CHAIN_05
        local via = last and last.requiredRegions
        if
            last
            and last.targetRegion == 105
            and last.priority == 3
            and via
            and #via == 2
            and via[1] == 14
            and via[2] == 88
            and german.EVENT_GUIDED_F2_VERDUN_CHAIN_03 == nil
        then
            local function finale(priority, target, held)
                return {
                    eventType = 'PrimaryMission',
                    startTurn = 1,
                    endTurn = 99,
                    active = true,
                    priority = priority,
                    targetRegion = target,
                    requiredRegions = held,
                }
            end
            german.EVENT_GUIDED_F2_CALAIS_CHAIN_05 = finale(5, 105, { 58, 59, 37, 34 })
            german.EVENT_GUIDED_F2_VERDUN_CHAIN_03 = finale(3, 19, { 14, 88 })
        end
    end
    V2_GuidedStart()
end
