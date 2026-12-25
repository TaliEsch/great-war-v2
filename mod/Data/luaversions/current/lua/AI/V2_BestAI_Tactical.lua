-- Thin additive tactical AI entrypoint wrapping unmodified stock `AI.TGWAI`.
-- Zero forked stock files; Pattern P1 Save/Load-safe (0-upvalue top-level globals,
-- volatile references kept strictly in file-local HOST, plain data in V2_BestAIState).

local ok_stock, stock_res = pcall(function()
    return require('AI.TGWAI')
end)
local stock_ok = ok_stock
    and (stock_res == nil or stock_res == true)
    and type(InitializeAI) == 'function'
    and type(LoadGameplayData) == 'function'

local CommanderData, Commander, Fortify, Attack, Defense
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

CommanderData = load_dep(function()
    return require('V2.Mechanics.enemy_commanderData')
end)
Commander = load_dep(function()
    return require('V2.Mechanics.enemy_commander')
end)
Fortify = load_dep(function()
    return require('AI.V2_Strategies.V2_AI_Fortify')
end)
Attack = load_dep(function()
    return require('AI.V2_Strategies.V2_AI_Attack')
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
    Attack = Attack,
    Defense = Defense,
    witness = nil,
    tick_timer = nil,
    tick_timer_armed = false,
    orig_load_gameplay_data = nil,
    orig_purchase_trenches = nil,
    orig_supplement = nil,
    orig_offense_init = nil,
    orig_allocate_defenses = nil,
    orig_launch_air = nil,
    orig_garrison = nil,
}

local function ensure_state()
    if type(V2_BestAIState) ~= 'table' then
        V2_BestAIState = {
            persona_id = '',
            mode = 'pending',
            free_vision = false,
            fog_honest = true,
            yielded = false,
            arty_prep_done = false,
            live_ticks = 0,
            yield_tick = 0,
            last_reserves = -1,
            losses_per_min = 0,
        }
    end
    return V2_BestAIState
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

local function choose_persona(st)
    local forced = HOST.witness and HOST.witness.forced_persona
    local spec = forced and HOST.Commander.get_persona(HOST.CommanderData, forced) or nil
    if not spec then
        local prev = st.persona_id ~= '' and st.persona_id or nil
        spec = HOST.Commander.select_persona(HOST.CommanderData, 1916 + battle_count() * 97, prev)
    end
    st.persona_id = spec.id
    return spec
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

local function build_defense_snapshot(ctx, st, fwd, rear)
    local reserves = HOST.Defense.read_reserves(ctx.game, ctx.data)
    local supply = HOST.Defense.read_supply(ctx.game, ctx.data)
    if st.last_reserves >= 0 and reserves < st.last_reserves then
        st.losses_per_min = st.losses_per_min + (st.last_reserves - reserves) * 1.5
    else
        st.losses_per_min = math.max(0, st.losses_per_min * 0.85)
    end
    st.last_reserves = reserves
    local bat = HOST.Defense.find_ready_artillery(ctx.game, ctx.data)
    local snap = {
        losses_per_min = st.losses_per_min,
        tank_threat = false,
        forward_contested = false,
        has_prepared_rear = rear ~= nil,
        reserves = reserves,
        supply = supply,
        yielded = st.yielded == true,
        arty_ready = bat ~= nil,
        arty_prep_done = st.arty_prep_done == true,
        elapsed_since_yield = st.yielded and ((st.live_ticks - st.yield_tick) * 2) or 0,
    }
    if type(HOST.witness) == 'table' and type(HOST.witness.adjust_snapshot) == 'function' then
        local ok, updated = pcall(HOST.witness.adjust_snapshot, snap, st, fwd, rear)
        if ok and type(updated) == 'table' then
            snap = updated
        end
    end
    return snap
end

