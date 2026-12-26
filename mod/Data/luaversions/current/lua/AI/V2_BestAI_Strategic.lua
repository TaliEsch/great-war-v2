-- Thin additive strategic AI entrypoint wrapping unmodified stock `AI.TGWStrategicAI`.
-- Implements Stage 6a (gq-ai-desk-3 Arm C dynamic limits + 4 mandatory safety rails) and
-- Stage 6b (gq-ai-desk-4 Arm N need-based builder, cap <= 2/turn + 3 mandatory safety rails).
-- Zero forked stock files, zero difficulty reads, weather kept stock, zero-upvalue callbacks
-- on TGWStrategicAI for Save/Load safety, and clean loaded-save migration via UpdateAI().

local ok_stock, stock_res = pcall(function()
    return require('AI.TGWStrategicAI')
end)
local stock_ok = ok_stock
    and (stock_res == nil or stock_res == true)
    and type(TGWStrategicAI) == 'table'
    and type(InitializeAI) == 'function'

local StratData, StratRule, StratAdapter
local deps_ok = stock_ok

local function load_dep(loader)
    if not deps_ok then
        return nil
    end
    local ok, mod = pcall(loader)
    deps_ok = ok and type(mod) == 'table'
    return deps_ok and mod or nil
end

local function load_modules()
    StratData = load_dep(function()
        return require('V2.Mechanics.enemy_commander_strategicData')
    end)
    StratRule = load_dep(function()
        return require('V2.Mechanics.enemy_commander_strategic')
    end)
    StratAdapter = load_dep(function()
        return require('AI.V2_Strategies.V2_AI_Strategic')
    end)
end

load_modules()

-- Volatile per-VM host state (never stored on TGWStrategicAI or serialized by SaveLoad).
local HOST = {
    stock_ok = stock_ok,
    deps_ok = deps_ok,
    data = StratData,
    rule = StratRule,
    adapter = StratAdapter,
    witness = nil,
    orig_init = type(InitializeAI) == 'function' and InitializeAI or nil,
    orig_update = type(UpdateAI) == 'function' and UpdateAI or nil,
}

local function emit_witness(event_name, ...)
    local w = HOST.witness
    if type(w) == 'table' and type(w[event_name]) == 'function' then
        pcall(w[event_name], ...)
    end
end

local function update_cashflow(ai)
    local cfg = HOST.data
    local gross = HOST.adapter.estimate_gross_income(ai, PGGame, cfg)
    local cur_gold = tonumber(ai.StrategicGoldBalance) or 0
    local chunk = tonumber(ai.StrategicGoldToSupplyConversionAmount) or cfg.default_supply_chunk
    local cf = HOST.rule.compute_cashflow(
        gross,
        cur_gold,
        ai._v2_c_last_end_gold,
        ai._v2_c_ema_net,
        ai._v2_c_ema_drain,
        chunk,
        cfg
    )
    ai._v2_c_gross = cf.gross
    ai._v2_c_ema_net = cf.ema_net
    ai._v2_c_ema_drain = cf.ema_drain
    ai._v2_c_econ_health = cf.econ_health
    ai._v2_c_reserve_inf = cf.reserve_inf
    ai._v2_c_reserve_major = cf.reserve_major
    ai._v2_c_cashflow_round = tonumber(ai.GameRound) or 0
end

local function ensure_cashflow_for_round(ai)
    local round = tonumber(ai.GameRound) or 0
    if ai._v2_c_cashflow_round ~= round or ai._v2_c_reserve_major == nil then
        update_cashflow(ai)
    end
end

