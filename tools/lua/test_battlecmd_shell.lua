-- Offline unit tests for Task Group 1 (New Battle Commander shell, takeover, and shared core).
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox = host_fixture(source)
local mod_lua = dir or 'mod/Data/luaversions/current/lua/'

local Data = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Data.lua', sandbox())
local Takeover = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Takeover.lua', sandbox())
local Core = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Core.lua', sandbox())
local Shell = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Shell.lua', sandbox())
local Emergency = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Emergency.lua', sandbox())
local UnitTraits = load(mod_lua .. 'AI/V2_Strategies/V2_AI_UnitTraits.lua', sandbox())
local UnitTraitsData = load(mod_lua .. 'V2/Mechanics/unit_traitsData.lua', sandbox())
UnitTraits.set_config(UnitTraitsData)

-- Builds a wrapper table mirroring top-level entry dispatchers pointing to a single active slot.
local function make_entry_wrappers(slot)
    local w = {}
    local specs = Takeover.hook_keys()
    for i = 1, #specs do
        local sp = specs[i]
        w[sp.name] = function(...)
            return Takeover.dispatch(slot.inst, sp.group, sp.key, ...)
        end
    end
    return w
end

local function make_stock_env(is_normal, is_tutorial, tutorial_region)
    local counts = { stock_calls = 0, timer_restarts = 0, firewall = {} }
    local function bump(...)
        local _ = ...
        counts.stock_calls = counts.stock_calls + 1
        return 'stock'
    end
    local function sup_fn()
        counts.stock_calls = counts.stock_calls + 1
        return 50
    end
    local cb_state = { STATE_IDLE = { ENTER = bump } }
    local cb_engage = { STATE_IDLE = { ENTER = bump }, STATE_COMBAT = { ENTER = bump } }
    local env = {
        AIData = {
            AIPlayerID = 10,
            HumanPlayer = 11,
            IsNotHistorical = is_normal ~= false,
            TutorialActive = is_tutorial == true,
            Currency_CampaignMinimumSupplement = 100,
            Currency_TrenchPurchaseMinimumSupplement = 50,
            PreBattleBombardmentOn = true,
            UnderminingOn = true,
        },
        PGGame = {
            Is_Object_In_State = function(_, st)
                return tutorial_region ~= nil and st == 'TutorialAIModifier'
            end,
            Is_Player_Human = function()
                return false
            end,
            Get_Player_Currency = function()
                return 40
            end,
        },
        PGServer = {
            Get_Current_Defender_Strategic_Region = function()
                return tutorial_region
            end,
            Set_Player_Currency = bump,
            Queue_Pre_Battle_Artillery_Event = bump,
        },
        TGWAI = {
            Initialize = bump,
            CheckUnderminingAndPrebattleBombardment = bump,
        },
        PreBattleManager = { Init = bump, PurchaseTrenches = bump, Supplement = sup_fn },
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
            GetCaptureControlPoint = function()
                return cb_state
            end,
            GetEngageCombat = function()
                return cb_engage
            end,
        },
        rpc_table = { AIReturnToDefense = bump, AISendAttack = bump },
    }
    local function set_fw(pid, mode)
        counts.firewall[#counts.firewall + 1] = { pid = pid, mode = mode }
    end
    return env, counts, bump, cb_state, set_fw, cb_engage
end

local function test_takeover_silence_historical_tutorial_and_restore()
    local env, counts, orig_bump, cb_state, set_fw, cb_engage = make_stock_env(true, false, nil)
    local slot = {}
    local tk = Takeover.new(env, {
        enabled = true,
        wrappers = make_entry_wrappers(slot),
        set_order_firewall = set_fw,
    })
    slot.inst = tk
    confirm(Takeover.is_active(tk))
    confirm(env.AIData.Currency_CampaignMinimumSupplement == 0)
    confirm(env.AIData.PreBattleBombardmentOn == false and env.AIData.UnderminingOn == false)
    confirm(env.PreBattleManager.Supplement() == 0)
    env.PreBattleManager:Init()
    confirm(
        env.AIData.Currency_CampaignMinimumSupplement == 0,
        'PreBattleManager:Init keeps supplements zeroed'
    )
    local action_base = counts.stock_calls
    env.DefenseManager:AllocateDefenses({})
    env.DefenseManager:SpawnDefenders()
    env.OffenseManager:Director()
    env.OffenseManager:ConductUndermining()
    env.AbilityManager:FireArtillery()
    env.EventManager.EventFunctions.FireActions()
    env.TrenchManager:EnterTrench()
    env.TGWAI:CheckUnderminingAndPrebattleBombardment()
    env.PGServer.Queue_Pre_Battle_Artillery_Event(env.AIData.AIPlayer, 2)
    cb_state.STATE_IDLE.ENTER()
    cb_engage.STATE_IDLE.ENTER()
    cb_engage.STATE_COMBAT.ENTER()
    env.rpc_table.AISendAttack({})
    confirm(counts.stock_calls == action_base, 'zero stock action calls when takeover ON')
    confirm(tk.state.stock_suppressed_calls >= 12)
    confirm(#counts.firewall == 1 and counts.firewall[1].mode == 'block_non_commander')

    -- Tali 2 Jan 14:46 rule: normal-battle rollback NEVER restores stock AI; it enters Emergency Mode
    -- while keeping every stock hook suppressed and the order firewall active.
    Takeover.rollback(tk, 'verify_no_stock', 'test', 5.0)
    confirm(not tk.state.rolled_back and Takeover.is_emergency(tk), 'normal rollback enters Emergency Mode')
    confirm(env.DefenseManager.AllocateDefenses ~= orig_bump, 'AllocateDefenses stays suppressed')
    confirm(cb_state.STATE_IDLE.ENTER ~= orig_bump, 'CaptureControlPoint stays suppressed')
    confirm(cb_engage.STATE_COMBAT.ENTER ~= orig_bump, 'EngageCombat STATE_COMBAT stays suppressed')
    confirm(env.TGWAI.CheckUnderminingAndPrebattleBombardment ~= orig_bump, 'TGWAI stays suppressed')
    confirm(env.PGServer.Queue_Pre_Battle_Artillery_Event ~= orig_bump, 'PGServer prebattle stays suppressed')
    confirm(env.AIData.PreBattleBombardmentOn == false and env.AIData.UnderminingOn == false)
    confirm(env.OffenseManager.Director ~= orig_bump, 'OffenseManager stays suppressed')
    env.DefenseManager:AllocateDefenses({})
    env.OffenseManager:Director()
    confirm(counts.stock_calls == action_base, 'zero stock action calls even in Emergency Mode')

    -- Historical battle and Tutorial region 15 stay 100% untouched (zero hooks installed).
    local h_env, h_counts, h_bump = make_stock_env(false, false, nil)
    local h_slot = {}
    local h_tk = Takeover.new(h_env, { enabled = true, wrappers = make_entry_wrappers(h_slot) })
    h_slot.inst = h_tk
    confirm(not Takeover.is_active(h_tk) and not h_tk.installed)
    confirm(h_env.DefenseManager.SpawnDefenders == h_bump, 'historical never monkey-patched')
    h_env.DefenseManager:SpawnDefenders()
    confirm(h_counts.stock_calls == 1)

    local t_env, _, t_bump = make_stock_env(true, false, 15)
    local t_slot = {}
    local t_tk = Takeover.new(t_env, { enabled = true, wrappers = make_entry_wrappers(t_slot) })
    t_slot.inst = t_tk
    confirm(not Takeover.is_active(t_tk) and not t_tk.installed)
    confirm(t_env.OffenseManager.Director == t_bump, 'tutorial region 15 never monkey-patched')
end

local function has_log_substr(logs, needle)
    for i = 1, #logs do
        if string.find(logs[i], needle, 1, true) ~= nil then
            return true
        end
    end
    return false
end

local function test_error_prebattle_deploy_watchdog_and_overrun_fallback()
    -- 1) Error inside on_prebattle enters Emergency Mode and NEVER hands back to stock PurchaseTrenches.
    local p_env, p_counts, _, _, p_fw = make_stock_env(true, false, nil)
    local p_slot = {}
    local p_tk = Takeover.new(p_env, {
        enabled = true,
        wrappers = make_entry_wrappers(p_slot),
        set_order_firewall = p_fw,
        commander = {
            on_prebattle = function()
                error('prebattle_boom')
            end,
        },
    })
    p_slot.inst = p_tk
    p_env.PreBattleManager:PurchaseTrenches(10, 500, {})
    confirm(
        not p_tk.state.rolled_back
            and Takeover.is_emergency(p_tk)
            and p_tk.state.emergency_stage == 'on_prebattle',
        'on_prebattle error enters Emergency Mode without stock handback'
    )
    confirm(p_counts.stock_calls == 0, 'stock PurchaseTrenches NEVER runs after prebattle error')

    -- 2) Error inside on_deploy enters Emergency Mode, runs emergency tick, and keeps stock silent
    --    (including with preseeded AIAllocation so stock SpawnDefenders never runs).
    local d_env, d_counts = make_stock_env(true, false, nil)
    local d_em_ticks = 0
    local d_alloc_calls = 0
    d_env.DefenseManager.AIAllocation = {
        CurrentAllocations = { pre = { COMPANY_INFANTRY_GERMAN = 10 } },
        SetAllocation = function()
            d_alloc_calls = d_alloc_calls + 1
        end,
    }
    local d_slot = {}
    local d_tk = Takeover.new(d_env, {
        enabled = true,
        wrappers = make_entry_wrappers(d_slot),
        emergency_tick = function()
            d_em_ticks = d_em_ticks + 1
            return { issued = 1, issued_valid_order = true }
        end,
        commander = {
            on_deploy = function()
                error('deploy_boom')
            end,
        },
    })
    d_slot.inst = d_tk
    d_env.DefenseManager:AllocateDefenses({})
    confirm(
        not d_tk.state.rolled_back and Takeover.is_emergency(d_tk) and d_tk.state.emergency_stage == 'on_deploy',
        'on_deploy error enters Emergency Mode without stock handback'
    )
    confirm(
        d_counts.stock_calls == 0 and d_counts.timer_restarts == 0 and d_alloc_calls == 0 and d_em_ticks == 1,
        'no stock AllocateDefenses, no timer restarts, preseeded allocation untouched, emergency tick ran'
    )
end

