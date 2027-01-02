-- Thin additive strategic AI entrypoint wrapping unmodified stock `AI.TGWStrategicAI`.
-- Implements Stage 6a (gq-ai-desk-3 Arm C dynamic limits + 4 mandatory safety rails) and
-- Stage 6b (gq-ai-desk-4 Arm N need-based builder, cap <= 2/turn + 3 mandatory safety rails).
-- Zero forked stock files, zero difficulty reads, weather kept stock, zero per-frame UpdateAI
-- override, single-loaded module refs (matching V2_BestAI_Tactical.lua for non-caching
-- build-17044257 Sandbox:restricted_require), and validated plain V2/Core + V2/Store state
-- persisted in Save/Load-safe `V2_BestAI_StratState` for V2-started campaigns.

local ok_stock, stock_res = pcall(function()
    return require('AI.TGWStrategicAI')
end)
local stock_ok = ok_stock
    and (stock_res == nil or stock_res == true)
    and type(TGWStrategicAI) == 'table'
    and type(InitializeAI) == 'function'

local Core, Store, Util, StratData, StratRule, StratAdapter
local PersonasData, PersonasRule
local CheatsData, CheatsRule, CheatsBridge
local StarRecovery
local deps_ok = stock_ok

local function require_table(fn)
    if not deps_ok then
        return nil
    end
    local ok, mod = pcall(fn)
    if ok and type(mod) == 'table' then
        return mod
    end
    deps_ok = false
    return nil
end

local function require_optional_table(fn)
    if not deps_ok then
        return nil
    end
    local ok, mod = pcall(fn)
    return (ok and type(mod) == 'table') and mod or nil
end

local function load_optional_deps()
    PersonasData = require_optional_table(function()
        return require('V2.Mechanics.general_personasData')
    end)
    PersonasRule = require_optional_table(function()
        return require('V2.Mechanics.general_personas')
    end)
    if
        not (
            PersonasData
            and PersonasRule
            and type(PersonasRule.valid_personas) == 'function'
            and PersonasRule.valid_personas(PersonasData)
        )
    then
        PersonasData, PersonasRule = nil, nil
    end
    CheatsData = require_optional_table(function()
        return require('V2.Mechanics.ai_cheatsData')
    end)
    CheatsRule = require_optional_table(function()
        return require('V2.Mechanics.ai_cheats')
    end)
    CheatsBridge = require_optional_table(function()
        return require('ModSettings.AICheatsBridge')
    end)
    if not (CheatsData and CheatsRule and CheatsBridge and type(CheatsBridge.sync_strategic) == 'function') then
        CheatsData, CheatsRule, CheatsBridge = nil, nil, nil
    end
    StarRecovery = require_optional_table(function()
        return require('V2.Mechanics.star_recovery')
    end)
    if
        not (
            StarRecovery
            and type(StarRecovery.collect_damaged_from_heatmap) == 'function'
            and type(StarRecovery.encode_snapshot) == 'function'
            and type(StarRecovery.encode_clear) == 'function'
        )
    then
        StarRecovery = nil
    end
end

if deps_ok then
    StratData = require_table(function()
        return require('V2.Mechanics.enemy_commander_strategicData')
    end)
    StratRule = require_table(function()
        return require('V2.Mechanics.enemy_commander_strategic')
    end)
    StratAdapter = require_table(function()
        return require('AI.V2_Strategies.V2_AI_Strategic')
    end)
    Core = require_table(function()
        return require('V2.Core')
    end)
    Store = require_table(function()
        return require('V2.Store')
    end)
    Util = require_table(function()
        return require('V2.Util')
    end)
    load_optional_deps()
end

local function capture_stock_origs(host)
    if type(TGWStrategicAI) ~= 'table' then
        return
    end
    host.orig_on_cleared = TGWStrategicAI.OnAIClearedToStart
    host.orig_heatmap_finished = TGWStrategicAI.OnAIHeatMapFinished
    host.orig_attack_finished = TGWStrategicAI.StrategicAttackFinished
    host.orig_end_turn = TGWStrategicAI.EndTurn
    host.orig_conduct_move = TGWStrategicAI.ConductMovement
    host.orig_can_move = TGWStrategicAI.CanMoveCorps
    host.orig_plan_attacks = TGWStrategicAI.PlanAttacks
    host.orig_espionage = TGWStrategicAI.ConductEspionage
    host.orig_update_supply = TGWStrategicAI.UpdateSupply
    host.orig_enforced_tech = TGWStrategicAI.EnforcedTechProgression
    host.orig_process_tech_tree = TGWStrategicAI.ProcessTechTree
end

local function init_host()
    local host = {
        stock_ok = stock_ok,
        deps_ok = deps_ok,
        core = Core,
        store = Store,
        util = Util,
        data = StratData,
        rule = StratRule,
        adapter = StratAdapter,
        personas_data = PersonasData,
        personas_rule = PersonasRule,
        cheats_data = CheatsData,
        cheats_rule = CheatsRule,
        cheats_bridge = CheatsBridge,
        star_recovery = StarRecovery,
        star_recovery_dirty = true,
        star_recovery_round = nil,
        cheats = {},
        cheat_vstate = {},
        runtime = nil,
        hydrated_root = nil,
        witness = nil,
        orig_init = type(InitializeAI) == 'function' and InitializeAI or nil,
        front_threat = {},
        cap_tanks = {},
        cap_arty = {},
        cap_air = {},
        path_cache = {},
        supply_chunk_override = nil,
        last_inf_cost = nil,
        targets_ready = false,
        research_orders = (StratRule and StratData and type(StratRule.build_all_research_orders) == 'function')
                and StratRule.build_all_research_orders(StratData)
            or nil,
    }
    capture_stock_origs(host)
    return host