local function analyze_front_and_set_limits(ai)
    local cfg = HOST.data
    local def_ratio = tonumber(ai.Defense_CorpsVersusEnemyRatio) or cfg.default_def_ratio
    local pri_mult = tonumber(ai.AttackPlanning_PrimaryAssaultScoreTarget) or cfg.default_pri_mult
    local stats, front_threat = HOST.adapter.collect_front_stats(ai, def_ratio)
    local costs = {
        inf = HOST.adapter.first_buildable_cost(PGAI, ai.TYPE_INFANTRY, cfg.default_inf_cost),
        tank = HOST.adapter.first_buildable_cost(PGAI, ai.TYPE_TANK, cfg.default_tank_cost),
        arty = HOST.adapter.first_buildable_cost(PGAI, ai.TYPE_ARTILLERY, cfg.default_arty_cost),
        air = HOST.adapter.first_buildable_cost(PGAI, ai.TYPE_AIRCRAFT, cfg.default_air_cost),
    }
    local supply = {
        balance = tonumber(ai.StrategicSupplyBalance) or 0,
        assault_min = tonumber(ai.Supply_PlannedAssaultMinimum) or cfg.default_supply_assault_min,
        desired_min = tonumber(ai.Supply_DesiredMinimumBalance) or cfg.default_supply_desired_min,
    }
    local ratios = {
        def_ratio = def_ratio,
        pri_mult = pri_mult,
        min_attack_corps = tonumber(ai.Behavior_MinimumAttackCorps) or cfg.default_min_attack_corps,
    }
    local lim = HOST.rule.compute_dynamic_limits(stats, supply, costs, ratios, ai._v2_c_econ_health, cfg)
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
    ai.BuildingPriorities = {
        SupplyDepot = 1,
        Hospital = 2,
        Airfield = 3,
        Garage = 4,
        Canteen = 5,
        SafeHouse = 6,
    }
    ai._v2_c_front_threat = front_threat
    ai._v2_c_front_count = stats.front_count
    ai._v2_strat_schema = cfg.schema
end

local function build_support_targets(ai)
    local cfg = HOST.data
    local regions = type(ai.OwnedRegions) == 'table' and ai.OwnedRegions or {}
    local planned = HOST.adapter.planned_attack_set(ai)
    local pri_mult = tonumber(ai.AttackPlanning_PrimaryAssaultScoreTarget) or cfg.default_pri_mult
    local def_ratio = tonumber(ai.Defense_CorpsVersusEnemyRatio) or cfg.default_def_ratio
    local rail = ai._v2_c_stack_safety_rail
    if rail == nil then
        rail = ai._v2_s_cpp_refused_stack == true and 1 or cfg.rail_default_support_stack
    end
    local caps =
        HOST.rule.compute_support_targets(regions, ai._v2_c_front_threat, planned, pri_mult, def_ratio, rail)
    ai._v2_c_cap_tanks = caps.tanks
    ai._v2_c_cap_arty = caps.arty
    ai._v2_c_cap_air = caps.air
end

local function run_conduct_espionage(ai)
    ai:UpdateCurrency(true)
    ensure_cashflow_for_round(ai)
    local reserve_major = tonumber(ai._v2_c_reserve_major) or 1000
    if (tonumber(ai.StrategicGoldBalance) or 0) < reserve_major then
        return
    end
    return ai._v2_c_orig_espionage(ai)
end

local function num(v, fallback)
    local n = tonumber(v)
    return n == nil and fallback or n
end

local function desired_supply_target(ai)
    local gold = num(ai.StrategicGoldBalance, 0)
    if gold > num(ai.Gold_ConvertAbundantSupplyTotal, 0) then
        return num(ai.Supply_DesiredMaximumBalance, 3000)
    end
    return num(ai.Supply_DesiredMinimumBalance, 1500)
end

local function run_convert_currency(ai)
    ai:UpdateCurrency(true)
    ensure_cashflow_for_round(ai)
    local cfg = HOST.data
    local reserve_major = num(ai._v2_c_reserve_major, 1000)
    local reserve_inf = num(ai._v2_c_reserve_inf, cfg.default_supply_chunk)
    local desired = desired_supply_target(ai)
    local chunk = num(ai.StrategicGoldToSupplyConversionAmount, cfg.default_supply_chunk)
    local low_sup_thr = num(ai.Supply_PlannedAssaultMinimum, cfg.default_supply_assault_min) * 2
    local count = 0
    while num(ai.StrategicSupplyBalance, 0) < desired and count < 5 do
        local floor_g = num(ai.StrategicSupplyBalance, 0) < low_sup_thr and reserve_inf or reserve_major
        local gold = num(ai.StrategicGoldBalance, 0)
        if (gold - chunk) < floor_g then
            break
        end
        local ratio = PGAI.AIUtilStrategic_Get_Strategic_Resource_To_Supply_Conversion_Rate()
        local supply_amt = math.floor((chunk * ratio) + 0.5)
        PGAI.AIUtilStrategic_Convert_Resources_To_Supply(chunk)
        ai.StrategicGoldBalance = gold - chunk
        ai.StrategicSupplyBalance = num(ai.StrategicSupplyBalance, 0) + supply_amt
        count = count + 1
    end
