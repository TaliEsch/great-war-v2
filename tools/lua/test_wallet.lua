-- Synthetic role and fault controls; private sealing also exercises the real field entry and objective builder.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox, restricted, _, field = host_fixture(source)
local instance = 'V2_WAIST_00'

-- Private seal: top-level imports only. No initialization, RPC or game orders.
local function commander(script)
    local env = restricted:new():get_sandbox_env()
    env.PG_Import = sandbox().PG_Import
    local calls, entered = 0, false
    local function main()
        confirm(not entered)
        entered = true
        load(dir .. 'AI/TGWAI.lua', env)
    end
    env.require = function(name)
        if name == 'AI.TGWAI' then
            main()
        elseif name == 'AI.AICommon' then
            load(source .. 'lua/AI/AICommon.lua', env)
        elseif name == 'AI.V2_TESTDuty' then
            calls = calls + 1
            local init, update = env.InitializeAI, env.UpdateAI
            confirm(type(init) == 'function' and type(update) == 'function')
            load(dir .. 'AI/V2_TESTDuty.lua', env)
            confirm(init == env.InitializeAI and update == env.UpdateAI)
        else
            return {}
        end
        return true
    end
    if script then
        load(dir .. 'AI/' .. script .. '.lua', env)
    else
        main()
    end
    confirm(entered and calls == 1)
end

local function duty()
    commander()
    commander('V2_TESTFlat')
    commander('V2_TESTArt')
    for _, profile in ipairs({ 'ATTACK', 'DefaultData' }) do
        local env = restricted:new():get_sandbox_env()
        local data
        env.require = function(name)
            if name == 'AI.data.EVENT_LIBRARY' then
                env.EventLibrary = {}
            else
                confirm(name == 'AI.V2_TEST' .. profile and not data)
                data = env.AIData
                load(dir .. 'AI/V2_TEST' .. profile .. '.lua', env)
            end
        end
        load(dir .. 'AI/data/' .. profile .. '.lua', env)
        confirm(type(data) == 'table' and data == env.AIData)
    end
    for _, file in ipairs({ 'V2_TESTAddA', 'AI/V2_TESTAddB', 'AI/V2_TESTAddC' }) do
        load(dir .. file .. '.lua', {})
    end
end

if arg[3] == 'duty' then
    duty()
end

