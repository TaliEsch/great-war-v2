-- Replay the TEST wrappers without an engine. Optional source root adds the private stock run.
local host_fixture, confirm, support = dofile('tools/lua/harness.lua')
local source = arg[1]
local load, sandbox, restricted, _, field = host_fixture(source)
local survey = 'tools/lua/V2_TESTSurvey.lua'
local pre = { PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' }
local live = { PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' }
local group = 'designerTextListBox'
local current, early = group .. 'row2', group .. 'row3'
local trench = 'B02 2420,-1180 @90 F1 001 0/1'
local function environment()
    return restricted and restricted:new():get_sandbox_env() or sandbox()
end

-- All four callbacks must forward the argument count, holes and trailing nils in both directions.
local function fixture(fault, low, high)
    local e = environment()
    local state = { reads = 0, writes = 0, result = 'none', hud = {}, events = {} }
    local function mark(label)
        table.insert(state.events, label)
    end
    e.require = function(key)
        if fault == 'import' then
            error('not installed')
        end
        return function(x, y, dig)
            state.strip = { x, y, dig }
            mark(key .. ':' .. tostring(x) .. ',' .. tostring(y))
            state.reads = state.reads + 1
            if state.result == 'missing' then
                return nil
            end
            if state.result == 'raise' then
                error('reader')
            end
            return state.result
        end
    end
    e.Get_Is_Campaign = function()
        if fault == 'mode' then
            error('unknown campaign')
        end
        return fault ~= 'skirmish'
    end
    e.MapData = {}
    e.Phase01_ObjectiveObjects = { Bonus_02 = { Obj = current }, MainObjective = { Obj = early } }
    e.Misc = {
        ListBoxText_Set_Text = function(box, row, text, localized)
            mark(box .. ':' .. tostring(localized) .. ':' .. row)
            state.writes = state.writes + 1
            if state.failed == row then
                error('HUD')
            end
            state.hud[row] = text
        end,
    }
    local function stock(label)
        return function(...)
            mark(label)
            if state.failStock then
                error('stock failure')
            end
            local data, gap, token = ...
            confirm(select('#', ...) == 4 and gap == nil and token == state and select(4, ...) == nil)
            if data == live then
                state.hud[early] = 'clock'
            end
            return nil, token, nil, data, nil
        end
    end
    if fault ~= 'no fill' then
        e.FillTrenchDataByInstance = stock('ground')
    end
    e.GamePhaseStarted_Handler, e.SetObjectiveText = stock('phase'), stock('front')
    e.CTrenchPauseTimer = stock('tick')
    if fault == 'no phase' then
        e.GamePhaseStarted_Handler = nil
    elseif fault == 'no setup' then
        e.SetObjectiveText = nil
    end
    local fill = e.FillTrenchDataByInstance
    local bind = confirm(load(survey, e))
    if fault ~= 'unbound' then
        bind(function()
            if fault == 'bounds' then
                error('unavailable')
            end
            return state.bounds
        end, low, high)
    end
    if fault == 'no phase' or fault == 'no setup' then
        confirm(e.FillTrenchDataByInstance == fill)
    end
    local function call(fn, data)
        local function check(...)
            local a, b, c, d, f = ...
            confirm(select('#', ...) == 5 and a == nil and b == state and c == nil and d == data and f == nil)
        end
        check(fn(data, nil, state, nil))
    end
    function state.fill()
        call(e.FillTrenchDataByInstance)
    end
    function state.prepare()
        e.MapData.CurrentModeStringCheck = fault == 'skirmish' and 'SKIRMISH' or 'CAMPAIGN'
        call(e.GamePhaseStarted_Handler, pre)
    end
    function state.text()
        call(e.SetObjectiveText)
    end
    function state.deploy()
        state.prepare()
        state.text()
    end
    function state.battle()
        call(e.GamePhaseStarted_Handler, live)
    end
    function state.step()
        call(e.CTrenchPauseTimer)
    end
    return state, e
end

local function sequence()
    local s = fixture()
    s.fill()
    confirm(s.strip[3] == false)
    s.result = trench
    s.fill()
    s.step()
    s.deploy()
    local read = 'MapScripts.V2_TESTWork:2420,-1180'
    local write = group .. ':false:'
    confirm(table.concat(s.events, '|') == table.concat({
        read,
        'ground',
        'ground',
        'tick',
        'phase',
        'front',
        write .. early,
        read,
        write .. current,
    }, '|'))
    confirm(s.hud[early] == 'E none' and s.hud[current] == 'D0 ' .. trench)
    s.result = 'multi'
    s.step()
    confirm(s.reads == 2)
    s.step()
    confirm(s.events[#s.events - 2] == 'tick' and s.hud[current] == 'D1 multi')
    s.step()
    s.result = 'raise'
    s.battle()
    confirm(s.events[#s.events - 2] == 'phase' and s.hud[current] == 'L0 ?' and s.hud[early] == 'clock')
    s.result, s.hud[current] = 'A 2420,-1180 @-90 F2 011 1/0', 'stock points'
    s.step()
    confirm(s.hud[current] == 'stock points')
    s.step()
    confirm(s.hud[current] == 'L1 ' .. s.result)
    s.deploy()
    confirm(s.hud[early] == 'clock' and s.writes == 5)
    for _ = 1, 200 do
        s.step()
    end
    confirm(s.reads == 105 and s.hud[current] == 'L1 ' .. s.result)
    s.failStock = true
    local ok, message = pcall(s.step)
    confirm(not ok and tostring(message):match('stock failure') and s.reads == 105)
end
sequence()

-- Even a partial strip must stay in Dig mode; Work rejects it without probing the pad.
local function stripBinding(low, high)
    local s = fixture(nil, low, high)
    for _, step in ipairs({ s.fill, s.deploy, s.battle }) do
        s.strip = nil
        step()
        confirm(s.strip[1] == low and s.strip[2] == high and s.strip[3] == true)
    end
end
stripBinding(-14400, -8000)
stripBinding(nil, -8000)
stripBinding(-14400, nil)

for _, fault in ipairs({ 'no phase', 'no setup' }) do
    local s = fixture(fault)
    s.fill()
    confirm(s.reads == 0 and table.concat(s.events) == 'ground')
end

local function phaseOrder()
    local late = fixture()
    late.fill()
    late.prepare()
    late.battle()
    confirm(late.writes == 0)
    late.text()
    confirm(late.writes == 1 and late.hud[early] == 'clock' and late.hud[current] == 'L0 none')

    local reload, e = fixture()
    e.MapData.CurrentModeStringCheck = 'CAMPAIGN'
    reload.battle()
    reload.text()
    reload.step()
    reload.step()
    confirm(reload.reads == 0 and reload.writes == 0 and reload.hud[early] == 'clock')
end
phaseOrder()

for _, fault in ipairs({ 'import', 'mode', 'no fill', 'raise', 'skirmish' }) do
    local s = fixture(fault)
    s.result = 'raise'
    if fault ~= 'no fill' then
        s.fill()
    end
    s.result = trench
    s.deploy()
    if fault == 'skirmish' then
        s.battle()
        s.step()
        s.step()
        confirm(s.reads == 0 and s.writes == 0)
    else
        confirm(s.hud[early] == 'E ?' and s.hud[current] == 'D0 ' .. (fault == 'import' and '?' or trench))
    end
end
for _, result in ipairs({ 'missing', false, {}, '', 'x\n', string.rep('x', 37) }) do
    local s = fixture()
    s.result = result
    s.fill()
    s.deploy()
    confirm(s.hud[early] == 'E ?' and s.hud[current] == 'D0 ?')
end
local function rectangle(fault, text, expected)
    local s = fixture(fault)
    s.bounds = text
    s.fill()
    s.deploy()
    for _ = 1, 4 do
        s.step()
    end
    confirm(s.hud[early] == expected and s.hud[current] == 'D2 none')
    for _ = 1, 4 do
        s.step()
    end
    confirm(s.hud[early] == 'E none' and s.hud[current] == 'D4 none')
    s.battle()
    for _ = 1, 8 do
        s.step()
    end
    confirm(s.hud[early] == 'clock' and s.hud[current] == 'L4 none')
end
local expectedBounds = 'X-12440:12440 Y-14400:3200'
rectangle(nil, expectedBounds, expectedBounds)
rectangle('bounds', expectedBounds, 'Map ?')
rectangle('unbound', expectedBounds, 'Map ?')
for _, bad in ipairs({ false, '', 'invalid', expectedBounds .. '\n', expectedBounds .. '0123456789' }) do
    rectangle(nil, bad, 'Map ?')
end
local function brokenHud()
    local s, e = fixture()
    s.fill()
    s.failed = early
    s.deploy()
    confirm(s.hud[early] == nil and s.hud[current] == 'D0 none')
    s.failed = current
    s.battle()
    confirm(s.writes == 3 and s.hud[early] == 'clock')
    s.failed = nil
    s.step()
    s.step()
    confirm(s.hud[current] == 'L1 none')
    e.Phase01_ObjectiveObjects.Bonus_02.Obj = group .. 'row1'
    s.step()
    s.step()
    e.Phase01_ObjectiveObjects = nil
    s.step()
    s.step()
    confirm(s.writes == 4)
end
brokenHud()

local function observeCycle(e, timers, writes)
    for i = 2, 9 do
        confirm(timers[i][1] == 1 and timers[i][2] == e.CTrenchPauseTimer)
        timers[i][2]()
        if i == 3 then
            confirm(#timers == 4 and writes[current] == 'D1 none')
        elseif i == 5 then
            confirm(writes[early] == expectedBounds and writes[current] == 'D2 none')
        end
    end
    confirm(#timers == 10 and writes[early] == 'E none' and writes[current] == 'D4 none')
end

-- Stock dispatch, objective setup, recurring check and clock start. Fake timers, score and world only.
local function private(entry)
    local e, host = environment(), sandbox()
    local setup = field('mod/Data/luaversions/current/lua/', e, entry)
    local writes, scores, timers, queries = {}, 0, {}, 0
    local set = e.Misc.ListBoxText_Set_Text
    e.Misc.ListBoxText_Set_Text = function(box, row, text, translated)
        set(box, row, text, translated)
        writes[row] = text
    end
    local misc = load(source .. 'pglua/Design/Misc.lua', host)
    host.PG_Require('Libs.PGGame').Get_Instance_Name = e.Get_Instance_Name
    host.Localize = tostring
    host.PG_Require('Libs.PGGame').Replace_Tokens = function(_, args)
        return args[1]
    end
    host.RPC_Widget_Call_Function = function(_, box, method, _, column, row, text)
        confirm(method == 'Set_Text_Data_Via_Raw_String' and column == 'Column0')
        e.Misc.ListBoxText_Set_Text(box, row, text, false)
    end
    e.Misc.InitializePhaseTimer_Localized = misc.InitializePhaseTimer_Localized
    e.Misc.GetValueNamedIndex = host.print
    e.Get_Object_Name = function()
        return 'HQ'
    end
    e.Get_Trench_Occupation = function()
        return 0
    end
    e.Misc.UpdatePlayerScore = function()
        scores = scores + 1
    end
    e.Check_Weather, e.Is_Object_In_State = host.print, host.print
    e.Tracked_Stats_Rebuild, e.Register_Global_Signal = host.print, host.print
    e.Get_Is_Campaign = function()
        return true
    end
    e.Create_Timer = function()
        return { Start = e.Start_Timer }
    end
    e.Timer.Create = e.Create_Timer
    e.Start_Timer = function(_, repeatable, seconds, callback)
        confirm(not repeatable)
        table.insert(timers, { seconds, callback })
    end
    host.Start_Timer, host.Create_Timer = e.Start_Timer, e.Create_Timer
    e.PGGame.Create_ObjectSet = function()
        queries = queries + 1
        return {}
    end
    e.PGGame.Collect_Objects_In_Range_Of_Point = host.print
    e.PGGame.ObjectSet_Values = function()
        return host.print
    end
    e.require = function(key)
        return load('tools/lua/' .. key:match('^MapScripts%.(V2_TESTWork)$') .. '.lua', e)
    end
    e.FillTrenchDataByInstance = function()
        confirm(queries == 1)
    end
    e.PGGame.Get_Map_Playable_Boundary_Coordinates = function()
        return { MinX = -12440, MaxX = 12440, MinY = -14400, MaxY = 3200 }
    end
    local bind = load(survey, e)
    bind(load('tools/lua/V2_TESTBounds.lua', e))
    e.FillTrenchDataByInstance()
    e.MapData.CurrentModeStringCheck = 'CAMPAIGN'
    e.GamePhaseStarted_Handler(pre)
    confirm(#timers == 2 and timers[1][2] == e.SetObjectiveText and timers[2][2] == e.CTrenchPauseTimer)
    setup() -- also checks DF and the raw fourth row
    confirm(writes[early] == 'E none' and writes[current] == 'D0 none')
    observeCycle(e, timers, writes)
    e.GamePhaseStarted_Handler(live)
    confirm(#timers == 12 and timers[11][2] == e.MainObjectiveTimerComplete and timers[11][1] == 1200)
    confirm(
        scores == 2 and writes[early] == e.Get_Instance_Name() .. ' - 20:00' and writes[current] == 'L0 none'
    )
    confirm(queries == 7)
end
if source then
    private('B')
    private('A')
end
print('TEST survey: pre-build, deployment and live samples; callback, clock and failure controls')

-- Two independent command names, four typed flags and ten markers in shuffled order.
local function siteFixture()
    local object, api = support.work_fixture(0, 0)
    local objects = { object(31, 'HQ', 100, -9000), object(32, 'HQ', -200, 13000) }
    for i, key in ipairs({ 'Allied_01', 'Allied_02', 'German_01', 'German_02' }) do
        objects[i + 2] = object(40 + i, 'Capture_Point_' .. key, i * 100, i * 200)
    end
    for i = 1, 10 do
        objects[i + 6] =
            object(50 + i, 'Reinforcement_Spawn_Point_Magnet_Object', 5 - i, i <= 5 and 15999.1 or -16000.2)
    end
    local calls = 0
    api.Get_Object_By_Name = function(name)
        return objects[name == 'PLAYER_COMMAND_TRENCH' and 1 or 2]
    end
    api.Collect_Objects_By_Classification = function(set, class)
        confirm(class == 'Building')
        calls = calls + 1
        set.objects = objects
    end
    api.Get_Map_Playable_Boundary_Coordinates = function()
        return { MinX = -13680, MaxX = 13680, MinY = -15540, MaxY = 15540 }
    end
    return object, api, objects, function()
        return calls
    end
end

local function siteRows(sites, read, bounds, objects, object)
    local rows = sites(read, bounds)
    confirm(#rows == 18 and rows[1] == 'Sites M10' and rows[2] == 'X-13680:13680 Y-15540:15540')
    confirm(rows[3] == 'P 100,-9000' and rows[4] == 'G -200,13000' and rows[7] == 'DE1 300,600')
    confirm(rows[9] == 'M1 -5,-16000' and rows[18] == 'M10 4,15999')
    local final = table.remove(objects)
    local few = sites(read, bounds)
    confirm(#few == 8 and few[1] == 'Sites M9')
    objects[16] = objects[1]
    local failed = sites(read, bounds)
    confirm(#failed == 2 and failed[1] == 'Sites ?' and failed[2] == rows[2])
    objects[16] = object(90, objects[3].name, 0, 0)
    confirm(#sites(read, bounds) == 2)
    objects[16] = final
    local name = objects[3].name
    objects[3].name = 'other'
    confirm(sites(read, bounds)[5] == 'AL1 ?')
    objects[3].name = name
    objects[1].y = 16761
    confirm(#sites(read, bounds) == 2)
    objects[1].y = -9000
    return rows
end

local function jointsFixture(env)
    local object, api, map, one, two = support.work_fixture(0, 0)
    map.SideAInfo.PlayerRef, map.SideBInfo.PlayerRef = one, two
    local refs, all, calls = {}, {}, 0
    local function add(id, name, x, y)
        local ref = object(id, name, x, y)
        ref.owner, ref.facing = two, 269.978
        refs[id], all[#all + 1] = ref, ref
        return ref
    end
    local p, g = add(1, 'HQ', 0, -1000), add(2, 'HQ', 0, 1000)
    local function basic(id, x)
        return add(id, 'Firing_Trench_Basic', x, 13219.9921875)
    end
    local left, mid, right = basic(101, 1460.023), basic(102, 3380), basic(103, 5300.031)
    local spur = add(104, 'COMMUNICATION_TRENCH_TRIANGLE_TEST_01', 4100, 12820)
    local points = {
        [mid] = { [0] = { right, spur }, [1] = { left }, all = { left, right, spur } },
        [left] = { [0] = { mid }, [1] = {}, all = { mid } },
        [right] = { [0] = {}, [1] = { mid }, all = { mid } },
    }
    api.Get_Object_By_Name = function(key)
        return key == 'PLAYER_COMMAND_TRENCH' and p or g
    end
    api.Get_Object_By_ID = function(id)
        return refs[id]
    end
    api.Collect_Objects_By_Classification = function(set, key)
        confirm(key == 'Building')
        set.objects = all
    end
    api.Collect_Trench_Objects_Connected_To_Point = function(set, ref, index)
        confirm(not set.objects)
        calls = calls + 1
        set.objects = points[ref][index or 'all']
    end
    env.PGGame, env.MapData = api, map
    return refs, points[mid], function()
        return calls
    end
end

local function unusualJoints(refs, points, query, render, read)
    points.all[4] = refs[102]
    confirm(not pcall(query, 102)) -- all-points query alone saw the source
    points.all[4] = nil
    points[1][2] = refs[103]
    confirm(query(102)[103] == '11' and render(read)[6] == 'X>E 11 E>X 01')
    points[1][2] = nil
    local name = refs[104].name
    refs[104].name = 'COMMUNICATION_TRENCH_TRIANGLE_TEST'
    confirm(render(read)[8] == 'C 4100,12820')
    refs[104].name = 'COMMUNICATION_TRENCH_TRIANGLE_TEST_06'
    confirm(render(read)[8] == 'Unknown attachment')
    refs[104].name = name
    local contacts, union = points[0], points.all
    local many = { refs[103], refs[104] }
    for i = 1, 4 do
        many[#many + 1] = { id = 104 + i }
    end
    points[0], points.all = many, { refs[101], unpack(many) }
    local rows = render(read)
    confirm(#rows == 8 and rows[1] == 'X links +5 self 00')
    for i = 7, 16 do
        many[i] = { id = 104 + i }
    end
    points[1], points.all = {}, many
    confirm(query(102)[120] == '10')
    many[17] = { id = 121 }
    confirm(not pcall(query, 102))
    points[0], points[1], points.all = contacts, { refs[101] }, union
end

local function jointRows(env)
    local refs, points = jointsFixture(env)
    local root = 'mod/Data/luaversions/current/lua/'
    local cfg = load(root .. 'V2/Mechanics/carryData.lua', env)
    local query = load(root .. 'MapScripts/V2_Joints.lua', env)
    local render = load('tools/lua/V2_TESTJoints.lua', env)(query, cfg)
    local read = load('tools/lua/V2_TESTWork.lua', env)
    local rows = render(read)
    confirm(#rows == 10 and rows[1] == 'X links +1 self 00' and rows[2] == 'X #102 3380,13220')
    confirm(rows[3] == 'W #101 1460,13220' and rows[4] == 'X>W 01 W>X 10')
    confirm(rows[5] == 'E #103 5300,13220' and rows[6] == 'X>E 10 E>X 01')
    confirm(rows[7] == '+1 #104 X>10' and rows[8] == 'C01 4100,12820')
    confirm(rows[9] == 'D10 F3 B2 3' and rows[10] == 'W:ok X:ok E:ok')
    unusualJoints(refs, points, query, render, read)
    local before = points.all
    points.all = { refs[101] }
    confirm(render(read)[4] == 'X>W ?? W>X 10')
    points.all = before
    points[1][2] = refs[101]
    confirm(not pcall(query, 102))
    points[1][2] = refs[102]
    confirm(not pcall(query, 102))
    points.all[4] = refs[102]
    confirm(render(read)[1] == 'X links +1 self 01')
    refs[101].facing = nil
    confirm(render(read)[2] == 'W:? X:ok E:ok')
    refs[101].facing = 90
    confirm(render(read)[2] == 'W:dir X:ok E:ok')
    refs[101].facing = 270
    refs[104].expired = true
    confirm(not pcall(query, 102) and render(read)[1] == 'D10 Work ?id')
    confirm(not pcall(query, 32767) and not pcall(query, 104) and not pcall(query, 1))
    env.PGGame.Collect_Trench_Objects_Connected_To_Point = nil
    confirm(not pcall(query, 102))
    return rows
end

local function missingLine()
    local env = environment()
    local refs = jointsFixture(env)
    local calls = 0
    local read = load('tools/lua/V2_TESTWork.lua', env)
    local cfg = { siteX = 3380, siteY = 13220 }
    local render = load('tools/lua/V2_TESTJoints.lua', env)(function()
        calls = calls + 1
    end, cfg)
    refs[101].x, refs[102].name, refs[103].Damaged = 1458, 'Firing_Trench_Basic_01', true
    local rows = render(read)
    confirm(#rows == 2 and rows[1] == 'D10 F3 B2 2' and rows[2] == 'W:- X:B01 E:011')
    refs[101].owner, refs[101].x, refs[103].x = env.MapData.SideAInfo.PlayerRef, 1460, 3380
    confirm(render(read)[2] == 'W:F1 X:dup E:-')
    env.PGGame.Get_Object_By_Name = function() end
    confirm(render(read)[1] == 'D10 Work ?hq')
    confirm(render(false)[1] == 'D10 error' and calls == 0)
end
missingLine()

local function delayed(delay, fault)
    local _, env = fixture('unbound')
    local ticks, reads, observed = 0, 0, nil
    local function census()
        reads = reads + 1
        observed = ticks
        error('failed census')
    end
    env.CTrenchPauseTimer = function()
        ticks = ticks + 1
    end
    env.GamePhaseStarted_Handler = function() end
    env.SetObjectiveText = env.GamePhaseStarted_Handler
    load(survey, env)(nil, nil, nil, census, nil, delay)
    env.GamePhaseStarted_Handler(pre)
    env.CTrenchPauseTimer()
    ticks = 0
    env.MapData.CurrentModeStringCheck = 'CAMPAIGN'
    env.SetObjectiveText()
    for _ = 1, delay - 1 do
        env.CTrenchPauseTimer()
    end
    confirm(reads == 0)
    env.SetObjectiveText()
    if fault == 'battle' then
        env.GamePhaseStarted_Handler(live)
    elseif fault == 'mode' then
        env.MapData.CurrentModeStringCheck = nil
    end
    env.CTrenchPauseTimer()
    env.MapData.CurrentModeStringCheck = 'CAMPAIGN'
    for _ = 1, 20 do
        env.CTrenchPauseTimer()
    end
    confirm(reads == (fault and 0 or 1) and (fault or observed == delay))
end
delayed(9)
delayed(10)
delayed(10, 'mode')
delayed(10, 'battle')

local function pages(env, hud, rows, count, calls)
    env.PGGame.Get_Player_Supply = function()
        return 0
    end
    for n = 1, #rows / 2 + 1 do
        for _ = 1, 4 do
            env.CTrenchPauseTimer()
        end
        local i = (n - 1) * 2 % #rows + 1
        confirm(hud[2] == rows[i] and hud[3] == rows[i + 1], tostring(hud[2]) .. ' / ' .. tostring(hud[3]))
    end
    env.GamePhaseStarted_Handler(live)
    hud[3] = 'timer'
    for _ = 1, 8 do
        env.CTrenchPauseTimer()
    end
    confirm(hud[3] == 'timer' and count() == calls)
end

local function fieldSites(dir, noState)
    local object, api, objects, count = siteFixture()
    local env = environment()
    env.PGGame = api
    local function module(part)
        return load('tools/lua/V2_TEST' .. part .. '.lua', env)
    end
    local read, bounds, sites = module('Work'), module('Bounds'), module('Sites')
    local rows = siteRows(sites, read, bounds, objects, object)
    rows[19], rows[20] = 'Sites / setup', 'V2_TEST T18 Y1916 M5 local A/B 101/?'
    local before = count()
    local hud = {}
    if dir then
        local verify = field(dir, env, 'A', function() end, nil, nil, nil, 'sites')
        for name, fn in pairs(api) do
            env.PGGame[name] = fn
        end
        env.GamePhaseStarted_Handler(pre)
        hud = verify()
    else
        env.require = function()
            return read
        end
        env.MapData = { CurrentModeStringCheck = 'CAMPAIGN' }
        env.Phase01_ObjectiveObjects = { Bonus_02 = { Obj = current }, MainObjective = { Obj = early } }
        env.Misc = {
            ListBoxText_Set_Text = function(_, row, text)
                hud[row == current and 2 or 3] = text
            end,
        }
        env.SetObjectiveText = function() end
        env.GamePhaseStarted_Handler = function(event)
            confirm(event == pre or event == live)
        end
        env.CTrenchPauseTimer = env.SetObjectiveText
        local function saved()
            return rows[20]
        end
        if noState then
            rows[20] = 'V2_TEST ?'
            module('Survey')(bounds, nil, nil, sites)
        else
            module('Survey')(bounds, nil, nil, sites, saved)
        end
        env.GamePhaseStarted_Handler(pre)
        env.SetObjectiveText()
    end
    objects[2].y = 0
    pages(env, hud, rows, count, before + 1)
end
local function verifyPages()
    local useJoints = arg[3] == 'joints'
    fieldSites(not useJoints and arg[2])
    fieldSites(nil, true)
    local expected = jointRows(environment())
    if useJoints then
        local env = environment()
        local verify = field(arg[2], env, 'A', function() end, nil, nil, nil, 'joints')
        local game = env.PGGame
        local data = env.MapData
        local refs, _, count = jointsFixture(env)
        for name, fn in pairs(env.PGGame) do
            game[name] = fn
        end
        data.SideAInfo.PlayerRef = env.MapData.SideAInfo.PlayerRef
        data.SideBInfo.PlayerRef = env.MapData.SideBInfo.PlayerRef
        env.PGGame, env.MapData = game, data
        env.GamePhaseStarted_Handler(pre)
        local hud = verify()
        for _ = 1, 9 do
            env.CTrenchPauseTimer()
        end
        confirm(count() == 0)
        env.CTrenchPauseTimer()
        confirm(count() == 9)
        refs[102].expired = true
        expected[11], expected[12] = 'Sites / setup', 'V2_TEST T18 Y1916 M5 local A/B 101/?'
        pages(env, hud, expected, count, 9)
    end
end
verifyPages()
