-- Fresh Allied 1916 only. The stock manager owns its pools, timers, missions and rewards.
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
V2_BreadStock = Main

-- Keep handles and closures out of the saved globals. The sandbox re-evaluates require.
function V2_BreadRuntime()
    local data = require('V2.Mechanics.breadData')
    local rule = require('V2.Mechanics.bread')
    local config = require('V2.Config')
    assert(not config.effects and not config.receipt, 'unexpected effects')
    config.enabled, config.log_prefix = true, 'V2 bread '
    local hooks = require('V2.Hooks')
    hooks.bindings = {
        { 'ServerStrategicEventCompletedSuccess', 'success' },
        { 'ServerStrategicEventCompletedFailed', 'failed' },
        { 'ServerStrategicEventCompletedExpired', 'expired' },
        { 'ServerStrategicGameRoundAdvanced', 'round' },
    }
    ---@type V2Runtime
    local runtime = {
        config = config,
        util = require('V2.Util'),
        store = require('V2.Store'),
        log = require('V2.Log'),
        core = require('V2.Core'),
        hooks = hooks,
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

-- The completion payload has no player. Bind the one local Allied seat, never its handle.
function V2_BreadHuman(runtime, data, round, advancing)
    local manager = TGWStrategicEventManager
    local human = manager.PlayerID
    assert(human and PGGame.Is_Object_Valid(human) == true, 'missing player')
    local seat = PGGame.Get_Object_ID(human)
    assert(runtime.util.integer(seat, 1, 2147483647) and seat ~= 32767, 'invalid player')
    assert(
        Is_Player_Human(human) == true
            and manager.PlayerFaction == 'Faction1_Strategic'
            and PGGame.Get_Player_Faction(human) == manager.PlayerFaction,
        'not Allied'
    )
    assert(
        manager.TutorialActive == false
            and manager.CampaignInstances.CAMPAIGN_STRATEGIC_ALLIES_01 == 3
            and PGGame.Get_Instance_Name() == data.opening,
        'wrong campaign'
    )
    assert(
        manager.StartingTurn == data.round
            and PGGame.Get_Campaign_Game_Round() == round
            and PGGame.Get_Campaign_Date_Year() == data.year
            and PGGame.Get_Campaign_Date_Month() == data.month + round - data.round,
        'wrong date'
    )
    -- Global handlers run in either order. Stock may not have handed back the turn yet.
    if not advancing then
        assert(manager.PlayerTurnActive == true and manager.EventTurnTracker == round, 'not player turn')
    end
    return seat
end

function V2_BreadSignal(kind, name)
    local saved = V2_BreadPending
    V2_BreadPending = nil
    if not saved or PG.IsLoad then
        return
    end
    local runtime, data = V2_BreadRuntime()
    local round = data.round
    local manager = TGWStrategicEventManager
    local root = runtime.store.start(runtime, round, saved, true)
    local state = root.slots.bread.data
    ---@cast state BreadOrder
    if V2_BreadHuman(runtime, data, round) ~= state.seat then
        return
    end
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
        if request == 'EVENT_V2_AMIENS_BREAD' then
            -- Never put this back into the opening. Keep a synchronous report only on a true start.
            ---@type V2Root?
            V2_BreadOrder = root
            V2_BreadSending = true
            local ok, started = pcall(PGServer.Start_Strategic_Event, 'EVENT_V2_AMIENS_BREAD')
            V2_BreadSending = false
            if not ok or started ~= true then
                V2_BreadOrder = nil
                print('V2 bread not confirmed')
            else
                print('V2 bread requested')
            end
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
    pcall(V2_BreadSignal, 'shown', name)
end
function V2_BreadClosed(name)
    pcall(V2_BreadSignal, 'closed', name)
end
function V2_BreadReady()
    pcall(V2_BreadSignal, 'ready')
end

function V2_BreadUpdate(saved, kind, report)
    local function read_order()
        local runtime, data = V2_BreadRuntime()
        local advancing = kind == 'round'
        local round = PGGame.Get_Campaign_Game_Round()
        local root = runtime.store.start(runtime, saved.round, saved, true)
        local slot = root.slots.bread
        local state = slot.data
        ---@cast state BreadOrder
        local restoring = kind == 'restore'
        assert(
            not slot.disabled and state.seat == V2_BreadHuman(runtime, data, round, advancing or restoring),
            'wrong seat'
        )
        if advancing then
            assert(not V2_BreadSending and report.Round == round and round == data.round + 1, 'missed month')
        else
            assert(root.round == round, 'stale order')
        end
        local manager = TGWStrategicEventManager
        assert(manager.IntroComplete == true, 'missing intro')
        return runtime, data, round, root, state
    end
    local runtime, data, round, root, state = read_order()
    local manager = TGWStrategicEventManager
    if kind == 'restore' then
        -- Only a completed choice survives a load. Timers and subscriptions restore themselves.
        assert(not V2_BreadSending and state.choice ~= nil and manager.EventTurnTracker == round, 'incomplete')
    elseif kind == 'deliver' then
        assert(state.phase == 7 and not next(manager.StoredPlayerEvents), 'not due')
        local card = state.choice == 0 and data.carts or data.stores
        local started = PGServer.Start_Strategic_Event(card)
        print(started == true and 'V2 bread requested ' .. card or 'V2 bread return not confirmed')
        return
    elseif kind == 'round' then
        if root.round == round then
            V2_BreadOrder = root
            return
        end
        runtime.core.dispatch(runtime, root, { kind = 'round', round = round })
        assert(not root.slots.bread.disabled, 'no order')
        Start_Timer(assert(Create_Timer(), 'no timer'), false, 2, V2_BreadDeliver)
    else
        assert(kind == 'success' and round == data.round, 'not a May success')
        local event = {
            kind = 'success',
            round = round,
            object_type = report.EventObjectType,
            start = report.StartingTurn,
            context = report.CompletionContext,
            count = report.PlayerChoiceIndex,
        }
        runtime.core.dispatch(runtime, root, event)
        assert(not root.slots.bread.disabled, 'invalid completion')
        print('V2 bread May choice ' .. event.count)
    end
    V2_BreadOrder = root
end

function V2_BreadReport(report, params)
    if not V2_BreadOrder and not V2_BreadPending then
        return
    end
    if type(params) ~= 'table' then
        V2_BreadOrder, V2_BreadPending = nil, nil
        return
    end
    if
        params.kind ~= 'round'
        and type(report) == 'table'
        and report.EventObjectType ~= 'EVENT_V2_AMIENS_BREAD'
    then
        return
    end
    V2_BreadPending = nil
    local saved = V2_BreadOrder
    V2_BreadOrder = nil
    if saved and not pcall(V2_BreadUpdate, saved, params.kind, report) then
        print('V2 bread order stopped')
    end
end

function V2_BreadDeliver()
    -- Consume before any native call, including a refusal, exception or nested save.
    local saved = V2_BreadOrder
    V2_BreadOrder = nil
    if saved and not pcall(V2_BreadUpdate, saved, 'deliver') then
        print('V2 bread delivery stopped')
    end
end

function V2_BreadStart()
    local runtime, data = V2_BreadRuntime()
    local seat = V2_BreadHuman(runtime, data, data.round)
    if
        PGServer.Server_Register_Strategic_Event_Popped_Up(V2_BreadShown)
        and PGServer.Server_Register_Strategic_Event_Closed(V2_BreadClosed)
    then
        local root = runtime.hooks.start(
            runtime,
            data.round,
            nil,
            false,
            Register_Global_Signal,
            Unregister_Global_Signal,
            V2_BreadReport
        )
        root.slots.bread.data = { seat = seat }
        V2_BreadPending = root
    end
end
function Main()
    local fresh = not PG.IsLoad and not V2_BreadSeen
    local saved = V2_BreadOrder
    V2_BreadSeen, V2_BreadPending, V2_BreadOrder = true, nil, nil
    V2_BreadStock()
    if fresh and not pcall(V2_BreadStart) then
        print('V2 bread unavailable')
    elseif PG.IsLoad and saved and not pcall(V2_BreadUpdate, saved, 'restore') then
        print('V2 bread order not restored')
    end
end
