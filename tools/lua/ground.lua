-- Public controls, then optional real campaign map + AI imports. No native objects or purchases.
local fixture, confirm = dofile('tools/lua/harness.lua')
local source, layouts = arg[1], arg[2]
local load, sandbox, restricted = fixture(source)
local path = 'tools/lua/V2_TESTGround.lua'
local windows = { VALE = 'A', RIDGE = 'B' }
local years = { VALE = 1916, RIDGE = 1918 }
local function constant(value)
    return function()
        return value
    end
end
local function expected(window, compass)
    return ('TrenchTemplates.V2_THIONVILLE_%s_TMP_%s_000'):format(window, compass)
end
local function check_binding(map, window, id)
    confirm(map.InstanceName == id and map.UsePLayerTenchData == false)
    confirm(map.TrenchDataNorthPlayer == nil and map.TrenchDataSouthPlayer == nil)
    confirm(map.TrenchDataNorth == expected(window, 'NORTH'))
    confirm(map.TrenchDataSouth == expected(window, 'SOUTH'))
end
local function synthetic(window)
    local g = sandbox()
    local original = function()
        error('stock seed')
    end
    g.FillTrenchDataByInstance = original
    g.Get_Instance_Name = constant('RAW_LEAF')
    local install = load(path, g)
    confirm(not pcall(install, 'RIDGE_001') and g.FillTrenchDataByInstance == original)
    install(window)
    for _, count in ipairs({ 0, 1 }) do
        local map = {
            TrenchDataNorthPlayer = 'old',
            TrenchDataSouthPlayer = 'old',
            UsePLayerTenchData = true,
            CampaignMapAge = 17 + count,
            CampaignPrePlaceTrenches = count == 0,
        }
        g.MapData = map
        confirm(select('#', g.FillTrenchDataByInstance()) == 0)
        check_binding(map, window, 'RAW_LEAF')
        confirm(map.CampaignMapAge == 17 + count and map.CampaignPrePlaceTrenches == (count == 0))
    end
end
for _, window in ipairs({ 'VALE', 'RIDGE' }) do
    synthetic(window)
end
if not source then
    return
end

local commands = { 'PLAYER_COMMAND_TRENCH', 'GERMAN_COMMAND_TRNCH' }
local function objects(window, cpu, fault)
    local refs = {}
    local dy = window == 'VALE' and -11200 or 0
    for seat, faction in ipairs({ 'ALLIED', 'GERMAN' }) do
        local y = (seat == 1 and -1180 or 12420) + dy
        if fault == 'negative' then
            y = -math.abs(y)
        end
        local name = commands[seat]
        refs[name] = {
            name = name,
            world_x = seat == 1 and -4300 or 4820,
            world_y = fault == 'flat' and seat == cpu and 0 or y,
        }
        for n = 1, 2 do
            local flag = 'CAPTURE_POINT_' .. faction .. '_0' .. n .. '_000'
            refs[flag] = { name = flag, x = n, y = y }
        end
    end
    return refs
end
local function players(host, game, refs, cpu)
    local sets = {}
    function game.Create_ObjectSet()
        return {}
    end
    function game.Get_Players(set)
        sets[set] = { 1, 2, 3 }
    end
    function game.ObjectSet_Values(set)
        local i = 0
        return function()
            i = i + 1
            return sets[set][i]
        end
    end
    function host.Collect_Player_Objects(set, player)
        sets[set] = { refs[commands[player]] }
    end
    function host.Get_Object_Name(ref)
        return ref.name
    end
    function game.Get_Object_X(ref)
        return ref.world_x
    end
    function game.Get_Object_Y(ref)
        return ref.world_y
    end
    function game.Get_Player_Faction(player)
        return player == 3 and 'Invalid' or 'Faction' .. player
    end
    function game.Is_Player_Human(player)
        return player == 3 - cpu
    end
    function game.Get_Player_Team_ID(player)
        return player - 1
    end
    host.Create_ObjectSet, host.ObjectSet_Values = game.Create_ObjectSet, game.ObjectSet_Values
    host.Get_Player_Faction, host.Get_Player_Team_ID = game.Get_Player_Faction, game.Get_Player_Team_ID
    host.Get_Object_ID = tonumber
