-- Unit & Shell-integration tests for Step 3 Combined-Arms Attack (`V2_BattleCmd_Attack.lua`).
-- Covers OpenSpec A01-A14 and MERGE #1/#5/#6/#10/#11.

package.path = 'mod/Data/luaversions/current/lua/?.lua;tools/lua/?.lua;' .. package.path

local function confirm(ok, msg)
    if not ok then
        error('FAIL: ' .. tostring(msg), 2)
    end
end
local Data = require('AI.Commander.V2_BattleCmd_Data')
local Core = require('AI.Commander.V2_BattleCmd_Core')
local Shell = require('AI.Commander.V2_BattleCmd_Shell')
local Attack = require('AI.Commander.V2_BattleCmd_Attack')
local DiplomacyRpc = require('AI.Commander.V2_BattleCmd_DiplomacyRpc')

local function test_weak_spot_reachability_and_flank_rollup()
    local st = { failed_axes = {}, captured_flags = 0 }
    local snap = {
        own_hq = { x = 0, y = -8000 },
        own_trenches = { { id = 1, x = -2500, y = -2000 }, { id = 2, x = 2500, y = -2000 } },
        enemy_flags = {
            { id = 51, x = -3000, y = 2000 },
            { id = 52, x = 3000, y = 2000 },
        },
        enemy_weapons = {
            { id = 201, x = -2900, y = 1800, is_mg = true, is_concrete = true },
            { id = 202, x = -3100, y = 1800, is_mg = true, is_concrete = false },
        },
    }
    -- A01: bypass concrete MG strongpoint on flag 51 for thin wing flag 52
    local best, _, _, sec = Attack.select_weak_spot_axis(Data, snap, {}, st, 10)
    confirm(best and best.id == 52, 'bypasses concrete MG strongpoint on 51 for weak flank 52')
    confirm(sec and sec.id == 51, 'identifies secondary pressure flag 51')

    -- A14: when time_remaining_s only allows the closer flag, pick reachable objective
    local far_snap = {
        own_hq = { x = 0, y = -8000 },
        own_trenches = { { id = 1, x = -3000, y = 1000 } },
        enemy_flags = {
            { id = 61, x = -3000, y = 2000 }, -- 1000u (~96s total) -> reachable in 120s
            { id = 62, x = 6000, y = 9000 }, -- ~12000u (~170s) -> unreachable in 120s
        },
        enemy_weapons = { { id = 210, x = -3000, y = 1900, is_mg = true } },
        time_remaining_s = 120,
    }
    local reach = Attack.select_weak_spot_axis(Data, far_snap, {}, st, 10)
    confirm(reach and reach.id == 61, 'A14 picks time-reachable objective over unreachable far flag')

    -- A14 early mobile gun reposition once current flag is >= 60% captured
    far_snap.mobile_guns = {
        { id = 701, x = -2800, y = 500 },
        { id = 702, x = -2600, y = 400 },
    }
    far_snap.time_remaining_s = 300
    local gun_plan = Attack.plan_early_gun_reposition(
        Data,
        far_snap,
        { id = 60, x = -3000, y = 1500, capture_progress_frac = 0.70 },
        { id = 61, x = -3000, y = 2000 }
    )
    confirm(
        gun_plan and gun_plan.gun_id == 702 and gun_plan.next_axis_id == 61,
        'A14 moves spare mobile gun early'
    )
end

local function test_staging_breach_smoke_barrage_and_tank_leash()
    -- A06: connected trench staging chosen over open meadow when within deadline
    local fmap = Core.new_field_map(Data)
    Core.field_add_trench(fmap, 1, 0, -4000, 90, 1, false)
    Core.field_add_trench(fmap, 2, 0, -2500, 90, 1, true)
    Core.field_add_trench(fmap, 3, 0, -1000, 90, 1, false)
    Core.field_connect(fmap, 1, 2)
    Core.field_connect(fmap, 2, 3)
    local route = Attack.plan_covered_staging_route(Core, fmap, 1, 3, 25.0, 3000)
    confirm(
        route.mode == 'covered_trench' and route.exposed_s == 0.0,
        'A06 routes staging through connected trenches'
    )

    -- A02: routes through known safe wire breach gap
    local br = Attack.plan_wire_breach_crossing(
        Data,
        { x = 0, y = -1000 },
        { x = 0, y = 1000 },
        { { id = 301, x = 0, y = 0 } },
        { { id = 401, x = 600, y = 0, safe = true } },
        {}
    )
    confirm(br.action == 'ROUTE_BREACH' and br.waypoint.x == 600, 'A02 routes wave through known wire breach')

    -- MERGE #6: wire-MG lockout when no breach exists and live MG covers wire
    local lock = Attack.plan_wire_breach_crossing(
        Data,
        { x = 0, y = -1000 },
        { x = 0, y = 1000 },
        { { id = 301, x = 0, y = 0 } },
        {},
        { { id = 350, x = 300, y = 800, is_mg = true, suppressed = false } }
    )
    confirm(
        lock.action == 'LOCKOUT_SUPPRESS_AND_BREACH' and lock.blocked == true,
        'MERGE #6 enforces wire-MG lockout'
    )

    -- A04: smoke lands across observer-to-crossing sightline ray (not behind troops)
    local sp = Attack.compute_smoke_screen_point({ x = 0, y = 2000 }, { x = 0, y = -1000 }, { x = 0, y = 1000 })
    confirm(sp.y > 0 and sp.y < 2000, 'A04 places smoke strictly between observer and crossing')

    -- A03: barrage-lift safety & timing window
    confirm(
        Attack.is_barrage_safe_to_fire(Data, 0, 2000, { { id = 1, x = 0, y = 500 } }) == true,
        'A03 allows barrage when friendlies are >1050u away'
    )
    confirm(
        Attack.is_barrage_safe_to_fire(Data, 0, 2000, { { id = 1, x = 0, y = 1200 } }) == false,
        'A03 lifts barrage when friendlies enter <=1050u'
    )
    confirm(
        Attack.should_launch_on_barrage_lift(10, 16, 26, 8) == true,
        'A03 launches to arrive during lift window'
    )

    -- MERGE #5: tank leash <= 600u ahead of Wave 1 and unsuppressed AT cannon avoidance
    local tk_leash = Attack.plan_tank_escort(
        Data,
        { id = 9, x = 0, y = 1200 },
        { { id = 1, x = 0, y = 200 } },
        { x = 0, y = 2000 },
        {}
    )
    confirm(tk_leash.action == 'HOLD_LEASH', 'MERGE #5 holds tank within 600u leash of Wave 1')

    local tk_at = Attack.plan_tank_escort(
        Data,
        { id = 9, x = 0, y = 500 },
        { { id = 1, x = 0, y = 400 } },
        { x = 0, y = 2000 },
        { { id = 88, x = 200, y = 1900, is_at_cannon = true, suppressed = false } }
    )
    confirm(tk_at.action == 'AVOID_AT_CANNON', 'tanks avoid unsuppressed AT cannon covering lane')