---Restore every wrapped stock callback and disable V2 tactical hooks on error.
function V2_BestAI_Rollback()
    HOST.disabled = true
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
    if type(OffenseManager) == 'table' and HOST.orig_offense_init then
        OffenseManager.Init = HOST.orig_offense_init
    end
    if type(DefenseManager) == 'table' and HOST.orig_allocate_defenses then
        DefenseManager.AllocateDefenses = HOST.orig_allocate_defenses
    end
    if type(AbilityManager) == 'table' and HOST.orig_launch_air then
        AbilityManager.LaunchAirMission = HOST.orig_launch_air
    end
    if type(PGServer) == 'table' and HOST.orig_garrison then
        PGServer.Order_Company_Garrison_Trench = HOST.orig_garrison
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
    local st = ensure_state()
    local persona = choose_persona(st)
    local target = HOST.Commander.comm_trench_target(HOST.CommanderData, persona)
    local ctx = build_ctx()
    local spent, built =
        HOST.Fortify.run(ctx, self, HOST.orig_purchase_trenches, player, supply, layout, AIData, target)
    if spent == nil then
        notify_witness('on_fortify_fault', persona, built, ctx.spawn_attempted)
        return nil
    end
    st.comm_built = built
    notify_witness('on_fortify', persona, AIData, built, target)
    return spent
end

local function arm_defense_timer()
    if HOST.tick_timer_armed or type(Timer) ~= 'table' or type(Timer.Create) ~= 'function' then
        return
    end
    local timer = Timer.Create(Timer, 'V2BestAIDefenseTick')
    if timer and type(timer.Start) == 'function' then
        timer:Start(true, 2.0, V2_BestAI_DefenseTick, {})
        HOST.tick_timer = timer
        HOST.tick_timer_armed = true
    end
end

local function activate_mode()
    local st = ensure_state()
    local persona = choose_persona(st)
    HOST.Fortify.zero_supplements(AIData)
    st.free_vision = false
    st.fog_honest = true
    local force_def = HOST.witness and HOST.witness.force_defense == true
    if force_def and type(AIData) == 'table' then
        AIData.OffensiveMode = false
    end
    local is_off = type(AIData) == 'table' and AIData.OffensiveMode == true
    st.mode = is_off and 'attack' or 'defend'
    arm_defense_timer()
    notify_witness('on_activate', persona, st, AIData)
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

---Wrap DefenseManager:AllocateDefenses so yielded trenches are never re-fed.
---@param self table
---@param trench_list table
---@return any
function V2_BestAI_AllocateDefenses(self, trench_list)
    if HOST.disabled then
        return HOST.orig_allocate_defenses(self, trench_list)
    end
    local st = ensure_state()
    if st.mode == 'pending' then
        pcall(activate_mode)
    end
    return HOST.orig_allocate_defenses(self, trench_list)
end

---Block defensive bomber sorties while allowing recon and fighter missions.
---@param self table
---@param pos table
---@param mission string
---@return any
function V2_BestAI_LaunchAirMission(self, pos, mission)
    if not HOST.disabled then
        local st = ensure_state()
        if st.mode == 'defend' and HOST.Attack.is_bomber_mission(mission) then
            return nil
        end
    end
    return HOST.orig_launch_air(self, pos, mission)
end

---Prevent stock defence from trickling replacements back into a yielded forward trench.
---@param company any
---@param trench any
---@return any
function V2_BestAI_GarrisonTrench(company, trench)
    if not HOST.disabled then
        local st = ensure_state()
        if st.yielded and HOST.Defense.is_trench_yielded(st, PGGame, trench) then
            return nil
        end
    end
    return HOST.orig_garrison(company, trench)
end

local function apply_defense_decision(ctx, st, decision, fwd, rear)
    if decision.action == 'YIELD_TO_NEXT_LINE' and rear ~= nil then
        local moved = HOST.Defense.withdraw_to_rear(ctx, fwd, rear, HOST.orig_garrison)
        st.yielded = true
        st.yielded_trench_id = PGGame.Get_Object_ID(fwd)
        st.yield_tick = st.live_ticks
        notify_witness('on_yield_fallback', moved, st.yielded_trench_id)
    end
    if decision.fire_arty and fwd ~= nil then
        local fired = HOST.Defense.fire_defensive_artillery(ctx, fwd)
        if fired then
            st.arty_prep_done = true
            notify_witness('on_def_arty', st.yielded_trench_id)
        end
    end
    if decision.action == 'COUNTERATTACK' and fwd ~= nil then
        local sent = HOST.Defense.launch_counterattack(ctx, fwd, rear)
        st.yielded = false
        st.yielded_trench_id = nil
        st.arty_prep_done = false
        notify_witness('on_counterattack', sent)
    end
