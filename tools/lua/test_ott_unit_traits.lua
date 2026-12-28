-- Offline tests for positive-only Over the Top runtime detection, optional unit trait rows,
-- lead 12:43 negative controls, idempotent startup-hook wiring, extra infantry reserve summing,
-- and rollback cleanup against live `V2_AI_UnitTraits` and `V2_AI_Defense`.
local lua_root = (type(arg) == 'table' and type(arg[1]) == 'string' and arg[1] ~= '') and arg[1]
    or 'mod/Data/luaversions/current/lua/'
package.path = lua_root .. '?.lua;tools/lua/?.lua;' .. package.path

local UnitTraitsData = require('V2.Mechanics.unit_traitsData')
local UnitTraits = require('AI.V2_Strategies.V2_AI_UnitTraits')
local Defense = require('AI.V2_Strategies.V2_AI_Defense')
local OTTData = require('V2.Mechanics.ott_unit_traitsData')
local OTT = require('AI.V2_Strategies.V2_AI_OTTUnitTraits')

UnitTraits.set_config(UnitTraitsData)
Defense.set_unit_traits(UnitTraits)
OTT.set_config(OTTData)

local function reset_registry()
    UnitTraits.clear_registered_traits()
    UnitTraits.clear_startup_hooks()
end

local function make_game(default_attr_fn, obj_attr_fn)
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

-- 1. Negative Control #1: engine returning 0, nil, negative, NaN, or throwing an error for
--    unknown attributes/types MUST NEVER trigger a positive OTT detection or registration.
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
            error('unknown object type')
        end,
    }
    for i = 1, #bad_returns do
        reset_registry()
        local game = {
            Get_Default_Attribute_Value = bad_returns[i],
            Get_Object_Attribute_Value = function(_, attr)
                if attr == 'WeaponsCompanyGermanCount' then
                    return 4
                end
                return 0
            end,
        }
        assert(OTT.is_ott_active(game, {}) == false, 'bad probe #' .. i .. ' must be negative')
        local active, count = OTT.register_if_active(UnitTraits, game, {})
        assert(active == false and count == 0, 'bad probe #' .. i .. ' must not register')
        local data = {
            AIPlayer = 'AI',
            PlayerAttributes = { COMPANY_Weapons_German = 'WeaponsCompanyGermanCount' },
            ObjectsToTrack = {},
        }
        assert(UnitTraits.sync_tracked_types(data) == 0, 'no tracked keys added when OTT absent')
        assert(Defense.read_reserves(game, data) == 0, 'no reserve counter added when OTT absent')
    end
end

-- 2. Negative Control #2: unrelated 32/42 pop-cap change without OTT MUST stay negative.
local function test_negative_pop_cap_change()
    reset_registry()
    local game = {
        Get_Default_Attribute_Value = function(_, _, default)
            return default or 0
        end,
        Get_Object_Attribute_Value = function(_, attr)
            if attr == 'StartingHumanPopulation' then
                return 32
            elseif attr == 'StartingAIPopulation' then
                return 42
            end
            return 0
        end,
    }
    assert(OTT.is_ott_active(game, {}) == false, 'unrelated pop-cap change must not detect OTT')
    local active, count = OTT.register_if_active(UnitTraits, game, {})
    assert(active == false and count == 0, 'pop-cap change must not register')
    assert(
        UnitTraits.count_extra_reserves(game, { AIPlayer = 'AI', PlayerAttributes = {} }) == 0,
        'pop-cap change must not add reserve counter'
    )
end

