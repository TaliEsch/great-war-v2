-- Thin additive tactical AI entrypoint wrapping unmodified stock `AI.TGWAI`.
-- Zero forked stock files, zero `PGServer` mutations; routes persona selection and
-- yield-ground defence decisions through `V2/Core.lua` and `V2/Store.lua` validated
-- plain-data slots in a fresh tactical VM.

local ok_stock, stock_res = pcall(function()
    return require('AI.TGWAI')
end)
local stock_ok = ok_stock
    and (stock_res == nil or stock_res == true)
    and type(InitializeAI) == 'function'
    and type(LoadGameplayData) == 'function'

local Core, Store, Util, CommanderData, Commander, Fortify, Defense
local deps_ok = stock_ok
local function load_dep(loader)
    if not deps_ok then
        return nil
    end
    local ok, mod = pcall(loader)
    deps_ok = ok and type(mod) == 'table'
    if deps_ok then
        return mod
    end
    return nil
end

Core = load_dep(function()
    return require('V2.Core')
end)
Store = load_dep(function()
    return require('V2.Store')
end)
Util = load_dep(function()
    return require('V2.Util')
end)
CommanderData = load_dep(function()
    return require('V2.Mechanics.enemy_commanderData')
end)
Commander = load_dep(function()
    return require('V2.Mechanics.enemy_commander')
end)
Fortify = load_dep(function()
    return require('AI.V2_Strategies.V2_AI_Fortify')
end)
Defense = load_dep(function()
    return require('AI.V2_Strategies.V2_AI_Defense')
end)
if deps_ok and Commander and not Commander.valid_personas(CommanderData) then
    deps_ok = false
end

local HOST = {
    stock_ok = stock_ok,
    deps_ok = deps_ok,
    disabled = not deps_ok,
    CommanderData = CommanderData,
    Commander = Commander,
    Fortify = Fortify,
    Defense = Defense,
    witness = nil,
    mode = 'pending',
    free_vision = false,
    fog_honest = true,
    tick_timer = nil,
    company_hp = nil,
    company_peak_hp = nil,
    company_sector = nil,
    bleeding_elsewhere = 0,
    root = nil,
    runtime = nil,
    orig_load_gameplay_data = nil,
    orig_purchase_trenches = nil,
    orig_supplement = nil,
    orig_offense_init = nil,
    orig_scout_check = nil,
    orig_allocate_defenses = nil,
    orig_allocate_trenches = nil,
    orig_launch_air = nil,
}

-- Skip first 2 live ticks (4 s) so initial deployment/spawn HP jitter settles before tracking losses.
local SETTLE_TICKS = 2

local function build_runtime_cfg(base, overrides)
    if type(overrides) ~= 'table' or not Util then
        return base
    end
    local copy = Util.copy(base)
    if type(overrides.stop_feed_pressure) == 'number' then
        copy.stop_feed_pressure = overrides.stop_feed_pressure
    end
    if type(overrides.withdraw_pressure) == 'number' then
        copy.withdraw_pressure = overrides.withdraw_pressure
    end
    for _, spec in pairs(copy.personas) do
        if type(overrides.retake_delay_s) == 'number' then
            spec.retake_delay_s = overrides.retake_delay_s
        end
        if type(overrides.retake_min_reserves) == 'number' then
            spec.retake_min_reserves = overrides.retake_min_reserves
        end
    end
    return copy
end

local function make_runtime(cfg)
    return {
        config = {
            schema = 3,
            log_prefix = 'V2 ai ',
            enabled = true,
            effects = false,
            receipt = false,
            max_active = 2,
            max_round = 500,
        },
        core = Core,
        store = Store,
        util = Util,
        log = {
            result = function() end,
            candidate = function() end,
            ignored = function() end,
            event = function() end,
        },
        modules = { { rule = Commander, data = cfg } },
    }
end

if deps_ok and Core and Store and Util and Commander and CommanderData then
    HOST.runtime = make_runtime(CommanderData)
    HOST.root = Store.start(HOST.runtime, 0, nil, false)
end

local function slot_data()
    ---@type table?
    local root = HOST.root
    return root and root.slots and root.slots.enemy_commander and root.slots.enemy_commander.data or nil
end

local function notify_witness(method, ...)
    local w = HOST.witness
    if type(w) == 'table' and type(w[method]) == 'function' then
        pcall(w[method], ...)
    end
end

