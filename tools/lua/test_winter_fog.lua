-- Offline unit + 20x20 seasonal sweep + stock TGWStrategicAI replay tests for Winter Fog.
-- Usage: lua5.1 tools/lua/test_winter_fog.lua [EXTRACTED_LUA_ROOT/ [STOCK_LUA_ROOT/]]
local host_env = getfenv(0)
local cli_arg = rawget(host_env, 'arg') or {}
local extracted_root = cli_arg[1]
local stock_lua_root = cli_arg[2]

local mod_lua_root = extracted_root or 'mod/Data/luaversions/current/lua/'
if mod_lua_root:sub(-1) ~= '/' then
    mod_lua_root = mod_lua_root .. '/'
end

local function load_chunk(path, env)
    local chunk = assert(loadfile(path), 'cannot load ' .. tostring(path))
    if env then
        setfenv(chunk, env)
    end
    return chunk()
end

local function require_mod(name)
    local rel = name:gsub('%.', '/') .. '.lua'
    local env = setmetatable({
        require = require_mod,
    }, { __index = host_env })
    return load_chunk(mod_lua_root .. rel, env)
end

local Data = require_mod('V2.Mechanics.winter_fogData')
local WinterFog = require_mod('V2.Mechanics.winter_fog')

local entry_path = extracted_root and (mod_lua_root .. 'AI/V2_TESTWinterFog.lua')
    or 'tools/lua/V2_TESTWinterFog.lua'

local storms = 'STRATEGIC_REGION_EFFECT_HEAVY_STORMS'

local function run_unit_tests()
    assert(Data.default_fog_chance == 0.25, 'default winter fog chance should match stock 0.25')
    assert(
        WinterFog.select_weather(Data.blizzard, 1, 0, 0, Data) == Data.blizzard,
        'winter storms must stay disabled'
    )

    for month = 1, 12 do
        local expect_winter = (month == 12 or month == 1 or month == 2)
        assert(WinterFog.is_winter(month) == expect_winter, 'winter month classification mismatch')
    end
    assert(not WinterFog.is_winter(nil) and not WinterFog.is_winter('12'), 'non-number months fail closed')

    assert(WinterFog.resolve_chance(0.25) == 0.25, 'valid chance preserved')
    assert(WinterFog.resolve_chance(0) == 0, 'zero chance allowed')
    assert(WinterFog.resolve_chance(1) == 1, 'unit chance allowed')
    assert(WinterFog.resolve_chance(-0.1) == 0.25, 'negative chance falls back')
    assert(WinterFog.resolve_chance(1.5) == 0.25, 'over-1 chance falls back')
    assert(WinterFog.resolve_chance(0 / 0) == 0.25, 'NaN chance falls back')
    assert(WinterFog.resolve_chance(nil) == 0.25, 'nil chance falls back')

    for _, month in ipairs({ 12, 1, 2 }) do
        assert(WinterFog.select_weather(Data.blizzard, month, 0.25, 0.0) == Data.heavy_fog, 'roll 0 -> fog')
        assert(
            WinterFog.select_weather(Data.blizzard, month, 0.25, 0.2499) == Data.heavy_fog,
            'roll < 0.25 -> fog'
        )
        assert(
            WinterFog.select_weather(Data.blizzard, month, 0.25, 0.25) == Data.blizzard,
            'roll == 0.25 -> blizzard'
        )
        assert(
            WinterFog.select_weather(Data.blizzard, month, 0.25, 0.99) == Data.blizzard,
            'roll 0.99 -> blizzard'
        )
        assert(
            WinterFog.select_weather(Data.blizzard, month, 0.25, 1.0) == Data.blizzard,
            'roll == 1 fails closed'
        )
        assert(
            WinterFog.select_weather(Data.blizzard, month, 0.25, -0.1) == Data.blizzard,
            'negative roll fails closed'
        )
        assert(
            WinterFog.select_weather(Data.blizzard, month, 0.25, 0 / 0) == Data.blizzard,
            'NaN roll fails closed'
        )
        assert(
            WinterFog.select_weather(Data.blizzard, month, 0.25, nil) == Data.blizzard,
            'nil roll fails closed'
        )
        assert(
            WinterFog.select_weather(Data.heavy_fog, month, 0.25, 0.9) == Data.heavy_fog,
            'non-blizzard input preserved'
        )
    end

    for month = 3, 11 do
        assert(
            WinterFog.select_weather('STRATEGIC_REGION_EFFECT_RAINY_SEASON', month, 0.25, 0.0)
                == 'STRATEGIC_REGION_EFFECT_RAINY_SEASON',
            'non-winter rain untouched'
        )
        assert(
            WinterFog.select_weather(Data.blizzard, month, 0.25, 0.0) == Data.blizzard,
            'non-winter month untouched'
        )
    end

    -- Test idempotent install, PRNG non-consumption outside winter, and rollback uninstall.
    local rng_calls = 0
    local fake_ai = {
        WEATHER_CHANCE_WINTER_FOG = 0.25,
        SelectWeatherType = function(_, month)
            if month > 11 or month < 3 then
                return Data.blizzard
            end
            return 'STRATEGIC_REGION_EFFECT_RAINY_SEASON'
        end,
    }
    local orig = fake_ai.SelectWeatherType
    local env = setmetatable({
        TGWStrategicAI = fake_ai,
        require = function(name)
            if name == 'AI.TGWStrategicAI' then
                return true
            end
            return require_mod(name)
        end,
        math = {},
    }, { __index = host_env })
    load_chunk(entry_path, env)
    assert(fake_ai.SelectWeatherType == orig, 'missing rng leaves stock intact')
    env.math.random = function()
        rng_calls = rng_calls + 1
        return 0.1
    end
    load_chunk(entry_path, env)
    local bound = assert(env.V2_TEST_SelectWinterWeather, 'weather method not registered')
    assert(bound == fake_ai.SelectWeatherType and bound ~= orig, 'install succeeds')
    load_chunk(entry_path, env)
    assert(fake_ai.SelectWeatherType == bound, 'second install is idempotent')
    assert(fake_ai:SelectWeatherType(5) == 'STRATEGIC_REGION_EFFECT_RAINY_SEASON', 'May unchanged')
    assert(rng_calls == 0, 'non-winter draw must not consume extra RNG')
    assert(fake_ai:SelectWeatherType(12) == Data.heavy_fog, 'December low roll yields Heavy Fog')
    assert(rng_calls == 1, 'winter draw consumes one RNG roll')
    env.math.random = error
    assert(fake_ai:SelectWeatherType(12) == Data.blizzard, 'bad roll preserves stock')
    -- Restore the same stock object without an uninstall closure on the campaign table.
    fake_ai.SelectWeatherType = orig
    assert(fake_ai.SelectWeatherType == orig, 'uninstall restores original SelectWeatherType')
    assert(fake_ai:SelectWeatherType(12) == Data.blizzard, 'restored stock returns Blizzard')
