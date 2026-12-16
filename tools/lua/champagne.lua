-- Baseline only: exercise the shipped historical phase callback, signal and
-- managers. No mod or game process involved. Engine calls are test doubles.
local _, confirm = dofile('tools/lua/harness.lua')
return function(source, load, sandbox, restricted)
    local stem = 'FAR_HSTY_1915_SCND_CHMPGN01'
    local general = 'Champgn01_AirSuperiority_Allied'
    local variants = { general, general .. '_Anti_Harassment', general .. '_Anti_Balloon' }
    local function noop() end
    local engine = sandbox()
    engine.PG_Print = noop
    local guard = engine.PG_Require('Utils.UniqueGuard')
    guard.Get_Stored_Value, guard.Store_Value = noop, noop
    local utils = load(source .. 'pglua/Utils/PGUtils.lua', engine)
    engine.PG_Require('Utils.PGUtils').Deep_Copy = utils.Deep_Copy
    local events = load(source .. 'pglua/AI/EventManager.lua', engine)
    local abilities = load(source .. 'pglua/AI/AbilityManager.lua', engine)
    local function public(lib)
        local result = {}
        for _, name in ipairs(lib[1]) do
            result[name] = confirm(lib[name])
        end
        return result
    end
    local game, server = engine.PG_Require('Libs.PGGame'), engine.PG_Require('Libs.PGServer')
    local misc = engine.PG_Require('Design.Misc')
    function misc.TableContains(t, val)
        for _, item in pairs(t) do
            if val == item then
                return true
            end
        end
        return false
    end
    function misc.GetPosition(obj)
        return { x = obj, y = 0 }
    end
    function game.Get_Object_By_ID(id)
        return id
    end
    function game.Get_Object_By_Name(name)
        return name
    end
    function game.Get_Object_Owner_Player(obj)
        return obj.owner
    end
    function game.Get_Object_Type_Name(obj)
        return obj.kind
    end
    function game.Is_Object_Valid(obj)
        return obj ~= nil
    end
    local function env()
        local g = restricted:new():get_sandbox_env()
        g.print = noop
        g.PG_Import = sandbox().PG_Import
        return g
    end
    local map, ai = env(), env()
    map.Get_Object_By_Name = game.Get_Object_By_Name
    function map.Get_Instance_Name()
        return 'FAR_HSTY_1915_Second_Champagne'
    end
    load(source .. 'lua/MapScripts/' .. stem .. '.lua', map)
    local import = ai.PG_Import
    function ai.PG_Import(name)
        if name == 'AI.EventManager' then
            return public(events)
        end
        if name == 'AI.AbilityManager' then
            return public(abilities)
        end
        return import(name)
    end
    function ai.require(name)
        if name == 'AI.AICommon' or name == 'AI.data.ModCompanyData' then
            return {}
        end
        confirm(name == 'AI.data.' .. stem .. '_data' or name == 'AI.data.EVENT_LIBRARY')
        return load(source .. 'lua/' .. name:gsub('%.', '/') .. '.lua', ai)
    end
    load(source .. 'lua/AI/TGWAI.lua', ai)
    ai.LoadGameplayData('AI.data.' .. stem .. '_data')
    local stock = ai.AIData
    -- Only the three events under test, not the unrelated mission scheduler.
    local selected = {}
    for id, ev in pairs(stock.Events) do
        if misc.TableContains(variants, ev.Name) then
            selected[id] = ev
        end
    end
    stock.Events = selected
    local timer = engine.PG_Require('Design.Timer')
    local def = confirm(selected.CHAMPGN01_AIR_SUPERIORITY_ALLIED)
    local chance = def.Triggers[2].TriggerChance
    confirm(chance == 0.5 and def.Triggers[3].Time == 180)
    confirm(#def.Actions == 1 and def.Actions[1].MaxFires == 1)
    local cases = 0
    -- Replay one unmodified stock event. The doubles control engine inputs,
    -- not the listener, scheduling code, or the delayed validation callback.
    local function scenario(q)
        cases = cases + 1
        local s = {
            roll = chance,
            supply = 300,
            scheduled = {},
            checks = {},
            attempts = {},
            successes = 0,
            chanceDraws = 0,
            delayDraws = 0,
            targetDraws = 0,
            invalid = {},
            cooldowns = {},
        }
        local now, queue, enables = 0, {}, {}
        local data = utils.Deep_Copy(stock)
        data.Managers = { EventManager = ai.EventManager, AbilityManager = ai.AbilityManager }
        data.ArtilleryBlockedCompanies, data.ActiveEnemyAirMissions = {}, {}
        data.AIPlayer, data.Currency_AirSupportMinimum = 'ai', 300
        data.AttackTargets = { HQTrench = 'HQ' }
        engine.math = {
            floor = math.floor,
            random = function(a, b)
                if not a then
                    s.chanceDraws = s.chanceDraws + 1
                    return s.roll
                end
                confirm(a == 1)
                if b == 1 then
                    s.targetDraws = s.targetDraws + 1
                    return a
                end
                confirm(b == 16)
                s.delayDraws = s.delayDraws + 1
                return a + math.floor(q * b / 16)
            end,
        }
        function game.Is_Object_Valid(obj)
            return obj ~= nil and not s.invalid[obj]
        end
        function game.Get_Player_Currency()
            return s.supply
        end
        function server.Create_Reinforcement(player, kind, target, _, _, reason)
            confirm(player == 'ai' and kind == 'COMPANY_AIRCRAFT_FRENCH_AIR_SUPERIORITY')
            table.insert(s.attempts, { time = now, target = target })
            if s.fail then
                reason[0] = 'fixture failure'
                return nil
            end
            s.successes = s.successes + 1
            return true
        end
        function timer.Create(_, _)
            return {
                Start = function(_, repeated, delay, cb, arg)
                    confirm(not repeated)
                    local action = arg.action ~= nil
                    if action then
                        confirm(arg.self.Name == general)
                        table.insert(s.scheduled, now + delay)
                    else
                        confirm(delay == 180 and arg.self.Event.Name == general)
                        table.insert(s.cooldowns, now)
                    end
                    queue[#queue + 1] = { at = now + delay, cb = cb, arg = arg, action = action }
                end,
            }
        end
        function s.advance(t, beforeTimers)
            confirm(t >= now)
            while #queue > 0 do
                table.sort(queue, function(a, b)
                    return a.at < b.at
                end)
                if queue[1].at > t or (beforeTimers and queue[1].at == t) then
                    break
                end
                local pending = table.remove(queue, 1)
                now = pending.at
                if pending.action then
                    table.insert(s.checks, now)
                end
                pending.cb(pending.arg)
            end
            now = t
        end
        local creation
        function game.Register_Global_Signal(signal, cb, arg)
            if signal == 'ServerObjectCreationEvent' then
                creation = function(obj)
                    cb({ ObjectID = obj }, arg)
                end
            end
        end
        local em = ai.EventManager
        em:Init(data)
        ai.AbilityManager:Init(data)
        em.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' }, { self = em })
        confirm(#em.Events == 3 and #em.Signals.AIR_MISSION_LAUNCHED == 3)
        s.events = {}
        for _, event in ipairs(em.Events) do
            s.events[event.Name] = event
        end
        s.triggers = s.events[general].Triggers
        map.MapData.CurrentPhase = 0
        map.MapData.SideBInfo.PlayerRef = 'ai'
        function map.Send_AI_Function_Call(player, cmd, arg)
            confirm(player == 'ai' and cmd == 'AISetEventEnabled')
            if misc.TableContains(variants, arg.Event) then
                enables[#enables + 1] = { arg.Event, map.MapData.CurrentPhase }
                ai[cmd](arg)
            end
        end
        local function phases(first, last)
            for count = first, last do
                map.SBA_UpgradeList.CurrentSBACount = count
                map.SBAPhaseCheck()
            end
        end
        phases(0, 5)
        confirm(#enables == 0 and map.MapData.CurrentPhase == 2)
        function s.enable()
            phases(6, 9)
            confirm(#enables == 1 and enables[1][1] == general and enables[1][2] == 3)
        end
        function s.signal(kind, target, owner)
            -- A and B represent distinct returns from the configured lookup.
            data.Allocations.PreBattle.SpawnTarget = target or 'A'
            creation({ kind = 'COMPANY_AIRCRAFT_GERMAN_' .. kind, owner = owner or 'human' })
        end
        function s.expect(a, b, c, d)
            confirm(#s.scheduled == a and #s.checks == b and #s.attempts == c and s.successes == d)
            confirm(s.delayDraws == a and s.targetDraws == b and #s.cooldowns == a)
        end
        return s
    end

    -- Exact discrete-event simulator. Never narrow a live action here. Only
    -- transform the *observed* timer rank after the stock trace has finished.
    local ledger = {}
    local function simulate(kind, shift)
        local base, proposed = {}, {}
        local sum, squares = 0, 0
        local function observed_delay(q)
            local s = scenario(q)
            s.enable()
            s.signal(kind, 'A', 'ai')
            s.signal('NOT_A_MISSION')
            s.advance(200)
            s.expect(0, 0, 0, 0)
            confirm(s.chanceDraws == 0)
            s.signal(kind)
            confirm(s.events[variants[2]].Triggers[2].ReadyStatus)
            confirm(
                s.events[variants[3]].Triggers[2].ReadyStatus
                    == (kind == 'BALLOON_BUSTING' or kind == 'AIR_SUPERIORITY')
            )
            confirm(not s.triggers[2].ReadyStatus and not s.triggers[3].ReadyStatus)
            s.advance(400)
            s.expect(1, 1, 1, 1)
            confirm(s.chanceDraws == 1 and s.triggers[3].ReadyStatus)
            confirm(s.attempts[1].time == s.checks[1] and s.attempts[1].target == 'A')
            local delay = s.checks[1] - 200
            confirm(delay == 31 + q)
            return delay
        end
        for q = 0, 15 do
            local delay = observed_delay(q)
            local alt = shift == 0 and delay or 35 + shift + math.floor((delay - 31) / 2)
            base[q + 1], proposed[q + 1] = delay, alt
            sum, squares = sum + alt, squares + alt * alt
        end
        local mean = sum / 16
        confirm(mean == 38.5 + shift and squares / 16 - mean ^ 2 == (shift == 0 and 21.25 or 5.25))
        local peak = 0
        for cutoff = 30, 46 do
            -- cutoff is deadline minus visibility lag, not a sighting.
            local function mass(t)
                local count = 0
                for _, d in ipairs(t) do
                    if d <= cutoff then
                        count = count + 1
                    end
                end
                return count * chance / 16
            end
            local delta = mass(proposed) - mass(base)
            peak = math.max(peak, math.abs(delta))
            if cutoff == 38 then
                confirm(mass(base) == 0.25 and delta == -shift / 16)
            end
            if cutoff == 30 or cutoff == 46 then
                confirm(delta == 0)
            end
        end
        confirm(peak == (shift == 0 and 0 or 0.25))
        ledger[kind] = proposed
        print('D4 schedule-only model', kind, 'mean', mean, 'peak absolute mass change', peak)
    end
    local function check_bands()
        simulate('HARASSMENT', 4)
        simulate('BALLOON_BUSTING', -4)
        simulate('AIR_SUPERIORITY', -4)
        simulate('BOMBING_RUN', 0)
        for d = 31, 46 do
            local count = 0
            for _, kind in ipairs({ 'HARASSMENT', 'AIR_SUPERIORITY' }) do
                for _, v in ipairs(ledger[kind]) do
                    if v == d then
                        count = count + 1
                    end
                end
            end
            confirm(count == 2) -- pooled distribution for equal shares of the bands
        end
    end
    check_bands()

    local function trigger_boundaries()
        local s = scenario(0)
        s.signal('HARASSMENT')
        s.advance(120)
        s.expect(0, 0, 0, 0)
        s.enable()
        s.advance(151)
        s.expect(1, 1, 1, 1)
        s.signal('BALLOON_BUSTING')
        s.advance(330)
        s.expect(2, 1, 1, 1)
        s.advance(331)
        s.expect(2, 2, 2, 2)
        confirm(s.cooldowns[1] == 120 and s.cooldowns[2] == 300 and s.checks[1] == 151 and s.checks[2] == 331)
        s = scenario(0)
        s.enable()
        s.roll = 0.5001
        s.signal('HARASSMENT')
        s.advance(400)
        s.expect(0, 0, 0, 0)
        confirm(s.triggers[2].ReadyStatus)
        s.roll = 0.5
        s.signal('HARASSMENT', 'B')
        s.advance(431)
        s.expect(1, 1, 1, 1)
        confirm(s.attempts[1].target == 'B' and s.chanceDraws == 2)
    end
    trigger_boundaries()
    local function failed_action()
        for _, case in ipairs({ 'poor', 'invalid', 'empty', 'fail' }) do
            local s = scenario(0)
            s.enable()
            s.signal('HARASSMENT')
            s.advance(30)
            if case == 'poor' then
                s.supply = 299
            elseif case == 'invalid' then
                s.invalid.A = true
            elseif case == 'empty' then
                s.events[general].Targets = {}
            else
                s.fail = true
            end
            s.advance(31)
            if case == 'empty' then
                s.expect(1, 1, 1, 1)
                confirm(s.attempts[1].target == 'HQ')
            elseif case == 'fail' then
                s.expect(1, 1, 1, 0)
            else
                s.expect(1, 1, 0, 0)
            end
        end
    end
    failed_action()
    local function replacement()
        -- Synthetic replacement at t=37: hold ordering fixed (timer first).
        -- Project the later lookup using actual stock results indexed by time.
        for _, change in ipairs({ 'replace', 'invalidate', 'same' }) do
            local results = {}
            for q = 0, 15 do
                local s = scenario(q)
                s.enable()
                s.signal('HARASSMENT')
                s.advance(37)
                s.invalid.B = change == 'invalidate'
                s.signal('HARASSMENT', change == 'same' and 'A' or 'B')
                s.advance(46)
                local due = s.checks[1]
                confirm(due == 31 + q and s.triggers[2].ReadyStatus)
                local attempt = s.attempts[1]
                results[due] = attempt and attempt.target or false
                if change == 'invalidate' and due > 37 then
                    s.expect(1, 1, 0, 0)
                else
                    s.expect(1, 1, 1, 1)
                    confirm(attempt.target == ((due <= 37 or change == 'same') and 'A' or 'B'))
                end
            end
            local function compare_delays()
                local changed = 0
                for i, d in ipairs(ledger.HARASSMENT) do
                    if results[30 + i] ~= results[d] then
                        changed = changed + 1
                    end
                end
                confirm(changed == (change == 'same' and 0 or 7))
            end
            compare_delays()
        end
    end
    replacement()
    local function ordering()
        for _, signalFirst in ipairs({ true, false }) do
            local s = scenario(0)
            s.enable()
            s.signal('HARASSMENT')
            s.advance(180, signalFirst)
            confirm(s.triggers[3].ReadyStatus == not signalFirst)
            s.signal('HARASSMENT')
            s.advance(226)
            s.expect(2, 2, 2, 2)
            confirm(s.checks[2] == 211 and s.cooldowns[2] == 180)
        end
    end
    ordering()
    print('Champagne stock scenarios:', cases, 'mode:', D4_MODE)
    assert(D4_MODE == 'stock' or D4_MODE == 'data', 'candidate binding checks required before use')
end
