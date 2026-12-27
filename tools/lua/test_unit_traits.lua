-- Offline tests for runtime unit capability introspection, stock traits, modder registry,
-- and attack-regression guards for runtime unit capabilities and modder trait registration.
package.path = 'mod/Data/luaversions/current/lua/?.lua;tools/lua/?.lua;' .. package.path

local UnitTraitsData = require('V2.Mechanics.unit_traitsData')
local UnitTraits = require('AI.V2_Strategies.V2_AI_UnitTraits')
local Defense = require('AI.V2_Strategies.V2_AI_Defense')
local Attack = require('AI.V2_Strategies.V2_AI_Attack')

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

-- 1. Hard guarantee: SpecialUnit on tanks/guns/aircraft NEVER grants an infantry slot,
--    and all 17 companies lacking AR_TYPE_* (Siege Artillery + mission Aircraft) never land in infantry.
do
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
        assert(p.role ~= 'infantry', 'Non-infantry landed in infantry: ' .. non_inf[i].name)
        assert(p.wave_slot ~= 'lead_assault' and p.wave_slot ~= 'lead_wire', 'Non-infantry got infantry slot')
        assert(p.tags.storm ~= true and p.tags.wire_cutter ~= true, 'Non-infantry got infantry tag')
    end
    local flak = UnitTraits.get_profile(g, {}, non_inf[2])
    assert(flak.role == 'tank' and flak.wave_slot == 'overwatch' and flak.tags.flak_aa == true)
    assert(flak.tags.wire_crusher == false and flak.tags.armor_aura == false)
end

-- 2. All 7 Elite Snipers recognize AR_TYPE_ELITE_INFANTRY (including German_Elite & Jaeger_Elite
--    which lack Veteran) and activate overwatch ONLY when SniperAbilityActive or player AllowSniper is live.
do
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
        assert(p.role == 'infantry' and p.tags.sniper_capable == true, elites[i])
        assert(UnitTraits.is_sniper_active(g_off, { AIPlayer = 'AI_PLAYER' }, r, p) == false)
        assert(UnitTraits.is_sniper_active(g_on, { AIPlayer = 'AI_PLAYER' }, r, p) == true)
    end
    local r_direct =
        make_ref(120, 'COMPANY_Mod_Marksman', { AR_TYPE_INFANTRY = true, SniperAbilityActive = true })
    assert(UnitTraits.is_sniper_active(g_off, { AIPlayer = 'AI_PLAYER' }, r_direct) == true)
end

-- 3. Modder registration API + unknown third-party modded unit defaults safely with 0 errors.
do
    UnitTraits.clear_registered_traits()
    local g = make_game()
    local unknown = make_ref(200, 'COMPANY_Unknown_ThirdParty_Unit', {})
    local pu = UnitTraits.get_profile(g, {}, unknown)
    assert(pu.role == 'infantry' and pu.known == false and pu.wave_slot == 'main')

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
    assert(added == 1, 'Only valid spec must register')
    local wep = make_ref(201, 'COMPANY_Custom_Weapons', { AR_TYPE_INFANTRY = true })
    local data = { ObjectsToTrack = { COMPANY_Custom_Weapons = 'INFANTRY_STORMTROOPER' } }
    local pw = UnitTraits.get_profile(g, data, wep)
    assert(pw.role == 'infantry' and pw.class == 'fire_support' and pw.wave_slot == 'overwatch')
    assert(pw.tags.overwatch == true and pw.speed == 155 and pw.min_range == 2700)
    assert(
        pw.tags.storm ~= true and pw.tags.morale_hold ~= true,
        'override_tracked must block storm/morale_hold'
    )
    UnitTraits.clear_registered_traits()
end

-- 4. Regression guard #1: preserve explicit `false` from Is_Target_Within_Company_Firing_Range
--    (even inside 3500 u); fall back ONLY on nil/error/unavailable.
do
    local s_false = {
        Is_Target_Within_Company_Firing_Range = function()
            return false
        end,
    }
    local s_nil = {
        Is_Target_Within_Company_Firing_Range = function()
            return nil
        end,
    }
    local s_err = {
        Is_Target_Within_Company_Firing_Range = function()
            error('boom')
        end,
    }
    local a, b = make_ref(301, 'A'), make_ref(302, 'B')
    assert(UnitTraits.is_target_in_firing_range(s_false, a, b, 1000 * 1000, 3500 * 3500, true) == false)
    assert(UnitTraits.is_target_in_firing_range(s_nil, a, b, 1000 * 1000, 3500 * 3500, true) == true)
    assert(UnitTraits.is_target_in_firing_range(s_err, a, b, 1000 * 1000, 3500 * 3500, true) == true)
    assert(UnitTraits.is_target_in_firing_range(nil, a, b, 4000 * 4000, 3500 * 3500, true) == false)
end

