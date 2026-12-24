-- Private player observer. Stock chooses the side; these two maps supply the layouts.
require('MapScripts.FAR_20x22_MAP_03')

local function sides()
    local a, b = MapData.SideAInfo.PlayerRef, MapData.SideBInfo.PlayerRef
    assert(a and b and a ~= b and Is_Player_Human(a) == true and Is_Player_Human(b) == false, 'unknown sides')
    return a, b
end

local function known(value, kind, reason)
    assert(type(value) == kind, reason)
    return value
end

local function location(env, march)
    assert(not PG.IsLoad and Get_Is_Campaign() == true and Get_Is_Human_Attacker() == true, 'not attacking')
    local name = known(Get_Instance_Name(), 'string', 'missing field name'):upper()
    local region = PGServer.Get_Current_Defender_Strategic_Region()
    local data = env.depthData
    assert(data.routes[region], 'unknown region')
    local age = known(PGServer.Get_Current_Front_Age(), 'number', 'missing front age')
    local previous = known(PGServer.Get_Current_Front_Battle_Count(), 'number', 'missing front count')
    local level
    -- The optional Allied kit also observes the actual stock opening field.
    if march then
        assert(region == 32, 'not the Allied front')
    end
    for i = march and 1 or 2, 3 do
        local field = env.depth.field(data, region, i, age, previous)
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
        -- The strategic entry binds the campaign; the suffix dates the terrain only.
        year = data.routes[region].year,
        previous = previous,
        age = age,
        attacker = known(PGGame.Get_Player_Faction(a), 'string', 'missing attacker faction') .. '_Strategic',
        defender = known(PGGame.Get_Player_Faction(b), 'string', 'missing defender faction') .. '_Strategic',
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

local function observe(march, current)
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
    local env = march and march.rules(link)
        or {
            rt = { config = require('V2.Config'), util = require('V2.Util') },
            depth = require('V2.Mechanics.depth'),
            depthData = require('V2.Mechanics.depthData'),
            carry = require('V2.Mechanics.carry'),
            carryData = require('V2.Mechanics.carryData'),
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
    local roster = env.roster or require('V2.Roster')
    local survey = env.survey or require('V2.Survey')
    local host = {
        link = link,
        field = function()
            return location(env, march)
        end,
        trim = function(report, field, out)
            roster.trim(env, report, field, out)
        end,
        census = function(field, phase)
            return roster.read(env, { game = game, sides = sides, link = link }, field, phase)
        end,
    }
    local begin, offer = survey.open(env, host)
    if march and offer and current() then
        host.guard = current
        host.game, host.sides = game, sides
        host.locate = function()
            return survey.locate(env, host)
        end
        local ok, driver = pcall(march.deploy, env, host, offer)
        if not ok then
            pcall(refused, 'landing', driver)
        else
            return begin, driver
        end
    end
    return begin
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
    local extension, driver, changing, epoch = nil, nil, false, 0
    local function close()
        if driver then
            local old = driver
            driver = nil
            pcall(old.close)
        end
    end
    local state, ticks, begin, armed = 'fresh', nil, nil, false
    local function entered(data)
        changing = false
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
                armed = start() == true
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
        if changing then
            return
        elseif state == 'deploy' and driver then
            driver.tick()
        elseif state == 'deploy' and ticks and ticks < 10 then
            ticks = ticks + 1
            if ticks == 10 then
                local stamp = epoch
                local function current()
                    return stamp == epoch and not changing and state == 'deploy'
                end
                local sample, opened = observe(extension, current)
                if current() then
                    begin, driver = sample, opened
                elseif opened then
                    pcall(opened.close)
                end
            end
        end
    end
    local function after(callback, data, ...)
        if state ~= 'closed' then
            local ok, why = pcall(callback, data)
            if not ok then
                state, begin = 'closed', nil
                close()
                pcall(refused, 'observer', why)
            end
        end
        return ...
    end
    function GamePhaseStarted_Handler(data, ...)
        -- The incoming signal closes permission before stock can reenter.
        armed = false
        epoch = epoch + 1
        if changing then
            state, begin = 'closed', nil
        end
        changing = true
        close()
        return after(entered, data, phase(data, ...))
    end
    function SetObjectiveText(...)
        return after(objective, nil, setup(...))
    end
    function CTrenchPauseTimer(...)
        return after(tick, nil, timer(...))
    end
    return function(march, rules)
        assert(state == 'fresh' and not extension and type(march) == 'function', 'late entry')
        assert(type(rules) == 'function', 'missing module check')
        extension = { deploy = march, rules = rules }
        return function()
            return armed and not changing
        end
    end
end
local installed, reason = pcall(install)
if not installed then
    pcall(refused, 'startup', reason)
else
    return reason
end
