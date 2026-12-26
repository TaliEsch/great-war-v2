-- Exercise the same entry in CI, the private sandbox or an extracted bundle.
local host, check, helpers = dofile('tools/lua/harness.lua')
local dir, source = arg[1] or 'mod/Data/luaversions/current/lua/', (arg[2] or ''):match('.+')
local combined = arg[3] == 'front'
local read, sandbox, restricted, engine = host(source)
local list, pre, live = 'designerTextListBox', 'GAME_PHASE_TACTICAL_PRE_BATTLE', 'GAME_PHASE_TACTICAL_BATTLE'
local init, events = pre .. '_INIT', pre .. '_EVENTS'
local failed, unavailable, complete = 'Relief failed', 'Relief unavailable', 'Relief complete'
local function noop() end

local function objects(f)
    local api, by_id = {}, {}
    f.objects = by_id
    for _, id in ipairs({ 1, 2, 11, 12, 13, 41, 42 }) do
        by_id[id] = { id = id, hp = 99, valid = true, owner = by_id[1] }
    end
    by_id[41].name = 'PLAYER_COMMAND_TRENCH'
    f.first, f.second, f.hq = by_id[11], by_id[12], by_id[41]
    f.roster, f.team = { 11 }, 0
    function api.Get_Object_By_Name(name)
        if name == f.hq.name then
            return f.hq
        end
    end
    function api.Get_Object_By_ID(id)
        return by_id[id]
    end
    function api.Get_Object_ID(ref)
        return ref.id
    end
    function api.Is_Object_Valid(ref)
        return ref.valid
    end
    function api.Get_Object_Name(ref)
        return ref.name
    end
    function api.Get_Object_Owner_Player(ref)
        return ref.owner
    end
    function api.Get_Capture_Point_Owning_Team(ref)
        check(ref == f.hq)
        return f.team
    end
    function api.Get_Company_Health(ref)
        if f.during then
            local call = f.during
            f.during = nil
            call()
        end
        return ref.hp
    end
    function api.Is_Object_In_State(ref, state)
        return state == ref.flag
    end
    return api
end

local function occupation(f, api)
    function api.Get_Trench_Occupation(ref, player)
        check(ref == f.hq)
        if player == f.objects[1] then
            return f.count or #f.roster
        end
        check(player == f.objects[2])
        return f.enemy or 0
    end
    function api.Get_Trench_Occupied_By_Company(ref)
        if ref.trench ~= nil then
            return ref.trench
        end
        for _, id in ipairs(f.roster) do
            if ref == f.objects[id] then
                return f.hq
            end
        end
    end
    function api.Create_ObjectSet()
        return {}
    end
    function api.Get_Companies_Occupying_Trench(hq, set)
        check(hq == f.hq and not next(set))
        for i, id in ipairs(f.roster) do
            set[i] = f.objects[id]
        end
    end
    function api.ObjectSet_Values(set)
        local pos = 0
        return function()
            pos = pos + 1
            return set[pos]
        end
    end
end

local function clock(f, env)
    local timer, active = {}, false
    f.starts, f.stops = 0, 0
    env.Create_Timer = function()
        return timer
    end
    env.Start_Timer = function(ref, repeating, duration, fn)
        check(ref == timer and repeating == true and duration == 1 and not active)
        f.starts, f.callback, active = f.starts + 1, fn, true
    end
    env.Is_Timer_Active = function(ref)
        check(ref == timer)
        return active
    end
    env.Stop_Timer = function(ref)
        check(ref == timer)
        f.stops, active = f.stops + 1, false
    end
    function f.replay()
        f.callback(nil, timer)
    end
    function f.tick(n)
        for _ = 1, n or 1 do
            check(active and f.stops == 0)
            active = false
            f.replay()
            active = f.stops == 0
        end
    end
end

