-- Allied 1916. Stock owns the timers, missions and rewards.
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
V2_BreadStock = Main

-- Keep handles and closures out of the saved globals. The sandbox re-evaluates require.
function V2_BreadRuntime()
    local data = require('V2.Mechanics.breadData')
    local rule = require('V2.Mechanics.bread')
    local config = require('V2.Config')
    assert(not config.effects and not config.receipt, 'need=passive got=effects')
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

-- Keep paths, raw host errors and player identifiers out of the log.
function V2_BreadTry(stage, callback, ...)
    local ok, err = pcall(callback, ...)
    if ok then
        return
    end
    if not V2_BreadPending then
        V2_BreadBriefing = nil
    end
    local detail
    if type(err) == 'string' then
        err = string.sub(err, -64)
        detail = string.match(err, '(need=[%w%-]+ got=[%w%-]+)$')
        if string.match(err, 'registration failed$') then
            detail = 'need=subscriptions got=refused'
        elseif string.match(err, 'incompatible module state$') then
            detail = 'need=current-state got=incompatible'
        end
    end
    print('V2 bread stop reason=' .. stage .. ' ' .. (detail or 'need=callback got=exception'))
end

-- The completion payload has no player. Bind the one local Allied seat, never its handle.
function V2_BreadHuman(runtime, data, round, advancing)
    local manager = TGWStrategicEventManager
    local human = manager.PlayerID
    assert(human and PGGame.Is_Object_Valid(human) == true, 'need=player got=missing')
    local seat = PGGame.Get_Object_ID(human)
    -- SetupPGGlobals reserves 32767 as the invalid object ID.
    assert(runtime.util.integer(seat, 1, 2147483647) and seat ~= 32767, 'need=valid-id got=invalid')
    assert(
        Is_Player_Human(human) == true
            and manager.PlayerFaction == 'Faction1_Strategic'
            and PGGame.Get_Player_Faction(human) == manager.PlayerFaction,
        'need=human-Allied got=other'
    )
    assert(
        manager.TutorialActive == false
            and manager.CampaignInstances.CAMPAIGN_STRATEGIC_ALLIES_01 == 3
            and PGGame.Get_Instance_Name() == data.opening,
        'need=Allied-1916 got=other'
    )
    assert(
        manager.StartingTurn == data.round
            and PGGame.Get_Campaign_Game_Round() == round
            and PGGame.Get_Campaign_Date_Year() == data.year
            and PGGame.Get_Campaign_Date_Month() == data.month + round - data.round,
        'need=campaign-date got=mismatch'
    )
    -- Global handlers run in either order. Stock may not have handed back the turn yet.
    if not advancing then
        assert(
            manager.PlayerTurnActive == true and manager.EventTurnTracker == round,
            'need=player-turn got=inactive'
        )
    end
    return seat
end

-- Opening objectives share the grant's popup channel. An unread mission can
-- open during the grant autosave. Never cancel or stack native timers.
function V2_BreadWait(kind, name, manager)
    local gap = V2_BreadBriefing
    if not gap then
        return false
    end
    if kind == 'ready' then
        gap.ticking = false
        if gap.open then
            return true
        end
        V2_BreadBriefing = nil
        return false
    end
    if kind == 'closed' then
        assert(gap.open and name == gap.open, 'need=mission-close got=mismatch')
        gap.open = nil
        if not gap.ticking then
            gap.ticking = true
            Start_Timer(assert(Create_Timer(), 'need=timer got=missing'), false, 2, V2_BreadReady)
        end
        return true
    end
    local entry = manager.StrategicEventsList and manager.StrategicEventsList[name]
    -- Stock marks each selected objective inactive before offering it (it is
    -- no longer in the selection pool). Only the two actual mission types wait.
    assert(not gap.open and entry and entry.active == false, 'need=ordered-opening got=mismatch')
    local primary = entry.eventType == 'PrimaryMission' and manager.ActivePrimaryMission == name
    local secondary = entry.eventType == 'SecondaryMission' and manager.ActiveObjectiveEvents == 1
    assert(primary or secondary, 'need=ordered-opening got=mismatch')
    gap.open = name
    return true
end

