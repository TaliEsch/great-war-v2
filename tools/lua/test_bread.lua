-- Isolate each candidate opening. Real host calls are never made here.
return function(trial, confirm, path)
    local intro, grant = 'EVENT_CAMPAIGN_INTRO_F1_1916', 'EVENT_SYS_INCREASE_RESEARCH_GRANT'
    local function invalid(e)
        local r, data = e.V2_BreadRuntime()
        local valid = r.modules[1].rule.valid
        for _, bad in ipairs({
            { phase = 0 },
            { phase = 6 },
            { phase = 4, extra = 0 },
            { request = data.card },
            { phase = 4, request = data.card },
            { phase = 5, request = 'OTHER' },
        }) do
            confirm(not valid(bad, data, 18, r.util))
        end
    end
    local function run(fault)
        local requests, timers = 0, 0
        local shown, closed, fire
        local function setup(e)
            local game, server = e.PG_Import('Libs.PGGame'), e.PG_Import('Libs.PGServer')
            game.Get_Instance_Name = function()
                if fault == 'opening' or fault == 'changed' and fire then
                    return 'CAMPAIGN_STRATEGIC_ALLIES_02'
                end
                return 'CAMPAIGN_STRATEGIC_ALLIES_01'
            end
            game.Get_Campaign_Date_Year = function()
                return fault == 'year' and 1917 or 1916
            end
            game.Get_Campaign_Date_Month = function()
                return fault == 'month' and 6 or 5
            end
            game.Get_Player_Faction = e.Get_Player_Faction
            game.Get_Player_Strategic_Currency = function(who)
                confirm(who == 1)
                return fault == 'gold' and 5999 or 6000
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
                confirm(name == 'EVENT_V2_AMIENS_BREAD' and not e.V2_BreadPending)
                requests = requests + 1
                shown(name)
                closed(name)
                fire()
                return fault ~= 'refusal'
            end
            e.Create_Timer = function()
                return 23
            end
            e.Start_Timer = function(handle, repeating, seconds, f)
                confirm(handle == 23 and repeating == false and seconds == 2)
                timers = timers + 1
                fire = f
            end
        end
        local e, marks = trial({
            bread = setup,
            probe = path .. 'MapScripts/V2_Bread.lua',
            round = 18,
            reload = fault == 'load',
        })
        if fault == 'load' or fault == 'opening' then
            confirm(not shown and not closed)
            return
        end
        invalid(e)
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
            shown(intro)
            closed(intro)
            shown(grant)
            closed(grant)
        end
        deliver()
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
        local offered = fault == 'ok' or fault == 'refusal'
        confirm(requests == (offered and 1 or 0) and timers <= 1 and not e.V2_BreadPending, fault)
        if offered then
            confirm(marks[#marks] == (fault == 'ok' and 'V2 bread requested' or 'V2 bread not confirmed'))
        end
    end
    for _, fault in ipairs({
        'ok',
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
        'grant first',
        'extra',
        'restart',
        'load',
        'registration',
    }) do
        run(fault)
    end
end
