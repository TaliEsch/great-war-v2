-- Shared trusted offline fixtures. Pass nil in CI where stock sources are absent.
-- Include the failing fixture and call chain even across nested replay callbacks.
local function confirm(value, ...)
    if not value then
        error(debug.traceback(tostring((...) or 'replay assertion failed'), 2), 0)
    end
    return value, ...
end
local function survey_rows(env, rows)
    confirm(rows[2] == 'D0 none' and rows[3] == 'E none', 'ground deployment rows')
    for _ = 1, 4 do
        env.CTrenchPauseTimer()
    end
    confirm(rows[2] == 'D2 none' and rows[3] == 'X-81:349 Y-710:101', 'loaded bounds')
    for _ = 1, 4 do
        env.CTrenchPauseTimer()
    end
    confirm(rows[2] == 'D4 none' and rows[3] == 'E none', 'preserved first read')
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(rows[2] == 'L0 none' and rows[3] == 'E none', 'ground live row')
end
local function command_pair(api)
    local ids = { PLAYER_COMMAND_TRENCH = 41, GERMAN_COMMAND_TRNCH = 83 }
    api.Get_Object_By_Name = function(name)
        return ids[name]
    end
    api.Get_Object_ID = function(ref)
        return ref
    end
    api.Is_Object_Valid = function(ref)
        return ref == 41 or ref == 83
    end
    api.Get_Object_Type_Name = function()
        return 'Trench_HQ_Triangle'
    end
    api.Collect_Objects_By_Classification = function(set, class)
        confirm(class == 'Building')
        set[1], set[2] = 41, 83
    end
    api.ObjectSet_Values = function(set)
        local n = 0
        return function()
            n = n + 1
            return set[n]
        end
    end
end
-- Do not admit arbitrary paths with underscores to settlement replays.
local function settlement_module(key)
    return key == 'V2.Mechanics.V2_Carry_Advance'
        or key == 'V2.Mechanics.V2_Carry_Return'
        or key:match('^V2%.[%a%.]+$')
