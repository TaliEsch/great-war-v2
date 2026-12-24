-- Private player observer. Stock chooses the side; these two maps supply the layouts.
require('MapScripts.FAR_20x22_MAP_03')

local function sides()
    local a, b = MapData.SideAInfo.PlayerRef, MapData.SideBInfo.PlayerRef
    assert(a and b and a ~= b and Is_Player_Human(a) == true and Is_Player_Human(b) == false, 'unknown sides')
    return a, b
end

local function location(env)
    assert(not PG.IsLoad and Get_Is_Campaign() == true and Get_Is_Human_Attacker() == true, 'not attacking')
    local name, region = Get_Instance_Name():upper(), PGServer.Get_Current_Defender_Strategic_Region()
    local data = env.depthData
    assert(data.routes[region], 'unknown region')
    local level
    -- Only these two private leaves are bound. Never fall back to stock depth one.
    for i = 2, 3 do
        local field = env.depth.field(data, region, i)
        if field and field.instance == name then
            assert(not level, 'ambiguous field')
            level = i
        end
    end
    local a, b = sides()
    return {
        fresh = true,
        campaign = true,
        confirmed = level ~= nil,
        instance = name,
        region = region,
        depth = level,
        -- No tactical calendar: compare the exact leaf suffix with the ticketed campaign route.
        year = tonumber(name:match('_(%d%d%d%d)$')),
        previous = PGServer.Get_Current_Front_Battle_Count(),
        age = PGServer.Get_Current_Front_Age(),
        attacker = PGGame.Get_Player_Faction(a) .. '_Strategic',
        defender = PGGame.Get_Player_Faction(b) .. '_Strategic',
    }
end

local function refused(phase, why)
    local message = 'DF tactical ' .. phase .. ' unavailable: '
    local reason = type(why) == 'string' and why:match('([%a][%a ]*)$') or 'entry failed'
    message = message .. reason:sub(1, 64)
    local ok, logged = pcall(function()
        return V2Engine.Log('INFO', message)
    end)
    if ok and logged == true then
        return
    end
    print(message)
end

local function observe()
    local env = {
        rt = { config = require('V2.Config'), util = require('V2.Util') },
        depth = require('V2.Mechanics.depth'),
        depthData = require('V2.Mechanics.depthData'),
        carry = require('V2.Mechanics.carry'),
        carryData = require('V2.Mechanics.carryData'),
    }
    local link = {
        Log = V2Engine.Log,
        KV_Get = V2Engine.KV_Get,
        KV_Set = V2Engine.KV_Set,
        KV_Del = V2Engine.KV_Del,
        On_Before_Cache_Tactical = V2Engine.On_Before_Cache_Tactical,
        Get_Object_Health = V2Engine.Get_Object_Health,
        Get_Trench_Links = V2Engine.Get_Trench_Links,
        Get_Trench_Occupied = V2Engine.Get_Trench_Occupied,
    }
    local game = {
        Is_Object_Valid = PGGame.Is_Object_Valid,
        Get_Object_ID = PGGame.Get_Object_ID,
        Get_Player_Faction = PGGame.Get_Player_Faction,
        Get_Object_By_Name = PGGame.Get_Object_By_Name,
        Is_Object_In_State = PGGame.Is_Object_In_State,
        Get_Object_Owner_Player = PGGame.Get_Object_Owner_Player,
        Get_Object_X = PGGame.Get_Object_X,
        Get_Object_Y = PGGame.Get_Object_Y,
        Get_Object_Facing = PGGame.Get_Object_Facing,
        Get_Object_Type_Name = PGGame.Get_Object_Type_Name,
        Create_ObjectSet = PGGame.Create_ObjectSet,
        ObjectSet_Values = PGGame.ObjectSet_Values,
        Collect_Objects_By_Classification = PGGame.Collect_Objects_By_Classification,
    }
    local roster = require('V2.Roster')
    return require('V2.Survey').open(env, {
        link = link,
        field = function()
            return location(env)
        end,
        trim = function(report, field, out)
            roster.trim(env, report, field, out)
        end,
        census = function(field, phase)
            return roster.read(env, { game = game, sides = sides, link = link }, field, phase)
        end,
    })
end

-- Stock InstanceInfo cannot look up a custom leaf. Set only its map names;
-- Start still picks north/south by command position and calls LoadTrenchData.
local function templates()
    local sites = require('V2.Mechanics.depthData').sites
    local stock = FillTrenchDataByInstance
    assert(type(stock) == 'function', 'missing map lookup')
    function FillTrenchDataByInstance()
        local id = Get_Instance_Name()
        local leaf = type(id) == 'string' and id:upper()
        if leaf ~= sites.bezonvaux.instance and leaf ~= sites.ornes.instance then
            return stock()
        end
        local prefix = 'TrenchTemplates.' .. leaf .. '_TMP_'
        MapData.InstanceName = id
        MapData.TrenchDataNorth = prefix .. 'NORTH_000'
        MapData.TrenchDataSouth = prefix .. 'SOUTH_000'
        MapData.UsePLayerTenchData = false
        MapData.TrenchDataNorthPlayer = nil
        MapData.TrenchDataSouthPlayer = nil
    end
end

-- Objective setup and one-second timer are scheduled by the stock pre-battle
-- handler. A repeated or reordered signal must not take a later sample.
local function install()
    if require('V2.Config').enabled ~= true then
        return
    end
    templates()
    local phase, setup, timer = GamePhaseStarted_Handler, SetObjectiveText, CTrenchPauseTimer
    assert(
        type(phase) == 'function' and type(setup) == 'function' and type(timer) == 'function',
        'missing callback'
    )
    local state, ticks, begin = 'fresh', nil, nil
    local function entered(data)
        local name = data.PhaseName
        if state == 'fresh' and name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_INIT' then
            return
        end
        if state == 'fresh' and name == 'GAME_PHASE_TACTICAL_PRE_BATTLE' then
            state = 'deploy'
        elseif state == 'deploy' and name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS' then
            state = 'events'
        else
            local active, start = state == 'deploy' or state == 'events', begin
            state, begin = 'closed', nil
            if active and start and name == 'GAME_PHASE_TACTICAL_BATTLE' then
                start()
            end
        end
    end
    local function objective()
        if state == 'deploy' and not ticks then
            ticks = 0
        else
            error('unexpected objective')
        end
    end
    local function tick()
        if state == 'deploy' and ticks and ticks < 10 then
            ticks = ticks + 1
            if ticks == 10 then
                begin = observe()
            end
        end
    end
    local function after(callback, data, ...)
        if state ~= 'closed' then
            local ok, why = pcall(callback, data)
            if not ok then
                state, begin = 'closed', nil
                pcall(refused, 'observer', why)
            end
        end
        return ...
    end
    function GamePhaseStarted_Handler(data, ...)
        return after(entered, data, phase(data, ...))
    end
    function SetObjectiveText(...)
        return after(objective, nil, setup(...))
    end
    function CTrenchPauseTimer(...)
        return after(tick, nil, timer(...))
    end
end
local installed, reason = pcall(install)
if not installed then
    pcall(refused, 'startup', reason)
end
