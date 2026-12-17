-- Synthetic role and fault controls; private sealing also exercises the real field entry and objective builder.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox, restricted, _, field = host_fixture(source)
local instance = 'V2_WAIST_00'
local function install(env, phase)
    if dir then
        return field(dir, env, instance, phase)
    end
    local writes = {}
    env.GamePhaseStarted_Handler = phase
    env.Get_Instance_Name = function()
        return instance
    end
    env.SetObjectiveText = function()
        return 'stock', nil, 5
    end
    env.Phase01_ObjectiveObjects = { Bonus_01 = { Obj = 'designerTextListBoxrow1' } }
    env.Misc = {
        ListBoxText_Set_Text = function(group, row, text, flag)
            confirm(group == 'designerTextListBox' and row == group .. 'row1' and flag == false)
            writes[#writes + 1] = text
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
        SideAInfo = { TeamRef = 1, PlayerRef = h, CPoints = { CPointsMax = 2, CPointsOwned = 2 } },
        SideBInfo = { TeamRef = fault == 'team' and 1 or 0, PlayerRef = ai },
    }
    env.Is_Player_Human = function(p)
        return p == h or fault == 'two'
    end
end
local blocked = {
    late = true,
    mode = true,
    team = true,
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
    confirm(line(1) == 'V2_TEST Setup H/AI 6684/' .. (missing and '?' or '6000'))
    battle(1)
    battle(2)
    confirm(line(2) == 'V2_TEST Live H/AI 6679/' .. (missing and '?' or '0'))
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
        env.SetObjectiveText()
        env.Phase01_ObjectiveObjects.Bonus_01.Obj = 'designerTextListBoxrow1'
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
    confirm(line(2) == 'V2_TEST Live H/AI 999999/999999')
end
