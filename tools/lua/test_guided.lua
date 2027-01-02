-- Check both destinations at the point where stock Main would copy faction rows.
return function(load, confirm, scripts, luxury, integrated)
    local calais, verdun = 'EVENT_GUIDED_F2_CALAIS_CHAIN_05', 'EVENT_GUIDED_F2_VERDUN_CHAIN_03'
    local name = 'CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01'
    local name_1914 = 'CAMPAIGN_STRATEGIC_CENTRAL_POWERS_00'
    local base = scripts:gsub('MapScripts/$', '')
    local window = load(base .. 'V2/Mechanics/luxury.lua', {})
    luxury.unchanged(window, confirm)
    local function is_german_seat(seat)
        return seat == name or seat == name_1914
    end
    local function start(seat, saved, resolved, alternate, endless)
        local old = alternate or { priority = 3, targetRegion = 105, requiredRegions = { 14, 88 } }
        local other = { active = true }
        local pool = { [calais] = old, [verdun] = resolved, unrelated = other }
        local count, imported, posts = 0, 0, 0
        local env = {
            PG = { IsLoad = saved },
            PGGame = {
                Get_Campaign_Custom_Difficulty_Endless = function()
                    confirm(not saved and is_german_seat(seat))
                    return endless == true
                end,
                Get_Instance_Name = function()
                    return seat
                end,
            },
            TGWStrategicEventManager = {
                StrategicEventsFaction2 = pool,
                StrategicEventsShared = luxury.shared(),
            },
        }
        env.require = function(moduleName)
            if moduleName == 'MapScripts.V2_FieldPost' then
                confirm(integrated and imported == 1)
                posts = posts + 1
                return
            end
            if moduleName == 'V2.Mechanics.luxury' then
                return window
            end
            confirm(
                moduleName
                    == (
                        integrated and 'MapScripts.V2_MarchLaunch'
                        or 'MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01'
                    )
            )
            imported = imported + 1
            env.Main = function()
                count = count + 1
                luxury.verify(
                    env.TGWStrategicEventManager,
                    confirm,
                    (saved or not is_german_seat(seat) or endless) and 48 or 43
                )
                confirm(pool.unrelated == other)
                if is_german_seat(seat) and not saved and resolved == nil and not alternate then
                    for i, key in ipairs({ calais, verdun }) do
                        local rule = pool[key]
                        confirm(rule.active and rule.eventType == 'PrimaryMission')
                        confirm(rule.startTurn == 1 and rule.endTurn == 99)
                        confirm(rule.targetRegion == ({ 105, 19 })[i] and rule.priority == ({ 5, 3 })[i])
                        confirm(table.concat(rule.requiredRegions, ',') == ({ '58,59,37,34', '14,88' })[i])
                    end
                else
                    confirm(pool[calais] == old and pool[verdun] == resolved)
                end
            end
        end
        load(scripts .. 'V2_Guided_German.lua', env)
        confirm(imported == 1 and count == 0)
        confirm(posts == (integrated and 1 or 0))
        env.Main()
        confirm(count == 1)
    end
    start(name)
    start(name, false)
    start(name, true)
    start(name, false, nil, nil, true)
    start(name, false, { active = false })
    start(name, false, nil, { targetRegion = 105, priority = 5, requiredRegions = { 58, 59, 37, 34 } })
    start(name, false, nil, { targetRegion = 105, priority = 3, requiredRegions = { 14, 19 } })
    start(name, false, nil, { targetRegion = 105 })
    start('CAMPAIGN_STRATEGIC_ALLIES_01')
    start('CAMPAIGN_STRATEGIC_CENTRAL_POWERS_02')
    start(name_1914)
    start(name_1914, false)
    start(name_1914, true)
    start(name_1914, false, nil, nil, true)

    -- The private extraction also exercises the game's selector, with the normal
    -- table in place before Main_NoLoad. Isolate each ballot from earlier votes.
    return function(manager)
        luxury.verify(manager, confirm, 43)
        local function ballot(held, expected, active, previous)
            local state = {
                StrategicEventsList = manager.StrategicEventsFaction2,
                StartingTurn = 1,
                EventTurnTracker = 11,
                ActiveObjectiveEvents = 0,
                ActivePrimaryMission = active,
                LastOfferedPrimaryMission = previous,
                ConqueredRegions = {},
            }
            for _, id in ipairs(held) do
                state.ConqueredRegions[id] = true
            end
            local _, choices = manager.PoolViableEvents(state)
            confirm(#choices == (expected and 1 or 0) and choices[1] == expected, table.concat(choices, ','))
        end
        ballot({ 14 }, 'EVENT_GUIDED_F2_VERDUN_CHAIN_02')
        ballot({ 14, 88 }, verdun)
        ballot({ 14, 88, 105 }, verdun)
        ballot({ 14, 88, 19 }, 'EVENT_GUIDED_F2_CALAIS_CHAIN_01')
        ballot({ 58, 59, 37 }, 'EVENT_GUIDED_F2_CALAIS_CHAIN_04')
        ballot({ 58, 59, 37, 34 }, calais)
        ballot({ 58, 59, 37, 34, 105 }, 'EVENT_GUIDED_F2_VERDUN_CHAIN_01')
        ballot({ 14, 88, 58, 59, 37, 34 }, calais)
        ballot({ 14, 88, 58, 59, 37, 34 }, verdun, nil, calais)
        ballot({ 14, 88, 58, 59, 37, 34 }, calais, nil, verdun)
        ballot({ 14, 88, 19, 58, 59, 37, 34, 105 }, nil)
        ballot({ 14, 88 }, nil, 'other')
    end
end
