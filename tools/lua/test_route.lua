-- A placement, order or surviving replacement must never masquerade as travel.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox, restricted, _, field = host_fixture(source)
local instance, unit = arg[3] or 'V2_FIELD_01', 'COMPANY_INFANTRY_BRITISH'
local east, north, radius = tonumber(arg[4]) or 6200, tonumber(arg[5]) or -5560, tonumber(arg[6]) or 700
local function synthetic(env, phase)
    local value
    env.GamePhaseStarted_Handler = phase
    env.Get_Instance_Name = function()
        return instance
    end
    env.SetObjectiveText = function()
        return 4, nil, 2
    end
    env.Phase01_ObjectiveObjects = { Bonus_01 = { Obj = 'designerTextListBoxrow1' } }
    env.CTrenchPauseTimer = function(n)
        return 'timer', nil, n
    end
    env.Misc = {
        ListBoxText_Set_Text = function(key, handle, text, flag)
            confirm(key == 'designerTextListBox' and handle == key .. 'row1' and flag == false)
            value = text
        end,
        ListBoxText_Set_Hidden = function(group, hide)
            confirm(group == 'designerTextGroup' and hide == false)
        end,
    }
    env.PGGame = {}
    load('tools/lua/V2_TESTRoute.lua', env)(instance, unit, east, north, radius)
    return function()
        return value
    end
end
local function fixture(fault)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local live, reads, guard, runner, human = false, 0, {}, {}, {}
    local function phase(e, extra)
        confirm(extra == human and e.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE')
        live = true
        return extra, nil, 8
    end
    local row = dir and field(dir, env, instance, phase, nil, true) or synthetic(env, phase)
    env.MapData = {
        ShowInstanceNameTimer = true,
        SideAInfo = {
            FactionRef = 'Faction1',
            PlayerRef = human,
            CPoints = { CPointsMax = 2, CPointsOwned = 2 },
        },
        CurrentModeStringCheck = 'SKIRMISH',
    }
    env.Get_Is_Campaign = function()
        return false
    end
    env.Is_Player_Human = function(p)
        return p == human
    end
    env.PG = { IsLoad = fault == 'load' }
    local x, y = east, north
    env.Misc.SearchAllPlayerList = function(p, kind)
        reads = reads + 1
        confirm(live and p == human and kind == unit)
        if fault ~= 'none' then
            return { guard, runner }
        end
    end
    local api = env.PGGame
    api.Get_Object_Owner_Player = function()
        return human
    end
    api.Get_Object_Type_Name = function()
        return unit
    end
    api.Get_Company_Health = function()
        return 225
    end
    api.Get_Object_X = function(ref)
        return ref == guard and fault ~= 'two' and east + radius + 1 or x
    end
    api.Get_Object_Y = function()
        return y
    end
    api.Get_Object_By_ID = function(id)
        if id == 38 then
            return runner
        end
    end
    api.Get_Object_ID = function()
        return 38
    end
    api.Is_Object_Valid = function()
        return true
    end
    local function move(a, b)
        x, y = a, b
    end
    return env, row, guard, human, move, function()
        return reads
    end
end
local function deploy(env, row, fault, human, count)
    local a, b, c = env.SetObjectiveText()
    confirm(dir or (a == 4 and b == nil and c == 2))
    env.CTrenchPauseTimer()
    confirm(count() == 0)
    if fault ~= 'load' then
        confirm(row() == 'Route: one regular at east flag')
    end
    local one, two, three = env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' }, human)
    confirm(one == human and two == nil and three == 8)
    if fault == 'load' then
        confirm(count() == 0)
        return false
    end
    confirm(count() == 1)
    if fault == 'none' or fault == 'two' then
        confirm(row() == 'Route lost')
        return false
    end
    confirm(row() == 'R1 #38 X' .. east .. ' Y' .. north)
    return true
end
local function run(fault)
    local env, row, guard, human, move, count = fixture(fault)
    if not deploy(env, row, fault, human, count) then
        return
    end
    local api = env.PGGame
    move(6012.4, -1860.36)
    local t, u, v = env.CTrenchPauseTimer(3)
    confirm(dir or (t == 'timer' and u == nil and v == 3))
    confirm(row() == 'R2 #38 X6012 Y-1860')
    if fault == 'reuse' then
        api.Get_Object_By_ID = function()
            return guard
        end
    elseif fault == 'dead' then
        api.Get_Company_Health = function()
            return 0
        end
    elseif fault == 'nan' then
        move(0 / 0, 0)
    elseif fault == 'missing' then
        api.Get_Object_X = nil
    elseif fault == 'changed' then
        env.MapData.SideAInfo.PlayerRef = guard
    elseif fault == 'duplicate' then
        env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' }, human)
    end
    env.CTrenchPauseTimer()
    move(6401, 3999.9)
    env.CTrenchPauseTimer()
    local expected = 'Route lost'
    if fault == 'ok' then
        expected = 'R4 #38 X6401 Y4000'
    end
    if fault == 'duplicate' then
        expected = 'R2 #38 X6012 Y-1860'
    end
    confirm(count() == 1 and row() == expected, fault)
end
for _, fault in ipairs({
    'ok',
    'load',
    'two',
    'none',
    'duplicate',
    'dead',
    'nan',
    'reuse',
    'missing',
    'changed',
}) do
    run(fault)
end