end

local function run_purchase(ai)
    ai:UpdateCurrency(true)
    ensure_cashflow_for_round(ai)
    analyze_front_and_set_limits(ai)
    local reserve_inf = tonumber(ai._v2_c_reserve_inf) or HOST.data.default_supply_chunk
    if (tonumber(ai.StrategicGoldBalance) or 0) <= reserve_inf then
        return
    end
    ai:BuildCorpsShoppingList()
    ai:PurchaseUnits()
end

local function run_purchase_units(ai)
    local cfg = HOST.data
    local reserve_major = tonumber(ai._v2_c_reserve_major) or 1000
    local reserve_inf = tonumber(ai._v2_c_reserve_inf) or cfg.default_supply_chunk
    local inf_cost = HOST.adapter.first_buildable_cost(PGAI, ai.TYPE_INFANTRY, cfg.default_inf_cost)
    local idx = 1
    while idx <= #ai.CorpsShoppingList do
        ai:UpdateCurrency(true)
        local build_obj = ai.CorpsShoppingList[idx]
        local build_cost = tonumber(ai.CorpsShoppingListPrices[idx]) or 0
        local req_floor = (build_cost <= inf_cost * cfg.inf_cost_mult_floor) and reserve_inf or reserve_major
        if ((tonumber(ai.StrategicGoldBalance) or 0) - build_cost) >= req_floor then
            local ok = PGAI.AIUtilStrategic_Build_Object(build_obj, 0)
            if ok then
                table.remove(ai.CorpsShoppingList, idx)
                table.remove(ai.CorpsShoppingListPrices, idx)
                ai:UpdateCurrency(true)
                ai.InitialHeatMapDone = false
            else
                idx = idx + 1
            end
        else
            table.remove(ai.CorpsShoppingList, idx)
            table.remove(ai.CorpsShoppingListPrices, idx)
        end
    end
end

local function run_conduct_movement(ai)
    ensure_cashflow_for_round(ai)
    analyze_front_and_set_limits(ai)
    ai._v2_c_targets_ready = false
    local before_snap = HOST.adapter.snapshot_support_counts(ai, PGAI)
    local res = ai._v2_c_orig_conduct_move(ai)
    local stack_events = HOST.adapter.inspect_support_stack_moves(ai, PGAI, before_snap)
    for i = 1, #stack_events do
        local ev = stack_events[i]
        if not ev.accepted then
            ai._v2_s_cpp_refused_stack = true
        end
        emit_witness('on_support_stack_check', ev)
    end
    return res
end

local function run_can_move_corps(ai, regions, from_idx, to_idx, move_type, nat_check)
    local is_air = move_type == ai.MOVEMENT_TYPE_AIRCRAFT
    local is_arty = move_type == ai.MOVEMENT_TYPE_ARTILLERY
    local is_tank = move_type == ai.MOVEMENT_TYPE_TANKS
    if not (is_air or is_arty or is_tank) then
        return ai._v2_c_orig_can_move(ai, regions, from_idx, to_idx, move_type, nat_check)
    end
    if not ai._v2_c_targets_ready then
        build_support_targets(ai)
        ai._v2_c_targets_ready = true
    end
    local src = regions[from_idx]
    local dst = regions[to_idx]
    local cap_tbl, cur_dst, cur_src, mov_src
    if is_air then
        cap_tbl = ai._v2_c_cap_air or {}
        cur_dst, cur_src, mov_src = dst.Aircraft, src.Aircraft, src.MovableAircraft
    elseif is_arty then
        cap_tbl = ai._v2_c_cap_arty or {}
        cur_dst, cur_src, mov_src = dst.Artillery, src.Artillery, src.MovableArtillery
    else
        cap_tbl = ai._v2_c_cap_tanks or {}
        cur_dst, cur_src, mov_src = dst.Tanks, src.Tanks, src.MovableTanks
    end
    local planned = HOST.adapter.planned_attack_set(ai)
    return HOST.rule.can_move_support(src, dst, cap_tbl, planned, cur_src, cur_dst, mov_src)
