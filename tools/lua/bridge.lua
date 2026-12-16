-- Exercise the bridge between shipped script subsystems, not just the user callbacks.
-- Allowlist two user modules, the stock map and two indexes and one player template. Stub the native timer
-- queue; keep the shipped Lua registrations, callback protection and rescheduling.
local _, confirm = dofile('tools/lua/harness.lua')
local function noop() end
local function identity(x)
    return x
end
local function timer_queue(host, modules)
    host.PG.TempCString = {}
    host.PG_Verify_PG_Type = function(t, k)
        confirm(t.PGType == k)
        return true
    end
    host.PG_Get_CObject = identity
    modules['Utils.PGType'] = {
        Create_CType = function(kind, _, init)
            return {
                new = function()
                    local ref = { PGType = kind }
                    init(ref)
                    return ref
                end,
            }
        end,
    }
    modules['Libs.PGGame.String'] = {
        CString_To_LuaString = function(s)
            return s.value
        end,
    }
    local c, pending, now, order, untilTime, current = {}, {}, 0, 0, 0, nil
    modules['Libs.C.CTimers'] = c
    function c.LuaAPI_Create_Timer(_, id)
        return id
    end
    function c.LuaAPI_Start_Timer(timer, delay)
        confirm(not pending[timer] and delay > 0)
        order = order + 1
        pending[timer] = { at = now + delay, order = order }
    end
    function c.LuaAPI_Stop_Timer(timer)
        pending[timer] = nil
    end
    function c.LuaAPI_Is_Timer_Active(timer)
        return pending[timer] and pending[timer].at ~= nil
    end
    function c.LuaAPI_Is_Timer_Paused(timer)
        return pending[timer] and pending[timer].paused ~= nil
    end
    function c.LuaAPI_Pause_Timer(timer)
        local t = confirm(pending[timer])
        t.paused, t.at = t.at - now, nil
    end
    function c.LuaAPI_Resume_Timer(timer)
        local t = confirm(pending[timer])
        t.at, t.paused = t.paused + now, nil
    end
    function c.LuaAPI_Timeout_Timer_Now(timer)
        local t = confirm(pending[timer])
        t.at, t.paused = now, nil -- next scheduler update
    end
    function c.LuaAPI_Get_Timer_Remaining_Time(timer)
        local t = pending[timer]
        if t then
            return t.paused or t.at - now
        end
    end
    function c.LuaAPI_Load_Next_Timer()
        local nextItem, best
        for timer, item in pairs(pending) do
            if
                item.at
                and item.at <= untilTime
                and (not best or item.at < best.at or (item.at == best.at and item.order < best.order))
            then
                nextItem, best = timer, item
            end
        end
        if not best then
            return false
        end
        now, current, pending[nextItem] = best.at, nextItem.UniqueIDString, nil
        return true
    end
    function c.LuaAPI_Get_Loaded_Timer_Identifier(_, out)
        out.value = current
    end
    return function(dt)
        untilTime = now + dt
        local lib = modules['Libs.Timers']
        lib.Timer_Update_Handler()
        now = untilTime
        local count = 0
        for _, entry in pairs(lib.Get_Registered_Timers()) do
            confirm(entry.Active and pending[entry.TimerRef])
            count = count + 1
        end
        for ref in pairs(pending) do
            confirm(lib.Get_Registered_Timers()[ref.UniqueIDString])
        end
        return count
    end
end