local function battle_count()
    if type(PGServer) == 'table' and type(PGServer.Get_Current_Front_Battle_Count) == 'function' then
        local ok, n = pcall(PGServer.Get_Current_Front_Battle_Count)
        if ok and type(n) == 'number' and n >= 0 then
            return math.floor(n)
        end
    end
    return 0
end

local function select_persona()
    local forced = HOST.witness and HOST.witness.forced_persona or nil
    local cur = slot_data()
    if forced == nil and cur and cur.persona_id ~= nil then
        return HOST.Commander.get_persona(HOST.CommanderData, cur.persona_id)
    end
    HOST.runtime.core.dispatch(HOST.runtime, HOST.root, {
        kind = 'ai_select',
        round = 0,
        payload = { seed = 1916 + battle_count() * 97, forced_persona = forced },
    })
    local st = slot_data()
    return HOST.Commander.get_persona(HOST.CommanderData, st and st.persona_id)
end

local function build_ctx()
    return {
        game = PGGame,
        server = PGServer,
        misc = Misc,
        data = AIData,
        spawn_attempted = false,
    }
end

local function is_live_battle()
    if type(AIData) == 'table' and AIData.GamePhase == 'GAME_PHASE_TACTICAL_BATTLE' then
        return true
    end
    return type(DefenseManager) == 'table' and DefenseManager.GamePhaseStarted == true
end

local function update_peak_hp(hp_map)
    if type(HOST.company_peak_hp) ~= 'table' then
        HOST.company_peak_hp = {}
    end
    if type(hp_map) ~= 'table' then
        return HOST.company_peak_hp
    end
    for id, hp in pairs(hp_map) do
        if type(hp) == 'number' and hp > (HOST.company_peak_hp[id] or 0) then
            HOST.company_peak_hp[id] = hp
        end
    end
    return HOST.company_peak_hp
end

local function decay_or_add(prev_val, delta)
    local base = prev_val or 0
    if delta > 0 then
        return base + delta
    end
    local decayed = base * 0.85
    return decayed < 0.01 and 0 or decayed
end

local function compute_combat_losses(st, hp_map, alive_ids, sector_map, next_ticks)
    local peaks = update_peak_hp(hp_map)
    if next_ticks <= SETTLE_TICKS then
        HOST.company_hp = hp_map
        HOST.company_sector = sector_map
        HOST.bleeding_elsewhere = 0
        return 0, 0, {}
    end
    local sec_loss, far_loss, by_sector = HOST.Defense.compute_classified_hp_loss(
        HOST.company_hp,
        hp_map,
        peaks,
        alive_ids,
        HOST.company_sector,
        sector_map
    )
    HOST.company_hp = hp_map
    HOST.company_sector = sector_map
    local losses = decay_or_add(st.losses_per_min, sec_loss)
    local far = decay_or_add(HOST.bleeding_elsewhere, far_loss)
    HOST.bleeding_elsewhere = far
    return losses, far, by_sector
end

local function build_defense_snapshot(ctx, st, target_obj, tx, ty, rear, army_read)
    local reserves = HOST.Defense.read_reserves(ctx.game, ctx.data)
    local supply = HOST.Defense.read_supply(ctx.game, ctx.data)
    local tank_threat, forward_contested, visible_enemies = HOST.Defense.observe_threat(ctx, target_obj, tx, ty)
    local has_can_see = type(ctx.server) == 'table' and type(ctx.server.Can_See_Position) == 'function'
    local bat = HOST.Defense.find_ready_artillery(ctx.game, ctx.data)
    local fwd_id = target_obj ~= nil and PGGame.Get_Object_ID(target_obj) or st.yielded_trench_id
    return {
        losses_per_min = army_read.losses,
        bleeding_elsewhere = army_read.far_losses,
        has_unknown_role = army_read.unknown_role == true,
        tank_threat = tank_threat,
        forward_contested = forward_contested,
        visible_enemies = visible_enemies,
        has_can_see = has_can_see,
        has_prepared_rear = rear ~= nil,
        reserves = reserves,
        field_count = army_read.field_count,
        field_hp = army_read.field_hp,
        supply = supply,
        yielded = st.yielded == true,
        arty_ready = bat ~= nil,
        arty_prep_done = st.arty_prep_done == true,
        live_ticks = army_read.next_ticks,
        elapsed_since_yield = st.yielded and ((army_read.next_ticks - (st.yield_tick or 0)) * 2) or 0,
        fwd_id = fwd_id,
        fwd_x = tx,
        fwd_y = ty,
    }
end

