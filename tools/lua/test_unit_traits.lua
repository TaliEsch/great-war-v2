-- Offline tests for runtime unit capability introspection, stock traits, modder registry,
-- and V2_BestAI_Tactical integration (also supports `front` replay args from player_front.py).
local fixture, confirm = dofile('tools/lua/harness.lua')
local Mocks = dofile('tools/lua/engine_mocks.lua')
local mod_lua = (type(arg) == 'table' and type(arg[1]) == 'string' and arg[1] ~= '') and arg[1]
    or 'mod/Data/luaversions/current/lua/'
local load_mod, make_env = fixture((type(arg) == 'table' and arg[2] or ''):match('.+'))
local is_front_mode = (type(arg) == 'table' and arg[3] == 'front')

local UnitTraitsData = load_mod(mod_lua .. 'V2/Mechanics/unit_traitsData.lua', make_env())
local UnitTraits = load_mod(mod_lua .. 'AI/V2_Strategies/V2_AI_UnitTraits.lua', make_env())
local Defense = load_mod(mod_lua .. 'AI/V2_Strategies/V2_AI_Defense.lua', make_env())
local Attack = load_mod(mod_lua .. 'AI/V2_Strategies/V2_AI_Attack.lua', make_env())

UnitTraits.set_config(UnitTraitsData)
Defense.set_unit_traits(UnitTraits)
Attack.set_unit_traits(UnitTraits)

local function make_ref(id, name, states, x, y, trench)
    return {
        id = id,
        name = name,
        states = states or {},
        x = x or 0,
        y = y or 0,
        trench = trench,
    }
end

local function make_game(player_states)
    local pstates = player_states or {}
    return {
        Is_Object_Valid = function(o)
            return o ~= nil
        end,
        Get_Object_ID = function(o)
            return o.id
        end,
        Get_Object_Type_Name = function(o)
            return o.name
        end,
        Get_Object_X = function(o)
            return o.x
        end,
        Get_Object_Y = function(o)
            return o.y
        end,
        Is_Object_In_State = function(o, st)
            if o == 'AI_PLAYER' then
                return pstates[st] == true
            end
            return type(o) == 'table' and type(o.states) == 'table' and o.states[st] == true
        end,
        Get_Trench_Occupied_By_Company = function(o)
            return type(o) == 'table' and o.trench or nil
        end,
    }
end

local function test_non_infantry_slot_safety()
    local g = make_game()
    local non_inf = {
        make_ref(1, 'COMPANY_Tank_British_M4', { SpecialUnit = true, AR_TYPE_TANK_HEAVY = true }),
        make_ref(2, 'COMPANY_Tank_German_FlakpanzerA7V', { SpecialUnit = true, AR_TYPE_TANK_SPECIAL = true }),
        make_ref(3, 'COMPANY_ARTY_British_BL60', { SpecialUnit = true, AR_TYPE_ARTILLERY_HEAVY = true }),
        make_ref(4, 'COMPANY_ARTY_Allied_Siege_Artillery', { SpecialUnit = true }),
        make_ref(5, 'COMPANY_ARTY_CP_Siege_Artillery', { SpecialUnit = true }),
        make_ref(6, 'COMPANY_Aircraft_British_Bomber_Mission', { SpecialUnit = true, AirPatrolCompany = true }),
        make_ref(7, 'COMPANY_Aircraft_German_Recon_Mission', { SpecialUnit = true, ScoreTrackAircraft = true }),
        make_ref(8, 'COMPANY_MyMod_Custom_Tank', { SpecialUnit = true }),
    }
    for i = 1, #non_inf do
        local p = UnitTraits.get_profile(g, {}, non_inf[i])
        confirm(p.role ~= 'infantry', 'Non-infantry landed in infantry: ' .. non_inf[i].name)
        confirm(p.wave_slot ~= 'lead_assault' and p.wave_slot ~= 'lead_wire', 'Non-infantry got infantry slot')
        confirm(p.tags.storm ~= true and p.tags.wire_cutter ~= true, 'Non-infantry got infantry tag')
    end
    local flak = UnitTraits.get_profile(g, {}, non_inf[2])
    confirm(flak.role == 'tank' and flak.wave_slot == 'overwatch' and flak.tags.flak_aa == true)
    confirm(flak.tags.wire_crusher == false and flak.tags.armor_aura == false)
end