end

local function make_synthetic_stock_ai(rng)
    local ai = {
        TutorialActive = false,
        WEATHER_CHANCE_WINTER_FOG = 0.25,
        WEATHER_CHANCE_WINTER_STORM = 0.2,
        WEATHER_CHANCE_SPRING_FOG = 0.25,
        WEATHER_CHANCE_SPRING_STORM = 0.1,
        WEATHER_CHANCE_FALL_FOG = 0.25,
        WEATHER_CHANCE_FALL_STORM = 0.1,
        WEATHER_CHANCE_CLUSTERING = 0.5,
        WEATHER_PRECIPITATION_FRONTLINE = 1.0,
        WEATHER_PRECIPITATION_DECORATIVE = 0.5,
        WeatherStormTotal = 1,
        Weather = {},
        HeatMap = { [0] = { RegionID = 14, FrontLine = true } },
        HeatMapSize = 1,
        RegionConnections = { [14] = {} },
    }
    function ai.Print() end
    function ai:SelectWeatherType(month)
        local wt = 'STRATEGIC_REGION_EFFECT_RAINY_SEASON'
        if month > 11 or month < 3 then
            wt = Data.blizzard
        elseif month > 2 and month < 5 then
            if rng() < self.WEATHER_CHANCE_SPRING_FOG then
                wt = Data.heavy_fog
            end
            if rng() < self.WEATHER_CHANCE_SPRING_STORM then
                wt = storms
            end
        elseif month > 8 then
            if rng() < self.WEATHER_CHANCE_FALL_FOG then
                wt = Data.heavy_fog
            end
            if rng() < self.WEATHER_CHANCE_FALL_STORM then
                wt = storms
            end
        end
        if wt == storms then
            if self.WeatherStormTotal < 1 then
                wt = (month > 11 or month < 3) and Data.blizzard or 'STRATEGIC_REGION_EFFECT_RAINY_SEASON'
            else
                self.WeatherStormTotal = self.WeatherStormTotal - 1
            end
        end
        return wt
    end
    return ai