local function install(env, phase, fill)
    if dir then
        return field(dir, env, instance, phase)
    end
    local writes = {}
    env.GamePhaseStarted_Handler = phase or function() end
    env.FillTrenchDataByInstance = fill
    env.Get_Instance_Name = function()
        return instance
    end
    env.SetObjectiveText = function()
        return 'stock', nil, 5
    end
    env.Phase01_ObjectiveObjects =
        { Bonus_01 = { Obj = 'designerTextListBoxrow1' }, Bonus_02 = { Obj = 'designerTextListBoxrow2' } }
    env.Misc = {
        ListBoxText_Set_Text = function(group, row, text, flag)
            confirm(group == 'designerTextListBox' and flag == false)
            if row == group .. 'row1' then
                writes[#writes + 1] = text
            else
                confirm(row == group .. 'row2')
            end
        end,
        ListBoxText_Set_Hidden = function(group, flag)
            confirm(group == 'designerTextGroup' and flag == false)
        end,
    }
    load('tools/lua/V2_TESTWallet.lua', env)
    return function(i)
        return writes[i]
    end
end
local function sides(env, h, ai, fault)
    env.MapData = {
        ShowInstanceNameTimer = true,
        CurrentModeStringCheck = fault == 'mode' and 'CAMPAIGN' or 'SKIRMISH',
        SideAInfo = {
            FactionRef = 'Faction1',
            TeamRef = 1,
            PlayerRef = h,
            CPoints = { CPointsMax = 2, CPointsOwned = 2 },
        },
        SideBInfo = { FactionRef = 'Faction2', TeamRef = fault == 'team' and 1 or 0, PlayerRef = ai },
    }
    env.Is_Player_Human = function(p)
        return p == h or fault == 'two'
    end
end
local blocked = {
    late = true,
    mode = true,
    team = true,
    faction = true,
    reversed = true,
    two = true,
    duplicate = true,
    missing = true,
    instance = true,
    handle = true,
}
local bad_amount = { fraction = 0.5, negative = -1, excess = 1000000, text = '5' }
local function vary(env, fault)
    local a, b = env.MapData.SideAInfo, env.MapData.SideBInfo
    if fault == 'duplicate' then
        b.PlayerRef = a.PlayerRef
    elseif fault == 'missing' then
        a.PlayerRef = nil
    elseif fault == 'faction' then
        b.FactionRef = a.FactionRef
    elseif fault == 'reversed' then
        a.FactionRef, b.FactionRef = 'Faction2', 'Faction1'
    elseif fault == 'swapped' then
        a.TeamRef, b.TeamRef = 0, 1
    elseif fault == 'instance' then
        env.Get_Instance_Name = function()
            return 'other'
        end
    elseif fault == 'handle' then
        env.Phase01_ObjectiveObjects.Bonus_01.Obj = 'designerTextListBoxrow1bad'
    end
end
local function readings(line, fault, battle)
    local missing = bad_amount[fault] or fault == 'throw'
    confirm(line(1) == 'S H6684/?/? G' .. (missing and '?' or '6000') .. '/?/?/?')
    battle(1)
    battle(2)
    confirm(line(2) == 'L H6679/?/? G' .. (missing and '?' or '0') .. '/?/?/?')
end
local function replay(fault)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local reads, phases = 0, 0
    local h, ai = {}, {}
    local function phase(_, extra)
        confirm(extra == h)
        phases = phases + 1
        return phases, nil, ai
    end
    local line = install(env, phase)
    sides(env, h, ai, fault)
    vary(env, fault)
    env.Get_Player_Currency = function(p)
        reads = reads + 1
        if p == h then
            return phases == 0 and 6684 or 6679
        end
        if fault == 'throw' then
            error('offline')
        end
        if bad_amount[fault] then
            return bad_amount[fault]
        end
        return phases == 0 and 6000 or 0
    end
    local function battle(n)
        local x, y, z = env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' }, h)
        confirm(x == n and y == nil and z == ai)
    end
    if fault == 'late' then
        battle(1)
    end
    local first, blank, last = env.SetObjectiveText()
    if not dir then
        env.Phase01_ObjectiveObjects.Bonus_01.Obj = 'designerTextListBoxrow1'
        env.SetObjectiveText()
        confirm(first == 'stock' and blank == nil and last == 5)
    end
    if blocked[fault] then
        battle(phases + 1)
        confirm(reads == 0)
        if not dir then
            confirm(line(1) == nil)
        end
        return
    end
    readings(line, fault, battle)
    if not dir then
        env.SetObjectiveText()
    end
    confirm(reads == 4)
end
replay()
for _, fault in ipairs({
    'throw',
    'fraction',
    'team',
    'faction',
    'reversed',
    'two',
    'late',
    'mode',
    'swapped',
    'text',
    'negative',
    'excess',
}) do
    if not dir or fault ~= 'mode' then
        replay(fault)
    end
end
if not dir then
    for _, fault in ipairs({ 'duplicate', 'missing', 'instance', 'handle' }) do
        replay(fault)
    end
    local env = sandbox()
    local line = install(env, function(data)
        return data
    end)
    sides(env, {}, {})
    env.Get_Player_Currency = function()
        return 999999
    end
    env.SetObjectiveText()
    local pre = { PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' }
    confirm(env.GamePhaseStarted_Handler(pre) == pre)
    confirm(env.GamePhaseStarted_Handler('malformed') == 'malformed')
    confirm(line(2) == nil)
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(line(2) == 'L H999999/?/? G999999/?/?/?')
end

-- Give the real Belleau binder just its two HQs and four points. The first
-- balance must be read before it writes the layout paths, not on return.
local function fieldObjects(env, trace)
    local a, b = env.MapData.SideAInfo, env.MapData.SideBInfo
    a.CTrenchObjRef, a.CTrenchMapLoc = 'PLAYER_COMMAND_TRENCH', 'SOUTH'
    b.CTrenchObjRef, b.CTrenchMapLoc = 'GERMAN_COMMAND_TRNCH', 'NORTH'
    local function identity(name)
        return name
    end
    env.Get_Object_By_Name = function(name)
        trace.beforeBind = trace.reads
        if not name:match('_03_000$') then
            return name
        end
    end
    env.Get_Object_Name, env.Get_Object_ID = identity, identity
    env.Is_Object_Valid = function(name)
        return name ~= nil
    end
    env.Get_Capture_Point_Owning_Team = function(name)
        return name:find('GERMAN') and b.TeamRef or a.TeamRef
    end
end
local function capture(env)
    local rows, writes = {}, {}
    local write = env.Misc.ListBoxText_Set_Text
    env.Misc.ListBoxText_Set_Text = function(group, row, text, flag)
        confirm(flag == false and group == 'designerTextListBox')
        confirm(row == group .. 'row1' or row == group .. 'row2')
        confirm(#text <= 35 and text:match('^[ -~]+$'))
        rows[row] = text
        writes[#writes + 1] = text
        return write(group, row, text, flag)
    end
    return function(main, early, count)
        confirm(rows.designerTextListBoxrow1 == main and rows.designerTextListBoxrow2 == early)
        confirm(#writes == count)
    end
end

local function counters(env, h, ai, trace)
    local function index(player)
        trace.reads = trace.reads + 1
        if player == h then
            return 1
        end
        confirm(player == ai)
        return 2
    end
    env.Get_Player_Currency = function(player)
        return trace.funds[index(player)]
    end
    local game = env.PGGame or {}
    env.PGGame = game
    game.Get_Player_Population = function(player)
        return trace.pop[index(player)]
    end
    game.Get_Object_Attribute_Value = function(player, key)
        local side = index(player)
        if key == 'EliteCompanyGermanCount' then
            confirm(side == 2)
            return trace.elite
        end
        confirm(key == (side == 1 and 'InfantryCompanyBritishCount' or 'InfantryCompanyGermanCount'))
        return trace.regular[side]
    end
end

local function bind(env, h, ai, trace, fault, check)
    local map = env.MapData
    local x, y, z = env.FillTrenchDataByInstance(h, nil, ai)
    local expected = fault and 0 or 7
    confirm(trace.reads == expected)
    check(nil, nil, 0)
    map.SideBInfo.PlayerRef = ai
    map.CurrentModeStringCheck = nil
    if dir then
        confirm(trace.beforeBind == expected)
        local prefix = 'TrenchTemplates.' .. instance .. '_TMP_'
        confirm(map.InstanceName == instance and map.UsePLayerTenchData == true)
        confirm(map.TrenchDataNorth == prefix .. 'NORTH_000' and map.TrenchDataSouth == prefix .. 'SOUTH_000')
        confirm(map.TrenchDataNorthPlayer == map.TrenchDataNorth .. '_PLAYER')
        confirm(map.TrenchDataSouthPlayer == map.TrenchDataSouth .. '_PLAYER')
    else
        confirm(x == h and y == nil and z == ai)
        env.FillTrenchDataByInstance()
        confirm(trace.calls == 2 and trace.reads == expected)
    end
    return expected
end

local function experiment(fault)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local trace = { reads = 0, funds = { 6700, 12000 }, pop = { 0, 2 }, regular = { 160, 140 }, elite = 20 }
    local h, ai = {}, {}
    trace.calls = 0
    local function fill(...)
        trace.calls = trace.calls + 1
        return ...
    end
    local function phase(data)
        if data.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' then
            trace.funds, trace.pop, trace.regular, trace.elite = { 6679, 6001 }, { 1, 6 }, { 159, 138 }, 18
        end
        return data
    end
    local line = install(env, phase, fill)
    local check = capture(env)
    sides(env, h, ai, 'swapped')
    fieldObjects(env, trace)
    counters(env, h, ai, trace)
    env.Get_Is_Campaign = function()
        return fault == 'campaign' and trace.calls == 0
    end
    local map = env.MapData
    map.CurrentModeStringCheck = nil
    if fault == 'late' then
        env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    elseif fault == 'invalid' then
        map.SideBInfo.PlayerRef = h
    elseif fault == 'mode' then
        map.CurrentModeStringCheck = 'SKIRMISH'
    end
    local expected = bind(env, h, ai, trace, fault, check)
    map.CurrentModeStringCheck = 'SKIRMISH'
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    trace.funds, trace.pop, trace.regular, trace.elite = { 6700, 6750 }, { 0, 4 }, { 160, 139 }, 19
    env.SetObjectiveText()
    local early = fault and 'F ?' or 'F H6700/160/0 G12000/140/20/2'
    local setup = 'S H6700/160/0 G6750/139/19/4'
    check(setup, early, 2)
    confirm(line(1) == setup and trace.reads == expected + 7)
    local battle = { PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' }
    confirm(env.GamePhaseStarted_Handler(battle) == battle)
    env.GamePhaseStarted_Handler(battle)
    local live = 'L H6679/159/1 G6001/138/18/6'
    check(live, early, 3)
    confirm(line(2) == live and trace.reads == expected + 14)
    confirm(next(h) == nil and next(ai) == nil and map.SideAInfo.CPoints.CPointsOwned == 2)
end
experiment()
experiment('late')
experiment('invalid')
experiment('mode')
if not dir then
    -- The real Belleau binder rejects campaign outright. Let the synthetic
    -- binder continue so Setup can expose the missed first sample.
    experiment('campaign')
    for _, missing in ipairs({ 'SetObjectiveText', 'GamePhaseStarted_Handler' }) do
        local env = sandbox()
        local function fill() end
        local function stock() end
        env.FillTrenchDataByInstance = fill
        env.SetObjectiveText, env.GamePhaseStarted_Handler = stock, stock
        env[missing] = nil
        load('tools/lua/V2_TESTWallet.lua', env)
        confirm(env.FillTrenchDataByInstance == fill and env[missing] == nil)
    end
end

-- A failed getter loses one field, not its neighbours. A broken second row
-- must not replace the clock, spend a second sample or suppress Live.
local function partial()
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local line = install(env, nil)
    local check = capture(env)
    local h, ai = {}, {}
    sides(env, h, ai)
    local game = env.PGGame or {}
    env.PGGame = game
    local atLimit = false
    game.Get_Object_Attribute_Value = function(player, key)
        if atLimit then
            return 999
        elseif player == h then
            error('offline')
        elseif key == 'InfantryCompanyGermanCount' then
            return nil
        end
        return 0
    end
    game.Get_Player_Population = function(player)
        if atLimit then
            return 99
        end
        return player == h and 100 or 1
    end
    env.SetObjectiveText()
    local setup = 'S H?/?/? G?/?/0/1'
    check(setup, 'F ?', 2)
    confirm(line(1) == setup)
    local function maximumFunds()
        return 999999
    end
    atLimit = true
    -- Leave stock Live installed in this private replay. Its timer and both
    -- score updates must run before the wallet sees the post-callback funds.
    local events = ''
    if dir then
        env.Misc.InitializePhaseTimer_Localized = function(map, objective, key)
            confirm(map == env.MapData and objective == env.Phase01_ObjectiveObjects.MainObjective)
            confirm(key == 'MainTimer' and objective.Obj == 'designerTextListBoxrow3')
            events = events .. 'T'
        end
        env.Tracked_Stats_Rebuild = function()
            events = events .. 'R'
        end
        env.Misc.UpdatePlayerScore = function(side)
            if side == env.MapData.SideAInfo then
                events = events .. 'A'
            else
                confirm(side == env.MapData.SideBInfo)
                events = events .. 'B'
                env.Get_Player_Currency = maximumFunds
            end
        end
    else
        env.Get_Player_Currency = maximumFunds
    end
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(not dir or events == 'TRAB')
    local maximum = 'L H999999/999/99 G999999/999/999/99'
    check(maximum, 'F ?', 3)
    confirm(line(2) == maximum)
end
partial()
if not dir then
    local env = sandbox()
    local calls = 0
    local line = install(env, function() end, function()
        calls = calls + 1
        error('stock fill')
    end)
    local check = capture(env)
    sides(env, {}, {})
    env.MapData.CurrentModeStringCheck = nil
    env.Get_Is_Campaign = function()
        return true
    end
    local ok, reason = pcall(env.FillTrenchDataByInstance)
    confirm(not ok and reason:match('stock fill') and calls == 1)
    env.MapData.CurrentModeStringCheck = 'SKIRMISH'
    env.Phase01_ObjectiveObjects.Bonus_02.Obj = 'designerTextListBoxrow3'
    env.SetObjectiveText()
    check('S H?/?/? G?/?/?/?', nil, 1)
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    check('L H?/?/? G?/?/?/?', nil, 2)
    confirm(line(3) == nil)
end