-- 2. All 7 Elite Snipers recognize AR_TYPE_ELITE_INFANTRY (including German_Elite & Jaeger_Elite
--    which lack Veteran) and activate overwatch ONLY when SniperAbilityActive or player AllowSniper is live.
local function test_elite_sniper_states()
    local elites = {
        'COMPANY_Infantry_British_Elite',
        'COMPANY_Infantry_German_Elite',
        'COMPANY_Infantry_French_Elite',
        'COMPANY_Infantry_American_Elite',
        'COMPANY_Infantry_Legion_Elite',
        'COMPANY_Infantry_Colonial_Elite',
        'COMPANY_Infantry_Jaeger_Elite',
    }
    local g_off = make_game({ AllowSniper = false })
    local g_on = make_game({ AllowSniper = true })
    for i = 1, #elites do
        local r = make_ref(100 + i, elites[i], { AR_TYPE_ELITE_INFANTRY = true })
        local p = UnitTraits.get_profile(g_off, { AIPlayer = 'AI_PLAYER' }, r)
        confirm(p.role == 'infantry' and p.tags.sniper_capable == true, elites[i])
        confirm(UnitTraits.is_sniper_active(g_off, { AIPlayer = 'AI_PLAYER' }, r, p) == false)
        confirm(UnitTraits.is_sniper_active(g_on, { AIPlayer = 'AI_PLAYER' }, r, p) == true)
    end
    local r_direct =
        make_ref(120, 'COMPANY_Mod_Marksman', { AR_TYPE_INFANTRY = true, SniperAbilityActive = true })
    confirm(UnitTraits.is_sniper_active(g_off, { AIPlayer = 'AI_PLAYER' }, r_direct) == true)
end

-- 3. Modder registration API + unknown third-party modded unit defaults safely with 0 errors.
local function test_modder_registration_api()
    UnitTraits.clear_registered_traits()
    local g = make_game()
    local unknown = make_ref(200, 'COMPANY_Unknown_ThirdParty_Unit', {})
    local pu = UnitTraits.get_profile(g, {}, unknown)
    confirm(pu.role == 'infantry' and pu.known == false and pu.wave_slot == 'main')

    local added = UnitTraits.register_traits({
        COMPANY_Custom_Weapons = {
            role = 'infantry',
            class = 'fire_support',
            wave_slot = 'overwatch',
            min_range = 2700,
            speed = 155,
            tags = { overwatch = true, suppression = true },
            override_tracked = true,
        },
        COMPANY_Bad_Spec = { role = 'invalid_role' },
        COMPANY_Bad_Speed = { speed = -10 },
    })
    confirm(added == 1, 'Only valid spec must register')
    local wep = make_ref(201, 'COMPANY_Custom_Weapons', { AR_TYPE_INFANTRY = true })
    local data = { ObjectsToTrack = { COMPANY_Custom_Weapons = 'INFANTRY_STORMTROOPER' } }
    local pw = UnitTraits.get_profile(g, data, wep)
    confirm(pw.role == 'infantry' and pw.class == 'fire_support' and pw.wave_slot == 'overwatch')
    confirm(pw.tags.overwatch == true and pw.speed == 155 and pw.min_range == 2700)
    confirm(
        pw.tags.storm ~= true and pw.tags.morale_hold ~= true,
        'override_tracked must block storm/morale_hold'
    )
    UnitTraits.clear_registered_traits()
end

-- 4. Regression guard #1: preserve explicit `false` from Is_Target_Within_Company_Firing_Range
--    (even inside 3500 u); fall back ONLY on nil/error/unavailable.
local function test_live_firing_range_fallback()
    local s_false = {
        Is_Target_Within_Company_Firing_Range = function(_, _)
            return false
        end,
    }
    local s_nil = {
        Is_Target_Within_Company_Firing_Range = function(_, _)
            return nil
        end,
    }
    local s_err = {
        Is_Target_Within_Company_Firing_Range = function(_, _)
            error('boom')
        end,
    }
    local a, b = make_ref(301, 'A'), make_ref(302, 'B')
    confirm(UnitTraits.is_target_in_firing_range(s_false, a, b, 1000 * 1000, 3500 * 3500, true) == false)
    confirm(UnitTraits.is_target_in_firing_range(s_nil, a, b, 1000 * 1000, 3500 * 3500, true) == true)
    confirm(UnitTraits.is_target_in_firing_range(s_err, a, b, 1000 * 1000, 3500 * 3500, true) == true)
    confirm(UnitTraits.is_target_in_firing_range(nil, a, b, 4000 * 4000, 3500 * 3500, true) == false)
end