end

local function run_seasonal_grid_and_wrapper_replay()
    local added = {}
    local removed = {}
    local current_month = 12
    local roll_queue = {}
    local roll_idx = 0

    local function next_roll(a, b)
        roll_idx = roll_idx + 1
        local v = roll_queue[roll_idx]
        if v == nil then
            v = 0.05
        end
        if a ~= nil then
            local lo = b and a or 1
            local hi = b or a
            return lo + math.floor(v * (hi - lo + 1))
        end
        return v
    end

    local custom_math = setmetatable({
        random = next_roll,
    }, { __index = math })

    local imports = {
        ['Design.Misc'] = {
            GetDifficulty = function()
                return 0
            end,
        },
        ['Libs.PGGame'] = {
            Get_Campaign_Date_Month = function()
                return current_month
            end,
        },
        ['Libs.PGServer'] = {
            Add_Strategic_Region_Effect = function(region, effect)
                added[#added + 1] = { region = region, effect = effect }
                return true
            end,
            Remove_Strategic_Region_Effect = function(region, effect)
                removed[#removed + 1] = { region = region, effect = effect }
                return true
            end,
            Register_Event_Handler = function() end,
            Register_Game_Event = function() end,
        },
        ['Design.Timer'] = {
            Create = function()
                return { Start = function() end }
            end,
        },
        ['Utils.LazyAPI'] = {
            Copy_API_Into_Table = function() end,
        },
    }

    local function fresh_vm()
        local env
        local before = {}
        env = setmetatable({
            math = custom_math,
            print = function() end,
            PG_Import = function(name)
                return imports[name] or {}
            end,
            PG_Require = function(name)
                return imports[name] or {}
            end,
            PGGame = imports['Libs.PGGame'],
            PGServer = imports['Libs.PGServer'],
            Misc = imports['Design.Misc'],
            Timer = imports['Design.Timer'],
        }, { __index = host_env })
        env._G = env

        local function env_require(name)
            if name == 'AI.AICommon' or name == 'AI.data.StrategicTechTreeData' then
                return true
            end
            if name == 'AI.TGWStrategicAI' then
                if stock_lua_root then
                    local base = stock_lua_root
                    if base:sub(-1) ~= '/' then
                        base = base .. '/'
                    end
                    load_chunk(base .. 'lua/AI/TGWStrategicAI.lua', env)
                else
                    env.TGWStrategicAI = make_synthetic_stock_ai(next_roll)
                end
                for k, v in pairs(env.TGWStrategicAI) do
                    before[k] = v
                end
                return true
            end
            local rel = name:gsub('%.', '/') .. '.lua'
            return load_chunk(mod_lua_root .. rel, env)
        end
        env.require = env_require

        load_chunk(entry_path, env)
        local ai = assert(env.TGWStrategicAI, 'V2_TESTWinterFog must load TGWStrategicAI')
        for k, v in pairs(ai) do
            assert(k == 'SelectWeatherType' or before[k] == v, 'unexpected AI state: ' .. tostring(k))
        end
        for k in pairs(before) do
            assert(ai[k] ~= nil, 'lost stock field')
        end
        assert(
            ai.SelectWeatherType ~= before.SelectWeatherType
                and ai.SelectWeatherType == env.V2_TEST_SelectWinterWeather,
            'fresh script must index its own winter method'
        )
        return env
    end

    -- PG_Save function-index model: persist an index, never the old VM's function.
    local function global_functions(env)
        local keys, by_fn, by_index = {}, {}, {}
        for k, v in pairs(env) do
            if type(k) == 'string' and type(v) == 'function' then
                keys[#keys + 1] = k
            end
        end
        table.sort(keys)
        for _, k in ipairs(keys) do
            local fn = env[k]
            if not by_fn[fn] then
                by_index[#by_index + 1] = fn
                by_fn[fn] = #by_index
            end
        end
        return by_fn, by_index
    end
    local first = fresh_vm()
    local index =
        assert(global_functions(first)[first.TGWStrategicAI.SelectWeatherType], 'unindexed weather callback')
    local chance = first.TGWStrategicAI.WEATHER_CHANCE_WINTER_FOG
    -- PG_Load after a tactical battle: fresh script and a replacement state, no InitializeAI.
    local second = fresh_vm()
    local _, registry = global_functions(second)
    local ai = second.TGWStrategicAI
    ai.SelectWeatherType = assert(registry[index], 'saved callback index missing on reload')
    assert(
        ai.SelectWeatherType == second.V2_TEST_SelectWinterWeather
            and ai.SelectWeatherType ~= first.TGWStrategicAI.SelectWeatherType,
        'restored method must come from the second VM'
    )
    ai.WEATHER_CHANCE_WINTER_FOG = chance
    assert(ai:SelectWeatherType(12) == Data.heavy_fog, 'December fog lost on tactical return')

    -- 20x20 midpoint grid across all 12 months (matches D02 verification grid).
    for month = 1, 12 do
        local counts = {
            [Data.blizzard] = 0,
            [Data.heavy_fog] = 0,
            [storms] = 0,
            STRATEGIC_REGION_EFFECT_RAINY_SEASON = 0,
        }
        for i = 0, 19 do
            local r1 = (i + 0.5) / 20
            for j = 0, 19 do
                local r2 = (j + 0.5) / 20
                ai.WeatherStormTotal = 1
                roll_queue = { r1, r2 }
                roll_idx = 0
                local pick = ai:SelectWeatherType(month)
                counts[pick] = assert(counts[pick], 'unexpected weather ' .. tostring(pick)) + 1
            end
        end
        if month == 12 or month == 1 or month == 2 then
            assert(counts[Data.heavy_fog] == 100, 'winter fog should be 100/400 (25%) for month ' .. month)
            assert(counts[Data.blizzard] == 300, 'winter blizzard should be 300/400 (75%) for month ' .. month)
            assert(counts[storms] == 0, 'winter storm must stay 0/400 for month ' .. month)
        elseif month >= 5 and month <= 8 then
            assert(counts.STRATEGIC_REGION_EFFECT_RAINY_SEASON == 400, 'summer rain should remain 400/400')
        else
            assert(counts[Data.heavy_fog] == 90, 'spring/fall fog must stay 90/400 for month ' .. month)
            assert(counts[storms] == 40, 'spring/fall storm must stay 40/400 for month ' .. month)
            assert(counts.STRATEGIC_REGION_EFFECT_RAINY_SEASON == 270, 'spring/fall rain must stay 270/400')
        end
    end

    -- Verify UpdateWeather tutorial suppression and one-turn winter fog removal when real stock is loaded.
    if stock_lua_root then
        ai.HeatMap = { [0] = { RegionID = 14, FrontLine = true } }
        ai.HeatMapSize = 1
        ai.Weather = {}

        ai.TutorialActive = true
        assert(ai:UpdateWeather() == false, 'tutorial must skip UpdateWeather')
        assert(#added == 0, 'tutorial must add no weather effects')

        ai.TutorialActive = false
        current_month = 12
        -- modifier = (0.9 * 0.5) + 0 = 0.45 -> Precipitation = 0.1 * 6 * 0.45 = 0.27;
        -- give 4 frontline regions so floor(4 * 0.27) = 1 weather pick, then roll 0.05 (< 0.25) -> Heavy Fog.
        ai.HeatMap = {
            [0] = { RegionID = 14, FrontLine = true },
            [1] = { RegionID = 19, FrontLine = true },
            [2] = { RegionID = 20, FrontLine = true },
            [3] = { RegionID = 32, FrontLine = true },
        }
        ai.HeatMapSize = 4
        -- Queue: modifier roll 0.9, region pick 0.0 (region 14), winter fog roll 0.05, neighbor cluster rolls 0.99...
        roll_queue = { 0.9, 0.0, 0.05, 0.99, 0.99, 0.99, 0.99, 0.99, 0.99 }
        roll_idx = 0
        assert(ai:UpdateWeather() == true, 'December UpdateWeather applies frontline fog')
        assert(#added == 1, 'expected one frontline winter fog effect')
        assert(added[1].region == 'STRATEGIC_REGION_14', 'expected region 14')
        assert(added[1].effect == Data.heavy_fog, 'expected Heavy Fog on December frontline')

        -- Next turn clears previous turn's winter fog via Remove_Strategic_Region_Effect.
        current_month = 1
        roll_queue = { 0.0, 0.99 }
        roll_idx = 0
        ai:UpdateWeather()
        assert(#removed == 1, 'next turn must clear previous turn winter fog')
        assert(removed[1].region == 'STRATEGIC_REGION_14', 'cleared region 14')
        assert(removed[1].effect == Data.heavy_fog, 'cleared Heavy Fog')
    end
end

run_unit_tests()
run_seasonal_grid_and_wrapper_replay()
print('test_winter_fog: OK')