-- 5. Regression guards #2 & #3:
--    (#2) HQ off-axis diversion stays capped at 1800 u even if live firing range returns true.
--    (#3) False rifle range on a nearby occupied trench (<=1200 u) MUST still allow trench storming.
do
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
    assert(sent1 == 1 and eng1 == 0 and stm1 == 0 and orders[#orders].kind == 'MoveToLocation')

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
    assert(sent2 == 1 and eng2 == 1 and stm2 == 1 and orders[#orders].kind == 'storm')
end

-- 6. Specialist wave behavior: Flakpanzer held back, active sniper held back, Pioneers lead on wired axis
--    without tanks, Stormtroopers lead ahead of line infantry, garrisoned firing unit not promoted ahead of idle.
do
    local moved = {}
    local friendly_trench = { id = 800, name = 'Trench_Firing_Basic', x = 0, y = 0 }
    local flak = make_ref(501, 'COMPANY_Tank_German_FlakpanzerA7V', { AR_TYPE_TANK_SPECIAL = true }, 100, 0)
    local sniper = make_ref(
        502,
        'COMPANY_Infantry_German_Elite',
        { AR_TYPE_ELITE_INFANTRY = true, SniperAbilityActive = true },
        100,
        0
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
        Order_Company_With_Target_Position = function(ref)
            moved[#moved + 1] = ref.id
            return true
        end,
        Order_Company_With_Target_Object = function(ref)
            moved[#moved + 1] = ref.id
            return true
        end,
    }
    local ctx =
        { game = g, server = server, data = {}, defense = Defense, traits = UnitTraits, trait_cache = {} }
    local sent = Attack.execute_wave(
        ctx,
        { flak, sniper, line, storm, pioneer, firing_storm },
        { kind = 'CP', x = 5000, y = 0, has_wire = true },
        1,
        3,
        { { ref = spot_enemy, x = 2500, y = 0, is_tank = false, is_turret = false } }
    )
    assert(sent == 3, 'Expected 3 companies sent')
    assert(moved[1] == 505, 'Pioneer must lead on wired axis without tanks')
    assert(moved[2] == 504, 'Idle Stormtrooper must follow ahead of line & firing garrisoned stormtrooper')
    assert(moved[3] == 503, 'Idle line infantry must be picked ahead of garrisoned firing unit')
    for i = 1, #moved do
        assert(moved[i] ~= 501 and moved[i] ~= 502, 'Flakpanzer and active sniper must never charge')
    end
end

-- 7. Live-game OTT/mod unit discovery: sync_tracked_types populates missing ObjectsToTrack keys without
--    overwriting stock entries, and collect_attack_forces falls back to Collect_Player_Objects for custom companies.
do
    UnitTraits.clear_registered_traits()
    local added = UnitTraits.register_traits({
        COMPANY_WEAPONS_GERMAN = { role = 'infantry', class = 'fire_support', wave_slot = 'overwatch' },
        COMPANY_CUSTOM_SUPER_TANK = { role = 'tank' },
        COMPANY_INFANTRY_GERMAN = { role = 'infantry' },
    })
    assert(added == 3)
    local tracked = { COMPANY_INFANTRY_GERMAN = 'INFANTRY_CUSTOM_STOCK' }
    local synced = UnitTraits.sync_tracked_types({ ObjectsToTrack = tracked })
    assert(synced == 2)
    assert(tracked.COMPANY_WEAPONS_GERMAN == 'INFANTRY')
    assert(tracked.COMPANY_CUSTOM_SUPER_TANK == 'TANK')
    assert(tracked.COMPANY_INFANTRY_GERMAN == 'INFANTRY_CUSTOM_STOCK')

    local ai_player = { id = 99 }
    local ott_comp = make_ref(601, 'COMPANY_WEAPONS_GERMAN', { AR_TYPE_INFANTRY = true }, 1000, 500)
    ott_comp.owner = ai_player
    local stock_comp = make_ref(602, 'COMPANY_INFANTRY_GERMAN', { AR_TYPE_INFANTRY = true }, 1200, 500)
    stock_comp.owner = ai_player
    local g = make_game()
    g.Get_Object_Owner_Player = function(ref)
        return ref.owner
    end
    g.Get_Object_Classification = function()
        return 'Company'
    end
    g.Create_ObjectSet = function()
        return { ott_comp, stock_comp }
    end
    g.Collect_Player_Objects = function()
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
    assert(
        #forces.infantry == 2,
        'Collect_Player_Objects fallback must discover custom/OTT company missing from OwnedForces'
    )
    UnitTraits.clear_registered_traits()
end

-- 8. live_firing_range extends attack acquisition beyond ENGAGE_OBJECT_RANGE without shrinking it inside 4200 u.
do
    local attacker = make_ref(701, 'COMPANY_Infantry_British', { AR_TYPE_INFANTRY = true }, 0, 0)
    local mid_enemy = make_ref(702, 'COMPANY_Infantry_German', {}, 3000, 0)
    local orders = {}
    local g = make_game()
    local server = {
        Is_Target_Within_Company_Firing_Range = function()
            return false
        end,
        Order_Company_With_Target_Object = function(_, order_name)
            orders[#orders + 1] = order_name
            return true
        end,
        Order_Company_With_Target_Position = function()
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
    assert(
        sent == 1 and eng == 1 and orders[1] == 'Attack',
        'live_firing_range must not shrink 4200 u attack acquisition'
    )
end

print('test_unit_traits: ALL PASS')
