-- Over the Top (Workshop 2993435986) compatibility offline test suite:
-- runtime ModCompanyData fallback, weapons-company classification and reserves,
-- startup load-order/presence check, and Bread for Amiens OTT_CAMPAIGN_INTRO support.

local harness, assert_ok = dofile('tools/lua/harness.lua')
local mod_lua = (type(arg[1]) == 'string' and arg[1] ~= '') and arg[1] or 'mod/Data/luaversions/current/lua/'
local load_chunk, fresh_env = harness(type(arg[2]) == 'string' and arg[2]:match('.+') or nil)

local function grab(rel)
    return load_chunk(mod_lua .. rel, fresh_env())
end

local OTTCompat = grab('AI/V2_Strategies/V2_OTT_Compat.lua')
local Defense = grab('AI/V2_Strategies/V2_AI_Defense.lua')
local Bread = grab('V2/Mechanics/bread.lua')
local BreadData = grab('V2/Mechanics/breadData.lua')
local Core, Store, Util = grab('V2/Core.lua'), grab('V2/Store.lua'), grab('V2/Util.lua')

local SAMPLE_OTT_DATA = {
    {
        Faction = 'Faction2',
        CompanyName = 'COMPANY_WEAPONS_GERMAN',
        Type = 'INFANTRY_STORMTROOPER',
        Allocation = 5,
        TargetPriority = 4,
        CountAttribute = 'WeaponsCompanyGermanCount',
    },
    {
        Faction = 'Faction1',
        CompanyName = 'COMPANY_WEAPONS_FRENCH',
        Type = 'INFANTRY_STORMTROOPER',
        Allocation = 5,
        TargetPriority = 4,
        CountAttribute = 'WeaponsCompanyFrenchCount',
    },
}

local function test_mod_company_data_loading()
    local res1, src1 = OTTCompat.load_mod_companies(SAMPLE_OTT_DATA, function()
        error('should not call fallback when stock path already returned entries')
    end)
    assert_ok(src1 == 'stock_path', 'stock path source')
    assert_ok(res1 == SAMPLE_OTT_DATA, 'stock path preserved')

    local res2, src2 = OTTCompat.load_mod_companies({}, function()
        return true, SAMPLE_OTT_DATA
    end)
    assert_ok(src2 == 'ott_fallback', 'empty stock table falls back to AI.ModCompanyData')
    assert_ok(res2 == SAMPLE_OTT_DATA, 'fallback data returned')

    local _, src3 = OTTCompat.load_mod_companies({}, function()
        return false, 'not found'
    end)
    assert_ok(src3 == 'missing', 'missing ModCompanyData reported')
end

local function test_company_classification_and_reserves()
    Defense.ott_compat = OTTCompat
    local game = {
        Get_Object_Type_Name = function(ref)
            return ref.name
        end,
        Get_Object_Attribute_Value = function(_, attr)
            local attrs = {
                InfantryCompanyCount = 0,
                WeaponsCompanyGermanCount = 3,
            }
            return attrs[attr]
        end,
    }
    local data = {
        AIPlayer = 'ai',
        ObjectsToTrack = {
            COMPANY_WEAPONS_GERMAN = 'INFANTRY_STORMTROOPER',
        },
        PlayerAttributes = {
            INFANTRY = 'InfantryCompanyCount',
            COMPANY_WEAPONS_GERMAN = 'WeaponsCompanyGermanCount',
        },
    }

    local r1, k1 = Defense.classify_company_role(game, data, { name = 'COMPANY_WEAPONS_GERMAN' })
    assert_ok(r1 == 'infantry' and k1 == true, 'tracked weapons company classified')

    local r2, k2 = Defense.classify_company_role(game, {}, { name = 'COMPANY_Weapons_British' })
    assert_ok(r2 == 'infantry' and k2 == true, 'fallback weapons company classified without ObjectsToTrack')

    local r3, k3 = Defense.classify_company_role(game, {}, { name = 'COMPANY_Infantry_British_Raider' })
    assert_ok(r3 == 'infantry' and k3 == true, 'raider classified')

    local r4, k4 = Defense.classify_company_role(game, {}, { name = 'COMPANY_Infantry_German_Grenadier' })
    assert_ok(r4 == 'infantry' and k4 == true, 'grenadier classified')

    local r5, k5 = Defense.classify_company_role(game, {}, { name = 'COMPANY_MYSTERY_THING' })
    assert_ok(r5 == 'infantry' and k5 == false, 'unknown company still flagged unknown')

    assert_ok(Defense.read_reserves(game, data) == 3, 'weapons reserves counted when InfantryCompanyCount is 0')

    game.Get_Object_Attribute_Value = function(_, attr)
        if attr == 'InfantryCompanyCount' then
            return 5
        end
        if attr == 'WeaponsCompanyGermanCount' then
            return 3
        end
        return 0
    end
    assert_ok(
        Defense.read_reserves(game, data) == 5,
        'does not double-count when InfantryCompanyCount >= weapons'
    )
