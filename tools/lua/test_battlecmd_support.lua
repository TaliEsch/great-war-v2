-- Offline unit, Save/Load, fog-of-war, UnitTraits, and build-17044257 calling-convention tests
-- for the unified Battle Commander fire-support desk, tank coordination, pre-battle support,
-- and live API bridge (`new-battle-commander`).
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local EngineMocks = dofile('tools/lua/engine_mocks.lua')
local dir, source = arg[1], arg[2]
local load, sandbox = host_fixture(source)
local mod_lua = dir or 'mod/Data/luaversions/current/lua/'

local Data = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Data.lua', sandbox())
local Core = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Core.lua', sandbox())
local Shell = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Shell.lua', sandbox())
local SupportData = load(mod_lua .. 'AI/Commander/V2_BattleCmd_SupportData.lua', sandbox())
local FireSafety = load(mod_lua .. 'AI/Commander/V2_BattleCmd_FireSafety.lua', sandbox())
local AirBalloon = load(mod_lua .. 'AI/Commander/V2_BattleCmd_AirBalloon.lua', sandbox())
local FireSupport = load(mod_lua .. 'AI/Commander/V2_BattleCmd_FireSupport.lua', sandbox())
local TankCoord = load(mod_lua .. 'AI/Commander/V2_BattleCmd_TankCoord.lua', sandbox())
local Prebattle = load(mod_lua .. 'AI/Commander/V2_BattleCmd_PrebattleSupport.lua', sandbox())
local Bridge = load(mod_lua .. 'AI/Commander/V2_BattleCmd_SupportBridge.lua', sandbox())
local UnitTraits = load(mod_lua .. 'AI/V2_Strategies/V2_AI_UnitTraits.lua', sandbox())
local UnitTraitsData = load(mod_lua .. 'V2/Mechanics/unit_traitsData.lua', sandbox())
UnitTraits.set_config(UnitTraitsData)

local Cfg = SupportData.build_config(Data)
local MODS = { core = Core, safety = FireSafety, air = AirBalloon }

local function make_full_techs()
    local t = {}
    for i = 1, #Cfg.scan_techs do
        t[Cfg.scan_techs[i]] = true
    end
    return t
end

local function make_guns()
    return {
        { id = 'L1', battery_class = 'light', x = 0, y = -6000, alive = true, busy = false, ready_at = 0 },
        { id = 'L2', battery_class = 'light', x = 1200, y = -6000, alive = true, busy = false, ready_at = 0 },
        { id = 'H1', battery_class = 'heavy', x = -1200, y = -6500, alive = true, busy = false, ready_at = 0 },
        { id = 'H2', battery_class = 'heavy', x = 1600, y = -6500, alive = true, busy = false, ready_at = 0 },
        { id = 'S1', battery_class = 'siege', x = 0, y = -8000, alive = true, busy = false, ready_at = 0 },
    }
end

local function make_smoke_req(id, wx, wy, fx, fy, tx, ty)
    return {
        id = id,
        kind = 'smoke_screen',
        x = wx,
        y = wy,
        watcher = { x = wx, y = wy },
        crossing_from = { x = fx, y = fy },
        crossing_to = { x = tx, y = ty },
    }
end

local function ok_receipts(cmds)
    local out = {}
    for i = 1, #cmds do
        out[i] = { cmd_index = i, kind = cmds[i].kind, ok = true }
    end
    return out
end

local function fail_receipts(cmds)
    local out = {}
    for i = 1, #cmds do
        out[i] = { cmd_index = i, kind = cmds[i].kind, ok = false, reason = 'engine_rejected' }
    end
    return out
end

local function step_and_commit(state, ctx)
    local cmds = FireSupport.step_desk(state, ctx, Cfg, MODS)
    FireSupport.commit_results(state, ctx.now or 0, cmds, ok_receipts(cmds), Cfg, Core)
    return cmds
end

-- 1. Unified Core/Data/Shell integration + single IntelStore + Save/Load round-trip.
local function test_unified_shell_intel_and_saveload()
    confirm(Cfg.priorities == Data.FIRE_PRIORITY, 'SupportData binds Data.FIRE_PRIORITY directly')
    confirm(Cfg.priorities.counter_balloon > Cfg.priorities.counter_mg, 'higher number = higher priority')
    confirm(Data.TECHS.air_balloon_bust == Cfg.aircraft.balloon_busting.tech, 'aligned balloon busting tech')
    confirm(Data.TECHS.air_harass == Cfg.aircraft.harassment.tech, 'aligned harassment tech')
    confirm(Data.TECHS.air_aa_spur == Cfg.balloon.aa_spur_tech, 'aligned AA spur tech')
    confirm(Cfg.discipline.ff_gas_radius == Data.GAS_FRIENDLY_SAFE_RADIUS_U, 'unified gas FF radius')
    confirm(Cfg.discipline.gas_min_supply == Data.GAS_MIN_SUPPLY, 'unified gas supply floor')
    confirm(Cfg.discipline.ff_he_open_radius == Data.HE_FRIENDLY_SAFE_RADIUS_U, 'unified HE FF radius')
    confirm(Core.weather_locked('Rain', Cfg.weather_lockouts.air), 'short weather key supported')
    confirm(
        Core.weather_locked({ TacticalRainAircraftLockout = true }, Cfg.weather_lockouts.air),
        'XML weather state table supported'
    )

    local snap = {
        observer_id = 10,
        trenches = {},
        own_trenches = {},
        own_companies = {},
        raw_enemies = {
            { id = 501, x = 0, y = 4000, kind = 'artillery', is_artillery = true, is_static = true },
        },
    }
    local cmd = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        seed = 1917,
        unit_traits = UnitTraits,
        support = { cfg = Cfg, fire_support = FireSupport, safety = FireSafety, air = AirBalloon },
        snapshot_fn = function()
            return snap
        end,
        vision_fn = function()
            return true, false, false
        end,
    })
    local ctx = { now = 10.0, log = function() end, note_valid_order = function() end }
    cmd.on_tick(ctx, 1.0, false)
    confirm(
        cmd.intel.contacts[501] and cmd.intel.contacts[501].is_artillery == true,
        'single IntelStore tracks arty'
    )

    -- Queue a request on Shell's single FireSupportDesk and step through Shell.step_fire_support.
    Core.fire_request(cmd.fire_desk, { id = 'sh_mg', kind = 'counter_mg', x = 2000, y = 2000, visible = true })
    local cmds = cmd.step_fire_support({
        now = 10.0,
        supply = 400,
        techs = make_full_techs(),
        guns = make_guns(),
        friendlies = {},
        visible_enemies = {},
    })
    confirm(#cmds == 2, 'fires queued counter_mg AND visual CB from single IntelStore')
    confirm(cmds[1].request_id == 'sh_mg', 'counter_mg (90) prioritized ahead of counter_battery (48)')
    confirm(#cmd.fire_desk.requests == 0, 'Shell fire_desk drained after step_fire_support')
    confirm(cmd.commit_fire_results(10.0, cmds, ok_receipts(cmds)) == 2)

    local saved = cmd.export_state()
    confirm(type(saved.support) == 'table' and saved.support.leases.H1 ~= nil, 'Shell exports support leases')
    local cmd2 = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        seed = 1,
        unit_traits = UnitTraits,
        support = { cfg = Cfg, fire_support = FireSupport, safety = FireSafety, air = AirBalloon },
    })
    confirm(cmd2.hydrate_state(saved))
    confirm(cmd2.support_state.leases.H1 and cmd2.support_state.leases.H1.locked_until_t == 90.0)
end

-- 2. Friendly-fire kinematic gate + aligned barrage lift (ZERO gap between lift=='fire' and FF).
local function test_ff_and_aligned_barrage_lift()
    local w_light = Cfg.weapons.light_suppress
    local w_roll = Cfg.weapons.rolling
    local vanguard_moving = { { id = 1, x = 0, y = 0, vx = 0, vy = 200, alive = true, trenched = false } }
    local ok_ff = FireSafety.check_friendly_fire(w_light, 0, 3000, vanguard_moving, Cfg, Core)
    confirm(not ok_ff, 'kinematic FF blocks shell where moving vanguard arrives during barrage')

    local ok_roll = FireSafety.check_friendly_fire(w_roll, 0, 5000, {
        { id = 2, x = 0, y = 7600, vx = 0, vy = 0, alive = true, trenched = false },
    }, Cfg, Core, 0.0)
    confirm(not ok_roll, 'rolling barrage checks all 4 steps for friendly fire')

    -- Sweep eta_s from 5 s to 40 s: whenever compute_barrage_lift returns 'fire', FF MUST allow!
    local _, _, active_s = FireSafety.compute_ff_bounds(w_light, Cfg.discipline)
    local hazard_r = math.max(w_light.ff_open_radius, w_light.radius + 150.0)
    local saw_lift, saw_fire, saw_hold = false, false, false
    for eta = 5, 40 do
        local dist_c = hazard_r + eta * 200.0
        local van = { id = 1, x = 0, y = 0, vx = 0, vy = 200, alive = true, trenched = false }
        local tgt = { x = 0, y = dist_c }
        local lift = FireSafety.compute_barrage_lift(van, tgt, w_light, 200, Cfg, Core)
        if lift.action == 'lift' then
            saw_lift = true
            confirm(eta <= active_s, 'lift only triggers within active projection window')
        elseif lift.action == 'fire' then
            saw_fire = true
            local ff_ok = FireSafety.check_friendly_fire(w_light, tgt.x, tgt.y, { van }, Cfg, Core)
            confirm(ff_ok, 'zero gap: lift==fire MUST pass check_friendly_fire at eta=' .. tostring(eta))
        elseif lift.action == 'hold' then
            saw_hold = true
        end
    end
    confirm(saw_lift and saw_fire and saw_hold, 'lift/fire/hold sweep covers all three regimes')
end

