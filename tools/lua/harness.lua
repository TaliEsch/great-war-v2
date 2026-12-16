-- Shared trusted offline fixtures. Pass nil in CI where stock sources are absent.
return function(source)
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
        e._G = e
        return setmetatable(e, { __index = _G })
    end
    -- Use the actual restricted user global table for private script chunks. The
    -- harness itself and engine library doubles are outside that table.
    local host = sandbox()
    host.PG_Require('Utils.SaveLoad.Functions').Blacklist_Function = function() end
    local restricted = source and load(source .. 'pglua/Utils/Sandbox.lua', host).Sandbox
    -- Shared private field fixture: load the real map, check its objective rows.
    local function field(dir, env, entry, phase)
        local stock = 'MapScripts.FAR_20x22_MAP_03'
        local libs = sandbox()
        local function noop() end
        local id = 'FAR_20x25_MAP_02_000_ALLIED_1916'
        local rows, hidden = {}, nil
        local misc = libs.PG_Import('Design.Misc')
        misc.ListBoxText_Add_Text = function(_, text)
            rows[#rows + 1] = text
            return #rows
        end
        misc.ListBoxText_Set_Text = function(_, row, text)
            assert(rows[row])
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
            return 32
        end
        server.Get_Current_Front_Battle_Count = function()
            return 0
        end
        server.Get_Current_Front_Age = function()
            return 17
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
        env.require = function(key)
            if key == stock then
                local loaded = load(source .. 'lua/MapScripts/FAR_20x22_MAP_03.lua', env)
                assert(type(env.GamePhaseStarted_Handler) == 'function')
                -- The private completion replay replaces only the phase dispatch,
                -- after stock imports, before installing either entry's wrappers.
                if phase then
                    env.GamePhaseStarted_Handler = phase
                end
                return loaded
            end
            local allowed = key == 'MapScripts.V2_TESTState'
                or (entry == 'A' and key == 'MapScripts.V2_TESTFinish')
            assert(key == 'MapScripts.V2_Front' or (phase and allowed), 'unexpected tactical helper')
            return load(dir .. key:gsub('%.', '/') .. '.lua', env)
        end
        load(dir .. 'MapScripts/V2_Front' .. entry .. '.lua', env)
        assert(env.Misc == misc and env.PGServer == server)
        return function()
            env.MapData.CurrentModeStringCheck = 'CAMPAIGN'
            env.MapData.SideAInfo.CPoints = { CPointsMax = 3, CPointsOwned = 1 }
            if phase then
                env.PGGame.Get_Campaign_Game_Round = function()
                    return 18
                end
                env.PGGame.Get_Campaign_Date_Year = function()
                    return 1916
                end
                env.PGGame.Get_Campaign_Date_Month = function()
                    return 5
                end
                env.MapData.SideAInfo.PlayerRef = 'human'
                env.PGGame.Get_Player_Supply = function(p)
                    if p == 'human' then
                        return 101
                    end
                end
            end
            env.SetObjectiveText()
            assert(rows[env.Phase01_ObjectiveObjects.Bonus_01.Obj] == 'DF ' .. entry .. '  R32  N0  Age17')
            assert(hidden == false and #rows == (phase and 5 or 4) and rows[4] == id)
            if phase then
                assert(rows[5] == 'V2_TEST T18 Y1916 M5 local A/B 101/?')
            end
        end
    end
    return load, sandbox, restricted, host, field
end