end

local function test_startup_order_check()
    local function fake_game(h_pop, a_pop)
        return {
            Get_Object_Attribute_Value = function(_, attr)
                if attr == 'StartingHumanPopulation' then
                    return h_pop
                end
                if attr == 'StartingAIPopulation' then
                    return a_pop
                end
                return nil
            end,
        }
    end

    local ok1, msg1 = OTTCompat.check_startup('tactical', fake_game(32, 42), 'ai', 'hu', 'ott_fallback', 42)
    assert_ok(
        ok1 == true and msg1:find('V2-OTT ok [tactical]', 1, true) ~= nil,
        'ok when OTT present with 32/42 pop'
    )

    local ok2, msg2 = OTTCompat.check_startup('tactical', fake_game(30, 30), 'ai', 'hu', 'missing', 42)
    assert_ok(ok2 == false and msg2:find('not detected', 1, true) ~= nil, 'warns when OTT missing')

    local ok3, msg3 = OTTCompat.check_startup('strategic', fake_game(32, 30), 'ai', nil, 'strategic', 42)
    assert_ok(
        ok3 == false and msg3:find('unexpected OTT ai_pop', 1, true) ~= nil,
        'warns when ai_pop differs from expected 42'
    )

    local ok4, msg4 = OTTCompat.check_startup('strategic', fake_game(32, 42), 'ai', nil, 'strategic', nil)
    assert_ok(
        ok4 == true and msg4:find('V2-OTT ok [strategic]', 1, true) ~= nil,
        'ok when expected_ai_pop is nil'
    )
end

local function run_bread_opening(intro_name)
    local ignore = function() end
    local cfg = {
        schema = 3,
        log_prefix = 'V2 ott-bread ',
        enabled = true,
        effects = false,
        receipt = false,
        max_active = 2,
        max_round = 100,
    }
    local rt = {
        config = cfg,
        core = Core,
        store = Store,
        util = Util,
        log = { result = ignore, candidate = ignore, ignored = ignore, event = ignore },
        modules = { { rule = Bread, data = BreadData } },
    }
    local root = Store.start(rt, BreadData.round, nil, false)
    for _, ev in ipairs({
        { kind = 'bind', round = BreadData.round, seat = 11 },
        { kind = 'shown', round = BreadData.round, object_type = intro_name },
        { kind = 'closed', round = BreadData.round, object_type = intro_name },
        { kind = 'shown', round = BreadData.round, object_type = BreadData.reports[2] },
        { kind = 'closed', round = BreadData.round, object_type = BreadData.reports[2] },
        {
            kind = 'ready',
            round = BreadData.round,
            opening = BreadData.opening,
            year = BreadData.year,
            month = BreadData.month,
            gold = BreadData.gold,
            supply = BreadData.supply,
        },
    }) do
        Core.dispatch(rt, root, ev)
    end
    return root.slots.bread.data
end

local function test_bread_accepts_stock_and_ott_intro()
    local st_stock = run_bread_opening('EVENT_CAMPAIGN_INTRO_F1_1916')
    assert_ok(st_stock.phase == 5 and st_stock.request == 'EVENT_V2_AMIENS_BREAD', 'bread accepts stock intro')

    local st_ott = run_bread_opening('OTT_CAMPAIGN_INTRO')
    assert_ok(
        st_ott.phase == 5 and st_ott.request == 'EVENT_V2_AMIENS_BREAD',
        'bread accepts OTT_CAMPAIGN_INTRO'
    )

    local st_bad = run_bread_opening('EVENT_UNKNOWN_INTRO')
    assert_ok(st_bad.phase == 5 and st_bad.request == nil, 'bread rejects unrelated intro')
end

test_mod_company_data_loading()
test_company_classification_and_reserves()
test_startup_order_check()
test_bread_accepts_stock_and_ott_intro()
print('test_ott_compat: OK')
