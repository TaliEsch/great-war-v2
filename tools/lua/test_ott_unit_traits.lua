-- Offline tests for positive-only Over the Top runtime detection, optional unit trait rows,
-- lead 12:43 negative controls, realistic stock per-company PlayerAttributes non-double-counting,
-- keyed reserve-counter idempotency, and `V2_BestAI_Tactical.lua` host integration (startup,
-- mid-battle save hydration, and rollback). Supports `player_front.replay` `front` args.
local function cli_arg(index)
    return type(arg) == 'table' and type(arg[index]) == 'string' and arg[index] or ''
end

local mod_lua = cli_arg(1) ~= '' and cli_arg(1) or 'mod/Data/luaversions/current/lua/'
local is_front_mode = cli_arg(3) == 'front'
local Mocks = dofile('tools/lua/engine_mocks.lua')
local fixture, confirm = dofile('tools/lua/harness.lua')
local load_mod, make_env = fixture(cli_arg(2):match('.+'))

local function load_mod_lua(rel_path, env)
    return load_mod(mod_lua .. rel_path, env or make_env())
end

local OTTData = load_mod_lua('V2/Mechanics/ott_unit_traitsData.lua')
local OTT = load_mod_lua('AI/V2_Strategies/V2_AI_OTTUnitTraits.lua')
local UnitTraitsData = load_mod_lua('V2/Mechanics/unit_traitsData.lua')
local UnitTraits = load_mod_lua('AI/V2_Strategies/V2_AI_UnitTraits.lua')
local Defense = load_mod_lua('AI/V2_Strategies/V2_AI_Defense.lua')

OTT.set_config(OTTData)
UnitTraits.set_config(UnitTraitsData)
Defense.set_unit_traits(UnitTraits)

local function reset_registry()
    UnitTraits.clear_registered_traits()
    UnitTraits.clear_startup_hooks()
    OTT.set_config(OTTData)
end

local function make_probe_game(default_attr_fn, obj_attr_fn)
    return {
        Get_Default_Attribute_Value = default_attr_fn,
        Get_Object_Attribute_Value = obj_attr_fn,
        Get_Object_ID = function(o)
            return o.id
        end,
        Get_Object_Type_Name = function(o)
            return o.name
        end,
        Is_Object_In_State = function()
            return false
        end,
    }
end

-- Realistic stock `TGWAI.lua` `AIData.PlayerAttributes` fixture: every stock infantry company
-- maps to its per-company count register, which the engine already aggregates into
-- `InfantryCompanyCount` (read directly by `V2_AI_Defense.read_reserves`).
local function make_stock_player_attrs(extra_attrs)
    local attrs = {
        COMPANY_Infantry_German = 'InfantryCompanyGermanCount',
        COMPANY_Infantry_German_Elite = 'EliteCompanyGermanCount',
        COMPANY_Infantry_German_Stormtrooper = 'InfantryCompanyStormtrooperCount',
        COMPANY_Infantry_British = 'InfantryCompanyBritishCount',
        COMPANY_Tank_German_A7V = 'HeavyTankCount',
    }
    if type(extra_attrs) == 'table' then
        for k, v in pairs(extra_attrs) do
            attrs[k] = v
        end
    end
    return attrs
end

-- 0. Unconfigured `DEFAULT_CFG` must stay empty and fail closed when `set_config` was not called.
local function test_unconfigured_defaults_fail_closed()
    reset_registry()
    OTT.set_config(nil)
    local game = make_probe_game(function()
        return 30
    end, function()
        return 4
    end)
    local ott_mcd = { { CompanyName = 'COMPANY_Weapons_German', Type = 'INFANTRY_STORMTROOPER' } }
    confirm(OTT.is_ott_active(game, ott_mcd) == false, 'empty DEFAULT_CFG must not detect OTT')
    local active, count = OTT.register_if_active(UnitTraits, game, ott_mcd)
    confirm(active == false and count == 0, 'empty DEFAULT_CFG must register zero rows')
    confirm(OTT.count_extra_infantry_reserves(game, {
        AIPlayer = 'AI',
        PlayerAttributes = { COMPANY_Weapons_German = 'WeaponsCompanyGermanCount' },
    }) == 0, 'empty DEFAULT_CFG must count zero extra reserves')
    OTT.set_config(OTTData)
end