local function stop_defense_timer()
    if
        HOST.tick_timer
        and type(PGGame) == 'table'
        and type(PGGame.Is_Timer_Active) == 'function'
        and PGGame.Is_Timer_Active(HOST.tick_timer)
    then
        PGGame.Stop_Timer(HOST.tick_timer)
    end
    HOST.tick_timer = nil
end

---Restore every wrapped stock callback, stop any active V2 timer, and disable V2 hooks on error.
function V2_BestAI_Rollback()
    HOST.disabled = true
    stop_defense_timer()
    if HOST.orig_load_gameplay_data then
        LoadGameplayData = HOST.orig_load_gameplay_data
    end
    if type(PreBattleManager) == 'table' then
        if HOST.orig_purchase_trenches then
            PreBattleManager.PurchaseTrenches = HOST.orig_purchase_trenches
        end
        if HOST.orig_supplement then
            PreBattleManager.Supplement = HOST.orig_supplement
        end
    end
    if type(OffenseManager) == 'table' then
        if HOST.orig_offense_init then
            OffenseManager.Init = HOST.orig_offense_init
        end
        if HOST.orig_scout_check then
            OffenseManager.ScoutCheck = HOST.orig_scout_check
        end
    end
    if type(DefenseManager) == 'table' then
        if HOST.orig_allocate_defenses then
            DefenseManager.AllocateDefenses = HOST.orig_allocate_defenses
        end
        if HOST.orig_allocate_trenches then
            DefenseManager.AllocateTrenches = HOST.orig_allocate_trenches
        end
    end
    if type(AbilityManager) == 'table' and HOST.orig_launch_air then
        AbilityManager.LaunchAirMission = HOST.orig_launch_air
    end
end

---Return zero to disable stock PreBattleManager free Supply supplements.
---@return integer
function V2_BestAI_NoOpSupplement()
    return 0
end

---Wrap stock LoadGameplayData to zero all 4 free-Supply supplement fields before init.
---@param data_name string
function V2_BestAI_LoadGameplayData(data_name)
    HOST.orig_load_gameplay_data(data_name)
    if HOST.disabled then
        return
    end
    HOST.Fortify.zero_supplements(AIData)
end

---Wrap PreBattleManager:PurchaseTrenches to enforce >= 4 comm trenches without double-charging.
---@param self table
---@param player any
---@param supply number
---@param layout table
---@return number?
function V2_BestAI_PurchaseTrenches(self, player, supply, layout)
    if HOST.disabled then
        local orig_res = HOST.orig_purchase_trenches(self, player, supply, layout)
        return orig_res
    end
    local ok_p, persona = pcall(select_persona)
    if not ok_p or not persona then
        V2_BestAI_Rollback()
        notify_witness('on_fortify_fault', nil, 0, false)
        local fallback_res = HOST.orig_purchase_trenches(self, player, supply, layout)
        return fallback_res
    end
    local target = HOST.Commander.comm_trench_target(HOST.CommanderData, persona)
    local ctx = build_ctx()
    local spent, built =
        HOST.Fortify.run(ctx, self, HOST.orig_purchase_trenches, player, supply, layout, AIData, target)
    if spent == nil then
        V2_BestAI_Rollback()
        notify_witness('on_fortify_fault', persona, built, ctx.spawn_attempted)
        return nil
    end
    notify_witness('on_fortify', persona, AIData, built, target)
    return spent
end

local function arm_defense_timer()
    if
        HOST.tick_timer ~= nil
        or type(PGGame) ~= 'table'
        or type(PGGame.Create_Timer) ~= 'function'
        or type(PGGame.Start_Timer) ~= 'function'
    then
        return
    end
    local handle = PGGame.Create_Timer()
    if handle ~= nil then
        PGGame.Start_Timer(handle, true, 2.0, V2_BestAI_DefenseTick)
        HOST.tick_timer = handle
    end
end

local function activate_mode()
    local persona = select_persona()
    assert(persona ~= nil, 'persona selection failed')
    HOST.Fortify.zero_supplements(AIData)
    HOST.free_vision = false
    HOST.fog_honest = true
    local force_def = HOST.witness and HOST.witness.force_defense == true
    if force_def and type(AIData) == 'table' then
        AIData.OffensiveMode = false
    end
    local is_off = type(AIData) == 'table' and AIData.OffensiveMode == true
    HOST.mode = is_off and 'attack' or 'defend'
    arm_defense_timer()
    notify_witness('on_activate', persona, HOST, AIData)
end