-- 5. Regression guards #2 & #3:
--    (#2) HQ off-axis diversion stays capped at 1800 u even if live firing range returns true.
--    (#3) False rifle range on a nearby occupied trench (<=1200 u) MUST still allow trench storming.
local function test_hq_cap_and_trench_storm()
    local orders = {}
    local enemy_trench = { id = 900, name = 'Trench_Firing_Basic', x = 500, y = 0 }
    local attacker = make_ref(401, 'COMPANY_Infantry_German_Stormtrooper', { AR_TYPE_INFANTRY = true }, 0, 0)
    local near_enemy = make_ref(402, 'COMPANY_Infantry_British', {}, 500, 0, enemy_trench)
    local far_off_axis = make_ref(403, 'COMPANY_Infantry_British', {}, 2500, 0)
    local g = make_game()
    local server = {
        Is_Target_Within_Company_Firing_Range = function(_, tgt)
            if tgt == far_off_axis then
                return true
            end
            return false
        end,
        Order_Company_Garrison_Trench = function(ref, tr)
            orders[#orders + 1] = { kind = 'storm', ref = ref.id, trench = tr.id }
            return true
        end,
        Order_Company_With_Target_Object = function(ref, ord, tgt)
            orders[#orders + 1] = { kind = ord, ref = ref.id, tgt = tgt.id }
            return true
        end,
        Order_Company_With_Target_Position = function(ref, ord, x, y)
            orders[#orders + 1] = { kind = ord, ref = ref.id, x = x, y = y }
            return true
        end,
    }
    local ctx =
        { game = g, server = server, data = {}, defense = Defense, traits = UnitTraits, trait_cache = {} }

    -- Guard #2: HQ push at (0, 6000) ignores off-axis enemy at (2500, 0) (dist 2500 > 1800) despite live true.
    local sent1, _, eng1, stm1 = Attack.execute_wave(
        ctx,
        { attacker },
        { kind = 'HQ', x = 0, y = 6000 },
        1,
        1,
        { { ref = far_off_axis, x = 2500, y = 0, is_tank = false, is_turret = false } }
    )
    confirm(sent1 == 1 and eng1 == 0 and stm1 == 0 and orders[#orders].kind == 'MoveToLocation')

    -- Guard #3: Near occupied trench at (500, 0) (dist 500 <= 1200) is STILL stormed despite live range == false.
    orders = {}
    local sent2, _, eng2, stm2 = Attack.execute_wave(
        ctx,
        { attacker },
        { kind = 'CP', x = 500, y = 0 },
        1,
        1,
        { { ref = near_enemy, x = 500, y = 0, is_tank = false, is_turret = false } }
    )
    confirm(sent2 == 1 and eng2 == 1 and stm2 == 1 and orders[#orders].kind == 'storm')
end

-- 6. Specialist wave behavior: Flakpanzer held back, active sniper held back, Pioneers lead on wired axis
--    without tanks, Stormtroopers lead ahead of line infantry, garrisoned firing unit not promoted ahead of idle.
local function test_specialist_wave_ordering()
    local moved = {}
    local friendly_trench = { id = 800, name = 'Trench_Firing_Basic', x = 0, y = 0 }
    local flak = make_ref(501, 'COMPANY_Tank_German_FlakpanzerA7V', { AR_TYPE_TANK_SPECIAL = true }, 100, 0)
    local sniper = make_ref(
        502,
        'COMPANY_Infantry_German_Elite',
        { AR_TYPE_ELITE_INFANTRY = true, SniperAbilityActive = true },
        100,
        0,
        friendly_trench
    )
    local rear_sniper = make_ref(
        507,
        'COMPANY_Infantry_German_Elite',
        { AR_TYPE_ELITE_INFANTRY = true, SniperAbilityActive = true },
        -5000,
        0,
        friendly_trench
    )
    local line = make_ref(503, 'COMPANY_Infantry_German', { AR_TYPE_INFANTRY = true }, 200, 0)
    local storm = make_ref(504, 'COMPANY_Infantry_German_Stormtrooper', { AR_TYPE_INFANTRY = true }, 400, 0)
    local pioneer = make_ref(505, 'COMPANY_Infantry_Pioneer', { AR_TYPE_INFANTRY = true }, 600, 0)
    local firing_storm = make_ref(
        506,
        'COMPANY_Infantry_German_Stormtrooper',
        { AR_TYPE_INFANTRY = true },
        100,
        0,
        friendly_trench
    )
    local spot_enemy = make_ref(599, 'COMPANY_Infantry_British', {}, 2500, 0)

    local g = make_game()
    local server = {
        Order_Company_With_Target_Position = function(ref, _, _, _)
            moved[#moved + 1] = ref.id
            return true
        end,
        Order_Company_With_Target_Object = function(ref, _, _)
            moved[#moved + 1] = ref.id
            return true
        end,
    }
    confirm(UnitTraitsData.features.sniper_overwatch == false, 'sniper_overwatch must default off')
    local ctx = {
        game = g,
        server = server,
        data = {},
        defense = Defense,
        traits = UnitTraits,
        trait_cache = {},
        trait_overrides = { sniper_overwatch = true },
    }
    local sent = Attack.execute_wave(
        ctx,
        { flak, sniper, rear_sniper, line, storm, pioneer, firing_storm },
        { kind = 'CP', x = 5000, y = 0, has_wire = true },
        1,
        3,
        { { ref = spot_enemy, x = 2500, y = 0, is_tank = false, is_turret = false } }
    )
    confirm(sent == 3, 'Expected 3 companies sent')
    confirm(moved[1] == 505, 'Pioneer must lead on wired axis without tanks')
    confirm(moved[2] == 504, 'Idle Stormtrooper must follow ahead of line & firing garrisoned stormtrooper')
    confirm(moved[3] == 503, 'Idle line infantry must be picked ahead of garrisoned firing unit')
    for i = 1, #moved do
        confirm(moved[i] ~= 501 and moved[i] ~= 502, 'Flakpanzer and in-range trench sniper must hold')
    end
    -- Rear garrisoned sniper (7500 u from enemy) MUST advance with the wave instead of benching at 1.5 DPS.
    moved = {}
    local sent_rear = Attack.execute_wave(
        ctx,
        { rear_sniper },
        { kind = 'CP', x = 5000, y = 0 },
        1,
        1,
        { { ref = spot_enemy, x = 2500, y = 0, is_tank = false, is_turret = false } }
    )
    confirm(sent_rear == 1 and moved[1] == 507, 'Out-of-rifle-range rear sniper must advance')
end

-- 7. Live-game OTT/mod unit discovery: sync_tracked_types populates missing ObjectsToTrack keys without
--    overwriting stock entries, and collect_attack_forces falls back to Collect_Player_Objects for custom companies.
local function test_ott_discovery_and_reserves()
    UnitTraits.clear_registered_traits()
    local added = UnitTraits.register_traits({
        COMPANY_WEAPONS_GERMAN = { role = 'infantry', class = 'fire_support', wave_slot = 'overwatch' },
        COMPANY_CUSTOM_SUPER_TANK = { role = 'tank' },
        COMPANY_INFANTRY_GERMAN = { role = 'infantry' },
    })
    confirm(added == 3)
    local tracked = { COMPANY_INFANTRY_GERMAN = 'INFANTRY_CUSTOM_STOCK' }
    local synced = UnitTraits.sync_tracked_types({ ObjectsToTrack = tracked })
    confirm(synced == 2)
    confirm(tracked.COMPANY_WEAPONS_GERMAN == 'INFANTRY')
    confirm(tracked.COMPANY_CUSTOM_SUPER_TANK == 'TANK')
    confirm(tracked.COMPANY_INFANTRY_GERMAN == 'INFANTRY_CUSTOM_STOCK')

    local ai_player = { id = 99 }
    local ott_comp = make_ref(601, 'COMPANY_WEAPONS_GERMAN', { AR_TYPE_INFANTRY = true }, 1000, 500)
    ott_comp.owner = ai_player
    local stock_comp = make_ref(602, 'COMPANY_INFANTRY_GERMAN', { AR_TYPE_INFANTRY = true }, 1200, 500)
    stock_comp.owner = ai_player
    local g = make_game()
    g.Get_Object_Owner_Player = function(ref)
        return ref.owner
    end
    g.Get_Object_Classification = function(_)
        return 'Company'
    end
    g.Create_ObjectSet = function()
        return { ott_comp, stock_comp }
    end
    g.Collect_Player_Objects = function(_, _)
        return true
    end
    g.ObjectSet_Values = function(set)
        local i = 0
        return function()
            i = i + 1
            return set[i]
        end
    end
    local forces =
        Attack.collect_attack_forces(g, { AIPlayer = ai_player, OwnedForces = { stock_comp } }, Defense)
    confirm(
        #forces.infantry == 2,
        'Collect_Player_Objects fallback must discover custom/OTT company missing from OwnedForces'
    )
    UnitTraits.clear_registered_traits()
end

-- 8. live_firing_range extends attack acquisition beyond ENGAGE_OBJECT_RANGE without shrinking it inside 4200 u.
local function test_live_firing_range_no_shrink()
    local attacker = make_ref(701, 'COMPANY_Infantry_British', { AR_TYPE_INFANTRY = true }, 0, 0)
    local mid_enemy = make_ref(702, 'COMPANY_Infantry_German', {}, 3000, 0)
    local orders = {}
    local g = make_game()
    local server = {
        Is_Target_Within_Company_Firing_Range = function(_, _)
            return false
        end,
        Order_Company_With_Target_Object = function(_, order_name, _)
            orders[#orders + 1] = order_name
            return true
        end,
        Order_Company_With_Target_Position = function(_, _, _, _)
            orders[#orders + 1] = 'Move'
            return true
        end,
    }
    local ctx = {
        game = g,
        server = server,
        data = {},
        defense = Defense,
        traits = UnitTraits,
        trait_cache = {},
        trait_overrides = { live_firing_range = true },
    }
    local sent, _, eng = Attack.execute_wave(
        ctx,
        { attacker },
        { kind = 'CP', x = 3000, y = 0 },
        1,
        1,
        { { ref = mid_enemy, x = 3000, y = 0, is_tank = false, is_turret = false } }
    )
    confirm(
        sent == 1 and eng == 1 and orders[1] == 'Attack',
        'live_firing_range must not shrink 4200 u attack acquisition'
    )
end

-- 9. Open-ground fire_support_overwatch issues Attack at standoff (never silently skipped and never storms melee),
--    while garrisoned fire_support in range holds its trench cover.
local function test_fire_support_overwatch_standoff()
    UnitTraits.clear_registered_traits()
    UnitTraits.register_traits({
        COMPANY_WEAPONS_GERMAN = {
            role = 'infantry',
            class = 'fire_support',
            wave_slot = 'overwatch',
            min_range = 2700,
            tags = { overwatch = true, suppression = true },
            override_tracked = true,
        },
    })
    local enemy_tr = { id = 950, name = 'Trench_Firing_Basic', x = 800, y = 0 }
    local own_tr = { id = 951, name = 'Trench_Firing_Basic', x = 0, y = 0 }
    local open_wep = make_ref(801, 'COMPANY_WEAPONS_GERMAN', { AR_TYPE_INFANTRY = true }, 0, 0)
    local trench_wep = make_ref(802, 'COMPANY_WEAPONS_GERMAN', { AR_TYPE_INFANTRY = true }, 0, 0, own_tr)
    local close_enemy = make_ref(803, 'COMPANY_Infantry_British', {}, 800, 0, enemy_tr)
    local orders = {}
    local g = make_game()
    local server = {
        Order_Company_Garrison_Trench = function(ref, _)
            orders[#orders + 1] = { kind = 'storm', id = ref.id }
            return true
        end,
        Order_Company_With_Target_Object = function(ref, ord, _)
            orders[#orders + 1] = { kind = ord, id = ref.id }
            return true
        end,
        Order_Company_With_Target_Position = function(ref, ord, _, _)
            orders[#orders + 1] = { kind = ord, id = ref.id }
            return true
        end,
    }
    local ctx = {
        game = g,
        server = server,
        data = {},
        defense = Defense,
        traits = UnitTraits,
        trait_cache = {},
    }
    local sent, _, eng, stm = Attack.execute_wave(
        ctx,
        { open_wep, trench_wep },
        { kind = 'CP', x = 800, y = 0 },
        1,
        2,
        { { ref = close_enemy, x = 800, y = 0, is_tank = false, is_turret = false } }
    )
    confirm(
        sent == 1 and eng == 1 and stm == 0,
        'Trench weapons holds cover; open weapons fires without storming'
    )
    confirm(#orders == 1 and orders[1].id == 801 and orders[1].kind == 'Attack')
    UnitTraits.clear_registered_traits()
end

-- 10. OTT interface checks: case-insensitive ObjectsToTrack lookup/sync + extra reserve counter when stock==0.
local function test_ott_case_and_extra_reserves()
    UnitTraits.clear_registered_traits()
    local tracked = { COMPANY_Infantry_German = 'INFANTRY_STOCK' }
    UnitTraits.register_traits({ COMPANY_INFANTRY_GERMAN = { role = 'infantry' } })
    confirm(UnitTraits.sync_tracked_types({ ObjectsToTrack = tracked }) == 0)
    local mixed_ref = make_ref(901, 'COMPANY_Custom_Mixed', {})
    local p =
        UnitTraits.get_profile(make_game(), { ObjectsToTrack = { COMPANY_CUSTOM_MIXED = 'TANK' } }, mixed_ref)
    confirm(p.role == 'tank' and p.known == true)

    local g = make_game()
    g.Get_Object_Attribute_Value = function(_, _)
        return 0
    end
    confirm(Defense.read_reserves(g, { AIPlayer = 'AI_PLAYER' }) == 0)
    confirm(UnitTraits.register_reserve_counter(function(_, _)
        return 4
    end) == true)
    confirm(Defense.read_reserves(g, { AIPlayer = 'AI_PLAYER' }) == 4)
    UnitTraits.clear_registered_traits()
    confirm(Defense.read_reserves(g, { AIPlayer = 'AI_PLAYER' }) == 0)
end

local function make_wave_ctx(g, server)
    return { game = g, server = server, data = {}, defense = Defense, traits = UnitTraits, trait_cache = {} }
end

-- 11. Tank target split: cannon tanks prioritize enemy tanks; MG tanks prioritize enemy infantry.
local function test_tank_target_split()
    local cannon_tk =
        make_ref(1001, 'COMPANY_Tank_German_SturmpanzerwagenA7V', { AR_TYPE_TANK_HEAVY = true }, 0, 0)
    local mg_tk = make_ref(1002, 'COMPANY_Tank_German_M4_F', { AR_TYPE_TANK_HEAVY = true }, 0, 0)
    local en_inf = make_ref(1003, 'COMPANY_Infantry_British', {}, 1500, 0)
    local en_tk = make_ref(1004, 'COMPANY_Tank_British_M4', {}, 1800, 0)
    local picked = {}
    local ctx = make_wave_ctx(make_game(), {
        Order_Company_With_Target_Object = function(ref, _, tgt)
            picked[ref.id] = tgt.id
            return true
        end,
        Order_Company_With_Target_Position = function(_, _, _, _)
            return true
        end,
    })
    local vis = {
        { ref = en_inf, x = 1500, y = 0, is_tank = false, is_turret = false },
        { ref = en_tk, x = 1800, y = 0, is_tank = true, is_turret = false },
    }
    Attack.execute_wave(ctx, { cannon_tk, mg_tk }, { kind = 'CP', x = 2000, y = 0 }, 1, 2, vis)
    confirm(picked[1001] == 1004, 'Cannon tank must prefer enemy tank over closer infantry')
    confirm(picked[1002] == 1003, 'MG tank must prefer enemy infantry over enemy tank')
end

-- 12. Nationality biases (Australian hold, Canadian smoke), flamethrower dist<=1800 + tag no-storm,
--     and non-crusher tank allowing Pioneers to still lead on wired axes.
local function test_nationality_and_flamethrower_guards()
    UnitTraits.clear_registered_traits()
    UnitTraits.register_traits({
        COMPANY_MOD_FLAMMENWERFER = {
            role = 'infantry',
            class = 'assault',
            wave_slot = 'lead_assault',
            tags = { storm = true, flamethrower = true },
        },
        COMPANY_MOD_ARMORED_CAR = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { wire_crusher = false, anti_infantry = true },
        },
    })
    local moved = {}
    local stormed
    local enemy_tr = { id = 1190, name = 'Trench_Firing_Basic', x = 500, y = 0 }
    local en_tr_co = make_ref(1191, 'COMPANY_Infantry_German', {}, 500, 0, enemy_tr)
    local aus =
        make_ref(1101, 'COMPANY_Infantry_Australian', { AR_TYPE_INFANTRY = true, Australian = true }, 4800, 0)
    local line = make_ref(1102, 'COMPANY_Infantry_British', { AR_TYPE_INFANTRY = true }, 4200, 0)
    local can =
        make_ref(1103, 'COMPANY_Infantry_Canadian', { AR_TYPE_INFANTRY = true, Canadian = true }, 3800, 0)
    local far_flame =
        make_ref(1104, 'COMPANY_Infantry_British_Flamethrower', { AR_TYPE_INFANTRY = true }, 2900, 0)
    local near_flame = make_ref(1105, 'COMPANY_MOD_FLAMMENWERFER', { AR_TYPE_INFANTRY = true }, 0, 0)
    local car = make_ref(1106, 'COMPANY_MOD_ARMORED_CAR', { AR_TYPE_TANK_LIGHT = true }, 4500, 0)
    local pioneer = make_ref(1107, 'COMPANY_Infantry_Pioneer', { AR_TYPE_INFANTRY = true }, 4100, 0)
    local g = make_game()
    local server = {
        Order_Company_Garrison_Trench = function(_, _)
            stormed = true
            return true
        end,
        Order_Company_With_Target_Object = function(ref, _, _)
            moved[#moved + 1] = ref.id
            return true
        end,
        Order_Company_With_Target_Position = function(ref, _, _, _)
            moved[#moved + 1] = ref.id
            return true
        end,
    }
    local ctx = {
        game = g,
        server = server,
        data = {},
        defense = Defense,
        traits = UnitTraits,
        trait_cache = {},
    }
    -- Canadian (-800 in smoke) leads line; Australian (+1200) holds behind; far flamethrower gets no boost.
    Attack.execute_wave(
        ctx,
        { aus, line, can, far_flame },
        { kind = 'CP', x = 5000, y = 0, smoked = true },
        1,
        4,
        {}
    )
    confirm(moved[1] == 1103, 'Canadian must lead on smoked axis')
    confirm(moved[2] == 1102, 'Line infantry must precede Australian trench-holder')
    confirm(moved[3] == 1101, 'Australian (+1200) must precede far flamethrower (dist 2600, no storm bias)')
    -- Modded flamethrower lacking FLAME in name must NOT storm occupied trench (tags.flamethrower == true).
    moved, stormed = {}, false
    Attack.execute_wave(
        ctx,
        { near_flame },
        { kind = 'CP', x = 500, y = 0 },
        1,
        1,
        { { ref = en_tr_co, x = 500, y = 0, is_tank = false, is_turret = false } }
    )
    confirm(stormed == false, 'Tagged flamethrower must never storm trench melee')
    -- Non-crusher armored car (wire_crusher == false) still lets Pioneer get -1200 wire lead over closer line.
    moved = {}
    Attack.execute_wave(
        ctx,
        { car, line, pioneer },
        { kind = 'CP', x = 5000, y = 0, has_wire = true },
        1,
        3,
        {}
    )
    confirm(
        moved[1] == 1106 and moved[2] == 1107 and moved[3] == 1102,
        'Pioneer leads infantry when tank cannot crush wire'
    )
    UnitTraits.clear_registered_traits()
end

-- 13. Garrisoned overwatch company with live firing range > 3500 u keeps trench cover.
local function test_overwatch_live_range_past_3500()
    UnitTraits.clear_registered_traits()
    UnitTraits.register_traits({
        COMPANY_WEAPONS_LONG = {
            role = 'infantry',
            class = 'fire_support',
            wave_slot = 'overwatch',
            tags = { overwatch = true },
        },
    })
    local own_tr = { id = 1250, name = 'Trench_Firing_Basic', x = 0, y = 0 }
    local wep = make_ref(1201, 'COMPANY_WEAPONS_LONG', { AR_TYPE_INFANTRY = true }, 0, 0, own_tr)
    local far_en = make_ref(1202, 'COMPANY_Infantry_British', {}, 4000, 0)
    local ctx = make_wave_ctx(make_game(), {
        Is_Target_Within_Company_Firing_Range = function(a, b)
            return a == wep and b == far_en
        end,
        Order_Company_With_Target_Object = function(_, _, _)
            return true
        end,
        Order_Company_With_Target_Position = function(_, _, _, _)
            return true
        end,
    })
    local sent = Attack.execute_wave(
        ctx,
        { wep },
        { kind = 'CP', x = 4000, y = 0 },
        1,
        1,
        { { ref = far_en, x = 4000, y = 0, is_tank = false, is_turret = false } }
    )
    confirm(sent == 0, 'Garrisoned overwatch company in live firing range at 4000 u must hold trench cover')
    UnitTraits.clear_registered_traits()
end

-- 14. Shared battle cache O(1) hit/invalidation, idempotent run_startup_hooks, and keyed register_reserve_counter.
local function test_shared_cache_and_keyed_reserves()
    UnitTraits.clear_registered_traits()
    UnitTraits.clear_startup_hooks()
    local cache = {}
    UnitTraits.set_cache(cache)
    local state_calls = 0
    local g = make_game()
    g.Is_Object_In_State = function(o, st)
        state_calls = state_calls + 1
        return type(o) == 'table' and type(o.states) == 'table' and o.states[st] == true
    end
    local unit = make_ref(1301, 'COMPANY_Infantry_German', { AR_TYPE_INFANTRY = true })
    local p1 = UnitTraits.get_profile(g, {}, unit)
    local first_calls = state_calls
    confirm(first_calls > 0 and p1.role == 'infantry')
    local p2 = UnitTraits.get_profile(g, {}, unit)
    local role2 = UnitTraits.classify_role(g, {}, unit)
    confirm(
        p2 == p1 and role2 == 'infantry' and state_calls == first_calls,
        'Shared cache must hit with 0 state calls'
    )
    -- Registering custom traits invalidates the shared cache automatically.
    UnitTraits.register_traits({ COMPANY_INFANTRY_GERMAN = { role = 'infantry', class = 'assault' } })
    local p3 = UnitTraits.get_profile(g, {}, unit)
    confirm(
        p3 ~= p1 and p3.class == 'assault' and state_calls > first_calls,
        'register_traits must invalidate cache'
    )

    -- Startup hooks run once per battle lifecycle until cleared; keyed reserve counters replace in-place.
    local hook_runs = 0
    local function hook(traits, _, _)
        hook_runs = hook_runs + 1
        traits.register_reserve_counter(function(_, _)
            return 3
        end, 'mod_extra')
    end
    confirm(UnitTraits.register_startup_hook(hook) == true)
    confirm(UnitTraits.run_startup_hooks(g, nil) == 1)
    confirm(UnitTraits.run_startup_hooks(g, nil) == 0 and hook_runs == 1, 'Startup hook must run once')
    confirm(UnitTraits.count_extra_reserves(g, {}) == 3)
    confirm(UnitTraits.register_reserve_counter(function(_, _)
        return 5
    end, 'mod_extra') == true)
    confirm(
        UnitTraits.count_extra_reserves(g, {}) == 5,
        'Keyed reserve counter must replace instead of double-counting'
    )
    UnitTraits.clear_startup_hooks()
    UnitTraits.clear_registered_traits()
    UnitTraits.set_cache(nil)
end

-- 15. V2_BestAI_Tactical integration via harness.lua + engine_mocks.lua (also exercises `front` replay mode):
--     global registration hooks, LoadGameplayData + activate_mode idempotency, axis_has_wire/smoked, and rollback.
local function test_tactical_host_integration()
    local ai_hq = { id = 1400, owner = 1, kind = 'HQ_TRENCH_GERMAN', x = 0, y = -2000 }
    local en_hq = { id = 1449, owner = 2, kind = 'HQ_TRENCH_ALLIED', x = 0, y = 9000, revealed = true }
    local world = Mocks.new_tactical_world({
        offensive = true,
        supply = 400,
        hq = ai_hq,
        enemy_hq = en_hq,
    })
    world.add_object(ai_hq)
    world.add_object(en_hq, 'enemy')
    local kinds = {
        'COMPANY_INFANTRY_GERMAN',
        'COMPANY_INFANTRY_PIONEER',
        'COMPANY_INFANTRY_CANADIAN',
        'COMPANY_INFANTRY_GERMAN',
        'COMPANY_INFANTRY_GERMAN',
        'COMPANY_INFANTRY_GERMAN',
        'COMPANY_INFANTRY_GERMAN',
    }
    for i = 1, #kinds do
        world.add_object({
            id = 1400 + i,
            owner = 1,
            kind = kinds[i],
            x = (i - 4) * 200,
            y = 0,
            hp = 1.0,
            states = { AR_TYPE_INFANTRY = true },
        }, 'ai_company')
    end
    world.add_object(
        { id = 1450, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 5000, revealed = true },
        'enemy'
    )
    world.add_object(
        { id = 1451, owner = 2, kind = 'GRID_PLACE_RAZORWIRE_00', x = 0, y = 4800, revealed = true },
        'enemy'
    )
    world.add_object(
        { id = 1452, owner = 2, kind = 'COMPANY_INFANTRY_BRITISH', x = 0, y = 5000, hp = 1.0 },
        'enemy'
    )
    world.data.ObjectsToTrack = {}
    local env = make_env()
    Mocks.bind_tactical_env(env, world, function(name)
        return load_mod(mod_lua .. string.gsub(name, '%.', '/') .. '.lua', env)
    end)
    load_mod(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    confirm(type(env.V2_RegisterUnitTraits) == 'function' and type(env.V2_RegisterUnitTraitsHook) == 'function')

    local hook_calls = 0
    ---@type table?
    local captured_traits = nil
    confirm(env.V2_RegisterUnitTraitsHook(function(traits, _, _)
        hook_calls = hook_calls + 1
        captured_traits = traits
        traits.register_traits({
            COMPANY_OTT_HMG = {
                role = 'infantry',
                class = 'fire_support',
                wave_slot = 'overwatch',
                tags = { overwatch = true },
                override_tracked = true,
            },
        })
        traits.register_reserve_counter(function(_, _)
            return 2
        end, 'ott_reserves')
    end) == true)
    confirm(env.V2_RegisterUnitTraits({ COMPANY_MOD_TANK_X = { role = 'tank' } }) == 1)
    env.LoadGameplayData('AI_DATA')
    env.InitializeAI()
    env.OffenseManager:Init(world.ai_player, world.data)
    -- Both LoadGameplayData and activate_mode invoke sync_unit_traits_runtime; hook must still run ONCE.
    confirm(hook_calls == 1, 'Startup hook must not double-run across LoadGameplayData and activate_mode')
    confirm(captured_traits ~= nil and captured_traits.count_extra_reserves(world.game, world.data) == 2)
    confirm(world.data.ObjectsToTrack.COMPANY_OTT_HMG == 'INFANTRY')
    confirm(world.data.ObjectsToTrack.COMPANY_MOD_TANK_X == 'TANK')

    -- Drive live offensive ticks with wire + active smoke window so axis_has_wire and axis.smoked both fire.
    local stats = {}
    env.V2_BestAI_AttachWitness({ trait_stats = stats })
    world.data.GamePhase = 'GAME_PHASE_TACTICAL_BATTLE'
    env.V2_BestAI_State.smoke_until_tick = 100
    for _ = 1, 5 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(env.V2_BestAI_State and env.V2_BestAI_State.disabled == false)
    confirm(
        type(stats.pioneer_lead_wire) == 'table' and stats.pioneer_lead_wire.fired >= 1,
        'axis_has_wire must detect GRID_PLACE_RAZORWIRE_00 and trigger pioneer_lead_wire'
    )
    confirm(
        type(stats.canadian_smoke_wave) == 'table' and stats.canadian_smoke_wave.fired >= 1,
        'axis.smoked must propagate smoke_until_tick and trigger canadian_smoke_wave'
    )

    -- Rollback must clear registered traits, reserve counters, and startup hooks cleanly.
    env.V2_BestAI_Rollback()
    confirm(env.V2_BestAI_State.disabled == true)
    local traits_after = captured_traits
    confirm(type(traits_after) == 'table', 'Startup hook must have captured traits module')
    if type(traits_after) == 'table' then
        confirm(traits_after.count_extra_reserves(world.game, world.data) == 0)
        confirm(traits_after.run_startup_hooks(world.game, nil) == 0)
    end
    if is_front_mode then
        confirm(env.V2_BestAI_State.fog_honest == true, 'Front replay must remain fog-honest')
    end
end

local function test_id_reuse_cache_invalidation()
    local g = make_game()
    local cache = {}
    local arty = make_ref(777, 'COMPANY_ARTY_GERMAN_HOWITZER_00', { AR_TYPE_ARTILLERY_HEAVY = true })
    local p1 = UnitTraits.get_profile(g, {}, arty, cache)
    confirm(p1.role == 'artillery', 'initial ID 777 is artillery')
    local inf = make_ref(777, 'COMPANY_INFANTRY_GERMAN', { AR_TYPE_INFANTRY = true })
    local p2 = UnitTraits.get_profile(g, {}, inf, cache)
    confirm(
        p2.role == 'infantry' and p2.name == 'COMPANY_INFANTRY_GERMAN',
        'F07: recycled ID recomputes profile'
    )
end

test_non_infantry_slot_safety()
test_elite_sniper_states()
test_modder_registration_api()
test_live_firing_range_fallback()
test_hq_cap_and_trench_storm()
test_specialist_wave_ordering()
test_ott_discovery_and_reserves()
test_live_firing_range_no_shrink()
test_fire_support_overwatch_standoff()
test_ott_case_and_extra_reserves()
test_tank_target_split()
test_nationality_and_flamethrower_guards()
test_overwatch_live_range_past_3500()
test_shared_cache_and_keyed_reserves()
test_id_reuse_cache_invalidation()
test_tactical_host_integration()
print('test_unit_traits: ALL PASS')