-- 1. Negative Control #1: 0, nil, negative, NaN, +inf, or thrown errors MUST NEVER detect OTT.
local function test_negative_probe_returns()
    local bad_returns = {
        function()
            return 0
        end,
        function()
            return nil
        end,
        function()
            return -30
        end,
        function()
            return 0 / 0
        end,
        function()
            return math.huge
        end,
        function()
            error('unknown object type')
        end,
    }
    for i = 1, #bad_returns do
        reset_registry()
        local game = make_probe_game(bad_returns[i], function(_, attr)
            if attr == 'InfantryCompanyCount' then
                return 8
            elseif attr == 'InfantryCompanyGermanCount' then
                return 8
            elseif attr == 'WeaponsCompanyGermanCount' then
                return 4
            end
            return 0
        end)
        confirm(OTT.is_ott_active(game, {}) == false, 'bad probe #' .. i .. ' must be negative')
        local active, count = OTT.register_if_active(UnitTraits, game, {})
        confirm(active == false and count == 0, 'bad probe #' .. i .. ' must not register')
        local data = {
            AIPlayer = 'AI',
            PlayerAttributes = make_stock_player_attrs({
                COMPANY_Weapons_German = 'WeaponsCompanyGermanCount',
            }),
            ObjectsToTrack = {},
        }
        confirm(UnitTraits.sync_tracked_types(data) == 0, 'no tracked keys added when OTT absent')
        confirm(
            Defense.read_reserves(game, data) == 8,
            'only stock InfantryCompanyCount counted when OTT absent'
        )
    end
end

-- 2. Negative Control #2: unrelated 32/42 pop-cap change without OTT MUST stay negative.
local function test_negative_pop_cap_change()
    reset_registry()
    local game = make_probe_game(function(_, _, default)
        return default or 0
    end, function(_, attr)
        if attr == 'StartingHumanPopulation' then
            return 32
        elseif attr == 'StartingAIPopulation' then
            return 42
        end
        return 0
    end)
    confirm(OTT.is_ott_active(game, {}) == false, 'unrelated pop-cap change must not detect OTT')
    local active, count = OTT.register_if_active(UnitTraits, game, {})
    confirm(active == false and count == 0, 'pop-cap change must not register')
    confirm(
        UnitTraits.count_extra_reserves(game, { AIPlayer = 'AI', PlayerAttributes = make_stock_player_attrs() })
            == 0,
        'pop-cap change must not add reserve counter'
    )
end

-- 3. Negative Control #3: unknown third-party mod in ModCompanyData MUST NOT detect OTT,
--    and OTT's scoped reserve counter must NOT sum non-OTT or untracked entries.
local function test_negative_third_party_mod()
    reset_registry()
    local game = make_probe_game(function(obj, _, default)
        if obj == 'COMPANY_MYMOD_LANCERS' then
            return 18
        end
        return default or 0
    end, function(_, attr)
        if attr == 'MyModLancersCount' then
            return 2
        elseif attr == 'UntrackedBalloonCount' then
            return 7
        end
        return 0
    end)
    local third_party_mcd = {
        {
            Faction = 'Faction1',
            CompanyName = 'COMPANY_MYMOD_LANCERS',
            Type = 'INFANTRY',
            CountAttribute = 'MyModLancersCount',
        },
    }
    confirm(OTT.is_ott_active(game, third_party_mcd) == false, 'third-party mod must not detect OTT')
    local active, count = OTT.register_if_active(UnitTraits, game, third_party_mcd)
    confirm(active == false and count == 0, 'third-party mod must not register OTT traits')
    local extra = OTT.count_extra_infantry_reserves(game, {
        AIPlayer = 'AI',
        PlayerAttributes = make_stock_player_attrs({
            COMPANY_MYMOD_LANCERS = 'MyModLancersCount',
            COMPANY_UNTRACKED_BALLOON = 'UntrackedBalloonCount',
        }),
        ObjectsToTrack = {
            COMPANY_MYMOD_LANCERS = 'INFANTRY',
        },
    })
    confirm(extra == 0, 'OTT reserve counter must ignore non-OTT third-party and untracked entries')
end