end
local function engine(g, host, id, count, attacker)
    local game, server = host.PG_Import('Libs.PGGame'), host.PG_Import('Libs.PGServer')
    game.Get_Instance_Name, game.Get_Is_Campaign = constant(id), constant(true)
    game.Get_Is_Human_Attacker, game.Is_Object_In_State = constant(attacker), constant(false)
    game.Get_Terrain_Region_Bits_At_Location_Table = constant({ 1 })
    game.Get_Campaign_Difficulty = constant(1)
    function game.Replace_Tokens(_, args)
        return table.concat(args, ':')
    end
    server.Get_Current_Defender_Strategic_Region = constant(32)
    server.Get_Current_Front_Battle_Count, server.Get_Current_Front_Age = constant(count), constant(17 + count)
    for key, value in pairs(game) do
        g[key] = value
    end
    for _, setting in ipairs({
        'BattleTimeLimit',
        'AIOffensivePressure',
        'AITargetPrioritization',
        'AISpottingFrequency',
        'AIWithdrawChance',
        'AIArtilleryAssaultBeforeCharge',
        'AIArtilleryDeviation',
    }) do
        g['Get_Campaign_Custom_Difficulty_' .. setting] = constant(-1)
    end
    g.Get_Terrain_Region_Name, g.Localize = tostring, tostring
    g.print, g.PG_Import = host.print, host.PG_Import
    g.Set_Game_Victory_Mode_None, g.Register_Global_Signal, g.Tracked_Stats_Rebuild =
        host.print, host.print, host.print
    function g.Set_Map_Environment(weather, season)
        confirm(weather == 'standard' and season == 'summer')
    end
    host.Tracked_Stats_Get_Total_For_Player = constant(0)
    host.PG_Print, host.PG_Print_Table = host.print, host.print
    host.Localize, host.Get_Instance_Name = g.Localize, g.Get_Instance_Name
    for _, name in ipairs({ 'Misc', 'InstanceInfo' }) do
        local module = load(source .. 'pglua/Design/' .. name .. '.lua', host)
        local api = host.PG_Import('Design.' .. name)
        for _, key in ipairs(module[1]) do
            api[key] = assert(module[key], key)
        end
    end
end
local function timers(g, host)
    local pending = {}
    function host.Create_Timer()
        return {}
    end
    function host.Start_Timer(timer, loop, seconds, callback)
        confirm(not loop)
        timer.seconds, timer.callback = seconds, callback
    end
    g.Create_Timer, g.Start_Timer = host.Create_Timer, host.Start_Timer
    local timer_api = host.PG_Import('Design.Timer')
    function timer_api.Create(_, name)
        pending[name] = { Start = host.Start_Timer }
        return pending[name]
    end
    return pending
end

