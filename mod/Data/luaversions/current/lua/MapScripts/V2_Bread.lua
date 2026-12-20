-- Fresh Allied 1916 only. The stock manager owns its pools, timers, missions and rewards.
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
V2_BreadStock = Main

-- Keep handles and closures out of the saved globals. The sandbox re-evaluates require.
function V2_BreadRuntime()
    local data = require('V2.Mechanics.breadData')
    local rule = require('V2.Mechanics.bread')
    local config = require('V2.Config')
    assert(not config.effects and not config.receipt, 'unexpected effects')
    config.enabled = true
    ---@type V2Runtime
    local runtime = {
        config = config,
        util = require('V2.Util'),
        store = require('V2.Store'),
        log = require('V2.Log'),
        core = require('V2.Core'),
        hooks = require('V2.Hooks'),
        modules = {
            {
                rule = {
                    id = rule.id,
                    version = rule.version,
                    events = rule.events,
                    valid = rule.valid,
                    step = rule.step,
                },
                data = data,
            },
        },
    }
    return runtime, data
end

function V2_BreadHuman()
    local manager = TGWStrategicEventManager
    local human = manager.PlayerID
    -- The stock campaign table assigns index 3 to the Allied 1916 start.
    return Is_Player_Human(human) == true
        and manager.PlayerFaction == 'Faction1_Strategic'
        and PGGame.Get_Player_Faction(human) == manager.PlayerFaction
        and manager.PlayerTurnActive == true
        and manager.TutorialActive == false
        and manager.CampaignInstances.CAMPAIGN_STRATEGIC_ALLIES_01 == 3
end

function V2_BreadSignal(kind, name)
    local saved = V2_BreadPending
    V2_BreadPending = nil
    if not saved or PG.IsLoad then
        return
    end
    local runtime, data = V2_BreadRuntime()
    local round = PGGame.Get_Campaign_Game_Round()
    local manager = TGWStrategicEventManager
    if
        not V2_BreadHuman()
        or round ~= data.round
        or manager.StartingTurn ~= round
        or manager.EventTurnTracker ~= round
    then
        return
    end
    local root = runtime.store.start(runtime, round, saved, true)
    local event = { kind = kind, object_type = name, round = round }
    if kind == 'ready' then
        if manager.IntroComplete ~= true or next(manager.StoredPlayerEvents) then
            return
        end
        event.opening = PGGame.Get_Instance_Name()
        event.year = PGGame.Get_Campaign_Date_Year()
        event.month = PGGame.Get_Campaign_Date_Month()
        event.gold = PGGame.Get_Player_Strategic_Currency(manager.PlayerID)
        event.supply = PGGame.Get_Player_Currency(manager.PlayerID)
    end
    local phase, request = runtime.hooks.briefing(runtime, root, event)
    if phase == 5 then
        -- Pending was cleared before dispatch. A synchronous close or refusal cannot start it twice.
        if request == 'EVENT_V2_AMIENS_BREAD' then
            local started = PGServer.Start_Strategic_Event('EVENT_V2_AMIENS_BREAD')
            print(started == true and 'V2 bread requested' or 'V2 bread not confirmed')
        end
        return
    end
    if phase == 4 then
        -- The second report grants research and requests its own autosave before handing back the map.
        Start_Timer(assert(Create_Timer(), 'no timer'), false, 2, V2_BreadReady)
    end
    V2_BreadPending = root
end

function V2_BreadShown(name)
    V2_BreadSignal('shown', name)
end
function V2_BreadClosed(name)
    V2_BreadSignal('closed', name)
end
function V2_BreadReady()
    V2_BreadSignal('ready')
end
function V2_BreadStart()
    local runtime, data = V2_BreadRuntime()
    if PGGame.Get_Instance_Name() ~= data.opening or not V2_BreadHuman() then
        return
    end
    local root = runtime.store.start(runtime, data.round)
    if
        PGServer.Server_Register_Strategic_Event_Popped_Up(V2_BreadShown)
        and PGServer.Server_Register_Strategic_Event_Closed(V2_BreadClosed)
    then
        V2_BreadPending = root
    end
end
function Main()
    local fresh = not PG.IsLoad and not V2_BreadSeen
    V2_BreadSeen, V2_BreadPending = true, nil
    V2_BreadStock()
    if fresh and not pcall(V2_BreadStart) then
        print('V2 bread unavailable')
    end
end