---Wrap OffenseManager:Init to activate V2 after AIData is populated.
---@param self table
---@param player any
---@param gd table
---@return any
function V2_BestAI_OffenseInit(self, player, gd)
    local res = HOST.orig_offense_init(self, player, gd)
    if not HOST.disabled then
        local ok = pcall(activate_mode)
        if not ok then
            V2_BestAI_Rollback()
            notify_witness('on_fault', 'activate')
        end
    end
    return res
end

---Switch off stock OffenseManager:ScoutCheck on defence (stops suicide scouts pulled off Z).
---Preserves Historical Battles and Tutorials untouched per the Stock AI Authority Table.
---@param self table
---@param ... any
---@return any
function V2_BestAI_ScoutCheck(self, ...)
    local normal_battle = type(AIData) ~= 'table'
        or (AIData.IsNotHistorical ~= false and AIData.TutorialActive ~= true)
    if not HOST.disabled and HOST.mode == 'defend' and normal_battle then
        return nil
    end
    return HOST.orig_scout_check(self, ...)
end

---Wrap DefenseManager:AllocateDefenses, filtering out any yielded forward trench.
---@param self table
---@param trench_list table
---@return any
function V2_BestAI_AllocateDefenses(self, trench_list)
    if HOST.disabled then
        return HOST.orig_allocate_defenses(self, trench_list)
    end
    if HOST.mode == 'pending' then
        pcall(activate_mode)
    end
    local st = slot_data()
    local filtered = st
            and st.yielded
            and HOST.Defense.filter_yielded_trenches(trench_list, PGGame, st.yielded_trench_id)
        or trench_list
    return HOST.orig_allocate_defenses(self, filtered)
end

---Wrap DefenseManager:AllocateTrenches so stock allocation never re-feeds a yielded trench.
---@param self table
---@param list table
---@param trenches table?
---@param focus_rally boolean?
---@return any
function V2_BestAI_AllocateTrenches(self, list, trenches, focus_rally)
    if HOST.disabled then
        return HOST.orig_allocate_trenches(self, list, trenches, focus_rally)
    end
    local st = slot_data()
    local filtered = st
            and st.yielded
            and HOST.Defense.filter_yielded_trenches(trenches, PGGame, st.yielded_trench_id)
        or trenches
    return HOST.orig_allocate_trenches(self, list, filtered, focus_rally)
end

---Block defensive bomber sorties while allowing recon and fighter missions.
---@param self table
---@param pos table
---@param mission string
---@return any
function V2_BestAI_LaunchAirMission(self, pos, mission)
    if not HOST.disabled and HOST.mode == 'defend' and HOST.Defense.is_bomber_mission(mission) then
        return nil
    end
    return HOST.orig_launch_air(self, pos, mission)
end

local function resolve_defense_targets(ctx, st, bleeding_sectors)
    if st.yielded == true then
        local target_obj, tx, ty =
            HOST.Defense.resolve_yielded_target(ctx.game, st.yielded_trench_id, st.yielded_x, st.yielded_y)
        local rear = HOST.Defense.find_staging_rear(ctx.game, ctx.data, st.yielded_trench_id, tx, ty)
        return target_obj, tx, ty, rear
    end
    local fwd, rear = HOST.Defense.find_threatened_forward_and_rear(ctx, bleeding_sectors)
    if fwd == nil then
        return nil, nil, nil, nil
    end
    local tx, ty = HOST.Defense.target_pos(ctx.game, fwd)
    return fwd, tx, ty, rear
end

local function apply_defense_decision(ctx, st, target_obj, tx, ty, rear)
    if st.last_action == 'YIELD_TO_NEXT_LINE' and rear ~= nil then
        local moved = HOST.Defense.withdraw_to_rear(ctx, target_obj, rear)
        HOST.Defense.mark_trench_dangerous(DefenseManager, target_obj, -1)
        notify_witness('on_yield_fallback', moved, st.yielded_trench_id)
    end
    if st.fire_arty and tx ~= nil and ty ~= nil then
        local fired = HOST.Defense.fire_defensive_artillery(ctx, target_obj, tx, ty)
        if fired then
            if st.yielded == true then
                HOST.runtime.core.dispatch(HOST.runtime, HOST.root, {
                    kind = 'ai_arty_fired',
                    round = 0,
                })
            end
            notify_witness('on_def_arty', st.yielded_trench_id)
        end
    end
    if st.last_action == 'HOLD_REAR_KILLBOX' then
        notify_witness('on_hold_killbox', st.yielded_trench_id)
    end
    if st.last_action == 'COUNTERATTACK' and tx ~= nil and ty ~= nil then
        if target_obj ~= nil then
            HOST.Defense.mark_trench_dangerous(DefenseManager, target_obj, 0)
        end
        local sent = HOST.Defense.launch_counterattack(ctx, target_obj, tx, ty, rear)
        notify_witness('on_counterattack', sent)
    end