function V2_BreadSignal(kind, name)
    local saved = V2_BreadPending
    V2_BreadPending = nil
    if not saved then
        return
    end
    assert(not PG.IsLoad, 'need=fresh got=load')
    local runtime, data = V2_BreadRuntime()
    local round = data.round
    local manager = TGWStrategicEventManager
    local root = runtime.store.start(runtime, round, saved, true)
    local state = root.slots.bread.data
    ---@cast state BreadOrder
    assert(V2_BreadHuman(runtime, data, round) == state.seat, 'need=bound-seat got=mismatch')
    if V2_BreadWait(kind, name, manager) then
        V2_BreadPending = root
        return
    end
    local event = { kind = kind, object_type = name, round = round }
    if kind == 'ready' then
        assert(manager.IntroComplete == true, 'need=intro got=missing')
        assert(not next(manager.StoredPlayerEvents), 'need=empty-queue got=backlog')
        event.opening = PGGame.Get_Instance_Name()
        event.year = PGGame.Get_Campaign_Date_Year()
        event.month = PGGame.Get_Campaign_Date_Month()
        event.gold = PGGame.Get_Player_Strategic_Currency(manager.PlayerID)
        event.supply = PGGame.Get_Player_Currency(manager.PlayerID)
    end
    local phase, request = runtime.hooks.briefing(runtime, root, event)
    if phase == 5 then
        assert(request == 'EVENT_V2_AMIENS_BREAD', 'need=ordered-opening got=mismatch')
        -- Never put this back into the opening. Keep a synchronous report only on a true start.
        ---@type V2Root?
        V2_BreadOrder = root
        V2_BreadSending = true
        local ok, started = pcall(PGServer.Start_Strategic_Event, 'EVENT_V2_AMIENS_BREAD')
        V2_BreadSending = false
        if not ok or started ~= true then
            V2_BreadOrder = nil
            assert(ok, 'need=choice-start got=exception')
            error('need=choice-start got=unconfirmed')
        end
        print('V2 bread requested')
        return
    end
    if phase == 4 then
        ---@type {ticking:boolean,open?:string}?
        V2_BreadBriefing = { ticking = true }
        -- The second report grants research and requests its own autosave before handing back the map.
        Start_Timer(assert(Create_Timer(), 'need=timer got=missing'), false, 2, V2_BreadReady)
    end
    V2_BreadPending = root
end

function V2_BreadShown(name)
    V2_BreadTry('shown', V2_BreadSignal, 'shown', name)
end
function V2_BreadClosed(name)
    V2_BreadTry('closed', V2_BreadSignal, 'closed', name)
end
function V2_BreadReady()
    V2_BreadTry('ready', V2_BreadSignal, 'ready')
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
        if advancing then
            assert(
                not V2_BreadSending and report.Round == round and round == data.round + 1,
                'need=June got=wrong-round'
            )
        else
            assert(root.round == round, 'need=current-order got=stale')
        end
        local restoring = kind == 'restore'
        assert(
            not slot.disabled and state.seat == V2_BreadHuman(runtime, data, round, advancing or restoring),
            'need=bound-seat got=mismatch'
        )
        local manager = TGWStrategicEventManager
        assert(manager.IntroComplete == true, 'need=intro got=missing')
        return runtime, data, round, root, state
    end
    local runtime, data, round, root, state = read_order()
    local manager = TGWStrategicEventManager
    if kind == 'restore' then
        -- Only a completed choice survives a load. Timers and subscriptions restore themselves.
        assert(
            not V2_BreadSending and state.choice ~= nil and manager.EventTurnTracker == round,
            'need=settled-choice got=incomplete'
        )
    elseif kind == 'deliver' then
        assert(state.phase == 7 and not next(manager.StoredPlayerEvents), 'need=due-and-clear got=blocked')
        local card = state.choice == 0 and data.carts or data.stores
        local started = PGServer.Start_Strategic_Event(card)
        assert(started == true, 'need=receipt-start got=unconfirmed')
        print('V2 bread requested ' .. card)
        return
    elseif kind == 'round' then
        runtime.core.dispatch(runtime, root, { kind = 'round', round = round })
        assert(not root.slots.bread.disabled, 'need=settled-choice got=none')
        Start_Timer(assert(Create_Timer(), 'need=timer got=missing'), false, 2, V2_BreadDeliver)
    else
        assert(kind == 'success' and round == data.round, 'need=May-success got=other')
        local event = {
            kind = 'success',
            round = round,
            object_type = report.EventObjectType,
            start = report.StartingTurn,
            context = report.CompletionContext,
            count = report.PlayerChoiceIndex,
        }
        runtime.core.dispatch(runtime, root, event)
        assert(not root.slots.bread.disabled, 'need=matching-success got=invalid')
        print('V2 bread May choice ' .. event.count)
    end
    V2_BreadOrder = root
end