-- 3. Negative Control #3: unknown third-party mod in ModCompanyData MUST NOT detect OTT,
--    MUST NOT error, and extra infantry reserve summing still handles it safely (case-insensitive).
local function test_negative_third_party_mod()
    reset_registry()
    local game = {
        Get_Default_Attribute_Value = function(obj, _, default)
            if obj == 'COMPANY_MYMOD_LANCERS' then
                return 18
            end
            return default or 0
        end,
        Get_Object_Attribute_Value = function(_, attr)
            if attr == 'MyModLancersCount' then
                return 2
            elseif attr == 'MyModTankCount' then
                return 5
            end
            return 0
        end,
    }
    local third_party_mcd = {
        {
            Faction = 'Faction1',
            CompanyName = 'COMPANY_MYMOD_LANCERS',
            Type = 'INFANTRY',
            CountAttribute = 'MyModLancersCount',
        },
    }
    assert(OTT.is_ott_active(game, third_party_mcd) == false, 'third-party mod must not detect OTT')
    local active, count = OTT.register_if_active(UnitTraits, game, third_party_mcd)
    assert(active == false and count == 0, 'third-party mod must not register OTT traits')

    local extra = OTT.count_extra_infantry_reserves(game, {
        AIPlayer = 'AI',
        PlayerAttributes = {
            COMPANY_Infantry_British = 'InfantryCompanyCount',
            company_mymod_lancers = 'MyModLancersCount',
            company_mymod_tank = 'MyModTankCount',
        },
        ObjectsToTrack = {
            COMPANY_Infantry_British = 'INFANTRY',
            COMPANY_MYMOD_LANCERS = 'INFANTRY',
            COMPANY_MYMOD_TANK = 'TANK',
        },
    })
    assert(extra == 2, 'third-party infantry reserve attribute must sum cleanly and skip tanks')
end

-- 4. Positive Control #1: TACTICALPRICE=30 via UnitTraits startup hook (invoked twice as in
--    LoadGameplayData + activate_mode) registers all 4 Weapons Companies, overrides
--    INFANTRY_STORMTROOPER to fire_support/overwatch with storm=false, sums reserves ONCE
--    (even when stock InfantryCompanyCount == 0), and preserves existing ObjectsToTrack values.
local function test_positive_price_hook_and_idempotency()
    reset_registry()
    local game = make_game(function(obj, attr, default)
        if obj == 'COMPANY_Weapons_German' and attr == 'TACTICALPRICE' then
            return 30
        end
        return default or 0
    end, function(_, attr)
        if attr == 'WeaponsCompanyGermanCount' then
            return 3
        end
        return 0
    end)
    assert(UnitTraits.register_startup_hook(OTT.register_if_active) == true, 'startup hook must register')
    assert(UnitTraits.run_startup_hooks(game, {}) == 1, 'first startup hook run must execute')
    assert(UnitTraits.run_startup_hooks(game, {}) == 0, 'second startup hook run must be idempotent no-op')
    local active_again, count_again = OTT.register_if_active(UnitTraits, game, {})
    assert(active_again == true and count_again == 4, 'direct repeat registration must remain idempotent')

    local data = {
        AIPlayer = 'AI',
        PlayerAttributes = {
            COMPANY_Infantry_German = 'InfantryCompanyCount',
            COMPANY_Weapons_German = 'WeaponsCompanyGermanCount',
            COMPANY_Weapons_German_Alias = 'weaponscompanygermancount',
        },
        ObjectsToTrack = {
            COMPANY_Weapons_German = 'INFANTRY_STORMTROOPER',
        },
    }
    local synced = UnitTraits.sync_tracked_types(data)
    assert(synced == 3, 'must add the 3 missing OTT keys without clobbering mixed-case German')
    assert(
        data.ObjectsToTrack.COMPANY_Weapons_German == 'INFANTRY_STORMTROOPER',
        'sync must preserve existing tracked classification'
    )

    local names = {
        'COMPANY_Weapons_German',
        'COMPANY_Weapons_British',
        'COMPANY_Weapons_French',
        'COMPANY_Weapons_American',
    }
    for i = 1, #names do
        local ref = { id = 500 + i, name = names[i] }
        local profile = UnitTraits.get_profile(game, data, ref)
        assert(profile.role == 'infantry', names[i] .. ' role')
        assert(profile.class == 'fire_support', names[i] .. ' class')
        assert(profile.wave_slot == 'overwatch', names[i] .. ' wave_slot')
        assert(profile.tags.overwatch == true, names[i] .. ' overwatch tag')
        assert(profile.tags.storm == false, names[i] .. ' must clear storm')
        assert(profile.tags.morale_hold == false, names[i] .. ' must clear morale_hold')
    end

    assert(
        Defense.read_reserves(game, data) == 3,
        'repeated startup hook + aliased attr must sum extra reserves exactly once when stock==0'
    )
