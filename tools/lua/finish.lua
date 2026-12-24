-- Replay one private completion request; never run the game or infer a result.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source, selected, tier = arg[1], arg[2], arg[3], tonumber(arg[4])
if selected == 'rain' then
    local file = assert(io.open(source .. 'lua/AI/TGWStrategicAI.lua', 'rb'))
    local code = file:read('*a')
    file:close()
    return dofile('tools/lua/rain.lua')(code, function(snippet, env)
        return setfenv(assert(loadstring(snippet)), env)()
    end)
end
local function ground_id(variant)
    if not arg[5] then
        return nil
    end
    confirm(
        tier == 11
            and ((arg[5] == 'ground' and selected == 'offer') or (arg[5] == 'dig' and selected == 'clock'))
    )
    return 'V2_THIONVILLE_ALLIED_' .. (variant == 'B' and '1918' or '1916')
end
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
local function commands(env, variant, record)
    local a, b = env.MapData.SideAInfo, env.MapData.SideBInfo
    local home, away = 'PLAYER_COMMAND_TRENCH', 'GERMAN_COMMAND_TRNCH'
    a.CTrenchObjRef, b.CTrenchObjRef = home, away
    env.Get_Object_By_Name = function(name)
        if name == away and variant == 'absent' then
            return
        end
        return variant == 'alias' and home or name
    end
    env.Get_Object_Name = function(ref)
        return variant == 'wrong' and home or ref
    end
    env.Is_Object_Valid = function(ref)
        return ref == away or (ref == home and variant ~= 'invalid')
    end
    env.Get_Object_ID = function(ref)
        if variant == 'duplicate' then
            return 3
        end
        if variant == 'bad id' then
            return -1
        end
        return ref == away and 2 or 1
    end
    env.Get_Capture_Point_Owning_Team = function(ref)
        if variant == 'neutral' then
            return
        end
        return ref == away and variant ~= 'captured' and b.TeamRef or a.TeamRef
    end
    if variant ~= 'missing' then
        env.PGServer.Kill_Object = record('kill')
    end
    env.Phase01_ObjectiveObjects.Bonus_02 = { Obj = 'designerTextListBoxrow2' }
    env.Misc = {
        ListBoxText_Set_Text = function(group, row, text, flag)
            env.note = 'invalid'
            if group == 'designerTextListBox' and row == 'designerTextListBoxrow2' and flag == false then
                env.note = text
            end
        end,
    }
end
-- Inject one clock edge, not the result. The sealed replay uses stock AIEventTest.
local function surrender(env, variant, record)
    local a, b = env.MapData.SideAInfo, env.MapData.SideBInfo
    local objective = env.Phase01_ObjectiveObjects.MainObjective
    a.CPoints = { CPointsOwned = 3, CPointsMax = 6 }
    b.CPoints = { CPointsOwned = variant == 'taken' and 2 or 3, CPointsMax = 6 }
    local callback
    env.Create_Timer = function()
        if variant ~= 'missing' then
            return 'timer'
        end
    end
    local attempts = 0
    env.Start_Timer = function(handle, repeating, seconds, fn)
        attempts = attempts + 1
        if handle == 'timer' and repeating == false and seconds == 10 then
            callback = fn
        end
    end
    env.Misc.MSPrint = function() end
    env.Misc.StartTacticalStrategicGameEvent = record('event')
    if not dir and variant ~= 'unavailable' then
        env.AIEventTest = function(data)
            env.Misc.StartTacticalStrategicGameEvent(
                'HARDCHOICE_AI_' .. data.event .. '_AS_' .. data.faction .. '_00'
            )
        end
    end
    return function()
        local later = {
            unavailable = true,
            fault = true,
            stopped = true,
            stale = true,
            changed = true,
            resumed = true,
            replaced = true,
        }
        confirm(attempts == ((not variant or later[variant]) and 1 or 0), variant)
        if callback then
            objective.main_timer_count = variant == 'stopped' and 1800 or variant == 'stale' and 1770 or 1790
            if variant == 'changed' then
                a.CPoints.CPointsMax = 5
            end
            if variant == 'resumed' then
                env.PG.IsLoad = true
            end
            if variant == 'replaced' then
                env.Phase01_ObjectiveObjects.MainObjective = {}
            end
            callback()
            callback()
        end
    end
end
local blocked = { 'absent', 'alias', 'wrong', 'invalid', 'duplicate', 'bad id', 'neutral', 'captured' }
local function refused(variant)
    for _, reason in ipairs(blocked) do
        if reason == variant then
            return true
        end
    end
    return variant == 'missing'
end
local function helper(env, winner, variant)
    local scripts = { hq = 'Command', offer = 'Offer', longwy = 'Offer' }
    local script = scripts[winner]
    local command = script and variant ~= 'no command' and load('tools/lua/V2_TEST' .. script .. '.lua', env)
        or nil
    return command
end
local function install(env, winner, scale, variant, phase_handler, id, longwy)
    if dir then
        local verify = field(
            dir,
            env,
            not longwy and variant == 'B' and 'B' or 'A',
            phase_handler,
            id,
            nil,
            nil,
            longwy and 'longwy' or nil
        )
        verify()
    else
        env.GamePhaseStarted_Handler = phase_handler
        local command = helper(env, winner, variant)
        load('tools/lua/V2_TESTFinish.lua', env)(winner, scale, command)
    end