local function presentation(f)
    local misc, rows = {}, {}
    function misc.ListBoxText_Add_Text(group, text, use_id)
        check(group == list)
        if #rows == 3 then
            check(use_id == false and text == 'Relief: start with 1 at HQ')
        end
        rows[#rows + 1] = text
        return list .. 'row' .. #rows
    end
    function misc.ListBoxText_Set_Text(group, id, text, use_id)
        check(group == list and id == list .. 'row4' and use_id == false and #text <= 35)
        rows[4] = text
    end
    function misc.ListBoxText_Set_Hidden(group, hidden)
        check(group == 'designerTextGroup')
        f.hidden = hidden
    end
    function misc.TextControl_Set_Hidden(group, hidden)
        check(group == 'gameTimerGroup' and hidden == false)
    end
    misc.Control_Begin_Flash = noop
    misc.ConvertSectoTimeFormatString = function()
        return 'clock'
    end
    function f.expect(text, stops)
        check(rows[4] == text, tostring(rows[4]) .. ' instead of ' .. tostring(text))
        check(#rows == (text and 4 or 3) and rows[3]:match('clock$'))
        check(f.hidden == not text and f.stops == (stops or 0))
    end
    return misc
end

local function callbacks(f, env, setup)
    local seen = 0
    local function forward(data, last)
        check(
            last == 23 or (last == nil and data.ScriptString == 'HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue')
        )
        seen = seen + 1
        return data, nil, last
    end
    env.SetObjectiveText = function(...)
        if not f.setup then
            f.setup = true
            setup()
        end
        return forward(...)
    end
    local stock_phase = env.GamePhaseStarted_Handler
    env.GamePhaseStarted_Handler = function(data, last)
        if stock_phase and (data.PhaseName == init or data.PhaseName == events) then
            stock_phase(data)
        end
        if f.during_phase then
            f.during_phase()
        end
        return forward(data, last)
    end
    env.MainObjectiveTimerComplete = forward
    env.ServerTacticalStrategicScriptEvent_Handler = forward
    local function invoke(fn, data)
        local before = seen
        local a, b, c = fn(data, 23)
        check(seen == before + 1 and a == data and b == nil and c == 23)
    end
    function f.phase(name)
        invoke(env.GamePhaseStarted_Handler, { PhaseName = name })
    end
    function f.deploy(before_setup)
        f.phase(pre)
        if before_setup then
            f.phase(events)
        end
        invoke(env.SetObjectiveText, 7)
    end
    function f.end_battle(script)
        if script == 'setup' then
            local before = seen
            helpers.setup_end(env.ServerTacticalStrategicScriptEvent_Handler)
            check(seen == before + 1)
        elseif script then
            invoke(env.ServerTacticalStrategicScriptEvent_Handler, { ScriptString = script })
        else
            invoke(env.MainObjectiveTimerComplete, 13)
        end
    end
end

local function stock(f, env, libs)
    local game = objects(f)
    occupation(f, game)
    local misc = presentation(f)
    local server = {
        Get_Current_Defender_Strategic_Region = function()
            return 32
        end,
        Get_Current_Front_Battle_Count = function()
            return 0
        end,
        Get_Current_Front_Age = function()
            return 17
        end,
    }
    local function setup()
        local function row(text)
            return { Obj = misc.ListBoxText_Add_Text(list, text, false) }
        end
        misc.ListBoxText_Set_Hidden('designerTextGroup', true)
        env.Phase01_ObjectiveObjects =
            { Bonus_01 = row('map'), Bonus_02 = row('points'), MainObjective = row('clock') }
    end
    if source then
        libs.PG_Import('Design.InstanceInfo').GetTxtTagInstance = function()
            return 'map'
        end
        local bindings = { ['Design.Misc'] = misc, ['Libs.PGGame'] = game, ['Libs.PGServer'] = server }
        env.PG_Import = function(key)
            return bindings[key] or libs.PG_Import(key)
        end
        env.Localize, env.Replace_Tokens = tostring, tostring
        env.Get_Object_By_Name = game.Get_Object_By_Name
        read(source .. 'lua/MapScripts/FAR_20x22_MAP_03.lua', env)
        check(env.PGGame == game and env.PGServer == server and env.Misc == misc)
        setup = env.SetObjectiveText
    else
        env.Misc, env.PGGame, env.PGServer, env.MapData = misc, game, server, {}
    end
    local map = env.MapData
    map.CurrentModeStringCheck = 'CAMPAIGN'
    map.SideAInfo = {
        FactionRef = 'Faction1',
        TeamRef = 0,
        PlayerRef = f.objects[1],
        CTrenchObjRef = f.hq,
        CPoints = { CPointsMax = 3, CPointsOwned = 1 },
    }
    map.SideBInfo = { FactionRef = 'Faction2', TeamRef = 1, PlayerRef = f.objects[2] }
    if combined then
        env.CTrenchPauseTimer, env.FillTrenchDataByInstance = noop, noop
    end
    callbacks(f, env, setup)
end

local combined_scripts = {
    ['MapScripts.V2_FirstField'] = true,
    ['MapScripts.V2_Ground_Frost'] = true,
    ['MapScripts.V2_Handover'] = true,
    ['MapScripts.V2_MarchRules'] = true,
}

local function fixture(loading, absent, late)
    engine.PG = { IsLoad = loading == true }
    local libs, loaded = sandbox(), {}
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local f = { env = env }
    env.PG, env.print = env.PG or engine.PG, noop
    check((env.PG.IsLoad == true) == (loading == true))
    env.Get_Instance_Name = function()
        if combined and absent and not loaded['MapScripts.FAR_20x22_MAP_03'] then
            return nil
        end
        return late and 'FAR_20x25_MAP_02_000_ALLIED_1918' or 'FAR_20x25_MAP_02_000_ALLIED_1916'
    end
    env.Get_Is_Campaign = function()
        return true
    end
    env.Get_Is_Human_Attacker = env.Get_Is_Campaign
    env.Is_Player_Human = function(ref)
        return ref == f.objects[1]
    end
    clock(f, env)
    if combined and not absent then
        env.V2Engine = {
            Get_Native_Recreate_Suppressed = function()
                return false
            end,
        }
    end
    env.require = function(name)
        check(not loaded[name] or combined and name == 'V2.Config')
        loaded[name] = true
        if name == 'MapScripts.FAR_20x22_MAP_03' then
            stock(f, env, libs)
            return true
        end
        if combined and combined_scripts[name] then
            return read(dir .. name:gsub('%.', '/') .. '.lua', env)
        end
        check(name:match('^V2%.'))
        local module = read(dir .. name:gsub('%.', '/') .. '.lua', env)
        f[name] = module
        return module
    end
    if combined then
        local bound = read(dir .. 'MapScripts/V2_MarchOrders.lua', env)
        check(absent and bound == nil or not absent and type(bound) == 'function')
        check(loaded['MapScripts.V2_FirstField'])
        check(loaded['MapScripts.V2_Ground_Frost'])
        if late then
            check(loaded['MapScripts.FAR_20x22_MAP_03'] and not loaded['MapScripts.V2_Handover'])
            return f
        end
        check(loaded['MapScripts.V2_Handover'])
    else
        read(dir .. 'MapScripts/V2_Handover.lua', env)
    end
    check(loaded['MapScripts.FAR_20x22_MAP_03'] and f['V2.Config'].enabled == combined)
    check(loaded['V2.Core'] and loaded['V2.Hooks'] and loaded['V2.Store'])
    return f
end

local function begin(absent)
    local f = fixture(nil, absent)
    f.phase(init)
    f.deploy()
    f.expect('Relief: start with 1 at HQ')
    f.phase(events)
    f.phase(live)
    f.expect('Relief 90s: bring 2nd to HQ')
    check(f.starts == 1)
    return f
end

local function join(wait)
    local f = begin()
    f.tick(wait or 0)
    f.roster = { 12, 11 }
    f.tick()
    f.expect('Relief ' .. (89 - (wait or 0)) .. 's: send 1st out')
    f.roster = { 12 }
    return f
end

local function outcomes()
    local f = join()
    f.first.trench = f.objects[42]
    f.during = f.replay
    f.phase(live)
    f.end_battle('HARDCHOICE_AI_CEASE_FIRE_00_Choice_01_Continue')
    f.tick(4)
    f.replay()
    f.expect('Relief 85s: hold 4/5')
    f.tick()
    f.expect(complete, 1)
    f.replay()
    f.end_battle()
    f.phase(live)
    f.expect(complete, 1)
    check(f.starts == 1)
    f = join(84)
    f.tick(5)
    f.expect(complete, 1)
    f = join(85)
    f.tick(4)
    f.expect(failed, 1)
    f = begin()
    f.tick(89)
    f.expect('Relief 1s: bring 2nd to HQ')
    f.tick()
    f.expect(failed, 1)
    f = join()
    f.roster = { 11, 12 }
    f.tick(89)
    f.expect(failed, 1)
end

local function faults()
    -- Immediately after overlap, before any exit checks: swapped or departed partner.
    for _, roster in ipairs({ { 11, 13 }, { 11 } }) do
        local f = join()
        f.roster = roster
        f.tick()
        f.expect(failed, 1)
    end
    for _, mutate in ipairs({
        function(f)
            f.first.hp = 0
        end,
        function(f)
            f.first.flag = 'InfantryBreaking'
        end,
        function(f)
            f.first.flag = 'IsSurrendering'
        end,
        function(f)
            f.first.flag = 'IsWithdrawing'
        end,
        function(f)
            f.second.flag = 'Dead'
        end,
        function(f)
            f.second.owner = f.objects[2]
        end,
        function(f)
            f.team = 1
        end,
        function(f)
            f.enemy = 1
        end,
        function(f)
            f.roster = {}
        end,
        function(f)
            f.roster = { 13 }
        end,
        function(f)
            f.roster = { 11, 12 }
        end,
    }) do
        local f = join()
        f.tick(4)
        mutate(f)
        f.tick()
        f.expect(failed, 1)
    end
    for _, mutate in ipairs({
        function(f)
            f.first.id = 32767
        end,
        function(f)
            f.second.id = 11
        end,
        function(f)
            f.second.id = nil
        end,
        function(f)
            f.objects[11] = nil
        end,
        function(f)
            f.second.valid = false
        end,
        function(f)
            f.first.trench = f.second
        end,
        function(f)
            f.first.hp = 0 / 0
        end,
        function(f)
            f.roster = { 12, 12 }
        end,
        function(f)
            f.count = 2
        end,
        function(f)
            f.team = nil
        end,
        function(f)
            f.env.PGGame.Is_Object_In_State = noop
        end,
        function(f)
            f.first.trench = f.hq
        end,
        function(f)
            f.second.trench = f.objects[42]
        end,
        function(f)
            f.during = function()
                error('native')
            end
        end,
        function(f)
            f['V2.Mechanics.relief'].step = function()
                return { forged = true }, {}
            end
        end,
        function(f)
            f.during = f.end_battle
        end,
    }) do
        local f = join()
        f.tick(4)
        mutate(f)
        f.tick()
        f.replay()
        f.expect(unavailable, 1)
    end
end

local function boundaries()
    for _, mutate in ipairs({
        function(e)
            e.PG.IsLoad = true
        end,
        function(e)
            e.Get_Is_Campaign = noop
        end,
        function(e)
            e.Get_Instance_Name = function()
                return 'FAR_20x25_MAP_02_001_ALLIED_1916'
            end
        end,
        function(e)
            e.Get_Is_Human_Attacker = function()
                return false
            end
        end,
        function(e)
            e.MapData.SideAInfo.FactionRef = 'Faction2'
        end,
        function(e)
            e.MapData.SideBInfo.TeamRef = 0
        end,
        function(e)
            e.MapData.SideAInfo.CTrenchObjRef = nil
        end,
        function(e)
            e.PGServer.Get_Current_Front_Age = noop
        end,
        function(e)
            e.PGServer.Get_Current_Front_Battle_Count = function()
                return 1
            end
        end,
        function(e)
            e.PGServer.Get_Current_Defender_Strategic_Region = function()
                return 19
            end
        end,
        function(e)
            e.Is_Player_Human = noop
        end,
        function(e)
            e.PGGame.Get_Capture_Point_Owning_Team = function()
                return 1
            end
        end,
    }) do
        local f = fixture()
        mutate(f.env)
        f.deploy()
        f.phase(live)
        f.expect(nil)
        check(f.starts == 0)
    end
    for _, roster in ipairs({ {}, { 11, 12 } }) do
        local f = fixture()
        f.deploy()
        f.roster = roster
        f.phase(live)
        f.roster = { 11 }
        f.phase(live)
        f.expect(unavailable)
        check(f.starts == 0)
    end
    for _, ending in ipairs({
        'setup',
        'HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue',
        'HARDCHOICE_AI_CEASE_FIRE_00_Choice_02_Continue',
        'SKIRMISH_MISSION_RESOLVE_Continue',
        false,
    }) do
        local f = join()
        f.tick(4)
        f.end_battle(ending)
        f.replay()
        f.expect(unavailable, 1)
    end
    local f = begin()
    f.phase('unknown')
    f.expect(unavailable, 1)
    f = begin()
    f.roster = { 12 }
    f.tick()
    f.expect(failed, 1)
end
local function phases()
    local f = fixture()
    f.phase(init)
    f.deploy(true) -- stock objective setup timer fired after EVENTS
    f.phase(live)
    f.expect('Relief 90s: bring 2nd to HQ')
    f = fixture()
    f.phase(events)
    f.deploy()
    f.phase(live)
    f.expect(nil)
    f = fixture()
    f.deploy()
    f.phase(init)
    f.phase(live)
    f.expect(unavailable)
    check(f.starts == 0)
    for _, name in ipairs({ init, pre, events, 'GAME_PHASE_STRATEGIC' }) do
        f = join()
        f.tick(4)
        f.during_phase = function()
            check(f.stops == 1)
            f.replay()
        end
        f.phase(name)
        f.replay()
        f.expect(unavailable, 1)
    end
end

local function lifecycle()
    local f = fixture(true)
    f.deploy()
    f.phase(live)
    f.expect(nil)
    check(f.starts == 0)
    f.env.V2_HandoverTick(nil, f.env.Create_Timer())
    f.expect(nil, 1)
    f = fixture()
    f.phase(live)
    f.deploy()
    f.phase(live)
    f.expect(nil)
    f = fixture()
    f.deploy()
    f.deploy()
    f.env.Create_Timer = noop
    f.phase(live)
    f.expect(unavailable)
    f = fixture()
    f.deploy()
    f.env.Start_Timer = function()
        error('start')
    end
    f.phase(live)
    f.expect(unavailable, 1)
    f = join()
    f.env.PGGame.Get_Trench_Occupation = noop
    f.tick()
    f.expect(unavailable, 1)
    f = join()
    f.env.Is_Timer_Active = noop
    f.tick()
    f.expect(unavailable, 1)
end
-- Play the real stock callback through each combined entry in the extraction.
-- A spring rainstorm must still set rain without freezing the next battlefield.
local function crossing(late, frozen)
    local f = fixture(false, false, late)
    local env, owner = f.env, { id = 9, valid = true }
    local game, human = env.PGGame, f.objects[1]
    local winter, paints, grants = 'StrategicWeatherSeasonWinter', 0, 0
    human.flag = frozen and winter or 'RegionEventRainySeason'
    env.MapData.EnvironInfo = { PlayerRef = owner }
    env.Misc.MSPrint = noop
    env.Is_Object_In_State = game.Is_Object_In_State
    game.Is_Player_Human = env.Is_Player_Human
    game.Get_Is_Campaign = env.Get_Is_Campaign
    game.Get_Environment_Player = function()
        return owner
    end
    env.Set_Map_Environment = function(weather, season)
        check(weather == (frozen and 'ice' or 'rain') and season == (frozen and 'winter' or 'summer'))
        paints = paints + 1
    end
    env.PGServer.Add_Object_State = function(player, state)
        check(paints == 1 and player == owner and state == winter)
        grants, player.flag = grants + 1, state
    end
    env.Check_Weather()
    check(paints == 1 and grants == (frozen and 1 or 0) and game.Is_Object_In_State(owner, winter) == frozen)
end

if combined then
    dofile('tools/lua/test_ground_frost.lua')(dir, check, read, sandbox, restricted)
    if source then
        for _, late in ipairs({ false, true }) do
            crossing(late, true)
            crossing(late, false)
        end
    end
    -- Missing bridge and late instance name: the map and Relief must still start once.
    begin(true)
    fixture(false, false, true)
end
outcomes()
faults()
boundaries()
phases()
lifecycle()
print('Handover: stock forwarding, campaign guards, two-company relief, interruptions and timeout')