end

local function test_shell_lifecycle_consolidate_calloff_and_saveload()
    local orders, fires = {}, {}
    local snap = {
        observer_id = 1,
        supply = 450,
        corps_stock = 8,
        desired_companies = 14,
        own_hq = { x = 0, y = -8000 },
        enemy_hq = { id = 999, x = 0, y = 8000 },
        own_companies = {
            { id = 1, x = -2500, y = -1500, hp = 1.0, occupied_trench_id = 101 },
            { id = 2, x = -2400, y = -1500, hp = 1.0, occupied_trench_id = 101 },
            { id = 3, x = -2300, y = -1500, hp = 1.0, occupied_trench_id = 102 },
            { id = 4, x = -2200, y = -1500, hp = 1.0, occupied_trench_id = 102 },
            { id = 5, x = -2100, y = -1500, hp = 1.0, occupied_trench_id = 102 },
            { id = 6, x = -2000, y = -1500, hp = 0.20, occupied_trench_id = 102 }, -- shattered -> rear
        },
        own_trenches = {
            { id = 101, x = -2500, y = -1500, free_slots = 2 },
            { id = 102, x = -2200, y = -1500, free_slots = 2 },
            { id = 103, x = 0, y = -6500, free_slots = 2 },
        },
        fallback_trench = { id = 103, x = 0, y = -6500 },
        staging_trench_id = 103,
        own_flags = { { id = 40, x = 0, y = -3000 } },
        enemy_flags = {
            { id = 51, x = -2500, y = 2000 },
            { id = 52, x = 2500, y = 2000 },
        },
        enemy_trenches = {
            { id = 201, x = -2800, y = 1600 },
            { id = 202, x = -2200, y = 1600 },
            { id = 203, x = 2500, y = 1600 },
        },
        enemy_weapons = { { id = 301, x = -2500, y = 1700, is_mg = true } },
        raw_enemies = { { id = 801, x = -2500, y = 1600, hp = 1.0 } },
        own_flags_held = 1,
        enemy_flags_held = 2,
    }
    local cmd = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        own_techs = { TECH_MECH_OrdersSmokeRounds = true },
        snapshot_fn = function()
            return snap
        end,
        vision_fn = function()
            return true, false, false
        end,
        step_plugin = Attack.step_attack,
        issue_order = function(uid, kind, tid)
            orders[#orders + 1] = { uid = uid, kind = kind, tid = tid }
        end,
        issue_fire = function(req)
            fires[#fires + 1] = req
            return true
        end,
    })
    local ctx = { now = 2, log = function() end, note_valid_order = function() end }

    -- Tick 1: selects axis -> STAGE_AND_PREP, pulls shattered #6 to rear 103, queues MG/smoke/barrage fire
    local r1 = cmd.on_tick(ctx, 1.0, false)
    confirm(r1.phase == 'STAGE_AND_PREP', 'starts in STAGE_AND_PREP')
    confirm(#fires >= 1, 'dispatches prep fire support')
    local pulled_shattered = false
    for i = 1, #orders do
        if orders[i].uid == 6 and orders[i].tid == 103 then
            pulled_shattered = true
        end
    end
    confirm(pulled_shattered, 'shattered company pulled back to rear cover trench')

    -- Tick 2: wave already staged in jump-off trenches -> transitions to ASSAULT
    ctx.now = 4
    local r2 = cmd.on_tick(ctx, 1.0, false)
    confirm(r2.phase == 'ASSAULT', 'staged fresh wave transitions to ASSAULT')

    -- SaveLoad export & hydrate preserves attack phase and axis
    local saved = Attack.export_state(cmd)
    local cmd2 = Shell.new(Data, Core, { side = 'atk', role = 'attack' })
    confirm(
        Attack.hydrate_state(cmd2, saved) and cmd2.attack.phase == 'ASSAULT',
        'attack state hydrates cleanly'
    )

    -- A07/A13: stall after distance-aware crossing timeout with 0 foothold -> CALL_OFF and blacklist failed axis
    local prev_axis = cmd.attack.axis_id
    ctx.now = 120
    local r3 = cmd.on_tick(ctx, 1.0, false)
    confirm(r3.phase == 'CALL_OFF', 'A07 calls off stalled assault after crossing window with zero foothold')
    confirm(cmd.attack.failed_axes[prev_axis] ~= nil, 'A13 records failed axis to shift flank next wave')

    -- After rebuild window, shifts to the OTHER enemy flag (flank bypass)
    ctx.now = 150
    local r4 = cmd.on_tick(ctx, 1.0, false)
    confirm(
        r4.phase == 'STAGE_AND_PREP' and r4.axis_id ~= prev_axis,
        'A13 shifts regrouped wave to other flank'
    )

    -- A05: foothold secured (2 companies in active axis enemy trench) -> CONSOLIDATE
    ctx.now = 152
    cmd.on_tick(ctx, 1.0, false) -- -> ASSAULT
    local axis_tr_id = r4.axis_id == 51 and 201 or 203
    snap.own_companies[1].occupied_trench_id = axis_tr_id
    snap.own_companies[2].occupied_trench_id = axis_tr_id
    ctx.now = 160
    local r5 = cmd.on_tick(ctx, 1.0, false)
    confirm(r5.phase == 'CONSOLIDATE', 'A05 enters CONSOLIDATE once foothold secured')
    confirm(r5.ceasefire == false, 'MERGE #11 never offers ceasefire while combat-capable')

    -- Medium #7: flag flipping while ALREADY in CONSOLIDATE still records last_captured_x/y without resetting timer
    local prev_since = cmd.attack.phase_since_t
    snap.enemy_flags = {}
    ctx.now = 164
    cmd.on_tick(ctx, 1.0, false)
    confirm(cmd.attack.last_captured_x ~= nil and cmd.attack.last_captured_y ~= nil, 'records last_captured_xy')
    confirm(cmd.attack.phase_since_t == prev_since, 'keeps consolidate phase_since_t on flag flip')
end

local function make_attack_fixture(opts)
    local orders, fires, cf_calls = {}, {}, 0
    local snap = {
        observer_id = 1,
        supply = opts.supply or 350,
        corps_stock = 0,
        desired_companies = 16,
        own_hq = { x = 0, y = -8000 },
        own_flags = opts.own_flags or { { id = 11, x = 0, y = -4000 } },
        enemy_flags = opts.enemy_flags or { { id = 52, x = 0, y = 2000 } },
        own_flags_held = #(opts.own_flags or { 1 }),
        enemy_flags_held = #(opts.enemy_flags or { 1 }),
        own_trenches = opts.own_trenches,
        enemy_trenches = opts.enemy_trenches,
        all_trenches = opts.all_trenches,
        fallback_trench = opts.fallback_trench,
        enemy_weapons = opts.enemy_weapons,
        wire_breaches = opts.wire_breaches,
        own_companies = opts.own_companies,
        links = opts.links,
        raw_enemies = {},
    }
    local cmd = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        step_plugin = Attack.step_attack,
        snapshot_fn = function()
            return snap
        end,
        vision_fn = function()
            return true, false, false
        end,
        issue_order = function(uid, kind, tid, x, y)
            orders[#orders + 1] = { uid = uid, kind = kind, tid = tid, x = x, y = y }
        end,
        issue_fire = function(req)
            fires[#fires + 1] = req
            return true
        end,
        issue_ceasefire = function()
            cf_calls = cf_calls + 1
        end,
    })
    return snap, cmd, orders, fires, function()
        return cf_calls
    end
end

local function make_assault_state(axis_id, ax, ay, init_ids, extra)
    local st = {
        phase = 'ASSAULT',
        phase_since_t = 10,
        assault_since_t = 10,
        axis_id = axis_id,
        axis_x = ax,
        axis_y = ay,
        axis_kind = 'CONTROL_POINT',
        initial_enemy_flags = extra and extra.init_n or 1,
        initial_enemy_flag_ids = init_ids,
        captured_flags = extra and extra.cap or 0,
        axis_losses = 0,
        failed_axes = {},
        last_reinforce_t = extra and extra.reinf_t or -999.0,
        last_fire_t = -999.0,
        barrage_end_t = 0.0,
        suppression_end_t = 0.0,
    }
    return st
end

local function test_walk_commit_full_trench_defense_and_wired_rules()
    -- High #2 (24..70s walk commit via rec.group_id) & High #3 (no eviction when free_slots == 0)
    local trs = {
        { id = 101, x = -3000, y = 1800, free_slots = 0, is_comm = false },
        { id = 102, x = 3000, y = -1500, free_slots = 2, is_comm = false },
        { id = 103, x = -2000, y = -3800, free_slots = 0, is_comm = false },
        { id = 104, x = 0, y = -7000, free_slots = 2, is_comm = false },
    }
    local etr = { id = 201, x = 3000, y = 1800, free_slots = 2, is_comm = false }
    local snap, cmd, orders, fires, get_cf = make_attack_fixture({
        supply = 450,
        own_flags = { { id = 11, x = -2000, y = -4000 }, { id = 51, x = -3000, y = 2000 } },
        enemy_flags = { { id = 52, x = 3000, y = 2000 } },
        own_trenches = trs,
        enemy_trenches = { etr },
        all_trenches = { trs[1], trs[2], trs[3], etr },
        fallback_trench = trs[4],
        enemy_weapons = {
            { id = 910, x = 3000, y = 1600, is_at_cannon = true, destroyed = false, suppressed = false },
        },
        own_companies = {
            { id = 1, x = 3000, y = -1500, hp = 1.0, occupied_trench_id = 102 },
            { id = 2, x = 3000, y = -1500, hp = 1.0, occupied_trench_id = 102 },
            { id = 3, x = 3000, y = -1500, hp = 1.0, occupied_trench_id = 102 },
            { id = 4, x = 3000, y = -1500, hp = 1.0, occupied_trench_id = 102 },
            -- Already holding full captured trench 101 (free_slots = 0): must NEVER be evicted!
            { id = 5, x = -3000, y = 1800, hp = 0.9, occupied_trench_id = 101 },
            -- Already holding full own flag trench 103 (free_slots = 0)
            { id = 6, x = -2000, y = -3800, hp = 0.9, occupied_trench_id = 103 },
            -- Tank escort facing unsuppressed AT cannon 910
            { id = 7, x = 3000, y = -1200, hp = 1.0, is_tank = true, occupied_trench_id = nil },
        },
        links = { { 104, 102 } },
    })
    cmd.attack = make_assault_state(52, 3000, 2000, { [51] = true, [52] = true }, {
        init_n = 2,
        cap = 1,
        reinf_t = 42.0,
    })
    local ctx = { now = 12, log = function() end, note_valid_order = function() end }
    cmd.on_tick(ctx, 1.0, false)
    local evicted_5 = false
    for i = 1, #orders do
        if orders[i].uid == 5 then
            evicted_5 = true
        end
    end
    confirm(not evicted_5, 'full captured trench occupant (free_slots=0) must not be evicted')
    local fired_at = false
    for i = 1, #fires do
        if fires[i].target_id == 910 then
            fired_at = true
        end
    end
    confirm(fired_at, 'tank AVOID_AT_CANNON queues fire support on AT cannon 910')

    -- Simulate unit 1 walking in open ground between 24s and 70s (t=12 -> t=48 = 36s elapsed)
    snap.own_companies[1].occupied_trench_id = nil
    snap.own_companies[1].y = 0
    local prev_orders = #orders
    ctx.now = 48
    local r_mid = cmd.on_tick(ctx, 1.0, false)
    local reissued_1 = false
    for i = prev_orders + 1, #orders do
        if orders[i].uid == 1 then
            reissued_1 = true
        end
    end
    confirm(not reissued_1, 'assaulting company keeps 70s walk commitment at 36s via rec.group_id')
    confirm(r_mid.has_idle_or_threat == false, 'walking stormer does not trigger false liveness flag')

    -- Low #10: last_reinforce_t survives Save/Load round-trip
    local exported = Attack.export_state(cmd)
    local cmd_re = Shell.new(Data, Core, { side = 'atk', role = 'attack' })
    Attack.hydrate_state(cmd_re, exported)
    confirm(cmd_re.attack.last_reinforce_t == 42.0, 'last_reinforce_t persists across Save/Load')

    -- High #4: objective ceasefire invokes issue_ceasefire callback when exhausted & behind
    snap.own_companies = { { id = 1, x = 0, y = -7000, hp = 0.8, occupied_trench_id = 104 } }
    snap.supply = 20
    snap.own_flags_held = 1
    snap.enemy_flags_held = 3
    ctx.now = 360
    local r_cf = cmd.on_tick(ctx, 1.0, false)
    confirm(r_cf.ceasefire == true and get_cf() == 1, 'ceasefire invokes live issue_ceasefire consumer once')
end

local function make_chain_trenches()
    local trs = {
        { id = 101, x = 0, y = -2000, free_slots = 2, is_comm = false },
        { id = 102, x = 0, y = -4500, free_slots = 1, is_comm = false },
        { id = 103, x = 0, y = -7000, free_slots = 2, is_comm = false },
    }
    local etr = { id = 201, x = 0, y = 1800, free_slots = 2, is_comm = false }
    return trs, { etr }, { trs[1], trs[2], trs[3], etr }, trs[3], { { 103, 102 }, { 102, 101 } }
end

local function test_breach_release_at_fire_safety_and_multihop_staging()
    -- High #1: multi-tick ROUTE_BREACH releases walk commitment once within <=450u of breach waypoint
    local own_trs, en_trs, all_trs, fb, links = make_chain_trenches()
    local snap, cmd, orders, fires = make_attack_fixture({
        own_trenches = own_trs,
        enemy_trenches = en_trs,
        all_trenches = all_trs,
        fallback_trench = fb,
        links = links,
        enemy_weapons = {
            { id = 810, x = 0, y = 0, is_wire = true, destroyed = false },
            { id = 811, x = 0, y = 1600, is_at_cannon = true, destroyed = false, suppressed = false },
        },
        wire_breaches = { { id = 820, x = 600, y = 0, safe = true } },
        own_companies = {
            { id = 1, x = 0, y = -2000, hp = 1.0, occupied_trench_id = 101 },
            { id = 2, x = 0, y = -2000, hp = 1.0, occupied_trench_id = 101 },
            { id = 3, x = 0, y = -2000, hp = 1.0, occupied_trench_id = 101 },
            { id = 4, x = 0, y = -2000, hp = 1.0, occupied_trench_id = 101 },
            { id = 7, x = 0, y = -2200, hp = 1.0, is_tank = true },
            { id = 8, x = 100, y = -2200, hp = 1.0, is_tank = true },
        },
    })
    cmd.attack = make_assault_state(52, 0, 2000, { [52] = true })
    local ctx = { now = 12, log = function() end, note_valid_order = function() end }
    cmd.on_tick(ctx, 1.0, false)
    local routed_breach, at_fires = false, 0
    for i = 1, #orders do
        if orders[i].uid == 1 and orders[i].tid == 820 then
            routed_breach = true
        end
    end
    for i = 1, #fires do
        if fires[i].target_id == 811 then
            at_fires = at_fires + 1
        end
    end
    confirm(routed_breach, 'ROUTE_BREACH sends assault unit to breach waypoint 820')
    confirm(at_fires == 1, 'AT cannon suppression is deduplicated across multiple tanks')

    -- High #2 + breach walk protection: at t=14 while unit 1 is mid-crossing toward breach 820,
    -- cooldown blocks repeat AT fire, has_idle_or_threat stays false, and own-line defense cannot hijack unit 1
    snap.own_companies[1].occupied_trench_id = nil
    snap.own_companies[1].x = 200
    snap.own_companies[1].y = -1100
    snap.lost_targets = { { id = 11, x = 0, y = -4000 } }
    local prev_fires, prev_ord_mid = #fires, #orders
    ctx.now = 14
    local r_mid_breach = cmd.on_tick(ctx, 1.0, false)
    confirm(#fires == prev_fires, 'AT cannon fire respects 22s cooldown')
    confirm(
        r_mid_breach.has_idle_or_threat == false,
        'mid-crossing breach_walk does not trip liveness watchdog'
    )
    local hijacked_1 = false
    for i = prev_ord_mid + 1, #orders do
        if orders[i].uid == 1 then
            hijacked_1 = true
        end
    end
    confirm(not hijacked_1, 'own-line defense does not hijack mid-crossing breach_walk unit 1')
    snap.lost_targets = nil

    -- Tick 2 at +12s (t=24): unit 1 reaches within 450u of breach -> immediately storms enemy trench 201!
    snap.own_companies[1].occupied_trench_id = nil
    snap.own_companies[1].x = 550
    snap.own_companies[1].y = 100
    local prev_ord = #orders
    ctx.now = 24
    cmd.on_tick(ctx, 1.0, false)
    local stormed_201 = false
    for i = prev_ord + 1, #orders do
        if orders[i].uid == 1 and orders[i].tid == 201 then
            stormed_201 = true
        end
    end
    confirm(stormed_201, 'unit reaching <=450u of breach waypoint immediately storms enemy trench 201')

    -- Friendly safety: infantry within 1050u of AT cannon 811 blocks shelling even after cooldown expires
    snap.own_companies[1].x = 0
    snap.own_companies[1].y = 1200
    local prev_f2 = #fires
    ctx.now = 60
    cmd.on_tick(ctx, 1.0, false)
    local fired_unsafe_at = false
    for i = prev_f2 + 1, #fires do
        if fires[i].target_id == 811 then
            fired_unsafe_at = true
        end
    end
    confirm(not fired_unsafe_at, 'AT cannon fire respects friendly-safety radius')
end

local function test_multihop_covered_staging()
    -- Medium #4: multi-hop STAGE_AND_PREP routes through open hop 102, skips full hop (free_slots=0)
    local own_trs, en_trs, all_trs, fb, links = make_chain_trenches()
    local _, cmd, orders = make_attack_fixture({
        own_trenches = own_trs,
        enemy_trenches = en_trs,
        all_trenches = all_trs,
        fallback_trench = fb,
        links = links,
        own_companies = {
            { id = 11, x = 0, y = -7000, hp = 1.0, occupied_trench_id = 103 },
            { id = 12, x = 0, y = -7000, hp = 1.0, occupied_trench_id = 103 },
        },
    })
    local ctx = { now = 10, log = function() end, note_valid_order = function() end }
    cmd.on_tick(ctx, 1.0, true)
    local used_hop, skipped_full = false, false
    for i = 1, #orders do
        if orders[i].uid == 11 and orders[i].tid == 102 then
            used_hop = true
        end
        if orders[i].uid == 12 and orders[i].tid == 101 then
            skipped_full = true
        end
    end
    confirm(used_hop, 'first unit uses open intermediate covered trench hop 102')
    confirm(skipped_full, 'second unit skips now-full intermediate hop 102 directly to goal 101')
end

local function test_support_receipt_balloon_no_lockout_and_smoke_ray_fields()
    -- High #2 + Medium #3: non-artillery balloon/air return does NOT set last_fire_t or phantom barrage_end_t,
    -- and smoke_screen request includes watcher/crossing_from/crossing_to for FireSupport ray deduplication.
    local own_trs, en_trs, all_trs, fb, links = make_chain_trenches()
    local staged = {}
    for id = 1, 4 do
        staged[id] = { id = id, x = 0, y = -2000, hp = 1.0, occupied_trench_id = 101 }
    end
    local snap = {
        observer_id = 1,
        supply = 450,
        corps_stock = 0,
        desired_companies = 16,
        own_hq = { x = 0, y = -8000 },
        own_flags = { { id = 11, x = 0, y = -4000 } },
        enemy_flags = { { id = 52, x = 0, y = 2000 } },
        own_flags_held = 1,
        enemy_flags_held = 1,
        own_trenches = own_trs,
        enemy_trenches = en_trs,
        all_trenches = all_trs,
        fallback_trench = fb,
        own_companies = staged,
        links = links,
        raw_enemies = {},
    }
    local support_calls, saw_smoke_ray = 0, false
    local cmd = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        own_techs = { TECH_MECH_OrdersSmokeRounds = true },
        step_plugin = Attack.step_attack,
        snapshot_fn = function()
            return snap
        end,
        vision_fn = function()
            return true, false, false
        end,
        run_fire_support = function(c)
            support_calls = support_calls + 1
            for i = 1, #c.fire_desk.requests do
                local r = c.fire_desk.requests[i]
                if r.kind == 'smoke_screen' and r.watcher and r.crossing_from and r.crossing_to then
                    saw_smoke_ray = true
                end
            end
            -- Call 1 simulates a balloon toggle only (executed=1, arty_fired=false, lift_fired=false)
            if support_calls == 1 then
                return 1, { arty_fired = false, lift_fired = false }
            end
            return 1, { arty_fired = true, lift_fired = true }
        end,
    })
    local ctx = { now = 2, log = function() end, note_valid_order = function() end }
    cmd.on_tick(ctx, 1.0, false)
    confirm(saw_smoke_ray, 'smoke_screen passes watcher/crossing_from/crossing_to for FireSupport dedup')
    confirm(cmd.attack.last_fire_t < 0, 'balloon-only receipt does not set last_fire_t lockout')
    confirm(cmd.attack.barrage_end_t == 0.0, 'balloon-only receipt does not arm phantom barrage_end_t')

    -- Next tick (t=4, well inside 22s cooldown) STILL queues fire and arms barrage_end_t on confirmed receipt
    ctx.now = 4
    cmd.on_tick(ctx, 1.0, false)
    confirm(cmd.attack.last_fire_t == 4, 'confirmed arty_fired receipt sets last_fire_t')
    confirm(cmd.attack.barrage_end_t == 14.0, 'confirmed lift_fired receipt arms barrage_end_t')
