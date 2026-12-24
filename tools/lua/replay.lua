-- Standalone, no game process. Keep fixture functions separate from shipped code.
local host_fixture, confirm, fixture = dofile('tools/lua/harness.lua')
local source = 'work/game/ModTools/src/lua/'
local maps = source .. 'lua/MapScripts/'
local mod = confirm(V2_SCRIPTS)
local load, sandbox, restricted, host = host_fixture(source)
local function skirmishes()
    local collect, discover = assert(loadfile('tools/lua/discovery.lua'))()(source, load, sandbox, restricted)
    assert(loadfile('tools/lua/bridge.lua'))()(source, load, collect)
    discover()
end
if SOLO_FIELD then
    return skirmishes()
end

local start = os.clock()
local e = sandbox()
local function sample_targets()
    local ai = load(source .. 'pglua/AI/OffenseManager.lua', e)
    local candidates = { 1, 2, 3 }
    function ai.GetPriorityTargets(_)
        return candidates
    end
    math.randomseed(2109370)
    local totals = { 0, 0, 0 }
    for _ = 1, 90000 do
        local chosen = ai:GetPriorityTarget()
        totals[chosen] = totals[chosen] + 1
    end
    for i, weight in ipairs({ 5, 3, 1 }) do
        confirm(math.abs(totals[i] - weight * 10000) < 1000)
    end
    print('Shipped final AI selection, three pre-ranked entries, seed 2109370:', unpack(totals))
end
sample_targets()
local function event_pools()
    load(maps .. 'FAR_STRATEGIC_EVENTS_FACTION_01.lua', e)
    local events = e.TGWStrategicEventManager
    local function countPools(turn, active)
        events.EventTurnTracker, events.ActiveObjectiveEvents = turn, active
        local _, primary, _, secondary, choice = events:PoolViableEvents()
        return #primary, #secondary, #choice
    end
    for _, list in ipairs({ events.StrategicEventsShared, events.StrategicEventsFaction1 }) do
        for id, record in pairs(list) do
            events.StrategicEventsList[id] = record
        end
    end
    local p, s, c = countPools(6, 0)
    confirm(p == 2 and s == 16 and c == 1)
    print('Shipped event list, initial active flags at turn 6 (no progression):', p, s, c)
    local function entry(kind)
        return {
            active = true,
            startTurn = 3,
            endTurn = 6,
            eventType = kind,
            targetRegion = 4,
            requiredRegions = {
                2,
            },
        }
    end
    events.StrategicEventsList =
        { a = entry('PrimaryMission'), b = entry('Choice'), c = entry('SecondaryMission') }
    events.StartingTurn = 3
    events.ConqueredRegions = { [2] = true }
    for _, t in ipairs({
        { 2, 0, 0, 0, 0 },
        { 3, 0, 1, 1, 0 },
        { 6, 2, 1, 0, 1 },
        { 6, 1, 1, 1, 1 },
        { 7, 0, 0, 0, 0 },
    }) do
        p, s, c = countPools(t[1], t[2])
        confirm(p == t[3] and s == t[4] and c == t[5])
    end
    events.ConqueredRegions[4] = true
    p, s, c = countPools(6, 0)
    confirm(p == 0 and s == 0 and c == 1)
end
event_pools()