-- Exercise TGWAI's campaign choice and LoadTrenchData, stopping before delayed SetupDefense.
local function receive(g, pending, cpu, payload)
    local ai = restricted:new():get_sandbox_env()
    ai.PG_Import, ai.print, ai.GetTime = g.PG_Import, g.print, constant(1)
    ai.PGAI = {
        Get_Local_Player = constant(cpu),
        Initialize_This_Player = function(id)
            confirm(id == cpu)
        end,
    }
    local profile = 'AI.data.'
        .. (g.Get_Is_Human_Attacker() and 'DEFEND' or 'ATTACK')
        .. (cpu == 1 and '_ALLIES' or '')
    local seen = {}
    function ai.require(name)
        confirm(not seen[name], name)
        seen[name] = true
        if name == 'AI.AICommon' then
            return
        end
        local relative = name:gsub('%.', '/') .. '.lua'
        if name == payload then
            if not layouts then
                return {}
            end
            local layout = load(layouts .. relative, ai)
            -- Only the explicit first-visit German probe may offer the shared work.
            local witness = 0
            for _, order in ipairs(layout) do
                if order.Position.X == 2420 and order.Position.Y == -1180 then
                    confirm(payload == expected('VALE', 'NORTH'))
                    witness = witness + 1
                end
            end
            confirm(witness <= 1 and #layout == 2 + witness)
            return layout
        end
        confirm(name == profile or name == 'AI.data.EVENT_LIBRARY' or name == 'AI.data.ModCompanyData', name)
        return load(source .. 'lua/' .. relative, ai)
    end
    load(source .. 'lua/AI/TGWAI.lua', ai)
    ai.InitializeAI(cpu)
    pending.Initialize.callback()
    ai.LoadTrenchData(payload)
    confirm(seen[profile] and seen[payload] and pending.SetupDefense.seconds == 5)
    local data = ai.AIData
    confirm(data.Allocations.PreBattle.SpawnTarget == commands[cpu])
    confirm(data.AttackTargets.HQTrench == commands[3 - cpu])
    local found = {}
    for _, name in ipairs(data.AttackTargets.Targets) do
        confirm(not found[name] and (g.Get_Object_By_Name(name) or name:match('_03_000$')), name)
        found[name] = true
    end
    confirm(
        #data.AttackTargets.Targets == 6
            and found.CAPTURE_POINT_ALLIED_03_000
            and found.CAPTURE_POINT_GERMAN_03_000
    )
end

local function front(window, cpu, attacker, count, fault)
    local g, host = restricted:new():get_sandbox_env(), sandbox()
    local refs, registered, rows = objects(window, cpu, fault), {}, {}
    local id = 'V2_THIONVILLE_ALLIED_' .. years[window]
    players(host, host.PG_Import('Libs.PGGame'), refs, cpu)
    engine(g, host, id, count, attacker)
    local pending = timers(g, host)
    function g.Get_Player_Name(player)
        if player == 3 then
            return 'ENVIRONMENTPLAYER'
        end
        return player == cpu and 'TEXT_CAMPAIGN_AI_NAME_100' or 'human'
    end
    local importing = true
    function g.Get_Object_By_Name(name)
        if not (fault == 'late' and importing and name:match('^CAPTURE_POINT')) then
            return refs[name]
        end
    end
    function host.Register_Object_Signal(ref, event, fn)
        confirm(not registered[ref] and event == 'ObjectCaptureEvent' and fn == g.VictoryCPCheck)
        registered[ref] = true
    end
    function host.RPC_Widget_Call_Function(_, widget, _, _, column, row, text)
        if widget == 'designerTextListBox' and column == 'Column0' then
            rows[row] = text
        end
    end
    function g.require(name)
        confirm(name == 'MapScripts.FAR_20x22_MAP_03')
        return load(source .. 'lua/MapScripts/FAR_20x22_MAP_03.lua', g)
    end
    load('mod/Data/luaversions/current/lua/MapScripts/V2_Front.lua', g)(windows[window])
    importing = false
    return g, refs, registered, pending, rows, id
end

local function observe(g, refs, cpu, window, pending)
    local map = g.MapData
    function g.SpawnPlayerAssetsCount()
        error('unexpected player or tutorial prebuild')
    end
    load(path, g)(window)
    local fill, early, payload = g.FillTrenchDataByInstance, false, nil
    function g.FillTrenchDataByInstance(...)
        confirm(select('#', ...) == 0 and not early and not map.CurrentModeStringCheck)
        confirm(map.SideAInfo.PlayerRef == 3 - cpu and map.SideBInfo.PlayerRef == cpu)
        confirm(
            map.SideAInfo.CTrenchObjRef == refs[commands[3 - cpu]]
                and map.SideBInfo.CTrenchObjRef == refs[commands[cpu]]
        )
        confirm(not payload and map.TrenchDataNorth:match('FAR_'))
        early = true
        return fill(...)
    end
    function g.Send_AI_Function_Call(player, method, key)
        confirm(early and not payload and player == cpu and method == 'LoadTrenchData')
        payload = key
    end
    g.Main_NoLoad()
    pending.T1.callback()
    confirm(early and map.CurrentModeStringCheck == 'CAMPAIGN')
    return payload
end

local function check_points(map, refs, registered, fault)
    local points = fault == 'late' and 1 or 3
    for _, side in ipairs({ map.SideAInfo, map.SideBInfo }) do
        confirm(side.CPoints.CPointsOwned == points and side.CPoints.CPointsMax == points * 2)
    end
    for name, ref in pairs(refs) do
        local missing = fault == 'late' and name:match('^CAPTURE_POINT')
        confirm((registered[ref] == true) == not missing, name)
    end
end

local function replay(window, cpu, attacker, count, fault)
    local g, refs, registered, pending, rows, id = front(window, cpu, attacker, count, fault)
    local payload = observe(g, refs, cpu, window, pending)
    local map = g.MapData
    check_binding(map, window, id)
    if fault == 'flat' then
        confirm(not payload)
        return
    end
    if fault == 'negative' then
        confirm(map.SideAInfo.CTrenchMapLoc == 'SOUTH' and map.SideBInfo.CTrenchMapLoc == 'SOUTH')
        confirm(payload == expected(window, 'SOUTH'))
        return
    end
    confirm(payload == expected(window, cpu == 1 and 'SOUTH' or 'NORTH'))
    check_points(map, refs, registered, fault)
    if fault then
        return
    end
    receive(g, pending, cpu, payload)
    g.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    confirm(map.CampaignPrePlaceTrenches == (count == 0) and (count > 0 or map.CampaignMapAge == 27))
    confirm(pending.CTrenchPauseTimer.callback == g.CTrenchPauseTimer)
    g.SetObjectiveTimer.callback()
    confirm(
        rows.designerTextListBoxrow1
            == 'DF ' .. windows[window] .. '  R32  N' .. count .. '  Age' .. (17 + count)
    )
    confirm(rows.designerTextListBoxrow2 == '6:3' and rows.designerTextListBoxrow4 == id)
    g.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(map.MainTimer.callback == g.MainObjectiveTimerComplete and map.MainTimer.seconds == 1800)
    check_binding(map, window, id)
end

-- Without the adapter a fresh instance silently offers the stock default, even on repeat visits.
local function fallback(window, cpu)
    local g = front(window, cpu, true, 1)
    g.PGServer.Get_Instance_Random_Template_Value = constant(2)
    local received
    function g.Send_AI_Function_Call(_, method, key)
        confirm(method == 'LoadTrenchData')
        received = key
    end
    g.Start()
    local side = cpu == 1 and 'SOUTH' or 'NORTH'
    confirm(received == 'TrenchTemplates.FAR_20x22_MAP_03_TMP_' .. side .. '_000')
end

for _, window in ipairs({ 'VALE', 'RIDGE' }) do
    for cpu = 1, 2 do
        for count = 0, 1 do
            replay(window, cpu, true, count)
            replay(window, cpu, false, count)
        end
        fallback(window, cpu)
        replay(window, cpu, true, 0, 'late')
        replay(window, cpu, true, 0, 'flat')
    end
end

-- Absolute sign, not relative position: even the northernmost HQ would receive SOUTH here.
replay('VALE', 2, true, 0, 'negative')
