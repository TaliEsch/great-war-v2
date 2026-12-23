-- Independent of the historical starts. Use coordinates checked on the editor pair.
local _, confirm, checks = dofile('tools/lua/harness.lua')
local base = confirm(FIELD_STEM)
local wood = base ~= 'V2_BELLICOURT_00'
local label = wood and base or 'Bellicourt'
local pieces = assert(tonumber(CROSSING_COUNT))
local stem = base .. '_TMP_'
local station, village, deck =
    'CAPTURE_POINT_ALLIED_01_000', 'CAPTURE_POINT_GERMAN_01_000', 'CAPTURE_POINT_GERMAN_02_000'
local west, east = 'PLAYER_COMMAND_TRENCH', 'GERMAN_COMMAND_TRNCH'
local places = {
    [station] = { -280, 8600 },
    [village] = { 320, 400 },
    [deck] = { 0, -9220 },
    [west] = { -8620, -380 },
    [east] = { 8180, 420 },
}
local second = 'CAPTURE_POINT_ALLIED_02_000'
local total = wood and 6 or 5
local claims = { station, deck, village }
local takeAllied = { station, west }
if wood then
    local coords = {}
    for value in FIELD_COORDS:gmatch('[^,]+') do
        coords[#coords + 1] = assert(tonumber(value))
    end
    confirm(#coords == 12)
    for i, k in ipairs({ west, east, station, second, village, deck }) do
        places[k] = { coords[i * 2 - 1], coords[i * 2] }
    end
    claims[4], takeAllied[3] = second, second
end
local function crossing(reply, fault, expected, collect, load)
    local t = {
        base = base,
        period = '',
        map = V2_SCRIPTS .. base .. '.lua',
        templates = CROSSING_TEMPLATES,
        imports = 'FAR_20x22_MAP_03',
    }
    t.team = { 0, 1, 2 }
    t.seconds = 900
    function t.points(refs)
        if not wood then
            refs[second] = nil
        end
        for name, ref in pairs(refs) do
            ref.easting, ref.northing = unpack(places[name])
            ref.team = t.team[ref.team + 1]
        end
        if fault == 'zero' then
            refs[east].northing = 0
        end
    end
    function t.lookup(ref, name)
        if name == station then
            if fault == 'absent' or fault == 'late' and not t.ready then
                return nil
            end
            if fault == 'changed' and t.ready then
                return { name = name, team = 0 }
            end
        elseif name == (wood and 'CAPTURE_POINT_ALLIED_03_000' or second) and fault == 'extra' then
            return { name = name, team = 0 }
        end
        return ref
    end
    local awarding, query, transfer
    function t.credit(api, seat)
        function api.Get_Player_Team_ID(id)
            return confirm(t.team[id])
        end
        local owner = api.Get_Capture_Point_Owning_Team
        function api.Get_Capture_Point_Owning_Team(ref)
            if awarding then
                assert(ref, 'missing surrender target')
                confirm(not query[ref])
                query[ref] = true
            end
            return owner(ref)
        end
        function api.Set_Capture_Point_Owning_Team(ref, player)
            confirm(
                awarding and query[ref] and player == seat and ref.team ~= t.team[seat] and not transfer[ref]
            )
            transfer[ref] = true
        end
        function api.Is_Object_Valid(ref)
            return not (fault == 'invalid' and ref.name == station)
        end
        function api.Get_Object_ID(ref)
            if type(ref) == 'number' then
                return ref
            end
            if fault == 'duplicate' and ref.name == deck then
                return village
            end
            if fault == 'changed' then
                return ref
            end
            return ref.name
        end
    end
    function t.handoff(g, seat, refs, handlers, requests)
        t.ready = true
        if fault == 'owner' then
            refs[station].team = 1
        end
        if fault == 'neutral' then
            refs[village].team = nil
        end
        function t.finish(
            advance,
            signals,
            asked,
            reads,
            rows,
            ids,
            attempts,
            rejections,
            scores,
            outcome,
            visibility,
            countTrace,
            clockTrace
        )
            local m = g.MapData
            local function check_sides()
                confirm(
                    m.InstanceName == base
                        and m.MainTimerValue == t.seconds
                        and m.CurrentModeStringCheck == 'SKIRMISH'
                )
                confirm(m.SideAInfo.TeamRef == t.team[seat] and m.SideBInfo.TeamRef == t.team[3 - seat])
            end
            check_sides()
            local function counts(human)
                confirm(
                    m.SideAInfo.CPoints.CPointsOwned == human
                        and m.SideBInfo.CPoints.CPointsOwned == total - human
                )
                confirm(m.SideAInfo.CPoints.CPointsMax == total and m.SideBInfo.CPoints.CPointsMax == total)
            end
            local function verify_handoff()
                counts(wood and 3 or seat + 1)
                for name in pairs(places) do
                    confirm(handlers[refs[name]] == g.VictoryCPCheck)
                end
                local ai = stem .. (seat == 1 and 'NORTH' or 'SOUTH') .. '_000'
                confirm(requests.LoadTrenchData == 'TrenchTemplates.' .. ai)
                if not fault and not t.award then
                    collect(seat, refs, requests, reply, t.team)
                end
            end
            verify_handoff()
            local function deploy()
                signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
                if t.deployed then
                    t.deployed()
                end
                confirm(advance(5) == 1 and asked() == 1 and #reads == 0)
                if not t.duty then
                    assert(rows[ids[1]].value:find('TEXT_' .. base, 1, true))
                end
            end
            deploy()
            local function choose_template()
                local choice = reply == 'decline' and '02' or '01'
                signals.ServerTacticalStrategicScriptEvent({
                    ScriptString = 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_' .. choice .. '_Continue',
                })
                if choice == '02' then
                    confirm(#attempts == 0 and #reads == 0)
                else
                    local file = stem .. (seat == 1 and 'SOUTH' or 'NORTH') .. '_000_PLAYER'
                    confirm(#reads == 1 and reads[1] == file and #attempts == pieces)
                    for i, r in ipairs(load(t.templates .. file .. '.lua', {})) do
                        confirm(
                            attempts[i]
                                == string.format(
                                    '%s,%.17g,%.17g,%.17g',
                                    r.ObjectType,
                                    r.Position.X,
                                    r.Position.Y,
                                    r.Facing
                                )
                        )
                    end
                end
                confirm(rejections() == (reply == 'refuse' and pieces or 0))
            end
            choose_template()
            signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
            if t.battle then
                t.battle(signals)
            end
            confirm(g.Get_Timer_Remaining_Time(m.MainTimer) == t.seconds)
            local function event(name, kind)
                local r = refs[name]
                local team = 1 - r.team
                if kind == 'Captured' then
                    r.team = team
                end
                handlers[r]({
                    Object = t.eventObject and t.eventObject(r) or r,
                    OwningTeamID = r.team,
                    TeamID = team,
                    CaptureEventType = kind,
                })
                local n = 0
                for _, p in pairs(refs) do
                    if p.team == t.team[seat] then
                        n = n + 1
                    end
                end
                counts(n)
            end
            local function check_captures()
                if t.setup then
                    return
                end
                if t.tape then
                    t.tape(g, event, advance, rows, ids, visibility)
                    counts(3)
                else
                    for _, name in ipairs(claims) do
                        event(name, 'Attacking')
                        advance(1)
                        assert(g.Is_Timer_Paused(m.MainTimer))
                        event(name, 'Captured')
                        advance(1)
                        assert(g.Is_Timer_Active(m.MainTimer))
                        event(name, 'Captured')
                        advance(1)
                        counts(wood and 3 or seat + 1)
                    end
                end
            end
            check_captures()
            local function award()
                local function decide(choice)
                    signals.ServerTacticalStrategicScriptEvent({
                        ScriptString = 'HARDCHOICE_AI_SURRENDER_00_Choice_0' .. choice .. '_Continue',
                    })
                end
                awarding, query, transfer = true, {}, {}
                decide(1)
                confirm(
                    not next(query) and not next(transfer) and #outcome == 0 and g.Is_Timer_Active(m.MainTimer)
                )
                if t.award == 'old' then
                    -- Negative control: put a declared but empty stock slot back.
                    g.Faction1Control.ControlPointsIds.CAPTURE_POINT_ALLIED_03_000 = {}
                    local ok, msg = pcall(decide, 2)
                    assert(
                        not ok and type(msg) == 'string' and msg:find('missing surrender target', 1, true),
                        tostring(msg)
                    )
                    return
                end
                if t.award == 'exchange' then
                    awarding = false
                    event(station, 'Captured')
                    event(deck, 'Captured')
                    awarding = true
                end
                -- Exercise the direct decision on the six-point stock map.
                -- Keep the ordinary signal as control and withhold the later
                -- ownership callbacks in both paths. No simulated point edits
                -- inside the request itself.
                local earned
                local function verify_transfer()
                    if t.setup then
                        confirm(
                            g.ServerTacticalStrategicScriptEvent_Handler
                                == signals.ServerTacticalStrategicScriptEvent
                        )
                        local function sides()
                            return m.SideAInfo, m.SideBInfo
                        end
                        local duration = g.Phase01_ObjectiveObjects.MainObjective.main_timer_count
                        confirm(duration == t.seconds, 'setup seconds=' .. tostring(duration))
                        local victory = load('tools/lua/V2_TESTVictory.lua', g)
                        local accept
                        accept, earned = victory(sides, load('tools/lua/V2_TESTSweep.lua', g))
                        advance(60)
                        accept()
                        confirm(not pcall(accept) and not earned())
                    else
                        decide(2)
                    end
                    awarding = false
                    confirm(m.Override_Victory and m.Override_Victory_Value == 7 and #outcome == 0)
                    for _, ref in pairs(refs) do
                        confirm(query[ref] and (transfer[ref] == true) == (ref.team ~= t.team[seat]))
                    end
                end
                verify_transfer()
                if t.award == 'silent' or t.award == 'undelivered' then
                    advance(1)
                    counts(wood and 3 or seat + 1)
                    confirm(#outcome == 0 and g.Is_Timer_Active(m.MainTimer))
                    confirm(not earned or not earned())
                    return
                end
                local function settle_award()
                    scores[seat] = 400
                    for ref in pairs(transfer) do
                        event(ref.name, 'Captured')
                    end
                    counts(total)
                    advance(0)
                    confirm(
                        #outcome == 4
                            and outcome[1] == 'scale:' .. seat .. ':7'
                            and outcome[2] == 'scale:' .. (3 - seat) .. ':7'
                    )
                    confirm(outcome[3] == 'win:' .. t.team[seat] .. ':2')
                end
                settle_award()
                confirm(not earned or earned())
            end
            if t.award then
                return award()
            end
            local function settle_battle()
                local winner = reply == 'decline' and 3 - seat or seat
                scores[winner] = 400
                if reply == 'refuse' then
                    advance(g.Get_Timer_Remaining_Time(m.MainTimer))
                else
                    for _, name in ipairs(winner == 1 and { village, deck, east } or takeAllied) do
                        event(name, 'Captured')
                    end
                    advance(0)
                end
                confirm(#outcome == 4 and outcome[3] == 'win:' .. t.team[winner] .. ':2')
                if t.compare then
                    t.compare(rows[ids[1]].value, countTrace, clockTrace)
                end
                if t.result then
                    t.result(
                        asked(),
                        table.concat(reads, '/'),
                        table.concat(attempts, '/'),
                        rejections(),
                        requests.LoadGameplayData,
                        requests.LoadTrenchData,
                        table.concat(outcome, '/')
                    )
                end
            end
            settle_battle()
        end
    end
    if expected then
        checks.expect_stop(t, fault, function(s)
            return s:find(label .. ': ' .. expected, 1, true)
        end)
    end
    return t
end
return function(fixture, source, load, seeds, collect)
    local function make(reply)
        return crossing(reply, nil, nil, function() end, load)
    end
    local function play(t, seat, reply)
        fixture(source, load, base, seat, false, seeds[1], true, nil, reply, t)
    end
    local lobby = assert(loadfile('tools/lua/lobby.lua'))()
    lobby(make, play)
    if REHEARSE_DUTY then
        confirm(wood and not SOLO_FIELD)
        local duty = assert(loadfile('tools/lua/wood_duty.lua'))()
        duty(make, function(t, seat, reply)
            fixture(source, load, base, seat, false, seeds[1], not t.duty, nil, reply, t)
        end)
    end
    if OBSERVE_START then
        local verify = assert(loadfile('tools/lua/observe_start.lua'))()
        verify(make, play)
    end
    for seat = 1, 2 do
        local function run(reply, fault, expected)
            fixture(
                source,
                load,
                base,
                seat,
                false,
                seeds[1],
                true,
                nil,
                reply,
                crossing(reply, fault, expected, collect, load)
            )
        end
        for _, reply in ipairs({ 'accept', 'decline', 'refuse' }) do
            run(reply)
            run(reply, 'late')
            local swapped = crossing(reply, nil, nil, collect, load)
            swapped.team = { 1, 0, 2 }
            fixture(source, load, base, seat, false, seeds[1], true, nil, reply, swapped)
        end
        local function wrapped(fault, expected)
            local t = crossing('accept', fault, expected, function() end, load)
            t.wrapped, t.badName = true, fault == 'badName'
            fixture(source, load, base, seat, false, seeds[1], true, nil, 'accept', t)
        end
        wrapped()
        wrapped('late')
        for fault, reason in pairs({
            invalid = 'absent',
            neutral = 'owner',
            changed = 'changed',
            badName = 'identity',
        }) do
            wrapped(fault, reason)
        end
        local modes = { 'native', 'exchange', 'silent', 'old' }
        if wood then
            modes[5], modes[6] = 'setup', 'undelivered'
        end
        for _, mode in ipairs(modes) do
            local t = crossing('decline', nil, nil, collect, load)
            t.award = mode
            if mode == 'setup' or mode == 'undelivered' then
                t.seconds, t.setup = 1800, true
                t.settings = { match_time_minutes = 30, map_weather_index = 1 }
            end
            fixture(source, load, base, seat, false, seeds[1], true, nil, 'decline', t)
        end
        for fault, reason in pairs({
            zero = 'start',
            invalid = 'absent',
            absent = 'absent',
            duplicate = 'identity',
            changed = 'changed',
            neutral = 'owner',
            owner = 'owner',
            extra = 'extra',
        }) do
            run('decline', fault, reason)
        end
    end
    print(
        label
            .. ': 18 skirmish starts through settlement, 16 invalid setups stopped; '
            .. (wood and '12' or '8')
            .. ' surrender probes; 64 lobby cases; 4 wrapped starts + 8 invalid; pieces per bank: '
            .. pieces
    )
end
