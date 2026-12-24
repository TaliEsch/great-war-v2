-- Public controls, then optional real campaign map + AI imports. No native objects or purchases.
local fixture, confirm = dofile('tools/lua/harness.lua')
local source, layouts = arg[1], arg[2]
local pilot = arg[4] == 'return'
local verdun = arg[3] == 'verdun'
confirm(not pilot or verdun and layouts and source, 'missing pilot sources')
local third = arg[3] == 'ornes' or verdun
local network = arg[3] == 'network' or third
local deeper = arg[3] == 'second' or network
confirm(
    not arg[3] or ((arg[3] == 'advance' or deeper) and layouts),
    'expected optional advance or second/network with layouts'
)
local load, sandbox, restricted = fixture(source)
local path = 'tools/lua/V2_TESTGround.lua'
local windows = { VALE = 'A', RIDGE = 'B', ADVANCE = 'B', ORNES = 'C' }
local advanced = 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916'
local leaves = { ADVANCE = advanced, ORNES = 'V2_THIONVILLE_EXT_SLICE3_ALLIED_1916' }
local years = { VALE = 1916, RIDGE = 1918 }
local function constant(value)
    return function()
        return value
    end
end
local function expected(window, compass)
    local stem = leaves[window] or ('V2_THIONVILLE_' .. window)
    return ('TrenchTemplates.%s_TMP_%s_000'):format(stem, compass)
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
    local install = load(path, g)
    confirm(not pcall(install, window) and not g.FillTrenchDataByInstance)
    g.FillTrenchDataByInstance = original
    confirm(not pcall(install, 'RIDGE_001') and g.FillTrenchDataByInstance == original)
    install(window)
    local id = leaves[window] and leaves[window]:lower() or 'v2_thionville_allied_' .. years[window]
    g.MapData = {}
    local function refuse(value)
        g.Get_Instance_Name = constant(value)
        local ok, message = pcall(g.FillTrenchDataByInstance)
        confirm(not ok and tostring(message):match('wrong Thionville window for this leaf$'))
        confirm(next(g.MapData) == nil)
    end
    refuse(nil)
    refuse(1916)
    refuse('V2_THIONVILLE_EXT_SLICE2')
    if window == 'ADVANCE' then
        refuse('V2_THIONVILLE_ALLIED_1918')
    else
        refuse(advanced)
    end
    refuse('V2_THIONVILLE_ALLIED_' .. (window == 'VALE' and 1918 or 1916))
    g.Get_Instance_Name = constant(id)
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
        check_binding(map, window, id)
        confirm(map.CampaignMapAge == 17 + count and map.CampaignPrePlaceTrenches == (count == 0))
    end
end
for _, window in ipairs({ 'VALE', 'RIDGE', 'ADVANCE', 'ORNES' }) do
    synthetic(window)
end
if not source then
    return
end