end

local function test_gap10_endgame_surrender_ceasefire_and_cooldown()
    local st = DiplomacyRpc.new_state()
    local collapsed = {
        own_companies = {},
        corps_stock = 0,
        supply = 0,
        own_flags = {},
        enemy_flags = { { id = 1, x = 0, y = 1000 } },
        own_flags_held = 0,
        enemy_flags_held = 1,
        lost_targets = { { id = 1, x = 0, y = 1000 } },
        time_remaining_s = 600,
    }
    local early_k = DiplomacyRpc.evaluate_endgame_offer(Data, st, 'defend', collapsed, 120.0, {})
    confirm(early_k == nil, 'never surrender/ceasefire before min_elapsed_s')

    local k1 = DiplomacyRpc.evaluate_endgame_offer(Data, st, 'defend', collapsed, 300.0, {})
    confirm(k1 == 'surrender', 'collapsed defender offers surrender at t=300')

    local events = {}
    local api = {
        PGGame = {
            Get_Is_Campaign = function()
                return true
            end,
            Get_Player_Faction = function()
                return 'Faction2'
            end,
        },
        Misc = {
            StartTacticalStrategicGameEvent = function(name)
                events[#events + 1] = name
                return true
            end,
        },
    }
    local ok1, ev1 = DiplomacyRpc.dispatch_endgame_event(api, {}, k1, st, 300.0)
    confirm(ok1 and ev1 == 'HARDCHOICE_AI_SURRENDER_AS_GERMANS_00', 'dispatches German surrender event')

    -- Re-offer cooldown blocks spam at t=450, allows clean re-offer at t=605.
    local k_cd, r_cd = DiplomacyRpc.evaluate_endgame_offer(Data, st, 'defend', collapsed, 450.0, {})
    confirm(k_cd == nil and r_cd == 'reoffer_cooldown', 're-offer cooldown blocks repeat before 300s')

    -- Save/Load preserves cooldown and surrender_disabled lock.
    local restored = DiplomacyRpc.hydrate_state(DiplomacyRpc.export_state(st))
    confirm(restored.last_offer_t == 300.0, 'SaveLoad preserves last_offer_t')
    local k_re = DiplomacyRpc.evaluate_endgame_offer(Data, restored, 'defend', collapsed, 605.0, {})
    confirm(k_re == 'surrender', 're-offers cleanly after 300s cooldown')

    -- AIDisableSurrender switches collapsed defender from surrender to defensive ceasefire.
    restored.surrender_disabled = true
    local k_cf = DiplomacyRpc.evaluate_endgame_offer(Data, restored, 'defend', collapsed, 605.0, {})
    confirm(k_cf == 'ceasefire', 'surrender lock falls back to defensive ceasefire')
    local ok2, ev2 = DiplomacyRpc.dispatch_endgame_event(api, {}, k_cf, restored, 605.0)
    confirm(ok2 and ev2 == 'HARDCHOICE_AI_CEASE_FIRE_AS_GERMANS_00', 'dispatches German ceasefire event')

    -- Skirmish never dispatches ceasefire or surrender.
    api.PGGame.Get_Is_Campaign = function()
        return false
    end
    local ok_sk = DiplomacyRpc.dispatch_endgame_event(api, {}, 'ceasefire', restored, 910.0)
    confirm(ok_sk == false, 'Skirmish blocks ceasefire/surrender events')
end

local function test_gap11_difficulty_rpcs_priorities_and_rally_redirect()
    local dname, didx = DiplomacyRpc.read_campaign_difficulty({
        PGGame = {
            Get_Campaign_Difficulty = function()
                return 3
            end,
        },
    })
    confirm(dname == 'Hard' and didx == 3, 'reads campaign difficulty 3 -> Hard')
    confirm(
        Data.DIFFICULTY_CADENCE.VeryEasy == 1.0 and Data.DIFFICULTY_CADENCE.VeryHard == 1.0,
        'OWNER-DECISIONS 25 Dec: full-strength cadence (1.0) at every difficulty'
    )

    local orders = {}
    local snap = {
        own_hq = { x = 0, y = -4500 },
        enemy_hq = { x = 0, y = 4500 },
        own_flags = { { id = 1, x = 0, y = -2500 } },
        enemy_flags = {
            { id = 10, name = 'CAPTURE_POINT_ALLIED_01', x = -2500, y = 1800 },
            { id = 11, name = 'CAPTURE_POINT_ALLIED_02', x = 2500, y = 1800 },
        },
        own_trenches = {
            { id = 100, x = 0, y = -1200, is_comm = false, free_slots = 2 },
            { id = 101, x = -2200, y = -2400, is_comm = false, free_slots = 2 },
        },
        enemy_trenches = {},
        enemy_weapons = {},
        own_companies = {
            { id = 20, x = 0, y = -1200, hp = 1.0, occupied_trench_id = 100 },
            { id = 21, x = 100, y = -1200, hp = 1.0, occupied_trench_id = 100 },
        },
        raw_enemies = {
            { id = 90, x = 200, y = -1000, kind = 'company', hp = 1.0 },
        },
    }
    local function read_snap()
        return snap
    end
    local function record_order(uid, kind, tid, x, y)
        orders[#orders + 1] = { uid = uid, kind = kind, tid = tid, x = x, y = y }
        return true
    end
    local cmd = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        difficulty = dname,
        difficulty_index = didx,
        diplomacy_rpc = DiplomacyRpc,
        snapshot_fn = read_snap,
        vision_fn = function()
            return true, false, false
        end,
        issue_order = record_order,
        step_plugin = Attack.step_attack,
    })
    local ctx = { now = 10.0, log = function() end, note_valid_order = function() end }
    cmd.on_rpc(
        ctx,
        'AISetTargetingPriorities',
        { CAPTURE_POINT_ALLIED_02 = 5.0, CAPTURE_POINT_ALLIED_01 = 0.0 }
    )
    local best = Attack.select_weak_spot_axis(Data, snap, {}, { failed_axes = {} }, 10.0, cmd)
    confirm(
        best and best.id == 11,
        'AISetTargetingPriorities biases attack axis to CP 11 and skips 0-weight CP 10'
    )

    -- Put company 20 in staging trench 100 contested by enemy 90 (283u away) -> redirects to safe trench 101!
    Core.reg_transfer(cmd.registry, 20, 'atk', 'stage', 'STAGE', 5.0, 'staging', true, 100)
    cmd.on_tick(ctx, 1.0, false)
    local redirected = false
    for i = 1, #orders do
        if orders[i].uid == 20 and orders[i].tid == 101 then
            redirected = true
        end
    end
    confirm(redirected, 'contested staging trench 100 redirects company 20 to safe trench 101')

    -- Virtual/missing target_id on a 'stage' unit must NEVER falsely redirect backwards.
    orders = {}
    snap.own_companies[1].occupied_trench_id = nil
    Core.reg_transfer(cmd.registry, 20, 'atk', 'stage', 'STAGE', 20.0, 'staging', true, -1001)
    cmd.on_tick({ now = 25.0, log = function() end, note_valid_order = function() end }, 1.0, false)
    local bad_redir = false
    for i = 1, #orders do
        if orders[i].uid == 20 and orders[i].tid == 101 then
            bad_redir = true
        end
    end
    confirm(not bad_redir, 'stage unit with non-trench target_id is never falsely redirected')

    -- Enemy 1000u away (across No Man's Land) must NOT pull a normal 'stage' unit out of its jump-off trench.
    orders = {}
    snap.own_companies[1].occupied_trench_id = 100
    snap.raw_enemies = { { id = 90, x = 0, y = -200, kind = 'company', hp = 1.0 } }
    Core.reg_transfer(cmd.registry, 20, 'atk', 'stage', 'STAGE', 30.0, 'staging', true, 100)
    cmd.on_tick({ now = 35.0, log = function() end, note_valid_order = function() end }, 1.0, false)
    local nml_redir = false
    for i = 1, #orders do
        if orders[i].uid == 20 and orders[i].tid == 101 then
            nml_redir = true
        end
    end
    confirm(not nml_redir, 'enemy 1000u across NML does not pull stage unit out of jump-off trench')

    -- AIReturnToDefense switches live cmd.role to defend; AIContinueAttacking switches back to attack.
    cmd.on_rpc(ctx, 'AIReturnToDefense', {})
    confirm(cmd.role == 'defend' and cmd.posture == 'HOLD_IN_DEPTH', 'AIReturnToDefense switches live cmd.role')
    cmd.on_rpc(ctx, 'AIContinueAttacking', {})
    confirm(
        cmd.role == 'attack' and cmd.posture == 'STEP_ASSAULT',
        'AIContinueAttacking switches live cmd.role'
    )
end

local function test_pr1310_diplomacy_and_fire_priority_regressions()
    local rctx = { now = 10.0, log = function() end, note_valid_order = function() end }
    -- Skirmish endgame offer returning false reports endgame_dispatch_declined (no per-tick spam).
    local sk_cmd = Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        diplomacy_rpc = DiplomacyRpc,
        issue_endgame = function()
            return false
        end,
    })
    local handled, kind, reason = DiplomacyRpc.step_endgame_offer(sk_cmd, 'defend', {
        own_companies = {},
        corps_stock = 0,
        supply = 0,
        own_flags = {},
        own_flags_held = 0,
    }, 350.0, {})
    confirm(
        handled == false and kind == nil and reason == 'endgame_dispatch_declined',
        'declined issue_endgame returns false instead of spamming OFFER action'
    )

    -- AIRedirectRally updates active st.rally even with no enemy near the old rally point.
    local rd_orders = {}
    local rd_snap = {
        observer_id = 1,
        supply = 400,
        corps_stock = 0,
        own_hq = { x = 0, y = -8000 },
        own_flags = {},
        enemy_flags = { { id = 10, x = 0, y = 4000, obj_type = 'CAPTURE_POINT_ALLIED_01' } },
        own_trenches = {
            { id = 200, x = 0, y = -2000, free_slots = 2 },
            { id = 201, x = -2800, y = -2500, free_slots = 2 },
        },
        own_companies = { { id = 30, x = 0, y = -2000, hp = 1.0 } },
        raw_enemies = {},
    }
    local rd_cmd = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        diplomacy_rpc = DiplomacyRpc,
        snapshot_fn = function()
            return rd_snap
        end,
        issue_order = function(u, k, t, x, y)
            rd_orders[#rd_orders + 1] = { uid = u, kind = k, tid = t, x = x, y = y }
            return true
        end,
    })
    rd_cmd.on_rpc(rctx, 'AIRallyUnits', { ForceName = 'R1', RallyTarget = { x = 0, y = -2000 }, count = 1 })
    rd_cmd.on_rpc(rctx, 'AIRedirectRally', {})
    DiplomacyRpc.step_rpc_directives(rd_cmd, rd_snap, {}, {}, {}, 12.0)
    confirm(
        rd_cmd.diplomacy_state.rally and rd_cmd.diplomacy_state.rally.x == -2800,
        'AIRedirectRally updates active st.rally target even without nearby enemy'
    )
    confirm(
        rd_cmd.diplomacy_state.force_redirect_rally == false,
        'force_redirect_rally cleared at end of step_rpc_directives'
    )

    -- boost_fire_priority boosts priority inside Shell.step_fire_support.
    local boosted_cmd = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        diplomacy_rpc = DiplomacyRpc,
        support = {
            cfg = {},
            fire_support = {
                new_state = function()
                    return {}
                end,
                step_desk = function(_, call_ctx)
                    confirm(
                        call_ctx.requests[1].priority > 50,
                        'Shell.step_fire_support boosts priority from AISetTargetingPriorities'
                    )
                    return {}
                end,
            },
        },
    })
    boosted_cmd.on_rpc(rctx, 'AISetTargetingPriorities', { CAPTURE_POINT_ALLIED_01 = 5.0 })
    Core.fire_request(boosted_cmd.fire_desk, {
        kind = 'pin_target',
        priority = 50,
        target_name = 'CAPTURE_POINT_ALLIED_01',
        x = 0,
        y = 0,
    })
    boosted_cmd.step_fire_support({})