-- 4. Positive Control #1: realistic stock per-company PlayerAttributes MUST NOT double-count
--    stock infantry; keyed reserve counter replaces idempotently even across non-caching reloads.
local function test_positive_stock_non_double_count_and_keyed_reload()
    reset_registry()
    local game = make_probe_game(function(obj, attr, default)
        if obj == 'COMPANY_Weapons_German' and attr == 'TACTICALPRICE' then
            return 30
        end
        return default or 0
    end, function(_, attr)
        local vals = {
            InfantryCompanyCount = 12,
            InfantryCompanyGermanCount = 8,
            EliteCompanyGermanCount = 2,
            InfantryCompanyStormtrooperCount = 2,
            WeaponsCompanyGermanCount = 3,
            WeaponsCompanyBritishCount = 0,
            WeaponsCompanyFrenchCount = -2,
            WeaponsCompanyAmericanCount = math.huge,
            HeavyTankCount = 5,
            UntrackedNonInfantryCount = 9,
        }
        return vals[attr] or 0
    end)

    confirm(UnitTraits.register_startup_hook(OTT.register_if_active) == true, 'startup hook must register')
    confirm(UnitTraits.run_startup_hooks(game, {}) == 1, 'first startup hook run must execute')
    confirm(UnitTraits.run_startup_hooks(game, {}) == 0, 'second startup hook run must be idempotent no-op')

    -- Simulate build 17044257 non-caching require reload creating a brand-new function closure:
    local OTT_reloaded = load_mod(mod_lua .. 'AI/V2_Strategies/V2_AI_OTTUnitTraits.lua', make_env())
    OTT_reloaded.set_config(OTTData)
    local active_reload, count_reload = OTT_reloaded.register_if_active(UnitTraits, game, {})
    confirm(active_reload == true and count_reload == 4, 'reloaded module must register 4 rows')

    local data = {
        AIPlayer = 'AI',
        PlayerAttributes = make_stock_player_attrs({
            COMPANY_Weapons_German = 'WeaponsCompanyGermanCount',
            COMPANY_Weapons_British = 'WeaponsCompanyBritishCount',
            COMPANY_Weapons_French = 'WeaponsCompanyFrenchCount',
            COMPANY_Weapons_American = 'WeaponsCompanyAmericanCount',
            COMPANY_Untracked_Prop = 'UntrackedNonInfantryCount',
        }),
        ObjectsToTrack = {
            COMPANY_Infantry_German = 'INFANTRY',
            COMPANY_Infantry_German_Elite = 'INFANTRY',
            COMPANY_Infantry_German_Stormtrooper = 'INFANTRY_STORMTROOPER',
            COMPANY_Weapons_German = 'INFANTRY_STORMTROOPER',
            COMPANY_TANK_GERMAN_A7V = 'TANK',
        },
    }
    confirm(UnitTraits.sync_tracked_types(data) == 3, 'sync adds 3 missing OTT keys without clobbering German')
    confirm(
        data.ObjectsToTrack.COMPANY_Weapons_German == 'INFANTRY_STORMTROOPER',
        'sync must preserve existing tracked classification'
    )
    confirm(
        Defense.read_reserves(game, data) == 15,
        'Defense.read_reserves must equal 12 stock + 3 OTT = 15 (no stock double-count, no +inf, no duplicate closure)'
    )

    -- Even when stock InfantryCompanyCount == 0, OTT reserves still report 3.
    local zero_stock_game = make_probe_game(nil, function(_, attr)
        if attr == 'WeaponsCompanyGermanCount' then
            return 3
        end
        return 0
    end)
    confirm(
        Defense.read_reserves(zero_stock_game, data) == 3,
        'OTT extra reserves must still sum when stock InfantryCompanyCount == 0'
    )

    -- Attribute deduplication + non-infantry tracked rejection on an OTT key:
    local dedup_data = {
        AIPlayer = 'AI',
        PlayerAttributes = {
            COMPANY_Weapons_German = 'WeaponsCompanyGermanCount',
            COMPANY_Weapons_British = 'weaponscompanygermancount',
            COMPANY_Weapons_French = 'InfantryCompanyCount',
            COMPANY_Weapons_American = 'WeaponsCompanyAmericanCount',
        },
        ObjectsToTrack = {
            COMPANY_WEAPONS_AMERICAN = 'TANK',
        },
    }
    local dedup_game = make_probe_game(nil, function(_, attr)
        if attr == 'WeaponsCompanyGermanCount' or attr == 'weaponscompanygermancount' then
            return 3
        elseif attr == 'InfantryCompanyCount' then
            return 10
        elseif attr == 'WeaponsCompanyAmericanCount' then
            return 4
        end
        return 0
    end)
    confirm(
        OTT.count_extra_infantry_reserves(dedup_game, dedup_data) == 3,
        'must deduplicate aliased OTT attrs, skip InfantryCompanyCount, and reject non-infantry tracked kind'
    )
    confirm(OTT.count_extra_infantry_reserves(nil, data) == 0, 'nil game returns 0')
    confirm(OTT.count_extra_infantry_reserves(game, nil) == 0, 'nil data returns 0')