local commands = { 'PLAYER_COMMAND_TRENCH', 'GERMAN_COMMAND_TRNCH' }
local sites = {
    VALE = { { -4300, -12380 }, { 4820, 1220 } },
    RIDGE = { { -4300, -1180 }, { 4820, 12420 } },
    ORNES = { { 4820, -9980 }, { 6740, 12420 } },
    ADVANCE = network and { { -7660, -9980 }, { 4820, 12420 } } or { { -7660, -8380 }, { 4820, 10820 } },
}
local function objects(window, cpu, fault)
    local refs = {}
    for seat, faction in ipairs({ 'ALLIED', 'GERMAN' }) do
        local x, y = unpack(sites[window][seat])
        if fault == 'negative' then
            y = -math.abs(y)
        end
        local name = commands[seat]
        refs[name] = {
            name = name,
            world_x = x,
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
    game.Get_Trench_Occupation, game.Get_Object_Name = constant(0), host.Get_Object_Name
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
    server.Get_Current_Defender_Strategic_Region = constant(pilot and 19 or 32)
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
    local pending = { raw = {} }
    function host.Create_Timer()
        local timer = {}
        table.insert(pending.raw, timer)
        return timer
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

local function second(layout, north, window)
    local offers = north
            and {
                { -6700, 4420, '', 270 },
                { -8140, 5220, '_05', 211 },
                { 6740, 4420, '', 270 },
                { 8180, 5220, '_01', 329 },
            }
        or {}
    if network and north then
        offers = {
            { -2860, 4420, '', 270 },
            { -1420, 5220, '_01', 329 },
            { 2900, 4420, '', 270 },
            { 4340, 5220, '_01', 329 },
        }
    end
    if north and window == 'ORNES' then
        offers = {
            { -7180, 3620, '', 270 },
            { -5740, 4420, '_01', 329 },
            { 10100, 6820, '', 270 },
            { 11540, 7620, '_01', 329 },
        }
    end
    if verdun and not north then
        offers = window == 'ORNES' and { { -11500, -3580, '_03', 90 }, { 9140, -5980, '_03', 90 } }
            or { { -8140, -5980, '_03', 90 }, { 5300, -5980, '_03', 90 } }
    end
    confirm(#layout == #offers)
    for n, expectedOffer in ipairs(offers) do
        local x, y, suffix, facing = unpack(expectedOffer)
        local row = layout[n]
        confirm(row.Position.X == x and row.Position.Y == y)
        confirm(row.ObjectType == 'FIRING_TRENCH_BASIC' .. suffix and math.abs(row.Facing - facing) < 0.1)
    end
end

-- The W69 baseline excludes the shared pad entirely. In the northward experiment only
-- VALE's German buyer gets an extra first offer. Pin all centres, not just exact pad matches.
local function check_layout(layout, window, cpu)
    local north = cpu == 2
    if leaves[window] then
        second(layout, north, window)
        return
    end
    local extra = arg[3] == 'advance' and window == 'VALE' and north and 1 or 0
    local function order(index, x, y)
        local item = layout[index]
        confirm(item.Position.X == x and item.Position.Y == y)
        confirm(item.ObjectType == (north and 'FIRING_TRENCH_BASIC' or 'FIRING_TRENCH_BASIC_03'))
        confirm(math.abs(item.Facing - (north and 270 or 90)) < 0.03)
    end
    confirm(#layout == 2 + extra)
    if extra == 1 then
        order(1, 2420, -1180)
    end
    local y = (north and 8420 or 2820) - (window == 'VALE' and 11200 or 0)
    order(1 + extra, north and -7180 or -7660, y)
    order(2 + extra, north and 7220 or 7700, y)
end

-- Exercise TGWAI's campaign choice and LoadTrenchData, stopping before delayed SetupDefense.
local function receive(g, pending, cpu, payload, window)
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
            check_layout(layout, window, cpu)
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
    local id = leaves[window] or ('V2_THIONVILLE_ALLIED_' .. years[window])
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
    local modules = {}
    function g.require(name)
        if pilot and name:match('^V2%.') then
            local file = layouts .. name:gsub('%.', '/') .. '.lua'
            modules[name] = modules[name] or load(file, g)
            return modules[name]
        end
        confirm(name == 'MapScripts.FAR_20x22_MAP_03')
        return load(source .. 'lua/MapScripts/FAR_20x22_MAP_03.lua', g)
    end
    if pilot then
        load(layouts .. 'MapScripts/V2_FirstField.lua', g)
    else
        load('mod/Data/luaversions/current/lua/MapScripts/V2_Front.lua', g)(windows[window])
    end
    importing = false
    return g, refs, registered, pending, rows, id
end

local function observe(g, refs, cpu, window, pending)
    local map = g.MapData
    function g.SpawnPlayerAssetsCount()
        error('unexpected player or tutorial prebuild')
    end
    if not pilot then
        load(path, g)(window)
    end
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

local function phases(g, window, id, count, pending, rows)
    local map = g.MapData
    g.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    confirm(map.CampaignPrePlaceTrenches == (count == 0) and (count > 0 or map.CampaignMapAge == 27))
    confirm(pending.CTrenchPauseTimer.callback == g.CTrenchPauseTimer)
    confirm(#pending.raw == 1 and pending.raw[1] == g.SetObjectiveTimer)
    g.SetObjectiveTimer.callback()
    pending.CTrenchPauseTimer.callback()
    confirm(pending.CTrenchPauseTimerAgain.callback == g.CTrenchPauseTimer and #pending.raw == 1)
    confirm(
        rows.designerTextListBoxrow1
            == 'DF ' .. windows[window] .. '  R32  N' .. count .. '  Age' .. (17 + count)
    )
    confirm(rows.designerTextListBoxrow2 == '6:3' and rows.designerTextListBoxrow4 == id)
    g.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(map.MainTimer.callback == g.MainObjectiveTimerComplete and map.MainTimer.seconds == 1800)
    confirm(#pending.raw == 3 and pending.raw[2] == map.MainTimer)
    confirm(pending.raw[3].callback == g.Misc.CreateVisualTimerTracker_Localized)
    check_binding(map, window, id)
end

local function replay(window, cpu, attacker, count, fault)
    local g, refs, registered, pending, rows, id = front(window, cpu, attacker, count, fault)
    if pilot then
        g.PGServer.Get_Instance_Random_Template_Value = constant(2)
    end
    local payload = observe(g, refs, cpu, window, pending)
    if pilot then
        confirm(payload == expected(window, cpu == 1 and 'SOUTH' or 'NORTH'), tostring(payload))
    end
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
    receive(g, pending, cpu, payload, window)
    if pilot then
        for _, text in pairs(rows) do
            confirm(not text:find('InstanceInfo', 1, true), text)
        end
        return
    end
    phases(g, window, id, count, pending, rows)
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

local function campaigns()
    if third then
        return { 'ADVANCE', 'ORNES' }
    end
    if deeper then
        return { 'ADVANCE' }
    end
    return { 'VALE', 'RIDGE' }
end
local function scenarios(tested)
    if pilot then
        for _, window in ipairs(tested) do
            for seat = 1, 2 do
                replay(window, seat, true, 0)
                replay(window, seat, true, 1)
            end
        end
        print('Both player fields: real stock Start and AI LoadTrenchData, north and south')
        return
    end
    for _, window in ipairs(tested) do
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

    -- May and a June return: stock must not seed the south, even when a fresh battle is old enough.
    if not layouts then
        replay('ADVANCE', 2, true, 0)
        replay('ADVANCE', 2, true, 1)
    end

    -- Absolute sign, not relative position: even the northernmost HQ would receive SOUTH here.
    replay('VALE', 2, true, 0, 'negative')
end
scenarios(campaigns())
