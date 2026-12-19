-- Run the actual gate, building census, V2 rule and move against synthetic objects.
local fixture, confirm, support = dofile('tools/lua/harness.lua')
local dir = arg[1] ~= 'sweep' and arg[1] or nil
local source = arg[2]
local sweep = arg[1] == 'sweep' or arg[3] == 'sweep'
local load, sandbox, restricted, host, field = fixture(source)
local function decisions()
    local root = dir or 'mod/Data/luaversions/current/lua/'
    local rule = dofile(root .. 'V2/Mechanics/offset.lua')
    local cfg = dofile(root .. 'V2/Mechanics/offsetData.lua')
    confirm(rule.valid({}, cfg, 0) and not rule.valid({}, cfg, 1))
    confirm(not rule.valid(false, cfg, 0) and not rule.valid({}, { x = 0 }, 0))
    for _, bad in ipairs({ { delta = 1600 }, { other = 0 }, { delta = 0, extra = true } }) do
        confirm(not rule.valid(bad, cfg, 0))
    end
    local hold = {
        kind = 'offset_hold',
        expired = true,
        home = 3,
        away = 3,
        isolated = true,
        tag = 'B03',
        owner = 'F1',
        flags = '001',
        companies = '0/0',
        x = 8660,
        y = -8380,
        angle = 90,
    }
    local push = setmetatable(
        { kind = 'offset_sweep', accepted = true, home = 6, away = 0 },
        { __index = hold }
    )
    confirm(rule.step({}, push, cfg).delta == -1600)
    for key, value in pairs({ kind = 'offset_hold', home = 5, away = 1, accepted = false, isolated = false }) do
        local bad = setmetatable({ [key] = value }, { __index = push })
        confirm(rule.step({}, bad, cfg).delta == 0)
    end
    local moved = rule.step({}, hold, cfg)
    confirm(rule.valid(moved, cfg, 0) and moved.delta == -1600)
    for key, value in pairs({ away = 2, tag = 'B04', x = 8658, y = -8382 }) do
        local bad = setmetatable({ [key] = value }, { __index = hold })
        local stay = rule.step({}, bad, cfg)
        confirm(rule.valid(stay, cfg, 0) and stay.delta == 0)
        confirm(rule.step(stay, hold, cfg).delta == 0 and rule.step(moved, bad, cfg).delta == -1600)
    end
end
decisions()

-- Enter real Start through the Trainee timer choice. Stop before any AI/setup calls;
-- sample the real visual tracker just before it would paint the final tick.
local function stock_clock()
    local env = sandbox()
    env.Get_Instance_Name = function()
        return 'FAR_MAP_I_NORMAL_SIDE_A'
    end
    env.Get_Object_By_Name = function() end
    load(source .. 'lua/MapScripts/FAR_20x22_MAP_03.lua', env)
    local function noop() end
    local function yes()
        return true
    end
    local function until_call(run)
        local ok, mark = coroutine.resume(coroutine.create(run))
        confirm(ok and mark == 'pause', mark)
    end
    local function pause()
        coroutine.yield('pause')
    end
    env.Set_Game_Victory_Mode_None, env.FillTrenchDataByInstance, env.GetTerrainRegionBitCode = noop, noop, noop
    env.Get_Is_Campaign, env.Get_Is_Human_Attacker = yes, yes
    env.Misc.GetPlayers = function()
        return {}
    end
    env.Misc.GetDifficulty = function()
        return 1
    end
    env.Get_Campaign_Custom_Difficulty_BattleTimeLimit = pause
    until_call(env.Start)
    local map = env.MapData
    confirm(map.Override_Victory == true and map.Override_Victory_Value == 3)
    confirm(map.CurrentModeStringCheck == 'CAMPAIGN' and map.MainTimerValue == 1800)
    local misc = load(source .. 'pglua/Design/Misc.lua', env)
    local objective = { main_timer_count = 45 }
    map.MainTimer = 99
    env.Is_Timer_Active, env.RPC_Widget_Call_Function = yes, pause
    env.Get_Timer_Remaining_Time = function(id)
        confirm(id == map.MainTimer)
        return 0.75
    end
    until_call(function()
        misc.CreateVisualTimerTracker_Localized({
            mapdata_ref = map,
            timer_string_name = 'MainTimer',
            objective_objects_ref = objective,
        })
    end)
    confirm(objective.main_timer_count == 0.75)
    return map, objective.main_timer_count
end
local defaults, last_tick = { Override_Victory = true, Override_Victory_Value = 3 }, 0.07
if source then
    defaults, last_tick = stock_clock()
