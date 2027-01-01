-- Offline unit tests for Task Group 1 (New Battle Commander shell, takeover, and shared core).
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox = host_fixture(source)
local mod_lua = dir or 'mod/Data/luaversions/current/lua/'

local Data = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Data.lua', sandbox())
local Takeover = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Takeover.lua', sandbox())
local Core = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Core.lua', sandbox())
local Shell = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Shell.lua', sandbox())

local function make_stock_env(is_normal, is_tutorial)
    local counts = { stock_calls = 0, timer_restarts = 0, firewall = {} }
    local function bump()
        counts.stock_calls = counts.stock_calls + 1
        return 'stock'
    end
    local cb_state = { STATE_IDLE = { ENTER = bump } }
    local env = {
        AIData = {
            AIPlayerID = 10,
            HumanPlayer = 11,
            IsNotHistorical = is_normal ~= false,
            TutorialActive = is_tutorial == true,
            Currency_CampaignMinimumSupplement = 100,
            Currency_TrenchPurchaseMinimumSupplement = 50,
        },
        PreBattleManager = {
            Init = bump,
            PurchaseTrenches = bump,
            Supplement = function()
                counts.stock_calls = counts.stock_calls + 1
                return 50
            end,
        },
        DefenseManager = {
            Init = bump,
            AllocateDefenses = bump,
            SpawnDefenders = bump,
            SendDefenders = bump,
            AllocateTrenches = bump,
            AdjustDefenses = bump,
            UpdateTimer = {
                Start = function()
                    counts.timer_restarts = counts.timer_restarts + 1
                end,
            },
        },
        OffenseManager = {
            Init = bump,
            CoordinateAttackers = bump,
            Director = bump,
            Director_CheckCeaseFireOrSurrender = bump,
            ScoutCheck = bump,
            Rally = bump,
            IsRallyComplete = bump,
            AttackWithRalliedForces = bump,
            Attack = bump,
            SendAttackForce = bump,
            ManualAttack = bump,
            RallyUnits = bump,
            ReturnToDefense = bump,
            ContinueAttacking = bump,
            ConductUndermining = bump,
            RedirectRally = bump,
            ReturnAttackers = bump,
            UpdateTimer = {
                Start = function()
                    counts.timer_restarts = counts.timer_restarts + 1
                end,
            },
        },
        AbilityManager = {
            RequestArtillery = bump,
            FireArtillery = bump,
            LaunchAirMission = bump,
            AdjustBalloons = bump,
        },
        EventManager = { Init = bump, EventFunctions = { FireActions = bump, FireAction = bump } },
        TrenchManager = { EnterTrench = bump },
        CompanyBehaviors = {
            GetCaptureCP = function()
                return cb_state
            end,
            GetEngageCombat = function()
                return cb_state
            end,
        },
        rpc_table = { AIReturnToDefense = bump, AISendAttack = bump },
        V2Engine = {
            AI = {
                Set_Order_Firewall = function(pid, mode)
                    counts.firewall[#counts.firewall + 1] = { pid = pid, mode = mode }
                end,
            },
        },
    }
    return env, counts
end

local function test_takeover_silence_and_historical()
    local env, counts = make_stock_env(true, false)
    local logs = {}
    local tk = Takeover.new(env, {
        enabled = true,
        on_log = function(m)
            logs[#logs + 1] = m
        end,
    })
    confirm(Takeover.is_active(tk))
    confirm(env.AIData.Currency_CampaignMinimumSupplement == 0)
    confirm(env.PreBattleManager.Supplement() == 0)
    env.PreBattleManager:Init()
    env.DefenseManager:SpawnDefenders()
    env.OffenseManager:Director()
    env.OffenseManager:ConductUndermining()
    env.AbilityManager:FireArtillery()
    env.EventManager.EventFunctions.FireActions()
    env.TrenchManager:EnterTrench()
    env.CompanyBehaviors.GetCaptureCP().STATE_IDLE.ENTER()
    env.rpc_table.AISendAttack({})
    confirm(counts.stock_calls == 0, 'zero stock calls when takeover ON')
    confirm(tk.state.stock_suppressed_calls >= 9)
    confirm(#counts.firewall == 1 and counts.firewall[1].mode == 'block_non_commander')

    -- Historical battle stays 100% stock.
    local h_env, h_counts = make_stock_env(false, false)
    local h_tk = Takeover.new(h_env, { enabled = true })
    confirm(not Takeover.is_active(h_tk))
    h_env.DefenseManager:SpawnDefenders()
    h_env.OffenseManager:Director()
    confirm(h_counts.stock_calls == 2, 'historical runs stock untouched')
end

local function test_error_and_liveness_watchdog_fallback()
    -- 1) Error inside on_tick triggers clean fallback to stock AI.
    local env, counts = make_stock_env(true, false)
    local logs = {}
    local cmd = {
        on_tick = function()
            error('boom_test')
        end,
    }
    local tk = Takeover.new(env, {
        enabled = true,
        commander = cmd,
        on_log = function(m)
            logs[#logs + 1] = m
        end,
    })
    Takeover.battle_start(tk, 0)
    confirm(not Takeover.tick(tk, 1.0, 1.0))
    confirm(tk.state.rolled_back and tk.state.fallback_stage == 'on_tick')
    confirm(counts.timer_restarts >= 2, 'stock timers resumed on fallback')
    confirm(env.AIData.Currency_CampaignMinimumSupplement == 100, 'AIData restored')
    confirm(counts.firewall[#counts.firewall].mode == 'off', 'firewall reset on fallback')
    env.OffenseManager:Director()
    confirm(counts.stock_calls == 1, 'stock resumed after error fallback')

    -- 2) Silent failure (no errors, 0 valid orders for >= 45 s while under threat) triggers watchdog fallback.
    local w_env, w_counts = make_stock_env(true, false)
    local w_logs = {}
    local silent_cmd = {
        on_tick = function()
            return { issued_valid_order = false, has_idle_or_threat = true }
        end,
    }
    local w_tk = Takeover.new(w_env, {
        enabled = true,
        liveness_timeout_s = 10.0,
        commander = silent_cmd,
        on_log = function(m)
            w_logs[#w_logs + 1] = m
        end,
    })
    Takeover.battle_start(w_tk, 0)
    confirm(Takeover.tick(w_tk, 5.0, 5.0))
    confirm(not w_tk.state.rolled_back)
    confirm(not Takeover.tick(w_tk, 15.0, 10.0))
    confirm(w_tk.state.rolled_back and w_tk.state.fallback_stage == 'liveness_watchdog')
    confirm(w_counts.timer_restarts >= 2)
    confirm(string.find(w_logs[#w_logs], 'stage=liveness_watchdog', 1, true) ~= nil)

    -- 3) Compute overrun guard (3 consecutive ticks > 8 ms) triggers clean fallback (MERGE #12).
    local o_env, o_counts = make_stock_env(true, false)
    local slow_cmd = {
        on_tick = function()
            return { issued_valid_order = true, tick_ms = 11.5 }
        end,
    }
    local o_tk = Takeover.new(o_env, { enabled = true, commander = slow_cmd })
    Takeover.battle_start(o_tk, 0)
    confirm(Takeover.tick(o_tk, 1.0, 1.0))
    confirm(Takeover.tick(o_tk, 2.0, 1.0))
    confirm(not Takeover.tick(o_tk, 3.0, 1.0))
    confirm(o_tk.state.rolled_back and o_tk.state.fallback_stage == 'overrun_guard')
    confirm(o_counts.timer_restarts >= 2)
end

local function test_saveload_and_rebuild()
    local env = make_stock_env(true, false)
    local issued = {}
    local snap = {
        observer_id = 10,
        trenches = { { id = 101, x = 0, y = -1000, facing = 90, tier = 2, is_comm = false } },
        own_trenches = {
            { id = 101, x = 0, y = -1000, facing = 90, tier = 2, is_comm = false, free_slots = 2 },
        },
        own_companies = { { id = 1, x = 0, y = -1400, occupied_trench_id = nil, under_fire = false } },
        links = {},
        weapons = {},
        raw_enemies = {},
    }
    local cmd = Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        seed = 777,
        snapshot_fn = function()
            return snap
        end,
        issue_order = function(uid, kind, tid)
            issued[#issued + 1] = { uid = uid, kind = kind, tid = tid }
        end,
    })
    local tk = Takeover.new(env, { enabled = true, commander = cmd })
    Takeover.battle_start(tk, 0)
    Takeover.tick(tk, 1.0, 1.0)
    confirm(#issued == 1 and issued[1].tid == 101)

    local saved_tk = Takeover.export_state(tk)
    local saved_cmd = cmd.export_state()
    for _, v in pairs(saved_tk) do
        confirm(type(v) ~= 'function' and type(v) ~= 'table', 'plain SaveLoad state')
        if type(v) == 'string' then
            confirm(#v <= 253)
        end
    end
    for _, v in pairs(saved_cmd) do
        confirm(type(v) ~= 'function' and type(v) ~= 'table', 'plain SaveLoad cmd state')
    end

    -- Hydrate into fresh instances and verify 1-beat volatile FieldMap rebuild.
    local env2 = make_stock_env(true, false)
    local cmd2 = Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        seed = 1,
        snapshot_fn = function()
            return snap
        end,
        issue_order = function() end,
    })
    local tk2 = Takeover.new(env2, { enabled = false, commander = cmd2 })
    confirm(Takeover.hydrate_state(tk2, saved_tk))
    confirm(cmd2.hydrate_state(saved_cmd))
    confirm(cmd2.seed == 777 and tk2.state.needs_rebuild == true)
    confirm(Takeover.tick(tk2, 2.0, 1.0))
    confirm(cmd2.rebuilt_count == 1 and cmd2.field_map.trenches[101] ~= nil)
end

local function test_fog_field_registry_rng_and_desks()
    -- Fog-strict IntelStore: unseen hidden enemy never targetable; seen -> lost decays.
    local intel = Core.new_intel(Data)
    local visible_ids = { [5] = true }
    local function vis_fn(_obs, tid, _x, _y)
        return visible_ids[tid] == true, false, false
    end
    Core.intel_update(intel, 10.0, 10, {
        { id = 5, x = 0, y = 500, kind = 'company' },
        { id = 6, x = 1000, y = 500, kind = 'company' },
    }, vis_fn)
    confirm(Core.intel_targetable(intel, 5) and not Core.intel_targetable(intel, 6))
    visible_ids[5] = false
    Core.intel_update(intel, 80.0, 10, { { id = 5, x = 0, y = 500, kind = 'company' } }, vis_fn)
    confirm(not Core.intel_targetable(intel, 5), 'decayed contact no longer targetable')

    -- FieldMap: trench BFS, MG 180-deg spur flip, L3 range, distinct angles, smoke ray.
    local fmap = Core.new_field_map(Data)
    Core.field_add_trench(fmap, 1, 0, 0, 90, 1, false)
    Core.field_add_trench(fmap, 2, 0, -800, 90, 3, true)
    Core.field_add_trench(fmap, 3, 960, -800, 90, 3, false)
    Core.field_connect(fmap, 1, 2)
    Core.field_connect(fmap, 2, 3)
    local path, dist = Core.field_bfs_path(fmap, 1, 3)
    confirm(path and #path == 3 and dist > 1700)
    -- Blown communication trench immediately becomes impassable in FieldMap (MERGE #12).
    Core.field_mark_destroyed(fmap, 2)
    confirm(Core.field_bfs_path(fmap, 1, 3) == nil, 'blown comm breaks BFS path')
    confirm(Core.intel_accounted_ratio(intel, 4) == 0.0)
    local mg_l = Core.build_sector(Data, 10, 'spur_mg', -900, 0, 215)
    local mg_r = Core.build_sector(Data, 11, 'turret_mg', 900, 0, 145)
    confirm(Core.sector_covers_point(mg_l, 0, 600) and Core.sector_covers_point(mg_r, 0, 600))
    confirm(not Core.sector_covers_point(mg_l, 0, -2500))
    confirm(Core.distinct_angles_cover({ mg_l, mg_r }, 0, 600, 20))
    local smoke = { { x = 0, y = 500, radius = 300, start_t = 10, expires_t = 30 } }
    confirm(Core.smoke_blocks_ray(smoke, 20, 0, 0, 0, 1000))
    confirm(not Core.smoke_blocks_ray(smoke, 35, 0, 0, 0, 1000))

    -- Single-owner UnitRegistry: lock hysteresis + emergency override.
    local reg = Core.new_registry(Data)
    confirm(Core.reg_transfer(reg, 1, 'sec_a', 'grp_1', 'PIN', 10.0, 'pin_mg', false))
    confirm(Core.reg_can_issue(reg, 1, 'grp_1') and not Core.reg_can_issue(reg, 1, 'grp_2'))
    local ok_locked = Core.reg_transfer(reg, 1, 'sec_b', 'grp_2', 'ASSAULT', 12.0, 'steal', false)
    confirm(not ok_locked, 'locked unit cannot be stolen within hysteresis window')
    confirm(Core.reg_transfer(reg, 1, 'sec_b', 'grp_2', 'COUNTERATTACK', 12.0, 'flag_lost', true))
    confirm(Core.reg_can_issue(reg, 1, 'grp_2') and not Core.reg_can_issue(reg, 1, 'grp_1'))

    -- SeedRng: repeatable on same seed, varies across seeds for near-equal plans.
    local cands = { { id = 'left', score = 100 }, { id = 'right', score = 96 } }
    local pick_a1 = Core.pick_near_best(Core.new_rng(101), cands, 0.10)
    local pick_a2 = Core.pick_near_best(Core.new_rng(101), cands, 0.10)
    confirm(pick_a1.id == pick_a2.id)
    local seen = {}
    for s = 1, 30 do
        seen[Core.pick_near_best(Core.new_rng(s * 97), cands, 0.10).id] = true
    end
    confirm(seen.left and seen.right, 'varied across seeds')

    -- CapabilityProfile (4 levels + uneven + difficulty cadence only) & UnitTraits (OTT fail-closed).
    local foe_techs = { [Data.TECHS.trench_l3] = true, [Data.TECHS.mortar] = true }
    local p_early = Core.build_capability_profile(Data, {}, foe_techs, 'Hard')
    confirm(p_early.level == 'early' and p_early.trench_tier == 1 and p_early.uneven_bias == 'behind')
    confirm(p_early.cadence_mult < 1.0)
    local traits = Core.new_traits(Data)
    confirm(Core.classify_unit(traits, 'COMPANY_INFANTRY_BELGIAN').morale_hold == true)
    confirm(Core.classify_unit(traits, 'COMPANY_WEAPONS_GERMAN').class == 'line', 'OTT fails closed')
    local ott_spec = { role = 'infantry', class = 'fire_support', slot = 'overwatch' }
    Core.register_external_trait(traits, 'COMPANY_WEAPONS_GERMAN', ott_spec)
    confirm(Core.classify_unit(traits, 'COMPANY_WEAPONS_GERMAN').class == 'fire_support')

    -- FireSupportDesk priority + 1000u gas safety + weather air lockout + ReinforcementDesk + Ceasefire.
    local desk = Core.new_fire_desk(Data)
    Core.fire_request(desk, { kind = 'gas_cluster', x = 0, y = 0 })
    Core.fire_request(desk, { kind = 'counter_balloon', x = 1000, y = 0, is_air = true })
    Core.fire_request(desk, { kind = 'counter_mg', x = 2000, y = 0 })
    local rain_pick = Core.fire_pop_best(desk, { { x = 100, y = 0 } }, { weather = 'Rain', supply = 300 })
    confirm(rain_pick and rain_pick.kind == 'counter_mg', 'air skipped in Rain lockout')
    local clear_air = Core.fire_pop_best(desk, { { x = 100, y = 0 } }, { weather = 'Clear', supply = 300 })
    confirm(clear_air and clear_air.kind == 'counter_balloon')
    local blocked_gas = Core.fire_pop_best(desk, { { x = 800, y = 0 } }, { supply = 300 })
    confirm(blocked_gas == nil, 'refuses gas within 1000u of friendly')
    local low_sup_gas = Core.fire_pop_best(desk, { { x = 2000, y = 0 } }, { supply = 180 })
    confirm(low_sup_gas == nil, 'refuses gas below GAS_MIN_SUPPLY')
    local safe_gas = Core.fire_pop_best(desk, { { x = 2000, y = 0 } }, { supply = 300 })
    confirm(safe_gas and safe_gas.kind == 'gas_cluster')

    local n_hold = Core.plan_reinforcement_batch(Data, 100, 10, 3, 101)
    confirm(n_hold == 0, 'holds when supply below reserve keep + min batch')
    local n_go, tr_go = Core.plan_reinforcement_batch(Data, 300, 10, 3, 101)
    confirm(n_go == 3 and tr_go == 101)

    local cf_early = Shell.should_ceasefire(Data, 120, 1, 0, 0, 0, 2)
    confirm(not cf_early, 'never quits early by habit')
    local cf_ahead = Shell.should_ceasefire(Data, 400, 2, 1, 30, 2, 1)
    confirm(not cf_ahead, 'never offers ceasefire while ahead on flags')
    local cf_done = Shell.should_ceasefire(Data, 400, 2, 1, 30, 1, 2)
    confirm(cf_done, 'allows ceasefire when behind and truly exhausted')
end

test_takeover_silence_and_historical()
test_error_and_liveness_watchdog_fallback()
test_saveload_and_rebuild()
test_fog_field_registry_rng_and_desks()
print('test_battlecmd_shell: OK')