end

local function execute_building_selection(ai, sorted, reserve_inf, reserve_major, cap, one_per_region)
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
        if (not one_per_region or not built_region[c.RegionID]) and not built_cat[rkey] then
            ai:UpdateCurrency(true)
            local gold = tonumber(ai.StrategicGoldBalance) or 0
            local floor_g = HOST.rule.required_build_floor(c, reserve_inf, reserve_major, cfg)
            if (gold - c.Cost) >= floor_g then
                local ok = PGAI.AIUtilStrategic_Build_Object(c.Name, c.RegionID)
                if ok then
                    built_count = built_count + 1
                    built_region[c.RegionID] = true
                    built_cat[rkey] = true
                    ai:UpdateCurrency(true)
                    emit_witness('on_structure_built', c, built_count)
                end
            end
        end
    end
end

local function run_build_structures(ai)
    ai:UpdateCurrency(true)
    ensure_cashflow_for_round(ai)
    local cfg = HOST.data
    local rows = HOST.adapter.collect_heatmap_rows(ai)
    ai._v2_n_combat_heat = HOST.rule.update_combat_heat(ai._v2_n_combat_heat, rows, cfg)
    local use_floor = ai._v2_n_disable_cash_floor ~= true
    local reserve_inf = use_floor and (tonumber(ai._v2_c_reserve_inf) or cfg.default_supply_chunk) or 0
    local reserve_major = use_floor and (tonumber(ai._v2_c_reserve_major) or 1000) or 0
    if (tonumber(ai.StrategicGoldBalance) or 0) <= reserve_inf then
        return
    end
    local cap = tonumber(ai._v2_build_cap)
    if cap == nil then
        cap = cfg.rail_default_build_cap
    end
    local one_per_region = ai._v2_n_one_per_region ~= false
    local candidates = HOST.adapter.gather_building_candidates(ai, PGAI, PGGame, HOST.rule, cfg)
    if #candidates == 0 then
        return
    end
    local sorted = HOST.rule.sort_building_candidates(candidates)
    execute_building_selection(ai, sorted, reserve_inf, reserve_major, cap, one_per_region)
end

local function install_hooks(ai)
    if not HOST.deps_ok or type(ai) ~= 'table' then
        return false
    end
    if not ai._v2_strat_installed then
        ai._v2_strat_installed = true
        ai._v2_c_orig_on_cleared = ai.OnAIClearedToStart
        ai._v2_c_orig_end_turn = ai.EndTurn
        ai._v2_c_orig_conduct_move = ai.ConductMovement
        ai._v2_c_orig_can_move = ai.CanMoveCorps
        ai._v2_c_orig_plan_attacks = ai.PlanAttacks
        ai._v2_c_orig_espionage = ai.ConductEspionage
    end
    -- Every callback bound on TGWStrategicAI is a zero-upvalue global function for SaveLoad safety.
    ai.ConductEspionage = V2_BestAI_Strat_ConductEspionage
    ai.OnAIClearedToStart = V2_BestAI_Strat_OnAIClearedToStart
    ai.EndTurn = V2_BestAI_Strat_EndTurn
    ai.ConvertCurrencyToSupply = V2_BestAI_Strat_ConvertCurrency
    ai.Purchase = V2_BestAI_Strat_Purchase
    ai.PurchaseUnits = V2_BestAI_Strat_PurchaseUnits
    ai.PlanAttacks = V2_BestAI_Strat_PlanAttacks
    ai.ConductMovement = V2_BestAI_Strat_ConductMovement
    ai.CanMoveCorps = V2_BestAI_Strat_CanMoveCorps
    ai.BuildStructures = V2_BestAI_Strat_BuildStructures
    return true
end