end

local function make_gap1_attack_harness(see_fn, reject_retreat)
    local snap = {
        observer_id = 1,
        supply = 400,
        corps_stock = 0,
        desired_companies = 4,
        own_hq = { x = 0, y = -3000 },
        enemy_hq = { id = 999, x = 0, y = 3000 },
        own_companies = {
            { id = 20, x = 0, y = -1200, hp = 1.0 },
            { id = 21, x = 100, y = -1200, hp = 0.12 },
        },
        own_trenches = { { id = 11, x = 0, y = -1500, free_slots = 2 } },
        fallback_trench = { id = 11, x = 0, y = -1500 },
        own_flags = {},
        enemy_flags = { { id = 12, x = 0, y = 1500 } },
        enemy_trenches = {},
        enemy_weapons = { { id = 30, x = 0, y = 600, is_mg = true } },
        raw_enemies = { { id = 30, x = 0, y = 600, hp = 1.0, is_mg = true, is_static = true } },
        own_flags_held = 0,
        enemy_flags_held = 1,
    }
    local rec = {}
    local c = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        step_plugin = Attack.step_attack,
        snapshot_fn = function()
            return snap
        end,
        vision_fn = function()
            return see_fn(), false, false
        end,
        issue_order = function(uid, kind, tid)
            rec[#rec + 1] = { uid = uid, kind = kind, tid = tid }
            return not (reject_retreat and kind == 'retreat')
        end,
    })
    return c, rec, snap