end
local function install(phase, expiry)
    host.PG = { IsLoad = false }
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    if dir then
        local verify = field(dir, env, 'A', phase, nil, nil, expiry)
        return env, verify
    else
        env.SetObjectiveText = function(...)
            return ...
        end
        env.GamePhaseStarted_Handler, env.MainObjectiveTimerComplete = phase, expiry
        env.require = function(name)
            if name:match('^MapScripts%.') then
                return load('tools/lua/' .. name:sub(12) .. '.lua', env)
            end
            return load('mod/Data/luaversions/current/lua/' .. name:gsub('%.', '/') .. '.lua', env)
        end
        local wrap = env.require('MapScripts.V2_TESTOffset')
        local offer = sweep and env.require('MapScripts.V2_TESTOffer') or nil
        env.require('MapScripts.V2_TESTFinish')(
            sweep and 'sweep' or 'offset',
            11,
            wrap(env.require('MapScripts.V2_TESTWork'), offer)
        )
        env.PG = host.PG
    end
    return env, function() end
end
local function surroundings(fault, neighbour, building, trench)
    if fault == 'joined' then
        building[8] = trench(20, 'Firing_Trench_Basic', 1920, 0)
    end
    if fault == 'wire' then
        building[8] = trench(20, 'Defensive_Wire', 0, -1600)
    end
    if fault == 'neighbour' then
        neighbour.id = 22
    elseif fault == 'link' then
        neighbour.name = 'Trench_Connector_02C_02'
    end