local function test_watchdog_overrun_throttle_and_missing_wrappers()
    -- 3) Planned wait resets watchdog; genuine silent failure enters Emergency Mode and later recovers.
    local w_env, w_counts = make_stock_env(true, false, nil)
    local w_logs = {}
    local w_slot = {}
    local w_mode = 'wait'
    local w_em_ticks = 0
    local w_tk = Takeover.new(w_env, {
        enabled = true,
        liveness_timeout_s = 20.0,
        wrappers = make_entry_wrappers(w_slot),
        emergency_tick = function()
            w_em_ticks = w_em_ticks + 1
            return { issued = 1, issued_valid_order = true }
        end,
        commander = {
            on_tick = function()
                if w_mode == 'wait' then
                    return { issued_valid_order = false, planned_wait = true, has_idle_or_threat = true }
                elseif w_mode == 'idle' then
                    return { issued_valid_order = false, has_idle_or_threat = true }
                end
                return { issued_valid_order = true }
            end,
        },
        on_log = function(m)
            w_logs[#w_logs + 1] = m
        end,
    })
    w_slot.inst = w_tk
    Takeover.battle_start(w_tk, 0)
    confirm(Takeover.tick(w_tk, 10.0, 10.0) and not Takeover.is_emergency(w_tk))
    confirm(Takeover.tick(w_tk, 40.0, 30.0) and not Takeover.is_emergency(w_tk), 'planned_wait resets watchdog')
    w_mode = 'idle'
    confirm(Takeover.tick(w_tk, 50.0, 10.0) and not Takeover.is_emergency(w_tk))
    confirm(Takeover.tick(w_tk, 70.0, 20.0) and Takeover.is_emergency(w_tk), 'idle enters Emergency Mode')
    confirm(
        not w_tk.state.rolled_back
            and w_tk.state.emergency_stage == 'liveness_watchdog'
            and w_counts.timer_restarts == 0
    )
    confirm(has_log_substr(w_logs, 'V2_BC_EMERGENCY_ENTER stage=liveness_watchdog'))
    -- While paused in Emergency Mode, emergency_tick runs; after 25s backoff, full commander recovers!
    confirm(Takeover.tick(w_tk, 80.0, 10.0) and w_em_ticks == 1 and Takeover.is_emergency(w_tk))
    w_mode = 'ok'
    confirm(
        Takeover.tick(w_tk, 96.0, 16.0)
            and not Takeover.is_emergency(w_tk)
            and w_tk.state.emergency_recoveries == 1,
        'Emergency Mode retries and recovers back to full commander after pause'
    )
end

local function test_overrun_throttle_and_missing_wrappers()
    -- 4) Compute overrun guard (3 consecutive ticks > 8 ms) throttles next tick instead of stock rollback.
    local o_env, o_counts = make_stock_env(true, false, nil)
    local o_slot = {}
    local o_calls = 0
    local o_tk = Takeover.new(o_env, {
        enabled = true,
        wrappers = make_entry_wrappers(o_slot),
        commander = {
            on_tick = function()
                o_calls = o_calls + 1
                return { issued_valid_order = true, tick_ms = 11.5 }
            end,
        },
    })
    o_slot.inst = o_tk
    Takeover.battle_start(o_tk, 0)
    confirm(Takeover.tick(o_tk, 1.0, 1.0))
    confirm(Takeover.tick(o_tk, 2.0, 1.0))
    confirm(Takeover.tick(o_tk, 3.0, 1.0))
    confirm(
        not o_tk.state.rolled_back
            and not Takeover.is_emergency(o_tk)
            and o_tk.state.overrun_throttles == 1
            and o_counts.timer_restarts == 0,
        'overrun guard throttles without stock rollback'
    )
    confirm(Takeover.tick(o_tk, 4.0, 1.0) and o_calls == 3, 'throttled beat skips heavy commander tick')
    confirm(Takeover.tick(o_tk, 5.0, 1.0) and o_calls == 4, 'commander resumes after throttle skip')

    -- 5) Missing wrappers logs V2_BC_INSTALL_RETRY, never silently stock, and retries install cleanly.
    local m_env = make_stock_env(true, false, nil)
    local m_logs = {}
    local m_slot = {}
    local m_tk = Takeover.new(m_env, {
        enabled = true,
        wrappers = nil,
        on_log = function(m)
            m_logs[#m_logs + 1] = m
        end,
    })
    m_slot.inst = m_tk
    confirm(
        Takeover.is_active(m_tk)
            and m_tk.state.install_pending == true
            and m_tk.state.install_failures == 1
            and not m_tk.state.rolled_back,
        'missing_wrappers enters retry-install emergency instead of silent stock'
    )
    confirm(has_log_substr(m_logs, 'V2_BC_INSTALL_RETRY stage=on_init'))
    confirm(Takeover.retry_install(m_tk, make_entry_wrappers(m_slot)) == true)
    confirm(m_tk.installed and not m_tk.state.install_pending, 'retry_install binds hooks once wrappers arrive')
end

local function test_saveload_hydrate_sync_and_exact_rng_continuation()
    local env, _, _, _, set_fw = make_stock_env(true, false, nil)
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
        difficulty = 'Hard',
        unit_traits = UnitTraits,
        snapshot_fn = function()
            return snap
        end,
        issue_order = function(uid, kind, tid)
            issued[#issued + 1] = { uid = uid, kind = kind, tid = tid }
        end,
    })
    local slot = {}
    local tk = Takeover.new(env, {
        enabled = true,
        wrappers = make_entry_wrappers(slot),
        set_order_firewall = set_fw,
        commander = cmd,
    })
    slot.inst = tk
    Takeover.battle_start(tk, 0)
    Takeover.tick(tk, 1.0, 1.0)
    confirm(#issued == 1 and issued[1].tid == 101)
    confirm(snap.own_trenches[1].free_slots == 2, 'snapshot table never mutated')
    Core.fire_request(cmd.fire_desk, { kind = 'counter_mg', x = 0, y = 0 })

    local saved_tk = Takeover.export_state(tk)
    local saved_cmd = cmd.export_state()
    local next_expected_rng = Core.rng_next(cmd.rng)
    for _, v in pairs(saved_tk) do
        confirm(type(v) ~= 'function' and type(v) ~= 'table', 'plain SaveLoad state')
        if type(v) == 'string' then
            confirm(#v <= 253)
        end
    end

    -- Hydrate into a fresh instance: supplements zeroed, firewall armed, exact RNG continuation, cadence refreshed.
    local env2, counts2, _, _, set_fw2 = make_stock_env(true, false, nil)
    local cmd2 = Shell.new(Data, Core, {
        side = 'def',
        role = 'defend',
        seed = 1,
        difficulty = 'Easy',
        unit_traits = UnitTraits,
        snapshot_fn = function()
            return snap
        end,
        issue_order = function() end,
    })
    local slot2 = {}
    local tk2 = Takeover.new(env2, {
        enabled = false,
        wrappers = make_entry_wrappers(slot2),
        set_order_firewall = set_fw2,
        commander = cmd2,
    })
    slot2.inst = tk2
    confirm(Takeover.hydrate_state(tk2, saved_tk))
    confirm(cmd2.hydrate_state(saved_cmd))
    confirm(env2.AIData.Currency_CampaignMinimumSupplement == 0, 'hydrate zeroes supplements')
    confirm(counts2.firewall[#counts2.firewall].mode == 'block_non_commander', 'hydrate arms firewall')
    confirm(
        math.abs(Core.rng_next(cmd2.rng) - next_expected_rng) < 1e-9,
        'exact RNG continuation across SaveLoad'
    )
    confirm(cmd2.profile.cadence_mult == Data.DIFFICULTY_CADENCE.Hard, 'cadence refreshed on hydrate')
    confirm(#cmd2.fire_desk.requests == 0, 'stale fire_desk cleared on hydrate')
    confirm(Takeover.tick(tk2, 2.0, 1.0))
    confirm(cmd2.rebuilt_count == 1 and cmd2.field_map.trenches[101] ~= nil)

    -- Hydrating a rolled-back save over an installed takeover restores hooks and disarms firewall.
    saved_tk.rolled_back = true
    confirm(Takeover.hydrate_state(tk2, saved_tk))
    confirm(not tk2.installed and counts2.firewall[#counts2.firewall].mode == 'off')

    -- Build-17044257 SaveLoad: globals already hold wrappers & zeroed supplements on load.
    local env3, counts3 = make_stock_env(true, false, nil)
    local orig3 = Takeover.capture_originals(env3)
    local slot3 = {}
    local w3 = {}
    local specs = Takeover.hook_keys()
    for i = 1, #specs do
        local sp = specs[i]
        w3[sp.name] = function(...)
            return Takeover.dispatch_slot(slot3, orig3, sp.group, sp.key, ...)
        end
    end
    env3.DefenseManager.SendDefenders = w3.dm_SendDefenders
    env3.CompanyBehaviors.GetCaptureControlPoint().STATE_IDLE.ENTER = w3.cb_capture
    env3.AIData.Currency_CampaignMinimumSupplement = 0
    -- Before hydrate binds slot3.inst, dispatch_slot safely forwards to pre-captured stock original.
    confirm(Takeover.dispatch(nil, 'dm', 'SendDefenders') == nil)
    env3.DefenseManager.SendDefenders()
    confirm(counts3.stock_calls == 1, 'pre-hydrate restored callback forwards to stock original')
    local tk3 = Takeover.new(env3, {
        enabled = false,
        wrappers = w3,
        originals = orig3,
        on_bind = function(inst)
            slot3.inst = inst
        end,
    })
    saved_tk.rolled_back = false
    confirm(Takeover.hydrate_state(tk3, saved_tk))
    confirm(Takeover.is_active(tk3))
    Takeover.rollback(tk3, 'post_load_test', 'test', 10.0)
    confirm(Takeover.is_emergency(tk3) and not tk3.state.rolled_back, 'post-load fault enters Emergency Mode')
    confirm(env3.DefenseManager.SendDefenders ~= orig3.dm.SendDefenders, 'post-load stock stays suppressed')
    confirm(env3.AIData.Currency_CampaignMinimumSupplement == 0, 'supplements stay zeroed in Emergency Mode')
    env3.DefenseManager.SendDefenders()
    env3.CompanyBehaviors.GetCaptureControlPoint().STATE_IDLE.ENTER()
    confirm(counts3.stock_calls == 1, 'no stock fns execute after post-load Emergency Mode')

    -- Missing wrappers enters retry-install Emergency Mode: stays active, logs loudly, skips on_init.
    local env4, _, _, _, set_fw4 = make_stock_env(true, false, nil)
    local init_ran = false
    local tk4 = Takeover.new(env4, {
        enabled = true,
        set_order_firewall = set_fw4,
        commander = {
            on_init = function()
                init_ran = true
            end,
        },
    })
    confirm(
        Takeover.is_active(tk4)
            and tk4.state.install_pending == true
            and tk4.state.emergency_reason == 'missing_wrappers'
            and not init_ran
    )
end

local function test_rpc_and_voluntary_fallback_no_stock()
    -- Erroring RPC enters Emergency Mode and NEVER forwards to stock RPC; on_bind binds slot before on_init.
    local env5, counts5 = make_stock_env(true, false, nil)
    local orig5 = Takeover.capture_originals(env5)
    local slot5 = {}
    local w5 = make_entry_wrappers(slot5)
    local bound_in_init = false
    Takeover.new(env5, {
        enabled = true,
        wrappers = w5,
        originals = orig5,
        on_bind = function(inst)
            slot5.inst = inst
        end,
        commander = {
            on_init = function()
                bound_in_init = (slot5.inst ~= nil)
                env5.DefenseManager.SendDefenders()
            end,
            on_rpc = function()
                error('rpc_boom')
            end,
        },
    })
    confirm(bound_in_init and counts5.stock_calls == 0, 'on_bind makes dispatch safe during on_init')
    env5.rpc_table.AISendAttack('target')
    confirm(
        Takeover.is_emergency(slot5.inst) and not slot5.inst.state.rolled_back and counts5.stock_calls == 0,
        'erroring RPC enters Emergency Mode and NEVER runs stock RPC'
    )

    -- Voluntary ctx.fallback enters Emergency Mode with 0 stock calls and 0 stock timer restarts.
    local env6, counts6 = make_stock_env(true, false, nil)
    local slot6 = {}
    local w6 = make_entry_wrappers(slot6)
    Takeover.new(env6, {
        enabled = true,
        wrappers = w6,
        on_bind = function(inst)
            slot6.inst = inst
        end,
        commander = {
            on_deploy = function(ctx)
                ctx.fallback('voluntary_deploy', 'on_deploy')
            end,
        },
    })
    local cached_wrapper = w6.dm_SendDefenders
    env6.DefenseManager:AllocateDefenses({})
    confirm(
        Takeover.is_emergency(slot6.inst)
            and not slot6.inst.state.rolled_back
            and counts6.stock_calls == 0
            and counts6.timer_restarts == 0,
        'voluntary deploy fallback enters Emergency Mode without stock AllocateDefenses or timer restarts'
    )
    cached_wrapper()
    confirm(counts6.stock_calls == 0, 'cached wrapper stays suppressed during Emergency Mode')
end

local function test_fog_field_registry_rng_traits_and_desks()
    local intel = Core.new_intel(Data)
    local visible_ids = { [5] = true }
    local function vis_fn(_, tid)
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

    local fmap = Core.new_field_map(Data)
    Core.field_add_trench(fmap, 1, 0, 0, 90, 1, false)
    Core.field_add_trench(fmap, 2, 0, -800, 90, 3, true)
    Core.field_add_trench(fmap, 3, 960, -800, 90, 3, false)
    Core.field_connect(fmap, 1, 2)
    Core.field_connect(fmap, 2, 3)
    local path, dist = Core.field_bfs_path(fmap, 1, 3)
    confirm(path and #path == 3 and dist > 1700)
    Core.field_mark_destroyed(fmap, 2)
    confirm(Core.field_bfs_path(fmap, 1, 3) == nil, 'blown comm breaks BFS path')
    confirm(Core.intel_accounted_ratio(intel, 4) == 0.0)

    local mg_l = Core.build_sector(Data, 10, 'spur_mg', -900, 0, 215)
    local mg_r = Core.build_sector(Data, 11, 'turret_mg', 900, 0, 145)
    confirm(Core.sector_covers_point(mg_l, 0, 600) and Core.sector_covers_point(mg_r, 0, 600))
    confirm(Core.distinct_angles_cover({ mg_l, mg_r }, 0, 600, 20))
    local smoke = { { x = 0, y = 500, radius = 300, start_t = 10, expires_t = 30 } }
    confirm(Core.smoke_blocks_ray(smoke, 20, 0, 0, 0, 1000))
    confirm(not Core.smoke_blocks_ray(smoke, 35, 0, 0, 0, 1000))

    -- Single-owner registry + bounded transfer log.
    local reg = Core.new_registry(Data)
    confirm(Core.reg_transfer(reg, 1, 'sec_a', 'grp_1', 'PIN', 10.0, 'pin_mg', false))
    confirm(Core.reg_can_issue(reg, 1, 'grp_1') and not Core.reg_can_issue(reg, 1, 'grp_2'))
    confirm(not Core.reg_transfer(reg, 1, 'sec_b', 'grp_2', 'ASSAULT', 12.0, 'steal', false))
    confirm(Core.reg_transfer(reg, 1, 'sec_b', 'grp_2', 'COUNTERATTACK', 12.0, 'flag_lost', true))
    for i = 1, 250 do
        Core.reg_transfer(reg, 2, 'sec_a', 'grp_' .. tostring(i), 'PIN', 100 + i, 'cap', true)
    end
    confirm(#reg.transfers <= Data.MAX_LOG_HISTORY, 'transfer history stays bounded')
end

local function test_rng_traits_and_desks()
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

    -- CapabilityProfile + shared V2_AI_UnitTraits reuse (zero duplicate unit catalogue).
    local foe_techs = { [Data.TECHS.trench_l3] = true, [Data.TECHS.mortar] = true }
    local p_early = Core.build_capability_profile(Data, {}, foe_techs, 'Hard')
    confirm(p_early.level == 'early' and p_early.trench_tier == 1 and p_early.uneven_bias == 'behind')
    local mock_game = {
        Get_Object_ID = function(r)
            return r
        end,
        Get_Object_Type_Name = function()
            return 'COMPANY_INFANTRY_BRITISH_RAIDER'
        end,
        Is_Object_In_State = function()
            return false
        end,
    }
    local raider = UnitTraits.get_profile(mock_game, {}, 1, {}, UnitTraitsData)
    confirm(raider and raider.tags and raider.tags.morale_hold == true)

    -- FireSupportDesk priority + 1000u gas safety + weather lockout + ReinforcementDesk + Ceasefire.
    local desk = Core.new_fire_desk(Data)
    Core.fire_request(desk, { kind = 'gas_cluster', x = 0, y = 0 })
    Core.fire_request(desk, { kind = 'counter_balloon', x = 1000, y = 0, is_air = true })
    Core.fire_request(desk, { kind = 'counter_mg', x = 2000, y = 0 })
    local rain_pick = Core.fire_pop_best(desk, { { x = 100, y = 0 } }, { weather = 'Rain', supply = 300 })
    confirm(rain_pick and rain_pick.kind == 'counter_mg')
    local clear_air = Core.fire_pop_best(desk, { { x = 100, y = 0 } }, { weather = 'Clear', supply = 300 })
    confirm(clear_air and clear_air.kind == 'counter_balloon')
    confirm(Core.fire_pop_best(desk, { { x = 800, y = 0 } }, { supply = 300 }) == nil)
    confirm(Core.fire_pop_best(desk, { { x = 2000, y = 0 } }, { supply = 180 }) == nil)
    local safe_gas = Core.fire_pop_best(desk, { { x = 2000, y = 0 } }, { supply = 300 })
    confirm(safe_gas and safe_gas.kind == 'gas_cluster')

    confirm(Core.plan_reinforcement_batch(Data, 100, 10, 3, 101) == 0)
    local n_go, tr_go = Core.plan_reinforcement_batch(Data, 300, 10, 3, 101)
    confirm(n_go == 3 and tr_go == 101)
    local n_hq, tr_hq, r_hq = Core.plan_reinforcement_batch(Data, 300, 10, 3, nil)
    confirm(n_hq == 3 and tr_hq == nil and r_hq == 'batched_to_hq_cover', '0-trench reinforces to HQ cover')

    local sc1 = Shell.new(Data, Core, { side = 'def', role = 'defend', seed = 42 })
    sc1.last_reinforce_t = 44.5
    sc1.retake_cooldowns = { [51] = 12.0, [52] = 28.0 }
    local blob = sc1.export_state()
    local sc2 = Shell.new(Data, Core, { side = 'def', role = 'defend', seed = 99 })
    confirm(sc2.hydrate_state(blob) == true, 'Shell hydrates F08 state')
    confirm(sc2.last_reinforce_t == 44.5, 'Shell SaveLoad preserves last_reinforce_t')
    confirm(
        type(sc2.retake_cooldowns) == 'table'
            and sc2.retake_cooldowns[51] == 12.0
            and sc2.retake_cooldowns[52] == 28.0,
        'Shell SaveLoad preserves retake_cooldowns'
    )

    confirm(not Shell.should_ceasefire(Data, 120, 1, 0, 0, 0, 2))
    confirm(not Shell.should_ceasefire(Data, 400, 1, 0, 0, 0, nil), 'fails closed on missing enemy_flags')
    confirm(not Shell.should_ceasefire(Data, 400, 2, 1, 30, 2, 1))
    confirm(Shell.should_ceasefire(Data, 400, 2, 1, 30, 1, 2))
end

local function test_shell_fire_desk_error_isolation()
    -- F18: Shell.step_fire_support isolates desk errors instead of aborting caller.
    local bad_cmd = Shell.new(Data, Core, {
        support = {
            fire_support = {
                new_state = function()
                    return {}
                end,
                step_desk = function()
                    error('fire_desk_boom')
                end,
            },
            cfg = {},
        },
    })
    local isolated = bad_cmd.step_fire_support({})
    confirm(type(isolated) == 'table' and #isolated == 0, 'F18: Shell isolates fire_support desk error')
    local last = bad_cmd.decisions[#bad_cmd.decisions] or ''
    confirm(
        string.find(last, 'stop reason=fire_desk_error need=table', 1, true) ~= nil,
        'F18: Shell logs stop reason=fire_desk_error into cmd.decisions'
    )
end

local function test_takeover_f02_f03_f10_f11_guards()
    -- F02: stock pre-battle supply top-up & artillery blocked while commander's own pre-battle arty runs.
    local ai_p = { id = 2 }
    local env, counts = make_stock_env(true, false, nil)
    env.AIData.AIPlayer = ai_p
    local slot = {}
    local tk = Takeover.new(env, {
        enabled = true,
        wrappers = make_entry_wrappers(slot),
        get_player = function()
            return ai_p
        end,
        commander = {
            on_prebattle = function()
                env.PGServer.Queue_Pre_Battle_Artillery_Event(ai_p, 2)
                return 0
            end,
        },
    })
    slot.inst = tk
    env.PGServer.Set_Player_Currency(ai_p, 100)
    env.PGServer.Queue_Pre_Battle_Artillery_Event(ai_p, 2)
    confirm(counts.stock_calls == 0, 'stock pre-battle supplement & barrage silenced')
    env.PreBattleManager:PurchaseTrenches(ai_p, 500, {})
    confirm(counts.stock_calls == 1, 'commander-scoped pre-battle barrage passes through')

    -- F03: normal-battle rollback enters Emergency Mode and NEVER invokes stock handoff or timers.
    env.Companies = {
        NewList = function(_, name)
            return { name = name, items = {} }
        end,
    }
    env.DefenseManager.Assets = {}
    local handoff_called = false
    tk.opts.on_handoff = function()
        handoff_called = true
    end
    Takeover.rollback(tk, 'f03_test', 'test', 3.0)
    confirm(
        Takeover.is_emergency(tk) and not handoff_called and counts.timer_restarts == 0,
        'normal-battle rollback enters Emergency Mode with zero stock handoff or timer restarts'
    )

    -- F10: late-joining human player rolls back with skip_handoff (zero stock timer restart).
    local h_env, h_counts = make_stock_env(true, false, nil)
    local is_human = false
    h_env.AIData.AIPlayer = ai_p
    h_env.PGGame.Is_Player_Human = function(p)
        return p == ai_p and is_human
    end
    local h_slot = {}
    local h_tk = Takeover.new(h_env, {
        enabled = true,
        wrappers = make_entry_wrappers(h_slot),
        get_player = function()
            return ai_p
        end,
    })
    h_slot.inst = h_tk
    Takeover.battle_start(h_tk, 0.0)
    confirm(Takeover.tick(h_tk, 1.0, 1.0))
    is_human = true
    confirm(not Takeover.tick(h_tk, 2.0, 1.0), 'late-join human yields takeover')
    confirm(
        h_tk.state.human_seat_silenced
            and not h_tk.state.rolled_back
            and h_tk.state.fallback_reason == 'human_joined_seat'
    )
    confirm(h_counts.timer_restarts == 0, 'late-join human must not restart stock AI timers')
    local before_stock = h_counts.stock_calls
    h_env.DefenseManager:AllocateDefenses({})
    h_env.OffenseManager:Director()
    confirm(h_counts.stock_calls == before_stock, 'late-join human keeps stock AI completely silent too')

    -- Fault inside TGWAI:Initialize() enters Emergency Mode and keeps AIData supplements zeroed.
    local rb_env = make_stock_env(true, false, nil)
    rb_env.TGWAI.GameplayData = rb_env.AIData
    rb_env.TGWAI.Initialize = function(self)
        rb_env.PreBattleManager:PurchaseTrenches(self.GameplayData.AIPlayer, 500, {})
    end
    local rb_slot = {}
    local rb_tk = Takeover.new(rb_env, {
        enabled = true,
        wrappers = make_entry_wrappers(rb_slot),
        commander = {
            on_prebattle = function()
                error('init_purchase_boom')
            end,
        },
    })
    rb_slot.inst = rb_tk
    rb_env.TGWAI:Initialize()
    confirm(
        not rb_tk.state.rolled_back and Takeover.is_emergency(rb_tk),
        'fault inside TGWAI:Initialize enters Emergency Mode instead of stock rollback'
    )
    confirm(
        rb_env.AIData.Currency_CampaignMinimumSupplement == 0
            and rb_env.AIData.PreBattleBombardmentOn == false
            and rb_env.AIData.UnderminingOn == false,
        'Emergency Mode inside TGWAI:Initialize keeps AIData supplements & stock flags disabled'
    )

    -- Finding 3: sync_aidata respects historical exclusion and does not clobber distinct Init(gd).
    local sy_env = make_stock_env(true, false, nil)
    local stale_global = sy_env.AIData
    local sy_slot = {}
    local sy_tk = Takeover.new(sy_env, {
        enabled = true,
        wrappers = make_entry_wrappers(sy_slot),
    })
    sy_slot.inst = sy_tk
    local distinct_gd = { IsNotHistorical = true, Currency_CampaignMinimumSupplement = 120 }
    sy_env.PreBattleManager:Init(distinct_gd)
    confirm(sy_tk.env.AIData == distinct_gd and distinct_gd.Currency_CampaignMinimumSupplement == 0)
    Takeover.sync_aidata(sy_tk, stale_global)
    confirm(sy_tk.env.AIData == distinct_gd, 'unchanged global AIData must not clobber bound Init(gd)')
    local hist_gd = { IsNotHistorical = false, Currency_CampaignMinimumSupplement = 250 }
    sy_env.PreBattleManager:Init(hist_gd)
    confirm(not sy_tk.state.is_normal_battle)
    local fresh_normal = { IsNotHistorical = true, Currency_CampaignMinimumSupplement = 100 }
    Takeover.sync_aidata(sy_tk, fresh_normal)
    confirm(
        fresh_normal.Currency_CampaignMinimumSupplement == 100,
        'sync_aidata is a no-op after historical exclusion'
    )

    -- Hydrating a historical-excluded save with AIData=nil must NOT re-activate takeover.
    local nh_env = make_stock_env(true, false, nil)
    nh_env.AIData = nil
    local nh_slot = {}
    local nh_tk = Takeover.new(nh_env, {
        enabled = false,
        wrappers = make_entry_wrappers(nh_slot),
    })
    nh_slot.inst = nh_tk
    confirm(Takeover.hydrate_state(nh_tk, { enabled = true, rolled_back = false, is_normal_battle = false }))
    confirm(
        not Takeover.is_active(nh_tk) and not nh_tk.installed,
        'hydrate with is_normal_battle=false and AIData=nil keeps takeover inactive'
    )
end

local function bind_new_takeover(env)
    local slot = {}
    return Takeover.new(env, {
        enabled = true,
        wrappers = make_entry_wrappers(slot),
        on_bind = function(i)
            slot.inst = i
        end,
    })
end

local function test_takeover_f3_event_offense_ability_silence()
    -- F3a: EventManager exporting only GetEventFunctions() pre-Init must be hooked BEFORE RegisterEvents fires.
    local leaked_actions = 0
    local ef = {
        FireActions = function()
            leaked_actions = leaked_actions + 1
        end,
        FireAction = function()
            leaked_actions = leaked_actions + 1
        end,
        FireActionDelayed = function() end,
        FireActionRepeat = function() end,
        FireActionsWithDelay = function() end,
    }
    local timer_running = false
    local am_calls = 0
    local am = {
        Init = function(self, gd)
            am_calls = am_calls + 1
            self.GameplayData = gd
        end,
        GamePhase_Start = function(...)
            local _ = ...
            am_calls = am_calls + 1
        end,
        ObjectCreated = function(...)
            local _ = ...
            am_calls = am_calls + 1
        end,
        CounterBatteryFire = function(...)
            local _ = ...
            am_calls = am_calls + 1
        end,
        BalloonRaised = function(...)
            local _ = ...
            am_calls = am_calls + 1
        end,
        RequestArtillery = function() end,
        FireArtillery = function() end,
        LaunchAirMission = function() end,
        AdjustBalloons = function() end,
    }
    local ai_p = { id = 2 }
    local env = {
        AIData = { AIPlayer = ai_p, IsNotHistorical = true },
        EventManager = {
            GetEventFunctions = function()
                return ef
            end,
            Init = function(self, gd)
                self.GameplayData = gd
                self.EventFunctions = self:GetEventFunctions()
                self.EventFunctions.FireActions(self)
            end,
        },
        OffenseManager = {
            Init = function(self, p, gd)
                self.Player = p
                self.GameplayData = gd
            end,
            GamePhase_Start = function(_, params)
                params.self.UpdateTimer = {
                    Start = function()
                        timer_running = true
                    end,
                    Stop = function()
                        timer_running = false
                    end,
                }
                params.self.UpdateTimer:Start()
            end,
        },
        AbilityManager = am,
    }
    local tk = bind_new_takeover(env)
    env.EventManager:Init(env.AIData)
    confirm(leaked_actions == 0, 'F3a: EventManager:Init hooks GetEventFunctions before RegisterEvents')
    env.OffenseManager:Init(ai_p, env.AIData)
    Takeover.battle_start(tk, 0.0)
    env.OffenseManager.GamePhase_Start(
        { PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' },
        { self = env.OffenseManager }
    )
    confirm(not timer_running, 'F3b: OffenseManager.GamePhase_Start silenced after battle_start')
    env.AbilityManager:Init(env.AIData)
    env.AbilityManager.GamePhase_Start(
        { PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' },
        { self = env.AbilityManager }
    )
    env.AbilityManager.ObjectCreated({}, {})
    env.AbilityManager.CounterBatteryFire({}, {})
    env.AbilityManager.BalloonRaised({}, {})
    confirm(am_calls == 0, 'F3c: AbilityManager Init/GamePhase_Start/signals silenced under takeover')
    confirm(
        am.GameplayData == env.AIData and am.Player == ai_p,
        'F3c: AbilityManager:Init still binds GameplayData and Player'
    )
    -- Historical battle leaves AbilityManager:Init running stock.
    local hist_gd = { AIPlayer = ai_p, IsNotHistorical = false }
    env.AbilityManager:Init(hist_gd)
    confirm(am_calls == 1, 'F3c: Historical battle runs stock AbilityManager:Init')
end

local function make_emergency_snap(role)
    return {
        supply = 400,
        corps_stock = 4,
        staging_trench_id = 101,
        own_hq = { x = 0, y = 8000 },
        own_flags = {
            { id = 51, x = -4000, y = 3000, contested = false },
            { id = 52, x = 4000, y = 3000, contested = true },
        },
        enemy_flags = { { id = 61, x = 0, y = -3000 } },
        own_trenches = {
            { id = 101, x = -4000, y = 2600, free_slots = 1, is_comm = false },
            { id = 102, x = -3500, y = 2600, free_slots = 2, is_comm = true },
        },
        own_companies = {
            { id = 1, x = -3800, y = 3200, hp = 1.0, is_tank = false },
            { id = 2, x = 3500, y = 4200, hp = 1.0, is_tank = false },
            { id = 3, x = 0, y = 2000, hp = 1.0, is_tank = false },
        },
        raw_enemies = {
            { id = 901, x = 4000, y = 800, hp = 1.0 },
            { id = 902, x = 0, y = -2800, hp = 1.0 },
        },
        lost_targets = role == 'defend' and { { id = 71, x = 6000, y = 2000 } } or {},
    }
end

local function make_emergency_api(vis_x, vis_y)
    local rec = { orders = {}, fires = {}, buys = {}, logs = {} }
    local api = {
        vision_fn = function(x, y)
            return vis_x ~= nil and math.abs(x - vis_x) < 1 and math.abs(y - vis_y) < 1
        end,
        issue_order = function(uid, kind, tid, x, y)
            rec.orders[#rec.orders + 1] = { uid = uid, kind = kind, tid = tid, x = x, y = y }
            return true
        end,
        issue_fire = function(req)
            rec.fires[#rec.fires + 1] = req
            return true
        end,
        issue_reinforce = function(n, tid)
            rec.buys[#rec.buys + 1] = { n = n, tid = tid }
            return true
        end,
        log = function(msg)
            rec.logs[#rec.logs + 1] = msg
        end,
    }
    return api, rec
end

local function has_em_order(list, kind, tid)
    for i = 1, #list do
        if list[i].kind == kind and list[i].tid == tid then
            return true
        end
    end
    return false
end

local function test_takeover_pgs_order_leak_counter_and_status()
    local ai_p = { id = 2 }
    local hum_p = { id = 1 }
    local forwarded = 0
    local logs = {}
    local function fwd(...)
        local _ = ...
        forwarded = forwarded + 1
        return true
    end
    local env = {
        AIData = { AIPlayer = ai_p, HumanPlayer = hum_p, IsNotHistorical = true },
        PGGame = {
            Get_Object_ID = function(o)
                return type(o) == 'table' and o.id or nil
            end,
            Get_Object_Owner_Player = function(o)
                return type(o) == 'table' and o.owner or nil
            end,
            Is_Player_Human = function()
                return false
            end,
        },
        PGServer = {
            Set_Player_Currency = fwd,
            Queue_Pre_Battle_Artillery_Event = fwd,
            Order_Company_With_Target_Position = fwd,
            Order_Company_With_Target_Object = fwd,
            Order_Company_Garrison_Trench = fwd,
            Order_Company_Ungarrison = fwd,
            Retreat_Company = fwd,
        },
    }
    local ai_co = { id = 42, owner = ai_p }
    local hum_co = { id = 77, owner = hum_p }
    local unknown_co = { id = 99 }
    local slot = {}
    local tk = Takeover.new(env, {
        enabled = true,
        wrappers = make_entry_wrappers(slot),
        get_player = function()
            return ai_p
        end,
        on_log = function(msg)
            logs[#logs + 1] = tostring(msg)
        end,
        on_bind = function(i)
            slot.inst = i
        end,
    })
    Takeover.battle_start(tk, 0.0)
    confirm(
        has_log_substr(
            logs,
            'V2_BC_STOCK_LEAK_STATUS active=1 wrapped=5/5 total=0 unresolved=0 player=2 stage=battle_start tick=0'
        ),
        'battle_start emits active=1 wrapped=5/5 total=0 status'
    )
    -- Commander-scoped order (cmd_depth > 0) and human company order: 0 leaks, both forwarded.
    Takeover.run_scoped(tk, env.PGServer.Order_Company_Garrison_Trench, ai_co, {})
    env.PGServer.Order_Company_With_Target_Object(hum_co, 'Attack', ai_co)
    confirm(forwarded == 2 and tk.state.stock_order_leaks == 0 and tk.state.stock_order_unresolved == 0)
    -- Unresolved owner increments unresolved without false leak.
    env.PGServer.Order_Company_Ungarrison(unknown_co)
    confirm(forwarded == 3 and tk.state.stock_order_leaks == 0 and tk.state.stock_order_unresolved == 1)
    -- Unscoped AI order increments stock_order_leaks, logs V2_BC_STOCK_LEAK, and still forwards.
    Takeover.tick(tk, 1.0, 1.0)
    env.PGServer.Order_Company_With_Target_Position(ai_co, 'MoveToLocation', 100, 200)
    confirm(forwarded == 4 and tk.state.stock_order_leaks == 1)
    confirm(
        has_log_substr(
            logs,
            'V2_BC_STOCK_LEAK api=Order_Company_With_Target_Position unit=42 player=2 total=1 tick=1'
        ),
        'unscoped AI order logs V2_BC_STOCK_LEAK with api/unit/player/total/tick'
    )
    confirm(has_log_substr(logs, 'stage=tick tick=1'), 'tick 1 emits periodic leak status')
    -- Save/Load preserves stock_order_leaks & stock_order_unresolved.
    local saved = Takeover.export_state(tk)
    confirm(
        saved.stock_order_leaks == 1 and saved.stock_order_unresolved == 1 and saved.order_leak_wrapped == 5
    )
    Takeover.rollback(tk, 'counter_check', 'test', 2.0)
    confirm(
        Takeover.is_emergency(tk) and not tk.state.rolled_back,
        'rollback enters Emergency Mode and keeps leak monitoring active'
    )
    env.PGServer.Retreat_Company(ai_co)
    confirm(
        forwarded == 5 and tk.state.stock_order_leaks == 2,
        'unscoped AI order during Emergency Mode is still detected as a stock leak'
    )
end

local function test_takeover_rollback_replays_suppressed_managers_and_rehooks()
    local ai_p = { id = 2 }
    local am_inits, am_phases, om_phases, ef_leaks = 0, 0, 0, 0
    local om_timer_started = false
    local ef = {
        FireActions = function()
            ef_leaks = ef_leaks + 1
        end,
        FireAction = function() end,
        FireActionDelayed = function() end,
        FireActionRepeat = function() end,
        FireActionsWithDelay = function() end,
    }
    local env = {
        AIData = { AIPlayer = ai_p, IsNotHistorical = true },
        PGGame = {
            Get_Object_Owner_Player = function(o)
                return o.owner
            end,
            Get_Object_ID = function(o)
                return o.id
            end,
        },
        PGServer = {
            Order_Company_With_Target_Position = function(...)
                local _ = ...
                return true
            end,
        },
        EventManager = {
            GetEventFunctions = function()
                return ef
            end,
            Init = function(self, gd)
                self.GameplayData = gd
                self.EventFunctions = self:GetEventFunctions()
            end,
        },
        OffenseManager = {
            Init = function(self, p, gd)
                self.Player = p
                self.GameplayData = gd
            end,
            GamePhase_Start = function(ev, params)
                if ev.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' then
                    om_phases = om_phases + 1
                    params.self.UpdateTimer = {
                        Start = function()
                            om_timer_started = true
                        end,
                        Stop = function()
                            om_timer_started = false
                        end,
                    }
                    params.self.UpdateTimer:Start()
                end
            end,
        },
        AbilityManager = {
            Init = function(self, gd)
                am_inits = am_inits + 1
                self.GameplayData = gd
            end,
            GamePhase_Start = function(ev)
                if ev.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' then
                    am_phases = am_phases + 1
                end
            end,
            RequestArtillery = function() end,
            FireArtillery = function() end,
            LaunchAirMission = function() end,
            AdjustBalloons = function() end,
        },
    }
    local tk = bind_new_takeover(env)
    env.EventManager:Init(env.AIData)
    env.OffenseManager:Init(ai_p, env.AIData)
    env.AbilityManager:Init(env.AIData)
    Takeover.battle_start(tk, 0.0)
    confirm(am_inits == 0 and am_phases == 0 and om_phases == 0 and not om_timer_started)

    -- Mid-battle fault enters Emergency Mode and NEVER replays suppressed stock managers or timers.
    Takeover.rollback(tk, 'mid_battle_err', 'on_tick', 5.0)
    confirm(Takeover.is_emergency(tk) and not tk.state.rolled_back)
    confirm(
        am_inits == 0 and am_phases == 0 and om_phases == 0 and not om_timer_started,
        'no-stock-fallback keeps AbilityManager and OffenseManager permanently suppressed'
    )

    -- Re-hydrating hooks onto the same instance keeps EventManager.EventFunctions hooked.
    confirm(Takeover.hydrate_state(tk, { enabled = true, rolled_back = false, is_normal_battle = true }))
    env.EventManager.EventFunctions.FireActions(env.EventManager)
    confirm(ef_leaks == 0, 're-hydrate keeps EventManager.EventFunctions suppressed')

    -- Nil AIPlayer increments stock_order_unresolved; should_persist_dispatch skips
    -- unchanged/scoped calls.
    tk.env.AIData.AIPlayer = nil
    local prev_l, prev_u = Takeover.order_leak_counts(tk)
    env.PGServer.Order_Company_With_Target_Position({ id = 7, owner = { id = 99 } }, 'MoveToLocation', 0, 0)
    confirm(tk.state.stock_order_unresolved == prev_u + 1, 'nil AIPlayer increments stock_order_unresolved')
    confirm(Takeover.should_persist_dispatch(tk, 'pgs', 'Order_Company_With_Target_Position', prev_l, prev_u))
    confirm(
        not Takeover.should_persist_dispatch(
            tk,
            'pgs',
            'Order_Company_With_Target_Position',
            tk.state.stock_order_leaks,
            tk.state.stock_order_unresolved
        ),
        'should_persist_dispatch skips unchanged pgs order passthrough'
    )
    tk.cmd_depth = 1
    confirm(not Takeover.should_persist_dispatch(tk, 'dm', 'Init', 0, 0), 'skips persist inside cmd_depth > 0')
    tk.cmd_depth = 0
end

local function run_tgwai_init_guard_probe(spec)
    local env = make_stock_env(spec.is_normal ~= false, spec.is_tutorial == true)
    local gd = env.AIData
    gd.OffensiveMode = spec.offensive_mode
    gd.DisableAttack = spec.disable_attack
    gd.DebugOffensiveOn = spec.prev_debug
    env.PGGame.Get_Is_Campaign = function()
        return spec.is_campaign == true
    end
    local calls = 0
    local seen_debug = 'unset'
    env.TGWAI.GameplayData = gd
    env.TGWAI.Initialize = function(self_tgw)
        calls = calls + 1
        local cur_gd = self_tgw.GameplayData
        seen_debug = cur_gd.DebugOffensiveOn
        if spec.throw_err then
            error('tgwai_init_boom')
        end
        if not cur_gd.DebugOffensiveOn and not env.PGGame.Get_Is_Campaign() and cur_gd.OffensiveMode then
            cur_gd.OffensiveMode = false
        end
        return 'init_ok'
    end
    local slot = {}
    slot.inst = Takeover.new(env, {
        enabled = spec.enabled ~= false,
        wrappers = make_entry_wrappers(slot),
    })
    local ok, res = pcall(env.TGWAI.Initialize, env.TGWAI)
    return {
        ok = ok,
        res = res,
        calls = calls,
        seen_debug = seen_debug,
        after_debug = gd.DebugOffensiveOn,
        after_offensive = gd.OffensiveMode,
    }
end

local DEBUG_OFF_PRIOR_VALS = {
    { label = 'nil', val = nil },
    { label = 'false', val = false },
    { label = 'true', val = true },
}

local function test_takeover_skirmish_offensive_init_guard()
    -- Active Skirmish ATTACK: protects OffensiveMode across TGWAI:Initialize, calls orig once,
    -- and restores exact nil / false / true DebugOffensiveOn on both normal return and error.
    for i = 1, #DEBUG_OFF_PRIOR_VALS do
        local pv = DEBUG_OFF_PRIOR_VALS[i]
        local r = run_tgwai_init_guard_probe({
            is_campaign = false,
            offensive_mode = true,
            prev_debug = pv.val,
        })
        confirm(r.ok and r.res == 'init_ok' and r.calls == 1, 'skirmish attack calls orig once: ' .. pv.label)
        confirm(r.seen_debug == true, 'orig sees DebugOffensiveOn=true in skirmish attack: ' .. pv.label)
        confirm(r.after_offensive == true, 'OffensiveMode stays true in skirmish attack: ' .. pv.label)
        confirm(r.after_debug == pv.val, 'DebugOffensiveOn restored to exact ' .. pv.label)

        local re = run_tgwai_init_guard_probe({
            is_campaign = false,
            offensive_mode = true,
            prev_debug = pv.val,
            throw_err = true,
        })
        confirm(not re.ok and re.calls == 1, 'skirmish attack error propagates after single orig call')
        confirm(re.seen_debug == true, 'error path set DebugOffensiveOn=true during orig: ' .. pv.label)
        confirm(re.after_debug == pv.val, 'error path restores exact DebugOffensiveOn: ' .. pv.label)
    end

    -- Campaign, DEFEND, DefaultData, Historical, Tutorial, and Inactive Takeover are untouched.
    local unchanged_cases = {
        { label = 'campaign', is_campaign = true, offensive_mode = true, prev_debug = false },
        { label = 'defend_false', is_campaign = false, offensive_mode = false, prev_debug = false },
        { label = 'defend_nil', is_campaign = false, offensive_mode = nil, prev_debug = nil },
        {
            label = 'default_data',
            is_campaign = false,
            offensive_mode = true,
            disable_attack = true,
            prev_debug = false,
        },
        {
            label = 'historical',
            is_campaign = false,
            is_normal = false,
            offensive_mode = true,
            prev_debug = false,
        },
        {
            label = 'tutorial',
            is_campaign = false,
            is_tutorial = true,
            offensive_mode = true,
            prev_debug = false,
        },
        { label = 'inactive', is_campaign = false, enabled = false, offensive_mode = true, prev_debug = false },
    }
    for i = 1, #unchanged_cases do
        local uc = unchanged_cases[i]
        local r = run_tgwai_init_guard_probe(uc)
        confirm(r.ok and r.calls == 1, 'unchanged case calls orig once: ' .. uc.label)
        confirm(r.seen_debug == uc.prev_debug, 'DebugOffensiveOn untouched inside orig: ' .. uc.label)
        confirm(r.after_debug == uc.prev_debug, 'DebugOffensiveOn untouched after orig: ' .. uc.label)
    end
end

local function make_lgd_probe_env(is_campaign)
    local env = make_stock_env(true, false)
    env.PGGame.Get_Is_Campaign = function()
        return is_campaign == true
    end
    local live_gd = env.AIData
    local lgd_calls = 0
    local next_gd = nil
    local throw_lgd = false
    env.rpc_table.LoadGameplayData = function(_)
        lgd_calls = lgd_calls + 1
        if throw_lgd then
            error('lgd_boom')
        end
        if next_gd ~= nil then
            live_gd = next_gd
        end
        return 'lgd_ok'
    end
    local slot = {}
    slot.inst = Takeover.new(env, {
        enabled = true,
        wrappers = make_entry_wrappers(slot),
        get_aidata = function()
            return live_gd
        end,
    })
    return {
        env = env,
        slot = slot,
        get_calls = function()
            return lgd_calls
        end,
        set_next = function(gd, err_flag)
            next_gd = gd
            throw_lgd = err_flag == true
        end,
    }
end

local function test_takeover_load_gameplay_data_skirmish_guard()
    -- Real live path: TGWAI is local so LoadGameplayData sets DebugOffensiveOn=true for
    -- Skirmish ATTACK and PreBattleManager:Init (or rollback / next LoadGameplayData) restores
    -- exact prior nil / false / true.
    for i = 1, #DEBUG_OFF_PRIOR_VALS do
        local pv = DEBUG_OFF_PRIOR_VALS[i]
        local p = make_lgd_probe_env(false)
        local fresh = { IsNotHistorical = true, OffensiveMode = true, DebugOffensiveOn = pv.val }
        p.set_next(fresh, false)
        confirm(p.env.rpc_table.LoadGameplayData('AI.data.ATTACK_ALLIES') == 'lgd_ok')
        confirm(p.get_calls() == 1, 'LoadGameplayData orig called once: ' .. pv.label)
        confirm(fresh.DebugOffensiveOn == true, 'DebugOffensiveOn armed after LoadGameplayData: ' .. pv.label)
        -- PreBattleManager:Init fires right after InitializeReinforcementsData and restores exact prior.
        p.env.PreBattleManager:Init(fresh)
        confirm(fresh.DebugOffensiveOn == pv.val, 'PreBattleManager:Init restores exact ' .. pv.label)

        -- Rollback before PreBattleManager:Init also restores exact prior value.
        local fresh2 = { IsNotHistorical = true, OffensiveMode = true, DebugOffensiveOn = pv.val }
        p.set_next(fresh2, false)
        p.env.rpc_table.LoadGameplayData('AI.data.ATTACK_ALLIES')
        confirm(fresh2.DebugOffensiveOn == true)
        Takeover.rollback(p.slot.inst, 'test_rb', 'prebattle')
        confirm(fresh2.DebugOffensiveOn == pv.val, 'rollback restores exact ' .. pv.label)
    end

    -- Second LoadGameplayData throwing an error still restores prior table's DebugOffensiveOn.
    local pe = make_lgd_probe_env(false)
    local gd1 = { IsNotHistorical = true, OffensiveMode = true, DebugOffensiveOn = false }
    pe.set_next(gd1, false)
    pe.env.rpc_table.LoadGameplayData('AI.data.ATTACK_ALLIES')
    confirm(gd1.DebugOffensiveOn == true)
    pe.set_next(nil, true)
    local ok_e = pcall(pe.env.rpc_table.LoadGameplayData, 'AI.data.BROKEN')
    confirm(not ok_e and pe.get_calls() == 2 and gd1.DebugOffensiveOn == false, 'error restores prior guard')

    -- Campaign, DEFEND, and DefaultData leave DebugOffensiveOn completely untouched.
    local pc = make_lgd_probe_env(true)
    local camp_gd = { IsNotHistorical = true, OffensiveMode = true, DebugOffensiveOn = false }
    pc.set_next(camp_gd, false)
    pc.env.rpc_table.LoadGameplayData('AI.data.ATTACK_ALLIES')
    confirm(pc.get_calls() == 1 and camp_gd.DebugOffensiveOn == false, 'campaign untouched')

    local pd = make_lgd_probe_env(false)
    local def_gd = { IsNotHistorical = true, OffensiveMode = false, DebugOffensiveOn = false }
    pd.set_next(def_gd, false)
    pd.env.rpc_table.LoadGameplayData('AI.data.DEFEND')
    confirm(pd.get_calls() == 1 and def_gd.DebugOffensiveOn == false, 'defend untouched')

    local pdef = make_lgd_probe_env(false)
    local dflt_gd =
        { IsNotHistorical = true, OffensiveMode = true, DisableAttack = true, DebugOffensiveOn = false }
    pdef.set_next(dflt_gd, false)
    pdef.env.rpc_table.LoadGameplayData('AI.data.DefaultData')
    confirm(pdef.get_calls() == 1 and dflt_gd.DebugOffensiveOn == false, 'DefaultData untouched')
end

local function clone_data_with_feature(key, val)
    local d = {}
    for k, v in pairs(Data) do
        d[k] = v
    end
    d.FEATURES = {}
    for k, v in pairs(Data.FEATURES) do
        d.FEATURES[k] = v
    end
    if key == 'ALL_OFF' then
        for k in pairs(d.FEATURES) do
            d.FEATURES[k] = false
        end
    elseif key ~= nil then
        d.FEATURES[key] = val
    end
    return d
end

local function make_integration_snap(live_supply_box, extra_cos)
    local cos = {
        { id = 101, x = 0, y = 2000, hp = 1.0, occupied_trench_id = 10 },
        { id = 102, x = 0, y = 2000, hp = 1.0, occupied_trench_id = 10 },
        { id = 103, x = 0, y = 2000, hp = 1.0, occupied_trench_id = 10 },
        { id = 104, x = 0, y = 2000, hp = 1.0, occupied_trench_id = 10 },
    }
    for i = 5, (extra_cos or 4) do
        cos[i] = { id = 100 + i, x = 0, y = 2000, hp = 1.0, occupied_trench_id = 10 }
    end
    return {
        supply = live_supply_box.v,
        corps_stock = 10,
        desired_companies = 16,
        own_hq = { x = 0, y = -8000 },
        own_flags = { { id = 1, x = 0, y = -3000 } },
        enemy_flags = { { id = 2, x = 0, y = 3000 }, { id = 3, x = 4000, y = 3000 } },
        own_trenches = {
            {
                id = 10,
                x = 0,
                y = 2000,
                facing = 90,
                tier = 1,
                is_comm = false,
                is_front = true,
                free_slots = 2,
            },
        },
        enemy_trenches = {
            { id = 20, x = 0, y = 3000, facing = 270, tier = 1, is_comm = false },
        },
        all_trenches = {
            { id = 10, x = 0, y = 2000, facing = 90, tier = 1, is_comm = false },
            { id = 20, x = 0, y = 3000, facing = 270, tier = 1, is_comm = false },
        },
        own_companies = cos,
        raw_enemies = {
            { id = 501, x = 0, y = 3000, hp = 1.0, kind = 'company' },
            { id = 502, x = 50, y = 3000, hp = 1.0, kind = 'company' },
            { id = 503, x = -50, y = 3000, hp = 1.0, kind = 'company' },
        },
        lost_targets = {},
        own_flags_held = 1,
        enemy_flags_held = 1,
        trench_intact = true,
    }
end

local function test_together_f4_f5_f6_f7_f9_integration()
    local Defence = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Defence.lua', sandbox())
    local Attack = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Attack.lua', sandbox())
    local FireSupport = load(mod_lua .. 'AI/Commander/V2_BattleCmd_FireSupport.lua', sandbox())
    local FireSafety = load(mod_lua .. 'AI/Commander/V2_BattleCmd_FireSafety.lua', sandbox())
    local AirBalloon = load(mod_lua .. 'AI/Commander/V2_BattleCmd_AirBalloon.lua', sandbox())
    local SupportData = load(mod_lua .. 'AI/Commander/V2_BattleCmd_SupportData.lua', sandbox())
    local scfg = SupportData.build_config(Data)
    local noop = function() end

    -- F4: Shared Supply accounting across fire support + reinforcements keeps >= 90 reserve on both roles.
    local roles = { { 'defend', Defence.step_defence }, { 'attack', Attack.step_attack } }
    for i = 1, #roles do
        local box = { v = 180 }
        local snap = make_integration_snap(box, 4)
        local cmd = Shell.new(Data, Core, {
            side = roles[i][1],
            role = roles[i][1],
            step_plugin = roles[i][2],
            snapshot_fn = function()
                snap.supply = box.v
                return snap
            end,
            vision_fn = function()
                return false
            end,
            issue_order = function()
                return true
            end,
            run_fire_support = function()
                box.v = box.v - 80
                return 1, { arty_fired = true, lift_fired = false, spent_supply = 80 }
            end,
            issue_reinforce = function(n_call)
                box.v = box.v - (n_call * 30)
                return true
            end,
        })
        cmd.on_tick({ now = 10, log = noop, note_valid_order = noop }, 1.0, false)
        confirm(box.v >= 90, 'F4 ' .. roles[i][1] .. ': fire + reinf never double-spend below 90 floor')
    end

    -- F5b: Core.fire_pop_best enforces HE FF guard on counter_mg, wire_breach, anti_tank, counter_battery.
    local desk = Core.new_fire_desk(Data)
    local near_f = { { id = 101, x = 100, y = 100, valid = true } }
    Core.fire_request(desk, { kind = 'counter_mg', x = 200, y = 200, reason = 'mg' })
    Core.fire_request(desk, { kind = 'wire_breach', x = 220, y = 220, reason = 'wire' })
    Core.fire_request(desk, { kind = 'anti_tank', x = 240, y = 240, reason = 'at' })
    Core.fire_request(desk, { kind = 'counter_battery', x = 250, y = 250, reason = 'cb' })
    confirm(Core.fire_pop_best(desk, near_f, { supply = 500 }) == nil, 'F5b: HE FF guard blocks unsafe kinds')

    -- F5a: Attack holds STAGE_AND_PREP instead of marching into own active 60s gas cloud.
    local gas_snap = make_integration_snap({ v = 500 }, 4)
    gas_snap.corps_stock = 0
    local gas_cmd = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        own_techs = { TECH_MECH_GasShells = true },
        support = { cfg = scfg, fire_support = FireSupport, safety = FireSafety, air = AirBalloon },
        step_plugin = Attack.step_attack,
        snapshot_fn = function()
            return gas_snap
        end,
        vision_fn = function()
            return false
        end,
        issue_order = function()
            return true
        end,
    })
    FireSupport.commit_results(gas_cmd.support_state, 10.0, {
        {
            kind = 'artillery_fire',
            gun_id = 'H1',
            weapon = 'gas',
            x = 0,
            y = 3000,
            request_kind = 'gas_cluster',
        },
    }, { { ok = true } }, scfg, Core)
    gas_cmd.on_tick({ now = 11.0, log = noop, note_valid_order = noop }, 1.0, false)
    local r_gas = gas_cmd.on_tick({ now = 12.0, log = noop, note_valid_order = noop }, 1.0, false)
    confirm(r_gas.phase ~= 'ASSAULT', 'F5a: Attack waits instead of launching into own active gas cloud')

    -- F6: Autonomous counter_battery (assault_arty_fired=false) must NOT lock out assault fire for 22s.
    local cb_snap = make_integration_snap({ v = 600 }, 4)
    cb_snap.corps_stock = 0
    cb_snap.enemy_weapons = { { id = 90, x = 100, y = 3000, is_mg = true } }
    local call_n, q_t2 = 0, 0
    local cb_cmd = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        own_techs = { TECH_MECH_OrdersSmokeRounds = true },
        step_plugin = Attack.step_attack,
        snapshot_fn = function()
            return cb_snap
        end,
        vision_fn = function()
            return false
        end,
        issue_order = function()
            return true
        end,
        run_fire_support = function(c)
            call_n = call_n + 1
            if call_n == 1 then
                return 1, { arty_fired = true, assault_arty_fired = false, lift_fired = false }
            end
            q_t2 = #c.fire_desk.requests
            return 0, { arty_fired = false, assault_arty_fired = false, lift_fired = false }
        end,
    })
    cb_cmd.on_tick({ now = 10.0, log = noop, note_valid_order = noop }, 1.0, false)
    cb_cmd.on_tick({ now = 12.0, log = noop, note_valid_order = noop }, 1.0, false)
    confirm(q_t2 > 0, 'F6: autonomous counter_battery does not lock out Attack assault fire requests')

    -- F7a: Captured-flag garrisoning respects 8s OWNER_LOCK_S and does not hijack an assault unit.
    local lock_snap = make_integration_snap({ v = 500 }, 4)
    lock_snap.corps_stock = 0
    lock_snap.own_flags = { { id = 1, x = 0, y = -1500 } }
    lock_snap.own_trenches = {
        { id = 10, x = 0, y = 0, facing = 90, tier = 1, is_comm = false, is_front = true, free_slots = 2 },
        { id = 11, x = 0, y = -1500, facing = 90, tier = 1, is_comm = false, is_front = false, free_slots = 2 },
    }
    lock_snap.all_trenches = {
        { id = 10, x = 0, y = 0, facing = 90, tier = 1, is_comm = false },
        { id = 11, x = 0, y = -1500, facing = 90, tier = 1, is_comm = false, free_slots = 2 },
        { id = 20, x = 0, y = 3000, facing = 270, tier = 1, is_comm = false },
    }
    lock_snap.own_companies[1] = { id = 101, x = 0, y = 0, hp = 1.0, occupied_trench_id = 10 }
    lock_snap.own_companies[2] = { id = 102, x = 100, y = -100, hp = 1.0, occupied_trench_id = 10 }
    lock_snap.own_companies[3] = { id = 103, x = 150, y = -100, hp = 1.0, occupied_trench_id = 10 }
    local lock_cmd = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        step_plugin = Attack.step_attack,
        snapshot_fn = function()
            return lock_snap
        end,
        vision_fn = function()
            return false
        end,
        issue_order = function()
            return true
        end,
    })
    lock_cmd.attack = {
        phase = 'ASSAULT',
        phase_since_t = 9.0,
        assault_since_t = 9.0,
        axis_id = 2,
        axis_x = 0,
        axis_y = 3000,
        axis_kind = 'CONTROL_POINT',
        initial_enemy_flags = 2,
        initial_enemy_flag_ids = { [1] = true, [2] = true },
        captured_flags = 1,
        axis_losses = 0,
        failed_axes = {},
    }
    Core.reg_transfer(lock_cmd.registry, 101, 'atk', 'assault', 'ASSAULT', 10.0, 'committed_assault', true, 20)
    lock_cmd.on_tick({ now = 11.0, log = noop, note_valid_order = noop }, 1.0, false)
    local own_after = Core.reg_owner(lock_cmd.registry, 101)
    local own_102 = Core.reg_owner(lock_cmd.registry, 102)
    confirm(own_after and own_after.group_id ~= 'hold_cap', 'F7a: hold_cap respects 8s OWNER_LOCK_S')
    confirm(
        own_102 and own_102.group_id == 'hold_cap',
        'F7a: locked assault unit does not consume hold_cap slot from unlocked unit 102'
    )

    -- F5a weapon timing: short airburst (8.5s) does NOT stall launch at arrival t=25s, whereas heavy (23s) does.
    local air_snap = make_integration_snap({ v = 500 }, 4)
    air_snap.corps_stock = 0
    local air_cmd = Shell.new(Data, Core, {
        side = 'atk',
        role = 'attack',
        support = { cfg = scfg, fire_support = FireSupport, safety = FireSafety, air = AirBalloon },
        step_plugin = Attack.step_attack,
        snapshot_fn = function()
            return air_snap
        end,
        vision_fn = function()
            return false
        end,
        issue_order = function()
            return true
        end,
    })
    FireSupport.commit_results(air_cmd.support_state, 10.0, {
        {
            kind = 'artillery_fire',
            gun_id = 'L1',
            weapon = 'airburst',
            x = 0,
            y = 3000,
            request_kind = 'anti_clump',
        },
    }, { { ok = true } }, scfg, Core)
    air_cmd.on_tick({ now = 19.0, log = noop, note_valid_order = noop }, 1.0, false)
    local r_air = air_cmd.on_tick({ now = 20.0, log = noop, note_valid_order = noop }, 1.0, false)
    confirm(r_air.phase == 'ASSAULT', 'F5a: elapsed 8.5s airburst does not falsely stall assault at t=20s')

    -- F9: Save/Load preserves reg_owners, order_failures, and Attack prev_live_inf (and clears stale failures).
    lock_cmd.order_failures = { [101] = { counts = {}, blocked = { [99] = 120.0 }, api_fail = {} } }
    lock_cmd.attack.prev_live_inf = 8
    local saved_cmd = lock_cmd.export_state()
    local saved_atk = Attack.export_state(lock_cmd)
    local hydrated = Shell.new(Data, Core, { side = 'atk', role = 'attack' })
    hydrated.hydrate_state(saved_cmd)
    Attack.hydrate_state(hydrated, saved_atk)
    local h_own = Core.reg_owner(hydrated.registry, 101)
    confirm(h_own ~= nil and h_own.group_id == 'assault', 'F9: Save/Load preserves UnitRegistry owners')
    confirm(
        hydrated.order_failures and hydrated.order_failures[101].blocked[99] == 120.0,
        'F9: Save/Load preserves Defence order_failures blacklist'
    )
    confirm(hydrated.attack.prev_live_inf == 8, 'F9: Save/Load preserves Attack prev_live_inf')
    saved_cmd.order_failures = nil
    hydrated.hydrate_state(saved_cmd)
    confirm(hydrated.order_failures == nil, 'F9: hydrate with nil order_failures clears stale failures')
end

local function test_shared_features_contract_and_isolation()
    local Attack = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Attack.lua', sandbox())
    local Siting = load(mod_lua .. 'AI/Commander/V2_BattleCmd_Siting.lua', sandbox())
    local SupportData = load(mod_lua .. 'AI/Commander/V2_BattleCmd_SupportData.lua', sandbox())
    local Prebattle = load(mod_lua .. 'AI/Commander/V2_BattleCmd_PrebattleSupport.lua', sandbox())
    local noop = function() end

    -- Shared switch contract (Battle 22417 + Prep 22386): missing/nil = true, explicit false = false.
    confirm(Core.feature_enabled(nil, 'gap1_combat_orders') == true, 'absent data = enabled')
    confirm(Core.feature_enabled({}, 'gap1_combat_orders') == true, 'absent FEATURES = enabled')
    confirm(Core.feature_enabled(Data, 'unknown_future_key') == true, 'missing key = enabled')
    confirm(Core.feature_enabled(Data, nil) == true, 'nil key = enabled')
    confirm(Core.feature_enabled(Data, 'undermining') == false, 'explicit false in Data.FEATURES = disabled')
    confirm(
        Core.feature_enabled(Data, 'gap1_combat_orders', { gap1_combat_orders = false }) == false,
        'explicit false override disables single feature'
    )
    local meta = Core.describe_features(Data, { gap1_combat_orders = false })
    confirm(
        #meta.names >= 9
            and meta.defaults.gap1_combat_orders == true
            and meta.effective.gap1_combat_orders == false,
        'Prep 22386: describe_features exposes stable names, defaults, and effective values'
    )

    local function make_switch_cmd(key, snap, issue_fn, fire_fn)
        return Shell.new(clone_data_with_feature(key, false), Core, {
            side = 'atk',
            role = 'attack',
            step_plugin = Attack.step_attack,
            snapshot_fn = function()
                return snap
            end,
            vision_fn = function()
                return true, false, false
            end,
            issue_order = issue_fn or function()
                return true
            end,
            run_fire_support = fire_fn,
        })
    end

    -- 1. attack_orders = false emits 0 company orders without crashing.
    local snap = make_integration_snap({ v = 600 }, 14)
    snap.corps_stock = 0
    local n_ord = 0
    local c1 = make_switch_cmd('attack_orders', snap, function()
        n_ord = n_ord + 1
        return true
    end)
    c1.on_tick({ now = 10, log = noop, note_valid_order = noop }, 1.0, false)
    confirm(n_ord == 0, 'F10: attack_orders=false emits 0 company orders')

    -- 2. support_producers = false queues 0 gas_cluster/anti_clump/trench_harass requests.
    local prod = {}
    local c2 = make_switch_cmd('support_producers', snap, nil, function(c)
        for i = 1, #c.fire_desk.requests do
            prod[c.fire_desk.requests[i].kind] = true
        end
        return 0, { arty_fired = false, lift_fired = false }
    end)
    c2.on_tick({ now = 10, log = noop, note_valid_order = noop }, 1.0, false)
    confirm(
        not prod.gas_cluster and not prod.anti_clump and not prod.trench_harass,
        'F10: support_producers=false suppresses cluster and trench_harass producers'
    )

    -- 3. prebattle_siting = false returns empty plan cleanly (leaving digging_planner to lattice toggle).
    local d_np = clone_data_with_feature('prebattle_siting', false)
    local prof = Core.build_capability_profile(d_np, {}, nil, 'Normal')
    local plan_off = Siting.plan_prebattle(d_np, Core, prof, 'defend', 800, {
        trenches = { { id = 1, x = 0, y = -2000, facing = 90 } },
    }, { front_targets = { { x = 0, y = 0 } } })
    confirm(
        #plan_off.trenches == 0 and plan_off.total_spent == 0,
        'F10: prebattle_siting=false returns empty plan'
    )

    -- 4. prebattle_support = false disables pre-battle bombardment/balloon/AA/batteries cleanly.
    local cfg_npb = SupportData.build_config(clone_data_with_feature('prebattle_support', false))
    local pb_off = Prebattle.plan_prebattle({
        supply = 2000,
        is_offense = true,
        siege_count = 2,
        balloon_allowed = true,
        techs = { TECH_MECH_AdvArtillery_1 = true, TECH_AIRSUP_InterrupterGear = true },
        revealed_enemy_works = {
            { id = 1, kind = 'trench', x = 0, y = 3000 },
            { id = 2, kind = 'trench', x = 400, y = 3000 },
            { id = 3, kind = 'trench', x = 800, y = 3000 },
            { id = 4, kind = 'trench', x = 1200, y = 3000 },
        },
        battery_sites = { { id = 'g1', x = 0, y = -6000 } },
        batteries_to_place = 2,
    }, cfg_npb, Core)
    confirm(
        pb_off.bombardment.days == 0 and not pb_off.buy_balloon and #pb_off.battery_sites == 0,
        'F10: prebattle_support=false disables pre-battle support plan'
    )

    -- 5. attack_groups = false skips feint group while keeping main axis phase machine alive.
    local c_ng = make_switch_cmd('attack_groups', snap)
    c_ng.on_tick({ now = 10, log = noop, note_valid_order = noop }, 1.0, false)
    local has_feint = false
    for _, rec in pairs(c_ng.registry.owners) do
        if rec.group_id == 'feint' then
            has_feint = true
        end
    end
    confirm(not has_feint, 'F10: attack_groups=false skips secondary feint group')

    -- 6. undermining = false refuses undermining cleanly.
    local cfg_nu = SupportData.build_config(clone_data_with_feature('undermining', false))
    local und = Prebattle.plan_undermine({
        supply = 1200,
        is_offense = true,
        techs = { TECH_TWAR_DeathFromBelow = true },
        revealed_enemy_works = { { id = 1, kind = 'trench', x = 0, y = 3000 } },
    }, cfg_nu, Core)
    confirm(und.place ~= true, 'F10: undermining=false keeps undermining off')

    -- 7. ALL_OFF runs cleanly with 0 orders and 0 errors.
    local c_all = make_switch_cmd('ALL_OFF', snap)
    local r_all = c_all.on_tick({ now = 10, log = noop, note_valid_order = noop }, 1.0, false)
    confirm(r_all.issued == 0, 'F10: ALL_OFF issues 0 orders without error')
end

local function test_emergency_five_duties_fog_ff_and_fault_isolation()
    -- 1. All 5 duties under strict fair-sight, friendly-fire clearance, and fair Supply.
    local st = Emergency.new_state()
    Emergency.activate(st, 10.0, 'unit_test', 'on_tick')
    local api, rec = make_emergency_api(4000, 800)
    local r = Emergency.step(st, 'defend', make_emergency_snap('defend'), api, 10.0)
    confirm(r.action == 'EMERGENCY_ACTIVE' and r.active_parts == 5, 'all 5 emergency parts active')
    confirm(r.visible_enemy_count == 1, 'fog filter exposes only visible enemy 901 (hides 902)')
    confirm(#rec.fires == 1 and rec.fires[1].target_id == 901, 'shoots visible safe enemy 901')
    confirm(#rec.buys == 1 and rec.buys[1].n == 1, 'buys 1 infantry when stock>0 and supply>=160')
    confirm(has_em_order(rec.orders, 'enter_trench', 101), 'man_trenches enters non-comm trench 101')
    confirm(has_em_order(rec.orders, 'attack_move', 52), 'hold_flags moves infantry to contested flag 52')

    -- Friendly-fire guard blocks shelling within 1450u of friendly company 3.
    local snap_ff = make_emergency_snap('defend')
    snap_ff.raw_enemies = { { id = 905, x = 0, y = 2400, hp = 1.0 } }
    local api_ff, rec_ff = make_emergency_api(0, 2400)
    Emergency.step(Emergency.new_state(), 'defend', snap_ff, api_ff, 20.0)
    confirm(#rec_ff.fires == 0, 'friendly-fire guard blocks shelling near own company')

    -- Low supply blocks reinforce; nil vision_fn sees 0 enemies.
    local snap_fair = make_emergency_snap('defend')
    snap_fair.supply = 80
    local api_fair, rec_fair = make_emergency_api(4000, 800)
    api_fair.vision_fn = nil
    local rf = Emergency.step(Emergency.new_state(), 'defend', snap_fair, api_fair, 20.0)
    confirm(rf.visible_enemy_count == 0 and #rec_fair.fires == 0, 'nil vision_fn fails closed')
    confirm(#rec_fair.buys == 0, 'supply < 160 blocks reinforce')

    -- Attack role keeps advancing toward enemy flag 61.
    local snap_atk = make_emergency_snap('attack')
    snap_atk.own_trenches = {}
    snap_atk.own_flags = {}
    local api_atk, rec_atk = make_emergency_api(4000, 800)
    Emergency.step(Emergency.new_state(), 'attack', snap_atk, api_atk, 30.0)
    confirm(has_em_order(rec_atk.orders, 'attack_move', 61), 'advance_attack pushes toward enemy flag 61')

    -- 2. Break EACH of the 5 parts on purpose: only the broken part disables itself.
    for i = 1, #Emergency.PARTS do
        local broken = Emergency.PARTS[i]
        local pst = Emergency.new_state()
        local papi, prec = make_emergency_api(4000, 800)
        local ov = {}
        ov[broken] = function()
            error('forced_fault_' .. broken)
        end
        local pr = Emergency.step(pst, 'attack', make_emergency_snap('attack'), papi, 50.0, ov)
        confirm(
            pst.disabled_parts[broken] == true and pr.active_parts == 4 and pr.issued > 0,
            'breaking ' .. broken .. ' disables only itself while 4 parts keep acting'
        )
        confirm(#prec.logs >= 1, 'part shutdown logged for ' .. broken)
    end
end

local function test_takeover_emergency_saveload_offswitch_and_last_resort()
    local env, counts = make_stock_env(true, false, nil)
    local orig = Takeover.capture_originals(env)
    local slot = {}
    local em_state = Emergency.new_state()
    local snap = make_emergency_snap('defend')
    local api, rec = make_emergency_api(4000, 800)
    local all_broken, handoffs = false, 0
    local function em_tick(now_s)
        local ov = nil
        if all_broken then
            ov = {}
            for i = 1, #Emergency.PARTS do
                ov[Emergency.PARTS[i]] = function()
                    error('total_em_fail')
                end
            end
        end
        return Emergency.step(em_state, 'defend', snap, api, now_s, ov)
    end
    local tk = Takeover.new(env, {
        enabled = true,
        wrappers = make_entry_wrappers(slot),
        originals = orig,
        emergency_enabled = true,
        on_emergency_enter = function(reason, stage)
            Emergency.activate(em_state, 10.0, reason, stage)
        end,
        emergency_tick = em_tick,
        on_handoff = function()
            handoffs = handoffs + 1
        end,
        on_bind = function(inst)
            slot.inst = inst
        end,
        commander = {
            on_tick = function()
                error('main_commander_crash')
            end,
        },
    })
    confirm(Takeover.tick(tk, 10.0, 1.0) == true, 'Takeover enters Emergency Mode on main crash')
    confirm(Takeover.is_emergency(tk) and not tk.state.rolled_back and handoffs == 0)
    env.DefenseManager.SendDefenders()
    confirm(counts.stock_calls == 0, 'stock AI stays silenced while Emergency Mode runs')
    confirm(#rec.orders > 0 and #rec.fires == 1, 'Emergency Mode actively commands on crash tick')

    -- Save/Load roundtrip preserves Emergency Mode and disabled parts.
    em_state.disabled_parts.buy_infantry = true
    local restored_em = Emergency.hydrate_state(Emergency.export_state(em_state))
    confirm(restored_em.active == true and restored_em.disabled_parts.buy_infantry == true)
    local env2 = make_stock_env(true, false, nil)
    local slot2 = {}
    local tk2 = Takeover.new(env2, {
        enabled = false,
        wrappers = make_entry_wrappers(slot2),
        originals = Takeover.capture_originals(env2),
        emergency_enabled = true,
        emergency_tick = em_tick,
        on_bind = function(inst)
            slot2.inst = inst
        end,
    })
    Takeover.hydrate_state(tk2, Takeover.export_state(tk))
    confirm(Takeover.is_emergency(tk2) == true, 'Takeover SaveLoad restores emergency_mode=true')

    -- Even if all 5 emergency parts fail, NEVER hand back to stock AI: log loudly and keep stock suppressed!
    all_broken = true
    confirm(Takeover.tick(tk, 25.0, 1.0) == true and not tk.state.rolled_back and Takeover.is_emergency(tk))
    confirm(handoffs == 0, 'zero stock handoffs even when all 5 emergency parts fail')
    env.DefenseManager.SendDefenders()
    confirm(counts.stock_calls == 0, 'stock AI stays permanently suppressed even if all emergency parts fail')

    -- Even with emergency_enabled=false, normal battles stay in Emergency Mode (never stock handback).
    local env3, counts3 = make_stock_env(true, false, nil)
    local slot3 = {}
    local h3 = 0
    local tk3 = Takeover.new(env3, {
        enabled = true,
        wrappers = make_entry_wrappers(slot3),
        originals = Takeover.capture_originals(env3),
        emergency_enabled = false,
        emergency_tick = em_tick,
        on_handoff = function()
            h3 = h3 + 1
        end,
        on_bind = function(inst)
            slot3.inst = inst
        end,
        commander = {
            on_tick = function()
                error('baseline_crash')
            end,
        },
    })
    confirm(Takeover.tick(tk3, 10.0, 1.0) == true and not tk3.state.rolled_back and h3 == 0)
    env3.DefenseManager.SendDefenders()
    confirm(counts3.stock_calls == 0, 'no normal battle hands back to stock AI')
end

test_takeover_silence_historical_tutorial_and_restore()
test_error_prebattle_deploy_watchdog_and_overrun_fallback()
test_watchdog_overrun_throttle_and_missing_wrappers()
test_overrun_throttle_and_missing_wrappers()
test_saveload_hydrate_sync_and_exact_rng_continuation()
test_rpc_and_voluntary_fallback_no_stock()
test_takeover_f02_f03_f10_f11_guards()
test_takeover_f3_event_offense_ability_silence()
test_takeover_pgs_order_leak_counter_and_status()
test_takeover_rollback_replays_suppressed_managers_and_rehooks()
test_takeover_skirmish_offensive_init_guard()
test_takeover_load_gameplay_data_skirmish_guard()
test_fog_field_registry_rng_traits_and_desks()
test_rng_traits_and_desks()
test_shell_fire_desk_error_isolation()
test_together_f4_f5_f6_f7_f9_integration()
test_shared_features_contract_and_isolation()
test_emergency_five_duties_fog_ff_and_fault_isolation()
test_takeover_emergency_saveload_offswitch_and_last_resort()
print('test_battlecmd_shell: OK')