end

local function test_gap1_attack_target_and_offmap_retreat_fog_safe()
    -- 1) Fog hides enemy #30 -> NO attack_target order issued; #21 still retreats off-map.
    local fog_cmd, fog_orders = make_gap1_attack_harness(function()
        return false
    end, false)
    fog_cmd.on_tick({ now = 3, log = function() end, note_valid_order = function() end }, 1.0, false)
    local saw_fog_atk, saw_retreat = false, false
    for i = 1, #fog_orders do
        if fog_orders[i].kind == 'attack_target' then
            saw_fog_atk = true
        elseif fog_orders[i].uid == 21 and fog_orders[i].kind == 'retreat' then
            saw_retreat = true
        end
    end
    confirm(not saw_fog_atk, 'gap1 attack: fog-hidden enemy never receives attack_target')
    confirm(saw_retreat, 'gap1 attack: critically broken company (hp=0.12) retreats off-map')

    -- 2) Visible enemy #30 on tick 1 -> #20 receives attack_target, #21 retreats ONCE;
    --    on tick 2 enemy #30 re-enters fog (stale contact in intel) and fresh #22 arrives:
    --    #22 must NOT get attack_target on stale #30 and #21 must NOT get a second retreat!
    local can_see = true
    local cmd, vis_orders, snap = make_gap1_attack_harness(function()
        return can_see
    end, false)
    cmd.on_tick({ now = 3, log = function() end, note_valid_order = function() end }, 1.0, false)
    local saw_vis_atk, retreat_n = false, 0
    for i = 1, #vis_orders do
        if vis_orders[i].uid == 20 and vis_orders[i].kind == 'attack_target' and vis_orders[i].tid == 30 then
            saw_vis_atk = true
        elseif vis_orders[i].uid == 21 and vis_orders[i].kind == 'retreat' then
            retreat_n = retreat_n + 1
        end
    end
    confirm(saw_vis_atk, 'gap1 attack: visible forward enemy receives attack_target')
    confirm(retreat_n == 1, 'gap1 attack: shattered #21 retreats on tick 1')

    can_see = false
    snap.own_companies[#snap.own_companies + 1] = { id = 22, x = 50, y = -1100, hp = 1.0 }
    local before_fog = #vis_orders
    cmd.on_tick({ now = 6, log = function() end, note_valid_order = function() end }, 1.0, false)
    cmd.on_tick({ now = 35, log = function() end, note_valid_order = function() end }, 1.0, false)
    for i = before_fog + 1, #vis_orders do
        confirm(
            vis_orders[i].kind ~= 'attack_target',
            'gap1 attack: stale fogged contact never gets attack_target'
        )
        confirm(vis_orders[i].kind ~= 'retreat', 'gap1 attack: off-map retreat does not re-fire across ticks')
    end
end

local function test_gap1_retreat_fallback_mg_id_and_static_threat_filter()
    -- 1) Failed retreat (issue_order returns false) falls back cleanly to fallback_trench #11.
    local fb_cmd, fb_orders = make_gap1_attack_harness(function()
        return false
    end, true)
    fb_cmd.on_tick({ now = 3, log = function() end, note_valid_order = function() end }, 1.0, false)
    local fell_back = false
    for i = 1, #fb_orders do
        if fb_orders[i].uid == 21 and fb_orders[i].kind == 'enter_trench' and fb_orders[i].tid == 11 then
            fell_back = true
        end
    end
    confirm(fell_back, 'gap1 attack: failed retreat falls back to fallback_trench #11')

    -- 2) Static enemy works (MG turrets / AT guns) do not trigger own_hq_crisis.
    local static_hold, static_reason = Attack.compute_own_line_need(Data, {
        own_hq = { x = 0, y = -3000 },
        own_flags = { { x = 0, y = -2000 } },
        lost_targets = {},
    }, {
        { id = 30, x = 0, y = 800, is_mg = true, is_static = true },
        { id = 31, x = 100, y = 600, is_static = false },
    }, false)
    confirm(
        static_hold == 0 and static_reason == 'no_own_line_threat',
        'static enemy weapons do not inflate own_hq_crisis threat count'
    )

    -- 3) plan_tank_escort populates mg_id when escort is suppressed by an unsuppressed MG.
    local tk_plan = Attack.plan_tank_escort(
        Data,
        { id = 50, x = 0, y = -800 },
        { { id = 20, x = 0, y = -600, suppressed = true } },
        { id = 12, x = 0, y = 1500 },
        { { id = 301, x = 0, y = 400, is_mg = true } }
    )
    confirm(
        tk_plan.action == 'HALT_SUPPRESS_MG' and tk_plan.mg_id == 301,
        'gap1 attack: plan_tank_escort populates mg_id for HALT_SUPPRESS_MG'
    )

    -- 4) order_one_stormer does not double-order attack_move when attack_target returns nil or false.
    local function run_stormer_return(ret_val)
        local scmd, sorders, ssnap = make_gap1_attack_harness(function()
            return true
        end, false)
        ssnap.own_companies = { { id = 20, x = 0, y = -1200, hp = 1.0 } }
        Attack.hydrate_state(scmd, { phase = 'ASSAULT', axis_id = 12, phase_since_t = 0 })
        scmd.issue_order = function(uid, kind, tid)
            sorders[#sorders + 1] = { uid = uid, kind = kind, tid = tid }
            return ret_val
        end
        scmd.on_tick({ now = 3, log = function() end, note_valid_order = function() end }, 1.0, false)
        return sorders
    end
    local nil_orders = run_stormer_return(nil)
    local false_orders = run_stormer_return(false)
    confirm(
        #nil_orders == 1 and nil_orders[1].kind == 'attack_target',
        'gap1 attack: nil-returning attack_target does not double-issue attack_move'
    )
    confirm(
        #false_orders == 1 and false_orders[1].kind == 'attack_target',
        'gap1 attack: false-returning attack_target does not double-issue attack_move'
    )
end

test_weak_spot_reachability_and_flank_rollup()
test_staging_breach_smoke_barrage_and_tank_leash()
test_shell_lifecycle_consolidate_calloff_and_saveload()
local function test_assess_sector_skips_static_weapon_contacts()
    local axis = { id = 1, x = 0, y = 3000 }
    local weapons = {
        { id = 901, x = 100, y = 3000, is_mg = true },
        { id = 902, x = -100, y = 3000, is_at_cannon = true },
    }
    local contacts = {
        { id = 901, x = 100, y = 3000, is_static = true, is_mg = true },
        { id = 902, x = -100, y = 3000, is_static = true, is_at_cannon = true },
        { id = 903, x = 200, y = 3000, is_static = true, is_mortar = true },
        { id = 904, x = 0, y = 3100, is_tank = false },
    }
    local res = Attack.assess_sector(Data, axis, weapons, contacts)
    confirm(res.mgs == 1 and res.at_cannons == 1, 'assess_sector still tallies static enemy_weapons')
    confirm(res.spotted_defs == 1.0, 'assess_sector skips is_static contacts (no double count)')
    confirm(not res.is_strongpoint, 'static contacts do not falsely trigger is_strongpoint >= 3')
end

test_walk_commit_full_trench_defense_and_wired_rules()
test_breach_release_at_fire_safety_and_multihop_staging()
test_multihop_covered_staging()
test_support_receipt_balloon_no_lockout_and_smoke_ray_fields()
test_gap10_endgame_surrender_ceasefire_and_cooldown()
test_gap11_difficulty_rpcs_priorities_and_rally_redirect()
test_pr1310_diplomacy_and_fire_priority_regressions()
test_gap1_attack_target_and_offmap_retreat_fog_safe()
test_gap1_retreat_fallback_mg_id_and_static_threat_filter()
test_assess_sector_skips_static_weapon_contacts()
print('test_battlecmd_attack: OK')
