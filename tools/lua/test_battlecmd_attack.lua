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

local function test_walk_commit_full_trench_defense_and_wired_rules()
    -- High #2 (24..70s walk commit via rec.group_id) & High #3 (no eviction when free_slots == 0)
    local orders, fires, cf_calls = {}, {}, 0
    local snap = {
        observer_id = 1,
        supply = 450,
        corps_stock = 0,
        desired_companies = 16,
        own_hq = { x = 0, y = -8000 },
        own_flags = { { id = 11, x = -2000, y = -4000 }, { id = 51, x = -3000, y = 2000 } },
        enemy_flags = { { id = 52, x = 3000, y = 2000 } },
        own_flags_held = 2,
        enemy_flags_held = 1,
        own_trenches = {
            { id = 101, x = -3000, y = 1800, free_slots = 0, is_comm = false },
            { id = 102, x = 3000, y = -1500, free_slots = 2, is_comm = false },
            { id = 103, x = -2000, y = -3800, free_slots = 0, is_comm = false },
            { id = 104, x = 0, y = -7000, free_slots = 2, is_comm = false },
        },
        enemy_trenches = { { id = 201, x = 3000, y = 1800, free_slots = 2, is_comm = false } },
        all_trenches = {
            { id = 101, x = -3000, y = 1800, free_slots = 0, is_comm = false },
            { id = 102, x = 3000, y = -1500, free_slots = 2, is_comm = false },
            { id = 103, x = -2000, y = -3800, free_slots = 0, is_comm = false },
            { id = 201, x = 3000, y = 1800, free_slots = 2, is_comm = false },
        },
        fallback_trench = { id = 104, x = 0, y = -7000, free_slots = 2, is_comm = false },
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
    cmd.attack = {
        phase = 'ASSAULT',
        phase_since_t = 10,
        assault_since_t = 10,
        axis_id = 52,
        axis_x = 3000,
        axis_y = 2000,
        axis_kind = 'CONTROL_POINT',
        initial_enemy_flags = 2,
        initial_enemy_flag_ids = { [51] = true, [52] = true },
        captured_flags = 1,
        axis_losses = 0,
        failed_axes = {},
        last_reinforce_t = 42.0,
        last_fire_t = -999.0,
        barrage_end_t = 0.0,
        suppression_end_t = 0.0,
    }
    local ctx = { now = 12, log = function() end, note_valid_order = function() end }
    cmd.on_tick(ctx, 1.0, false)
    -- Verify unit 5 in full captured trench 101 was NOT evicted, and AT cannon fire was queued for tank 7!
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
    confirm(r_cf.ceasefire == true and cf_calls == 1, 'ceasefire invokes live issue_ceasefire consumer once')
end

test_weak_spot_reachability_and_flank_rollup()
test_staging_breach_smoke_barrage_and_tank_leash()
test_shell_lifecycle_consolidate_calloff_and_saveload()
test_walk_commit_full_trench_defense_and_wired_rules()
print('test_battlecmd_attack: OK')
