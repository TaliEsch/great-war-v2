-- Control: the documented new skirmish, not a substitute layout for any field.
-- Distinguish the sample map's explicit credits from native build expenses.
local _, confirm, checks = dofile('tools/lua/harness.lua')
local sample = 'PUB_20x25_MAP_01_00'
local folder = 'work/game/SampleMods/SkirmishTestMap/Data/luaversions/current/lua/'
local unknown = 'V2_UNLISTED_FIXTURE'
local function probe(base, late, flat)
    local t = { base = base, period = '', late = late, flat = flat, errors = 0 }
    if base == sample then
        t.map = folder .. 'MapScripts/' .. base .. '.lua'
        t.templates = folder .. 'TrenchTemplates/'
    else
        confirm(base == unknown)
        function t.log(s)
            if
                s:find('^ERROR: Look into since Instance%.Get')
                or s:find('^ERROR: After Using InstanceInfo%.')
                or s:find('^ERROR: Resetting by Using Get_Instance_Name')
            then
                t.errors = t.errors + 1
                return true
            end
        end
    end
    -- Object names appear at t=0 or after module evaluation but before Start.
    function t.lookup(ref, name)
        if name:match('^CAPTURE_POINT_') and t.late and not t.ready then
            return nil
        end
        return ref
    end
    function t.handoff(g, seat, refs, handlers, requests)
        t.ready = true
        t.finish = function(advance, signals, asked, reads, rows, ids, attempts, rejections)
            local m = g.MapData
            local function check_points()
                confirm(m.InstanceName == base and m.MainTimerValue == 900)
                for _, s in ipairs({ m.SideAInfo, m.SideBInfo }) do
                    local own = late and 1 or 3
                    confirm(s.CPoints.CPointsOwned == own and s.CPoints.CPointsMax == 2 * own)
                    confirm(handlers[s.CTrenchObjRef] == g.VictoryCPCheck)
                end
                for key, r in pairs(refs) do
                    if key:find('^CAPTURE_POINT_') then
                        confirm(g.Get_Object_By_Name(key) == r and (handlers[r] ~= nil) == not late)
                    end
                end
            end
            check_points()
            local function check_load()
                local loc = m.SideBInfo.CTrenchMapLoc
                local ai = requests.LoadTrenchData
                if flat then
                    confirm(not loc and not ai)
                else
                    confirm(loc == (seat == 1 and 'NORTH' or 'SOUTH'))
                    local stem = base == sample and sample or 'FAR_20x22_MAP_03'
                    confirm(ai == 'TrenchTemplates.' .. stem .. '_TMP_' .. loc .. '_000')
                end
            end
            check_load()
            confirm(#reads == 0)
            signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
            confirm(asked() == 0)
            advance(5)
            if base == unknown then
                confirm(#reads == 0 and not m.UsePLayerTenchData and asked() == 0)
                confirm(
                    m.TrenchDataNorth == m.TrenchDataNorthPlayer
                        and m.TrenchDataSouth == m.TrenchDataSouthPlayer
                )
                confirm(t.errors == 4 and rows[ids[1]].value:find('ERR See InstanceInfo.lua', 1, true))
                return
            end
            local function verify_cost(n)
                local failed = t.reply == 'refuse' and n or 0
                confirm(
                    #attempts == n
                        and rejections() == failed
                        and t.writes == n + failed
                        and t.balance == n - failed
                )
            end
            local function choose_template()
                confirm(m.UsePlayerTrenchData and asked() == 1)
                local n = seat == 1 and 160 or 172
                local choice = t.reply == 'decline' and '02' or '01'
                signals.ServerTacticalStrategicScriptEvent({
                    ScriptString = 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_' .. choice .. '_Continue',
                })
                if choice == '02' then
                    confirm(#reads == 0 and #attempts == 0 and t.writes == 0)
                    return
                end
                confirm(
                    #reads == 1
                        and reads[1]
                            == sample .. '_TMP_' .. (seat == 1 and 'SOUTH' or 'NORTH') .. '_000_PLAYER'
                )
                verify_cost(n)
            end
            choose_template()
        end
    end
    function t.credit(api, seat, reply)
        t.reply, t.balance, t.writes = reply, 0, 0
        api.Get_Default_Attribute_Value = function(_, key)
            confirm(key == 'TACTICALPRICE')
            return 1
        end
        api.Get_Player_Currency = function(id)
            confirm(id == seat)
            return t.balance
        end
        api.Set_Player_Currency = function(id, value)
            confirm(id == seat and math.abs(value - t.balance) == 1)
            t.balance, t.writes = value, t.writes + 1
        end
    end
    return t
end
-- Stock mechanics on the official sample's *own* inputs; no credits.
local function localProbe(reply, fault, expected, load, collect)
    local t = {
        base = sample,
        period = '',
        map = 'tools/lua/local_field.lua',
        templates = folder .. 'TrenchTemplates/',
        imports = 'FAR_20x22_MAP_03',
        flat = fault == 'zero',
    }
    local first, second = 'CAPTURE_POINT_ALLIED_01_000', 'CAPTURE_POINT_ALLIED_02_000'
    function t.lookup(ref, name)
        if name == first then
            if fault == 'absent' or fault == 'late' and not t.ready then
                return nil
            end
            if fault == 'changed' and t.ready then
                return { name = name, team = 0 }
            end
        elseif name == 'CAPTURE_POINT_GERMAN_03_000' and fault == 'extra' then
            return { name = name, team = 1 }
        end
        return ref
    end
    function t.credit(api)
        -- No currency functions: any script credit/debit must fail.
        function api.Is_Object_Valid(obj)
            return not (fault == 'invalid' and obj.name == first)
        end
        function api.Get_Object_ID(obj)
            if type(obj) == 'number' then
                return obj
            end
            if fault == 'duplicate' and obj.name == second then
                return first
            end
            if fault == 'changed' then
                return obj
            end
            return obj.name
        end
        if fault == 'teams' then
            api.Get_Player_Team_ID = function()
                return 0
            end
        end
        if fault == 'instance' then
            api.Get_Instance_Name = function()
                return unknown
            end
        end
    end
    local skips = 0
    local exclusions = {
        ['Spur/Balloon object skipped'] = true,
        ['barbwire or razorwire skipped'] = true,
        ['Allied Artillery skipped'] = true,
        ['German Artillery skipped'] = true,
    }
    function t.log(s)
        if exclusions[s:match('^Unable to construct [%w_]+, provided error: (.+)$')] then
            skips = skips + 1
            return true
        end
    end
    function t.handoff(g, seat, refs, handlers, requests)
        t.ready = true
        if fault == 'owner' then
            refs[first].team = 1
        end
        if fault == 'neutral' then
            refs[first].team = nil
        end
        if fault then
            return
        end
        t.finish = function(advance, signals, asked, reads, rows, ids, attempts, rejections)
            local m = g.MapData
            local function check_map()
                confirm(
                    m.InstanceName == sample
                        and m.MainTimerValue == 900
                        and m.CurrentModeStringCheck == 'SKIRMISH'
                )
                for _, s in ipairs({ m.SideAInfo, m.SideBInfo }) do
                    confirm(s.CPoints.CPointsOwned == 3 and s.CPoints.CPointsMax == 6)
                end
                for _, obj in pairs(refs) do
                    confirm(handlers[obj] == g.VictoryCPCheck)
                end
            end
            check_map()
            local function check_templates()
                local north, south =
                    'TrenchTemplates.' .. sample .. '_TMP_NORTH_000',
                    'TrenchTemplates.' .. sample .. '_TMP_SOUTH_000'
                confirm(requests.LoadTrenchData == (seat == 1 and north or south))
                confirm(m.TrenchDataNorth == north and m.TrenchDataSouth == south)
                confirm(
                    m.TrenchDataNorthPlayer == north .. '_PLAYER'
                        and m.TrenchDataSouthPlayer == south .. '_PLAYER'
                )
            end
            check_templates()
            collect(seat, refs, requests)
            signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
            confirm(advance(5) == 1 and asked() == 1 and #reads == 0)
            assert(rows[ids[1]].value:find('TEXT_NAME_PUB_20X25_MAP_01_00_CLN', 1, true))
            local choice = reply == 'decline' and '02' or '01'
            signals.ServerTacticalStrategicScriptEvent({
                ScriptString = 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_' .. choice .. '_Continue',
            })
            if choice == '02' then
                confirm(#attempts == 0 and #reads == 0 and skips == 0)
            else
                local function check_attempts()
                    local file = sample .. '_TMP_' .. (seat == 1 and 'SOUTH' or 'NORTH') .. '_000_PLAYER'
                    confirm(#reads == 1 and reads[1] == file)
                    local n = 0
                    for _, r in ipairs(load(t.templates .. file .. '.lua', {})) do
                        if
                            r.ObjectType:match('^FIRING_TRENCH_BASIC')
                            or r.ObjectType:match('^COMMUNICATION_TRENCH_')
                            or r.ObjectType:match('^TRENCH_RESERVE_BUNKER')
                        then
                            n = n + 1
                            confirm(
                                attempts[n]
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
                    confirm(n == #attempts and n == (seat == 1 and 55 or 69))
                    confirm(n + skips == (seat == 1 and 160 or 172))
                end
                check_attempts()
            end
            confirm(rejections() == (reply == 'refuse' and #attempts or 0))
            signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
            confirm(g.Get_Timer_Remaining_Time(m.MainTimer) == 900)
        end
    end
    if fault then
        checks.expect_stop(t, fault, function(s)
            return s:match('probe: ' .. expected .. '$')
        end)
    end
    return t
end
return function(fixture, source, load, seeds, collect)
    local failed = 0
    for seat = 1, 2 do
        local function run(p, reply)
            fixture(source, load, p.base, seat, false, seeds[1], true, nil, reply, p)
        end
        for _, reply in ipairs({ 'accept', 'decline', 'refuse' }) do
            run(localProbe(reply, nil, nil, load, collect), reply)
        end
        for fault, expected in pairs({
            late = 'absent',
            absent = 'absent',
            invalid = 'absent',
            extra = 'extra',
            changed = 'changed',
            duplicate = 'duplicate',
            owner = 'owner',
            neutral = 'owner',
            zero = 'start',
            reversed = 'start',
            teams = 'teams',
            instance = 'instance',
        }) do
            fixture(
                source,
                load,
                sample,
                seat,
                fault == 'reversed',
                seeds[1],
                true,
                nil,
                'decline',
                localProbe('decline', fault, expected)
            )
            failed = failed + 1
        end
        for _, base in ipairs({ sample, unknown }) do
            run(probe(base, true), 'decline')
            run(probe(base, false, true), 'decline')
            run(probe(base, false), 'decline')
        end
        for _, side in ipairs({ 'NORTH', 'SOUTH' }) do
            local file = folder .. 'TrenchTemplates/' .. sample .. '_TMP_' .. side .. '_000'
            local function bytes(suffix)
                local f = assert(io.open(file .. suffix .. '.lua', 'rb'))
                local v = f:read('*a')
                f:close()
                return v
            end
            confirm(bytes('') == bytes('_PLAYER'))
        end
        for _, reply in ipairs({ 'accept', 'refuse' }) do
            run(probe(sample, false), reply)
        end
    end
    confirm(failed == 24)
    print('Sample local probe: 6 startups; refusals 55/69; invalid setups stopped before handoff:', failed)
    print('New-field controls: 10 sample + 6 unlisted; late controls and Y=0 omitted; sample credits 160/172')
end