end

---Periodic live tactical defence tick executing the reserve-scaled yield-ground reducer.
function V2_BestAI_DefenseTick()
    if HOST.disabled or not is_live_battle() then
        return
    end
    local st = ensure_state()
    if st.mode ~= 'defend' then
        return
    end
    st.live_ticks = st.live_ticks + 1
    local ctx = build_ctx()
    local fwd, rear = HOST.Defense.find_forward_and_rear(ctx.game, ctx.data)
    if fwd == nil then
        return
    end
    local persona = HOST.Commander.get_persona(HOST.CommanderData, st.persona_id) or choose_persona(st)
    local snap = build_defense_snapshot(ctx, st, fwd, rear)
    local decision = HOST.Commander.decide_defense(HOST.CommanderData, persona, snap)
    apply_defense_decision(ctx, st, decision, fwd, rear)
end

local function apply_wrappers()
    if HOST.orig_load_gameplay_data then
        LoadGameplayData = V2_BestAI_LoadGameplayData
    end
    if type(PreBattleManager) == 'table' and HOST.orig_purchase_trenches then
        PreBattleManager.PurchaseTrenches = V2_BestAI_PurchaseTrenches
        PreBattleManager.Supplement = V2_BestAI_NoOpSupplement
    end
    if type(OffenseManager) == 'table' and HOST.orig_offense_init then
        OffenseManager.Init = V2_BestAI_OffenseInit
    end
    if type(DefenseManager) == 'table' and HOST.orig_allocate_defenses then
        DefenseManager.AllocateDefenses = V2_BestAI_AllocateDefenses
    end
    if type(AbilityManager) == 'table' and HOST.orig_launch_air then
        AbilityManager.LaunchAirMission = V2_BestAI_LaunchAirMission
    end
    if type(PGServer) == 'table' and HOST.orig_garrison then
        PGServer.Order_Company_Garrison_Trench = V2_BestAI_GarrisonTrench
    end
end

local function install_hooks()
    if HOST.disabled then
        return
    end
    HOST.orig_load_gameplay_data = LoadGameplayData
    if type(PreBattleManager) == 'table' then
        HOST.orig_purchase_trenches = PreBattleManager.PurchaseTrenches
        HOST.orig_supplement = PreBattleManager.Supplement
    end
    if type(OffenseManager) == 'table' then
        HOST.orig_offense_init = OffenseManager.Init
    end
    if type(DefenseManager) == 'table' then
        HOST.orig_allocate_defenses = DefenseManager.AllocateDefenses
    end
    if type(AbilityManager) == 'table' then
        HOST.orig_launch_air = AbilityManager.LaunchAirMission
    end
    if type(PGServer) == 'table' and type(PGServer.Order_Company_Garrison_Trench) == 'function' then
        HOST.orig_garrison = PGServer.Order_Company_Garrison_Trench
    end
    apply_wrappers()
end

---Rehydrate hooks idempotently after Save/Load without duplicating timers or wrappers.
---@return boolean
function V2_BestAI_Rehydrate()
    if not HOST.deps_ok then
        return false
    end
    HOST.disabled = false
    apply_wrappers()
    arm_defense_timer()
    local st = ensure_state()
    local persona = HOST.Commander.get_persona(HOST.CommanderData, st.persona_id) or choose_persona(st)
    notify_witness('on_rehydrate', persona, st, AIData)
    return true
end

---Attach an optional witness table (used only by offline tests or sealed TEST kits).
---@param witness table?
---@return boolean
function V2_BestAI_AttachWitness(witness)
    HOST.witness = witness
    notify_witness('on_delegate', HOST.stock_ok, HOST.deps_ok)
    return HOST.deps_ok
end

install_hooks()