end

---Periodic live tactical defence tick dispatching normalized facts through V2/Core.
function V2_BestAI_DefenseTick()
    if HOST.disabled or not is_live_battle() or HOST.mode ~= 'defend' then
        return
    end
    local st = slot_data()
    if not st then
        return
    end
    local ctx = build_ctx()
    ctx.line_points = HOST.Defense.load_line_points(ctx.game, ctx.data)
    local field_count, field_hp, hp_map, alive_ids, sector_map, unknown_role =
        HOST.Defense.read_company_health_map(ctx.game, ctx.data, ctx.line_points)
    local next_ticks = (st.live_ticks or 0) + 1
    local losses, far_losses, by_sector = compute_combat_losses(st, hp_map, alive_ids, sector_map, next_ticks)
    local target_obj, tx, ty, rear = resolve_defense_targets(ctx, st, by_sector)
    if tx == nil or ty == nil then
        return
    end
    local snap = build_defense_snapshot(ctx, st, target_obj, tx, ty, rear, {
        field_count = field_count,
        field_hp = field_hp,
        losses = losses,
        far_losses = far_losses,
        unknown_role = unknown_role,
        next_ticks = next_ticks,
    })
    HOST.runtime.core.dispatch(HOST.runtime, HOST.root, {
        kind = 'ai_defense',
        round = 0,
        payload = snap,
    })
    local next_st = slot_data()
    if next_st then
        apply_defense_decision(ctx, next_st, target_obj, tx, ty, rear)
        notify_witness('on_decision', snap, slot_data() or next_st)
    end
end

local function install_hooks()
    if HOST.disabled then
        return
    end
    HOST.orig_load_gameplay_data = LoadGameplayData
    LoadGameplayData = V2_BestAI_LoadGameplayData
    if type(PreBattleManager) == 'table' then
        HOST.orig_purchase_trenches = PreBattleManager.PurchaseTrenches
        HOST.orig_supplement = PreBattleManager.Supplement
        PreBattleManager.PurchaseTrenches = V2_BestAI_PurchaseTrenches
        PreBattleManager.Supplement = V2_BestAI_NoOpSupplement
    end
    if type(OffenseManager) == 'table' then
        HOST.orig_offense_init = OffenseManager.Init
        OffenseManager.Init = V2_BestAI_OffenseInit
        if type(OffenseManager.ScoutCheck) == 'function' then
            HOST.orig_scout_check = OffenseManager.ScoutCheck
            OffenseManager.ScoutCheck = V2_BestAI_ScoutCheck
        end
    end
    if type(DefenseManager) == 'table' then
        HOST.orig_allocate_defenses = DefenseManager.AllocateDefenses
        DefenseManager.AllocateDefenses = V2_BestAI_AllocateDefenses
        if type(DefenseManager.AllocateTrenches) == 'function' then
            HOST.orig_allocate_trenches = DefenseManager.AllocateTrenches
            DefenseManager.AllocateTrenches = V2_BestAI_AllocateTrenches
        end
    end
    if type(AbilityManager) == 'table' then
        HOST.orig_launch_air = AbilityManager.LaunchAirMission
        AbilityManager.LaunchAirMission = V2_BestAI_LaunchAirMission
    end
end

---Attach an optional witness table (used only by offline tests or sealed TEST kits).
---@param witness table?
---@return boolean
function V2_BestAI_AttachWitness(witness)
    HOST.witness = witness
    if
        deps_ok
        and Core
        and Store
        and Util
        and Commander
        and CommanderData
        and type(witness) == 'table'
        and type(witness.threshold_overrides) == 'table'
    then
        HOST.runtime = make_runtime(build_runtime_cfg(CommanderData, witness.threshold_overrides))
        HOST.root = Store.start(HOST.runtime, 0, nil, false)
        HOST.company_hp = nil
        HOST.company_peak_hp = nil
        HOST.company_sector = nil
        HOST.bleeding_elsewhere = 0
    end
    notify_witness('on_delegate', HOST.stock_ok, HOST.deps_ok)
    return HOST.deps_ok
end

---Expose validated Store root for offline Store reload/persistence tests.
---@return table?
function V2_BestAI_StoreRoot()
    return HOST.root
end

install_hooks()
