-- Replay the TEST wrappers without an engine. Optional source root adds the private stock run.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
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
