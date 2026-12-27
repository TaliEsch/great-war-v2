-- Offline tests for positive-only Over the Top runtime detection, optional unit trait rows,
-- lead 12:43 negative controls, and extra infantry reserve summing.
-- Compatible with Gemini's `V2_AI_UnitTraits.register_traits` (`V2UnitTraitSpec`) contract.
package.path = 'mod/Data/luaversions/current/lua/?.lua;tools/lua/?.lua;' .. package.path

local OTTData = require('V2.Mechanics.ott_unit_traitsData')
local OTT = require('AI.V2_Strategies.V2_AI_OTTUnitTraits')

OTT.set_config(OTTData)

-- Faithful validator mirroring `V2_AI_UnitTraits.register_traits` (`w/gemini-unit-traits`)
-- so every OTT row is verified against the shared `V2UnitTraitSpec` contract offline.
local VALID_ROLES = { infantry = true, tank = true, artillery = true, support = true }
local VALID_CLASSES = {
    line = true,
    assault = true,
    fire_support = true,
    wire_clear = true,
    sniper = true,
    tank = true,
    artillery = true,
    support = true,
}
local VALID_SLOTS = {
    lead_wire = true,
    lead_assault = true,
    main = true,
    overwatch = true,
    reserve_trench = true,
}

local function make_traits_registry()
    local reg = { entries = {}, calls = 0 }
    function reg.register_traits(entries)
        reg.calls = reg.calls + 1
        assert(type(entries) == 'table', 'entries must be table')
        local added = 0
        for key, spec in pairs(entries) do
            assert(type(key) == 'string' and key ~= '', 'invalid key')
            assert(type(spec) == 'table', 'invalid spec')
            assert(spec.role == nil or VALID_ROLES[spec.role], 'invalid role: ' .. tostring(spec.role))
            assert(spec.class == nil or VALID_CLASSES[spec.class], 'invalid class: ' .. tostring(spec.class))
            assert(
                spec.wave_slot == nil or VALID_SLOTS[spec.wave_slot],
                'invalid wave_slot: ' .. tostring(spec.wave_slot)
            )
            if spec.min_range ~= nil then
                local mr = spec.min_range
                assert(type(mr) == 'number' and mr >= 0 and mr == mr, 'invalid min_range')
            end
            if spec.speed ~= nil then
                local sp = spec.speed
                assert(type(sp) == 'number' and sp > 0 and sp == sp, 'invalid speed')
            end
            if spec.tags ~= nil then
                assert(type(spec.tags) == 'table', 'tags must be table')
                for tk, tv in pairs(spec.tags) do
                    assert(type(tk) == 'string' and type(tv) == 'boolean', 'tags must be string->boolean')
                end
            end
            reg.entries[string.upper(key)] = spec
            added = added + 1
        end
        return added
    end
    return reg
end

-- 1. Lead 12:43 Negative Control #1: engine returning 0, nil, negative, NaN, or throwing an
--    error for unknown attributes/types MUST NEVER trigger a positive OTT detection.
do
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
        local game = { Get_Default_Attribute_Value = bad_returns[i] }
        local reg = make_traits_registry()
        assert(OTT.is_ott_active(game, {}) == false, 'bad probe #' .. i .. ' must be negative')
        local active, count = OTT.register_if_active(reg, game, {})
        assert(active == false and count == 0 and reg.calls == 0 and next(reg.entries) == nil)
    end
end

-- 2. Lead 12:43 Negative Control #2: unrelated 32/42 pop-cap change without OTT (stock
--    ModCompanyData = {}, Get_Default_Attribute_Value returns 0) MUST stay negative.
do
    local game = {
        Get_Default_Attribute_Value = function(_, _, default)
            return default or 0
        end,
        Get_Object_Attribute_Value = function(_, attr)
            if attr == 'StartingHumanPopulation' then
                return 32
            elseif attr == 'StartingAIPopulation' then
                return 42
            elseif attr == 'WeaponsCompanyGermanCount' then
                return 0
            end
            return 0
        end,
    }
    local reg = make_traits_registry()
    assert(OTT.is_ott_active(game, {}) == false, 'unrelated pop-cap change must not detect OTT')
    local active, count = OTT.register_if_active(reg, game, {})
    assert(active == false and count == 0 and reg.calls == 0 and next(reg.entries) == nil)
end