-- 3. Same-beat heavy split + double-tap protection + battery-class fallbacks + lease persistence.
local function test_heavy_split_fallbacks_and_lease_persistence()
    local st = FireSupport.new_state()
    local techs = make_full_techs()
    -- Two heavy requests at the SAME trench on the SAME beat: 2nd splits by 420 u and fires!
    local cmds = step_and_commit(st, {
        now = 10.0,
        supply = 400,
        techs = techs,
        guns = make_guns(),
        friendlies = {},
        visible_enemies = {},
        requests = {
            { id = 'mg_a', kind = 'counter_mg', x = 0, y = 2000, visible = true, trench_facing = 90 },
            { id = 'mg_b', kind = 'counter_mg', x = 0, y = 2000, visible = true, trench_facing = 90 },
        },
    })
    confirm(#cmds == 2, 'heavy split fires 2nd heavy on same beat without false double-tap rejection')
    confirm(
        Core.dist(cmds[1].x, cmds[1].y, cmds[2].x, cmds[2].y) >= 400.0,
        '2nd heavy strike offset ~420 u along trench line'
    )
    -- A 3rd strike at the exact same spot with no trench_facing is blocked by double-tap.
    local cmds_dup = step_and_commit(st, {
        now = 12.0,
        supply = 400,
        techs = techs,
        guns = {
            { id = 'H3', battery_class = 'heavy', x = 0, y = -6500, alive = true, busy = false, ready_at = 0 },
        },
        friendlies = {},
        visible_enemies = {},
        requests = { { id = 'mg_dup', kind = 'counter_mg', x = 0, y = 2000, visible = true } },
    })
    confirm(#cmds_dup == 0, 'unsplit duplicate strike within 20 s blocked by double-tap')

    local function single_heavy_ctx(t, req)
        return {
            now = t,
            supply = 400,
            techs = techs,
            guns = {
                {
                    id = 'H1',
                    battery_class = 'heavy',
                    x = 0,
                    y = -6500,
                    alive = true,
                    busy = false,
                    ready_at = 0,
                },
            },
            friendlies = {},
            visible_enemies = {},
            requests = { req },
        }
    end

    -- Committed cooldown leases MUST NOT be wiped on the next tick when enemies vacate (e.g. wire_breach / CB).
    local st_lease = FireSupport.new_state()
    local c1 = step_and_commit(
        st_lease,
        single_heavy_ctx(20.0, { id = 'wb1', kind = 'wire_breach', x = 0, y = 1000, revealed_work = true })
    )
    confirm(#c1 == 1 and st_lease.leases.H1 ~= nil)
    -- Next tick (t=25) with zero visible enemies: H1 stays leased on its 80 s cooldown!
    local c2 = step_and_commit(
        st_lease,
        single_heavy_ctx(25.0, { id = 'mg_other', kind = 'counter_mg', x = 4000, y = 1000, visible = true })
    )
    confirm(#c2 == 0 and st_lease.leases.H1 ~= nil, 'committed cooldown lease survives vacated target')

    -- Battery-class fallback: pin_target uses heavy_area when only heavy guns are free.
    local st_fb1 = FireSupport.new_state()
    local c_pin_h = step_and_commit(
        st_fb1,
        single_heavy_ctx(10.0, { id = 'pin1', kind = 'pin_target', x = 0, y = 1500, visible = true })
    )
    confirm(
        #c_pin_h == 1 and c_pin_h[1].weapon == 'heavy_area',
        'pin_target falls back to heavy when no light gun free'
    )

    -- Battery-class fallback: counter_mg & anti_clump fall back to light_suppress when only light guns are free.
    local st_fb2 = FireSupport.new_state()
    local c_mg_l = step_and_commit(st_fb2, {
        now = 10.0,
        supply = 400,
        techs = techs,
        guns = {
            { id = 'L1', battery_class = 'light', x = 0, y = -6000, alive = true, busy = false, ready_at = 0 },
            {
                id = 'L2',
                battery_class = 'light',
                x = 500,
                y = -6000,
                alive = true,
                busy = false,
                ready_at = 0,
            },
        },
        friendlies = {},
        visible_enemies = {},
        requests = {
            { id = 'mg1', kind = 'counter_mg', x = 0, y = 1500, visible = true },
            { id = 'clump1', kind = 'anti_clump', x = 3000, y = 1500, visible = true },
        },
    })
    confirm(#c_mg_l == 2 and c_mg_l[1].weapon == 'light_suppress' and c_mg_l[2].weapon == 'light_suppress')
end

-- 3b. Lease enforcement for nil & repeated deterministic request IDs + offensive bombing_run fallback.
local function test_lease_ids_and_bombing_fallback()
    local techs = make_full_techs()
    local st_nil = FireSupport.new_state()
    local one_h = {
        { id = 'H1', battery_class = 'heavy', x = 0, y = -6500, alive = true, busy = false, ready_at = 0 },
    }
    local c_nil1 = step_and_commit(st_nil, {
        now = 10.0,
        supply = 400,
        techs = techs,
        guns = one_h,
        friendlies = {},
        visible_enemies = {},
        requests = { { kind = 'counter_mg', x = 0, y = 2000, visible = true } },
    })
    confirm(#c_nil1 == 1 and st_nil.leases.H1 ~= nil)
    local c_nil2 = step_and_commit(st_nil, {
        now = 15.0,
        supply = 400,
        techs = techs,
        guns = one_h,
        friendlies = {},
        visible_enemies = {},
        requests = { { kind = 'counter_mg', x = 3000, y = 2000, visible = true } },
    })
    confirm(#c_nil2 == 0, 'un-IDd request must not bypass committed cooldown lease')

    local st_det = FireSupport.new_state()
    local two_h = {
        { id = 'H1', battery_class = 'heavy', x = 0, y = -6500, alive = true, busy = false, ready_at = 0 },
        { id = 'H2', battery_class = 'heavy', x = 400, y = -6500, alive = true, busy = false, ready_at = 0 },
    }
    local det_req = { id = 'def_at_99', kind = 'anti_tank', x = 0, y = 2000, visible = true }
    local c_d1 = step_and_commit(st_det, {
        now = 10.0,
        supply = 400,
        techs = techs,
        guns = two_h,
        friendlies = {},
        visible_enemies = {},
        requests = { det_req },
    })
    local c_d2 = step_and_commit(st_det, {
        now = 35.0,
        supply = 400,
        techs = techs,
        guns = two_h,
        friendlies = {},
        visible_enemies = {},
        requests = { det_req },
    })
    confirm(#c_d1 == 1 and #c_d2 == 1)
    confirm(
        c_d1[1].gun_id == 'H1' and c_d2[1].gun_id == 'H2',
        'repeated deterministic ID fails over to free gun'
    )

    -- Offensive bombing_run fallback fires when all artillery guns are absent/busy (incl. counter_battery).
    local st_bomb = FireSupport.new_state()
    local c_bomb = step_and_commit(st_bomb, {
        now = 40.0,
        supply = 800,
        air_wings = 2,
        is_offense = true,
        is_assaulting = true,
        techs = techs,
        guns = {},
        friendlies = {},
        visible_enemies = {},
        requests = {
            { id = 'cb_hard', kind = 'counter_battery', x = 0, y = 4000, confirmed = true, is_concrete = true },
        },
    })
    confirm(#c_bomb == 1 and c_bomb[1].kind == 'air_mission' and c_bomb[1].mission == 'bombing_run')
end

-- 4. Zero speculative commits: rejected engine commands leave zero leases/clouds/cooldowns/spend!
local function test_zero_speculative_commits_on_rejection()
    local st = FireSupport.new_state()
    local techs = make_full_techs()
    local ctx = {
        now = 30.0,
        supply = 500,
        purse_supply = 600,
        air_wings = 2,
        techs = techs,
        guns = make_guns(),
        balloon = { id = 'B1', exists = true, alive = true, raised = true, x = 0, y = -5000 },
        enemy_aircraft = { { id = 'EA1', role = 'BALLOON_BUSTING', x = 0, y = -2000, alive = true } },
        friendly_aa = {},
        friendlies = {},
        visible_enemies = {},
        requests = {
            make_smoke_req('smk1', 0, 1000, 0, -1000, 0, 600),
            { id = 'mg1', kind = 'counter_mg', x = 2500, y = 2500, visible = true },
        },
    }
    local cmds = FireSupport.step_desk(st, ctx, Cfg, MODS)
    confirm(#cmds >= 4, 'planned balloon retract + fighter cover + smoke + heavy')
    -- Before commit_results (and after rejected receipts), NO persistent leases/clouds/cooldowns/spend exist!
    confirm(next(st.leases) == nil, 'zero leases before confirmation')
    confirm(#st.smoke_clouds == 0 and #st.recent_strikes == 0, 'zero clouds/strikes before confirmation')
    confirm(
        next(st.air_cooldowns) == nil and #st.reactive_air_spend == 0,
        'zero air cooldown/spend before confirmation'
    )
    confirm(st.balloon.raised == true, 'balloon.raised still reflects observed world state')

    local committed = FireSupport.commit_results(st, 30.0, cmds, fail_receipts(cmds), Cfg, Core)
    confirm(committed == 0)
    confirm(next(st.leases) == nil and #st.smoke_clouds == 0 and #st.reactive_air_spend == 0)
    confirm(st.balloon.raised == true, 'rejected balloon toggle leaves balloon.raised unchanged')

    -- Re-running on next tick succeeds cleanly because no phantom locks were left behind!
    ctx.now = 31.0
    local retry = step_and_commit(st, ctx)
    confirm(#retry == #cmds and st.leases.L1 ~= nil and #st.smoke_clouds == 1 and st.balloon.raised == false)
end

-- 5. Smoke-on-ray + Gas discipline (`gas_cluster`, 260 floor, 1650 u FF, 4-tier FilterTech).
local function test_smoke_and_gas_discipline()
    local st = FireSupport.new_state()
    local techs = make_full_techs()
    local smk_ctx = {
        now = 10.0,
        supply = 200,
        techs = techs,
        guns = make_guns(),
        friendlies = {},
        visible_enemies = {},
        requests = { make_smoke_req('smk1', 0, 2000, 0, -500, 0, 500) },
    }
    local c1 = step_and_commit(st, smk_ctx)
    confirm(#c1 == 1 and c1[1].weapon == 'smoke' and c1[1].y > 0 and c1[1].y < 2000)
    smk_ctx.now = 25.0
    confirm(#step_and_commit(st, smk_ctx) == 0, 'deduplicates smoke while active cloud covers ray')

    local enemies = {
        { id = 1, x = 0, y = 2000, visible = true, alive = true, kind = 'infantry' },
        { id = 2, x = 300, y = 2100, visible = true, alive = true, kind = 'infantry' },
        { id = 3, x = -300, y = 1900, visible = true, alive = true, kind = 'infantry' },
    }
    -- Blocked below 260 Supply floor
    local ok_low = FireSafety.evaluate_gas(
        st,
        nil,
        20,
        { x = 0, y = 2000, kind = 'infantry' },
        enemies,
        {},
        techs,
        240,
        0,
        false,
        Cfg,
        Core
    )
    confirm(not ok_low, 'gas blocked below 260 Supply')
    -- Blocked when friendly within 1650 u
    local ok_ff = FireSafety.evaluate_gas(
        st,
        nil,
        20,
        { x = 0, y = 2000, kind = 'infantry' },
        enemies,
        { { id = 10, x = 0, y = 500, alive = true, trenched = true } },
        techs,
        400,
        0,
        false,
        Cfg,
        Core
    )
    confirm(not ok_ff, 'gas blocked within 1650 u of friendly even in trench')
    -- Tear gas blocked by FilterTech 1 when not assaulting; allowed when assaulting for morale break
    local tear_only = { TECH_MECH_GasShells = true }
    local ok_flt = FireSafety.evaluate_gas(
        st,
        nil,
        20,
        { x = 0, y = 2000, kind = 'infantry' },
        enemies,
        {},
        tear_only,
        400,
        1,
        false,
        Cfg,
        Core
    )
    confirm(not ok_flt, 'Tear gas refused vs FilterTech 1 when not assaulting')
    local ok_brk = FireSafety.evaluate_gas(
        st,
        nil,
        20,
        { x = 0, y = 2000, kind = 'infantry' },
        enemies,
        {},
        tear_only,
        400,
        1,
        true,
        Cfg,
        Core
    )
    confirm(ok_brk, 'gas permitted for morale break during assault')
    -- Canonical `gas_cluster` request fires through FireSupport.step_desk
    local gc = step_and_commit(st, {
        now = 20.0,
        supply = 400,
        techs = techs,
        guns = make_guns(),
        friendlies = {},
        visible_enemies = enemies,
        requests = { { id = 'g1', kind = 'gas_cluster', x = 0, y = 2000, visible = true } },
    })
    confirm(#gc == 1 and gc[1].weapon == 'gas', 'gas_cluster fires gas via unified priority contract')
end

-- 6. Balloon safety + lost-balloon Recon fallback when `balloon == nil` after `seen_alive`.
local function test_balloon_safety_and_lost_recon_fallback()
    local st = FireSupport.new_state()
    local techs = make_full_techs()
    local bal = { id = 'B1', exists = true, alive = true, raised = true, x = 0, y = -5000 }
    -- Recon does NOT retract balloon
    local c_rec = step_and_commit(st, {
        now = 10.0,
        supply = 400,
        air_wings = 2,
        techs = techs,
        balloon = bal,
        enemy_aircraft = { { id = 'R1', role = 'RECON', x = 0, y = -3000, alive = true } },
        friendly_aa = {},
    })
    confirm(#c_rec == 0 and st.balloon.seen_alive == true, 'Recon ignores balloon; seen_alive latched')

    -- Single Buster with covering AA: retracts balloon, lets AA screen without spending fighter
    local c_aa = step_and_commit(st, {
        now = 15.0,
        supply = 400,
        air_wings = 2,
        techs = techs,
        balloon = bal,
        enemy_aircraft = { { id = 'B1E', role = 'BALLOON_BUSTING', x = 0, y = -1500, alive = true } },
        friendly_aa = { { id = 'AA1', x = 500, y = -4800, alive = true, suppressed = false } },
    })
    confirm(#c_aa == 1 and c_aa[1].kind == 'balloon_toggle' and c_aa[1].target_raised == false)

    -- Balloon disappears (`balloon == nil`, as SupportBridge produces when dead object is drained):
    -- MUST latch `lost = true` and emit Recon to `silent_front_target` (NEVER blind (0, 0))!
    local c_no_front = step_and_commit(st, {
        now = 80.0,
        supply = 400,
        air_wings = 2,
        techs = techs,
        balloon = nil,
        enemy_aircraft = {},
    })
    confirm(
        #c_no_front == 0 and st.balloon.lost == true,
        'balloon==nil after seen_alive latches lost; no blind (0,0) Recon'
    )

    local c_front = step_and_commit(st, {
        now = 85.0,
        supply = 400,
        air_wings = 2,
        techs = techs,
        balloon = nil,
        enemy_aircraft = {},
        silent_front_target = { x = 1800, y = 2600 },
    })
    confirm(#c_front == 1 and c_front[1].kind == 'air_mission' and c_front[1].mission == 'recon')
    confirm(c_front[1].x == 1800 and c_front[1].y == 2600, 'lost-balloon Recon targets active front, not (0,0)')
end

-- 7. Tank coordination: leash, pinned standoff, 4000 u field-cannon standoff, AT defence.
local function test_tank_coordination_and_field_cannon_standoff()
    local target = { x = 0, y = 3000 }
    -- Field cannon (`is_fort = false`, `range_u = nil`) MUST use 4000 u base range -> standoff >= 4450 u!
    local field_cannon = {
        id = 'FC1',
        x = 0,
        y = 3000,
        facing = 270,
        is_fort = false,
        visible = true,
        alive = true,
        suppressed = false,
    }
    local orders, reqs = TankCoord.step_attack_tanks({
        axis_target = target,
        tanks = { { id = 'T1', x = 0, y = 0, alive = true } },
        escorts = { { id = 'I1', x = 0, y = -200, alive = true, suppressed = false } },
        spotted_at_guns = { field_cannon },
    }, Cfg, Core)
    confirm(#orders == 1 and orders[1].action == 'hold_outside_at')
    local standoff_d = Core.dist(orders[1].x, orders[1].y, field_cannon.x, field_cannon.y)
    confirm(
        standoff_d >= 4550.0,
        'field cannon standoff must clear 4000 u + 450 u margin (got ' .. tostring(standoff_d) .. ')'
    )
    confirm(#reqs == 1 and reqs[1].kind == 'counter_mg', 'queues fire request to clear field cannon')

    -- Fort cannon (`is_fort = true`, `range_u = nil`) uses 2400 u base range -> standoff ~3000 u
    local fort_cannon =
        { id = 'FT1', x = 0, y = 3000, is_fort = true, visible = true, alive = true, suppressed = false }
    local f_orders = TankCoord.step_attack_tanks({
        axis_target = target,
        tanks = { { id = 'T1', x = 0, y = 1000, alive = true } },
        escorts = { { id = 'I1', x = 0, y = 800, alive = true, suppressed = false } },
        spotted_at_guns = { fort_cannon },
    }, Cfg, Core)
    local fort_d = Core.dist(f_orders[1].x, f_orders[1].y, fort_cannon.x, fort_cannon.y)
    confirm(fort_d >= 2950.0 and fort_d <= 3050.0, 'fort cannon uses 2400 u + margin standoff')

    -- Anti-tank defence: lone tank weight 0.25x, no flag-strip / HQ panic; escorted tank splits fire
    local assess, def_reqs = TankCoord.step_defense_anti_tank({
        visible_enemies = {
            { id = 'ET1', x = 0, y = 1000, visible = true, alive = true, is_tank = true },
            { id = 'ET2', x = 5000, y = 1000, visible = true, alive = true, is_tank = true },
            { id = 'EI1', x = 5200, y = 900, visible = true, alive = true, kind = 'infantry' },
        },
    }, Cfg, Core)
    confirm(
        #assess == 2
            and assess[1].is_lone
            and assess[1].garrison_weight == 0.25
            and not assess[1].allow_hq_scramble
    )
    confirm((not assess[2].is_lone) and assess[2].garrison_weight == 1.0 and #def_reqs == 3)
end

-- 8. Pre-battle support: separated support_reserve_floor (balloon/AA at 500 Supply) vs surplus bombardment + mines off.
local function test_prebattle_support_and_mines_off()
    local techs = make_full_techs()
    local works = {
        { id = 'w1', kind = 'trench', x = 0, y = 2000 },
        { id = 'w2', kind = 'mg', x = 600, y = 2000 },
        { id = 'w3', kind = 'trench', x = -600, y = 2000 },
        { id = 'w4', kind = 'wire', x = 0, y = 1400 },
    }
    -- At 500 Supply: refuses surplus bombardment (needs >=1050 & 850 floor), MUST buy balloon (150) AND AA (18)!
    local mid_plan = Prebattle.plan_prebattle({
        supply = 500,
        is_offense = true,
        siege_count = 1,
        techs = techs,
        weather = {},
        balloon_allowed = true,
        has_balloon = false,
        revealed_enemy_works = works,
        battery_sites = {
            { id = 's1', x = -3000, y = -6000 },
            { id = 's2', x = -2800, y = -6000 },
            { id = 's3', x = 2900, y = -6000 },
        },
        batteries_to_place = 2,
    }, Cfg, Core)
    confirm(mid_plan.bombardment.days == 0, 'no surplus bombardment at 500 Supply')
    confirm(mid_plan.undermine.place == false and mid_plan.undermine.reason == 'undermine_in_battle_only')
    confirm(mid_plan.buy_balloon == true, 'balloon bought at 500 Supply using support_reserve_floor (250)')
    confirm(mid_plan.buy_aa_spur == true, 'AA spur bought after balloon (350 - 18 = 332 >= 250 floor)')
    confirm(
        #mid_plan.battery_sites == 2
            and Core.dist(mid_plan.battery_sites[1].x, 0, mid_plan.battery_sites[2].x, 0) >= 2400
    )

    -- At 1200 Supply: queues 2 days of bombardment while preserving >= 850 floor
    local rich_plan = Prebattle.plan_prebattle({
        supply = 1200,
        is_offense = true,
        siege_count = 1,
        techs = techs,
        weather = {},
        balloon_allowed = false,
        revealed_enemy_works = works,
    }, Cfg, Core)
    confirm(rich_plan.bombardment.days == 2 and rich_plan.bombardment.cost == 180)
end

local function build_bridge_api(p1, own_objs, foe_objs, calls, flags)
    return {
        PGGame = {
            -- Intentionally NO Get_Object_By_ID (matches build 17044257 tactical AI VM)!
            Is_Object_Valid = function(r)
                return type(r) == 'table' and r.dead ~= true
            end,
            Is_Object_State_String_Valid = function(st)
                return type(st) == 'string' and EngineMocks.VALID_OBJECT_STATES[st] == true
            end,
            Is_Object_In_State = function(r, st)
                EngineMocks.assert_valid_object_state(st)
                return type(r.states) == 'table' and r.states[st] or nil
            end,
            Get_Object_ID = function(r)
                return r.id
            end,
            Get_Object_X = function(r)
                return r.x
            end,
            Get_Object_Y = function(r)
                return r.y
            end,
            Get_Object_Facing = function(r)
                return r.facing or 90
            end,
            Get_Object_Type_Name = function(r)
                return r.name or ''
            end,
            Get_Object_Classification = function(r)
                return r.class or 'Building'
            end,
            Get_Object_Owner_Player = function(r)
                return r.owner
            end,
            Get_Player_Currency = function(p)
                return p.currency or 0
            end,
            Get_Player_Faction = function(p)
                return p.faction or 'Faction1'
            end,
            Get_Object_Attribute_Value = function(p, a)
                return (p.attrs and p.attrs[a]) or 0
            end,
            Can_Player_Build_Structure = function(_, obj_type)
                if flags.cannot_build_type == obj_type then
                    return false
                end
                return true
            end,
            Get_Trench_Occupied_By_Company = function(o)
                return type(o) == 'table' and o.trench or nil
            end,
            Create_ObjectSet = function()
                return {}
            end,
            Collect_Player_Objects = function(oset, p)
                local src = (p == p1) and own_objs or foe_objs
                for i = 1, #src do
                    oset[#oset + 1] = src[i]
                end
            end,
            ObjectSet_Values = function(oset)
                local i = 0
                return function()
                    i = i + 1
                    return oset[i]
                end
            end,
            Register_Object_Signal = function()
                return true
            end,
        },
        PGServer = {
            Can_See_Position = function(_, _, y)
                return y <= 3000
            end,
            Can_Ability_Target_Position = function()
                return true
            end,
            Use_Ability_Item_With_Target_Position = function(ref, ability, x, y, facing)
                calls.arty[#calls.arty + 1] = { id = ref.id, ability = ability, x = x, y = y, facing = facing }
                return not flags.reject_arty
            end,
            Use_Ability_Item_With_No_Target = function(ref, ability)
                calls.toggle[#calls.toggle + 1] = { id = ref.id, ability = ability }
                if flags.reject_toggle then
                    return false
                end
                ref.states.IsDeployed = not ref.states.IsDeployed
                return true
            end,
            Create_Reinforcement = function(_, mtype, x, y, _, fail_reason)
                calls.reinforce[#calls.reinforce + 1] = { mtype = mtype, x = x, y = y }
                fail_reason[0] = 'ok'
                return { id = 999 }
            end,
            Queue_Pre_Battle_Artillery_Event = function(_, days)
                calls.prebattle[#calls.prebattle + 1] = days
                return true
            end,
        },
        PreBattleManager = {
            SpawnAsset = function(_, _, asset, persisted)
                calls.undermine = calls.undermine or {}
                calls.undermine[#calls.undermine + 1] = {
                    obj_type = asset.ObjectType,
                    x = asset.Position and asset.Position.X or 0,
                    y = asset.Position and asset.Position.Y or 0,
                    facing = asset.Facing or 0,
                    persisted = persisted == true,
                }
                if flags.reject_undermine then
                    return nil, 'rejected', 0
                end
                return { id = 888, name = asset.ObjectType }, nil, 0
            end,
        },
    }
end

local function assert_bridge_guns_and_fog(ctx)
    confirm(#ctx.guns == 4, '3 stock artillery companies + HQ SpawnObject siege caster')
    confirm(ctx.balloon.id == 14, 'balloon not overwritten by truck, spur, or fighter')
    local by_gun = {}
    for i = 1, #ctx.guns do
        by_gun[ctx.guns[i].id] = ctx.guns[i].battery_class
    end
    confirm(by_gun[10] == 'heavy', 'howitzer classified heavy')
    confirm(by_gun[11] == 'light', 'French 75 classified light')
    confirm(by_gun[12] == 'heavy', 'BL60 classified heavy')
    confirm(by_gun[18] == 'siege', 'HQ SpawnObject exposed as off-map siege caster')
    for i = 1, #ctx.revealed_enemy_works do
        local wid = ctx.revealed_enemy_works[i].id
        confirm(wid ~= 26 and wid ~= 27 and wid ~= 28, 'hidden enemy work must never leak')
    end
end

local function assert_bridge_balloon_and_enemies(by_vis)
    confirm(by_vis[20].is_tank == true, 'stock WHIPPET classified as tank via UnitTraits')
    confirm(by_vis[21].is_tank == true, 'modded OTT tank classified as tank via UnitTraits')
    confirm(by_vis[22].kind == 'mortar', 'TRENCH_SPUR_MORTAR classified as mortar')
    confirm(by_vis[23].kind == 'at_gun' and by_vis[23].is_fort == true, 'fort at_gun')
    confirm(by_vis[24].kind == 'at_gun' and by_vis[24].is_fort == false, 'field at_gun')
    confirm(by_vis[29].is_balloon == true and by_vis[29].raised == false, 'lowered balloon keeps raised=false')
    confirm(
        by_vis[30].is_balloon == false and by_vis[30].is_aircraft == true,
        'enemy balloon buster is aircraft'
    )
end

local function assert_bridge_fog_and_traits(ctx)
    assert_bridge_guns_and_fog(ctx)
    local by_vis = {}
    for i = 1, #ctx.visible_enemies do
        by_vis[ctx.visible_enemies[i].id] = ctx.visible_enemies[i]
    end
    confirm(by_vis[25] == nil, 'IsInBrush infantry excluded from visible_enemies')
    confirm(by_vis[26] == nil, 'hidden fort cannon excluded')
    confirm(by_vis[27] == nil, 'hidden trench excluded')
    confirm(by_vis[28] == nil, 'hidden wire excluded')
    assert_bridge_balloon_and_enemies(by_vis)
end

local function assert_bridge_execution(api, rt, p1, calls, flags)
    flags.reject_toggle = true
    flags.reject_arty = true
    local n_fail, res_fail, any_fail = Bridge.execute_commands(api, rt, p1, {
        {
            kind = 'artillery_fire',
            gun_id = 11,
            weapon = 'light_suppress',
            ability = Cfg.weapons.light_suppress.ability,
            x = 0,
            y = 2000,
        },
        { kind = 'balloon_toggle', balloon_id = 14, target_raised = false },
    }, Cfg)
    confirm(n_fail == 0 and not any_fail and res_fail[1].ok == false and res_fail[2].ok == false)

    flags.reject_toggle = false
    flags.reject_arty = false
    local n_ok, res_ok, any_ok = Bridge.execute_commands(api, rt, p1, {
        {
            kind = 'artillery_fire',
            gun_id = 11,
            weapon = 'rolling',
            ability = Cfg.weapons.rolling.ability,
            x = 0,
            y = 2000,
            facing = 15.0,
        },
        {
            kind = 'artillery_fire',
            gun_id = 10,
            weapon = 'heavy_area',
            ability = Cfg.weapons.heavy_area.ability,
            x = 0,
            y = 2000,
            facing = 0.0,
        },
        { kind = 'balloon_toggle', balloon_id = 14, target_raised = false },
        { kind = 'air_mission', mission = 'recon', role = 'RECON', x = 500, y = 1800, cost = 15 },
    }, Cfg)
    confirm(n_ok == 4 and any_ok and res_ok[1].ok and res_ok[2].ok and res_ok[3].ok and res_ok[4].ok)
    confirm(calls.arty[2].facing == 15.0, 'rolling barrage passes 5th facing arg')
    confirm(calls.arty[3].facing == nil, 'non-rolling passes nil 5th arg')
    confirm(calls.reinforce[1].mtype == 'COMPANY_AIRCRAFT_BRITISH_RECON')

    local ok_late =
        Bridge.execute_prebattle(api, p1, { bombardment = { days = 2 } }, 'GAME_PHASE_TACTICAL_BATTLE')
    confirm(not ok_late, 'pre-battle bombardment refused once tactical battle started')
    local ok_pre = Bridge.execute_prebattle(api, p1, { bombardment = { days = 2 } }, 'GAME_PHASE_PRE_BATTLE')
    confirm(ok_pre and calls.prebattle[1] == 2)
end

-- 9. Strict build-17044257 SupportBridge calling convention + Fog + UnitTraits + Invalid-State Guard.
local function test_build_17044257_bridge_fog_and_unit_traits()
    UnitTraits.register_traits({
        COMPANY_OTT_CUSTOM_TANK = { role = 'tank', class = 'tank', tags = { wire_crusher = true } },
    })
    local p1 = {
        id = 100,
        valid = true,
        currency = 500,
        faction = 'Faction1',
        states = {
            TECH_MECH_OrdersSmokeRounds = true,
            TECH_MECH_OrdersRollingBarrage = true,
            TECH_AIRSUP_FlightTech_1 = true,
            TECH_AIRSUP_MissionBalloon = true,
        },
        attrs = { AircraftWingBritishCount = 2, ArtilleryCompanySiegeCount = 1 },
    }
    local p2 = { id = 200, valid = true, currency = 400, faction = 'Faction2', states = {}, attrs = {} }
    local own_objs = {
        {
            id = 10,
            owner = p1,
            class = 'Company',
            name = 'COMPANY_ARTY_GERMAN_HOWITZER_00',
            x = -1000,
            y = -6000,
            states = { AR_TYPE_ARTILLERY_HEAVY = true },
        },
        {
            id = 11,
            owner = p1,
            class = 'Company',
            name = 'COMPANY_ARTY_FRENCH_75',
            x = 500,
            y = -6000,
            states = { AR_TYPE_ARTILLERY_LIGHT = true },
        },
        {
            id = 12,
            owner = p1,
            class = 'Company',
            name = 'COMPANY_ARTY_BRITISH_BL60',
            x = 1500,
            y = -6000,
            states = {},
        },
        {
            id = 13,
            owner = p1,
            class = 'Company',
            name = 'COMPANY_INFANTRY_BRITISH_00',
            x = 0,
            y = -2000,
            states = {},
        },
        {
            id = 14,
            owner = p1,
            class = 'Building',
            name = 'OBSERVATION_BALLOON_BRITISH',
            x = 0,
            y = -5000,
            states = { IsDeployed = true },
        },
        {
            id = 15,
            owner = p1,
            class = 'Building',
            name = 'BALLOON_SUPPORT_TRUCK_BRITISH',
            x = 50,
            y = -5000,
            states = {},
        },
        {
            id = 16,
            owner = p1,
            class = 'Building',
            name = 'TRENCH_SPUR_OBS_BALLOON_00',
            x = 100,
            y = -5000,
            states = {},
        },
        {
            id = 17,
            owner = p1,
            class = 'Company',
            name = 'COMPANY_AIRCRAFT_BRITISH_BALLOON_BUSTING',
            x = 0,
            y = 0,
            states = { AR_TYPE_AIRCRAFT = true },
        },
        {
            id = 18,
            owner = p1,
            class = 'Building',
            name = 'STRUCTURE_FACTION1_HQ_00_SPAWN_OBJECT',
            x = 0,
            y = -8000,
            states = {},
        },
    }
    local foe_objs = {
        {
            id = 20,
            owner = p2,
            class = 'Company',
            name = 'COMPANY_TANK_BRITISH_WHIPPET',
            x = 0,
            y = 2000,
            states = {},
        },
        {
            id = 21,
            owner = p2,
            class = 'Company',
            name = 'COMPANY_OTT_CUSTOM_TANK',
            x = 200,
            y = 2000,
            states = {},
        },
        {
            id = 22,
            owner = p2,
            class = 'Building',
            name = 'TRENCH_SPUR_MORTAR_GERMAN_00',
            x = 400,
            y = 2000,
            states = {},
        },
        {
            id = 23,
            owner = p2,
            class = 'Building',
            name = 'TURRET_FORT_CANNON_GERMAN_00',
            x = 600,
            y = 2000,
            facing = 270,
            states = {},
        },
        {
            id = 24,
            owner = p2,
            class = 'Building',
            name = 'TURRET_FIELD_CANNON_00',
            x = 800,
            y = 2000,
            facing = 270,
            states = {},
        },
        {
            id = 25,
            owner = p2,
            class = 'Company',
            name = 'COMPANY_INFANTRY_GERMAN_00',
            x = 100,
            y = 1500,
            states = { IsInBrush = true },
        },
        {
            id = 26,
            owner = p2,
            class = 'Building',
            name = 'TURRET_FORT_CANNON_HIDDEN',
            x = 0,
            y = 5000,
            states = {},
        },
        {
            id = 27,
            owner = p2,
            class = 'Building',
            name = 'FIRING_TRENCH_HIDDEN',
            x = 300,
            y = 5000,
            states = {},
        },
        {
            id = 28,
            owner = p2,
            class = 'Building',
            name = 'GRID_PLACE_RAZORWIRE_HIDDEN',
            x = 600,
            y = 5000,
            states = {},
        },
        {
            id = 29,
            owner = p2,
            class = 'Building',
            name = 'OBSERVATION_BALLOON_GERMAN',
            x = -500,
            y = 2500,
            states = {},
        },
        {
            id = 30,
            owner = p2,
            class = 'Company',
            name = 'COMPANY_AIRCRAFT_GERMAN_BALLOON_BUSTING',
            x = -200,
            y = 2000,
            states = { AR_TYPE_AIRCRAFT = true },
        },
    }
    local calls = { arty = {}, toggle = {}, reinforce = {}, prebattle = {} }
    local flags = { reject_toggle = false, reject_arty = false }
    local api = build_bridge_api(p1, own_objs, foe_objs, calls, flags)

    for i = 1, #Cfg.scan_techs do
        EngineMocks.assert_valid_object_state(Cfg.scan_techs[i])
    end
    for i = 1, #Cfg.scan_weather do
        EngineMocks.assert_valid_object_state(Cfg.scan_weather[i])
    end

    local rt = Bridge.new_runtime()
    local bad_cfg = { scan_techs = { 'BogusUnknownState_ShouldNotAssert' }, scan_weather = {} }
    local bad_ctx = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 1.0, unit_traits = UnitTraits },
        bad_cfg
    )
    confirm(next(bad_ctx.techs) == nil, 'Is_Object_State_String_Valid blocks unknown enum before C++ assert')

    local ctx = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 10.0, dt = 1.0, unit_traits = UnitTraits },
        Cfg
    )
    assert_bridge_fog_and_traits(ctx)

    -- Lowered enemy balloon (29) and enemy balloon-buster (30) must NOT trigger counter_balloon
    -- (enemy balloon-buster triggers air_superiority intercept instead).
    local st_b = FireSupport.new_state()
    local no_bal_cmds = FireSupport.step_desk(st_b, ctx, Cfg, MODS)
    local has_cb, has_int = false, false
    for i = 1, #no_bal_cmds do
        if no_bal_cmds[i].mission == 'balloon_busting' or no_bal_cmds[i].request_kind == 'counter_balloon' then
            has_cb = true
        elseif no_bal_cmds[i].mission == 'air_superiority' then
            has_int = true
        end
    end
    confirm(not has_cb, 'no counter_balloon issued for lowered balloon or enemy fighter')
    confirm(has_int, 'enemy balloon-buster triggers air_superiority fighter intercept')

    -- Siege Artillery fires through HQ SpawnObject (id=18) when AdvArtillery tech & supply are met.
    ctx.supply = 900
    ctx.techs.TECH_MECH_AdvArtillery_1 = true
    ctx.visible_enemies = {}
    ctx.requests = {
        {
            id = 'hard_cl',
            kind = 'counter_mg',
            x = 600,
            y = 2000,
            visible = true,
            is_concrete = true,
            cluster_size = 2,
        },
    }
    local siege_cmds = FireSupport.step_desk(st_b, ctx, Cfg, MODS)
    confirm(#siege_cmds == 1 and siege_cmds[1].weapon == 'siege' and siege_cmds[1].gun_id == 18)
    local n_sg, res_sg = Bridge.execute_commands(api, rt, p1, siege_cmds, Cfg)
    confirm(n_sg == 1 and res_sg[1].ok == true and calls.arty[1].id == 18)
    calls.arty = {}

    confirm(Bridge.on_object_created(api, rt, p1, {
        Object = {
            id = 801,
            owner = p2,
            class = 'Company',
            name = 'BOMBER_GERMAN_GOTHA',
            x = 0,
            y = 0,
            states = {},
        },
    }, UnitTraits))
    confirm(Bridge.on_object_created(api, rt, p1, {
        Object = {
            id = 802,
            owner = p2,
            class = 'Company',
            name = 'RECON_BIPLANE_BRITISH',
            x = 0,
            y = 0,
            states = {},
        },
    }, UnitTraits))
    confirm(#rt.enemy_air == 2 and rt.enemy_air[1].role == 'BOMBING_RUN' and rt.enemy_air[2].role == 'RECON')

    assert_bridge_execution(api, rt, p1, calls, flags)
    UnitTraits.clear_registered_traits()
end

-- 10. Early-war (1914) zero-tech degradation: still operates cleanly with light/heavy HE only.
local function test_early_war_zero_tech_degradation()
    local st = FireSupport.new_state()
    local cmds = step_and_commit(st, {
        now = 15.0,
        supply = 200,
        air_wings = 0,
        techs = {},
        weather = {},
        guns = {
            { id = 'L1', battery_class = 'light', x = 0, y = -6000, alive = true, busy = false, ready_at = 0 },
            {
                id = 'H1',
                battery_class = 'heavy',
                x = 1000,
                y = -6500,
                alive = true,
                busy = false,
                ready_at = 0,
            },
        },
        friendlies = {},
        visible_enemies = {},
        requests = {
            make_smoke_req('smk_early', 0, 1000, 0, -500, 0, 500),
            { id = 'pin_early', kind = 'pin_target', x = 0, y = 2000, visible = true },
            { id = 'mg_early', kind = 'counter_mg', x = 2500, y = 2000, visible = true },
            { id = 'gas_early', kind = 'gas_cluster', x = 4000, y = 2000, visible = true },
        },
    })
    confirm(#cmds == 2, 'early war skips smoke/gas cleanly and fires light pin + heavy counter-MG')
    confirm(cmds[1].weapon == 'heavy_area' and cmds[2].weapon == 'light_suppress')
end

-- 11. Round 2 fault regressions: F07 (ID reuse velocity), F14 (quarter-path AT),
--     F15 (watcher-less smoke dedup), F18 (dead-cache pruning & decayed quiet-front recon).
local function count_keys(t)
    local n = 0
    for _ in pairs(t) do
        n = n + 1
    end
    return n
end

local function test_f07_f14_f15_f18_support_regressions()
    -- F14: long 12k u tank leg detects spotted Fort AT gun at quarter path (25%).
    local tk_orders, tk_reqs = TankCoord.step_attack_tanks({
        axis_target = { x = 0, y = 6000 },
        tanks = { { id = 1, x = 0, y = -6000, alive = true } },
        escorts = { { id = 2, x = 0, y = -5900, alive = true, suppressed = false } },
        spotted_at_guns = {
            { id = 99, x = 0, y = -3000, alive = true, visible = true, suppressed = false, is_fort = true },
        },
    }, Cfg, Core)
    confirm(tk_orders[1].action == 'hold_outside_at' and #tk_reqs == 1, 'F14: quarter-path AT gun detected')

    -- F15: watcher-less smoke_screen deduplicates across batteries and ticks until reapply margin.
    local st_smk = FireSupport.new_state()
    local fired_smk = 0
    local four_light = {}
    for g = 1, 4 do
        four_light[g] = { id = g, battery_class = 'light', x = 0, y = -6000, alive = true }
    end
    for tick = 0, 3 do
        local cmds = step_and_commit(st_smk, {
            now = tick * 2.0,
            supply = 500,
            air_wings = 0,
            techs = { TECH_MECH_OrdersSmokeRounds = true },
            guns = four_light,
            requests = { { id = 'smk_nw', kind = 'smoke_screen', x = 0, y = -1000 } },
            friendlies = {},
            visible_enemies = {},
        })
        fired_smk = fired_smk + #cmds
    end
    confirm(fired_smk == 1, 'F15: watcher-less smoke fires once, no 4-battery spam')

    -- F18: decayed (<0.20 confidence) contacts do not suppress quiet-front recon.
    local intel_q = Core.new_intel(Data)
    for i = 1, 4 do
        intel_q.contacts[i] = {
            id = i,
            x = 0,
            y = 2000,
            kind = 'company',
            is_static = false,
            last_seen_t = 10.0,
            confidence = 0.08,
        }
    end
    intel_q.last_enemy_seen_t = 10.0
    local q_cmds = FireSupport.step_desk(FireSupport.new_state(), {
        now = 150.0,
        supply = 500,
        air_wings = 2,
        techs = { TECH_AIRSUP_FlightTech_1 = true },
        guns = {},
        friendlies = {},
        visible_enemies = {},
        expected_enemy_cos = 6,
        silent_front_target = { x = 0, y = 2000 },
        intel = intel_q,
    }, Cfg, MODS)
    confirm(#q_cmds == 1 and q_cmds[1].kind == 'air_mission', 'F18: stale contacts do not block quiet recon')

    -- F07 + F18: SupportBridge ID reuse produces zero phantom velocity and prunes dead objects.
    local p1 = { id = 1, name = 'P1', faction = 'Faction2', currency = 500, states = {}, attrs = {} }
    local p2 = { id = 2, name = 'P2', faction = 'Faction1', currency = 500, states = {}, attrs = {} }
    local u1 = {
        id = 42,
        owner = p1,
        class = 'Company',
        name = 'COMPANY_INFANTRY_GERMAN',
        x = 5000,
        y = 5000,
        states = {},
    }
    local own_list = { u1 }
    local foe_list = {}
    local api = build_bridge_api(
        p1,
        own_list,
        foe_list,
        { arty = {}, toggle = {}, reinforce = {}, prebattle = {} },
        {}
    )
    local rt = Bridge.new_runtime()
    Bridge.collect_context(api, rt, p1, { p2 }, { now = 10.0, dt = 1.0, unit_traits = UnitTraits }, Cfg)
    own_list[1] = {
        id = 42,
        owner = p1,
        class = 'Company',
        name = 'COMPANY_INFANTRY_GERMAN',
        x = 0,
        y = -8000,
        states = {},
    }
    local ctx2 = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 11.0, dt = 1.0, unit_traits = UnitTraits },
        Cfg
    )
    confirm(ctx2.friendlies[1].vx == 0.0 and ctx2.friendlies[1].vy == 0.0, 'F07: recycled ID has 0 phantom vel')
    local ff_ok =
        FireSafety.check_friendly_fire(Cfg.weapons.heavy_area, -20000, -60000, ctx2.friendlies, Cfg, Core)
    confirm(ff_ok, 'F07: strike 60k u away not blocked by recycled ID')

    -- Kill all objects and sweep: dead IDs evicted from prev_pos, refs_by_id, trait_cache.
    own_list[1].states.Dead = true
    own_list[1] = nil
    Bridge.collect_context(api, rt, p1, { p2 }, { now = 12.0, dt = 1.0, unit_traits = UnitTraits }, Cfg)
    confirm(count_keys(rt.prev_pos) == 0, 'F18: prev_pos pruned after death')
    confirm(count_keys(rt.refs_by_id) == 0, 'F18: refs_by_id pruned after death')
    confirm(count_keys(rt.trait_cache) == 0, 'F18: trait_cache pruned after death')
end

local function assert_gap08_ff_fallback_and_stationary(api, rt, p1, p2, foe_objs, log)
    -- Untargetable led coords with FF-unsafe (base_x, base_y) MUST NOT export fallback onto friendlies.
    local ff_base_foe = {
        id = 34,
        owner = p2,
        class = 'Company',
        name = 'COMPANY_INFANTRY_GERMAN_00',
        x = 0,
        y = -1300,
        states = {},
    }
    foe_objs[#foe_objs + 1] = ff_base_foe
    api.PGServer.Find_Target_Company_Lead_Point = function(ref)
        if ref == ff_base_foe then
            return 0, 1500
        end
        return ref.x, ref.y
    end
    local can_target_calls = 0
    local reject_all_target = false
    api.PGServer.Can_Ability_Target_Position = function(_, _, x, y)
        can_target_calls = can_target_calls + 1
        if reject_all_target then
            return false
        end
        return y <= 1200 and x == x
    end
    local ctx_fb = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 13.0, dt = 1.0, unit_traits = UnitTraits },
        Cfg
    )
    ctx_fb.requests = { { id = 'p4', kind = 'pin_target', x = 0, y = -1300, target_id = 34, visible = true } }
    local cmds_fb = FireSupport.step_desk(FireSupport.new_state(), ctx_fb, Cfg, MODS)
    confirm(
        #cmds_fb == 1 and cmds_fb[1].led == true and cmds_fb[1].base_x == nil and cmds_fb[1].base_y == nil,
        'Gap 8 FF fallback: unsafe base_x/base_y stripped when enemy retreats away from friendlies'
    )
    local before_shots = #log.arty
    local n_fb, res_fb = Bridge.execute_commands(api, rt, p1, cmds_fb, Cfg)
    confirm(
        n_fb == 0 and res_fb[1].ok == false and #log.arty == before_shots,
        'Gap 8 FF fallback: untargetable led coords reject instead of firing onto friendlies at base_x/base_y'
    )

    -- Stationary Find_Target_Company_Lead_Point returning (x, y) keeps led=false (no redundant Can_Target).
    local stat_before = can_target_calls
    local ctx_st = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 14.0, dt = 1.0, unit_traits = UnitTraits },
        Cfg
    )
    ctx_st.requests = { { id = 'p5', kind = 'pin_target', x = 150, y = 1000, target_id = 30, visible = true } }
    local cmds_st = FireSupport.step_desk(FireSupport.new_state(), ctx_st, Cfg, MODS)
    confirm(
        #cmds_st == 1 and cmds_st[1].led == false and cmds_st[1].base_x == nil,
        'Gap 8 stationary: zero-motion engine lead keeps led=false'
    )
    reject_all_target = true
    Bridge.execute_commands(api, rt, p1, cmds_st, Cfg)
    confirm(
        (can_target_calls - stat_before) == 1,
        'Gap 8 stationary: single Can_Ability_Target_Position check with no redundant fallback'
    )
end

-- 12. Gap 8: moving-target lead (fog/brush/trenched-safe + canonical FireSafety FF + single Can_Target).
local function test_gap08_moving_target_lead_and_ff_guard()
    local p1 = { id = 1, name = 'P1', faction = 'Faction2', currency = 800, states = {}, attrs = {} }
    local p2 = { id = 2, name = 'P2', faction = 'Faction1', currency = 800, states = {}, attrs = {} }
    local gun = {
        id = 15,
        owner = p1,
        class = 'Company',
        name = 'COMPANY_ARTILLERY_LIGHT_GERMAN',
        x = 0,
        y = -4000,
        states = {},
    }
    local friend = {
        id = 20,
        owner = p1,
        class = 'Company',
        name = 'COMPANY_INFANTRY_GERMAN',
        x = 0,
        y = -2000,
        states = {},
    }
    local tr_foe = {
        id = 99,
        owner = p2,
        class = 'Building',
        name = 'FIRING_TRENCH_BASIC_00',
        x = 500,
        y = 1200,
        states = {},
    }
    local foe = {
        id = 30,
        owner = p2,
        class = 'Company',
        name = 'COMPANY_INFANTRY_BRITISH',
        x = 0,
        y = 1000,
        states = {},
    }
    local foe_fog = {
        id = 31,
        owner = p2,
        class = 'Company',
        name = 'COMPANY_INFANTRY_BRITISH',
        x = 0,
        y = 5000,
        states = {},
    }
    local foe_brush = {
        id = 32,
        owner = p2,
        class = 'Company',
        name = 'COMPANY_INFANTRY_BRITISH',
        x = 200,
        y = 1000,
        states = { IsInBrush = true },
    }
    local foe_tr = {
        id = 33,
        owner = p2,
        class = 'Company',
        name = 'COMPANY_INFANTRY_BRITISH',
        x = 500,
        y = 1200,
        trench = tr_foe,
        states = {},
    }
    local log = { arty = {}, toggle = {}, reinforce = {}, prebattle = {} }
    local foe_objs = { tr_foe, foe, foe_fog, foe_brush, foe_tr }
    local api = build_bridge_api(p1, { gun, friend }, foe_objs, log, {})
    local lead_queried_ids = {}
    local lead_x, lead_y = 320, 1200
    api.PGServer.Find_Target_Company_Lead_Point = function(ref, lead_s)
        lead_queried_ids[ref.id] = (lead_queried_ids[ref.id] or 0) + 1
        confirm(lead_s > 0, 'Find_Target_Company_Lead_Point called with positive delay')
        return lead_x, lead_y
    end
    local can_target_calls = 0
    local orig_can = api.PGServer.Can_Ability_Target_Position
    api.PGServer.Can_Ability_Target_Position = function(ref, ab, x, y)
        can_target_calls = can_target_calls + 1
        return orig_can(ref, ab, x, y)
    end
    local rt = Bridge.new_runtime()
    local ctx = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 10.0, dt = 1.0, unit_traits = UnitTraits },
        Cfg
    )
    confirm(lead_queried_ids[30] == 1, 'Gap 8: visible open company queried for lead')
    confirm(lead_queried_ids[31] == nil, 'Gap 8 fog: fogged company NEVER queried for lead')
    confirm(lead_queried_ids[32] == nil, 'Gap 8 brush: IsInBrush company NEVER queried for lead')
    confirm(lead_queried_ids[33] == nil, 'Gap 8 trench: trenched company NEVER queried for lead')

    ctx.requests = { { id = 'p1', kind = 'pin_target', x = 0, y = 1000, target_id = 30, visible = true } }
    local cmds = FireSupport.step_desk(FireSupport.new_state(), ctx, Cfg, MODS)
    confirm(
        #cmds == 1 and cmds[1].led == true and cmds[1].x == 320 and cmds[1].y == 1200,
        'Gap 8: aimed at led xy'
    )
    local n_ok, res = Bridge.execute_commands(api, rt, p1, cmds, Cfg)
    confirm(
        n_ok == 1 and res[1].led == true and can_target_calls == 1,
        'Gap 8: single Can_Target & fires led xy'
    )
    confirm(log.arty[1].x == 320 and log.arty[1].y == 1200, 'Gap 8: engine fired at led point')

    -- Canonical FireSafety guard: if lead shifts onto friendly company, keep safe original aim.
    lead_x, lead_y = 0, -1800
    local ctx_ff = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 11.0, dt = 1.0, unit_traits = UnitTraits },
        Cfg
    )
    ctx_ff.requests = { { id = 'p2', kind = 'pin_target', x = 0, y = 1000, target_id = 30, visible = true } }
    local cmds_ff = FireSupport.step_desk(FireSupport.new_state(), ctx_ff, Cfg, MODS)
    confirm(
        #cmds_ff == 1 and cmds_ff[1].led == false and cmds_ff[1].x == 0 and cmds_ff[1].y == 1000,
        'Gap 8 FF safe'
    )

    -- Kinematic fallback when Find_Target_Company_Lead_Point is absent.
    api.PGServer.Find_Target_Company_Lead_Point = nil
    foe.x, foe.y = 150, 1000
    local ctx_k = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 12.0, dt = 1.0, unit_traits = UnitTraits },
        Cfg
    )
    ctx_k.requests = { { id = 'p3', kind = 'pin_target', x = 150, y = 1000, target_id = 30, visible = true } }
    local cmds_k = FireSupport.step_desk(FireSupport.new_state(), ctx_k, Cfg, MODS)
    confirm(#cmds_k == 1 and cmds_k[1].led == true and cmds_k[1].x > 400, 'Gap 8: kinematic fallback leads')
    assert_gap08_ff_fallback_and_stationary(api, rt, p1, p2, foe_objs, log)
end

-- 13. Gap 4: Attack & Defence fire-support producers (`gas_cluster`, `anti_clump`, `trench_harass`, rolling).
local function test_gap04_fire_support_producers_and_rolling_barrage()
    local Attack = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Attack.lua', sandbox())
    local Defence = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Defence.lua', sandbox())
    local seen = {}
    local snap_atk = {
        t = 12.0,
        supply = 1200,
        own_hq = { id = 1, x = 0, y = -3000 },
        enemy_hq = { id = 2, x = 0, y = 3000 },
        own_flags = { { id = 3, x = 0, y = -2000 } },
        enemy_flags = { { id = 4, x = 0, y = 1500 } },
        own_trenches = { { id = 10, x = 0, y = -1500, cap = 2, free_slots = 1 } },
        enemy_trenches = {
            { id = 100, x = 0, y = 1000, tier = 1 },
            { id = 101, x = 100, y = 1300, tier = 1 },
        },
        own_companies = {
            { id = 20, x = 0, y = -1500, hp = 1.0, occupied_trench_id = 10 },
            { id = 21, x = 100, y = -1500, hp = 1.0 },
            { id = 22, x = -100, y = -1500, hp = 1.0 },
        },
        raw_enemies = {
            { id = 30, x = 0, y = 1000, kind = 'infantry', trenched = true },
            { id = 31, x = 60, y = 1020, kind = 'infantry', trenched = true },
            { id = 32, x = -50, y = 1010, kind = 'infantry', trenched = true },
        },
    }
    local atk_cmd = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        own_techs = {
            TECH_MECH_GasShells = true,
            TECH_MECH_OrdersRollingBarrage = true,
            TECH_AIRSUP_MissionHarrass = true,
        },
        snapshot_fn = function()
            return snap_atk
        end,
        vision_fn = function()
            return true
        end,
        step_plugin = Attack.step_attack,
    })
    for i = 1, 5 do
        local now = 12.0 + i * 3.0
        atk_cmd.on_tick({ now = now, log = function() end, note_valid_order = function() end }, 3.0, i == 1)
        for _, r in ipairs(atk_cmd.fire_desk.requests) do
            seen[r.kind] = true
            if r.kind == 'barrage_lift' and r.trenched and (r.deep_lines or 1) >= 2 then
                seen.rolling_eligible = true
            end
        end
    end
    confirm(seen.gas_cluster, 'Gap 4: Attack emits gas_cluster')
    confirm(seen.trench_harass, 'Gap 4: Attack emits trench_harass on soft enemy trench')
    confirm(
        seen.rolling_eligible,
        'Gap 4: Attack emits rolling-eligible barrage_lift (trenched + deep_lines>=2)'
    )

    -- Feed Attack requests into FireSupport with real XML techs -> must select gas, harassment, and rolling!
    local st = FireSupport.new_state()
    local cmds = FireSupport.step_desk(st, {
        now = 30.0,
        supply = 1200,
        is_offense = true,
        is_assaulting = true,
        air_wings = 2,
        techs = {
            TECH_MECH_GasShells = true,
            TECH_MECH_OrdersRollingBarrage = true,
            TECH_AIRSUP_MissionHarrass = true,
        },
        guns = {
            { id = 'L1', battery_class = 'light', x = 0, y = -3500, alive = true },
            { id = 'H1', battery_class = 'heavy', x = 200, y = -3800, alive = true },
        },
        friendlies = snap_atk.own_companies,
        visible_enemies = {
            { id = 30, x = 0, y = 1000, visible = true, alive = true, kind = 'infantry' },
            { id = 31, x = 60, y = 1020, visible = true, alive = true, kind = 'infantry' },
            { id = 32, x = -50, y = 1010, visible = true, alive = true, kind = 'infantry' },
        },
        requests = atk_cmd.fire_desk.requests,
    }, Cfg, MODS)
    local fired_weapons = {}
    for _, c in ipairs(cmds) do
        fired_weapons[c.weapon or c.mission or c.kind] = true
    end
    confirm(fired_weapons.rolling, 'Gap 4: FireSupport selects rolling barrage from Attack barrage_lift')
    confirm(fired_weapons.gas, 'Gap 4: FireSupport selects gas from Attack gas_cluster')
    confirm(fired_weapons.harassment, 'Gap 4: FireSupport selects harassment air from Attack trench_harass')

    -- Defence emits anti_clump (airburst) & gas_cluster on open advancing infantry clump.
    local snap_def = {
        t = 12.0,
        supply = 1200,
        own_hq = { id = 1, x = 0, y = -3000 },
        own_flags = { { id = 3, x = 0, y = -1200 } },
        enemy_flags = { { id = 4, x = 0, y = 2000 } },
        own_trenches = { { id = 10, x = 0, y = -1100, free_slots = 1 } },
        own_companies = { { id = 20, x = 0, y = -1100, hp = 1.0, occupied_trench_id = 10 } },
        raw_enemies = {
            { id = 30, x = 0, y = 700, kind = 'infantry' },
            { id = 31, x = 50, y = 720, kind = 'infantry' },
            { id = 32, x = -40, y = 690, kind = 'infantry' },
        },
    }
    local def_cmd = Shell.new(Data, Core, {
        side = 'def',
        role = 'defence',
        own_techs = { TECH_MECH_TimedExplShells = true, TECH_MECH_GasShells = true },
        snapshot_fn = function()
            return snap_def
        end,
        vision_fn = function()
            return true
        end,
        step_plugin = Defence.step_defence,
    })
    def_cmd.on_tick({ now = 15.0, log = function() end, note_valid_order = function() end }, 3.0, true)
    local def_seen = {}
    for _, r in ipairs(def_cmd.fire_desk.requests) do
        def_seen[r.kind] = true
    end
    confirm(def_seen.anti_clump and def_seen.gas_cluster, 'Gap 4: Defence emits anti_clump and gas_cluster')

    -- FF safety holds: close enemy clump at 700u from own trench is strictly blocked by FireSupport.
    local ff_cmds = FireSupport.step_desk(FireSupport.new_state(), {
        now = 20.0,
        supply = 1200,
        techs = { TECH_MECH_TimedExplShells = true, TECH_MECH_GasShells = true },
        guns = { { id = 'H1', battery_class = 'heavy', x = 0, y = -3800, alive = true } },
        friendlies = { { id = 20, x = 0, y = -1100, alive = true, trenched = true } },
        visible_enemies = {
            { id = 30, x = 0, y = -400, visible = true, alive = true, kind = 'infantry' },
            { id = 31, x = 50, y = -380, visible = true, alive = true, kind = 'infantry' },
            { id = 32, x = -40, y = -410, visible = true, alive = true, kind = 'infantry' },
        },
        requests = {
            { id = 'ac_close', kind = 'anti_clump', x = 0, y = -400, cluster_size = 3, trench_tier = 1 },
            { id = 'gc_close', kind = 'gas_cluster', x = 0, y = -400, cluster_size = 3 },
        },
    }, Cfg, MODS)
    confirm(#ff_cmds == 0, 'Gap 4 FF: FireSupport blocks close anti_clump & gas_cluster within FF radius')

    -- Fail-closed live validation: trench_harass rejected on fogged, L2, and L3/concrete trenches;
    -- anti_clump refuses 70-Supply airburst when live visible_enemies are actually entrenched.
    local hard_cmds = FireSupport.step_desk(FireSupport.new_state(), {
        now = 25.0,
        supply = 1200,
        is_offense = true,
        air_wings = 2,
        techs = {
            TECH_AIRSUP_MissionHarrass = true,
            TECH_MECH_TimedExplShells = true,
        },
        guns = { { id = 'H1', battery_class = 'heavy', x = 0, y = -3800, alive = true } },
        friendlies = {},
        revealed_enemy_works = {
            { id = 201, kind = 'trench', x = 0, y = 1000, trench_tier = 2, is_concrete = false },
            { id = 202, kind = 'trench', x = 400, y = 1000, trench_tier = 3, is_concrete = true },
        },
        visible_enemies = {
            { id = 301, x = 0, y = 1000, visible = true, alive = true, kind = 'infantry', trenched = true },
            { id = 302, x = 60, y = 1010, visible = true, alive = true, kind = 'infantry', trenched = true },
        },
        requests = {
            { id = 'h_fog', kind = 'trench_harass', x = 900, y = 1000, target_id = 200, trench_tier = 1 },
            { id = 'h_l2', kind = 'trench_harass', x = 0, y = 1000, target_id = 201, trench_tier = 1 },
            { id = 'h_l3', kind = 'trench_harass', x = 400, y = 1000, target_id = 202, trench_tier = 1 },
            { id = 'ac_tr', kind = 'anti_clump', x = 0, y = 1000, cluster_size = 2, trench_tier = 1 },
        },
    }, Cfg, MODS)
    for i = 1, #hard_cmds do
        confirm(hard_cmds[i].mission ~= 'harassment', 'Gap 4: no harassment on fogged/L2/L3 trench')
        confirm(hard_cmds[i].weapon ~= 'airburst', 'Gap 4: no 70-Supply airburst on entrenched defenders')
    end

    -- Decayed/fogged anti_clump contact (req.visible == nil and visible_enemies empty or far away) fails closed!
    local fog_clump_cmds = FireSupport.step_desk(FireSupport.new_state(), {
        now = 26.0,
        supply = 1200,
        techs = { TECH_MECH_TimedExplShells = true },
        guns = {
            { id = 'H1', battery_class = 'heavy', x = 0, y = -3800, alive = true },
            { id = 'L1', battery_class = 'light', x = 100, y = -3800, alive = true },
        },
        friendlies = {},
        visible_enemies = {},
        requests = {
            { id = 'ac_decayed', kind = 'anti_clump', x = 0, y = 1000, cluster_size = 3, trench_tier = 1 },
        },
    }, Cfg, MODS)
    confirm(#fog_clump_cmds == 0, 'Gap 4: decayed/fogged anti_clump fails closed (no airburst or blind HE)')

    -- Overhead aircraft or nearby artillery must NOT pad open infantry count for 70-Supply airburst.
    local air_pad_cmds = FireSupport.step_desk(FireSupport.new_state(), {
        now = 26.0,
        supply = 1200,
        techs = { TECH_MECH_TimedExplShells = true },
        guns = { { id = 'H1', battery_class = 'heavy', x = 0, y = -3800, alive = true } },
        friendlies = {},
        visible_enemies = {
            { id = 401, x = 0, y = 1000, visible = true, alive = true, kind = 'infantry' },
            { id = 402, x = 50, y = 1000, visible = true, alive = true, kind = 'aircraft', is_aircraft = true },
            {
                id = 403,
                x = -50,
                y = 1000,
                visible = true,
                alive = true,
                kind = 'artillery',
                is_artillery = true,
            },
        },
        requests = {
            { id = 'ac_airpad', kind = 'anti_clump', x = 0, y = 1000, cluster_size = 2, trench_tier = 1 },
        },
    }, Cfg, MODS)
    for i = 1, #air_pad_cmds do
        confirm(air_pad_cmds[i].weapon ~= 'airburst', 'Gap 4: aircraft/arty do not pad open_n for airburst')
    end

    -- SupportBridge classifies TRENCH_RESERVE_BUNKER as hard tier-3 concrete, rejecting trench_harass.
    local p1 = {
        id = 100,
        valid = true,
        currency = 1200,
        faction = 'Faction1',
        states = { TECH_AIRSUP_MissionHarrass = true },
        attrs = { AircraftWingBritishCount = 2 },
    }
    local p2 = { id = 200, valid = true, currency = 500, faction = 'Faction2', states = {}, attrs = {} }
    local foe_bunker = {
        id = 250,
        owner = p2,
        class = 'Building',
        name = 'TRENCH_RESERVE_BUNKER_01',
        x = 0,
        y = 1200,
        states = {},
    }
    local b_api = build_bridge_api(
        p1,
        {},
        { foe_bunker },
        { arty = {}, toggle = {}, reinforce = {}, prebattle = {} },
        {}
    )
    local b_ctx = Bridge.collect_context(
        b_api,
        Bridge.new_runtime(),
        p1,
        { p2 },
        { now = 30.0, dt = 1.0, is_offense = true, unit_traits = UnitTraits },
        Cfg
    )
    confirm(
        #b_ctx.revealed_enemy_works == 1
            and b_ctx.revealed_enemy_works[1].trench_tier == 3
            and b_ctx.revealed_enemy_works[1].is_concrete == true,
        'Gap 4: TRENCH_RESERVE_BUNKER classified as tier 3 concrete'
    )
    b_ctx.requests = {
        { id = 'h_bunk', kind = 'trench_harass', x = 0, y = 1200, target_id = 250, trench_tier = 1 },
    }
    local bunk_cmds = FireSupport.step_desk(FireSupport.new_state(), b_ctx, Cfg, MODS)
    confirm(#bunk_cmds == 0, 'Gap 4: trench_harass refuses TRENCH_RESERVE_BUNKER')
end

-- 14. Gap 2 Fighters: Air Superiority launches on hostile aircraft without balloon, respects AA screen & rain.
local function test_gap02_air_intercept_without_balloon()
    local st = FireSupport.new_state()
    local cmds = FireSupport.step_desk(st, {
        now = 45.0,
        supply = 800,
        purse_supply = 1000,
        is_offense = false,
        air_wings = 2,
        balloon = nil,
        techs = { TECH_AIRSUP_FlightTech_1 = true },
        enemy_aircraft = {
            { id = 901, role = 'BOMBING_RUN', x = 200, y = -1000, alive = true },
        },
        guns = {},
        friendlies = {},
        visible_enemies = {},
        requests = {},
    }, Cfg, MODS)
    confirm(
        #cmds == 1 and cmds[1].kind == 'air_mission' and cmds[1].role == 'AIR_SUPERIORITY',
        'Gap 2: fighters intercept hostile bomber even without balloon'
    )
    -- AA-screened balloon owns single balloon-buster threat (no duplicate air_intercept fighter).
    local aa_cmds = FireSupport.step_desk(FireSupport.new_state(), {
        now = 45.0,
        supply = 800,
        purse_supply = 1000,
        air_wings = 2,
        balloon = { id = 'B1', exists = true, alive = true, raised = true, x = 0, y = -4000 },
        friendly_aa = { { id = 'AA1', x = 200, y = -3900, alive = true } },
        techs = { TECH_AIRSUP_FlightTech_1 = true },
        enemy_aircraft = {
            { id = 902, role = 'BALLOON_BUSTING', x = 0, y = -2000, alive = true },
        },
        guns = {},
        friendlies = {},
        visible_enemies = {},
        requests = {},
    }, Cfg, MODS)
    confirm(
        #aa_cmds == 1 and aa_cmds[1].kind == 'balloon_toggle' and aa_cmds[1].target_raised == false,
        'Gap 2: AA-screened balloon does not spawn duplicate air_intercept fighter'
    )
    -- Rain lockout blocks fighter intercept.
    local rain_cmds = FireSupport.step_desk(FireSupport.new_state(), {
        now = 45.0,
        supply = 800,
        purse_supply = 1000,
        air_wings = 2,
        weather = { TacticalRainAircraftLockout = true },
        techs = { TECH_AIRSUP_FlightTech_1 = true },
        enemy_aircraft = { { id = 901, role = 'BOMBING_RUN', x = 200, y = -1000, alive = true } },
        guns = {},
        friendlies = {},
        visible_enemies = {},
        requests = {},
    }, Cfg, MODS)
    confirm(#rain_cmds == 0, 'Gap 2: rain locks out fighter intercept')
end

-- 15. Gap 9: In-battle undermining (UNDERMINE_MOAB_00) via PreBattleManager:SpawnAsset with fair fog & FF guard.
local function test_gap09_in_battle_undermining_fair_fog_and_ff()
    local p1 = {
        id = 100,
        valid = true,
        currency = 950,
        faction = 'Faction1',
        states = { TECH_TWAR_DeathFromBelow = true },
        attrs = {},
    }
    local p2 = { id = 200, valid = true, currency = 500, faction = 'Faction2', states = {}, attrs = {} }
    local own_objs = {
        {
            id = 1,
            owner = p1,
            class = 'Building',
            name = 'Structure_Faction1_HQ_00_Spawn_Object',
            x = 0,
            y = -6000,
            states = { HeadQuarters = true, BlocksUndermine = true },
        },
        {
            id = 2,
            owner = p1,
            class = 'Company',
            name = 'COMPANY_INFANTRY_BRITISH_00',
            x = -2500,
            y = 1200,
            states = {},
        },
    }
    local foe_objs = {
        {
            id = 50,
            owner = p2,
            class = 'Building',
            name = 'TRENCH_FRONT_LINE_GERMAN_01',
            x = 0,
            y = 4500,
            states = {},
        },
        {
            id = 51,
            owner = p2,
            class = 'Building',
            name = 'TRENCH_COMMUNICATION_GERMAN_01',
            x = 0,
            y = 1600,
            states = {},
        },
        {
            id = 52,
            owner = p2,
            class = 'Building',
            name = 'TRENCH_FRONT_LINE_GERMAN_01',
            x = -2500,
            y = 2200,
            states = {},
        },
        {
            id = 53,
            owner = p2,
            class = 'Building',
            name = 'TRENCH_FRONT_LINE_GERMAN_01',
            x = 2000,
            y = 2100,
            states = {},
        },
        {
            id = 54,
            owner = p2,
            class = 'Building',
            name = 'Capture_Point_German_01',
            x = 2000,
            y = 2300,
            states = { ScoreTrackCapturePoint = true, BlocksUndermine = true },
        },
        {
            id = 55,
            owner = p2,
            class = 'Building',
            name = 'TRENCH_FRONT_LINE_GERMAN_01',
            x = 500,
            y = 2000,
            states = {},
        },
        {
            id = 56,
            owner = p2,
            class = 'Building',
            name = 'TRENCH_FRONT_LINE_GERMAN_01',
            x = 800,
            y = 2600,
            states = {},
        },
    }
    local calls = { arty = {}, toggle = {}, reinforce = {}, prebattle = {}, undermine = {} }
    local flags = {}
    local api = build_bridge_api(p1, own_objs, foe_objs, calls, flags)
    local rt = Bridge.new_runtime()
    local st = FireSupport.new_state()

    local ctx_pre = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 0.0, dt = 1.0, is_offense = true, unit_traits = UnitTraits },
        Cfg
    )
    confirm(#FireSupport.step_desk(st, ctx_pre, Cfg, MODS) == 0, 'G9: pre-battle never undermines')
    local ctx_def = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 20.0, dt = 1.0, is_offense = false, unit_traits = UnitTraits },
        Cfg
    )
    confirm(#FireSupport.step_desk(st, ctx_def, Cfg, MODS) == 0, 'G9: defense never undermines')

    p1.states.TECH_TWAR_DeathFromBelow = nil
    local ctx_nt = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 21.0, dt = 1.0, is_offense = true, unit_traits = UnitTraits },
        Cfg
    )
    confirm(#FireSupport.step_desk(st, ctx_nt, Cfg, MODS) == 0, 'G9: missing DeathFromBelow tech blocks mine')
    p1.states.TECH_TWAR_DeathFromBelow = true
    p1.currency = 800
    local ctx_low = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 22.0, dt = 1.0, is_offense = true, unit_traits = UnitTraits },
        Cfg
    )
    confirm(#FireSupport.step_desk(st, ctx_low, Cfg, MODS) == 0, 'G9: reserve floor blocks mine at 800 Supply')
    p1.currency = 950

    local kin_plan = FireSafety.plan_undermine({
        supply = 950,
        is_offense = true,
        techs = { TECH_TWAR_DeathFromBelow = true },
        hq = { x = 0, y = -6000 },
        revealed_enemy_works = { { id = 77, kind = 'trench', x = 0, y = 2000 } },
        friendlies = { { id = 9, x = 0, y = -100, vx = 0, vy = 100, alive = true } },
    }, Cfg, Core)
    confirm(
        kin_plan.place == false and kin_plan.reason == 'no_safe_undermine_trench',
        'G9: 5s kinematic FF projection blocks friendly advancing into 1800 u crater radius'
    )

    flags.reject_undermine = true
    local ctx_try1 = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 30.0, dt = 1.0, is_offense = true, unit_traits = UnitTraits },
        Cfg
    )
    local cmds1 = FireSupport.step_desk(st, ctx_try1, Cfg, MODS)
    confirm(
        #cmds1 == 1 and cmds1[1].kind == 'undermine_moab' and cmds1[1].trench_id == 55,
        'G9: skips fogged/comm/FF/CP trenches and picks closest safe trench 55'
    )
    local n1, res1 = Bridge.execute_commands(api, rt, p1, cmds1, Cfg)
    confirm(n1 == 0 and res1[1].ok == false)
    FireSupport.commit_results(st, 30.0, cmds1, res1, Cfg, Core)
    confirm(st.undermine_used == false and st.undermine_failed_ids[55] == true)

    local ctx_cd = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 45.0, dt = 1.0, is_offense = true, unit_traits = UnitTraits },
        Cfg
    )
    confirm(#FireSupport.step_desk(st, ctx_cd, Cfg, MODS) == 0, 'G9: 30s backoff after engine rejection')

    flags.reject_undermine = false
    local ctx_try2 = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 65.0, dt = 1.0, is_offense = true, unit_traits = UnitTraits },
        Cfg
    )
    local cmds2 = FireSupport.step_desk(st, ctx_try2, Cfg, MODS)
    confirm(#cmds2 == 1 and cmds2[1].kind == 'undermine_moab' and cmds2[1].trench_id == 56)
    local n2, res2 = Bridge.execute_commands(api, rt, p1, cmds2, Cfg)
    confirm(
        n2 == 1
            and res2[1].ok == true
            and #calls.undermine == 2
            and calls.undermine[2].obj_type == 'UNDERMINE_MOAB_00'
            and calls.undermine[2].x == 800
            and calls.undermine[2].y == 2600
    )
    FireSupport.commit_results(st, 65.0, cmds2, res2, Cfg, Core)
    confirm(st.undermine_used == true)

    local saved = FireSupport.export_state(st)
    local st_re = FireSupport.hydrate_state(saved)
    confirm(st_re.undermine_used == true and st_re.undermine_failed_ids[55] == true)
    local ctx_after = Bridge.collect_context(
        api,
        rt,
        p1,
        { p2 },
        { now = 120.0, dt = 1.0, is_offense = true, unit_traits = UnitTraits },
        Cfg
    )
    confirm(
        #FireSupport.step_desk(st_re, ctx_after, Cfg, MODS) == 0,
        'G9: once-per-battle persists across SaveLoad'
    )
end

test_unified_shell_intel_and_saveload()
test_ff_and_aligned_barrage_lift()
test_heavy_split_fallbacks_and_lease_persistence()
test_lease_ids_and_bombing_fallback()
test_zero_speculative_commits_on_rejection()
test_smoke_and_gas_discipline()
test_balloon_safety_and_lost_recon_fallback()
test_tank_coordination_and_field_cannon_standoff()
test_prebattle_support_and_mines_off()
test_build_17044257_bridge_fog_and_unit_traits()
test_early_war_zero_tech_degradation()
test_f07_f14_f15_f18_support_regressions()
test_gap08_moving_target_lead_and_ff_guard()
test_gap04_fire_support_producers_and_rolling_barrage()
test_gap02_air_intercept_without_balloon()
test_gap09_in_battle_undermining_fair_fog_and_ff()
print('test_battlecmd_support: OK')
