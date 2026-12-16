-- Fresh private instance only. No objectives or changes to the world.
local game = PG_Import('Libs.PGGame')
local started = false
local phases = {
    GAME_PHASE_TACTICAL_PRE_BATTLE_INIT = true,
    GAME_PHASE_TACTICAL_PRE_BATTLE = true,
    GAME_PHASE_TACTICAL_BATTLE = true,
}
local groups = {
    { 'MARKER_PLAYER_START', 2 },
    { 'STRUCTURE_FACTION2_HQ_00_SPAWN_OBJECT', 1 },
    { 'STRUCTURE_FACTION1_HQ_00_SPAWN_OBJECT', 1 },
    { 'CAPTURE_POINT_ALLIED_01', 1, true },
    { 'CAPTURE_POINT_GERMAN_01', 1, true },
    { 'CAPTURE_POINT_GERMAN_02', 1, true },
    { 'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT', 10 },
}

local function log(message)
    print('[V2_BELLICOURT_PROBE] ' .. message)
end

local function token(value)
    if type(value) == 'number' then
        return tostring(value)
    end
    if type(value) == 'string' and #value <= 80 and string.match(value, '^[%w_]+$') then
        return value
    end
    return '?'
end

local function inspect(group)
    local kind, limit, claim = group[1], group[2], group[3]
    local objects = game.Create_ObjectSet()
    game.Collect_Objects_By_Type(objects, kind)
    local count = 0
    for obj in game.ObjectSet_Values(objects) do
        local actual = game.Is_Object_Valid(obj) and game.Get_Object_Type_Name(obj)
        if actual and string.upper(actual) == kind then
            count = count + 1
            if count > limit then
                log(kind .. ' overflow')
                return
            end
            local x, y = game.Get_Object_X(obj), game.Get_Object_Y(obj)
            local row = kind
                .. ' name='
                .. token(game.Get_Object_Name(obj))
                .. ' x='
                .. token(x)
                .. ' y='
                .. token(y)
            if x and y then
                row = row .. ' regionBits=' .. token(game.Get_Terrain_Region_Bits_At_Location(x, y))
            end
            if claim then
                row = row .. ' owningTeam=' .. token(game.Get_Capture_Point_Owning_Team(obj))
            end
            -- The magnet object's faction is NOT proof of permission to deploy.
            local owner = game.Get_Object_Owner_Player(obj)
            log(row .. ' objectFaction=' .. token(owner and game.Get_Player_Faction(owner)))
        end
    end
    if count < limit then
        log(kind .. ' missing=' .. (limit - count))
    end
end

local function phase_started(data)
    if PG.IsLoad then
        return
    end
    local phase = data and data.PhaseName
    if not phases[phase] then
        return
    end
    phases[phase] = false
    log('phase=' .. phase)
    for _, group in ipairs(groups) do
        if not pcall(inspect, group) then
            log(group[1] .. ' unavailable')
        end
    end
end

function Main()
    if started or PG.IsLoad then
        return
    end
    started = true
    if not game or not game.Get_Instance_Name or game.Get_Instance_Name() ~= 'V2_BELLICOURT_PROBE' then
        log('inactive: import or instance mismatch')
        return
    end
    if game.Register_Global_Signal and game.Register_Global_Signal('GamePhaseStarted', phase_started) then
        log('listening')
    else
        log('inactive: signal unavailable')
    end
end