end
local function host_fixture(source)
    local function load(path, env)
        return setfenv(assert(loadfile(path)), env)()
    end
    local function sandbox()
        local libs = { ['Utils.LazyAPI'] = { Copy_API_Into_Table = function() end } }
        local function import(name)
            if not libs[name] then
                libs[name] = {}
            end
            return libs[name]
        end
        local e = { PG_Import = import, PG_Require = import, print = function() end }
        local base_env = getfenv(0)
        local function sandbox_require(name)
            local rel = tostring(name):gsub('%.', '/') .. '.lua'
            local chunk = assert(loadfile('mod/Data/luaversions/current/lua/' .. rel))
            setfenv(chunk, e)
            local res = chunk()
            if res == nil then
                return true
            end
            return res
        end
        e._G = e
        return setmetatable(e, {
            __index = function(_, key)
                if key == 'require' then
                    return sandbox_require
                end
                return base_env[key]
            end,
        })
    end
    -- Use the actual restricted user global table for private script chunks. The
    -- harness itself and engine library doubles are outside that table.
    local host = sandbox()
    host.PG_Require('Utils.SaveLoad.Functions').Blacklist_Function = function() end
    local restricted = source and load(source .. 'pglua/Utils/Sandbox.lua', host).Sandbox
    local function instance(entry, switch, expiry, ground, single)
        return switch == 'longwy' and 'FAR_20x25_MAP_02_V1_000_ALLIED_1916'
            or switch and entry == 'B' and 'FAR_20x25_MAP_02_000_ALLIED_1918'
            or expiry and 'FAR_MAP_I_NORMAL_SIDE_A'
            or ground
            or single and entry
            or 'FAR_20x25_MAP_02_000_ALLIED_1916'
    end
    local site_modules = {
        ['MapScripts.V2_TESTBounds'] = true,
        ['MapScripts.V2_TESTSurvey'] = true,
        ['MapScripts.V2_TESTWork'] = true,
        ['MapScripts.V2_TESTSites'] = true,
    }
    local function switch_import(entry, key, mode)
        if key == 'MapScripts.V2_TESTState' then
            return true
        end
        if mode == 'joints' then
            return entry == 'A'
                and (
                    key == 'MapScripts.V2_TESTSurvey'
                    or key == 'MapScripts.V2_TESTWork'
                    or key == 'MapScripts.V2_Joints'
                    or key == 'MapScripts.V2_TESTJoints'
                    or key == 'V2.Mechanics.carryData'
                )
        end
        if mode == 'sites' then
            return entry == 'A' and site_modules[key]
        end
        return entry == 'A'
            and (key == 'MapScripts.V2_TESTSwitch' or mode == 'omit' and key == 'MapScripts.V2_TESTDefault')
    end
    local function setup_campaign(env, switch)
        env.PGGame.Get_Campaign_Game_Round = function()
            return 18
        end
        env.PGGame.Get_Campaign_Date_Year = function()
            return 1916
        end
        env.PGGame.Get_Campaign_Date_Month = function()
            return 5
        end
        local human = switch == 'joints' and assert(env.MapData.SideAInfo.PlayerRef, 'missing human') or 'human'
        env.MapData.SideAInfo.PlayerRef = human
        env.PGGame.Get_Player_Supply = function(p)
            if p == human then
                return 101
            end
        end
    end
    -- Shared private field fixture: load the real map, check its objective rows.
    local function field(dir, env, entry, phase, ground, route, expiry, switch)
        local stock = 'MapScripts.FAR_20x22_MAP_03'
        local libs = sandbox()
        local function noop() end
        local single = route or entry == 'V2_WAIST_00'
        local paged = switch == 'sites' or switch == 'joints'
        local id = instance(entry, switch, expiry, ground, single)
        local rows, hidden = {}, nil
        local misc = libs.PG_Import('Design.Misc')
        misc.ListBoxText_Add_Text = function(group, text)
            rows[#rows + 1] = text
            return group .. 'row' .. #rows
        end
        misc.ListBoxText_Set_Text = function(group, handle, text)
            local row = assert(tonumber(handle:match('^' .. group .. 'row(%d+)$')), 'bad HUD handle')
            confirm(rows[row])
            rows[row] = text
        end
        misc.ListBoxText_Set_Hidden = function(_, flag)
            hidden = flag
        end
        misc.ConvertSectoTimeFormatString = function()
            return 'timer'
        end
        misc.TextControl_Set_Hidden, misc.Control_Begin_Flash = noop, noop
        libs.PG_Import('Design.InstanceInfo').GetTxtTagInstance = function()
            return 'name'
        end
        local server = libs.PG_Import('Libs.PGServer')
        server.Get_Current_Defender_Strategic_Region = function()
            return switch == 'longwy' and 85 or 32
        end
        server.Get_Current_Front_Battle_Count = function()
            return 0
        end
        server.Get_Current_Front_Age = function()
            return expiry and 0 or 17
        end
        env.PG_Import, env.print = libs.PG_Import, noop
        env.Get_Object_By_Name = noop
        env.Get_Instance_Name = function()
            return id
        end
        env.Get_Is_Human_Attacker = function()
            return true
        end
        env.Localize, env.Replace_Tokens = tostring, tostring
        local instruments = {
            ['MapScripts.V2_TESTGround'] = true,
            ['MapScripts.V2_TESTWork'] = true,
            ['MapScripts.V2_TESTBounds'] = true,
            ['MapScripts.V2_TESTSurvey'] = true,
        }
        local actions = {
            ['MapScripts.V2_TESTFinish'] = true,
            ['MapScripts.V2_TESTCommand'] = true,
            ['MapScripts.V2_TESTOffer'] = true,
            ['MapScripts.V2_TESTVictory'] = true,
        }
        local settlement = false
        local helper = expiry and 'MapScripts.V2_TESTOffset' or 'MapScripts.V2_TESTSalvage'
        local function observer(key)
            if entry == 'B' and (key == 'MapScripts.V2_TESTGround' or key == 'MapScripts.V2_TESTPlace') then
                settlement = true
                return true
            end
            if key == 'MapScripts.V2_TESTEmpty' then
                instruments[key] = true
                return true
            end
            return instruments['MapScripts.V2_TESTEmpty'] and key == 'MapScripts.V2_TESTWork'
        end
        local readers = {
            [helper] = true,
            ['MapScripts.V2_TESTDrill'] = true,
            ['MapScripts.V2_TESTCarry'] = true,
            ['MapScripts.V2_TESTSweep'] = true,
        }
        local settlement_helpers = {
            ['MapScripts.V2_TESTWork'] = true,
            ['MapScripts.V2_TESTLanding'] = entry == 'B',
            ['MapScripts.V2_TESTLine'] = entry == 'B',
            ['MapScripts.V2_TESTBreach'] = entry == 'B',
            ['MapScripts.V2_TESTPivot'] = entry == 'B',
            ['MapScripts.V2_TESTRampart'] = entry == 'B',
            ['MapScripts.V2_TESTCompanies'] = entry == 'B',
            ['MapScripts.V2_TESTBeach'] = entry == 'B',
            ['MapScripts.V2_TESTEntrench'] = entry == 'B',
            ['MapScripts.V2_TESTLinks'] = true,
            ['MapScripts.V2_TESTWound'] = true,
            ['MapScripts.V2_TESTDeploy'] = true,
            ['MapScripts.V2_TESTParapet'] = true,
            ['MapScripts.V2_TESTSettlement'] = true,
        }
        local function allowed_field(key)
            if entry == 'A' and readers[key] and not ground then
                settlement = true
                return true
            end
            if settlement and (settlement_helpers[key] or settlement_module(key)) then
                return true
            end
            return not ground and (key == 'MapScripts.V2_TESTState' or observer(key))
                or ground and instruments[key]
                or entry == 'A' and actions[key]
        end
        local function allowed(key)
            if switch == 'longwy' then
                return entry == 'A' and (key == 'MapScripts.V2_TESTFinish' or key == 'MapScripts.V2_TESTOffer')
            end
            if switch and switch ~= 'drill' then
                return switch_import(entry, key, switch)
            end
            return allowed_field(key)
        end
        local function allowed_single(key)
            if not route then
                return key == 'MapScripts.V2_TESTWallet'
            end
            return key == 'MapScripts.V2_TESTRoute'
                or key == 'MapScripts.V2_TESTArrival'
                or key == 'MapScripts.V2_TESTCompanies'
        end
        env.require = function(key)
            if key == stock then
                local loaded = load(source .. 'lua/MapScripts/FAR_20x22_MAP_03.lua', env)
                confirm(type(env.GamePhaseStarted_Handler) == 'function')
                -- The private completion replay replaces only the phase dispatch,
                -- after stock imports, before installing either entry's wrappers.
                if phase then
                    env.GamePhaseStarted_Handler = phase
                    if expiry then
                        confirm(type(env.MainObjectiveTimerComplete) == 'function')
                        env.MainObjectiveTimerComplete = expiry
                        -- First call exercises real stock objective setup; later
                        -- phase replays replace the entire simulated world.
                        local setup, initial = env.SetObjectiveText, true
                        env.SetObjectiveText = function(...)
                            if initial then
                                initial = false
                                return setup(...)
                            end
                        end
                    end
                    if switch == 'drill' then
                        confirm(type(env.ServerTacticalStrategicScriptEvent_Handler) == 'function')
                        confirm(type(env.CTrenchPauseTimer) == 'function')
                        env.ServerTacticalStrategicScriptEvent_Handler = noop
                        env.CTrenchPauseTimer = noop
                    elseif ground or route or paged then
                        env.CTrenchPauseTimer = noop
                    end
                end
                return loaded
            end
            if single then
                confirm(allowed_single(key))
            else
                confirm(key == 'MapScripts.V2_Front' or (phase and allowed(key)), 'unexpected tactical helper')
            end
            return load(dir .. key:gsub('%.', '/') .. '.lua', env)
        end
        local script = single and entry or 'V2_Front' .. entry
        load(dir .. 'MapScripts/' .. script .. '.lua', env)
        confirm(env.Misc == misc and env.PGServer == server)
        if single then
            return function(n)
                confirm(hidden == false and #rows == 3 and rows[3] == id .. ' - timer')
                return rows[n or 1]
            end
        end
        local function survey_ground(survey)
            if survey then
                env.Get_Is_Campaign = function()
                    return true
                end
                env.PGGame.Get_Map_Playable_Boundary_Coordinates = function()
                    return { MinX = -81, MaxX = 349, MinY = -710, MaxY = 101 }
                end
                env.PGGame.Create_ObjectSet = function()
                    return {}
                end
                env.PGGame.Collect_Objects_In_Range_Of_Point = noop
                env.PGGame.ObjectSet_Values = function()
                    return noop
                end
                if survey == 'dig' then
                    env.PGGame.Collect_Objects_In_Range_Of_Point = nil
                    command_pair(env.PGGame)
                end
                env.FillTrenchDataByInstance()
                env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
            end
        end
        local place = switch == 'longwy' and '85' or '32'
        return function(survey)
            env.MapData.CurrentModeStringCheck = 'CAMPAIGN'
            env.MapData.SideAInfo.CPoints = { CPointsMax = 3, CPointsOwned = 1 }
            if phase then
                setup_campaign(env, switch)
            end
            survey_ground(survey)
            env.SetObjectiveText()
            confirm(rows[1] == 'DF ' .. entry .. '  R' .. place .. '  N0  Age' .. (expiry and '0' or '17'))
            confirm(hidden == false and #rows == 4 and rows[4] == id)
            if survey then
                survey_rows(env, rows)
            end
            if ground then
                env.FillTrenchDataByInstance()
                local window = entry == 'A' and 'VALE' or 'RIDGE'
                confirm(
                    env.MapData.TrenchDataNorth
                        == 'TrenchTemplates.V2_THIONVILLE_' .. window .. '_TMP_NORTH_000'
                )
            elseif switch == 'longwy' then
                confirm(rows[3] == id .. ' - timer')
            elseif phase then
                confirm(rows[3] == 'V2_TEST T18 Y1916 M5 local A/B 101/?')
            end
            if paged then
                return rows
            end
            if switch then
                return rows[2]
            end
        end
    end
    return load, sandbox, restricted, host, field
end

local function mechanic(name, source, mode)
    local load, sandbox, restricted = host_fixture(source)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    env.print = function() end
    local function lib(module)
        return load('mod/Data/luaversions/current/lua/V2/' .. module .. '.lua', env)
    end
    local path = 'Mechanics/' .. name
    local rule, defaults = lib(path), lib(path .. 'Data')
    if mode then
        confirm(name == 'carry' and mode == 'drills')
        local bare = rule
        rule = bare.with_drills(lib('Mechanics/V2_Carry_Advance'), lib('Mechanics/V2_Carry_Return'))
        confirm(rule ~= bare and not bare.witness and not bare.recover)
    end
    local rt = {
        core = lib('Core'),
        store = lib('Store'),
        util = lib('Util'),
        config = lib('Config'),
        hooks = lib('Hooks'),
        log = lib('Log'),
    }
    return rule, defaults, rt, lib, load, sandbox
end

-- A rejected timer must stop once, before any registrations, reads or purchases.
local function expect_stop(t, fault, matches)
    function t.log(s)
        if s:match('^Timer handler error:') and matches(s) then
            confirm(not t.stopped)
            t.stopped = true
            return true
        end
    end
    function t.reject(requests, handlers, reads, attempts)
        assert(
            t.stopped and not next(requests) and not next(handlers) and #reads == 0 and #attempts == 0,
            fault
        )
    end
end

local function work_fixture(x, y)
    local one, two = { id = 11, side = 'Faction1' }, { id = 12, side = 'Faction2' }
    local map = { SideAInfo = { PlayerRef = two }, SideBInfo = { PlayerRef = one } }
    local function trench(id, name, dx, dy)
        return {
            id = id,
            name = name,
            class = 'Building',
            x = x + dx,
            y = y + dy,
            facing = 89.976,
            owner = one,
            Dead = false,
            Damaged = false,
            CanGarrison = true,
            limit = 2,
            [one] = 0,
            [two] = 1,
        }
    end
    local function getter(field)
        return function(ref)
            return ref[field]
        end
    end
    local api = {
        Create_ObjectSet = function()
            return {}
        end,
        ObjectSet_Values = function(set, step)
            local index = 0
            return function()
                index = index + 1
                if step then
                    step()
                end
                return set.objects[index]
            end
        end,
        Is_Object_Valid = function(ref)
            return not ref.expired
        end,
        Get_Object_ID = getter('id'),
        Get_Object_Type_Name = getter('name'),
        Get_Object_Classification = getter('class'),
        Get_Object_X = getter('x'),
        Get_Object_Y = getter('y'),
        Get_Object_Facing = getter('facing'),
        Get_Object_Owner_Player = getter('owner'),
        Get_Player_Faction = getter('side'),
        Is_Object_In_State = function(ref, name)
            return ref[name]
        end,
        Get_Trench_Max_Occupation = getter('limit'),
        Get_Trench_Occupation = function(ref, player)
            return ref[player]
        end,
    }
    return trench, api, map, one, two
end

-- The old wound, an isolated new firing trench and works by both sides.
local function return_field(rule, field)
    local opening =
        { instance = field.instance, region = 32, depth = 2, previous = 1, age = 18, rows = {}, count = 6 }
    local function add(id, kind, owner, x, y, hp, links)
        local wounded = hp == 401.5
        opening.rows[id] = rule.row(
            id,
            kind,
            owner,
            wounded and '011' or '001',
            false,
            x,
            y,
            90,
            hp,
            wounded and 800 or hp
        ) .. '#' .. links
    end
    add(1, 'H', 'F1', -7660, -9980, 2000, '0:3:1')
    add(2, 'H', 'F2', 4820, 12420, 2000, '')
    add(3, 'C01', 'F1', -5000, -9180, 600, '0:4:1,1:1:0')
    add(4, 'B', 'F1', 3380, -9180, 401.5, '1:3:0')
    add(5, 'B03', 'F1', 120, -8440, 800, '')
    add(6, 'A', 'F2', 1780, 5120, 1100, '')
    return opening
end

local function settlement(env, load)
    env.require = function(key)
        if key == 'MapScripts.V2_TESTSettlement' then
            return load('tools/lua/V2_TESTSettlement.lua', env)
        end
        confirm(settlement_module(key))
        return load('mod/Data/luaversions/current/lua/' .. key:gsub('%.', '/') .. '.lua', env)
    end
end

-- Drive a real TEST accept through an already wrapped function. Only the
-- prerequisites are doubles here; crossings checks the stock receiver.
local function setup_end(handler)
    local function side()
        return { CPoints = { CPointsOwned = 3, CPointsMax = 6 } }
    end
    local first, second = side(), side()
    local load, sandbox = host_fixture()
    local env = sandbox()
    env.ServerTacticalStrategicScriptEvent_Handler = handler
    env.MapData = { Override_Victory = true, Override_Victory_Value = 3 }
    env.Phase01_ObjectiveObjects = { MainObjective = { main_timer_count = 1800 } }
    local victory = load('tools/lua/V2_TESTVictory.lua', env)
    local accept = victory(function()
        return first, second
    end)
    accept()
end

local function skirmish_runtime(env, signals, timers, get_now)
    env.Get_Object_X = function(o)
        return type(o) == 'table' and o.x or nil
    end
    env.Get_Object_Y = function(o)
        return type(o) == 'table' and o.y or nil
    end
    env.Register_Global_Signal = function(sig, fn)
        signals[sig] = fn
        return true
    end
    env.Create_Timer = function()
        return { active = false, stopped = false }
    end
    env.Start_Timer = function(t, rep, sec, fn)
        t.active, t.rep, t.sec, t.fn = true, rep, sec, fn
        if get_now then
            t.due = get_now() + sec
        end
        timers[#timers + 1] = t
    end
    env.Stop_Timer = function(t)
        if type(t) == 'table' then
            t.active = false
            t.stopped = true
        end
    end
    env.Is_Timer_Active = function(t)
        return type(t) == 'table' and t.active == true
    end
end

return host_fixture,
    confirm,
    {
        setup_end = setup_end,
        return_field = return_field,
        settlement = settlement,
        settlement_module = settlement_module,
        work_fixture = work_fixture,
        mechanic = mechanic,
        expect_stop = expect_stop,
        skirmish_runtime = skirmish_runtime,
    }
