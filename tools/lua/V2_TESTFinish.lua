-- Private TEST package only. This module never selects a map or plays a battle.
local function matching_field(winter, previous, longwy)
    local leaf = Get_Instance_Name():upper()
    if winter then
        return leaf == 'FAR_MAP_I_NORMAL_SIDE_A' and PGServer.Get_Current_Front_Age() == 0
    end
    if longwy and leaf ~= 'FAR_20X25_MAP_02_V1_000_ALLIED_1916' then
        return false
    end
    if not longwy and leaf ~= 'FAR_20X25_MAP_02_000_ALLIED_1916' then
        return false
    end
    return PGServer.Get_Current_Front_Age() == 17 + (previous or 0)
end

local function eligible(winter, previous, longwy)
    -- Sandbox cloning drops false fields. A reload preserves true.
    if
        not PG
        or PG.IsLoad
        or Get_Is_Campaign() ~= true
        or MapData.CurrentModeStringCheck ~= 'CAMPAIGN'
        or Get_Is_Human_Attacker() ~= true
        or PGServer.Get_Current_Defender_Strategic_Region() ~= (longwy and 85 or 32)
        or PGServer.Get_Current_Front_Battle_Count() ~= (previous or 0)
    then
        return false
    end
    return matching_field(winter, previous, longwy)
end

local function sides(winter, previous, longwy)
    if not eligible(winter, previous, longwy) then
        return
    end
    local a, b = MapData.SideAInfo, MapData.SideBInfo
    if
        a.FactionRef == 'Faction1'
        and b.FactionRef == 'Faction2'
        and a.PlayerRef
        and b.PlayerRef
        and a.PlayerRef ~= b.PlayerRef
        and Is_Player_Human(a.PlayerRef) == true
        and Is_Player_Human(b.PlayerRef) == false
        and ((a.TeamRef == 0 and b.TeamRef == 1) or (a.TeamRef == 1 and b.TeamRef == 0))
    then
        return a, b
    end
end

---@param a V2Side
---@param b V2Side
---@param scale integer
local function finish(a, b, scale)
    -- Only two integer tiers reach the engine; no fractional scales.
    local loss = scale == 1 and -1 or -2
    Client_Set_Victory_Scale(a.PlayerRef, scale)
    Client_Set_Victory_Scale(b.PlayerRef, loss)
    Force_Team_Win(a.TeamRef, scale)
    Force_Team_Loss(b.TeamRef, loss)
end

local function longwy_offer(command)
    local n = PGServer.Get_Current_Front_Battle_Count()
    if n == 0 or n == 1 then
        local function check()
            return sides(false, n, true)
        end
        local home, away = check()
        if home and away then
            command(home, away, check)
        end
    end
end
local function request(winner, scale, command)
    if winner == 'longwy' then
        longwy_offer(command)
        return
    end
    local a, b = sides()
    if winner == 'hq' or winner == 'offer' then
        if a and b then
            command(a, b, sides)
        end
        return
    end
    if
        not a
        or not b
        or type(Client_Set_Victory_Scale) ~= 'function'
        or type(Force_Team_Win) ~= 'function'
        or type(Force_Team_Loss) ~= 'function'
    then
        return
    end
    if winner == 'defender' then
        finish(b, a, scale)
    else
        finish(a, b, scale)
    end
end

-- V2_TEST clock mode keeps the stock timer callback, scoring and campaign settlement.
local function clock_ready(check, sweep)
    if not check() then
        return
    end
    local objective = Phase01_ObjectiveObjects.MainObjective
    -- Refuse a different difficulty clock or a timer already in flight.
    if objective.main_timer_count == 1800 then
        if not sweep then
            objective.main_timer_count = 45
        end
        return true
    end
end

local function clock_after(offset, sweep)
    local function check()
        return sides(offset ~= nil)
    end
    local ready, spent = false, false
    return function(data, ...)
        if not spent and type(data) == 'table' then
            if data.PhaseName == 'GAME_PHASE_TACTICAL_PRE_BATTLE' then
                spent = true
                if ready then
                    return ...
                end
                local ok, accepted = pcall(clock_ready, check, sweep)
                if offset and ok and accepted then
                    ready, spent = true, false
                    pcall(offset, 'open', check)
                end
            elseif data.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' then
                spent = true
                if ready then
                    pcall(offset, 'begin', check)
                end
            end
        end
        return ...
    end
end

local function supported(winner, scale, command)
    if winner == 'offer' or winner == 'longwy' then
        return type(command) == 'function' and scale == 11
    end
    if winner == 'hq' then
        return type(command) == 'function' and (scale == 11 or scale == 40)
    end
    return (winner == 'attacker' or winner == 'defender') and (scale == 1 or scale == 2)
end

local function install_hold(winner, scale, command)
    local stock = GamePhaseStarted_Handler
    if winner == 'hold' and type(stock) == 'function' and scale == 11 and type(command) == 'function' then
        command(function(previous)
            return sides(false, previous)
        end)
        stock = GamePhaseStarted_Handler
        winner = 'clock'
    end
    return stock, winner
end

return function(winner, scale, command)
    if winner == 'return' and scale == 11 then
        return function()
            assert(MapData.CurrentModeStringCheck == 'CAMPAIGN', 'not campaign')
            return MapData.SideAInfo, MapData.SideBInfo
        end
    end
    local stock, selected = install_hold(winner, scale, command)
    winner = selected
    local clock = winner == 'clock' and (scale == 11 or scale == 40)
    local sweep = winner == 'sweep'
    local offset = (winner == 'offset' or sweep) and scale == 11 and type(command) == 'function'
    if type(stock) == 'function' and (clock or offset) then
        local apply = clock_after(offset and command or nil, sweep)
        function GamePhaseStarted_Handler(data, ...)
            return apply(data, stock(data, ...))
        end
        return
    end
    if type(stock) ~= 'function' or not supported(winner, scale, command) then
        return
    end
    local ready, spent = false, false
    local function after(data, ...)
        if not spent and type(data) == 'table' then
            if data.PhaseName == 'GAME_PHASE_TACTICAL_PRE_BATTLE' then
                ready = true
            elseif data.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' then
                spent = true
                -- No retries, including a missing API or a partial engine failure.
                if ready then
                    pcall(request, winner, scale, command)
                end
            end
        end
        return ...
    end
    function GamePhaseStarted_Handler(data, ...)
        return after(data, stock(data, ...))
    end
end