end

-- 5. Positive Control #2: passive stock-loaded ModCompanyData fallback detects OTT even if
--    Get_Default_Attribute_Value is absent on the host table, and rollback clears all state.
local function test_positive_mod_company_fallback_and_rollback()
    reset_registry()
    local ott_mcd = {
        { Faction = 'Faction1', CompanyName = 'COMPANY_Weapons_British', Type = 'INFANTRY_STORMTROOPER' },
    }
    local game = make_game(nil, function(_, attr)
        if attr == 'WeaponsCompanyBritishCount' then
            return 2
        end
        return 0
    end)
    assert(OTT.is_ott_active(game, ott_mcd) == true, 'ModCompanyData fallback must detect OTT')
    local active, count = OTT.register_if_active(UnitTraits, game, ott_mcd)
    assert(active == true and count == 4, 'ModCompanyData fallback must register 4 rows')

    local data = {
        AIPlayer = 'AI',
        PlayerAttributes = { COMPANY_Weapons_British = 'WeaponsCompanyBritishCount' },
        ObjectsToTrack = { COMPANY_Weapons_British = 'INFANTRY_STORMTROOPER' },
    }
    assert(Defense.read_reserves(game, data) == 2, 'fallback registration must sum British extra reserves')

    -- Rollback cleanup must wipe OTT rows and reserve counters so stock+V2 never leaks.
    reset_registry()
    assert(Defense.read_reserves(game, data) == 0, 'rollback must clear OTT reserve counter')
    local reverted = UnitTraits.get_profile(game, data, { id = 601, name = 'COMPANY_Weapons_British' })
    assert(reverted.class == 'assault' and reverted.tags.storm == true, 'rollback must clear OTT custom row')
end

-- 6. Direct extra infantry reserve edge cases: stock returns 0; negative/zero/error/tank skipped.
local function test_extra_reserves_edge_cases()
    local ott_game = {
        Get_Object_Attribute_Value = function(_, attr)
            if attr == 'InfantryCompanyCount' then
                return 10
            elseif attr == 'WeaponsCompanyGermanCount' then
                return 3
            elseif attr == 'WeaponsCompanyBritishCount' then
                return 0
            elseif attr == 'WeaponsCompanyFrenchCount' then
                return -2
            elseif attr == 'WeaponsCompanyAmericanCount' then
                error('unavailable')
            elseif attr == 'HeavyTankCount' then
                return 5
            end
            return 0
        end,
    }
    local ott_data = {
        AIPlayer = 'AI',
        PlayerAttributes = {
            COMPANY_Infantry_German = 'InfantryCompanyCount',
            COMPANY_Weapons_German = 'WeaponsCompanyGermanCount',
            COMPANY_Weapons_British = 'WeaponsCompanyBritishCount',
            COMPANY_Weapons_French = 'WeaponsCompanyFrenchCount',
            COMPANY_Weapons_American = 'WeaponsCompanyAmericanCount',
            COMPANY_Tank_German_A7V = 'HeavyTankCount',
        },
        ObjectsToTrack = {
            COMPANY_Infantry_German = 'INFANTRY',
            COMPANY_Weapons_German = 'INFANTRY_STORMTROOPER',
            COMPANY_Weapons_British = 'INFANTRY_STORMTROOPER',
            COMPANY_Weapons_French = 'INFANTRY_STORMTROOPER',
            COMPANY_Weapons_American = 'INFANTRY_STORMTROOPER',
            COMPANY_TANK_GERMAN_A7V = 'TANK',
        },
    }
    assert(OTT.count_extra_infantry_reserves(ott_game, ott_data) == 3, 'OTT extra reserves must equal 3')
    assert(OTT.count_extra_infantry_reserves(nil, ott_data) == 0, 'nil game must return 0')
    assert(OTT.count_extra_infantry_reserves(ott_game, nil) == 0, 'nil data must return 0')
end

test_negative_probe_returns()
test_negative_pop_cap_change()
test_negative_third_party_mod()
test_positive_price_hook_and_idempotency()
test_positive_mod_company_fallback_and_rollback()
test_extra_reserves_edge_cases()
reset_registry()
print('test_ott_unit_traits: ALL PASS')
