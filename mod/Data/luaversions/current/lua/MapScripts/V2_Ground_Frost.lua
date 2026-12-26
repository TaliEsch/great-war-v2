-- The tactical map gets its season from the human, even on defence. Both
-- stock water effects look for it on the owner of the terrain instead.
local winter = 'StrategicWeatherSeasonWinter'

local function player_id(player)
    assert(player and PGGame.Is_Object_Valid(player) == true, 'missing player')
    local id = PGGame.Get_Object_ID(player)
    assert(type(id) == 'number' and id > 0 and id % 1 == 0, 'missing player ID')
    return id
end

local function freeze()
    if PGGame.Get_Is_Campaign() ~= true then
        return
    end
    local human, enemy = MapData.SideAInfo.PlayerRef, MapData.SideBInfo.PlayerRef
    if PGGame.Is_Player_Human(human) ~= true or PGGame.Is_Object_In_State(human, winter) ~= true then
        return
    end
    local neutral = assert(PGGame.Get_Environment_Player(), 'missing terrain owner')
    local id, a, b = player_id(neutral), player_id(human), player_id(enemy)
    assert(id ~= a and id ~= b and a ~= b and id == player_id(MapData.EnvironInfo.PlayerRef), 'ambiguous owner')
    local state = PGGame.Is_Object_In_State(neutral, winter)
    assert(state == true or state == false, 'unknown season')
    if state == false then
        -- Add_Object_State returns nil even on success. The planner reads
        -- this same state, never an assumed month or a cached success flag.
        PGServer.Add_Object_State(neutral, winter)
        assert(PGGame.Is_Object_In_State(neutral, winter) == true, 'unconfirmed frost')
    end
end

local weather = Check_Weather
local attempted = false
local function after(...)
    if not attempted then
        attempted = true
        if not pcall(freeze) then
            print('V2 frost stop reason=winter-ground need=confirmed-owner-state got=unconfirmed')
        end
    end
    return ...
end

function Check_Weather(...)
    return after(weather(...))
end