-- 3. Lead 12:43 Negative Control #3: third-party mod with an unknown company in ModCompanyData
--    MUST NOT detect OTT, MUST NOT error, and extra infantry reserve summing still handles it safely.
do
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
    local reg = make_traits_registry()
    assert(OTT.is_ott_active(game, third_party_mcd) == false, 'third-party mod must not detect OTT')
    local active, count = OTT.register_if_active(reg, game, third_party_mcd)
    assert(active == false and count == 0 and reg.calls == 0 and next(reg.entries) == nil)

    local extra = OTT.count_extra_infantry_reserves(game, {
        AIPlayer = 'AI',
        PlayerAttributes = {
            COMPANY_Infantry_British = 'InfantryCompanyCount',
            COMPANY_MYMOD_LANCERS = 'MyModLancersCount',
        },
        ObjectsToTrack = {
            COMPANY_Infantry_British = 'INFANTRY',
            COMPANY_MYMOD_LANCERS = 'INFANTRY',
        },
    })
    assert(extra == 2, 'third-party infantry reserve attribute must sum cleanly')
end

-- 4. Positive Control #1: strictly positive TACTICALPRICE (30) detects OTT and registers all 4
--    Weapons Companies with verified fire-support/overwatch specs and explicit storm=false.
do
    local game = {
        Get_Default_Attribute_Value = function(obj, attr, default)
            if obj == 'COMPANY_Weapons_German' and attr == 'TACTICALPRICE' then
                return 30
            end
            return default or 0
        end,
    }
    local reg = make_traits_registry()
    assert(OTT.is_ott_active(game, {}) == true, 'TACTICALPRICE=30 must detect OTT')
    local active, count = OTT.register_if_active(reg, game, {})
    assert(active == true and count == 4 and reg.calls == 1)

    local expected = {
        COMPANY_WEAPONS_GERMAN = { speed = 155, min_range = 2700, mortar = true },
        COMPANY_WEAPONS_BRITISH = { speed = 165, min_range = 2700, mortar = true },
        COMPANY_WEAPONS_FRENCH = { speed = 170, min_range = nil, mortar = nil },
        COMPANY_WEAPONS_AMERICAN = { speed = 180, min_range = nil, mortar = nil },
    }
    for key, exp in pairs(expected) do
        local row = reg.entries[key]
        assert(row ~= nil, 'missing OTT row: ' .. key)
        assert(row.role == 'infantry' and row.class == 'fire_support' and row.wave_slot == 'overwatch', key)
        assert(row.override_tracked == true, key .. ' must override INFANTRY_STORMTROOPER')
        assert(row.speed == exp.speed and row.min_range == exp.min_range, key .. ' speed/range mismatch')
        assert(row.tags.overwatch == true and row.tags.suppression == true and row.tags.brittle == true, key)
        assert(row.tags.storm == false and row.tags.morale_hold == false, key .. ' must clear storm flags')
        assert(row.tags.mortar_standoff == exp.mortar, key .. ' mortar_standoff mismatch')
    end
end

-- 5. Positive Control #2: passive stock-loaded ModCompanyData fallback detects OTT even if
--    Get_Default_Attribute_Value is absent on the host table.
do
    local ott_mcd = {
        { Faction = 'Faction1', CompanyName = 'COMPANY_Weapons_British', Type = 'INFANTRY_STORMTROOPER' },
    }
    local reg = make_traits_registry()
    assert(OTT.is_ott_active({}, ott_mcd) == true)
    local active, count = OTT.register_if_active(reg, {}, ott_mcd)
    assert(active == true and count == 4)
end

-- 6. Extra infantry reserve summing: stock+V2 returns 0; OTT sums positive WeaponsCompany*Count
--    attributes while ignoring stock InfantryCompanyCount, tanks, artillery, 0, negative, and errors.
do
    local stock_game = {
        Get_Object_Attribute_Value = function(_, attr)
            if attr == 'InfantryCompanyCount' then
                return 12
            end
            return 0
        end,
    }
    local stock_data = {
        AIPlayer = 'AI',
        PlayerAttributes = { COMPANY_Infantry_German = 'InfantryCompanyCount' },
        ObjectsToTrack = { COMPANY_Infantry_German = 'INFANTRY' },
    }
    assert(
        OTT.count_extra_infantry_reserves(stock_game, stock_data) == 0,
        'stock must return 0 extra reserves'
    )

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
            COMPANY_Tank_German_A7V = 'TANK',
        },
    }
    assert(OTT.count_extra_infantry_reserves(ott_game, ott_data) == 3, 'OTT extra reserves must equal 3')
    assert(OTT.count_extra_infantry_reserves(nil, ott_data) == 0)
    assert(OTT.count_extra_infantry_reserves(ott_game, nil) == 0)
end

print('test_ott_unit_traits: ALL PASS')
