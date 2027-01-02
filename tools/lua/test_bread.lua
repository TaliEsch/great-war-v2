-- Isolate each candidate opening. Real host calls are never made here.
return function(trial, confirm, path, liberation, luxury)
    local intro, grant = 'EVENT_CAMPAIGN_INTRO_F1_1916', 'EVENT_SYS_INCREASE_RESEARCH_GRANT'
    local stops = {
        opening = 'start need=Allied-1916 got=other',
        year = 'start need=campaign-date got=mismatch',
        month = 'start need=campaign-date got=mismatch',
        ['bad id'] = 'start need=valid-id got=invalid',
        registration = 'start need=close got=refused',
        subscription = 'start need=subscriptions got=refused',
        side = 'shown need=human-Allied got=other',
        ['off turn'] = 'shown need=player-turn got=inactive',
        next = 'shown need=player-turn got=inactive',
        ['grant first'] = 'shown need=ordered-opening got=mismatch',
        ['unknown intro'] = 'shown need=ordered-opening got=mismatch',
        ['ott slot2'] = 'shown need=ordered-opening got=mismatch',
        ['cross intro'] = 'closed need=ordered-opening got=mismatch',
        ['cross ott'] = 'closed need=ordered-opening got=mismatch',
        ['extra objective'] = 'shown need=ordered-opening got=mismatch',
        ['still eligible'] = 'shown need=ordered-opening got=mismatch',
        ['wrong kind'] = 'shown need=ordered-opening got=mismatch',
        ['other primary'] = 'shown need=ordered-opening got=mismatch',
        ['other close'] = 'closed need=mission-close got=mismatch',
        ['May ended'] = 'report need=May-choice got=turn-ended',
        nested = 'shown need=ordered-opening got=mismatch',
        ['changed funds'] = 'ready need=ordered-opening got=mismatch',
        extra = 'shown need=ordered-opening got=mismatch',
        ['timer failed'] = 'closed need=timer got=missing',
        queued = 'ready need=empty-queue got=backlog',
        intro = 'ready need=intro got=missing',
        changed = 'ready need=Allied-1916 got=other',
        timer = 'ready need=ordered-opening got=mismatch',
        gold = 'ready need=ordered-opening got=mismatch',
        supply = 'ready need=ordered-opening got=mismatch',
        restart = 'restart need=settled-load got=interrupted',
        refusal = 'ready need=choice-start got=unconfirmed',
        ['choice error'] = 'ready need=choice-start got=exception',
        ['no params'] = 'report need=signal-kind got=invalid',
        ['wrong signal'] = 'report need=signal-kind got=invalid',
        ['early report'] = 'report need=request got=early',
        failed = 'report need=May-success got=other',
        expired = 'report need=May-success got=other',
        missing = 'report need=settled-choice got=none',
        ['not bread'] = 'report need=settled-choice got=none',
        ['wrong player'] = 'report need=bound-seat got=mismatch',
        ['missing player'] = 'report need=player got=missing',
        ['wrong month'] = 'report need=campaign-date got=mismatch',
        start = 'report need=matching-success got=invalid',
        context = 'report need=matching-success got=invalid',
        ['no index'] = 'report need=matching-success got=invalid',
        ['bad index'] = 'report need=matching-success got=invalid',
        conflict = 'report need=matching-success got=invalid',
        skip = 'report need=June got=wrong-round',
        ['bad round'] = 'report need=June got=wrong-round',
        late = 'deliver need=current-order got=stale',
        ['seat changed'] = 'deliver need=bound-seat got=mismatch',
        ['enemy turn'] = 'deliver need=player-turn got=inactive',
        backlog = 'deliver need=due-and-clear got=blocked',
        throw = 'deliver need=callback got=exception',
        decline = 'deliver need=receipt-start got=unconfirmed',
        ['before payment'] = 'restore need=settled-choice got=incomplete',
        ['old save'] = 'restore need=current-state got=incompatible',
        ['bad save'] = 'restore need=current-state got=incompatible',
        ['other seat'] = 'restore need=bound-seat got=mismatch',
    }
    local function check_stop(host, fault)
        local expected = stops[fault]
        confirm(#host.stops == (expected and 1 or 0), fault .. ' stops: ' .. table.concat(host.stops, ';'))
        if expected then
            confirm(host.stops[1] == 'V2 bread stop reason=' .. expected, fault .. ': ' .. host.stops[1])
        end
    end
    local function invalid(e)
        local r, data = e.V2_BreadRuntime()
        local valid = r.modules[1].rule.valid
        for _, bad in ipairs({
            { phase = 0 },
            { phase = 1 },
            { phase = 1, intro = 'OTHER' },
            { phase = 2, intro = intro },
            { phase = 6 },
            { phase = 6, choice = 0, intro = intro },
            { phase = 4, extra = 0 },
            { request = data.card },
            { phase = 4, request = data.card },
            { phase = 5, request = 'OTHER' },
            { phase = 6, choice = 2 },
            { phase = 6, choice = 1, request = data.card },
            { phase = 5, choice = 0 },
            { phase = 7, choice = 1 },
        }) do
            bad.seat = 71
            confirm(not valid(bad, data, 18, r.util))
        end
        confirm(valid({ seat = 71, phase = 1, intro = intro }, data, 18, r.util))
        confirm(valid({ seat = 71, phase = 1, intro = 'OTT_CAMPAIGN_INTRO' }, data, 18, r.util))
    end
    local excluded = {
        load = true,
        opening = true,
        year = true,
        month = true,
        ['bad id'] = true,
        ['1914'] = true,
        ['1914 load'] = true,
    }
    local names = {
        success = 'ServerStrategicEventCompletedSuccess',
        failed = 'ServerStrategicEventCompletedFailed',
        expired = 'ServerStrategicEventCompletedExpired',
        round = 'ServerStrategicGameRoundAdvanced',
    }
    local function signals(e, host)
        local record = e.print
        e.print = function(line)
            if type(line) == 'string' and line:match('^V2 bread stop') then
                host.stops[#host.stops + 1] = line
            end
            record(line)
        end
        local stock = e.Register_Global_Signal
        e.Register_Global_Signal = function(name, handler, params)
            if name == 'ServerStrategicRegionOwnershipChanged' and handler == e.V2_ZonedRegion then
                confirm(not host.region and params.self == e.TGWStrategicEventManager and not e.PG.IsLoad)
                host.region = handler
            end
            if handler ~= e.V2_BreadReport then
                return stock(name, handler, params)
            end
            host.registered = host.registered + 1
            confirm(names[params.kind] == name and not host.signals[name] and not e.PG.IsLoad)
            if host.fault == 'subscription' and params.kind == 'expired' then
                return nil
            end
            host.signals[name] = { handler = handler, params = params }
            return name
        end
        e.Unregister_Global_Signal = function(name)
            confirm(host.signals[name])
            host.signals[name] = nil
        end
    end
    local function emit(host, kind, payload)
        local sub = host.signals[names[kind]]
        sub.handler(payload, sub.params)
    end
    local primary, second = 'EVENT_GUIDED_F1_SEDAN_CHAIN_02', 'EVENT_OBJ_F1_201'
    local function objective(m)
        m.ActivePrimaryMission, m.ActiveObjectiveEvents = primary, 1
        m.StrategicEventsList = {
            [primary] = { eventType = 'PrimaryMission', active = false },
            [second] = { eventType = 'SecondaryMission', active = false },
        }
    end
    -- Use the real stock callbacks on private replays, never any live tech grant.
    local function research(manager, allied)
        if not manager.OnStrategicResearchEvent then
            return -- CI supplies only the initial pools.
        end
        local function ballot(faction, id, human, level, expected)
            local copy = {}
            for key, value in pairs(faction[id] or {}) do
                copy[key] = value
            end
            local state = {
                StrategicEventsList = { [id] = faction[id] and copy },
                ActiveObjectiveEvents = 0,
                EventTurnTracker = 18,
                PlayerTurnActive = human,
                Print = function() end,
            }
            manager.OnStrategicResearchEvent(
                { Tech = 'TECH_NODE_MECHANIZED_WARFARE_' .. level },
                { self = state }
            )
            local _, _, _, options = manager.PoolViableEvents(state)
            confirm(#options == (expected and 1 or 0) and options[1] == expected)
        end
        for _, human in ipairs({ true, false }) do
            ballot(allied, 'EVENT_OBJ_F1_210', human, 2, nil)
            ballot(allied, 'EVENT_OBJ_F1_209', human, 3, not human and 'EVENT_OBJ_F1_209' or nil)
            ballot(
                manager.StrategicEventsFaction2,
                'EVENT_OBJ_F2_210',
                human,
                2,
                not human and 'EVENT_OBJ_F2_210' or nil
            )
        end
    end
    local function mission_pool(e, fault, host)
        local roster = e.TGWStrategicEventManager
        local pool = roster.StrategicEventsFaction1
        local no_fix = fault == 'opening' or fault == 'load' or fault == '1914 load'
        local unchanged = no_fix or host.endless
        luxury.verify(roster, confirm, unchanged and 48 or 43)
        confirm(pool.EVENT_OBJ_F1_209 and roster.StrategicEventsFaction2.EVENT_OBJ_F2_210)
        confirm((pool.EVENT_OBJ_F1_210 ~= nil) == no_fix)
        if fault == 'ok' or fault == '1914' then
            research(roster, pool)
            liberation(e, confirm, host.region)
        elseif no_fix then
            confirm(not host.region and not e.V2_ZonedRegion and not e.V2_ZonedStockRegion)
        end
    end
    local reloads = { load = true, ['1914 load'] = true }
    local function check_excluded(e, host, fault, shown, closed)
        confirm(not shown and not closed and not e.V2_BreadPending and host.registered == 0)
        check_stop(host, fault)
    end
    local function run(fault, host)
        host = host or { round = 18, seat = 71, registered = 0, signals = {}, fault = fault }
        host.stops = {}
        local requests, timers = 0, 0
        local shown, closed, fire
        local function setup(e)
            local game, server = e.PG_Import('Libs.PGGame'), e.PG_Import('Libs.PGServer')
            signals(e, host)
            game.Get_Campaign_Game_Round = function()
                return host.round
            end
            game.Get_Campaign_Custom_Difficulty_Endless = function()
                return host.endless == true
            end
            game.Get_Instance_Name = function()
                if fault == '1914' or fault == '1914 load' then
                    return 'CAMPAIGN_STRATEGIC_ALLIES_00'
                end
                if fault == 'opening' or fault == 'changed' and fire then
                    return 'CAMPAIGN_STRATEGIC_ALLIES_02'
                end
                return 'CAMPAIGN_STRATEGIC_ALLIES_01'
            end
            game.Get_Campaign_Date_Year = function()
                return fault == 'year' and 1917 or 1916
            end
            game.Get_Campaign_Date_Month = function()
                return fault == 'month' and 6 or host.round - 13
            end
            game.Is_Object_Valid = function(who)
                return who == 1 and not host.missing
            end
            game.Get_Object_ID = function(who)
                confirm(who == 1)
                host.idReads = (host.idReads or 0) + 1
                return host.seat
            end
            game.Get_Player_Faction = e.Get_Player_Faction
            game.Get_Player_Strategic_Currency = function(who)
                confirm(who == 1)
                return (fault == 'gold' or fault == 'changed funds') and 5999 or 6000
            end
            game.Get_Player_Currency = function(who)
                confirm(who == 1)
                return fault == 'supply' and 1999 or 2000
            end
            server.Server_Register_Strategic_Event_Popped_Up = function(f)
                shown = f
                return {}
            end
            server.Server_Register_Strategic_Event_Closed = function(f)
                closed = f
                return fault ~= 'registration'
            end
            server.Start_Strategic_Event = function(name)
                if host.receive then
                    return host.receive(e, name)
                end
                confirm(name == 'EVENT_V2_AMIENS_BREAD' and not e.V2_BreadPending)
                requests = requests + 1
                shown(name)
                closed(name)
                fire()
                if host.early then
                    host.early()
                end
                if fault == 'choice error' then
                    error('private host detail')
                end
                return fault ~= 'refusal'
            end
            e.Create_Timer = function()
                if fault ~= 'timer failed' then
                    return 23
                end
            end
            e.Start_Timer = function(handle, repeating, seconds, f)
                confirm(handle == 23 and repeating == false and seconds == 2)
                if f == e.V2_BreadDeliver then
                    host.timers = host.timers + 1
                    host.fire = f
                    return
                end
                timers = timers + 1
                fire = f
            end
        end
        host.setup = setup
        local e, marks = trial({
            bread = setup,
            probe = path .. 'MapScripts/V2_Bread.lua',
            round = 18,
            reload = reloads[fault] == true,
        })
        mission_pool(e, fault, host)
        if excluded[fault] then
            check_excluded(e, host, fault, shown, closed)
            return e
        end
        if fault == 'subscription' then
            confirm(host.registered == 3 and not next(host.signals))
        end
        invalid(e)
        local function intro_reports()
            local map = {
                ['ott intro'] = { 'OTT_CAMPAIGN_INTRO', 'OTT_CAMPAIGN_INTRO', grant },
                ['cross ott'] = { 'OTT_CAMPAIGN_INTRO', intro, grant },
                ['unknown intro'] = { 'EVENT_UNKNOWN_MOD_INTRO', 'EVENT_UNKNOWN_MOD_INTRO', grant },
                ['cross intro'] = { intro, 'OTT_CAMPAIGN_INTRO', grant },
                ['ott slot2'] = { intro, intro, 'OTT_CAMPAIGN_INTRO' },
            }
            local row = map[fault]
            if row then
                return row[1], row[2], row[3]
            end
            return intro, intro, grant
        end
        local function deliver()
            local m = e.TGWStrategicEventManager
            m.IntroComplete = fault ~= 'intro'
            if fault == 'queued' then
                m.StoredPlayerEvents[1] = 'OTHER'
            end
            if fault == 'side' then
                m.PlayerFaction = 'Faction2_Strategic'
            end
            if fault == 'off turn' then
                m.PlayerTurnActive = false
            end
            if fault == 'next' then
                m.EventTurnTracker = 19
            end
            if fault == 'timer' then
                e.V2_BreadReady()
            end
            if fault == 'grant first' then
                shown(grant)
            end
            local first, first_close, second_report = intro_reports()
            shown(first)
            if host.signals[names.round] then
                local pending = e.V2_BreadPending
                emit(host, 'round', { Round = 18 })
                confirm(e.V2_BreadPending == pending)
            end
            if fault == 'early report' then
                emit(host, 'round', { Round = 19 })
            end
            closed(first_close)
            shown(second_report)
            closed(second_report)
        end
        deliver()
        if host.missions then
            local manager = e.TGWStrategicEventManager
            objective(manager)
            if fault == 'other primary' then
                manager.ActivePrimaryMission = 'OTHER'
            elseif fault == 'extra objective' then
                manager.ActiveObjectiveEvents = 2
            elseif fault == 'still eligible' then
                manager.StrategicEventsList[second].active = true
            elseif fault == 'wrong kind' then
                manager.StrategicEventsList[second].eventType = 'Briefing'
            end
            if fault == 'May ended' then
                shown(primary)
                emit(host, 'round', { Round = 19 })
                closed(primary)
            end
            host.missions(shown, closed, function()
                local wake = fire
                fire = nil
                confirm(wake and requests == 0)
                wake()
                confirm(requests == 0)
            end)
        end
        if fault == 'extra' then
            shown('OTHER')
        end
        if fault == 'restart' then
            e.PG.IsLoad = true
            e.Main()
        end
        if fire then
            fire()
            fire()
        end
        shown(intro)
        closed(intro)
        shown(grant)
        closed(grant)
        local function check_offer()
            local offered = fault == 'ok'
                or fault == 'ott intro'
                or fault == 'refusal'
                or fault == 'choice error'
            confirm(
                requests == (offered and 1 or 0) and timers <= (host.expected or 1) and not e.V2_BreadPending,
                fault
            )
            if host.expected then
                confirm(timers == host.expected and not e.V2_BreadBriefing)
            end
            check_stop(host, fault)
            if offered then
                local expected = (fault == 'ok' or fault == 'ott intro') and 'V2 bread requested'
                    or 'V2 bread stop reason=' .. stops[fault]
                confirm(marks[#marks] == expected)
            end
        end
        check_offer()
        return e
    end
    for _, fault in ipairs({
        'ok',
        'ott intro',
        'unknown intro',
        'ott slot2',
        'cross intro',
        'cross ott',
        'refusal',
        'opening',
        'changed',
        'year',
        'intro',
        'month',
        'gold',
        'supply',
        'queued',
        'side',
        'off turn',
        'next',
        'timer',
        'timer failed',
        'early report',
        'choice error',
        'grant first',
        'extra',
        'restart',
        'load',
        '1914',
        '1914 load',
        'registration',
        'subscription',
    }) do
        run(fault)
    end
    run('1914', { round = 18, seat = 71, registered = 0, signals = {}, endless = true })
    local function replay_missions(fault, expected, missions)
        run(
            fault,
            { round = 18, seat = 71, registered = 0, signals = {}, expected = expected, missions = missions }
        )
    end
    local function sedan(shown, closed, wake)
        -- P219 second May: grant closed at 0; Sedan opened at +1.798 s,
        -- still open at +2 s; Demoralize opened 1.6 s after Sedan closed.
        shown(primary)
        wake()
        closed(primary)
        shown(second)
        wake()
        closed(second)
    end
    run(
        'ok',
        { round = 18, seat = 71, registered = 0, signals = {}, expected = 3, missions = sedan, endless = true }
    )
    replay_missions('May ended', 1, function() end)
    replay_missions('ok', 3, sedan)
    replay_missions('changed funds', 3, sedan)
    replay_missions('ok', 1, function(shown, closed)
        shown(primary)
        closed(primary)
    end)
    replay_missions('other primary', 1, function(shown)
        shown(primary)
    end)
    for _, bad in ipairs({ 'extra objective', 'still eligible', 'wrong kind' }) do
        replay_missions(bad, 1, function(shown)
            shown(second)
        end)
    end
    replay_missions('nested', 1, function(shown)
        shown(primary)
        shown(second)
    end)
    replay_missions('other close', 1, function(shown, closed)
        shown(primary)
        closed(second)
    end)
    -- Recreate the strategic VM. The doubles restore only data, stock fields,
    -- existing global subscriptions and the queued timer, never old closures.
    local function reload(host, before)
        local copy = before.V2_BreadRuntime().util.copy
        local saved = before.V2_BreadOrder
        local function restore(e)
            host.setup(e)
            e.V2_BreadSeen, e.V2_BreadOrder = true, saved and copy(saved)
            local require_module = e.require
            e.require = function(key)
                local module = require_module(key)
                if key == 'MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01' then
                    local m = e.TGWStrategicEventManager
                    m.BelgianRegions = { [54] = false, [61] = false, [74] = false }
                    m.ConqueredRegions = { [54] = false, [61] = true, [19] = false }
                    m.PlayerActionEventsTriggered = { EVENT_PLAYER_F1_25 = host.round == 19 }
                    m.IntroComplete, m.StartingTurn, m.EventTurnTracker = true, 18, host.round
                    m.PlayerTurnActive = before.TGWStrategicEventManager.PlayerTurnActive
                    m.TutorialActive, m.StoredPlayerEvents = false, {}
                end
                return module
            end
        end
        local e = trial({
            bread = restore,
            probe = path .. 'MapScripts/V2_Bread.lua',
            round = host.round,
            reload = true,
        })
        local m = e.TGWStrategicEventManager
        local waiting = m.BelgianRegions
        confirm(not e.V2_ZonedRegion and not e.V2_ZonedStockRegion)
        confirm(waiting[54] == false and waiting[61] == false and waiting[74] == false)
        confirm(waiting[19] == nil and m.PlayerActionEventsTriggered.EVENT_PLAYER_F1_25 == (host.round == 19))
        confirm(host.registered == 4 and not e.V2_BreadPending)
        for _, sub in pairs(host.signals) do
            sub.handler = e.V2_BreadReport
            sub.params = copy(sub.params)
        end
        if host.fire then
            host.fire = e.V2_BreadDeliver
        end
        return e
    end
    local function completion(choice)
        return {
            EventObjectType = 'EVENT_V2_AMIENS_BREAD',
            StartingTurn = 18,
            CompletionContext = 'Success',
            PlayerChoiceIndex = choice,
        }
    end
    local function pay(host, e, report, fault)
        if fault == 'no params' then
            e.V2_BreadReport(report, nil)
        elseif fault == 'wrong signal' then
            e.V2_BreadReport(report, { kind = 'deliver' })
        end
        if fault == 'missing' then
            return
        end
        if fault == 'failed' or fault == 'expired' then
            emit(host, fault, report)
        elseif fault == 'not bread' then
            report.EventObjectType = grant
        elseif fault == 'start' then
            report.StartingTurn = 17
        elseif fault == 'context' then
            report.CompletionContext = 'Failed'
        elseif fault == 'no index' then
            report.PlayerChoiceIndex = nil
        elseif fault == 'wrong player' then
            host.seat = 72
        elseif fault == 'missing player' then
            host.missing = true
        elseif fault == 'wrong month' then
            e.PGGame.Get_Campaign_Date_Month = function()
                return 6
            end
        end
        local reads = host.idReads
        emit(host, 'success', report)
        if host.missing then
            confirm(reads == host.idReads)
        end
        host.missing, host.seat = false, 71
        if fault == 'conflict' then
            emit(host, 'success', completion(1))
        end
    end
    local function receipt(host, fault)
        return function(e, name)
            host.calls[#host.calls + 1] = name
            host.consumed = not e.V2_BreadOrder and not e.V2_BreadPending
            if #host.calls == 1 then
                emit(host, 'success', completion(1))
                emit(host, 'round', { Round = 19 })
                host.fire()
            end
            if fault == 'throw' then
                error('lost native reply')
            end
            return fault ~= 'decline'
        end
    end
    local function june(host, e, fault)
        host.receive = receipt(host, fault)
        local m = e.TGWStrategicEventManager
        m.PlayerTurnActive = false
        host.round = fault == 'skip' and 20 or 19
        local turn = { Round = fault == 'bad round' and 20 or host.round }
        if fault == 'stock first' then
            m.EventTurnTracker, m.PlayerTurnActive = 19, true
        end
        emit(host, 'round', turn)
        m.EventTurnTracker, m.PlayerTurnActive = host.round, true
        emit(host, 'round', turn)
        if fault == 'after timer' then
            e = reload(host, e)
        elseif fault == 'late' then
            host.round = 20
        elseif fault == 'seat changed' then
            host.seat = 72
        elseif fault == 'enemy turn' then
            m.PlayerTurnActive = false
        elseif fault == 'backlog' then
            m.StoredPlayerEvents[1] = 'OTHER'
        end
        if host.fire then
            host.fire()
            host.fire()
        end
        confirm(not e.V2_BreadOrder and host.timers <= 1, fault)
        if fault == 'after delivery' then
            e = reload(host, e)
            emit(host, 'round', turn)
            e.V2_BreadDeliver()
        end
    end
    local function revisit(host, e, fault, report)
        if fault == 'old save' then
            e.V2_BreadOrder.slots.bread.version = 1
        elseif fault == 'bad save' then
            e.V2_BreadOrder.slots.bread.data.choice = 2
        elseif fault == 'other seat' then
            host.seat = 73
        end
        if fault == 'fight' or fault == 'old save' or fault == 'bad save' or fault == 'other seat' then
            e = reload(host, e)
            host.seat = 71
        end
        if fault == 'fight' then
            e = reload(host, e)
            emit(host, 'success', report)
        end
        return e
    end
    local function settled(e, host, choice)
        local saved = e.V2_BreadOrder
        emit(host, 'round', { Round = 18 })
        confirm(saved == e.V2_BreadOrder and saved.slots.bread.data.choice == choice)
        local runtime = e.V2_BreadRuntime()
        for _, kind in ipairs({ 'shown', 'closed', 'ready', 'bind' }) do
            local root = runtime.util.copy(saved)
            runtime.core.dispatch(runtime, root, { kind = kind, round = 18, seat = 72 })
            confirm(root.slots.bread.disabled, kind)
        end
    end
    local function replay(choice, fault, expected)
        local host = { round = 18, seat = 71, registered = 0, signals = {}, timers = 0, calls = {} }
        if fault == 'Sedan' then
            host.missions, host.expected = sedan, 3
        end
        local report = completion(choice)
        if fault == 'refusal' or fault == 'sync' then
            host.early = function()
                emit(host, 'success', report)
            end
        end
        local e = run(fault == 'refusal' and fault or 'ok', host)
        confirm(host.registered == 4)
        if fault == 'before payment' then
            e = reload(host, e)
        end
        -- No balance sampling after the opening quote.
        e.PGGame.Get_Player_Currency, e.PGGame.Get_Player_Strategic_Currency = error, error
        pay(host, e, report, fault)
        if expected then
            settled(e, host, choice)
        end
        emit(host, 'failed', { EventObjectType = grant })
        e = revisit(host, e, fault, report)
        june(host, e, fault)
        check_stop(host, fault)
        confirm(#host.calls == (expected and 1 or 0) and host.calls[1] == expected, fault)
        if expected then
            confirm(host.timers == 1 and host.consumed, fault)
        end
    end
    for choice, card in pairs({ [0] = 'EVENT_V2_AMIENS_CARTS', [1] = 'EVENT_V2_AMIENS_STORES' }) do
        for _, fault in ipairs({
            'Sedan',
            'stock first',
            'fight',
            'sync',
            'after timer',
            'after delivery',
            'throw',
            'decline',
        }) do
            replay(choice, fault, card)
        end
    end
    for _, fault in ipairs({
        'missing',
        'no params',
        'wrong signal',
        'failed',
        'expired',
        'refusal',
        'not bread',
        'start',
        'context',
        'no index',
        'wrong player',
        'missing player',
        'wrong month',
        'conflict',
        'skip',
        'bad round',
        'late',
        'seat changed',
        'enemy turn',
        'backlog',
        'before payment',
        'other seat',
        'old save',
        'bad save',
    }) do
        replay(0, fault)
    end
    for _, id in ipairs({ 0, 32767, 2147483648, 1.5, '71', false }) do
        local host = { round = 18, seat = id, registered = 0, signals = {} }
        local e = run('bad id', host)
        confirm(host.idReads == 1 and host.registered == 0 and not e.V2_BreadPending)
        local r, data = e.V2_BreadRuntime()
        local root = r.store.start(r, 18)
        r.core.dispatch(r, root, { kind = 'bind', round = 18, seat = id })
        confirm(root.slots.bread.disabled)
        confirm(not r.modules[1].rule.valid({ seat = id, phase = 6, choice = 0 }, data, 18, r.util))
    end
    for _, choice in ipairs({ -1, 0.5, 2, '1', false }) do
        replay(choice, 'bad index')
    end
end