local function clock(g)
    local running = false
    local time, timers = 0, {}
    function g.Create_Timer()
        return {}
    end
    function g.Start_Timer(timer, repeatIt, interval, fn)
        confirm(not timer.at and interval > 0)
        timer.at, timer.fn, timer.period = time + interval, fn, repeatIt and interval
        timers[#timers + 1] = timer
        running = true
    end
    function g.Get_Timer_Remaining_Time(t)
        return confirm(t.at) - time
    end
    function g.Stop_Timer(t)
        confirm(t.at)
        t.at = nil
        running = false
        for _, timer in ipairs(timers) do
            if timer.at then
                running = true
            end
        end
    end
    local function tick(n, exclusive)
        local untilTime = time + n
        while true do
            local first
            for _, t in ipairs(timers) do
                if
                    t.at
                    and (t.at < untilTime or (not exclusive and t.at == untilTime))
                    and (not first or t.at < first.at)
                then
                    first = t
                end
            end
            if not first then
                break
            end
            time = first.at
            if first.period then
                first.at = time + first.period
            else
                g.Stop_Timer(first)
            end
            first.fn(nil, first)
        end
        time = untilTime
    end
    return tick, function()
        return running
    end, function()
        return time
    end
end
local cases = 0
local function run(human, empty, cambrai, paired)
    local g = restricted:new():get_sandbox_env()
    g.PG_Import, g.print = sandbox().PG_Import, host.print
    confirm(not g.setmetatable and not g.io and not g.os)
    local enemy, callbacks = 1 - human, 0
    local owners = { a = enemy, b = enemy, home = human, hq = enemy, neutral = 2 }
    if cambrai or paired then
        owners.extra = human
    end
    if empty then
        owners.a, owners.b = nil, nil
    end
    local ids = {
        CAPTURE_POINT_GERMAN_01_000 = 'a',
        CAPTURE_POINT_GERMAN_02_000 = 'b',
        CAPTURE_POINT_ALLIED_01_000 = 'home',
        CAPTURE_POINT_ALLIED_02_000 = 'neutral',
        CAPTURE_POINT_ALLIED_03_000 = 'extra',
        GERMAN_COMMAND_TRNCH = 'hq',
    }
    function g.Get_Instance_Name()
        return cambrai and 'V2_CAMBRAI' or 'V2_BELLEAU'
    end
    function g.Get_Object_By_Name(name)
        return owners[ids[name]] and ids[name]
    end
    function g.Get_Capture_Point_Owning_Team(ref)
        return owners[ref]
    end
    local row, nextID
    nextID = 0
    local tick, active, now = clock(g)
    local finished
    local function forward()
        callbacks = callbacks + 1
    end
    function g.require(name)
        if name == 'MapScripts.V2_Field' then
            return load(mod .. 'V2_Field.lua', g)
        end
        if name == 'TrenchTemplates.INSTANCE_TRENCH_LIST' then
            return load(source .. 'lua/TrenchTemplates/INSTANCE_TRENCH_LIST.lua', g)
        end
        confirm(name == 'MapScripts.FAR_20x22_MAP_03')
        load(maps .. 'FAR_20x22_MAP_03.lua', g)
        -- Execute stock text setup. Substitute callbacks that require simulation objects.
        for _, k in ipairs({
            'GamePhaseStarted_Handler',
            'VictoryCPCheck',
            'ServerTacticalStrategicScriptEvent_Handler',
            'MainObjectiveTimerComplete',
        }) do
            confirm(type(g[k]) == 'function')
            g[k] = forward
        end
        local m = g.Misc
        function m.ListBoxText_Add_Text()
            nextID = nextID + 1
            return nextID
        end
        function m.ListBoxText_Set_Text(group, id, text, localized)
            confirm(group == 'designerTextListBox' and id == 1 and localized == false)
            row = text
            if not active() and now() > 0 then
                finished = now()
            end
        end
        function m.ListBoxText_Set_Hidden(_, v)
            g.hidden = v
        end
        function m.TextControl_Set_Hidden(_, v)
            g.timerHidden = v
        end
        function m.Control_Begin_Flash() end
        function m.ConvertSectoTimeFormatString()
            return 'clock'
        end
        function g.Localize(id)
            return confirm(id)
        end
        function g.Replace_Tokens(id)
            return id
        end
        g.MapData.CurrentModeStringCheck = 'SKIRMISH'
        g.MapData.SideAInfo = { TeamRef = human, CPoints = { CPointsOwned = 1, CPointsMax = 3 } }
        g.MapData.SideBInfo = { TeamRef = enemy }
    end
    load(mod .. g.Get_Instance_Name() .. '.lua', g)
    local base = cambrai and 'FAR_20X22_MAP_05' or 'FAR_20X22_MAP_04'
    local function check_templates()
        confirm(g.InstanceInfo.GetBaseInstance() == base .. (cambrai and '_1918' or '_1917'))
        confirm(g.InstanceInfo.GetTxtTagInstance() == 'TEXT_' .. g.Get_Instance_Name())
        function g.Get_Is_Campaign()
            return false
        end
        function g.GetTime()
            return 456
        end
        local damage
        function g.DestroyPropsForDamagedStates(_, year)
            damage = year
        end
        g.FillTrenchDataByInstance()
        confirm(damage == 1918 and g.MapData.InstanceName == base)
        for n = 0, 2 do
            assert(g.SelectTrenchTemplatesForInstance('TrenchTemplates.INSTANCE_TRENCH_LIST', n))
            for _, key in ipairs({ 'North', 'South', 'NorthPlayer', 'SouthPlayer' }) do
                local name = g.MapData['TrenchData' .. key]
                assert(name:upper():find(base))
                assert(io.open(source .. 'lua/' .. name:gsub('%.', '/') .. '.lua')):close()
            end
        end
    end
    check_templates()
    local function check_display()
        g.SetObjectiveText()
        confirm(
            nextID == 3 and not g.hidden and g.timerHidden and row:match(cambrai and 'match starting' or 'take')
        )
    end
    check_display()
    local function send(f, data)
        local n = callbacks
        f(data)
        confirm(callbacks == n + 1)
    end
    local function take(id, who)
        owners[id] = who
        send(g.VictoryCPCheck, { CaptureEventType = 'Captured', Object = id, OwningTeamID = who })
    end
    local function event(id)
        send(g.ServerTacticalStrategicScriptEvent_Handler, { ScriptString = id })
    end
    send(g.GamePhaseStarted_Handler, { PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    confirm(not active())
    send(g.GamePhaseStarted_Handler, { PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    if empty then
        confirm(row:match('unavailable') and not active())
        return
    end
    send(g.GamePhaseStarted_Handler, { PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    local function play_pair()
        local label, exclusive, limit, early =
            paired[1], paired[2] == 'event', tonumber(paired[3]), paired[4] == '1'
        local slot = { H = 'home', J = 'extra', X = 'a', Y = 'b', N = 'neutral', Q = 'hq' }
        local team = { us = human, them = enemy, neutral = 2 }
        for i = 8, #paired, 3 do
            tick(tonumber(paired[i]) - now(), exclusive)
            take(confirm(slot[paired[i + 1]]), confirm(team[paired[i + 2]]))
        end
        tick(limit - now(), exclusive and early)
        event('SKIRMISH_MISSION_RESOLVE_Continue')
        local frozen = row
        take('a', human)
        take('home', human)
        tick(200)
        assert(row == frozen and not active(), label)
        local status = cambrai and paired[7] or paired[5]
        local expected = {
            banked = 'Bonus complete',
            early = cambrai and 'unassessed' or 'incomplete',
            incomplete = 'incomplete',
            intact = 'home line intact',
            offset = 'loss offset',
            short = 'too few',
            displaced = 'no home',
        }
        local due = status == 'banked' and tonumber(paired[6])
            or (cambrai and status ~= 'early' and 180 or limit)
        assert(
            row:find(expected[status], 1, true) and finished == due,
            label .. ' ' .. status .. ' ' .. row .. ' ' .. tostring(finished)
        )
    end
    if paired then
        play_pair()
        return
    end
    take('hq', human)
    take('neutral', human)
    take('home', enemy)
    take('home', human)
    tick(90)
    if cambrai then
        confirm(row:match('90s') and row:match('Total 2/2'))
        return function(mode)
            take('extra', enemy)
            tick(89.875)
            assert(row:match('Total 1/2'))
            if mode == 'recover' then
                take('extra', human)
            elseif mode == 'trade' then
                take('a', human)
                take('a', human)
            elseif mode == 'displaced' then
                take('a', human)
                take('b', human)
                take('home', enemy)
                assert(row:match('Regain home'))
            elseif mode == 'setup' then
                local before = callbacks
                fixture.setup_end(g.ServerTacticalStrategicScriptEvent_Handler)
                confirm(callbacks == before + 1)
            elseif mode == 'early' then
                event('HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue')
            elseif mode == 'short' then
                take('b', human)
                take('b', enemy)
            else
                error('unknown case')
            end
            tick(0.125)
            confirm(not active())
            local expected = {
                recover = 'home line intact',
                trade = 'loss offset',
                displaced = 'no home',
                setup = 'unassessed',
                early = 'unassessed',
                short = 'too few',
            }
            take('extra', human)
            send(g.MainObjectiveTimerComplete)
            assert(row:match(expected[mode]), row)
            cases = cases + 1
        end
    end
    assert(row:match('take'))
    tick(0.25)
    take('a', human)
    tick(59.875)
    assert(row:match('59/60'))
    take('a', enemy)
    take('a', human)
    tick(1)
    assert(row:match('0/60'))
    tick(29)
    take('b', human)
    tick(11)
    take('a', enemy)
    assert(row:match('11/60'))
    take('b', human)
    tick(48.875)
    assert(row:match('59/60'))
    event('HARDCHOICE_AI_CEASE_FIRE_00_Choice_01_Continue')
    assert(active())
    cases = cases + 1
    return function(mode)
        if mode == 'expire' then
            send(g.MainObjectiveTimerComplete)
        elseif mode == 'retain' then
            tick(0.125)
            take('b', enemy)
            send(g.MainObjectiveTimerComplete)
        else
            event(mode)
            take('a', human)
            tick(60)
        end
        confirm(not active())
        if mode == 'retain' then
            assert(row:match('Bonus complete'))
        else
            assert(row:match('incomplete'))
        end
    end
end
for human = 0, 1 do
    run(human, true)
    run(human, true, true)
    for _, mode in ipairs({ 'recover', 'trade', 'displaced', 'early', 'setup', 'short' }) do
        run(human, false, true)(mode)
    end
    for _, mode in ipairs({
        'expire',
        'retain',
        'SKIRMISH_MISSION_RESOLVE_Continue',
        'HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue',
        'HARDCHOICE_AI_CEASE_FIRE_00_Choice_02_Continue',
    }) do
        run(human, false)(mode)
    end
end
print(jit.version, 'objective traces:', cases + 4, 'CPU seconds:', os.clock() - start)

assert(loadfile('tools/lua/champagne.lua'))()(source, load, sandbox, restricted)

assert(loadfile('tools/lua/relief.lua'))()(mod, maps, load, sandbox, restricted, clock)

local function paired_traces()
    local n = 0
    for line in PAIRED_TRACES:gmatch('[^\n]+') do
        local parts = {}
        for v in line:gmatch('%S+') do
            parts[#parts + 1] = v
        end
        for team = 0, 1 do
            run(team, false, false, parts)
            run(team, false, true, parts)
            n = n + 2
        end
    end
    confirm(n == 88)
    print('Paired synthetic histories, two clock orders, both roles and jobs:', n)
end
paired_traces()

assert(loadfile('tools/lua/fort.lua'))()(source, load, sandbox, restricted)

skirmishes()
