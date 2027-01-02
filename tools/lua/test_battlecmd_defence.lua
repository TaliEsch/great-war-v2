-- Offline unit tests for Step 2 (Pre-Battle Siting, Unified Defence, Flexible Garrison, Retake/Seal).
local loader = dofile('tools/lua/harness.lua')
local load_file, make_box = loader(arg[2])
local base = (arg[1] or 'mod/Data/luaversions/current/lua/') .. 'AI/Commander/V2_BattleCmd_'
local function grab(part)
    return load_file(base .. part .. '.lua', make_box())
end
local confirm = select(2, dofile('tools/lua/harness.lua'))
local Data, Core, Takeover, Shell = grab('Data'), grab('Core'), grab('Takeover'), grab('Shell')
local Siting, Defence = grab('Siting'), grab('Defence')
local DefenceOps, TankCoord, SupportCfg = grab('DefenceOps'), grab('TankCoord'), grab('SupportData')

local function test_siting_d01_d03_d11_a10_and_merge8()
    local profile = Core.build_capability_profile(Data, {
        [Data.TECHS.trench_l3] = true,
        [Data.TECHS.wire] = true,
        [Data.TECHS.mortar] = true,
        [Data.TECHS.concrete_mg] = true,
    }, nil, 'Normal')

    -- D01: 3 legal rear sites, only 2 cover the exposed front trench from distinct angles.
    local cands = {
        trenches = {
            { id = 1, x = -900, y = -1200, facing = 45, is_diagonal = true, is_rear_junction = true },
            { id = 2, x = 900, y = -1200, facing = 135, is_diagonal = true, is_front_flag = true },
            { id = 3, x = 0, y = -1400, facing = 270, is_diagonal = false }, -- faces away (0 cover!)
        },
        comms = {
            { id = 10, x = -450, y = -1200, a_id = 1, b_id = 2, price = 2 },
            { id = 11, x = 0, y = -1200, a_id = 1, b_id = 2, price = 2 }, -- redundant (must skip!)
        },
        -- D03 + D11: 2 separated MGs cross-firing across wire gap (0, 200) and forest exit (0, 200).
        mgs = {
            {
                id = 20,
                x = -800,
                y = -300,
                facing = 215,
                weapon_kind = 'spur_mg',
                is_rear_oblique = true,
                price = 30,
            },
            {
                id = 21,
                x = 800,
                y = -300,
                facing = 145,
                weapon_kind = 'turret_mg',
                is_rear_oblique = true,
                price = 30,
            },
        },
        mortars = {
            { id = 30, x = 0, y = -1600, price = 30 },
        },
        wires = {
            { id = 40, x = 0, y = 200, price = 7 }, -- inside MG arcs -> allowed
            { id = 41, x = 6000, y = -5000, price = 7 }, -- outside all arcs -> forbidden (MERGE #8)
        },
    }
    local ctx = {
        seed = 42,
        front_targets = { { x = 0, y = 0 } },
        wire_gaps = { { x = 0, y = 200 } },
        forest_exits = { { x = 0, y = 200 } },
    }
    local plan = Siting.plan_prebattle(Data, Core, profile, 'defend', 600, cands, ctx)
    confirm(#plan.trenches == 2, 'D01 builds only the 2 covering rear works')
    confirm(#plan.comms == 1, '0 redundant or dangling comm trenches')
    confirm(plan.remaining_supply >= plan.reserve_floor, 'never breaches live battle reserve floor')
    local mg_cnt, wire_cnt = 0, 0
    for i = 1, #plan.firepower do
        local fp = plan.firepower[i]
        if fp.kind == 'mg' then
            mg_cnt = mg_cnt + 1
        elseif fp.kind == 'wire' then
            wire_cnt = wire_cnt + 1
            confirm(fp.id == 40, 'wire strictly inside live MG arcs (MERGE #8)')
        end
    end
    confirm(mg_cnt == 2 and wire_cnt == 1, 'D03 both separated MG nests + covered wire only')
    confirm(#plan.upgrades >= 1 and plan.upgrades[1].id == 1, 'MERGE #8 upgrades rear junction keystone first')

    -- A10: constrained budget picks viable combined infantry + support over elite-only.
    local buy = Siting.select_combined_force(200, {
        { name = 'elite_only', total_cost = 190, has_infantry = true, has_support = false, score = 95 },
        { name = 'combined', total_cost = 180, has_infantry = true, has_support = true, score = 80 },
    })
    confirm(buy and buy.name == 'combined', 'A10 picks viable combined-arms force')
end

local function test_depth_garrison_and_merge2_4_5_7()
    -- D02: 6 fit companies, 2 front posts, 3 rear trenches, 1 central junction.
    local cos = {
        { id = 1 },
        { id = 2 },
        { id = 3 },
        { id = 4 },
        { id = 5 },
        { id = 6 },
    }
    local dep = Defence.plan_depth_deployment(
        cos,
        { { id = 101 }, { id = 102 } },
        { { id = 201 }, { id = 202 }, { id = 203 } },
        301
    )
    confirm(
        dep.front_count == 2 and dep.behind_count == 4 and dep.reserve_count >= 1 and dep.static_hq_count == 0
    )

    -- MERGE #5: lone enemy tank weighted 0.25x (does NOT cause high panic need).
    local lone_tank = { { id = 9, x = 0, y = 400, is_tank = true, hp = 1.0 } }
    local trs = { { id = 101, x = 0, y = 0, is_front = true } }
    local ev_tank = Defence.evaluate_garrison_need(Data, trs, lone_tank, {}, {})
    confirm(ev_tank[1].need < 0.50 and ev_tank[1].want == 0, 'MERGE #5 lone tank weighted 0.25x, no panic pull')

    -- MERGE #4: >=2 healthy enemy infantry closing <1500u on front trench -> reinforce to 2!
    local double_up = {
        { id = 10, x = 0, y = 900, hp = 0.9 },
        { id = 11, x = 200, y = 1000, hp = 0.9 },
    }
    local ev_dbl = Defence.evaluate_garrison_need(Data, trs, double_up, {}, {})
    confirm(ev_dbl[1].want == 2 and ev_dbl[1].reason == 'reinforce_against_double_up')

    -- MERGE #2: distant uncommitted enemy >3500u weighted 0.35x.
    local far_feint = { { id = 12, x = 0, y = 4200, hp = 1.0, firing = false, under_barrage = false } }
    local ev_far = Defence.evaluate_garrison_need(Data, trs, far_feint, {}, {})
    confirm(ev_far[1].need < 0.40)

    -- MERGE #7: HQ security (0 static while screened; forward block if faster; <=2 scramblers).
    confirm(Defence.decide_hq_security(false, 60, 20, 4).units_n == 0)
    confirm(Defence.decide_hq_security(true, 40, 20, 4).action == 'FORWARD_BLOCK')
    confirm(Defence.decide_hq_security(true, 25, 20, 4).action == 'SCRAMBLE_HQ')
end

local function test_retake_bait_flank_relief_raid_and_clock()
    local ready = { { id = 1, x = 0, y = -800, hp = 0.9 }, { id = 2, x = 200, y = -800, hp = 0.9 } }
    local target = { id = 50, x = 0, y = 0, enemy_disordered = true }

    -- D04 / D12: immediate coordinated Gegenstoss when disordered and >=2 companies ready.
    local imm = Defence.decide_counterattack(target, ready, { { id = 90, x = 0, y = 0 } }, {})
    confirm(imm.action == 'COUNTERATTACK_IMMEDIATE' and #imm.units == 2)

    -- MERGE #3 / PD07: never solo rush with 1 company; avoid killbox when heavy support >1.5x behind.
    local solo = Defence.decide_counterattack(target, { ready[1] }, { { id = 90, x = 0, y = 0 } }, {})
    confirm(solo.action == 'SEAL')
    local bait_enemies = {
        { id = 90, x = 0, y = 0 },
        { id = 91, x = 0, y = 1800 },
        { id = 92, x = 100, y = 1900 },
        { id = 93, x = -100, y = 1900 },
        { id = 94, x = 200, y = 2000 },
    }
    local bait = Defence.decide_counterattack(target, ready, bait_enemies, {})
    confirm(bait.action == 'COUNTERATTACK_PREPARED' and bait.reason == 'avoid_gegenstoss_killbox')

    -- D05: entrenched behind active MG -> suppress MG first.
    local mg_tgt = { id = 51, x = 0, y = 0, has_active_mg = true }
    local prep = Defence.decide_counterattack(mg_tgt, ready, { { id = 90, x = 0, y = 0 } }, {})
    confirm(prep.action == 'COUNTERATTACK_PREPARED' and prep.fire == 'counter_mg')

    -- MERGE #5: tanks at breach -> seal and shell tanks first.
    local tank_res = Defence.decide_counterattack(
        target,
        ready,
        { { id = 95, x = 0, y = 400, is_tank = true } },
        {}
    )
    confirm(tank_res.action == 'SEAL_ANTI_ARMOR')

    -- D14: flank refusal picks side trench while preserving sole front screen.
    local flk = Defence.plan_flank_refusal(
        { x = -2000, y = 0 },
        { { id = 301, x = -800, y = -200, covers_lost_wing = true, free_slots = 1 } },
        { { id = 1, hp = 0.9, sole_front_screen = true }, { id = 2, hp = 0.9, sole_front_screen = false } }
    )
    confirm(flk and flk.unit_id == 2 and flk.trench_id == 301)

    -- D08: zero-gap relief rotation (relief enters BEFORE wounded withdraws).
    local r1 = Defence.plan_relief_rotation(
        { id = 1, hp = 0.4, occupied_trench_id = 101 },
        { id = 2, hp = 0.9, occupied_trench_id = 201 },
        101,
        201
    )
    confirm(r1 and r1.phase == 'relief_enter_first' and r1.unit_id == 2)
    local r2 = Defence.plan_relief_rotation(
        { id = 1, hp = 0.4, occupied_trench_id = 101 },
        { id = 2, hp = 0.9, occupied_trench_id = 101 },
        101,
        201
    )
    confirm(r2 and r2.phase == 'wounded_withdraw_after_handoff' and r2.unit_id == 1)

    -- D13 + MERGE #9: scout first, withhold on MG, cap at 1 scout if low accounted mass near woods.
    local intel = Core.new_intel(Data)
    confirm(Defence.decide_empty_wing_raid(Data, Core, intel, 10, {}).action == 'SCOUT_FIRST')
    confirm(
        Defence.decide_empty_wing_raid(Data, Core, intel, 10, { revealed_loaded_mg = true }).action
            == 'WITHHOLD'
    )
    local ghost = Defence.decide_empty_wing_raid(
        Data,
        Core,
        intel,
        10,
        { scouted_empty = true, has_unscouted_woods_behind = true, own_flags_covered = true }
    )
    confirm(ghost.action == 'CAP_SCOUT_ONLY')
    local ok_raid = Defence.decide_empty_wing_raid(
        Data,
        Core,
        intel,
        10,
        { scouted_empty = true, has_unscouted_woods_behind = false, own_flags_covered = true }
    )
    confirm(ok_raid.action == 'LIMITED_RAID')

    -- D15 + MERGE #11: clock hold active <=120s when ahead on flags.
    confirm(Defence.is_clock_hold_active(Data, 60, 2, 1, true, false))
    confirm(not Defence.is_clock_hold_active(Data, 60, 1, 2, true, false))

    -- Outnumbered retake (>commit_n enemies at breach) seals and shells instead of suiciding.
    local mob_enemies = {
        { id = 80, x = 0, y = 100 },
        { id = 81, x = 100, y = 100 },
        { id = 82, x = -100, y = 100 },
        { id = 83, x = 200, y = 200 },
    }
    local outn = Defence.decide_counterattack(target, ready, mob_enemies, {})
    confirm(outn.action == 'SEAL' and outn.fire == 'pin_target', 'seals and shells when outnumbered at breach')

    -- Integration inside V2_BattleCmd_Shell: D06 withdrawal under lethal fire + single-owner registry + reinforce/fire.
    local issued, fired, reinforced = {}, {}, {}
    local snap = {
        time_remaining_s = 300,
        supply = 400,
        corps_stock = 10,
        desired_companies = 8,
        staging_trench_id = 201,
        own_flags_held = 2,
        enemy_flags_held = 1,
        trench_intact = true,
        under_bombardment = false,
        own_flags = { { x = 0, y = 0 } },
        own_trenches = {
            { id = 101, x = 0, y = 0, under_lethal_fire = true, is_front = true, free_slots = 1 },
            { id = 201, x = 0, y = -900, is_front = false, free_slots = 2 },
        },
        fallback_trench = { id = 201, x = 0, y = -900 },
        own_companies = { { id = 1, x = 0, y = 0, occupied_trench_id = 101, under_fire = true } },
        trenches = { { id = 101, x = 0, y = 0, facing = 90 }, { id = 201, x = 0, y = -900, facing = 90 } },
        links = { { 101, 201 } },
    }
    local opts = {
        side = 'def',
        role = 'defend',
        step_plugin = Defence.step_defence,
        snapshot_fn = function()
            return snap
        end,
        issue_order = function(uid, kind, tid)
            issued[#issued + 1] = { uid = uid, kind = kind, tid = tid }
        end,
        issue_fire = function(req)
            fired[#fired + 1] = req
        end,
        issue_reinforce = function(n_call, tr_id)
            reinforced[#reinforced + 1] = { n = n_call, tr = tr_id }
        end,
    }
    local cmd = Shell.new(Data, Core, opts)
    local holder = {}
    local hook_map = {}
    for _, hk in ipairs(Takeover.hook_keys()) do
        local grp, method = hk.group, hk.key
        hook_map[hk.name] = function(...)
            return Takeover.dispatch(holder.tk, grp, method, ...)
        end
    end
    holder.tk = Takeover.new(
        { AIData = { IsNotHistorical = true } },
        { enabled = true, wrappers = hook_map, commander = cmd }
    )
    Takeover.battle_start(holder.tk, 0)
    Takeover.tick(holder.tk, 1.0, 1.0)
    confirm(#issued == 1 and issued[1].tid == 201, 'D06 withdraws under lethal fire to fallback support trench')
    confirm(
        #reinforced == 1 and reinforced[1].n >= 2 and reinforced[1].tr == 201,
        'batches reinforcements to staging'
    )
    confirm(snap.own_trenches[2].free_slots == 2, 'snapshot free_slots never mutated')
    confirm(Core.reg_can_issue(cmd.registry, 1, 'withdraw'), 'single-owner registry tracks withdrawal')
    confirm(#fired == 0, 'no fire without targetable enemy')
end

local function test_walk_commitment_intel_attrs_and_two_tick_relief()
    -- 1. Walk commitment (Core.reg_transfer since_t/target_id) and 25 s shift hysteresis
    local issued = {}
    local cur_snap = {
        observer_id = 1,
        supply = 400,
        corps_stock = 0,
        own_companies = {
            { id = 11, x = 0, y = -800, hp = 1.0, occupied_trench_id = nil },
            { id = 12, x = 0, y = 0, hp = 1.0, occupied_trench_id = 102 },
        },
        own_trenches = {
            { id = 101, x = 0, y = 1000, free_slots = 2 },
            { id = 102, x = 0, y = 0, free_slots = 1 },
        },
        own_flags = { { id = 50, x = 0, y = 1000 } },
        own_flags_held = 1,
        enemy_flags_held = 0,
        fallback_trench = { id = 102, x = 0, y = 0 },
        raw_enemies = {
            { id = 801, x = 0, y = 1400, kind = 'tank', is_tank = true, hp = 0.85, firing = true },
        },
        time_remaining_s = 600,
    }
    local cmd = Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        snapshot_fn = function()
            return cur_snap
        end,
        vision_fn = function()
            return true, false, false
        end,
        step_plugin = Defence.step_defence,
        issue_order = function(uid, kind, tid, x, y)
            issued[#issued + 1] = { uid = uid, kind = kind, tid = tid, x = x, y = y }
        end,
    })
    local ctx = {
        now = 10,
        log = function() end,
        note_valid_order = function() end,
    }
    cmd.on_tick(ctx, 1.0, false)
    local tank_c = cmd.intel.contacts[801]
    confirm(
        tank_c and tank_c.is_tank == true and tank_c.hp == 0.85 and tank_c.firing == true,
        'Core.intel_update preserves is_tank, hp, and firing'
    )
    local orders_t1 = #issued
    confirm(orders_t1 >= 1 and issued[1].uid == 11 and issued[1].tid == 101, 'walking company ordered to 101')
    confirm(Core.reg_owner(cmd.registry, 11).since_t == 10, 'reg_transfer records since_t')
    confirm(Core.reg_owner(cmd.registry, 11).target_id == 101, 'reg_transfer records target_id')
    -- Tick 2 at t=15: walking company 11 is still in open -> walk commitment must hold (no duplicate order)
    ctx.now = 15
    cmd.on_tick(ctx, 1.0, false)
    confirm(#issued == orders_t1, 'walk commitment prevents re-ordering walking company at t=15')

    -- 2. Two-tick relief rotation through Shell/step_defence with true target XY
    local relief_orders = {}
    local rsnap = {
        observer_id = 1,
        supply = 400,
        corps_stock = 0,
        own_companies = {
            { id = 21, x = 100, y = 1000, hp = 0.40, occupied_trench_id = 301 },
            { id = 22, x = 100, y = -1000, hp = 0.95, occupied_trench_id = 302 },
        },
        own_trenches = {
            { id = 301, x = 100, y = 1000, free_slots = 1 },
            { id = 302, x = 100, y = -1000, free_slots = 1 },
        },
        own_flags = { { id = 60, x = 100, y = 1000 } },
        own_flags_held = 1,
        enemy_flags_held = 0,
        fallback_trench = { id = 302, x = 100, y = -1000 },
        raw_enemies = {},
        time_remaining_s = 600,
    }
    local rcmd = Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        snapshot_fn = function()
            return rsnap
        end,
        vision_fn = function()
            return true, false, false
        end,
        step_plugin = Defence.step_defence,
        issue_order = function(uid, kind, tid, x, y)
            relief_orders[#relief_orders + 1] = { uid = uid, kind = kind, tid = tid, x = x, y = y }
        end,
    })
    ctx.now = 40
    rcmd.on_tick(ctx, 1.0, false)
    confirm(
        #relief_orders >= 1
            and relief_orders[1].uid == 22
            and relief_orders[1].tid == 301
            and relief_orders[1].y == 1000,
        'relief phase 1 sends reserve to front trench with front trench XY'
    )
    -- Simulate reserve arrival in front trench 301; next tick must withdraw wounded 21 to fallback 302 XY
    rsnap.own_companies[2].occupied_trench_id = 301
    rsnap.own_companies[2].y = 1000
    rsnap.own_trenches[1].free_slots = 0
    rsnap.own_trenches[2].free_slots = 2
    ctx.now = 45
    rcmd.on_tick(ctx, 1.0, false)
    local found_withdraw = false
    for i = 1, #relief_orders do
        local o = relief_orders[i]
        if o.uid == 21 and o.tid == 302 and o.y == -1000 then
            found_withdraw = true
        end
    end
    confirm(found_withdraw, 'relief phase 2 withdraws wounded company to fallback trench with fallback XY')
end

local function test_tank_walking_liveness_and_fire_queue_bound()
    -- 1. Tank companies never get trench orders and neither tanks nor walking infantry trip liveness
    local issued = {}
    local snap = {
        observer_id = 1,
        supply = 400,
        corps_stock = 0,
        own_companies = {
            { id = 41, x = 0, y = -900, hp = 1.0, occupied_trench_id = nil, is_tank = true },
            { id = 42, x = 0, y = -800, hp = 1.0, occupied_trench_id = nil, is_tank = false },
        },
        own_trenches = { { id = 401, x = 0, y = 1000, free_slots = 2 } },
        own_flags = { { id = 70, x = 0, y = 1000 } },
        own_flags_held = 1,
        enemy_flags_held = 0,
        fallback_trench = { id = 401, x = 0, y = 1000 },
        raw_enemies = {
            { id = 901, x = 100, y = 1200, kind = 'tank', is_tank = true, hp = 1.0 },
            { id = 902, x = 150, y = 1250, kind = 'company', hp = 1.0 },
            { id = 903, x = 180, y = 1300, kind = 'company', hp = 1.0 },
        },
        time_remaining_s = nil,
    }
    local dep = Defence.plan_depth_deployment(snap.own_companies, snap.own_trenches, {}, 401)
    for i = 1, #dep.assignments do
        confirm(dep.assignments[i].unit_id ~= 41, 'plan_depth_deployment skips tanks')
    end
    local cmd = Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        snapshot_fn = function()
            return snap
        end,
        vision_fn = function()
            return true, false, false
        end,
        step_plugin = Defence.step_defence,
        issue_order = function(uid, kind, tid)
            issued[#issued + 1] = { uid = uid, kind = kind, tid = tid }
        end,
        issue_fire = function()
            return false
        end,
    })
    local ctx = { now = 1, log = function() end, note_valid_order = function() end }
    local r1 = cmd.on_tick(ctx, 1.0, false)
    confirm(
        r1.issued == 1 and issued[1].uid == 42,
        'only infantry ordered to trench; failed fire does not count'
    )
    for t = 2, 25 do
        ctx.now = t
        local r = cmd.on_tick(ctx, 1.0, false)
        confirm(
            r.has_idle_or_threat == false,
            'tank + walking infantry must not flag has_idle_or_threat at t=' .. tostring(t)
        )
        confirm(#cmd.fire_desk.requests <= 3, 'fire_desk queue stays bounded across ticks')
    end
    -- Clear visible enemies: fire_desk queue must drain to 0 (no stale priority-90 leak)
    snap.raw_enemies = {}
    ctx.now = 26
    cmd.on_tick(ctx, 1.0, false)
    confirm(#cmd.fire_desk.requests == 0, 'fire_desk clears stale requests when enemies disappear')

    -- 2. Garrisoned defenders under fire for 25 ticks must NOT trigger has_idle_or_threat rollback
    snap.own_companies = {
        { id = 42, x = 0, y = 1000, hp = 0.80, occupied_trench_id = 401, under_fire = true },
    }
    snap.own_trenches = { { id = 401, x = 0, y = 1000, free_slots = 1 } }
    for t = 30, 55 do
        ctx.now = t
        local r = cmd.on_tick(ctx, 1.0, false)
        confirm(
            r.has_idle_or_threat == false,
            'garrisoned defender holding trench under fire must not trip liveness at t=' .. tostring(t)
        )
    end

    -- 3. Counterattack unit selection excludes tanks and invalid companies
    local dec = Defence.decide_counterattack(
        { id = 70, kind = 'flag', x = 0, y = 1000, enemy_disordered = true },
        {
            { id = 501, x = 0, y = 400, hp = 1.0, is_tank = true },
            { id = 502, x = 0, y = 450, hp = 1.0, valid = false },
            { id = 503, x = 0, y = 500, hp = 1.0 },
            { id = 504, x = 0, y = 550, hp = 1.0 },
        },
        { { id = 999, x = 50, y = 1000 } },
        {}
    )
    confirm(
        dec.action == 'COUNTERATTACK_IMMEDIATE' and #dec.units == 2,
        'retake commits two valid infantry companies'
    )
    for i = 1, #dec.units do
        confirm(dec.units[i] ~= 501 and dec.units[i] ~= 502, 'retake excludes tanks and invalid companies')
    end

    -- 4. One open trench slot shared by 1 walking and 1 waiting company must NOT trip liveness;
    --    failed reinforcement (returning false) must NOT increment issued.
    local wait_snap = {
        observer_id = 1,
        supply = 400,
        corps_stock = 4,
        desired_companies = 8,
        own_companies = {
            { id = 601, x = 0, y = -800, hp = 1.0, occupied_trench_id = nil },
            { id = 602, x = 50, y = -820, hp = 1.0, occupied_trench_id = nil },
        },
        own_trenches = { { id = 610, x = 0, y = 1000, free_slots = 1 } },
        own_flags = { { id = 75, x = 0, y = 1000 } },
        own_flags_held = 1,
        enemy_flags_held = 0,
        fallback_trench = { id = 610, x = 0, y = 1000 },
        staging_trench_id = 610,
        raw_enemies = {},
        time_remaining_s = nil,
    }
    local wcmd = Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        snapshot_fn = function()
            return wait_snap
        end,
        vision_fn = function()
            return true, false, false
        end,
        step_plugin = Defence.step_defence,
        issue_order = function() end,
        issue_reinforce = function()
            return false
        end,
    })
    ctx.now = 1
    local wr1 = wcmd.on_tick(ctx, 1.0, false)
    confirm(wr1.issued == 1, 'only the one trench order counts; failed reinforce does not increment issued')
    for t = 2, 25 do
        ctx.now = t
        local wr = wcmd.on_tick(ctx, 1.0, false)
        confirm(
            wr.has_idle_or_threat == false,
            'waiting company with all slots reserved by active walk must not trip liveness at t=' .. tostring(t)
        )
    end
end

local function test_p313d_siting_and_defence_rules_and_faults()
    -- 1. P313d exact Sedan-D0 North 2-trench siting + F16 dangling comm rejection
    local prof = Core.build_capability_profile(Data, { [Data.TECHS.trench_l2] = true }, nil, 'Normal')
    local p313_cands = {
        trenches = {
            { id = 1, x = -7180, y = 3620, facing = 269.978, is_front_flag = true },
            { id = 2, x = 7220, y = 3620, facing = 269.978, is_front_flag = true },
            { id = 3, x = -4000, y = 8000, facing = 90 },
            { id = 4, x = -3000, y = 8000, facing = 90 },
        },
        comms = { { id = 10, x = -3500, y = 8000, facing = 0, a_id = 3, b_id = 4, price = 2 } },
        mgs = {},
        mortars = {},
        wires = {},
        guns = {},
    }
    local p313_plan = Siting.plan_prebattle(Data, Core, prof, 'defend', 12000, p313_cands, {
        seed = 1917,
        own_flags = { { id = 51, x = -7180, y = 5900 }, { id = 52, x = 7660, y = 5660 } },
        front_targets = { { x = -7180, y = 2720 }, { x = 7220, y = 2720 } },
        fwd_y = -1,
    })
    confirm(#p313_plan.trenches == 2, 'P313d buys both north flag trenches')
    confirm(#p313_plan.comms == 0, 'F16 rejects dangling comm between unbuilt trenches')

    -- 2. F06 slot-capped depth deployment + zero-trench flag garrison & intermediate reserve cover
    local cos8 = {}
    for i = 1, 8 do
        cos8[i] = { id = 900 + i, x = -940, y = 10820, hp = 1.0 }
    end
    local dep_cap = Defence.plan_depth_deployment(
        cos8,
        { { id = 10, x = -7180, y = 3620, free_slots = 1 }, { id = 11, x = 7220, y = 3620, free_slots = 1 } },
        { { id = 20, x = 0, y = 8000, free_slots = 2 } },
        20,
        {
            own_hq = { x = -940, y = 10820 },
            own_flags = { { id = 51, x = -7180, y = 5900 }, { id = 52, x = 7660, y = 5660 } },
        }
    )
    local by_tr = {}
    for i = 1, #dep_cap.assignments do
        local tid = dep_cap.assignments[i].trench_id
        if tid then
            by_tr[tid] = (by_tr[tid] or 0) + 1
        end
    end
    confirm((by_tr[20] or 0) <= 2, 'F06 depth deploy never crams >free_slots into rear trench')

    -- 3. Rules 1, 3, 4 & F06: zero trenches -> garrisons both X and Y, stages reserves between HQ & flags,
    --    and answers contested flag Y with fire + nearest reserve
    local orders, fires = {}, {}
    local z_snap = {
        observer_id = 1,
        supply = 800,
        corps_stock = 0,
        own_hq = { x = -940, y = 10820 },
        own_flags = { { id = 51, x = -7180, y = 5900 }, { id = 52, x = 7660, y = 5660 } },
        own_flags_held = 2,
        enemy_flags_held = 2,
        own_trenches = {},
        all_trenches = {},
        own_companies = {
            { id = 1, x = -940, y = 10820, hp = 1.0 },
            { id = 2, x = -900, y = 10820, hp = 1.0 },
            { id = 3, x = -860, y = 10820, hp = 1.0 },
            { id = 4, x = -820, y = 10820, hp = 1.0 },
            { id = 5, x = -780, y = 10820, hp = 1.0 },
            { id = 6, x = -740, y = 10820, hp = 1.0 },
        },
        raw_enemies = { { id = 801, x = 7660, y = 4200, hp = 1.0, kind = 'company' } },
    }
    local function rec_order(uid, kind, tid, x, y)
        orders[#orders + 1] = { uid = uid, kind = kind, tid = tid, x = x, y = y }
        return true
    end
    local function rec_fire(req)
        fires[#fires + 1] = req
        return true
    end
    local zcmd = Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        step_plugin = Defence.step_defence,
        snapshot_fn = function()
            return z_snap
        end,
        vision_fn = function()
            return true, false, false
        end,
        issue_order = rec_order,
        issue_fire = rec_fire,
    })
    local ctx = { now = 1.0, log = function() end, note_valid_order = function() end }
    zcmd.on_tick(ctx, 1.0, false)
    local to_x, to_y, to_res = 0, 0, 0
    for i = 1, #orders do
        if orders[i].tid == 51 then
            to_x = to_x + 1
        elseif orders[i].tid == 52 then
            to_y = to_y + 1
        elseif orders[i].y and orders[i].y < 10000 and orders[i].y > 5600 then
            to_res = to_res + 1
        end
    end
    confirm(to_x == 2 and to_y == 2, 'zero-trench defence garrisons both flags X and Y')
    confirm(to_res == 2, 'surplus reserves stage in intermediate cover between HQ and flags')
    confirm(#fires >= 1 and fires[1].kind == 'pin_target', 'contested flag Y receives priority fire')
end

local function test_p313d_two_strike_lock_and_retake_isolation()
    -- 4. Rule 5 + F05 + F13: 2-strike ineffective walk blacklist, same-group lock, and two-flag retake isolation
    local ctx = { now = 1.0, log = function() end, note_valid_order = function() end }
    local reg = Core.new_registry(Data)
    confirm(Core.reg_transfer(reg, 77, 'def', 'garrison', 'GARRISON', 1.0, 'a', false, 10) == true)
    local ok_sw = Core.reg_transfer(reg, 77, 'def', 'garrison', 'GARRISON', 2.0, 'b', false, 11)
    confirm(ok_sw == false, 'F05 reg_transfer enforces lock on same-group target change')

    local stall_orders = {}
    local s_snap = {
        observer_id = 1,
        supply = 400,
        corps_stock = 0,
        own_flags = { { id = 51, x = 0, y = 0 } },
        own_trenches = {
            { id = 501, x = 0, y = 0, free_slots = 1 },
            { id = 502, x = 600, y = 0, free_slots = 1 },
        },
        own_companies = { { id = 57, x = 0, y = -300, hp = 1.0 } },
        raw_enemies = {},
    }
    local scmd = Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        step_plugin = Defence.step_defence,
        snapshot_fn = function()
            return s_snap
        end,
        issue_order = function(uid, _, tid)
            stall_orders[#stall_orders + 1] = { uid = uid, tid = tid }
            return true
        end,
    })
    for _, ts in ipairs({ 1.0, 31.0, 61.0 }) do
        ctx.now = ts
        scmd.on_tick(ctx, 1.0, false)
    end
    confirm(
        #stall_orders == 3
            and stall_orders[1].tid == 501
            and stall_orders[2].tid == 501
            and stall_orders[3].tid == 502,
        'Rule 5 switches away from trench 501 after 2 stalled 28s attempts'
    )

    -- F13: second lost flag at t+1 must not steal companies on active retake of first flag
    local r_orders = {}
    local lost = { { id = 701, kind = 'flag', x = -2000, y = -3000, enemy_disordered = true } }
    local rcmd = Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        step_plugin = Defence.step_defence,
        snapshot_fn = function()
            return {
                own_companies = {
                    { id = 1, x = 0, y = -5000, hp = 1 },
                    { id = 2, x = 100, y = -5000, hp = 1 },
                    { id = 3, x = -100, y = -5000, hp = 1 },
                },
                own_trenches = {},
                all_trenches = {},
                own_flags = {},
                lost_targets = lost,
                raw_enemies = {},
            }
        end,
        issue_order = function(uid, _, tid)
            r_orders[#r_orders + 1] = { uid = uid, tid = tid }
            return true
        end,
    })
    ctx.now = 10.0
    rcmd.on_tick(ctx, 1.0, false)
    lost[2] = { id = 702, kind = 'flag', x = 2000, y = -3000, enemy_disordered = true }
    ctx.now = 11.0
    rcmd.on_tick(ctx, 1.0, false)
    for i = 1, #r_orders do
        confirm(r_orders[i].tid ~= 702, 'F13 second lost flag does not steal active retake group')
    end
end

test_siting_d01_d03_d11_a10_and_merge8()
test_depth_garrison_and_merge2_4_5_7()
test_retake_bait_flank_relief_raid_and_clock()
test_walk_commitment_intel_attrs_and_two_tick_relief()
test_tank_walking_liveness_and_fire_queue_bound()
local function make_single_flag_snap(own_trenches, own_companies)
    return {
        observer_id = 1,
        supply = 400,
        corps_stock = 0,
        own_hq = { x = 0, y = 8000 },
        own_flags = { { id = 51, x = 0, y = 3000 } },
        own_trenches = own_trenches,
        own_companies = own_companies,
        raw_enemies = {},
    }
end

local function make_two_flag_contest_snap(own_companies)
    return {
        observer_id = 1,
        supply = 400,
        corps_stock = 0,
        own_hq = { x = 0, y = 8000 },
        own_flags = { { id = 51, x = -6000, y = 4000 }, { id = 52, x = 6000, y = 4000 } },
        own_trenches = {
            { id = 201, x = 6000, y = 3200, free_slots = 2 },
            { id = 202, x = -6000, y = 3200, free_slots = 0 },
        },
        own_companies = own_companies,
        raw_enemies = { { id = 900, x = 6000, y = 2600, hp = 1.0, kind = 'company' } },
    }
end

local function make_def_test_cmd(snap, issue_fn, see_all)
    return Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        step_plugin = Defence.step_defence,
        snapshot_fn = function()
            return snap
        end,
        vision_fn = see_all and function()
            return true, false, false
        end or nil,
        issue_order = issue_fn,
    })
end

local function test_review_fixes_contest_ttl_slots_wire_and_reserves()
    -- 1. Medium #5: rotated wire suffix _03 preserved under Razorwire upgrade
    local prof = Core.build_capability_profile(
        Data,
        { [Data.TECHS.wire] = true, [Data.TECHS.razorwire] = true },
        nil,
        'Normal'
    )
    local wplan = Siting.plan_prebattle(Data, Core, prof, 'defend', 1000, {
        trenches = { { id = 1, x = 0, y = -3000, facing = 90, is_front_flag = true } },
        comms = {},
        mgs = { { id = 2, x = -200, y = -3000, facing = 270, weapon_kind = 'spur_mg', price = 30 } },
        mortars = {},
        wires = { { id = 3, x = 0, y = -2200, facing = 90, obj_type = 'GRID_PLACE_BARBWIRE_03', price = 15 } },
        guns = {},
    }, { seed = 7, front_targets = { { x = 0, y = -2000 } }, wire_gaps = { { x = 0, y = -2000 } } })
    local saw_rw03 = false
    for i = 1, #wplan.firepower do
        if wplan.firepower[i].obj_type == 'GRID_PLACE_RAZORWIRE_03' then
            saw_rw03 = true
        end
    end
    confirm(saw_rw03, 'Medium #5 preserves rotated _03 wire suffix on Razorwire upgrade')

    -- 2. Medium #6: free_slots == 0 is not turned into 1, and front reserve_junction_id obeys front_slots
    local dep0 = Defence.plan_depth_deployment(
        { { id = 1, x = 0, y = 0 }, { id = 2, x = 0, y = 0 }, { id = 3, x = 0, y = 0 } },
        { { id = 10, x = 0, y = -1000, free_slots = 1 }, { id = 11, x = 200, y = -1000, free_slots = 0 } },
        {},
        10
    )
    local cnt10, cnt11 = 0, 0
    for i = 1, #dep0.assignments do
        if dep0.assignments[i].trench_id == 10 then
            cnt10 = cnt10 + 1
        elseif dep0.assignments[i].trench_id == 11 then
            cnt11 = cnt11 + 1
        end
    end
    confirm(cnt10 <= 1 and cnt11 == 0, 'Medium #6 clamps free_slots==0 and caps front reserve_junction_id')

    -- 3. High #2: contest_<fk> trench walkers counted & do not drain army or strip other flag garrison
    local c_orders = {}
    local c_snap = make_two_flag_contest_snap({
        { id = 1, x = -6000, y = 3200, hp = 1.0, occupied_trench_id = 202 },
        { id = 2, x = -6000, y = 3200, hp = 1.0, occupied_trench_id = 202 },
        { id = 3, x = 0, y = 7000, hp = 1.0 },
        { id = 4, x = 100, y = 7000, hp = 1.0 },
        { id = 5, x = 200, y = 7000, hp = 1.0 },
        { id = 6, x = 300, y = 7000, hp = 1.0 },
    })
    local ccmd = make_def_test_cmd(c_snap, function(uid, kind, tid)
        c_orders[#c_orders + 1] = { uid = uid, kind = kind, tid = tid }
        return true
    end, true)
    local ctx = { now = 1.0, log = function() end, note_valid_order = function() end }
    ccmd.on_tick(ctx, 1.0, false)
    local after_t1 = #c_orders
    ctx.now = 3.0
    ccmd.on_tick(ctx, 1.0, false)
    confirm(
        after_t1 == 2 and #c_orders == 2,
        'High #2 counts contest_<fk> trench walkers and stops draining army'
    )
    for i = 1, #c_orders do
        confirm(c_orders[i].uid ~= 1 and c_orders[i].uid ~= 2, 'High #2 never strips flag 51 garrison')
    end

    -- 4. High #3: failed attack_move clears target_id so unit retries cleanly without 90s freeze
    local fail_mode = true
    local f_orders = {}
    local f_snap = make_single_flag_snap({}, { { id = 9, x = 0, y = 7800, hp = 1.0 } })
    local fcmd = make_def_test_cmd(f_snap, function(uid, kind, tid)
        if fail_mode then
            return false
        end
        f_orders[#f_orders + 1] = { uid = uid, kind = kind, tid = tid }
        return true
    end, false)
    ctx.now = 1.0
    fcmd.on_tick(ctx, 1.0, false)
    fail_mode = false
    ctx.now = 3.0
    fcmd.on_tick(ctx, 1.0, false)
    confirm(#f_orders == 1, 'High #3 failed attack_move does not freeze unit for 90s')
end

local function test_liveness_ttl_settled_reserves_and_source_flag_floor()
    local ctx = { now = 1.0, log = function() end, note_valid_order = function() end }
    -- 1a. Persistent enter_trench API failure on trench 301 blacklists after 2 strikes & switches to 302
    local sw_orders = {}
    local sw_snap = make_single_flag_snap({
        { id = 301, x = 0, y = 3200, free_slots = 1 },
        { id = 302, x = 0, y = 2600, free_slots = 1 },
    }, { { id = 10, x = 0, y = 7800, hp = 1.0 } })
    local sw_cmd = make_def_test_cmd(sw_snap, function(uid, kind, tid)
        if kind == 'enter_trench' and tid == 301 then
            return false
        end
        sw_orders[#sw_orders + 1] = { uid = uid, kind = kind, tid = tid }
        return true
    end, false)
    for _, ts in ipairs({ 1.0, 2.0, 3.0 }) do
        ctx.now = ts
        sw_cmd.on_tick(ctx, 1.0, false)
    end
    confirm(
        #sw_orders == 1 and sw_orders[1].kind == 'enter_trench' and sw_orders[1].tid == 302,
        'High #1 persistent enter_trench fail blacklists 301 after 2 strikes and switches to 302'
    )

    -- 1b. Persistent enter_trench API failure on sole trench falls back to cover before 20s watchdog
    local fb_orders = {}
    local fb_snap = make_single_flag_snap(
        { { id = 301, x = 0, y = 3000, free_slots = 1 } },
        { { id = 11, x = 0, y = 7800, hp = 1.0 } }
    )
    local fb_cmd = make_def_test_cmd(fb_snap, function(uid, kind, tid)
        if kind == 'enter_trench' then
            return false
        end
        fb_orders[#fb_orders + 1] = { uid = uid, kind = kind, tid = tid }
        return true
    end, false)
    for _, ts in ipairs({ 16.0, 17.0, 30.0 }) do
        ctx.now = ts
        fb_cmd.on_tick(ctx, 1.0, false)
    end
    confirm(
        #fb_orders == 1 and fb_orders[1].kind == 'attack_move',
        'High #1 persistent sole-trench fail blacklists and falls back to cover before 20s watchdog'
    )

    -- 2. Post-hydration settled reserve_cover & cover_points flag post stay stable (0 false watchdog, 0 eviction)
    local res_orders = {}
    local r_snap = make_single_flag_snap({}, {
        { id = 1, x = 0, y = 3000, hp = 1.0 },
        { id = 2, x = 0, y = 4500, hp = 1.0 },
        { id = 3, x = -680, y = 5600, hp = 1.0 },
    })
    r_snap.cover_points = { { x = 0, y = 4000, kind = 'forest' } }
    local rcmd = make_def_test_cmd(r_snap, function(uid, kind, tid)
        res_orders[#res_orders + 1] = { uid = uid, kind = kind, tid = tid }
        return true
    end, false)
    for _, ts in ipairs({ 1.0, 22.0, 65.0, 125.0 }) do
        ctx.now = ts
        local res = rcmd.on_tick(ctx, 1.0, false)
        confirm(
            res.has_idle_or_threat == false,
            'High #2 settled reserve and cover_points defender never trip liveness at t=' .. tostring(ts)
        )
    end
    confirm(
        #res_orders == 0,
        'Medium #2 & Low #8 settled cover_points flag post and reserve hold without eviction'
    )

    -- 3. Medium #3 & High #1: 3-co flag keeps 2 defenders and contest skips blocked trench 201
    local m_orders = {}
    local m_snap = make_two_flag_contest_snap({
        { id = 1, x = -6000, y = 3200, hp = 1.0, occupied_trench_id = 202 },
        { id = 2, x = -6000, y = 3200, hp = 1.0, occupied_trench_id = 202 },
        { id = 3, x = -5900, y = 3200, hp = 1.0 },
    })
    local mcmd = make_def_test_cmd(m_snap, function(uid, kind, tid)
        if kind == 'enter_trench' and tid == 201 then
            return false
        end
        m_orders[#m_orders + 1] = { uid = uid, kind = kind, tid = tid }
        return true
    end, true)
    for _, ts in ipairs({ 1.0, 2.0, 3.0 }) do
        ctx.now = ts
        mcmd.on_tick(ctx, 1.0, false)
    end
    confirm(
        #m_orders == 1 and m_orders[1].uid == 3 and m_orders[1].kind == 'attack_move',
        'Medium #3 & High #1 pulls 1 spare from 3-co flag and skips blocked contest trench 201'
    )
end

local function test_deployment_slot_and_entrance_planning()
    local trs_dep = {
        { id = 10, x = 6000, y = -2000, is_front = true, is_comm = false, free_slots = 2 },
        { id = 11, x = 5000, y = -2200, is_front = true, is_comm = false, free_slots = 2 },
        { id = 12, x = -4000, y = -3500, is_front = false, is_comm = false, free_slots = 2 },
        { id = 13, x = 5500, y = -5000, is_front = false, is_comm = false, free_slots = 2 },
        { id = 14, x = 5500, y = -3500, is_front = false, is_comm = true, free_slots = 2 },
    }
    local aplan = Siting.plan_deployment_slots('attack', trs_dep, {
        own_hq = { x = 0, y = -8000 },
        own_flags = { { id = 51, x = -4000, y = -4000 } },
        enemy_flags = { { id = 61, x = 6000, y = 4000 } },
        max_companies = 7,
    })
    confirm(
        #aplan >= 3 and aplan[1].trench_id == 10 and aplan[1].role_tag == 'wave1',
        'attack deploys Wave 1 into front jump-off trench 10'
    )
    local saw_guard, saw_sup = false, false
    for i = 1, #aplan do
        confirm(aplan[i].trench_id ~= 14, 'comm trench 14 excluded from direct company slots')
        if aplan[i].trench_id == 12 and aplan[i].role_tag == 'flag_guard' then
            saw_guard = true
        elseif aplan[i].trench_id == 13 and aplan[i].role_tag == 'support' then
            saw_sup = true
        end
    end
    confirm(saw_guard and saw_sup, 'attack assigns flag_guard (12) and rear support (13) behind Wave 1')

    local dplan = Siting.plan_deployment_slots('defend', trs_dep, {
        own_hq = { x = 0, y = -8000 },
        own_flags = { { id = 51, x = -4000, y = -4000 } },
        max_companies = 4,
    })
    confirm(
        dplan[1].trench_id == 12 and dplan[1].role_tag == 'flag_guard',
        'defence fills flag trench 12 first'
    )

    local ent = Siting.pick_reinforce_entrance(
        { { id = 1, x = -6000, y = -9000 }, { id = 2, x = 0, y = -9000 }, { id = 3, x = 6000, y = -9000 } },
        { x = 5800, y = 4000 },
        { x = 0, y = -8000 }
    )
    confirm(
        ent.from_magnet == true and ent.id == 3 and ent.x == 6000,
        'pick_reinforce_entrance selects nearest east magnet'
    )
end

local function has_order_match(list, pred)
    for i = 1, #list do
        if pred(list[i]) then
            return true
        end
    end
    return false
end

local function make_gap7_cmd(snap, orders, fires, features)
    local function get_snap()
        return snap
    end
    local function see_all()
        return true, false, false
    end
    local function on_order(uid, kind, tid, x, y)
        orders[#orders + 1] = { uid = uid, kind = kind, tid = tid, x = x, y = y }
        return true
    end
    local function on_fire(req)
        fires[#fires + 1] = req
        return true
    end
    return Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        features = features,
        defence_ops = DefenceOps,
        tank_coord = TankCoord,
        support = { cfg = SupportCfg.build_config(Data) },
        step_plugin = Defence.step_defence,
        snapshot_fn = get_snap,
        vision_fn = see_all,
        issue_order = on_order,
        issue_fire = fires and on_fire or nil,
    })
end

local function test_gap7_defence_tanks_and_flank_refusal()
    local orders, fires = {}, {}
    local snap = {
        observer_id = 1,
        supply = 900,
        corps_stock = 0,
        own_hq = { x = 0, y = 8000 },
        own_flags = {
            { id = 51, x = -6000, y = 3000, contested = false, capture_progress_frac = 0.0 },
            { id = 52, x = 6000, y = 3000, contested = true, capture_progress_frac = 0.55 },
        },
        own_flags_held = 2,
        enemy_flags_held = 2,
        own_trenches = {
            { id = 101, x = -6000, y = 2600, free_slots = 0 },
            { id = 102, x = 6000, y = 2600, free_slots = 0 },
            { id = 103, x = 4200, y = 5200, free_slots = 1 },
        },
        own_companies = {
            { id = 1, x = -6000, y = 2600, hp = 1.0, occupied_trench_id = 101 },
            { id = 2, x = 6000, y = 2600, hp = 1.0, occupied_trench_id = 102 },
            { id = 3, x = 0, y = 6200, hp = 1.0 },
            { id = 4, x = 200, y = 6200, hp = 1.0 },
            { id = 5, x = 1200, y = 6200, hp = 1.0 },
            { id = 90, x = 1000, y = 6400, hp = 0.90, is_tank = true },
            { id = 91, x = 5800, y = 3200, hp = 0.18, is_tank = true },
        },
        raw_enemies = {
            { id = 701, x = 6000, y = 2900, hp = 1.0, kind = 'company' },
            { id = 703, x = 6200, y = 3000, hp = 1.0, kind = 'company' },
            { id = 704, x = 6300, y = 3100, hp = 1.0, kind = 'company' },
            { id = 702, x = 4200, y = 4200, hp = 1.0, kind = 'at_gun' },
        },
        enemy_weapons = {
            { id = 702, x = 4200, y = 4200, is_at_cannon = true, facing = 120 },
        },
        lost_targets = { { id = 88, x = 6200, y = 3000, kind = 'flag' } },
        under_bombardment = true,
        time_remaining_s = 180,
    }
    local cmd = make_gap7_cmd(snap, orders, fires)
    local ctx = { now = 10.0, log = function() end, note_valid_order = function() end }
    cmd.on_tick(ctx, 1.0, false)

    confirm(
        has_order_match(orders, function(o)
            return o.uid == 91 and o.kind == 'move' and o.y and o.y > 4000
        end),
        'Gap 7 wounded defending tank (<25% HP) pulls back toward HQ'
    )
    confirm(
        has_order_match(orders, function(o)
            return o.kind == 'enter_trench' and o.tid == 103
        end),
        'Gap 7 flank refusal moves spare company into covering side trench 103'
    )
    confirm(
        has_order_match(fires, function(f)
            return f.kind == 'counter_mg' and f.x == 4200
        end),
        'Gap 7 defending tank requests counter_mg fire on AT gun blocking counter-attack'
    )

    -- Once AT gun 702 is suppressed, healthy defending tank 90 counter-attacks Flag Y breakthrough.
    for i = #orders, 1, -1 do
        orders[i] = nil
    end
    snap.enemy_weapons[1].suppressed = true
    ctx.now = 25.0
    cmd.on_tick(ctx, 1.0, false)
    confirm(
        has_order_match(orders, function(o)
            return o.uid == 90 and o.kind == 'attack_move' and o.x and o.x > 4000
        end),
        'Gap 7 healthy defending tank counter-attacks Flag Y breakthrough'
    )

    -- HQ security: enemy near HQ triggers spare reserve screen while never stripping sole flag garrison.
    for i = #orders, 1, -1 do
        orders[i] = nil
    end
    snap.lost_targets = {}
    snap.own_trenches[3].free_slots = 0
    snap.raw_enemies = { { id = 750, x = 200, y = 7400, hp = 1.0, kind = 'company' } }
    ctx.now = 45.0
    cmd.on_tick(ctx, 1.0, false)
    confirm(
        has_order_match(orders, function(o)
            return (o.uid == 3 or o.uid == 4 or o.uid == 5) and o.y and o.y > 6800
        end),
        'Gap 7 HQ security dispatches spare reserve to intercept HQ raid'
    )
    confirm(not has_order_match(orders, function(o)
        return o.uid == 1 or o.uid == 2
    end), 'Gap 7 HQ security never strips sole flag garrisons')
end

local function test_gap7_sensing_clock_bombardment_and_tank_spawn()
    local ctx = { now = 10.0, log = function() end, note_valid_order = function() end }
    local off_orders = {}
    local off_snap = {
        observer_id = 1,
        supply = 500,
        corps_stock = 0,
        own_hq = { x = 0, y = 8000 },
        own_flags = { { id = 52, x = 6000, y = 3000 } },
        own_trenches = {},
        own_companies = { { id = 90, x = 1000, y = 6400, hp = 1.0, is_tank = true } },
        raw_enemies = { { id = 701, x = 6000, y = 2900, hp = 1.0, kind = 'company' } },
    }
    local off_cmd = make_gap7_cmd(off_snap, off_orders, nil, { gap7_defence_tanks = false })
    off_cmd.on_tick(ctx, 1.0, false)
    confirm(#off_orders == 0, 'Gap 7 off-switch leaves defending tank untouched (baseline path)')

    -- Sensing: enrich_snapshot detects contested flag (dropping progress), acoustic bombardment, & clock
    local rt = DefenceOps.new_runtime()
    local flag_ref = { tag = 'flag52' }
    local prog_val = 90.0
    local fake_api = {
        PGGame = {
            Get_Is_Campaign = function()
                return true
            end,
            Get_Campaign_Custom_Difficulty_BattleTimeLimit = function()
                return 0
            end,
            Get_Campaign_Difficulty = function()
                return 2
            end,
            Get_Capture_Point_Capturing_Team = function()
                return 1
            end,
            Get_Capture_Point_Progress = function()
                return prog_val
            end,
            Get_Capture_Point_Max_Value = function()
                return 100.0
            end,
        },
    }
    local s1 = {
        own_flags = { { id = 52, x = 6000, y = 3000 } },
        own_companies = { { id = 2, x = 6000, y = 2600, hp = 1.0 } },
        under_bombardment = false,
    }
    DefenceOps.enrich_snapshot(fake_api, rt, s1, {
        now_s = 100.0,
        own_team = 1,
        refs_by_id = { [52] = flag_ref },
        state_cache = {},
        support_rt = { watched_enemy_arty = {} },
    })
    confirm(s1.own_flags[1].contested == false, 'initial stable flag is not contested')
    confirm(s1.time_remaining_s == 1400, 'Normal campaign clock = 1500s - 100s elapsed')

    prog_val = 65.0
    local s2 = {
        own_flags = { { id = 52, x = 6000, y = 3000 } },
        own_companies = { { id = 2, x = 6000, y = 2600, hp = 0.85, suppressed = true } },
        under_bombardment = false,
    }
    DefenceOps.enrich_snapshot(fake_api, rt, s2, {
        now_s = 105.0,
        own_team = 1,
        refs_by_id = { [52] = flag_ref },
        state_cache = {},
        support_rt = { watched_enemy_arty = { [999] = true } },
    })
    confirm(
        s2.own_flags[1].contested == true and math.abs(s2.own_flags[1].capture_progress_frac - 0.65) < 0.01,
        'enrich_snapshot marks flag contested on progress drop and records capture_progress_frac'
    )
    confirm(
        s2.under_bombardment == true,
        'enrich_snapshot sets under_bombardment from fair acoustic + suppressed HP drop'
    )
    local four_inf = {
        { id = 1, is_tank = false },
        { id = 2, is_tank = false },
        { id = 3, is_tank = false },
        { id = 4, is_tank = false },
    }
    local tank_cnt = DefenceOps.plan_defence_tank_spawn('defend', 1000, 300, {
        own_companies = four_inf,
    }, true)
    confirm(tank_cnt == 1, 'plan_defence_tank_spawn budgets 1 defending tank when supply clears reserve floor')
    local tank_none = DefenceOps.plan_defence_tank_spawn('defend', 420, 300, {
        own_companies = four_inf,
    }, true)
    confirm(tank_none == 0, 'plan_defence_tank_spawn respects prebattle reserve floor')
    local tank_starve = DefenceOps.plan_defence_tank_spawn('defend', 1000, 300, {
        own_companies = { { id = 1, is_tank = false }, { id = 2, is_tank = false } },
    }, true)
    confirm(tank_starve == 0, 'plan_defence_tank_spawn refuses to starve infantry garrisons (<4 cos)')

    -- PR #1310 review regressions:
    -- (a) Acoustic bombardment fires with UNCHANGED company HP via last_enemy_arty_t / acoustic_queue.
    local ac_rt = DefenceOps.new_runtime()
    local ac_s1 = {
        own_flags = { { id = 52, x = 6000, y = 3000 } },
        own_companies = { { id = 2, x = 6000, y = 2600, hp = 1.0 } },
    }
    DefenceOps.enrich_snapshot(fake_api, ac_rt, ac_s1, {
        now_s = 200.0,
        own_team = 1,
        refs_by_id = { [52] = flag_ref },
        state_cache = {},
        support_rt = { last_enemy_arty_t = 195.0, acoustic_queue = {} },
    })
    confirm(ac_s1.under_bombardment == true, 'acoustic last_enemy_arty_t sets under_bombardment w/ constant HP')

    local aq_rt = DefenceOps.new_runtime()
    local aq_s = { own_flags = {}, own_companies = { { id = 2, x = 6000, y = 2600, hp = 1.0 } } }
    DefenceOps.enrich_snapshot(fake_api, aq_rt, aq_s, {
        now_s = 210.0,
        support_rt = { acoustic_queue = { { id = 1, x = 0, y = 0 } } },
    })
    confirm(aq_s.under_bombardment == true, 'acoustic_queue sets under_bombardment w/ constant HP')

    -- (b) Re-calling enrich_snapshot at same now_s preserves contested progress drop.
    prog_val = 50.0
    local dup_s = { own_flags = { { id = 52, x = 6000, y = 3000 } }, own_companies = {} }
    DefenceOps.enrich_snapshot(fake_api, rt, dup_s, {
        now_s = 105.0,
        own_team = 1,
        refs_by_id = { [52] = flag_ref },
        state_cache = {},
    })
    confirm(
        dup_s.own_flags[1].contested == true,
        'duplicate enrich_snapshot at same now_s keeps contested=true'
    )

    -- (c) Static enemy MG/AT gun never triggers HQ scramble or tank counter-attack; unseen AT gun never draws fire.
    local st_orders, st_fires = {}, {}
    local st_snap = {
        observer_id = 1,
        supply = 800,
        corps_stock = 0,
        own_hq = { x = 0, y = 8000 },
        own_flags = { { id = 51, x = 0, y = 6200 } },
        own_trenches = {},
        own_companies = {
            { id = 1, x = 0, y = 6200, hp = 1.0 },
            { id = 2, x = 100, y = 6200, hp = 1.0 },
            { id = 90, x = 0, y = 7000, hp = 1.0, is_tank = true },
        },
        raw_enemies = { { id = 888, x = 200, y = 7400, hp = 1.0, is_static = true, kind = 'mg' } },
        enemy_weapons = { { id = 889, x = 200, y = 6000, is_at_cannon = true, visible = false, facing = 0 } },
    }
    local st_cmd = make_gap7_cmd(st_snap, st_orders, st_fires)
    st_cmd.on_tick({ now = 60.0, log = function() end, note_valid_order = function() end }, 1.0, false)
    confirm(not has_order_match(st_orders, function(o)
        return o.uid == 90 or o.y == 7400
    end), 'static enemy never triggers tank counter-attack or HQ scramble')
    confirm(#st_fires == 0, 'unseen AT gun (visible=false) never draws counter_mg fire')

    -- (d) 2-unit HQ scramble on a 2-company flag decrements flag_counts and keeps 1 sole defender.
    local fc_orders = {}
    local fc_snap = {
        observer_id = 1,
        supply = 800,
        corps_stock = 0,
        own_hq = { x = 0, y = 8000 },
        own_flags = { { id = 51, x = 0, y = 5800 } },
        own_trenches = {},
        own_companies = {
            { id = 1, x = 0, y = 5800, hp = 1.0 },
            { id = 2, x = 100, y = 5800, hp = 1.0 },
        },
        raw_enemies = { { id = 890, x = 100, y = 7600, hp = 1.0, kind = 'company' } },
    }
    local fc_cmd = make_gap7_cmd(fc_snap, fc_orders, nil)
    fc_cmd.on_tick({ now = 70.0, log = function() end, note_valid_order = function() end }, 1.0, false)
    local sent_hq = 0
    for i = 1, #fc_orders do
        if fc_orders[i].y and fc_orders[i].y > 7000 then
            sent_hq = sent_hq + 1
        end
    end
    confirm(sent_hq <= 1, 'HQ scramble decrements flag_counts and never strips 2-co flag to 0')
end

local function test_gap1_defence_retreat_and_open_retake_attack_target()
    local orders = {}
    local snap = {
        observer_id = 1,
        supply = 600,
        corps_stock = 0,
        own_hq = { x = 0, y = -8000 },
        own_flags = { { id = 51, x = 0, y = -3000 } },
        lost_targets = { { id = 52, x = 2000, y = -2000, kind = 'flag' } },
        own_flags_held = 1,
        enemy_flags_held = 2,
        own_trenches = {},
        all_trenches = {},
        own_companies = {
            { id = 1, x = 1800, y = -2800, hp = 1.0 },
            { id = 2, x = 2100, y = -2800, hp = 1.0 },
            { id = 3, x = 0, y = -6000, hp = 0.12 },
        },
        raw_enemies = { { id = 88, x = 2000, y = -1900, hp = 1.0, kind = 'company' } },
    }
    local can_see = true
    local cmd = Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        step_plugin = Defence.step_defence,
        snapshot_fn = function()
            return snap
        end,
        vision_fn = function()
            return can_see, false, false
        end,
        issue_order = function(uid, kind, tid)
            orders[#orders + 1] = { uid = uid, kind = kind, tid = tid }
            return true
        end,
    })
    cmd.on_tick({ now = 20, log = function() end, note_valid_order = function() end }, 1.0, false)
    local retreat_n, saw_retake_atk = 0, false
    for i = 1, #orders do
        if orders[i].uid == 3 and orders[i].kind == 'retreat' then
            retreat_n = retreat_n + 1
        elseif orders[i].kind == 'attack_target' and orders[i].tid == 88 then
            saw_retake_atk = true
        end
    end
    confirm(retreat_n == 1, 'gap1 defence: shattered defender #3 (hp=0.12) retreats off-map once')
    confirm(
        saw_retake_atk,
        'gap1 defence: open-ground retake group engages visible enemy #88 with attack_target'
    )
    -- Subsequent ticks (including fogged enemy #88 and retake cooldown elapsed):
    -- #3 must NOT spam Retreat_Company, must NOT trip liveness watchdog (has_idle_or_threat == false),
    -- and retake must NOT attack_target stale fogged #88.
    can_see = false
    local before_fog = #orders
    local r21 = cmd.on_tick({ now = 21, log = function() end, note_valid_order = function() end }, 1.0, false)
    local r22 = cmd.on_tick({ now = 22, log = function() end, note_valid_order = function() end }, 1.0, false)
    local r60 = cmd.on_tick({ now = 60, log = function() end, note_valid_order = function() end }, 1.0, false)
    confirm(
        r21.has_idle_or_threat == false and r22.has_idle_or_threat == false and r60.has_idle_or_threat == false,
        'gap1 defence: retreating defender walking off-map never trips has_idle_or_threat watchdog'
    )
    for i = before_fog + 1, #orders do
        confirm(orders[i].kind ~= 'retreat', 'gap1 defence: shattered #3 does not spam retreat every tick')
        confirm(orders[i].kind ~= 'attack_target', 'gap1 defence: fogged contact never gets attack_target')
    end
end

local function test_relief_does_not_hijack_shattered_retreating_defender()
    local orders = {}
    local snap = {
        observer_id = 1,
        supply = 400,
        corps_stock = 0,
        own_hq = { x = 0, y = -8000 },
        own_flags = { { id = 51, x = 0, y = -3000 } },
        own_flags_held = 1,
        enemy_flags_held = 1,
        own_trenches = {
            { id = 10, x = 0, y = -3000, free_slots = 1, is_front = true, is_comm = false },
            { id = 11, x = 0, y = -5500, free_slots = 1, is_front = false, is_comm = false },
        },
        fallback_trench = { id = 11, x = 0, y = -5500, free_slots = 1 },
        all_trenches = {},
        own_companies = {
            { id = 1, x = 0, y = -3000, hp = 0.12, occupied_trench_id = 10 },
            { id = 2, x = 0, y = -5500, hp = 1.0, occupied_trench_id = 11 },
        },
        raw_enemies = {},
    }
    local cmd = make_def_test_cmd(snap, function(uid, kind, tid)
        orders[#orders + 1] = { uid = uid, kind = kind, tid = tid }
        return true
    end, false)
    cmd.on_tick({ now = 10, log = function() end, note_valid_order = function() end }, 1.0, false)
    local saw_retreat, saw_relief_on_shattered = false, false
    for i = 1, #orders do
        if orders[i].uid == 1 and orders[i].kind == 'retreat' then
            saw_retreat = true
        elseif orders[i].uid == 2 and orders[i].tid == 10 then
            saw_relief_on_shattered = true
        end
    end
    confirm(saw_retreat, 'shattered front defender (hp=0.12) retreats instead of entering relief rotation')
    confirm(not saw_relief_on_shattered, 'relief rotation skips shattered company <= RETREAT_HP_MAX')

    -- Non-shattered wounded company (hp=0.35 > 0.15 and < 0.55) still gets relieved normally.
    orders = {}
    snap.own_companies = {
        { id = 3, x = 0, y = -3000, hp = 0.35, occupied_trench_id = 10 },
        { id = 4, x = 0, y = -5500, hp = 1.0, occupied_trench_id = 11 },
    }
    cmd.on_tick({ now = 20, log = function() end, note_valid_order = function() end }, 1.0, false)
    confirm(
        #orders == 1 and orders[1].uid == 4 and orders[1].kind == 'enter_trench' and orders[1].tid == 10,
        'wounded non-shattered defender (hp=0.35) still triggers relief rotation'
    )
end

local function test_defence_static_weapons_do_not_inflate_threat_or_escort_lone_tanks()
    local trs = { { id = 10, x = 0, y = 0, is_front = true, is_comm = false, free_slots = 2 } }
    local lone_tank = { { id = 50, x = 0, y = 1200, is_tank = true, hp = 1.0 } }
    local tank_plus_static = {
        { id = 50, x = 0, y = 1200, is_tank = true, hp = 1.0 },
        { id = 51, x = 100, y = 1200, is_static = true, is_mg = true, hp = 1.0 },
        { id = 52, x = -100, y = 1200, is_static = true, is_at_cannon = true, hp = 1.0 },
    }
    local base_ev = Defence.evaluate_garrison_need(Data, trs, lone_tank, {})[1]
    local static_ev = Defence.evaluate_garrison_need(Data, trs, tank_plus_static, {})[1]
    confirm(
        math.abs(base_ev.need - static_ev.need) < 1e-6 and static_ev.close_inf == 0,
        'is_static weapons neither escort lone tanks nor inflate trench threat / close_inf'
    )

    -- Static enemy weapon near an uncontested flag must not trigger flag_has_threat contest pull,
    -- whereas a live enemy infantry company at the same spot does.
    local orders = {}
    local snap = make_two_flag_contest_snap({
        { id = 1, x = -6000, y = 3200, hp = 1.0, occupied_trench_id = 202 },
        { id = 2, x = -6000, y = 3200, hp = 1.0, occupied_trench_id = 202 },
        { id = 3, x = -5900, y = 3200, hp = 1.0, occupied_trench_id = 202 },
    })
    snap.own_flags[1].contested = false
    snap.raw_enemies = { { id = 901, x = 6000, y = 3200, is_static = true, is_mg = true, hp = 1.0 } }
    local cmd = make_def_test_cmd(snap, function(uid, kind, tid)
        orders[#orders + 1] = { uid = uid, kind = kind, tid = tid }
        return true
    end, true)
    cmd.on_tick({ now = 2.0, log = function() end, note_valid_order = function() end }, 1.0, false)
    confirm(#orders == 0, 'flag_has_threat ignores static enemy MG and does not pull garrisoned defenders')
    snap.raw_enemies[2] = { id = 902, x = 6000, y = 3200, is_tank = false, hp = 1.0 }
    cmd.on_tick({ now = 4.0, log = function() end, note_valid_order = function() end }, 1.0, false)
    confirm(
        #orders == 1 and orders[1].tid == 201,
        'flag_has_threat pulls spare defender into trench 201 once live enemy company approaches'
    )
end

test_p313d_siting_and_defence_rules_and_faults()
test_p313d_two_strike_lock_and_retake_isolation()
test_review_fixes_contest_ttl_slots_wire_and_reserves()
test_liveness_ttl_settled_reserves_and_source_flag_floor()
test_deployment_slot_and_entrance_planning()
test_gap7_defence_tanks_and_flank_refusal()
test_gap7_sensing_clock_bombardment_and_tank_spawn()
test_gap1_defence_retreat_and_open_retake_attack_target()
test_relief_does_not_hijack_shattered_retreating_defender()
test_defence_static_weapons_do_not_inflate_threat_or_escort_lone_tanks()
print('test_battlecmd_defence: OK')