end
local function sector(fault, env)
    local trench, api, map, one, two = support.work_fixture(8659.99, -8380.02)
    local function side(player, team)
        return {
            PlayerRef = player,
            TeamRef = team,
            FactionRef = player.side,
            CPoints = { CPointsOwned = 3, CPointsMax = 6 },
        }
    end
    map.SideAInfo, map.SideBInfo = side(one, 0), side(two, 1)
    map.Override_Victory, map.Override_Victory_Value =
        defaults.Override_Victory, defaults.Override_Victory_Value
    map.CurrentModeStringCheck = 'CAMPAIGN'
    env.MapData, env.PGGame = map, api
    env.Is_Player_Human = function(player)
        return player == one
    end
    local west = trench(14, 'HQ_WEST', 5000, 0)
    local east = trench(15, 'HQ_EAST', -5000, 0)
    local building = { west, east, trench(16, 'Firing_Trench_Basic_03', 0, -3200) }
    local neighbour = trench(21, 'Trench_Connector_01_05', -1440, -2400)
    if fault ~= 'missing cap' then
        building[#building + 1] = neighbour
    end
    local centre = trench(17, 'Firing_Trench_Basic_03', 0, 0)
    centre[two] = 0
    api.Get_Object_By_Name = function(name)
        return name == 'PLAYER_COMMAND_TRENCH' and west or east
    end
    api.Collect_Objects_By_Classification = function(set, class)
        confirm(class == 'Building')
        set.objects = building
    end
    api.Collect_Objects_In_Range_Of_Point = function(set, x, y, radius)
        confirm(radius == 80 and x == 8660)
        if fault == 'index' and y < -9900 then
            set.objects = {}
            return
        elseif fault == 'broken index' and y < -9900 then
            return
        end
        set.objects = math.abs(centre.y - y) <= radius and { centre } or {}
    end
    if fault == 'existing' then
        building[#building + 1] = centre
    end
    if fault == 'missing HQ' then
        table.remove(building, 2)
    end
    return centre,
        function()
            building[5], building[6] = centre, trench(18, 'Trench_connector_01_02', -960, 0)
            if fault ~= 'open end' then
                building[7] = trench(19, 'Trench_Connector_01_05', 960, 0)
            end
            return function()
                surroundings(fault, neighbour, building, trench)
                if fault == 'replacement' then
                    centre.id = 42
                end
                if fault == 'damaged' then
                    centre.Damaged = true
                end
                if fault == 'troops' then
                    centre[one] = 1
                end
                if fault == 'enemy' then
                    centre.owner = two
                end
                if fault == 'turned' then
                    centre.facing = 270
                end
                if fault == 'unknown' then
                    centre[two] = nil
                end
                if fault == 'win' then
                    map.SideAInfo.CPoints.CPointsOwned = 4
                end
                if fault == 'offer' then
                    map.Override_Victory_Value = 7
                end
            end
        end
end
local function objectives(env, fault)
    local status = 'none'
    if fault == 'reload' then
        env.PG.IsLoad = true
    end
    local objective = { main_timer_count = fault == 'clock' and 900 or 1800 }
    env.Phase01_ObjectiveObjects = { MainObjective = objective, Bonus_01 = { Obj = 'designerTextListBoxrow1' } }
    env.Misc = {
        ListBoxText_Set_Text = function(_, row, text)
            if row == 'designerTextListBoxrow1' then
                status = text
            end
        end,
    }
    env.Get_Is_Campaign = function()
        return true
    end
    env.Get_Is_Human_Attacker = function()
        return true
    end
    env.Get_Instance_Name = function()
        return fault == 'other' and 'FAR_MAP_I_NORMAL_SIDE_B' or 'FAR_MAP_I_NORMAL_SIDE_A'
    end
    return objective, function()
        return status
    end
end
-- Sealed replay invokes the stock event path. Simulate acceptance and awarded
-- points separately, never infer either from a requested offer.
local function order(env, objective, fault)
    local trigger, calls
    env.Create_Timer = function()
        return 'once'
    end
    env.Start_Timer = function(id, repeating, seconds, callback)
        if id == 'once' and repeating == false and seconds == 10 and not trigger then
            trigger = callback
        end
    end
    env.Misc.MSPrint = function() end
    env.Misc.StartTacticalStrategicGameEvent = function(key)
        calls = calls and 'again' or key
    end
    if not dir then
        env.AIEventTest = function(data)
            env.Misc.StartTacticalStrategicGameEvent(
                'HARDCHOICE_AI_' .. data.event .. '_AS_' .. data.faction .. '_00'
            )
        end
    end
    return function(rejected)
        if not sweep then
            confirm(not trigger)
            objective.main_timer_count = fault == 'early' and 25 or last_tick
            return
        end
        objective.main_timer_count = 1790
        confirm((trigger == nil) == (rejected == true), fault)
        if trigger then
            trigger()
            trigger()
            confirm(calls == 'HARDCHOICE_AI_SURRENDER_AS_GERMANS_00', calls)
        end
        local map = env.MapData
        map.Override_Victory_Value = fault == 'early' and 3 or 7
        if fault ~= 'offer' then
            map.SideAInfo.CPoints.CPointsOwned = fault == 'win' and 5 or 6
            map.SideBInfo.CPoints.CPointsOwned = 0
        end
    end
end
local function exercise(fault, writes, expected, rejected)
    local phases, returns, count = 0, 0, 0
    local env, verify = install(function()
        phases = phases + 1
        return phases, nil, 'done'
    end, function(...)
        returns = returns + 1
        return ...
    end)
    verify()
    local centre, deploy = sector(fault, env)
    local objective, reading = objectives(env, fault)
    local settle = order(env, objective, fault)
    env.PGServer = {
        Get_Current_Front_Age = function()
            return fault == 'January' and 1 or 0
        end,
        Get_Current_Front_Battle_Count = function()
            return 0
        end,
        Get_Current_Defender_Strategic_Region = function()
            return 32
        end,
        Set_Object_Y = function(ref, y)
            count = count + 1
            confirm(ref == centre and y == centre.y - 1600 and returns == 0)
            if fault == 'error' then
                error('setter unavailable')
            end
            if fault ~= 'noop' then
                centre.y = y
            end
            if fault == 'change' then
                centre.Damaged = true
            end
        end,
    }
    local function phase(name)
        local a, b, c = env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_' .. name })
        confirm(a == phases and b == nil and c == 'done' and count == 0)
    end
    phase('PRE_BATTLE')
    if fault ~= 'no HUD' then
        env.SetObjectiveText()
    end
    local shortened = fault ~= 'January' and fault ~= 'other' and fault ~= 'clock' and fault ~= 'reload'
    confirm((objective.main_timer_count == 45) == (shortened and not sweep), fault)
    if fault == 'hold' then
        confirm(reading() == 'Clear: leave Basic empty')
    end
    local live = deploy()
    phase('BATTLE')
    if fault == 'hold' then
        confirm(reading() == (sweep and 'Basic: await surrender' or 'Basic: hold to expiry'))
    end
    settle(rejected)
    live()
    for n = 1, 2 do
        local a, b, c = env.MainObjectiveTimerComplete('stock', nil, n)
        confirm(returns == n and a == 'stock' and b == nil and c == n)
        local status = reading()
        confirm(
            count == writes and status:sub(1, #expected) == expected,
            fault .. ' ' .. count .. ' ' .. status
        )
    end
end
exercise('hold', 1, 'Now B03 8660,-9980 @90 F1 001 0/0')
exercise('noop', 1, 'ID at source: unconfirmed')
exercise('change', 1, 'ID at target: unconfirmed')
exercise('index', 1, 'ID at target: unconfirmed')
exercise('broken index', 1, 'ID at target: unconfirmed')
exercise('error', 1, 'Shift unknown')
for _, fault in ipairs({ 'clock', 'January', 'other', 'reload' }) do
    exercise(fault, 0, dir and 'DF A ' or 'none', true)
end
exercise('no HUD', 0, 'none', true)
for _, fault in ipairs({ 'existing', 'missing HQ', 'missing cap' }) do
    exercise(fault, 0, 'Site unavailable', true)
end
exercise('open end', 0, 'No isolated Basic', true)
exercise('replacement', 0, 'No match:')
local refusals = {
    'joined',
    'neighbour',
    'link',
    'wire',
    'early',
    'win',
    'offer',
    'enemy',
    'damaged',
    'turned',
    'troops',
    'unknown',
}
for _, fault in ipairs(refusals) do
    exercise(fault, 0, 'Stayed:')
end
print(sweep and 'sweep' or 'offset', 'synthetic settlement, centre move, isolation and stock completion')
