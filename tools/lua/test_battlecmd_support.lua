-- Offline Lua 5.1 tests for the Battle Commander fire-support desk, tank coordination,
-- pre-battle support, Save/Load persistence, and build-17044257 live calling conventions.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox = host_fixture(source)
local mod_lua = dir or 'mod/Data/luaversions/current/lua/'

local SData = load(mod_lua .. 'AI/Commander/V2_BattleCmd_SupportData.lua', sandbox())
local Safety = load(mod_lua .. 'AI/Commander/V2_BattleCmd_FireSafety.lua', sandbox())
local Air = load(mod_lua .. 'AI/Commander/V2_BattleCmd_AirBalloon.lua', sandbox())
local Fire = load(mod_lua .. 'AI/Commander/V2_BattleCmd_FireSupport.lua', sandbox())
local Tanks = load(mod_lua .. 'AI/Commander/V2_BattleCmd_TankCoord.lua', sandbox())
local Prebattle = load(mod_lua .. 'AI/Commander/V2_BattleCmd_PrebattleSupport.lua', sandbox())
local Bridge = load(mod_lua .. 'AI/Commander/V2_BattleCmd_SupportBridge.lua', sandbox())
local MODS = { safety = Safety, air = Air }

local function assert_plain_saveload(val, path)
    local tv = type(val)
    if tv == 'nil' or tv == 'boolean' or tv == 'number' then
        return
    end
    if tv == 'string' then
        confirm(#val <= 253, 'string <= 253 bytes at ' .. path)
        return
    end
    confirm(tv == 'table', 'plain SaveLoad type at ' .. path .. ': got ' .. tv)
    for k, v in pairs(val) do
        local tk = type(k)
        confirm(tk == 'string' or tk == 'number', 'plain key at ' .. path)
        assert_plain_saveload(v, path .. '.' .. tostring(k))
    end
end

local function make_smoke_req(id, wy, fy, ty)
    return {
        id = id,
        kind = 'smoke_screen',
        x = 0.0,
        y = 0.0,
        watcher = { x = 0.0, y = wy or 2000.0 },
        crossing_from = { x = 0.0, y = fy or -2000.0 },
        crossing_to = { x = 0.0, y = ty or 0.0 },
    }
end

local function test_one_owner_priority_and_fog()
    local st = Fire.new_state()
    local ctx = {
        now = 100.0,
        supply = 300.0,
        is_offense = true,
        techs = { TECH_MECH_OrdersSmokeRounds = true },
        guns = {
            { id = 'H1', battery_class = 'heavy', x = 0.0, y = -6000.0, ready_at = 0.0 },
            { id = 'L1', battery_class = 'light', x = 0.0, y = -5500.0, ready_at = 0.0 },
        },
        requests = {
            { id = 'req_wire', kind = 'wire_breach', x = 1500.0, y = 1000.0, revealed_work = true },
            { id = 'req_mg', kind = 'counter_mg', x = -1500.0, y = 1200.0, visible = true },
            make_smoke_req('req_smoke', 2000.0, -2000.0, 0.0),
            { id = 'req_pin', kind = 'pin_target', x = 500.0, y = 1500.0, visible = true },
            { id = 'req_hidden', kind = 'anti_clump', x = 0.0, y = 1500.0, visible = false },
        },
        friendlies = {},
        visible_enemies = {
            { id = 'e_mg', visible = true, x = -1500.0, y = 1200.0, kind = 'mg' },
            { id = 'e_inf', visible = true, x = 500.0, y = 1500.0, kind = 'infantry' },
            { id = 'e_hid', visible = false, x = 0.0, y = 1500.0, kind = 'infantry' },
        },
    }
    local cmds = Fire.step_desk(st, ctx, SData, MODS)
    confirm(#cmds == 2, 'each gun leased at most once')
    local by_gun = {}
    for i = 1, #cmds do
        by_gun[cmds[i].gun_id] = cmds[i]
    end
    confirm(by_gun.L1 and by_gun.L1.request_id == 'req_smoke' and by_gun.L1.weapon == 'smoke')
    confirm(by_gun.H1 and by_gun.H1.request_id == 'req_mg' and by_gun.H1.weapon == 'heavy_area')
    confirm(st.intel.e_hid == nil, 'hidden enemy never enters intel')

    -- Next beat: guns remain leased, zero double-booking.
    ctx.now = 102.0
    local cmds2 = Fire.step_desk(st, ctx, SData, MODS)
    confirm(#cmds2 == 0, 'leased guns never double-booked')

    -- Intel decays exponentially and clears immediately when observer sees spot empty.
    local st2 = Fire.new_state()
    local seen_one = { { id = 'e1', visible = true, x = 0.0, y = 1000.0, kind = 'infantry' } }
    Safety.update_intel(st2, 10.0, seen_one, {}, {}, SData)
    confirm(st2.intel.e1 and math.abs(st2.intel.e1.confidence - 1.0) < 1e-6)
    Safety.update_intel(st2, 30.0, {}, {}, {}, SData)
    confirm(st2.intel.e1 and math.abs(st2.intel.e1.confidence - 0.5) < 0.03)
    Safety.update_intel(st2, 35.0, {}, { { x = 0.0, y = 800.0, vision_radius = 3200.0 } }, {}, SData)
    confirm(st2.intel.e1 == nil, 'vacated spot wiped on visual confirmation')
end

local function test_lift_ff_split_reaim_smoke_and_gas()
    local fire_res = Safety.compute_barrage_lift(
        { x = 0.0, y = -5500.0 },
        { x = 0.0, y = 0.0 },
        SData.weapons.light_suppress,
        200.0,
        SData
    )
    confirm(fire_res.action == 'fire' and math.abs(fire_res.aim_y) < 1e-6)
    local lift_res = Safety.compute_barrage_lift(
        { x = 0.0, y = -2400.0 },
        { x = 0.0, y = 0.0 },
        SData.weapons.light_suppress,
        200.0,
        SData
    )
    confirm(lift_res.action == 'lift' and lift_res.aim_y > 1200.0)

    -- Static and kinematic FF checks.
    local ok_stat, _, blk1 = Safety.check_friendly_fire(
        SData.weapons.heavy_area,
        0.0,
        0.0,
        { { id = 'f1', x = 1100.0, y = 0.0, trenched = false } },
        SData
    )
    confirm(not ok_stat and blk1 == 'f1', 'static FF blocks blast radius')
    local ok_in, _, blk2 = Safety.check_friendly_fire(
        SData.weapons.light_suppress,
        0.0,
        0.0,
        { { id = 'f_in', x = 0.0, y = -2200.0, vx = 0.0, vy = 200.0, trenched = false } },
        SData
    )
    confirm(not ok_in and blk2 == 'f_in', 'kinematic FF blocks advancing friendly')
    local ok_out = Safety.check_friendly_fire(
        SData.weapons.light_suppress,
        0.0,
        0.0,
        { { id = 'f_out', x = 0.0, y = -2200.0, vx = 0.0, vy = -200.0, trenched = false } },
        SData
    )
    confirm(ok_out, 'retreating friendly clears kinematic FF')

    -- Double-tap guard, left/right heavy split, and 1-beat vacated re-aim.
    local st = Fire.new_state()
    local ctx = {
        now = 50.0,
        supply = 400.0,
        guns = {
            { id = 'H1', battery_class = 'heavy', x = -1000.0, y = -6000.0, ready_at = 0.0 },
            { id = 'H2', battery_class = 'heavy', x = 1000.0, y = -6000.0, ready_at = 0.0 },
        },
        requests = {
            { id = 'r1', kind = 'counter_mg', x = 0.0, y = 1000.0, visible = true, trench_facing = 90.0 },
            { id = 'r2', kind = 'counter_mg', x = 50.0, y = 1000.0, visible = true, trench_facing = 90.0 },
        },
        visible_enemies = { { id = 'e1', visible = true, x = 0.0, y = 1000.0, kind = 'mg' } },
    }
    confirm(#Fire.step_desk(st, ctx, SData, MODS) == 1, 'second shot blocked by double-tap guard')
    ctx.now = 71.0
    ctx.requests = {
        { id = 'r3', kind = 'counter_mg', x = 0.0, y = 1000.0, visible = true, trench_facing = 90.0 },
    }
    local cmds2 = Fire.step_desk(st, ctx, SData, MODS)
    confirm(#cmds2 == 1 and math.abs(math.abs(cmds2[1].x) - 420.0) < 2.0, 'heavy splits left/right')
    ctx.now = 73.0
    ctx.visible_enemies = {}
    ctx.requests = {}
    Fire.step_desk(st, ctx, SData, MODS)
    confirm(next(st.leases) == nil, 'vacated target releases gun lease in 1 beat')

    -- Smoke sits strictly between watcher and crossing midpoint.
    local sx, sy, sok = Safety.compute_smoke_point(
        { x = 0.0, y = 2400.0 },
        { x = 0.0, y = -2000.0 },
        { x = 0.0, y = 400.0 },
        SData
    )
    confirm(sok and math.abs(sx) < 1.0 and sy > -800.0 and sy < 2400.0)

    -- Gas supply floor, FF clearance, cluster gate, and FilterTech morale-break adaptation.
    local gst = Fire.new_state()
    local techs = { TECH_MECH_GasShells = true }
    local tgt = { x = 0.0, y = 2000.0, kind = 'trench' }
    local packed = {
        { id = 'e1', visible = true, x = -200.0, y = 2000.0, kind = 'infantry' },
        { id = 'e2', visible = true, x = 200.0, y = 2000.0, kind = 'infantry' },
        { id = 'e3', visible = true, x = 0.0, y = 2150.0, kind = 'infantry' },
    }
    local g1, r1 = Safety.evaluate_gas(gst, 10.0, tgt, packed, {}, techs, 220.0, 0, false, SData)
    confirm(not g1 and r1 == 'below_gas_supply_floor')
    local g2, r2 = Safety.evaluate_gas(
        gst,
        10.0,
        tgt,
        packed,
        { { id = 'f1', x = 0.0, y = 600.0, trenched = true } },
        techs,
        350.0,
        0,
        false,
        SData
    )
    confirm(not g2 and r2 == 'friendly_in_gas_hazard')
    local g3, r3 = Safety.evaluate_gas(gst, 10.0, tgt, packed, {}, techs, 350.0, 1, false, SData)
    confirm(not g3 and r3 == 'blocked_by_enemy_filters_no_assault')
    local g4, _, mode4 = Safety.evaluate_gas(gst, 10.0, tgt, packed, {}, techs, 350.0, 1, true, SData)
    confirm(g4 and mode4 == 'morale_break')
end

local function test_cb_balloon_air_weather_and_early_war()
    -- Counter-battery requires >=2 acoustic fixes; uses Heavy Area (8), never Gas/Airburst.
    local st = Fire.new_state()
    local ctx = {
        now = 40.0,
        supply = 500.0,
        techs = { TECH_MECH_GasShells = true, TECH_MECH_TimedExplShells = true },
        guns = { { id = 'H1', battery_class = 'heavy', x = 0.0, y = -6000.0, ready_at = 0.0 } },
        acoustic_events = { { id = 'a1', x = 500.0, y = 5000.0 } },
    }
    confirm(#Fire.step_desk(st, ctx, SData, MODS) == 0, '1 unconfirmed bearing never triggers CB')
    ctx.now = 55.0
    ctx.acoustic_events = { { id = 'a2', x = 650.0, y = 5100.0 } }
    local cb_cmds = Fire.step_desk(st, ctx, SData, MODS)
    confirm(#cb_cmds == 1 and cb_cmds[1].weapon == 'heavy_area' and cb_cmds[1].cost == 8)

    -- Balloon ignores Recon, retracts on Buster with AA screening, re-raises after 20 s, recon fallback on loss.
    local bst = Fire.new_state()
    local air_techs = { TECH_AIRSUP_FlightTech_1 = true }
    local bal = { id = 'B1', exists = true, alive = true, raised = true, x = 0.0, y = -4000.0 }
    local recon_only = { { role = 'RECON', x = 500.0, y = -3500.0 } }
    local b_rec = Air.step_balloon(bst, 20.0, bal, recon_only, {}, 2, 400.0, 400.0, air_techs, {}, SData)
    confirm(#b_rec == 0, 'balloon ignores harmless recon')
    local b_ret = Air.step_balloon(
        bst,
        30.0,
        bal,
        { { role = 'BALLOON_BUSTING', x = 800.0, y = -3000.0 } },
        { { x = 0.0, y = -3800.0, alive = true } },
        2,
        400.0,
        400.0,
        air_techs,
        {},
        SData
    )
    confirm(#b_ret == 1 and b_ret[1].kind == 'balloon_toggle' and b_ret[1].target_raised == false)
    bal.raised = false
    confirm(#Air.step_balloon(bst, 40.0, bal, {}, {}, 2, 400.0, 400.0, air_techs, {}, SData) == 0)
    local b_up = Air.step_balloon(bst, 51.0, bal, {}, {}, 2, 400.0, 400.0, air_techs, {}, SData)
    confirm(#b_up == 1 and b_up[1].target_raised == true)
    local b_lost = Air.step_balloon(
        bst,
        120.0,
        { id = 'B1', exists = true, alive = false, raised = false, front_x = 0.0, front_y = 1500.0 },
        {},
        {},
        1,
        300.0,
        300.0,
        air_techs,
        {},
        SData
    )
    confirm(#b_lost == 1 and b_lost[1].mission == 'recon')

    -- Rain lockout blocks air; Early war with zero techs still fires light/heavy cleanly.
    local wst = Fire.new_state()
    local wcmds = Fire.step_desk(wst, {
        now = 60.0,
        supply = 500.0,
        is_offense = true,
        air_wings = 2,
        techs = { TECH_AIRSUP_FlightTech_1 = true, TECH_AIRSUP_MissionBalloon = true },
        weather = { TacticalRainAircraftLockout = true },
        guns = {},
        visible_enemies = {
            { id = 'eb1', visible = true, is_balloon = true, raised = true, x = 0.0, y = 4000.0 },
        },
        requests = { { id = 'r_rec', kind = 'recon', x = 0.0, y = 2000.0 } },
    }, SData, MODS)
    confirm(#wcmds == 0, 'rain blocks all air calls')

    local est = Fire.new_state()
    local ecmds = Fire.step_desk(est, {
        now = 30.0,
        supply = 200.0,
        is_offense = true,
        techs = {},
        air_wings = 0,
        siege_count = 0,
        guns = {
            { id = 'L1', battery_class = 'light', x = -1500.0, y = -6000.0, ready_at = 0.0 },
            { id = 'H1', battery_class = 'heavy', x = 1500.0, y = -6000.0, ready_at = 0.0 },
        },
        requests = {
            { id = 'r_smoke', kind = 'smoke_screen', x = 0.0, y = 0.0 },
            { id = 'r_mg', kind = 'counter_mg', x = 500.0, y = 1500.0, visible = true },
            { id = 'r_pin', kind = 'pin_target', x = -500.0, y = 1500.0, visible = true },
        },
        visible_enemies = {
            { id = 'e1', visible = true, x = 500.0, y = 1500.0, kind = 'mg' },
            { id = 'e2', visible = true, x = -500.0, y = 1500.0, kind = 'infantry' },
        },
    }, SData, MODS)
    confirm(#ecmds == 2, 'early war fires available light and heavy cleanly')
end

local function test_tanks_prebattle_and_saveload()
    -- Tank AT avoidance, pinned standoff, leash wait, and lone-tank defence restraint.
    local o1, fr1 = Tanks.step_attack_tanks({
        tanks = { { id = 'T1', x = 0.0, y = -500.0 } },
        escorts = { { id = 'I1', x = 0.0, y = -800.0, suppressed = false } },
        axis_target = { x = 0.0, y = 2000.0 },
        spotted_at_guns = {
            { id = 'AT1', x = 0.0, y = 1800.0, visible = true, is_fort = true, suppressed = false },
        },
    }, SData)
    confirm(o1[1].action == 'hold_outside_at' and #fr1 == 1 and fr1[1].kind == 'counter_mg')

    local o2, fr2 = Tanks.step_attack_tanks({
        tanks = { { id = 'T1', x = 0.0, y = -200.0 } },
        escorts = { { id = 'I1', x = 0.0, y = -500.0, suppressed = true } },
        axis_target = { x = 0.0, y = 2000.0 },
        spotted_mgs = { { id = 'MG1', x = 100.0, y = 2000.0, visible = true } },
    }, SData)
    confirm(o2[1].action == 'standoff_suppress' and #fr2 == 1 and fr2[1].kind == 'smoke_screen')

    local o3 = Tanks.step_attack_tanks({
        tanks = { { id = 'T1', x = 0.0, y = 600.0 } },
        escorts = { { id = 'I1', x = 0.0, y = -500.0, suppressed = false } },
        axis_target = { x = 0.0, y = 2000.0 },
    }, SData)
    confirm(o3[1].action == 'leash_wait')

    local assess, dfr = Tanks.step_defense_anti_tank({
        visible_enemies = { { id = 'ET1', visible = true, is_tank = true, x = 0.0, y = 500.0 } },
    }, SData)
    confirm(assess[1].is_lone and assess[1].garrison_weight == 0.25 and not assess[1].allow_flag_strip)
    confirm(#dfr == 1 and dfr[1].kind == 'anti_tank')

    -- Pre-battle bombardment surplus-only, mines OFF by default, left/right battery split.
    local early = Prebattle.plan_prebattle({
        supply = 600.0,
        is_offense = true,
        techs = {},
        siege_count = 0,
        battery_sites = {
            { id = 's1', x = -3000.0, y = -6000.0 },
            { id = 's2', x = 0.0, y = -6000.0 },
            { id = 's3', x = 3000.0, y = -6000.0 },
        },
        batteries_to_place = 2,
    }, SData)
    confirm(early.bombardment.days == 0 and not early.undermine.place)
    confirm(early.undermine.reason == 'undermine_disabled_by_mod')
    confirm(early.battery_sites[1].x == -3000.0 and early.battery_sites[2].x == 3000.0)

    local late = Prebattle.plan_prebattle({
        supply = 1150.0,
        is_offense = true,
        techs = {
            TECH_MECH_AdvArtillery_1 = true,
            TECH_AIRSUP_InterrupterGear = true,
            TECH_TWAR_DeathFromBelow = true,
        },
        siege_count = 2,
        has_balloon = true,
        expect_enemy_air = true,
        revealed_enemy_works = {
            { id = 'w1', kind = 'trench', x = 0.0, y = 2000.0 },
            { id = 'w2', kind = 'trench', x = 1000.0, y = 2000.0 },
            { id = 'w3', kind = 'mg', x = -1000.0, y = 2000.0 },
            { id = 'w4', kind = 'mg', x = 1500.0, y = 2000.0 },
        },
    }, SData)
    confirm(late.bombardment.days == 2 and late.remaining_supply >= 850.0 and late.buy_aa_spur)
    confirm(not late.undermine.place, 'mines stay off even with tech unlocked')

    -- Save/Load plain-data export + hydrate preserves leases, clouds, balloon timer, and CB contacts.
    local st = Fire.new_state()
    Fire.step_desk(st, {
        now = 100.0,
        supply = 400.0,
        is_offense = true,
        techs = { TECH_MECH_OrdersSmokeRounds = true },
        guns = { { id = 'L1', battery_class = 'light', x = 0.0, y = -5000.0, ready_at = 0.0 } },
        requests = { make_smoke_req('smk1', 2000.0, -2000.0, 0.0) },
        acoustic_events = { { id = 'cb1', x = 400.0, y = 5000.0 } },
    }, SData, MODS)
    local exported = Fire.export_state(st)
    assert_plain_saveload(exported, 'support')
    local restored = Fire.hydrate_state(exported)
    confirm(restored.leases.L1 ~= nil and restored.leases.L1.weapon == 'smoke')
    confirm(#restored.smoke_clouds == 1 and #restored.acoustic_contacts == 1)
end

-- Build-17044257 REAL calling-convention contract test on V2_BattleCmd_SupportBridge.
-- Rejects Get_Object_By_ID, non-CObjectRef player args, wrong arity/types, and bad balloon toggles.
local function make_strict_17044257_api()
    local function is_ref(x)
        return type(x) == 'table' and x.__cobjref == true
    end
    local function check_ref(x, label)
        confirm(is_ref(x), 'build-17044257 expects CObjectRef for ' .. label)
    end
    local ai_p = {
        __cobjref = true,
        id = 1,
        valid = true,
        faction = 'Faction1',
        currency = 1200.0,
        states = {
            TECH_MECH_OrdersSmokeRounds = true,
            TECH_MECH_OrdersRollingBarrage = true,
            TECH_MECH_AdvArtillery_1 = true,
            TECH_AIRSUP_FlightTech_1 = true,
            TECH_AIRSUP_MissionBalloon = true,
        },
        attrs = {
            ArtilleryCompanySiegeCount = 2,
            AircraftWingBritishCount = 2,
            AircraftWingFrenchCount = 0,
            AircraftWingGermanCount = 0,
        },
    }
    local foe_p = { __cobjref = true, id = 2, valid = true, faction = 'Faction2', states = {}, attrs = {} }
    local light_gun = {
        __cobjref = true,
        id = 101,
        valid = true,
        owner = ai_p,
        obj_type = 'COMPANY_ARTILLERY_BRITISH_LIGHT_18PDR',
        cls = 'Company',
        x = 0.0,
        y = -5500.0,
        states = {},
    }
    local heavy_gun = {
        __cobjref = true,
        id = 102,
        valid = true,
        owner = ai_p,
        obj_type = 'COMPANY_ARTILLERY_BRITISH_HEAVY_BL60',
        cls = 'Company',
        x = 500.0,
        y = -6000.0,
        states = {},
    }
    local balloon = {
        __cobjref = true,
        id = 103,
        valid = true,
        owner = ai_p,
        obj_type = 'STRUCTURE_OBSERVATION_BALLOON_BRITISH',
        cls = 'Structure',
        x = 0.0,
        y = -4000.0,
        states = { IsDeployed = true },
    }
    local foe_arty = {
        __cobjref = true,
        id = 201,
        valid = true,
        owner = foe_p,
        obj_type = 'COMPANY_ARTILLERY_GERMAN_HEAVY_HOWITZER',
        cls = 'Company',
        x = 200.0,
        y = 5200.0,
        states = {},
    }
    local foe_mg = {
        __cobjref = true,
        id = 202,
        valid = true,
        owner = foe_p,
        obj_type = 'TRENCH_SPUR_MG_GERMAN',
        cls = 'Structure',
        x = 0.0,
        y = 1800.0,
        states = {},
    }
    local foe_air = {
        __cobjref = true,
        id = 203,
        valid = true,
        owner = foe_p,
        obj_type = 'COMPANY_AIRCRAFT_GERMAN_BALLOON_BUSTING',
        cls = 'Company',
        x = 100.0,
        y = -3200.0,
        states = {},
    }
    local player_objs = {
        [ai_p] = { light_gun, heavy_gun, balloon },
        [foe_p] = { foe_arty, foe_mg },
    }
    local calls = { ability_pos = {}, ability_none = {}, reinforce = {}, prebattle = {}, signals = {} }

    local PGGame = {
        -- Intentionally omit Get_Object_By_ID, Get_Player_Team, and Get_Object_Team!
        Create_ObjectSet = function()
            return { __oset = true, items = {} }
        end,
        Collect_Player_Objects = function(oset, pref)
            confirm(type(oset) == 'table' and oset.__oset == true, 'Collect_Player_Objects needs CObjectSet')
            check_ref(pref, 'Collect_Player_Objects.player')
            local src = player_objs[pref] or {}
            for i = 1, #src do
                oset.items[#oset.items + 1] = src[i]
            end
        end,
        ObjectSet_Values = function(oset)
            confirm(type(oset) == 'table' and oset.__oset == true, 'ObjectSet_Values needs CObjectSet')
            local idx = 0
            return function()
                idx = idx + 1
                return oset.items[idx]
            end
        end,
        Is_Object_Valid = function(ref)
            return is_ref(ref) and ref.valid == true
        end,
        Is_Object_In_State = function(ref, state)
            check_ref(ref, 'Is_Object_In_State.ref')
            confirm(type(state) == 'string', 'Is_Object_In_State.state must be string')
            return ref.states[state] -- nil when unset (faithful to build 17044257)
        end,
        Get_Object_ID = function(ref)
            check_ref(ref, 'Get_Object_ID.ref')
            return ref.id
        end,
        Get_Object_X = function(ref)
            check_ref(ref, 'Get_Object_X.ref')
            return ref.x
        end,
        Get_Object_Y = function(ref)
            check_ref(ref, 'Get_Object_Y.ref')
            return ref.y
        end,
        Get_Object_Type_Name = function(ref)
            check_ref(ref, 'Get_Object_Type_Name.ref')
            return ref.obj_type
        end,
        Get_Object_Classification = function(ref)
            check_ref(ref, 'Get_Object_Classification.ref')
            return ref.cls
        end,
        Get_Object_Owner_Player = function(ref)
            check_ref(ref, 'Get_Object_Owner_Player.ref')
            return ref.owner
        end,
        Get_Player_Faction = function(pref)
            check_ref(pref, 'Get_Player_Faction.player')
            return pref.faction
        end,
        Get_Player_Currency = function(pref)
            check_ref(pref, 'Get_Player_Currency.player')
            return pref.currency
        end,
        Get_Object_Attribute_Value = function(ref, attr)
            check_ref(ref, 'Get_Object_Attribute_Value.ref')
            confirm(type(attr) == 'string', 'attr must be string')
            return ref.attrs and ref.attrs[attr] or 0
        end,
        Get_Trench_Occupied_By_Company = function(ref)
            check_ref(ref, 'Get_Trench_Occupied_By_Company.ref')
            return nil
        end,
        Register_Object_Signal = function(ref, sig, fn, ud)
            check_ref(ref, 'Register_Object_Signal.ref')
            confirm(type(sig) == 'string' and type(fn) == 'function', 'signal signature')
            confirm(ud == nil or type(ud) == 'table', 'user_data must be table or nil')
            calls.signals[#calls.signals + 1] = { id = ref.id, sig = sig, fn = fn, ud = ud }
        end,
    }

    local PGServer = {
        Can_See_Position = function(pref, x, y)
            check_ref(pref, 'Can_See_Position.player')
            confirm(type(x) == 'number' and type(y) == 'number', 'Can_See_Position coords')
            return y <= 2500.0 -- enemy MG visible, enemy rear arty hidden in fog!
        end,
        Can_Ability_Target_Position = function(ref, ab, x, y)
            check_ref(ref, 'Can_Ability_Target_Position.ref')
            confirm(type(ab) == 'string' and type(x) == 'number' and type(y) == 'number')
            return true
        end,
        Use_Ability_Item_With_Target_Position = function(ref, ab, x, y, facing)
            check_ref(ref, 'Use_Ability_Item_With_Target_Position.ref')
            confirm(type(ab) == 'string' and type(x) == 'number' and type(y) == 'number')
            confirm(facing == nil or type(facing) == 'number', 'facing must be number or nil')
            calls.ability_pos[#calls.ability_pos + 1] = { id = ref.id, ab = ab, x = x, y = y, facing = facing }
            return true
        end,
        Use_Ability_Item_With_No_Target = function(ref, ab)
            check_ref(ref, 'Use_Ability_Item_With_No_Target.ref')
            confirm(type(ab) == 'string', 'ability string')
            ref.states.IsDeployed = ref.states.IsDeployed ~= true
            calls.ability_none[#calls.ability_none + 1] =
                { id = ref.id, ab = ab, deployed = ref.states.IsDeployed }
            return true
        end,
        Create_Reinforcement = function(pref, obj_type, x, y, target_ref, fail_tbl)
            check_ref(pref, 'Create_Reinforcement.player')
            confirm(type(obj_type) == 'string' and type(x) == 'number' and type(y) == 'number')
            confirm(target_ref == nil or is_ref(target_ref), 'target_ref must be nil or CObjectRef')
            confirm(type(fail_tbl) == 'table', 'fail_reason_table required')
            calls.reinforce[#calls.reinforce + 1] = { obj_type = obj_type, x = x, y = y }
            if obj_type == 'FAIL_ME' then
                fail_tbl[0] = 'DIRECT_PLACE_FAILED_INSUFFICIENT_CURRENCY'
                return nil
            end
            return { __cobjref = true, id = 999, valid = true }
        end,
        Queue_Pre_Battle_Artillery_Event = function(pref, days)
            check_ref(pref, 'Queue_Pre_Battle_Artillery_Event.player')
            confirm(type(days) == 'number' and days > 0, 'days must be positive number')
            calls.prebattle[#calls.prebattle + 1] = { days = days }
        end,
    }

    return { PGGame = PGGame, PGServer = PGServer }, ai_p, foe_p, foe_air, balloon, calls
end

local function test_real_17044257_calling_conventions()
    local api, ai_p, foe_p, foe_air, balloon, calls = make_strict_17044257_api()
    local rt = Bridge.new_runtime()
    local desk_state = Fire.new_state()

    -- 1. Pre-battle bombardment executes cleanly BEFORE battle phase, blocked during battle phase.
    local pb_plan = Prebattle.plan_prebattle({
        supply = 1200.0,
        is_offense = true,
        techs = { TECH_MECH_AdvArtillery_1 = true },
        siege_count = 2,
        revealed_enemy_works = {
            { id = 1, kind = 'trench', x = 0, y = 2000 },
            { id = 2, kind = 'trench', x = 500, y = 2000 },
            { id = 3, kind = 'mg', x = -500, y = 2000 },
            { id = 4, kind = 'mg', x = 1000, y = 2000 },
        },
    }, SData)
    local ok_late = Bridge.execute_prebattle(api, ai_p, pb_plan, 'GAME_PHASE_TACTICAL_BATTLE')
    confirm(not ok_late, 'prebattle bombardment refused once battle starts')
    local ok_pre = Bridge.execute_prebattle(api, ai_p, pb_plan, 'GAME_PHASE_TACTICAL_DEPLOYMENT')
    confirm(ok_pre and #calls.prebattle == 1 and calls.prebattle[1].days == 2)

    -- 2. Live ServerObjectCreationEvent records enemy Balloon Buster using ev.Object (no Get_Object_By_ID).
    confirm(Bridge.on_object_created(api, rt, ai_p, { Object = foe_air, ObjectID = foe_air.id }))

    -- 3. Collect context, register enemy arty acoustic callback, step desk, and execute live commands!
    local function on_arty_cb(_, ud)
        Bridge.on_enemy_arty_fired(api, rt, ai_p, ud)
    end
    local ctx = Bridge.collect_context(api, rt, ai_p, { foe_p }, {
        now = 25.0,
        dt = 1.0,
        is_offense = true,
        is_assaulting = true,
        on_arty_signal = on_arty_cb,
        requests = {
            { id = 'mg1', kind = 'counter_mg', x = 0.0, y = 1800.0, visible = true },
            {
                id = 'smk1',
                kind = 'smoke_screen',
                x = 0.0,
                y = 0.0,
                watcher = { x = 0.0, y = 1800.0 },
                crossing_from = { x = 0.0, y = -1800.0 },
                crossing_to = { x = 0.0, y = 200.0 },
            },
        },
    }, SData)
    confirm(#ctx.guns == 2 and #calls.signals == 1 and ctx.balloon ~= nil and ctx.balloon.raised == true)
    confirm(#ctx.visible_enemies == 1 and ctx.visible_enemies[1].id == 202, 'fog hides rear enemy arty')

    local cmds = Fire.step_desk(desk_state, ctx, SData, MODS)
    local executed, _, any_fired = Bridge.execute_commands(api, rt, ai_p, cmds, SData)
    confirm(executed == 4 and any_fired == true, 'retract balloon + fighter cover + smoke + heavy counter_mg')
    confirm(#calls.ability_none == 1 and balloon.states.IsDeployed == false, 'balloon retracted cleanly')
    confirm(#calls.reinforce == 1 and calls.reinforce[1].obj_type == 'COMPANY_AIRCRAFT_BRITISH_AIR_SUPERIORITY')
    confirm(#calls.ability_pos == 2, 'smoke + heavy fired via verified 17044257 signature')
    confirm(calls.ability_pos[1].facing == nil and calls.ability_pos[2].facing == nil)

    -- 4. Duplicate balloon toggle when already down is skipped (IsDeployed guard).
    local dup_exec = Bridge.execute_commands(
        api,
        rt,
        ai_p,
        { { kind = 'balloon_toggle', balloon_id = balloon.id, target_raised = false } },
        SData
    )
    confirm(dup_exec == 0 and #calls.ability_none == 1, 'IsDeployed guard prevents blind double-toggle')

    -- 5. Acoustic counter-battery callback (zero-upvalue user_data) confirms on 2nd shot.
    calls.signals[1].fn({ AbilityName = 'UNIVERSAL_ARTILLERY_AREA_BARRAGE_ABILITY_ITEM' }, calls.signals[1].ud)
    calls.signals[1].fn({ AbilityName = 'UNIVERSAL_ARTILLERY_AREA_BARRAGE_ABILITY_ITEM' }, calls.signals[1].ud)
    confirm(#rt.acoustic_queue == 2 and rt.acoustic_queue[1].visual_confirmed == false)
end

local function test_rolling_facing_and_reinforce_failure()
    local api, ai_p, foe_p, _, _, calls = make_strict_17044257_api()
    local rt = Bridge.new_runtime()
    Bridge.collect_context(api, rt, ai_p, { foe_p }, { now = 10.0, dt = 1.0, is_offense = true }, SData)
    local roll_exec = Bridge.execute_commands(api, rt, ai_p, {
        {
            kind = 'artillery_fire',
            gun_id = 101,
            weapon = 'rolling',
            ability = SData.weapons.rolling.ability,
            x = 0.0,
            y = 1800.0,
            facing = 15.0,
        },
    }, SData)
    confirm(roll_exec == 1 and calls.ability_pos[#calls.ability_pos].facing == 15.0)
    local _, air_res = Bridge.execute_commands(
        api,
        rt,
        { __cobjref = true, id = 1, valid = true, faction = 'Faction2', states = {}, attrs = {} },
        { { kind = 'air_mission', role = 'RECON', x = 0.0, y = 1000.0 } },
        SData
    )
    confirm(#air_res == 1 and air_res[1].ok and air_res[1].mission == 'COMPANY_AIRCRAFT_GERMAN_RECON')
    local fail_api = {
        PGGame = api.PGGame,
        PGServer = {
            Create_Reinforcement = function(_, _, _, _, _, fail_tbl)
                fail_tbl[0] = 'DIRECT_PLACE_FAILED_INSUFFICIENT_CURRENCY'
                return nil
            end,
        },
    }
    local f_exec, f_res = Bridge.execute_commands(
        fail_api,
        rt,
        ai_p,
        { { kind = 'air_mission', role = 'RECON', x = 0.0, y = 1000.0 } },
        SData
    )
    confirm(f_exec == 0 and #f_res == 1 and f_res[1].fail_reason == 'DIRECT_PLACE_FAILED_INSUFFICIENT_CURRENCY')
end

test_one_owner_priority_and_fog()
test_lift_ff_split_reaim_smoke_and_gas()
test_cb_balloon_air_weather_and_early_war()
test_tanks_prebattle_and_saveload()
test_real_17044257_calling_conventions()
test_rolling_facing_and_reinforce_failure()
print('test_battlecmd_support: OK')
