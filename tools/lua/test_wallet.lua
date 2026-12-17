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
local blocked = { late = true, mode = true, team = true, two = true }
local function readings(line, fault, battle)
    local missing = fault == 'fraction' or fault == 'throw'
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
    env.Get_Player_Currency = function(p)
        reads = reads + 1
        if p == h then
            return phases == 0 and 6684 or 6679
        end
        if fault == 'throw' then
            error('offline')
        end
        if fault == 'fraction' then
            return 0.5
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
    confirm(reads == 4)
end
replay()
for _, fault in ipairs({ 'throw', 'fraction', 'team', 'two', 'late', 'mode' }) do
    if not dir or fault ~= 'mode' then
        replay(fault)
    end
end