end

-- 5. Positive Control #2: ModCompanyData fallback when Get_Default_Attribute_Value is absent.
local function test_positive_mod_company_fallback()
    reset_registry()
    local ott_mcd = {
        { Faction = 'Faction1', CompanyName = 'COMPANY_Weapons_British', Type = 'INFANTRY_STORMTROOPER' },
    }
    local game = make_probe_game(nil, function(_, attr)
        if attr == 'WeaponsCompanyBritishCount' then
            return 2
        end
        return 0
    end)
    confirm(OTT.is_ott_active(game, ott_mcd) == true, 'ModCompanyData fallback must detect OTT')
    local active, count = OTT.register_if_active(UnitTraits, game, ott_mcd)
    confirm(active == true and count == 4, 'ModCompanyData fallback must register 4 rows')
    local data = {
        AIPlayer = 'AI',
        PlayerAttributes = make_stock_player_attrs({
            COMPANY_Weapons_British = 'WeaponsCompanyBritishCount',
        }),
        ObjectsToTrack = { COMPANY_Weapons_British = 'INFANTRY_STORMTROOPER' },
    }
    confirm(Defense.read_reserves(game, data) == 2, 'fallback registration sums British OTT reserves')
end

-- Helper booting real `AI/V2_BestAI_Tactical.lua` via `harness.lua` + `engine_mocks.lua`.
local function boot_tactical_host(ott_enabled)
    local ai_hq = { id = 2400, owner = 1, kind = 'HQ_TRENCH_GERMAN', x = 0, y = -2000 }
    local en_hq = { id = 2449, owner = 2, kind = 'HQ_TRENCH_ALLIED', x = 0, y = 9000, revealed = true }
    local world = Mocks.new_tactical_world({
        offensive = false,
        supply = 400,
        hq = ai_hq,
        enemy_hq = en_hq,
    })
    world.add_object(ai_hq)
    world.add_object(en_hq, 'enemy')
    world.data.ObjectsToTrack = {
        COMPANY_Infantry_German = 'INFANTRY',
        COMPANY_Weapons_German = 'INFANTRY_STORMTROOPER',
    }
    world.data.PlayerAttributes = make_stock_player_attrs({
        COMPANY_Weapons_German = 'WeaponsCompanyGermanCount',
    })
    local attr_vals = {
        InfantryCompanyCount = 10,
        InfantryCompanyGermanCount = 7,
        EliteCompanyGermanCount = 3,
        WeaponsCompanyGermanCount = 3,
    }
    world.game.Get_Object_Attribute_Value = function(_, attr)
        return attr_vals[attr] or 0
    end
    world.game.Get_Default_Attribute_Value = function(obj, attr, default)
        if ott_enabled and obj == 'COMPANY_Weapons_German' and attr == 'TACTICALPRICE' then
            return 30
        end
        return default or 0
    end
    local env = make_env()
    local function require_mod(mod_name)
        return load_mod_lua(string.gsub(mod_name, '%.', '/') .. '.lua', env)
    end
    Mocks.bind_tactical_env(env, world, require_mod)
    load_mod_lua('AI/V2_BestAI_Tactical.lua', env)
    ---@type table?
    local captured = nil
    confirm(env.V2_RegisterUnitTraitsHook(function(traits)
        captured = traits
    end) == true, 'observer hook must register on real tactical host')
    return env, world, function()
        return captured
    end
end