local DISPATCH = {
    espionage = run_conduct_espionage,
    convert = run_convert_currency,
    purchase = run_purchase,
    purchase_units = run_purchase_units,
    movement = run_conduct_movement,
    can_move = run_can_move_corps,
    build_structures = run_build_structures,
    on_cleared = function(data, params)
        local ai = (type(params) == 'table' and params.self) or TGWStrategicAI
        ai:UpdateCurrency(true)
        ensure_cashflow_for_round(ai)
        emit_witness('on_turn_cleared', ai)
        return ai._v2_c_orig_on_cleared(data, params)
    end,
    end_turn = function(ai)
        ai:UpdateCurrency(true)
        ai._v2_c_last_end_gold = tonumber(ai.StrategicGoldBalance) or 0
        ai._v2_c_cashflow_round = nil
        return ai._v2_c_orig_end_turn(ai)
    end,
    plan_attacks = function(ai)
        ensure_cashflow_for_round(ai)
        analyze_front_and_set_limits(ai)
        return ai._v2_c_orig_plan_attacks(ai)
    end,
    init = function(player_id, faction_type)
        if HOST.deps_ok and type(TGWStrategicAI) == 'table' then
            install_hooks(TGWStrategicAI)
        end
        if type(HOST.orig_init) == 'function' then
            HOST.orig_init(player_id, faction_type)
        end
        if HOST.deps_ok and type(TGWStrategicAI) == 'table' then
            update_cashflow(TGWStrategicAI)
            analyze_front_and_set_limits(TGWStrategicAI)
            emit_witness('on_init', TGWStrategicAI)
        end
    end,
    update = function()
        if type(HOST.orig_update) == 'function' then
            HOST.orig_update()
        end
        if HOST.deps_ok and type(TGWStrategicAI) == 'table' then
            if
                TGWStrategicAI._v2_strat_schema ~= HOST.data.schema or not TGWStrategicAI._v2_strat_installed
            then
                install_hooks(TGWStrategicAI)
                update_cashflow(TGWStrategicAI)
                analyze_front_and_set_limits(TGWStrategicAI)
                emit_witness('on_migrated', TGWStrategicAI)
            end
        end
    end,
}

function V2_BestAI_Strat_Dispatch(op, ...)
    local fn = DISPATCH[op]
    if type(fn) == 'function' then
        return fn(...)
    end
    return nil
end

function V2_BestAI_Strat_AttachWitness(w)
    HOST.witness = type(w) == 'table' and w or nil
end

-- Zero-upvalue global callbacks bound onto TGWStrategicAI (safe under Save/Load serialization).
function V2_BestAI_Strat_ConductEspionage(self)
    return V2_BestAI_Strat_Dispatch('espionage', self)
end

function V2_BestAI_Strat_OnAIClearedToStart(data, params)
    return V2_BestAI_Strat_Dispatch('on_cleared', data, params)
end

function V2_BestAI_Strat_EndTurn(self)
    return V2_BestAI_Strat_Dispatch('end_turn', self)
end

function V2_BestAI_Strat_ConvertCurrency(self)
    return V2_BestAI_Strat_Dispatch('convert', self)
end

function V2_BestAI_Strat_Purchase(self)
    return V2_BestAI_Strat_Dispatch('purchase', self)
end

function V2_BestAI_Strat_PurchaseUnits(self)
    return V2_BestAI_Strat_Dispatch('purchase_units', self)
end

function V2_BestAI_Strat_PlanAttacks(self)
    return V2_BestAI_Strat_Dispatch('plan_attacks', self)
end

function V2_BestAI_Strat_ConductMovement(self)
    return V2_BestAI_Strat_Dispatch('movement', self)
end

function V2_BestAI_Strat_CanMoveCorps(self, regions, from_idx, to_idx, move_type, nat_check)
    return V2_BestAI_Strat_Dispatch('can_move', self, regions, from_idx, to_idx, move_type, nat_check)
end

function V2_BestAI_Strat_BuildStructures(self)
    return V2_BestAI_Strat_Dispatch('build_structures', self)
end

function InitializeAI(player_id, faction_type)
    return V2_BestAI_Strat_Dispatch('init', player_id, faction_type)
end

function UpdateAI()
    return V2_BestAI_Strat_Dispatch('update')
end
