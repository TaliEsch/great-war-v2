-- Replay one private completion request; never run the game or infer a result.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source, selected, tier = arg[1], arg[2], arg[3], tonumber(arg[4])
local load, _, restricted, host, field = host_fixture(source)
local function environment(variant, swap)
    host.PG = { IsLoad = variant == 'load' }
    local env
    if restricted then
        env = restricted:new():get_sandbox_env()
        if variant == 'load' then
            confirm(env.PG.IsLoad == true)
        else
            confirm(env.PG.IsLoad == nil)
        end
    else
        -- CI covers the cloned nil and the explicit false form without stock sources.
        if not swap and variant ~= 'load' then
            host.PG.IsLoad = nil
        end
        env = setmetatable({ PG = host.PG }, { __index = getfenv(0) })
    end
    return env
end
local function trial(winner, scale, variant, swap)
    local env = environment(variant, swap)
    local log, phases = {}, 0
    local a, b = swap and 1 or 0, swap and 0 or 1
    local function record(name)
        return function(target, value)
            log[#log + 1] = table.concat({ phases, name, target, value }, ':')
            if variant == 'fault' then
                error('interrupted')
            end
        end
    end
    env.Force_Team_Win, env.Force_Team_Loss = record('win'), record('loss')
    env.Client_Set_Victory_Scale = record('ui')
    if variant == 'missing' then
        env.Force_Team_Loss = nil
    end
    local function phase_handler(_, extra)
        confirm(extra == 'forwarded')
        phases = phases + 1
        return phases, nil, 15
    end
    if dir then
        local verify = field(dir, env, variant == 'B' and 'B' or 'A', phase_handler)
        verify()
    else
        env.GamePhaseStarted_Handler = phase_handler
        load('tools/lua/V2_TESTFinish.lua', env)(winner, scale)
    end
    if variant == 'no PG' then
        env.PG = nil
    end
    env.MapData = {
        CurrentModeStringCheck = 'CAMPAIGN',
        SideAInfo = { PlayerRef = 'A', TeamRef = a, FactionRef = 'Faction1' },
        SideBInfo = { PlayerRef = 'B', TeamRef = b, FactionRef = 'Faction2' },
    }
    env.Get_Is_Campaign = function()
        return variant ~= 'skirmish'
    end
    env.Get_Is_Human_Attacker = function()
        return variant ~= 'defending'
    end
    env.Is_Player_Human = function(p)
        return p == 'A' or variant == 'two humans'
    end
    env.Get_Instance_Name = function()
        return variant == 'leaf' and 'FAR_MAP_I_NORMAL_SIDE_A' or 'FAR_20x25_MAP_02_000_ALLIED_1916'
    end
    env.PGServer = {
        Get_Current_Defender_Strategic_Region = function()
            return variant == 'metz' and 20 or 32
        end,
        Get_Current_Front_Battle_Count = function()
            return variant == 'repeat' and 1 or 0
        end,
        Get_Current_Front_Age = function()
            if variant == 'unknown' then
                error('missing')
            end
            return variant == 'june' and 18 or 17
        end,
    }
    local original = variant == 'custom' and 900 or 1800
    local timer = { main_timer_count = original }
    env.Phase01_ObjectiveObjects = { MainObjective = timer }
    local function exercise_phases()
        if variant == 'team' then
            env.MapData.SideBInfo.TeamRef = a
        end
        if variant == 'role' then
            env.MapData.SideAInfo.FactionRef = 'Faction2'
        end
        local function fire(phase)
            local n, x, y =
                env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_' .. phase }, 'forwarded')
            confirm(n == phases and x == nil and y == 15)
        end
        if variant == 'no timer' then
            env.Phase01_ObjectiveObjects = nil
            fire('PRE_BATTLE')
            -- A missing timer spends the one chance even if the object appears later.
            env.Phase01_ObjectiveObjects = { MainObjective = timer }
        end
        if variant ~= 'early' then
            fire('PRE_BATTLE')
        end
        confirm(#log == 0)
        local shortened = winner == 'clock' and not variant
        confirm(timer.main_timer_count == (shortened and 45 or original), 'unexpected pre-battle timer')
        timer.main_timer_count = original
        fire('BATTLE')
        fire('PRE_BATTLE')
        fire('BATTLE')
    end
    exercise_phases()
    local function check_result()
        confirm(timer.main_timer_count == original, 'duplicate or late phase changed clock')
        if winner == 'clock' then
            confirm(#log == 0, 'clock must never request victory')
            return
        end
        if variant == 'fault' then
            confirm(#log == 1)
            return
        end
        if variant then
            assert(#log == 0, variant)
            return
        end
        local win, lose = 'A', 'B'
        if winner == 'defender' then
            win, lose = lose, win
            a, b = b, a
        end
        confirm(
            table.concat(log, ',')
                == ('2:ui:%s:%d,2:ui:%s:%d,2:win:%d:%d,2:loss:%d:%d'):format(
                    win,
                    scale,
                    lose,
                    -scale,
                    a,
                    scale,
                    b,
                    -scale
                )
        )
    end
    check_result()
end
if dir then
    trial(selected, tier)
    trial(selected, tier, 'B')
else
    for _, winner in ipairs({ 'attacker', 'defender' }) do
        for scale = 1, 2 do
            trial(winner, scale)
            trial(winner, scale, nil, true)
        end
    end
    trial('clock', 11)
    trial('clock', 40, nil, true)
    trial('clock', 1, 'tier')
    trial('other', 1, 'winner')
    trial('attacker', 3, 'tier')
end
local function refusals(fault)
    if selected ~= 'clock' then
        trial(selected or 'attacker', tier or 1, fault)
    end
    if (not selected or selected == 'clock') and fault ~= 'missing' and fault ~= 'fault' then
        trial('clock', tier or 40, fault)
    end
end
for _, fault in ipairs({
    'load',
    'no PG',
    'skirmish',
    'defending',
    'two humans',
    'leaf',
    'metz',
    'repeat',
    'unknown',
    'june',
    'team',
    'role',
    'missing',
    'early',
    'fault',
}) do
    refusals(fault)
end
if not selected or selected == 'clock' then
    trial('clock', tier or 40, 'custom')
    trial('clock', tier or 40, 'no timer')
end
print('TEST only: private finish requests, stock forwarding, refusals and one attempt (offline)')