function V2_BreadReport(report, params)
    local saved = V2_BreadOrder
    local current = saved or V2_BreadPending
    if not current then
        return
    end
    local kind = type(params) == 'table' and params.kind
    if kind ~= 'round' and kind ~= 'success' and kind ~= 'failed' and kind ~= 'expired' then
        V2_BreadOrder, V2_BreadPending, V2_BreadBriefing = nil, nil, nil
        print('V2 bread stop reason=report need=signal-kind got=invalid')
        return
    end
    if type(report) == 'table' then
        if kind == 'round' then
            -- Stock can announce the opening round again, even between the two reports.
            if report.Round == current.round then
                return
            end
        elseif report.EventObjectType ~= 'EVENT_V2_AMIENS_BREAD' then
            return
        end
    end
    local waiting = V2_BreadBriefing
    V2_BreadOrder, V2_BreadPending, V2_BreadBriefing = nil, nil, nil
    if saved then
        V2_BreadTry('report', V2_BreadUpdate, saved, kind, report)
    elseif waiting and kind == 'round' then
        print('V2 bread stop reason=report need=May-choice got=turn-ended')
    else
        print('V2 bread stop reason=report need=request got=early')
    end
end

function V2_BreadDeliver()
    -- Consume before any native call, including a refusal, exception or nested save.
    local saved = V2_BreadOrder
    V2_BreadOrder = nil
    if saved then
        V2_BreadTry('deliver', V2_BreadUpdate, saved, 'deliver')
    end
end

function V2_BreadStart()
    local runtime, data = V2_BreadRuntime()
    local seat = V2_BreadHuman(runtime, data, data.round)
    assert(PGServer.Server_Register_Strategic_Event_Popped_Up(V2_BreadShown), 'need=popup got=refused')
    assert(PGServer.Server_Register_Strategic_Event_Closed(V2_BreadClosed), 'need=close got=refused')
    local root = runtime.hooks.start(
        runtime,
        data.round,
        nil,
        false,
        Register_Global_Signal,
        Unregister_Global_Signal,
        V2_BreadReport
    )
    runtime.core.dispatch(runtime, root, { kind = 'bind', round = data.round, seat = seat })
    assert(not root.slots.bread.disabled, 'need=bound-seat got=rejected')
    V2_BreadPending = root
end
-- Capture the original once, before stock subscribes. A lost region is explicitly
-- false in ConqueredRegions but still false (liberated) in the stock checklist.
V2_BreadStockRegion = TGWStrategicEventManager.OnRegionOwnershipChanged
function V2_BreadRegion(data, params)
    local manager = params.self
    if
        manager.PlayerFaction == 'Faction1_Strategic'
        and data.FactionType == 1
        and manager.BelgianRegions[data.RegionID] == false
    then
        manager.BelgianRegions[data.RegionID] = true
    end
    return V2_BreadStockRegion(data, params)
end

-- Never subscribe again or reset the one-time reward on load. Older saves
-- can have a stock callback. Repair only losses actually recorded by stock.
function V2_BreadBelgium(manager)
    if
        manager.PlayerFaction ~= 'Faction1_Strategic'
        or not manager.BelgianRegions
        or not manager.ConqueredRegions
        or not manager.PlayerActionEventsTriggered
        or manager.PlayerActionEventsTriggered.EVENT_PLAYER_F1_25
    then
        return
    end
    for region, missing in pairs(manager.BelgianRegions) do
        if missing == false and manager.ConqueredRegions[region] == false then
            manager.BelgianRegions[region] = true
        end
    end
end

function Main()
    local fresh = not PG.IsLoad and not V2_BreadSeen
    local saved, pending = V2_BreadOrder, V2_BreadPending
    V2_BreadSeen, V2_BreadPending, V2_BreadOrder = true, nil, nil
    V2_BreadBriefing = nil
    -- Mechanized Warfare II does not prove the enemy owns a captured Mark IV
    -- corps. Omit only that offer before stock copies the pool and subscribes.
    local campaign = PGGame.Get_Instance_Name() == 'CAMPAIGN_STRATEGIC_ALLIES_01'
    if fresh and campaign then
        local window = require('V2.Mechanics.luxury')
        window(TGWStrategicEventManager.StrategicEventsShared, PGGame.Get_Campaign_Custom_Difficulty_Endless())
        TGWStrategicEventManager.OnRegionOwnershipChanged = V2_BreadRegion
        local allied = TGWStrategicEventManager.StrategicEventsFaction1
        if allied then
            allied.EVENT_OBJ_F1_210 = nil
        end
    end
    V2_BreadStock()
    if PG.IsLoad and campaign then
        V2_BreadBelgium(TGWStrategicEventManager)
    end
    if fresh then
        V2_BreadTry('start', V2_BreadStart)
    elseif PG.IsLoad and saved then
        V2_BreadTry('restore', V2_BreadUpdate, saved, 'restore')
    elseif pending or saved then
        print('V2 bread stop reason=restart need=settled-load got=interrupted')
    end
end
