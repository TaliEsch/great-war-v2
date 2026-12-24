-- The offered structures and native orders are doubles, not C++ observations.
return function(code, run)
    local buy = assert(code:match('function TGWStrategicAI:Build%(region%).-\nend'))
    local priorities = assert(code:match('BuildingPriorities%s*=%s*(%b{})'))
    local first, upgrade = 'STRATEGIC_STRUCTURE_Air_Field_01', 'STRATEGIC_STRUCTURE_Air_Field_02'
    local function check(offer, built, gold, expected)
        local count, refresh, calls = 0, 0, 0
        local function entry(name)
            return { Name = name, Category = 'Airfield', BuildCost = 500, BuildCompleted = true }
        end
        local function query(answer)
            return function(region)
                assert(region == 1, 'wrong region')
                count = count + 1
                return answer
            end
        end
        local api = {
            AIUtilStrategic_Get_Buildable_Structure_List = query(offer and { [0] = entry(offer) } or {}),
            AIUtilStrategic_Get_Buildable_Structure_List_Count = query(offer and 1 or 0),
            AIUtilStrategic_Get_Region_Structures = query(built and { [0] = entry(first) } or {}),
            AIUtilStrategic_Get_Region_Structures_Count = query(built and 1 or 0),
            AIUtilStrategic_Build_Object = function(name, region)
                assert(expected and region == 1 and name == expected, 'unrequested structure')
                calls = calls + 1
            end,
        }
        local buyer = {
            BuildingPriorities = run('return ' .. priorities, {}),
            StrategicGoldBalance = gold,
            Gold_BuildUpgradedStructureMinimum = assert(
                tonumber((code:match('Gold_BuildUpgradedStructureMinimum%s*=%s*(%d+)')))
            ),
            RegionName = { 'Test' },
            Print = function() end,
            UpdateCurrency = function()
                refresh = refresh + 1
            end,
        }
        local env = {
            PGAI = api,
            PGGame = {
                Char_Ptr_To_LuaString = function(s)
                    return s
                end,
            },
            TGWStrategicAI = buyer,
        }
        run(buy, env)
        assert(env.TGWStrategicAI:Build(1) == (expected ~= nil), 'purchase result')
        assert(count == 4 and refresh == calls and calls == (expected and 1 or 0), 'purchase counts')
    end
    check(nil, false, 6000, nil)
    check(first, false, 6000, first)
    check(first, false, 499, nil)
    check(nil, true, 6000, nil)
    check(first, true, 6000, nil)
    check(upgrade, true, 6000, upgrade)
end