-- 6. Real `V2_BestAI_Tactical.lua` host integration: OTT-absent, OTT-active, mid-battle reload
--    hydration (without calling LoadGameplayData/activate_mode), and rollback cleanup.
local function test_tactical_host_ott_lifecycle()
    -- 6a. OTT-absent boot: zero OTT traits or reserve counters registered.
    do
        local env, world, get_traits = boot_tactical_host(false)
        env.LoadGameplayData('AI_DATA')
        env.InitializeAI()
        env.OffenseManager:Init(world.ai_player, world.data)
        local traits = get_traits()
        confirm(type(traits) == 'table', 'traits captured on OTT-absent host')
        if type(traits) == 'table' then
            confirm(
                traits.count_extra_reserves(world.game, world.data) == 0,
                'OTT-absent extra reserves must be 0'
            )
            local prof =
                traits.get_profile(world.game, world.data, { id = 701, kind = 'COMPANY_Weapons_German' })
            confirm(
                prof.class == 'assault' and prof.tags.storm == true,
                'OTT-absent keeps tracked stormtrooper class'
            )
        end
        confirm(
            world.data.ObjectsToTrack.COMPANY_WEAPONS_BRITISH == nil,
            'OTT-absent adds zero tracked OTT keys'
        )
    end

    -- 6b. OTT-active fresh boot + rollback cleanup.
    local saved_root
    do
        local env, world, get_traits = boot_tactical_host(true)
        env.LoadGameplayData('AI_DATA')
        env.InitializeAI()
        env.OffenseManager:Init(world.ai_player, world.data)
        local traits = get_traits()
        confirm(type(traits) == 'table', 'traits captured on OTT-active host')
        if type(traits) == 'table' then
            confirm(
                traits.count_extra_reserves(world.game, world.data) == 3,
                'OTT-active host must count only OTT Weapons reserves (3), never double-counting stock infantry'
            )
            local prof =
                traits.get_profile(world.game, world.data, { id = 702, kind = 'COMPANY_Weapons_German' })
            confirm(
                prof.class == 'fire_support'
                    and prof.wave_slot == 'overwatch'
                    and prof.tags.overwatch == true
                    and prof.tags.storm == false
                    and prof.tags.morale_hold == false,
                'OTT-active host must override INFANTRY_STORMTROOPER to fire_support/overwatch'
            )
        end
        confirm(
            world.data.ObjectsToTrack.COMPANY_WEAPONS_BRITISH == 'INFANTRY',
            'OTT-active syncs missing OTT keys'
        )
        saved_root = env.V2_BestAI_StoreRoot()

        -- Rollback must wipe OTT custom rows, reserve counters, and startup hooks cleanly.
        env.V2_BestAI_Rollback()
        confirm(env.V2_BestAI_State.disabled == true, 'rollback marks state disabled')
        if type(traits) == 'table' then
            confirm(
                traits.count_extra_reserves(world.game, world.data) == 0,
                'rollback clears OTT reserve counter'
            )
            local rev =
                traits.get_profile(world.game, world.data, { id = 703, kind = 'COMPANY_Weapons_German' })
            confirm(rev.class == 'assault' and rev.tags.storm == true, 'rollback clears OTT custom traits')
            confirm(traits.run_startup_hooks(world.game, nil) == 0, 'rollback clears startup hooks')
        end
    end

    -- 6c. Mid-battle reload hydration in a fresh VM: `SaveLoad.lua` replaces `V2_BestAI_State`
    --     WITHOUT invoking `LoadGameplayData` or `activate_mode`; `ensure_state()` must re-run
    --     `sync_unit_traits_runtime()` so OTT traits and extra reserves survive mid-battle reload.
    do
        local env, world, get_traits = boot_tactical_host(true)
        env.V2_BestAI_State = {
            disabled = false,
            fog_honest = true,
            mode = 'defend',
            root = saved_root,
        }
        world.data.GamePhase = 'GAME_PHASE_TACTICAL_BATTLE'
        env.V2_BestAI_DefenseTick()
        local traits = get_traits()
        confirm(type(traits) == 'table', 'mid-battle reload hydration must invoke startup hooks')
        if type(traits) == 'table' then
            confirm(
                traits.count_extra_reserves(world.game, world.data) == 3,
                'mid-battle reload must restore OTT reserve counting'
            )
            local prof =
                traits.get_profile(world.game, world.data, { id = 704, kind = 'COMPANY_Weapons_German' })
            confirm(
                prof.class == 'fire_support' and prof.wave_slot == 'overwatch' and prof.tags.storm == false,
                'mid-battle reload must restore OTT fire-support/overwatch trait overrides'
            )
        end
        confirm(
            world.data.ObjectsToTrack.COMPANY_WEAPONS_FRENCH == 'INFANTRY',
            'mid-battle reload syncs OTT keys'
        )
        if is_front_mode then
            confirm(env.V2_BestAI_State.fog_honest == true, 'front replay stays fog-honest')
        end
    end
end

test_unconfigured_defaults_fail_closed()
test_negative_probe_returns()
test_negative_pop_cap_change()
test_negative_third_party_mod()
test_positive_stock_non_double_count_and_keyed_reload()
test_positive_mod_company_fallback()
test_tactical_host_ott_lifecycle()
reset_registry()
print('test_ott_unit_traits: ALL PASS')
