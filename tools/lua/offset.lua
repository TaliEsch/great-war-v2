-- Run the actual gate, building census, V2 rule and move against synthetic objects.
local fixture, confirm, support = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox, restricted, host, field = fixture(source)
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
        env.require('MapScripts.V2_TESTFinish')('offset', 11, wrap(env.require('MapScripts.V2_TESTWork')))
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
    map.Override_Victory, map.Override_Victory_Value, map.CurrentModeStringCheck = true, 3, 'CAMPAIGN'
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
local function exercise(fault, writes, expected)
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
    confirm((objective.main_timer_count == 45) == shortened, fault)
    if fault == 'hold' then
        confirm(reading() == 'Clear: leave Basic empty')
    end
    local live = deploy()
    phase('BATTLE')
    if fault == 'hold' then
        confirm(reading() == 'Basic: hold to expiry')
    end
    live()
    objective.main_timer_count = fault == 'early' and 25 or 0.07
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
exercise('hold', 1, 'Shifted: B03 8660,-9980 @90 F1 001 0/0')
exercise('noop', 1, 'Shift unconfirmed')
exercise('change', 1, 'Shift unconfirmed')
exercise('error', 1, 'Shift unknown')
for _, fault in ipairs({ 'clock', 'January', 'other', 'reload' }) do
    exercise(fault, 0, dir and 'DF A ' or 'none')
end
exercise('no HUD', 0, 'none')
for _, fault in ipairs({ 'existing', 'missing HQ', 'missing cap' }) do
    exercise(fault, 0, 'Site unavailable')
end
exercise('open end', 0, 'No isolated Basic')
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
print('offset: synthetic held front, centre move, isolation and stock completion')