end
local function set_front(env, variant, id, longwy, swap)
    local visit = longwy and swap and 1 or 0
    env.Get_Instance_Name = function()
        if longwy and variant ~= 'leaf' and variant ~= 'old leaf' then
            return 'FAR_20x25_MAP_02_V1_000_ALLIED_1916'
        end
        if variant == 'old leaf' then
            return 'FAR_20x25_MAP_02_000_ALLIED_1916'
        end
        return variant == 'leaf' and 'FAR_MAP_I_NORMAL_SIDE_A' or id or 'FAR_20x25_MAP_02_000_ALLIED_1916'
    end
    env.PGServer = {
        Get_Current_Defender_Strategic_Region = function()
            return variant == 'metz' and 20 or variant == 'B' and 32 or longwy and 85 or 32
        end,
        Get_Current_Front_Battle_Count = function()
            return (variant == 'repeat' and 1 or 0) + visit
        end,
        Get_Current_Front_Age = function()
            if variant == 'unknown' then
                error('missing')
            end
            return (variant == 'june' and 18 or 17) + visit
        end,
    }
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
    local id = ground_id(variant)
    local longwy = winner == 'longwy'
    install(env, winner, scale, variant, phase_handler, id, longwy)
    set_front(env, variant, id, longwy, swap)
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
    local original = variant == 'custom' and 900 or 1800
    local timer = { main_timer_count = original }
    env.Phase01_ObjectiveObjects = { MainObjective = timer }
    commands(env, variant, record)
    local resolve = (longwy or winner == 'offer') and surrender(env, variant, record)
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
    confirm(timer.main_timer_count == original, 'duplicate or late phase changed clock')
    local function check_result()
        if winner == 'clock' or winner == 'setup' then
            confirm(#log == 0, 'no victory without a bridge')
            return
        end
        if winner == 'hq' then
            local sent = not variant or variant == 'fault'
            confirm(table.concat(log) == (sent and '2:kill:GERMAN_COMMAND_TRNCH' or ''), variant)
            if sent then
                confirm(env.note == (variant and 'V2_TEST HQ unknown' or 'V2_TEST HQ requested'))
            elseif refused(variant) then
                confirm(env.note == 'V2_TEST HQ blocked', variant)
            else
                confirm(env.note == nil, variant)
            end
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
    local function conclude()
        if resolve then
            confirm(#log == 0)
            resolve()
            local sent = not variant or variant == 'fault'
            confirm(
                table.concat(log) == (sent and '4:event:HARDCHOICE_AI_SURRENDER_AS_GERMANS_00' or ''),
                variant
            )
        else
            check_result()
        end
    end
    conclude()
end
local function replay_kit()
    if arg[5] then
        for _, entry in ipairs({ 'A', 'B' }) do
            local verify = field(dir, environment(entry), entry, function() end, ground_id(entry))
            verify(arg[5])
        end
        trial(selected, tier, 'old leaf')
    end
    if selected == 'longwy' then
        trial(selected, tier, nil, true)
        trial(selected, tier, 'old leaf')
    end
    trial(selected, tier)
    trial(selected, tier, 'B')
end
if dir then
    replay_kit()
else
    for _, winner in ipairs({ 'attacker', 'defender' }) do
        for scale = 1, 2 do
            trial(winner, scale)
            trial(winner, scale, nil, true)
        end
    end
    trial('longwy', 11)
    trial('longwy', 11, nil, true)
    trial('longwy', 11, 'old leaf')
    trial('longwy', 11, 'B')
    trial('longwy', 11, 'no command')
    trial('longwy', 40, 'tier')
    trial('offer', 11)
    trial('offer', 11, nil, true)
    trial('offer', 40, 'tier')
    trial('offer', 11, 'no command')
    trial('offer', 11, 'unavailable')
    trial('hq', 11)
    trial('hq', 40, nil, true)
    trial('hq', 2, 'tier')
    trial('hq', 40, 'no command')
    trial('clock', 11)
    trial('clock', 40, nil, true)
    trial('clock', 1, 'tier')
    trial('other', 1, 'winner')
    trial('attacker', 3, 'tier')
end
local function testing(mode)
    return not selected or selected == mode
end
local function refusals(fault)
    if testing('longwy') then
        trial('longwy', 11, fault)
        trial('longwy', 11, fault, true)
    end
    if testing('hq') then
        trial('hq', tier or 40, fault)
    end
    if testing('offer') then
        trial('offer', tier or 11, fault)
    end
    if selected == 'setup' then
        trial('setup', tier, fault)
    end
    if testing('attacker') or selected == 'defender' then
        trial(selected or 'attacker', tier or 1, fault)
    end
    if (testing('clock')) and fault ~= 'missing' and fault ~= 'fault' then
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
if testing('hq') then
    for _, bad in ipairs(blocked) do
        trial('hq', tier or 40, bad)
    end
end
if testing('offer') then
    for _, bad in ipairs({ 'custom', 'taken', 'stopped', 'stale', 'changed', 'resumed', 'replaced' }) do
        trial('offer', tier or 11, bad)
    end
end
if testing('clock') then
    trial('clock', tier or 40, 'custom')
    trial('clock', tier or 40, 'no timer')
end
print('TEST only: private finish requests, stock forwarding, refusals and one attempt (offline)')