local function fixture(source, load, field, seat, alliedNorth, seed, control, omit, reply, probe, collect)
    local stock = 'FAR_20x22_MAP_03'
    local job = control and stock or field
    local function map_names()
        local base = field == 'V2_BELLEAU' and 'FAR_20X22_MAP_04' or 'FAR_20X22_MAP_05'
        local dated = base .. (field == 'V2_BELLEAU' and '_1917' or '_1918')
        if probe and probe.base then
            confirm((control or probe.duty) and field == probe.base)
            base, dated = field, field .. probe.period
        end
        return base, dated
    end
    local base, dated = map_names()
    local start = probe and probe.handoff and probe
    local host = setmetatable({ print = noop, ScriptRootPath = 'root/' }, { __index = getfenv(0) })
    host._G = host
    local modules = {}
    function host.require(key)
        local name = assert(key:match('^pglua%.(.+)$'))
        return assert(modules[name], name)
    end
    for _, stub in ipairs({
        'Init.SetupCEnv',
        'Init.SetupCTypes',
        'Init.SetupTypes',
        'Init.SetupPGGlobals',
        'Libs.PGClient',
        'Libs.PGServer',
        'Libs.Client.ClientDialogBox',
        'Libs.Client.ClientGUIUtils',
        'Design.Encounters',
        'Design.Spawner',
        'Utils.PGUtils',
        'Design.Events',
        'Design.CompanyBehaviors',
        'Design.Companies',
    }) do
        modules[stub] = {}
    end
    local rejections = 0
    modules['Libs.Logging'] = {
        Print = function(s)
            if
                reply == 'refuse' and s:match('^Unable to construct [%w_]+, provided error: fixture rejection$')
            then
                rejections = rejections + 1
                return
            end
            if start and start.log and start.log(s) then
                return
            end
            if s:lower():match('error') then
                error(s)
            end
        end,
    }
    local function provide(name)
        local lib = load(source .. 'pglua/' .. name:gsub('%.', '/') .. '.lua', host)
        modules[name] = lib
        return lib
    end
    provide('Init.Setup')
    modules['Utils.SaveLoad.Functions'] = { Blacklist_Function = noop }
    modules['Utils.PGTypeManager'] = {
        Is_PG_Type = function()
            return false
        end,
    }
    modules['Utils.UniqueGuard'] = { Get_Stored_Value = noop, Store_Value = noop }
    modules['Utils.TypeChecker'] = { Register_Type_Validation = noop }
    modules['Utils.SaveLoad.StringIDFunctions'] = { Register_String_ID_Function = noop }
    modules['Utils.SaveLoad.Modules'] = { Register_Saved_Module = noop }
    local advance = timer_queue(host, modules)
    provide('Libs.Timers')
    local rows, ids, visibility, refs, handlers = {}, {}, {}, {}, {}
    local function create_points()
        for i, faction in ipairs({ 'ALLIED', 'GERMAN' }) do
            local function point(name)
                refs[name] = { name = name, team = i - 1 }
            end
            point(i == 1 and 'PLAYER_COMMAND_TRENCH' or 'GERMAN_COMMAND_TRNCH')
            for j = 1, 2 do
                point('CAPTURE_POINT_' .. faction .. '_0' .. j .. '_000')
            end
        end
        if start and start.points then
            start.points(refs)
        end
    end
    create_points()
    -- ObjectSet storage isn't part of the table iterated by Misc.GetPlayers.
    local contents, signals, requests, pops, asked = {}, {}, {}, {}, 0
    local enemy = 3 - seat
    local commands = { refs.PLAYER_COMMAND_TRENCH, refs.GERMAN_COMMAND_TRNCH }
    local function place_commands()
        local direction = alliedNorth and 1 or -1
        if not commands[1].northing then
            commands[1].northing, commands[2].northing = direction * 8000, -direction * 8000
        end
        if start and start.flat then
            commands[enemy].northing = 0
        end
    end
    place_commands()
    local lobby = { [seat] = 'Tester', [enemy] = 'TEXT_AI_NAME_01', [3] = 'ENVIRONMENTPLAYER' }
    host.GetTime = function()
        return seed
    end
    local server = modules['Libs.PGServer']
    local attempts = {}
    server[1] = { 'Request_Instance_Setting_Int', 'Request_Create_Structure' }
    server.Request_Create_Structure = function(id, kind, x, y, facing, pop, persist)
        confirm(id == seat and persist == false)
        if start then
            confirm(start.map and type(pop) == 'boolean')
        else
            confirm(
                pop == false
                    and (kind:find('^FIRING_TRENCH_BASIC') or kind:find('^COMMUNICATION_TRENCH_TRIANGLE_TEST'))
            )
        end
        attempts[#attempts + 1] = string.format('%s,%.17g,%.17g,%.17g', kind, x, y, facing)
        if reply == 'refuse' then
            return nil, 'fixture rejection'
        end
        return {}, ''
    end
    server.Request_Instance_Setting_Int = function(key)
        return assert(
            (start and start.settings or { match_time_minutes = 15, map_weather_index = 1 })[key],
            key
        )
    end
    local outcome = {}
    local function record(method)
        return function(id, scale)
            outcome[#outcome + 1] = table.concat({ method, id, scale }, ':')
        end
    end
    function server.Send_AI_Function_Call(id, key)
        confirm(id == enemy and key == 'AIDisableSurrender' and not requests[key])
        requests[key] = true
    end
    local raw, viaID = 'Set_Text_Data_Via_Raw_String', 'Set_Text_Data_Via_Text_ID'
    local countTrace, clockTrace = {}, {}
    local scores = { [seat] = 100, [enemy] = 100 }
    local api = {
        Get_Instance_Name = function()
            return probe and probe.current or control and dated or field
        end,
        Set_Forwards_Barks = assert,
        Set_Game_Victory_Mode_None = noop,
        Register_Global_Signal = function(key, fn)
            confirm(not signals[key])
            signals[key] = fn
            return true
        end,
        Create_ObjectSet = function()
            return {}
        end,
        Get_Players = function(set)
            contents[set] = { 3, 2, 1 }
        end,
        Collect_Player_Objects = function(set, id)
            contents[set] = { confirm(commands[id]) }
        end,
        ObjectSet_Values = function(set)
            local i = 0
            return function()
                i = i + 1
                return contents[set][i]
            end
        end,
        Is_Object_In_State = function(id, key)
            confirm(id == seat and key == 'TutorialAIModifier')
            return false
        end,
        Get_Object_ID = identity,
        Is_Player_Human = function(id)
            return id == seat
        end,
        Get_Player_Name = function(id)
            return lobby[id]
        end,
        Get_Player_Faction = function(id)
            return id == 3 and 'Invalid' or 'Faction' .. id
        end,
        Get_Player_Team_ID = function(id)
            return id - 1
        end,
        Get_Object_X = function(obj)
            return obj.easting or 0
        end,
        Get_Object_Y = function(obj)
            return obj.northing or 100
        end,
        Get_Terrain_Region_Name = function()
            return 'FIXTURE'
        end,
        Get_Terrain_Region_Bits_At_Location_Table = function()
            return { 1 }
        end,
        Get_Trench_Occupation = function()
            return 0
        end,
        Get_Is_Campaign = function()
            return false
        end,
        Set_Object_Attribute = function(id, key, n)
            confirm(key == 'MaxPopulation' and not pops[id])
            pops[id] = n
        end,
        Send_AI_Function_Call = function(id, key, name)
            confirm(id == enemy and not requests[key])
            requests[key] = confirm(name)
        end,
        Set_Map_Environment = function(weather, season)
            confirm(weather == 'standard' and season == 'summer')
        end,
        Add_Object_State = function(id, state)
            confirm(id ~= 3 and state == 'StrategicWeatherSeasonSummer')
        end,
        Get_Object_By_Name = function(name)
            if start then
                return start.lookup(refs[name], name)
            end
            return refs[name]
        end,
        Get_Object_Name = function(ref)
            return ref.name
        end,
        Get_Capture_Point_Owning_Team = function(ref)
            return ref.team
        end,
        Register_Object_Signal = function(ref, signal, cb)
            confirm(signal == 'ObjectCaptureEvent' and not handlers[ref])
            handlers[ref] = cb
        end,
        Tracked_Stats_Rebuild = noop,
        Tracked_Stats_Get_Total_For_Player = function(id)
            return confirm(scores[id])
        end,
        Client_Set_Victory_Scale = record('scale'),
        Force_Team_Win = record('win'),
        Force_Team_Loss = record('loss'),
        Localize = identity,
        Replace_Tokens = function(key, tokens)
            return key .. ':' .. table.concat(tokens, '/')
        end,
        RPC_Widget_Call_Function = function(_, widget, method, index, column, id, value)
            if method == 'Start_Event' then
                confirm(
                    widget == 'TacticalEventsRPCWidget'
                        and column == 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01'
                )
                asked = asked + 1
            elseif method == 'Set_Hidden' then
                visibility[widget] = not column
            elseif method == 'Add_Row' then
                confirm(widget == 'designerTextListBox' and not rows[index])
                ids[#ids + 1] = index
                rows[index] = {}
            elseif method:match('^Set_Text_Data_') then
                local function trace_text()
                    confirm(widget == 'designerTextListBox' and column == 'Column0' and rows[id])
                    confirm(type(value) == 'string')
                    rows[id] = { method = method, value = value }
                    if not control then
                        assert(method == raw, value)
                    end
                    if id == ids[1] then
                        if control then
                            confirm(method == viaID)
                        end
                    elseif id == ids[2] then
                        confirm(method == (control and #countTrace > 0 and viaID or raw))
                        countTrace[#countTrace + 1] = value
                    elseif id == ids[3] then
                        local function trace_clock()
                            local closing = value:find('LABEL_01')
                            confirm(method == (control and closing and viaID or raw))
                            -- Ignore only the stock debug name in the running clock.
                            if control and not closing then
                                local prefix = dated .. ' - '
                                confirm(value:sub(1, #prefix) == prefix)
                                value = value:sub(#prefix + 1)
                            end
                            clockTrace[#clockTrace + 1] = value
                        end
                        trace_clock()
                    else
                        error('Extra HUD row')
                    end
                end
                trace_text()
            end
        end,
    }
    local function publish()
        if start and start.credit then
            start.credit(api, seat, reply)
        end
        if start and start.wrapped then
            assert(loadfile('tools/lua/field_refs.lua'))()(host, modules, provide, api, refs, start)
        end
        local public = {}
        for key, fn in pairs(api) do
            public[#public + 1] = key
            host[key] = fn
        end
        api[1] = public
        host.PG_Merge_Lib_Tables(api, modules['Libs.Timers'])
        modules['Libs.PGGame'] = api
        for _, name in ipairs(modules['Libs.Timers'][1]) do
            host[name] = api[name]
        end
        provide('Utils.LazyAPI')
        provide('Design.Misc')
        provide('Design.Timer')
        provide('Design.InstanceInfo')
    end
    publish()
    local prefix = confirm(V2_SCRIPTS)
    local files =
        { V2_Field = prefix .. 'V2_Field.lua', [stock] = source .. 'lua/MapScripts/' .. stock .. '.lua' }
    local function register_templates()
        for _, name in ipairs({ 'INSTANCE_TRENCH_LIST', 'DESTROYABLE_PROPS_LIST' }) do
            files[name] = source .. 'lua/TrenchTemplates/' .. name .. '.lua'
        end
        local north = (seat == 1) == alliedNorth
        local playerTemplate = base:gsub('X', 'x') .. '_TMP_' .. (north and 'NORTH' or 'SOUTH') .. '_000_PLAYER'
        files[playerTemplate] = (start and start.templates or source .. 'lua/TrenchTemplates/')
            .. playerTemplate
            .. '.lua'
        return north, playerTemplate
    end
    local north, playerTemplate = register_templates()
    local reads = {}
    function host.ReadTextFile(path)
        local name = assert(
            path:match('^root/lua/MapScripts/([%w_]+)%.lua$')
                or path:match('^root/lua/TrenchTemplates/([%w_]+)%.lua$'),
            path
        )
        if name == omit then
            return nil
        end
        local file = assert(io.open(confirm(files[name])))
        local data = file:read('*a')
        file:close()
        reads[#reads + 1] = name
        return data
    end
    if probe and probe.sequence then
        return assert(loadfile('tools/lua/switch_fields.lua'))()(
            host,
            modules,
            provide,
            reads,
            signals,
            advance,
            probe
        )
    end
    local function run_map()
        local function read_map()
            local vm = provide('Utils.Sandbox').Sandbox:new()
            local ok, msg =
                vm:run_file(start and start.map or job == stock and files[stock] or prefix .. job .. '.lua')
            local g = vm:get_sandbox_env()
            return ok, msg, g
        end
        local ok, msg, g = read_map()
        if omit then
            confirm(not ok and not g.VictoryCPCheck)
            return
        end
        local function verify_imports()
            assert(ok, msg)
            confirm(not g.io and not g.os and not g.Get_Registered_Timers)
            confirm(
                table.concat(reads, ':')
                    == (start and start.imports or job == stock and '' or 'V2_Field:' .. stock)
            )
            if start then
                reads = {}
            end
            local original = g.PG_Import('Design.Misc')
            confirm((original == g.Misc) == control)
            confirm(original.ListBoxText_Set_Text == modules['Design.Misc'].ListBoxText_Set_Text)
            confirm(original.ListBoxText_Add_Text == modules['Design.Misc'].ListBoxText_Add_Text)
        end
        verify_imports()
        -- Record which condition, if any, the shipped validator accepts. The
        -- common team scale of +1 alone cannot distinguish minor/ordinary/major.
        local validate, band, checks = g.ObjectiveValidateTool, nil, 0
        function g.ObjectiveValidateTool(data)
            checks = checks + 1
            local result = validate(data)
            if result then
                confirm(not band)
                local gap = data.playerinfoA.PlayerVictoryTracker.DIFFPERCNT
                confirm(gap == data.playerinfoB.PlayerVictoryTracker.DIFFPERCNT)
                if gap < data.force_stalemate then
                    band = 'stalemate'
                else
                    for key, v in pairs(g.VictoryConditions.SKIRMISH) do
                        if data.victoryconditions == v then
                            local side = scores[seat] > scores[enemy] and 'attacker_' or 'defender_'
                            band = side
                                .. confirm(({
                                    GREATVICTORY = 'great',
                                    MAJORVICTORY = 'major',
                                    VICTORY = 'standard',
                                    MINORVICTORY = 'minor',
                                })[key])
                        end
                    end
                end
                confirm(band)
            end
            return result
        end
        local m = g.MapData
        local function initialize_map()
            if start then
                start.handoff(g, seat, refs, handlers, requests)
            end
            g.Main()
            confirm(signals.GamePhaseStarted == g.GamePhaseStarted_Handler)
        end
        initialize_map()
        if start and start.early then
            return start.early(signals)
        end
        confirm(advance(1) == 0)
        if start and start.reject then
            return start.reject(requests, handlers, reads, attempts)
        end
        confirm(requests.LoadGameplayData == (enemy == 1 and 'AI.data.ATTACK_ALLIES' or 'AI.data.ATTACK'))
        if start then
            return start.finish(
                advance,
                signals,
                function()
                    return asked
                end,
                reads,
                rows,
                ids,
                attempts,
                function()
                    return rejections
                end,
                scores,
                outcome,
                visibility,
                countTrace,
                clockTrace
            )
        end
        local function verify_setup()
            confirm(
                m.CurrentModeStringCheck == 'SKIRMISH' and m.MainTimerValue == 900 and m.InstanceName == base
            )
            confirm(reads[#reads] == 'INSTANCE_TRENCH_LIST')
            if base == dated then
                confirm(#reads == 1)
            else
                confirm(reads[#reads - 1] == 'DESTROYABLE_PROPS_LIST')
            end
            confirm(
                m.EnvironInfo.TeamRef == 2 and m.SideAInfo.PlayerRef == seat and m.SideBInfo.PlayerRef == enemy
            )
            for _, side in ipairs({ m.SideAInfo, m.SideBInfo }) do
                confirm(pops[side.PlayerRef] == 30 and side.TeamRef == side.PlayerRef - 1)
                confirm(side.CPoints.CPointsOwned == 3 and side.CPoints.CPointsMax == 6)
                confirm(side.CTrenchObjRef == commands[side.PlayerRef])
            end
        end
        verify_setup()
        local function ai_template()
            local where = ((enemy == 1) == alliedNorth) and 'NORTH' or 'SOUTH'
            local template = requests.LoadTrenchData:upper()
            confirm(template == 'TRENCHTEMPLATES.' .. base .. '_TMP_' .. where .. '_00' .. g.what_ai_template)
            confirm(m.UsePLayerTenchData and m.TrenchDataNorthPlayer and m.TrenchDataSouthPlayer)
            if collect then
                collect(seat, refs, requests)
            end
            return template
        end
        local template = ai_template()
        local function pre_battle()
            signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
            confirm(signals.ServerTacticalStrategicScriptEvent == g.ServerTacticalStrategicScriptEvent_Handler)
            confirm(advance(1) == 2)
            confirm(
                #ids == 3
                    and visibility.designerTextGroup == not control
                    and visibility.gameTimerGroup == control
            )
            confirm(asked == 0 and advance(4) == 1 and asked == 1)
        end
        pre_battle()
        local function player_choice()
            local choice = reply == 'decline' and '02' or '01'
            local prior = #reads
            signals.ServerTacticalStrategicScriptEvent({
                ScriptString = 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_' .. choice .. '_Continue',
            })
            if reply == 'decline' then
                confirm(#reads == prior and #attempts == 0)
            else
                confirm(#reads == prior + 1 and reads[#reads] == playerTemplate)
                local expected = field == 'V2_BELLEAU' and (north and 40 or 53) or (north and 55 or 46)
                if probe.base then
                    confirm(#attempts == probe.counts[north and 1 or 2])
                    return table.concat(attempts, ';'), g.what_ai_template
                end
                confirm(#attempts == expected)
            end
        end
        local layout, selected = player_choice()
        if layout then
            return layout, selected
        end
        confirm(rejections == (reply == 'refuse' and #attempts or 0))
        local function play_battle()
            signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
            confirm(g.Get_Timer_Remaining_Time(m.MainTimer) == 900)
            local function send(faction, number, kind)
                local name = 'CAPTURE_POINT_'
                    .. (faction == 1 and 'ALLIED' or 'GERMAN')
                    .. '_0'
                    .. number
                    .. '_000'
                local ref = number == 0 and commands[faction] or confirm(refs[name])
                local team = 1 - ref.team
                if kind == 'Captured' then
                    ref.team = team
                end
                confirm(handlers[ref] == g.VictoryCPCheck)
                handlers[ref]({ Object = ref, OwningTeamID = ref.team, TeamID = team, CaptureEventType = kind })
            end
            local function bonus()
                local row = rows[ids[1]]
                if job ~= stock then
                    confirm(row.method == 'Set_Text_Data_Via_Raw_String')
                end
                return row.value
            end
            local function snapshot()
                return table.concat({
                    m.SideAInfo.CPoints.CPointsOwned,
                    m.SideBInfo.CPoints.CPointsOwned,
                    rows[ids[2]].value,
                    g.Get_Timer_Remaining_Time(m.MainTimer),
                    m.SideAInfo.PlayerVictoryScore,
                }, '|')
            end
            local function capture_trace()
                send(enemy, 1, 'Captured')
                advance(0.375)
                send(enemy, 1, 'Captured')
                advance(0.125)
                send(enemy, 1, 'Captured')
                send(seat, 1, 'Attacking')
                advance(59.875)
                confirm(g.Is_Timer_Paused(m.MainTimer) and rows[ids[3]].value:find('LABEL_03'))
                if job == 'V2_BELLEAU' then
                    assert(bonus():find('59/60'))
                end
                advance(0.125)
                if job == 'V2_BELLEAU' then
                    assert(bonus():find('complete'))
                end
                send(seat, 1, 'Captured')
                assert(g.Is_Timer_Active(m.MainTimer))
                local before = snapshot()
                advance(119.375)
                if job == 'V2_CAMBRAI' then
                    confirm(bonus():find('1s') and bonus():find('Total 2/2'))
                end
                confirm(advance(0.125) == 3) -- battle clock, visual tracker and command occupation check
                if job == 'V2_CAMBRAI' then
                    assert(bonus():find('offset'))
                end
                local final = bonus()
                send(enemy, 1, 'Captured')
                confirm(advance(1) == 3 and bonus() == final)
                local after = snapshot()
                confirm(#countTrace == 6 and countTrace[1]:find('6/3$') and countTrace[6]:find('6/2$'))
                return before, after, final
            end
            local before, after, final = capture_trace()
            local function resolve()
                scores[seat], scores[enemy] = probe.a, probe.b
                if reply == 'accept' then
                    -- Recapture our lost point and take both enemy points plus command.
                    send(seat, 1, 'Captured')
                    send(enemy, 1, 'Captured')
                    send(enemy, 2, 'Captured')
                    send(enemy, 0, 'Captured')
                    confirm(#countTrace == 11 and countTrace[11]:find('6/6TEXT_NAME_MISSIONS_OBJ_LABEL_01$'))
                    confirm(#outcome == 0)
                    advance(0)
                elseif reply == 'decline' then
                    send(seat, 2, 'Attacking')
                    assert(g.Is_Timer_Paused(m.MainTimer))
                    signals.ServerTacticalStrategicScriptEvent({
                        ScriptString = 'HARDCHOICE_AI_CEASE_FIRE_00_Choice_02_Continue',
                    })
                    confirm(#outcome == 0)
                    advance(0)
                else
                    -- Natural expiry includes the late stock AI notification.
                    advance(g.Get_Timer_Remaining_Time(m.MainTimer))
                end
                confirm((requests.AIDisableSurrender or false) == (reply == 'refuse'))
                confirm(not g.Phase01_ObjectiveObjects.MainObjective.continue_faketimer)
                confirm(rows[ids[3]].value:find('00:00TEXT_NAME_MISSIONS_OBJ_LABEL_01$') and bonus() == final)
            end
            resolve()
            local function check_settlement()
                local winner, loser = seat, enemy
                if scores[enemy] > scores[seat] then
                    winner, loser = enemy, seat
                end
                local override = ({ decline = 6, refuse = 3 })[reply]
                confirm(checks >= 1 and checks <= 4)
                if probe.expected == 'unresolved_41' then
                    confirm(m.SideAInfo.PlayerVictoryTracker.DIFFPERCNT == 41 and not band and #outcome == 0)
                    -- Equality falls through (nil, not false); no second condition is consulted.
                    confirm(checks == 1)
                    signals.ServerTacticalStrategicScriptEvent({
                        ScriptString = 'SKIRMISH_MISSION_RESOLVE_Continue',
                    })
                    confirm(checks == 2 and not band and #outcome == 0)
                else
                    local function check_outcome(result_band)
                        assert(result_band == probe.expected, tostring(result_band) .. ' vs ' .. probe.expected)
                        confirm(type(result_band) == 'string')
                        local scale = result_band == 'stalemate' and 0
                            or result_band:match('_great$') and 2
                            or 1
                        assert(
                            #outcome == 4 and outcome[1] == 'scale:' .. winner .. ':' .. (override or scale),
                            reply .. ' ' .. table.concat(outcome, ',')
                        )
                        confirm(outcome[2] == 'scale:' .. loser .. ':' .. (override or (0 - scale)))
                        confirm(
                            outcome[3] == 'win:' .. (winner - 1) .. ':' .. scale
                                and outcome[4] == 'loss:' .. (loser - 1) .. ':' .. (0 - scale)
                        )
                    end
                    check_outcome(band)
                end
            end
            check_settlement()
            return table.concat({
                template,
                table.concat(attempts, ';'),
                before,
                after,
                table.concat(countTrace, ','),
                table.concat(clockTrace, ','),
                table.concat(outcome, ','),
            }, '|'),
                g.what_ai_template
        end
        return play_battle()
    end
    return run_map()
end

return function(source, load, observer)
    local probes = {}
    for a, b, expected in FIELD_BANDS:gmatch('(%d+) (%d+) ([%w_]+)') do
        probes[#probes + 1] = { a = tonumber(a), b = tonumber(b), expected = expected }
    end
    confirm(#probes == 24)
    local seeds = {}
    for n = 1, 100 do
        math.randomseed(n)
        local choice = math.random(0, 2)
        seeds[choice] = n
        if seeds[0] and seeds[1] and seeds[2] then
            break
        end
    end
    if CROSSING_TEMPLATES then
        assert(loadfile('tools/lua/crossings.lua'))()(fixture, source, load, seeds, observer)
    end
    if SOLO_FIELD then
        confirm(CROSSING_TEMPLATES)
        return
    end
    if CROSSING_TEMPLATES and not FIELD_COORDS then
        local a, b, c = 'V2_BELLEAU', 'V2_CAMBRAI', FIELD_STEM
        for _, sequence in ipairs({ { a, b, c, a }, { c, b, a, c }, { a, c, b, a }, { b, c, a, b } }) do
            fixture(source, load, a, 1, false, 1, false, nil, nil, { sequence = sequence })
        end
        print('Three-card selection: four shared-library runs, 16 fresh sandboxes, no timers dispatched')
    end
    assert(loadfile('tools/lua/starts.lua'))()(fixture, source, load, seeds, observer)
    assert(loadfile('tools/lua/layouts.lua'))()(fixture, source, load, observer, seeds)
    local total, unresolved = 0, 0
    local function pair_fields()
        for seat = 1, 2 do
            for _, field in ipairs({ 'V2_BELLEAU', 'V2_CAMBRAI' }) do
                local function pair(north, choice, reply, probe, collect)
                    local seed = confirm(seeds[choice])
                    local reference, selected =
                        fixture(source, load, field, seat, north, seed, true, nil, reply, probe, collect)
                    confirm(selected == choice)
                    confirm(
                        fixture(source, load, field, seat, north, seed, false, nil, reply, probe, collect)
                            == reference
                    )
                    total = total + 1
                    if probe.expected == 'unresolved_41' then
                        unresolved = unresolved + 1
                    end
                end
                for _, north in ipairs({ false, true }) do
                    for choice = 0, 2 do
                        pair(
                            north,
                            choice,
                            'accept',
                            { a = 400, b = 100, expected = 'attacker_great' },
                            observer
                        )
                        pair(north, choice, 'decline', { a = 100, b = 200, expected = 'defender_standard' })
                    end
                end
                for i, probe in ipairs(probes) do
                    pair(i % 2 == 0, i % 3, 'refuse', probe)
                    if probe.expected == 'unresolved_41' then
                        pair(i % 2 == 0, i % 3, 'accept', probe)
                        pair(i % 2 == 0, i % 3, 'decline', probe)
                    end
                end
                for _, omit in ipairs({ 'V2_Field', 'FAR_20x22_MAP_03' }) do
                    fixture(source, load, field, seat, true, 1, false, omit)
                end
            end
        end
    end
    pair_fields()
    confirm(total == 176 and unresolved == 48)
    print(
        'Paired startup, template, capture, HUD, timer, settlement: 176 pairs; unresolved 41: 48; missing imports: 8'
    )
end