end

-- Volatile per-VM references (rebuilt on script load/reload; never placed in `_G` so SaveLoad
-- only serializes plain state in `V2_BestAI_StratState` and never touches witness closures).
---@type table<string, any>
local HOST = init_host()

local function num(v, fallback)
    local n = tonumber(v)
    return n == nil and fallback or n
end

local function emit_witness(event_name, ...)
    local w = HOST.witness
    if type(w) == 'table' and type(w[event_name]) == 'function' then
        pcall(w[event_name], ...)
    end
end

local function make_runtime()
    local noop = function() end
    local mods = { { rule = HOST.rule, data = HOST.data } }
    if HOST.personas_rule and HOST.personas_data then
        mods[#mods + 1] = { rule = HOST.personas_rule, data = HOST.personas_data }
    end
    if HOST.cheats_rule and HOST.cheats_data then
        mods[#mods + 1] = { rule = HOST.cheats_rule, data = HOST.cheats_data }
    end
    return {
        config = {
            schema = 3,
            log_prefix = 'V2 strat ',
            enabled = true,
            effects = false,
            receipt = false,
            max_active = 3,
            max_round = 1000,
        },
        core = HOST.core,
        store = HOST.store,
        util = HOST.util,
        log = { result = noop, candidate = noop, ignored = noop, event = noop },
        modules = mods,
    }
end

local function backfill_cheats_slot(saved)
    if
        not (HOST.cheats_rule and HOST.cheats_data)
        or type(saved) ~= 'table'
        or saved.version ~= 3
        or type(saved.slots) ~= 'table'
        or saved.slots.ai_cheats ~= nil
    then
        return saved
    end
    local copy = {}
    for k, v in pairs(saved) do
        copy[k] = v
    end
    local slots = {}
    for k, v in pairs(saved.slots) do
        slots[k] = v
    end
    slots.ai_cheats = { version = HOST.cheats_rule.version, data = {} }
    copy.slots = slots
    return copy
end

local function ensure_state()
    if type(V2_BestAI_StratState) ~= 'table' then
        V2_BestAI_StratState = { disabled = not HOST.deps_ok, root = nil }
    end
    local s = V2_BestAI_StratState
    if not HOST.deps_ok then
        s.disabled = true
        return s
    end
    if HOST.runtime == nil then
        HOST.runtime = make_runtime()
    end
    if s.root == nil then
        s.root = HOST.store.start(HOST.runtime, 0, nil, false)
        HOST.hydrated_root = s.root
    elseif s.root ~= HOST.hydrated_root then
        -- Table identity changed (restored from a V2 campaign save by PG_Load):
        -- re-validate plain saved state through V2/Store (`is_load = true`), backfilling
        -- `slots.ai_cheats` on pre-cheats schema=3 saves so persona/habits survive intact.
        local candidate = backfill_cheats_slot(s.root)
        local ok, loaded = pcall(HOST.store.start, HOST.runtime, 0, candidate, true)
        local valid_load = ok and type(loaded) == 'table'
        if valid_load then
            s.root = loaded
        else
            s.root = HOST.store.start(HOST.runtime, 0, nil, false)
        end
        HOST.hydrated_root = s.root
        HOST.cheat_vstate.server_synced = false
        HOST.cheat_vstate.orig_gold = nil
        HOST.cheat_vstate.last_gold_target = nil
        HOST.cheat_vstate.orig_supply_rate = nil
        HOST.cheat_vstate.last_supply_target = nil
        emit_witness('on_save_loaded', valid_load)
    end
    s.disabled = false
    return s
end

V2_BestAI_StratState = type(V2_BestAI_StratState) == 'table' and V2_BestAI_StratState
    or { disabled = not deps_ok, root = nil }
if deps_ok then
    ensure_state()
end

local function slot_data()
    local root = ensure_state().root
    local slot = root and root.slots and root.slots.enemy_commander_strategic or nil
    if type(slot) == 'table' and slot.disabled ~= true and type(slot.data) == 'table' then
        return slot.data
    end
    return nil
end

local function persona_slot_data()
    local root = ensure_state().root
    local slot = root and root.slots and root.slots.general_personas or nil
    if type(slot) == 'table' and slot.disabled ~= true and type(slot.data) == 'table' then
        return slot.data
    end
    return nil
end

local function ensure_campaign_persona(ai)
    if not (HOST.personas_rule and HOST.personas_data) then
        return nil
    end
    local s = ensure_state()
    if not (HOST.runtime and s.root and s.root.slots and s.root.slots.general_personas) then
        return nil
    end
    local pst = persona_slot_data()
    if pst and type(pst.persona_id) == 'string' then
        emit_witness('on_persona_active', pst)
        return pst
    end
    local round = math.max(0, math.floor(num(ai.GameRound, 0)))
    local gold_mix = math.floor(math.max(0, num(ai.StrategicGoldBalance, 0)))
    local reg_mix = math.floor(math.max(0, num(ai.TotalOwnedRegions, 0)))
    HOST.core.dispatch(HOST.runtime, s.root, {
        kind = 'persona_select',
        round = 0,
        payload = {
            seed = 1916 + gold_mix * 7 + reg_mix * 17,
            turn_index = round,
            scope = 'adaptive_campaign',
            exclude_prev = false,
        },
    })
    HOST.hydrated_root = s.root
    pst = persona_slot_data()
    if pst and type(pst.persona_id) == 'string' then
        emit_witness('on_persona_active', pst)
    end
    return pst
end

local function classify_heatmap_habit(ai)
    local hm_size = num(ai.HeatMapSize, 0)
    if hm_size <= 0 or not HOST.adapter.is_indexable(ai.HeatMap) then
        return 'balanced'
    end
    local attacked, front, high_fat = 0, 0, 0
    for i = 0, hm_size - 1 do
        local e = ai.HeatMap[i]
        if e and e.AIOwned then
            if e.FrontLine then
                front = front + 1
            end
            if e.AttackedThisTurn then
                attacked = attacked + 1
            end
            if num(e.Fatigue, 0) >= 2 then
                high_fat = high_fat + 1
            end
        end
    end
    return HOST.personas_rule.classify_strategic_habit({
        attacked_regions = attacked,
        front_count = front,
        high_fatigue_regions = high_fat,
    })
end

local function update_campaign_persona_habits(ai)
    local pst = ensure_campaign_persona(ai)
    if not pst then
        return
    end
    local s = ensure_state()
    local round = math.floor(num(ai.GameRound, 0))
    if s.last_habit_round == round then
        return
    end
    s.last_habit_round = round
    local tag = classify_heatmap_habit(ai)
    if tag ~= 'balanced' then
        -- habit_observe applies the per-turn 0.85 decay inside blend_value, avoiding double decay.
        HOST.core.dispatch(HOST.runtime, s.root, {
            kind = 'habit_observe',
            round = 0,
            payload = { habit = tag },
        })
        emit_witness('on_habit_observed', tag)
    else
        HOST.core.dispatch(HOST.runtime, s.root, { kind = 'habit_decay', round = 0, payload = {} })
    end
    HOST.hydrated_root = s.root
end

local function dispatch_event(ev_kind, payload)
    local s = ensure_state()
    if not HOST.runtime or not s.root then
        return nil
    end
    HOST.core.dispatch(HOST.runtime, s.root, { kind = ev_kind, round = 0, payload = payload })
    HOST.hydrated_root = s.root
    return slot_data()
end

local function ensure_cashflow_for_round(ai)
    local sd = slot_data()
    local round = math.max(0, math.floor(num(ai.GameRound, 0)))
    if sd and sd.cashflow_round == round and sd.reserve_major ~= nil then
        return sd
    end
    local cfg = HOST.data
    return dispatch_event('strat_cashflow', {
        gross = HOST.adapter.estimate_gross_income(ai, PGGame, cfg),
        gold = num(ai.StrategicGoldBalance, 0),
        chunk = num(ai.StrategicGoldToSupplyConversionAmount, cfg.default_supply_chunk),
        round = round,
    })
end

local function noop_update_supply() end

local function apply_free_tech_policy(ai, cheats)
    if type(ai) ~= 'table' or HOST.cheats_bridge == nil then
        return
    end
    if type(cheats) == 'table' and cheats.free_tech == true then
        ai.EnforcedTechProgression = HOST.orig_enforced_tech ~= false
        if type(HOST.orig_update_supply) == 'function' then
            ai.UpdateSupply = HOST.orig_update_supply
        end
    else
        ai.EnforcedTechProgression = false
        if type(HOST.orig_update_supply) == 'function' then
            ai.UpdateSupply = noop_update_supply
        end
    end
end

local function sync_ai_cheats(ai, tactical_return, from_init)
    if HOST.cheats_bridge == nil or HOST.cheat_vstate.in_sync then
        return HOST.cheats
    end
    local s = ensure_state()
    if not (HOST.runtime and s.root) then
        return HOST.cheats
    end
    if tactical_return == true then
        if type(HOST.cheats_bridge.mark_battle_return) == 'function' then
            HOST.cheats_bridge.mark_battle_return(HOST.cheat_vstate)
        else
            HOST.cheat_vstate.pending_tactical_return = true
        end
    end
    HOST.cheat_vstate.in_sync = true
    local ok, resolved = pcall(
        HOST.cheats_bridge.sync_strategic,
        HOST.runtime,
        s.root,
        ai,
        HOST.cheat_vstate,
        function(next_cheats)
            HOST.cheats = type(next_cheats) == 'table' and next_cheats or {}
            apply_free_tech_policy(ai, HOST.cheats)
        end,
        HOST.cheat_vstate.kv_bridge,
        from_init == true
    )
    HOST.cheat_vstate.in_sync = false
    if ok and type(resolved) == 'table' then
        HOST.cheats = resolved
        HOST.hydrated_root = s.root
    else
        HOST.cheats = {}
    end
    apply_free_tech_policy(ai, HOST.cheats)
    return HOST.cheats
end

local function has_initialized_cheats_slot()
    local s = V2_BestAI_StratState
    local root = type(s) == 'table' and s.root or nil
    if type(root) ~= 'table' then
        return false
    end
    if root ~= HOST.hydrated_root then
        return true
    end
    local slots = root.slots
    local slot = type(slots) == 'table' and slots.ai_cheats or nil
    return type(slot) == 'table' and type(slot.data) == 'table' and slot.data.initialized == true
end

local function on_before_modsettings_msg()
    if HOST.cheat_vstate.in_sync or not (HOST.deps_ok and type(TGWStrategicAI) == 'table') then
        return
    end
    if
        HOST.cheat_vstate.registered
        or HOST.cheat_vstate.pending_tactical_return
        or has_initialized_cheats_slot()
    then
        sync_ai_cheats(TGWStrategicAI)
    end
end

local function arm_strategic_cheats()
    if HOST.deps_ok and HOST.cheats_bridge and type(HOST.cheats_bridge.arm_strategic) == 'function' then
        HOST.cheats_bridge.arm_strategic(HOST.cheat_vstate, on_before_modsettings_msg)
    end
end

---Global `"ServerAI"` RPC receiver invoked by `V2_ModSettingsStratRelay` via `PGServer.Send_AI_Function_Call`.
---Named `V2_ModSetting_Strat` so it sorts alphabetically after all `V2_BestAI_Strat_*` globals in
---`SaveLoad/Functions.lua`, avoiding `FunctionIndex` shifts in existing saves.
---@param key string
---@param new_val any
function V2_ModSetting_Strat(key, new_val)
    if HOST.cheats_bridge == nil or HOST.cheat_vstate.in_sync or not HOST.deps_ok then
        return
    end
    if type(TGWStrategicAI) ~= 'table' then
        return
    end
    if key == '__sync__' then
        sync_ai_cheats(TGWStrategicAI)
        return
    end
    if type(HOST.cheats_bridge.apply_strategic_setting) ~= 'function' then
        return
    end
    local s = ensure_state()
    if not (HOST.runtime and s.root) then
        return
    end
    HOST.cheat_vstate.in_sync = true
    local ok, resolved = pcall(
        HOST.cheats_bridge.apply_strategic_setting,
        HOST.runtime,
        s.root,
        TGWStrategicAI,
        HOST.cheat_vstate,
        key,
        new_val,
        function(next_cheats)
            HOST.cheats = type(next_cheats) == 'table' and next_cheats or {}
            apply_free_tech_policy(TGWStrategicAI, HOST.cheats)
        end
    )
    HOST.cheat_vstate.in_sync = false
    if ok and type(resolved) == 'table' then
        HOST.cheats = resolved
        HOST.hydrated_root = s.root
    end
    apply_free_tech_policy(TGWStrategicAI, HOST.cheats)
end

local function analyze_front_and_set_limits(ai)
    local cfg = HOST.data
    local sd = ensure_cashflow_for_round(ai)
    local def_ratio = num(ai.Defense_CorpsVersusEnemyRatio, cfg.default_def_ratio)
    local pri_mult = num(ai.AttackPlanning_PrimaryAssaultScoreTarget, cfg.default_pri_mult)
    local stats, front_threat = HOST.adapter.collect_front_stats(ai, def_ratio)
    local costs = {
        inf = HOST.adapter.first_buildable_cost(PGAI, ai.TYPE_INFANTRY, cfg.default_inf_cost),
        tank = HOST.adapter.first_buildable_cost(PGAI, ai.TYPE_TANK, cfg.default_tank_cost),
        arty = HOST.adapter.first_buildable_cost(PGAI, ai.TYPE_ARTILLERY, cfg.default_arty_cost),
        air = HOST.adapter.first_buildable_cost(PGAI, ai.TYPE_AIRCRAFT, cfg.default_air_cost),
    }
    local supply = {
        balance = num(ai.StrategicSupplyBalance, 0),
        assault_min = num(ai.Supply_PlannedAssaultMinimum, cfg.default_supply_assault_min),
        desired_min = num(ai.Supply_DesiredMinimumBalance, cfg.default_supply_desired_min),
    }
    local ratios = {
        def_ratio = def_ratio,
        pri_mult = pri_mult,
        min_attack_corps = num(ai.Behavior_MinimumAttackCorps, cfg.default_min_attack_corps),
    }
    local health = sd and sd.econ_health or 1.0
    local lim = HOST.rule.compute_dynamic_limits(stats, supply, costs, ratios, health, cfg)
    ai.Behavior_MinimumDefenseCorps = lim.min_def
    ai.Behavior_MaximumDefenseCorps = lim.max_def
    ai.Behavior_MaximumAttackCorps = lim.max_atk
    ai.Behavior_MaximumAttacksPlanned = lim.max_planned
    ai.Behavior_MaximumAttacksPerTurn = lim.max_per_turn
    ai.AttackPlanning_MinimumWaitTime = lim.wait_turns
    ai.CorpsInfantryBuildCount = lim.inf_build_count
    ai.MaxBuildTanks = lim.max_tanks
    ai.MaxBuildArtillery = lim.max_arty
    ai.MaxBuildAircraft = lim.max_air
    if HOST.cheats.relaxed_limits == true and HOST.cheats_data and HOST.cheats_data.relaxed then
        local rel = HOST.cheats_data.relaxed
        local bonus = rel.extra_support_caps or 2
        ai.MaxBuildTanks = ai.MaxBuildTanks + bonus
        ai.MaxBuildArtillery = ai.MaxBuildArtillery + bonus
        ai.MaxBuildAircraft = ai.MaxBuildAircraft + bonus
        ai.AttackPlanning_MinimumWaitTime = rel.wait_turns or 0
    end
    HOST.last_inf_cost = costs.inf
    HOST.front_threat = front_threat
    return sd
end

local function build_support_targets(ai)
    local cfg = HOST.data
    local regions = type(ai.OwnedRegions) == 'table' and ai.OwnedRegions or {}
    local planned = HOST.adapter.planned_attack_set(ai)
    local pri_mult = num(ai.AttackPlanning_PrimaryAssaultScoreTarget, cfg.default_pri_mult)
    local def_ratio = num(ai.Defense_CorpsVersusEnemyRatio, cfg.default_def_ratio)
    local support_stack = cfg.rail_default_support_stack
    if HOST.cheats.relaxed_limits == true and HOST.cheats_data and HOST.cheats_data.relaxed then
        support_stack = HOST.cheats_data.relaxed.support_stack or support_stack
    end
    local caps = HOST.rule.compute_support_targets(
        regions,
        HOST.front_threat,
        planned,
        pri_mult,
        def_ratio,
        support_stack
    )
    HOST.cap_tanks, HOST.cap_arty, HOST.cap_air = caps.tanks, caps.arty, caps.air
end

local function espionage_cost_for_type(mtype)
    if type(mtype) ~= 'number' then
        return 0
    end
    local ok, v = pcall(PGAI.AIUtilStrategic_Get_Espionage_Mission_Resource_Cost, mtype)
    return (ok and type(v) == 'number' and v > 0) and v or 0
end

local function max_active_espionage_cost(ai)
    local round = num(ai.GameRound, 0)
    local best = 0
    local checks = {
        { round > 2, ai.ESPIONAGE_TYPE_REGION_INTEL },
        { round > 2, ai.ESPIONAGE_TYPE_ARMY_INTEL },
        { round > 10, ai.ESPIONAGE_TYPE_COUNTER_INTEL },
        { round > 20, ai.ESPIONAGE_TYPE_THEFT },
        { round > 30, ai.ESPIONAGE_TYPE_SABOTAGE },
    }
    for i = 1, #checks do
        if checks[i][1] then
            local c = espionage_cost_for_type(checks[i][2])
            if c > best then
                best = c
            end
        end
    end
    return best > 0 and best or HOST.data.default_espionage_cost
end

local function desired_supply_target(ai)
    if num(ai.StrategicGoldBalance, 0) > num(ai.Gold_ConvertAbundantSupplyTotal, 0) then
        return num(ai.Supply_DesiredMaximumBalance, 3000)
    end
    return num(ai.Supply_DesiredMinimumBalance, 1500)
end

local function execute_building_selection(ai, sorted, reserve_inf, reserve_major, cap, pst)
    local cfg = HOST.data
    local built_count = 0
    local built_region = {}
    local built_cat = {}
    for i = 1, #sorted do
        if cap > 0 and built_count >= cap then
            break
        end
        local c = sorted[i]
        local rkey = tostring(c.RegionID) .. ':' .. tostring(c.Category)
        if not built_region[c.RegionID] and not built_cat[rkey] then
            ai:UpdateCurrency(true)
            local gold = num(ai.StrategicGoldBalance, 0)
            local floor_g = HOST.rule.required_build_floor(c, reserve_inf, reserve_major, cfg)
            if (gold - c.Cost) >= floor_g then
                local ok = PGAI.AIUtilStrategic_Build_Object(c.Name, c.RegionID)
                if ok then
                    built_count = built_count + 1
                    built_region[c.RegionID] = true
                    built_cat[rkey] = true
                    ai:UpdateCurrency(true)
                    local sig_pick = HOST.personas_rule ~= nil
                        and HOST.personas_data ~= nil
                        and pst ~= nil
                        and HOST.personas_rule.is_unique_building_signature(
                            HOST.personas_data,
                            pst.persona_id,
                            c.Category
                        )
                    emit_witness('on_structure_built', c, built_count, sig_pick)
                end
            end
        end
    end
end

function V2_BestAI_Strat_AttachWitness(w)
    HOST.witness = type(w) == 'table' and w or nil
    HOST.cheat_vstate.kv_bridge = (type(w) == 'table' and type(w.kv_bridge) == 'table') and w.kv_bridge or nil
    HOST.cheat_vstate.observer = (type(w) == 'table' and type(w.cheat_observer) == 'function')
            and w.cheat_observer
        or nil
    arm_strategic_cheats()
end

function V2_BestAI_Strat_StoreRoot()
    return ensure_state().root
end

function V2_BestAI_Strat_ConductEspionage(self)
    self:UpdateCurrency(true)
    local sd = ensure_cashflow_for_round(self)
    local reserve_major = sd and sd.reserve_major or 1000
    local cost = max_active_espionage_cost(self)
    if (num(self.StrategicGoldBalance, 0) - cost) < reserve_major then
        return
    end
    if type(HOST.orig_espionage) == 'function' then
        return HOST.orig_espionage(self)
    end
end

function V2_BestAI_Strat_OnAIClearedToStart(data, params)
    local ai = (type(params) == 'table' and params.self) or TGWStrategicAI
    if type(ai) ~= 'table' then
        return nil
    end
    ai:UpdateCurrency(true)
    sync_ai_cheats(ai)
    local sd = ensure_cashflow_for_round(ai)
    update_campaign_persona_habits(ai)
    emit_witness('on_turn_cleared', ai, sd)
    if type(HOST.orig_on_cleared) == 'function' then
        return HOST.orig_on_cleared(data, params)
    end
end

local function read_campaign_date()
    if type(PGGame) ~= 'table' then
        return nil, nil, nil
    end
    if
        type(PGGame.Get_Campaign_Game_Round) ~= 'function'
        or type(PGGame.Get_Campaign_Date_Year) ~= 'function'
        or type(PGGame.Get_Campaign_Date_Month) ~= 'function'
    then
        return nil, nil, nil
    end
    local ok_r, round = pcall(PGGame.Get_Campaign_Game_Round)
    local ok_y, year = pcall(PGGame.Get_Campaign_Date_Year)
    local ok_m, month = pcall(PGGame.Get_Campaign_Date_Month)
    if not (ok_r and ok_y and ok_m) then
        return nil, nil, nil
    end
    return round, year, month
end

local function send_star_recovery_clear()
    HOST.star_recovery_dirty = true
    local sr = HOST.star_recovery
    if not (sr and type(PGGame) == 'table' and type(PGGame.Client_Send_Network_Message) == 'function') then
        return
    end
    local ok_r, round = false, nil
    if type(PGGame.Get_Campaign_Game_Round) == 'function' then
        ok_r, round = pcall(PGGame.Get_Campaign_Game_Round)
    end
    local payload = sr.encode_clear(ok_r and round or 0)
    if payload then
        pcall(PGGame.Client_Send_Network_Message, true, sr.MSG_CLEAR, payload)
    end
end

local function push_star_recovery_from_heatmap(ai)
    local sr = HOST.star_recovery
    if
        not (
            sr
            and type(ai) == 'table'
            and type(PGGame) == 'table'
            and type(PGGame.Client_Send_Network_Message) == 'function'
        )
    then
        return
    end
    local hm_size = num(ai.HeatMapSize, 0)
    if hm_size <= 0 or not HOST.adapter.is_indexable(ai.HeatMap) then
        return
    end
    local round, year, month = read_campaign_date()
    local rows = sr.collect_damaged_from_heatmap(ai.HeatMap, hm_size, HOST.adapter.is_indexable)
    local payload = sr.encode_snapshot(round, year, month, rows)
    if not payload then
        return
    end
    HOST.star_recovery_dirty = false
    HOST.star_recovery_round = round
    pcall(PGGame.Client_Send_Network_Message, true, sr.MSG_SYNC, payload)
end

function V2_BestAI_Strat_OnAIHeatMapFinished(data, params)
    local res
    if type(HOST.orig_heatmap_finished) == 'function' then
        res = HOST.orig_heatmap_finished(data, params)
    end
    local ai = (type(params) == 'table' and params.self) or TGWStrategicAI
    pcall(push_star_recovery_from_heatmap, ai)
    return res
end

-- Display-only on-demand sync: reads ONLY an already-current, non-dirty HeatMap matching the live
-- round; never calls Generate_Heat_Map and never binds new AI callbacks on reload.
function V2_StarRecovery_Sync()
    if HOST.star_recovery_dirty or type(TGWStrategicAI) ~= 'table' then
        return
    end
    local round = read_campaign_date()
    if not round or HOST.star_recovery_round ~= round then
        return
    end
    pcall(push_star_recovery_from_heatmap, TGWStrategicAI)
end

function V2_BestAI_Strat_StrategicAttackFinished(data, params)
    pcall(send_star_recovery_clear)
    local ai = (type(params) == 'table' and params.self) or TGWStrategicAI
    if type(ai) == 'table' then
        sync_ai_cheats(ai, true)
    end
    if type(HOST.orig_attack_finished) == 'function' then
        return HOST.orig_attack_finished(data, params)
    end
end

function V2_BestAI_Strat_OnBattleReturn(_, params)
    pcall(send_star_recovery_clear)
    local ai = (type(params) == 'table' and params.self) or TGWStrategicAI
    if type(ai) == 'table' then
        sync_ai_cheats(ai, true)
    end
end

function V2_BestAI_Strat_EndTurn(self)
    self:UpdateCurrency(true)
    local sd = dispatch_event('strat_cashflow', {
        end_turn = true,
        gold = num(self.StrategicGoldBalance, 0),
    })
    emit_witness('on_end_turn', self, sd)
    if type(HOST.orig_end_turn) == 'function' then
        return HOST.orig_end_turn(self)
    end
end

-- Stock StrategicGoldToSupplyConversionAmount is hardcoded to 500, while XML
-- StrategicPurchaseSupplyCostResources can require 1000g lots; retry 1000g and latch on success.
local function convert_supply_lot(chunk, gold, floor_g)
    if (gold - chunk) < floor_g then
        return false, chunk
    end
    local ok = PGAI.AIUtilStrategic_Convert_Resources_To_Supply(chunk)
    if not ok and chunk < 1000 and (gold - 1000) >= floor_g then
        ok = PGAI.AIUtilStrategic_Convert_Resources_To_Supply(1000)
        if ok then
            HOST.supply_chunk_override = 1000
            return true, 1000
        end
    end
    return ok == true, chunk
end

function V2_BestAI_Strat_ConvertCurrency(self)
    self:UpdateCurrency(true)
    local cfg = HOST.data
    local sd = ensure_cashflow_for_round(self)
    local reserve_major = sd and sd.reserve_major or 1000
    local reserve_inf = sd and sd.reserve_inf or cfg.default_supply_chunk
    local desired = desired_supply_target(self)
    local chunk = HOST.supply_chunk_override
        or num(self.StrategicGoldToSupplyConversionAmount, cfg.default_supply_chunk)
    local low_sup_thr = num(self.Supply_PlannedAssaultMinimum, cfg.default_supply_assault_min) * 2
    local count = 0
    while num(self.StrategicSupplyBalance, 0) < desired and count < 5 do
        local floor_g = num(self.StrategicSupplyBalance, 0) < low_sup_thr and reserve_inf or reserve_major
        local ok, next_chunk = convert_supply_lot(chunk, num(self.StrategicGoldBalance, 0), floor_g)
        chunk = next_chunk
        if not ok then
            break
        end
        self:UpdateCurrency(true)
        count = count + 1
    end
end

function V2_BestAI_Strat_Purchase(self)
    self:UpdateCurrency(true)
    local sd = analyze_front_and_set_limits(self)
    local reserve_inf = sd and sd.reserve_inf or HOST.data.default_supply_chunk
    if num(self.StrategicGoldBalance, 0) <= reserve_inf then
        return
    end
    self:BuildCorpsShoppingList()
    self:PurchaseUnits()
end

function V2_BestAI_Strat_PurchaseUnits(self)
    local cfg = HOST.data
    local sd = ensure_cashflow_for_round(self)
    local reserve_major = sd and sd.reserve_major or 1000
    local reserve_inf = sd and sd.reserve_inf or cfg.default_supply_chunk
    local inf_cost = HOST.last_inf_cost or cfg.default_inf_cost
    local idx = 1
    while idx <= #self.CorpsShoppingList do
        self:UpdateCurrency(true)
        local build_obj = self.CorpsShoppingList[idx]
        local build_cost = num(self.CorpsShoppingListPrices[idx], 0)
        local req_floor = (build_cost <= inf_cost * cfg.inf_cost_mult_floor) and reserve_inf or reserve_major
        if (num(self.StrategicGoldBalance, 0) - build_cost) >= req_floor then
            local ok = PGAI.AIUtilStrategic_Build_Object(build_obj, 0)
            if ok then
                table.remove(self.CorpsShoppingList, idx)
                table.remove(self.CorpsShoppingListPrices, idx)
                self:UpdateCurrency(true)
                self.InitialHeatMapDone = false
            else
                idx = idx + 1
            end
        else
            table.remove(self.CorpsShoppingList, idx)
            table.remove(self.CorpsShoppingListPrices, idx)
        end
    end
end

local function plan_fronts_for_target(ai, tgt, max_planned)
    local fronts = tgt and tgt.Region ~= nil and ai:Get_Region_Fronts(tgt.Region, true) or nil
    if type(fronts) ~= 'table' or #fronts == 0 then
        return 0
    end
    local planned_n = 0
    for j = 1, #fronts do
        if ai:CanConductAssault(fronts[j], tgt.Region, ai.ATTACK_TYPE_PLANNING) then
            ai.AssaultsPlanned[#ai.AssaultsPlanned + 1] = {
                AttackingRegion = fronts[j],
                DefendingRegion = tgt.Region,
            }
            planned_n = planned_n + 1
            if planned_n >= max_planned then
                break
            end
        end
    end
    return planned_n
end

local function plan_fallback_reachable_target(ai)
    if type(ai.EnemyRegions) ~= 'table' or #ai.EnemyRegions == 0 then
        return
    end
    if num(ai.AssaultPause, 0) > 0 and num(ai.PreviousPriorityTarget, 0) == 0 then
        return
    end
    if num(ai.StrategicGoldBalance, 0) < num(ai.Gold_PlannedAssaultMinimum, 0) then
        return
    end
    local max_planned = math.max(1, math.floor(num(ai.Behavior_MaximumAttacksPlanned, 1)))
    for i = 1, #ai.EnemyRegions do
        local tgt = ai.EnemyRegions[i]
        if plan_fronts_for_target(ai, tgt, max_planned) > 0 then
            -- Stock TGWStrategicAI treats Priority < 0.1 as a top-priority mandate target.
            ai.PriorityAssaultPlanned = num(tgt.Priority, 1.0) < 0.1
            return
        end
    end
end

function V2_BestAI_Strat_PlanAttacks(self)
    analyze_front_and_set_limits(self)
    -- Clear stale PriorityAssaultPlanned before stock PlanAttacks in case an earlier planned assault aborted.
    self.PriorityAssaultPlanned = false
    local res = type(HOST.orig_plan_attacks) == 'function' and HOST.orig_plan_attacks(self) or nil
    if type(self.AssaultsPlanned) == 'table' and #self.AssaultsPlanned == 0 then
        self.PriorityAssaultPlanned = false
        plan_fallback_reachable_target(self)
    end
    return res
end

function V2_BestAI_Strat_ConductMovement(self)
    analyze_front_and_set_limits(self)
    HOST.targets_ready = false
    HOST.path_cache = {}
    if type(HOST.orig_conduct_move) == 'function' then
        return HOST.orig_conduct_move(self)
    end
end

local function is_friendly_connected(ai, regions, from_rid, to_rid)
    if from_rid == nil or to_rid == nil or from_rid == to_rid then
        return true
    end
    local key = tostring(from_rid) .. ':' .. tostring(to_rid)
    local cached = HOST.path_cache[key]
    if cached ~= nil then
        return cached
    end
    local connected = HOST.rule.has_friendly_path(regions, ai.RegionConnections, from_rid, to_rid)
    HOST.path_cache[key] = connected
    return connected
end

local function select_support_move_fields(src, dst, is_air, is_arty)
    if is_air then
        return HOST.cap_air, dst.Aircraft, src.Aircraft, src.MovableAircraft
    end
    if is_arty then
        return HOST.cap_arty, dst.Artillery, src.Artillery, src.MovableArtillery
    end
    return HOST.cap_tanks, dst.Tanks, src.Tanks, src.MovableTanks
end

function V2_BestAI_Strat_CanMoveCorps(self, regions, from_idx, to_idx, move_type, nat_check)
    local src = type(regions) == 'table' and regions[from_idx] or nil
    local dst = type(regions) == 'table' and regions[to_idx] or nil
    if type(src) ~= 'table' or type(dst) ~= 'table' then
        return 0, 'invalid region'
    end
    if not is_friendly_connected(self, regions, src.Region, dst.Region) then
        return 0, 'no friendly path'
    end
    local is_air = move_type == self.MOVEMENT_TYPE_AIRCRAFT
    local is_arty = move_type == self.MOVEMENT_TYPE_ARTILLERY
    local is_tank = move_type == self.MOVEMENT_TYPE_TANKS
    if not (is_air or is_arty or is_tank) then
        if type(HOST.orig_can_move) == 'function' then
            return HOST.orig_can_move(self, regions, from_idx, to_idx, move_type, nat_check)
        end
        return 0, 'no stock can_move'
    end
    if not HOST.targets_ready then
        build_support_targets(self)
        HOST.targets_ready = true
    end
    local cap_tbl, cur_dst, cur_src, mov_src = select_support_move_fields(src, dst, is_air, is_arty)
    local planned = HOST.adapter.planned_attack_set(self)
    local res, reason = HOST.rule.can_move_support(
        src,
        dst,
        cap_tbl,
        planned,
        cur_src,
        cur_dst,
        mov_src,
        nat_check,
        self.NationalityFrench
    )
    if res == 1 and num(cur_dst, 0) >= 1 then
        emit_witness('on_support_stack_cap3', dst.Region, move_type, cur_dst)
    end
    return res, reason
end

-- Stock OnStrategicVictoryDetected omits the leading signal `data` arg and indexes `nil.self`.
local function on_victory_detected(data, params)
    local ai = (type(params) == 'table' and params.self)
        or (type(data) == 'table' and data.self)
        or TGWStrategicAI
    if type(ai) == 'table' then
        ai.GameOver = true
    end
end

-- Replaces stock's broken StrategicTechTreeData order after ProcessTechTree populates live state,
-- adding Taxation & Bonds 1-3 and fixing prerequisite inversions with zero free-tech cheats.
local function process_tech_tree(self)
    if type(HOST.orig_process_tech_tree) == 'function' then
        HOST.orig_process_tech_tree(self)
    end
    if HOST.cheats_bridge ~= nil and HOST.cheats.free_tech ~= true then
        self.EnforcedTechProgression = false
    end
    if not (HOST.rule and HOST.research_orders) then
        return
    end
    local key = HOST.rule.select_research_order_key(self.CampaignNumber, self.FactionType)
    local order = HOST.research_orders[key]
    if type(order) == 'table' and #order > 0 then
        self.TechTreeBuildOrder = order
    end
end

local function build_persona_mult_fn(pst)
    if not (HOST.personas_rule and HOST.personas_data and pst) then
        return nil
    end
    return function(cat)
        return HOST.personas_rule.get_strategic_building_mult(HOST.personas_data, pst, cat)
    end
end

local function effective_build_cap(cfg)
    local cap = cfg.rail_default_build_cap
    if HOST.cheats.relaxed_limits == true and HOST.cheats_data and HOST.cheats_data.relaxed then
        return HOST.cheats_data.relaxed.build_cap or cap
    end
    return cap
end

function V2_BestAI_Strat_BuildStructures(self)
    self:UpdateCurrency(true)
    local cfg = HOST.data
    local sd = ensure_cashflow_for_round(self)
    if not HOST.adapter.is_indexable(self.HeatMap) or num(self.HeatMapSize, 0) <= 0 then
        return
    end
    local rows = HOST.adapter.collect_heatmap_rows(self, sd and sd.combat_heat)
    sd = dispatch_event('strat_heat', { rows = rows }) or sd
    local reserve_inf = sd and sd.reserve_inf or cfg.default_supply_chunk
    local reserve_major = sd and sd.reserve_major or 1000
    if num(self.StrategicGoldBalance, 0) <= reserve_inf then
        return
    end
    local heat_tbl = sd and sd.combat_heat or {}
    local pst = ensure_campaign_persona(self)
    local mult_fn = build_persona_mult_fn(pst)
    local candidates =
        HOST.adapter.gather_building_candidates(self, PGAI, PGGame, HOST.rule, cfg, heat_tbl, mult_fn)
    if #candidates == 0 then
        return
    end
    local sorted = HOST.rule.sort_building_candidates(candidates)
    execute_building_selection(self, sorted, reserve_inf, reserve_major, effective_build_cap(cfg), pst)
end

local function install_hooks(ai)
    if not HOST.deps_ok or type(ai) ~= 'table' then
        return false
    end
    ai.ConductEspionage = V2_BestAI_Strat_ConductEspionage
    ai.OnAIClearedToStart = V2_BestAI_Strat_OnAIClearedToStart
    ai.OnAIHeatMapFinished = V2_BestAI_Strat_OnAIHeatMapFinished
    ai.StrategicAttackFinished = V2_BestAI_Strat_StrategicAttackFinished
    ai.EndTurn = V2_BestAI_Strat_EndTurn
    ai.ConvertCurrencyToSupply = V2_BestAI_Strat_ConvertCurrency
    ai.Purchase = V2_BestAI_Strat_Purchase
    ai.PurchaseUnits = V2_BestAI_Strat_PurchaseUnits
    ai.PlanAttacks = V2_BestAI_Strat_PlanAttacks
    ai.ConductMovement = V2_BestAI_Strat_ConductMovement
    ai.CanMoveCorps = V2_BestAI_Strat_CanMoveCorps
    ai.BuildStructures = V2_BestAI_Strat_BuildStructures
    ai.OnStrategicVictoryDetected = on_victory_detected
    ai.ProcessTechTree = process_tech_tree
    return true
end

if HOST.deps_ok and type(TGWStrategicAI) == 'table' then
    install_hooks(TGWStrategicAI)
end
arm_strategic_cheats()

function InitializeAI(player_id, faction_type)
    if HOST.deps_ok and type(TGWStrategicAI) == 'table' then
        install_hooks(TGWStrategicAI)
    end
    if type(HOST.orig_init) == 'function' then
        HOST.orig_init(player_id, faction_type)
    end
    if HOST.deps_ok and type(TGWStrategicAI) == 'table' then
        if type(PGGame) == 'table' and type(PGGame.Register_Global_Signal) == 'function' then
            PGGame.Register_Global_Signal(
                'ServerStrategicRegionCaptured',
                V2_BestAI_Strat_OnBattleReturn,
                { self = TGWStrategicAI }
            )
            PGGame.Register_Global_Signal(
                'ServerStrategicRegionDefended',
                V2_BestAI_Strat_OnBattleReturn,
                { self = TGWStrategicAI }
            )
        end
        sync_ai_cheats(TGWStrategicAI, false, true)
        local sd = analyze_front_and_set_limits(TGWStrategicAI)
        emit_witness('on_init', TGWStrategicAI, sd)
    end
end
