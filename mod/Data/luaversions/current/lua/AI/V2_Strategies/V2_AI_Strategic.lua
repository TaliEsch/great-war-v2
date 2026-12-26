-- Thin game-API strategic adapter & volatile per-VM runtime for Stage 6a + 6b.
-- Reads TGWStrategicAI / PGGame / PGAI into plain tables (supporting LuaJIT FFI cdata HeatMap),
-- dispatches all strategic state transitions through V2/Core + V2/Store, and detects whether C++
-- accepts or refuses stacking >1 support corps of the same type per region.

local M = {}

-- Volatile per-VM host state (lives inside this cached module, NEVER placed in _G or TGWStrategicAI).
---@type table<string, any>
local HOST = {
    deps_ok = false,
    core = nil,
    store = nil,
    util = nil,
    data = nil,
    rule = nil,
    runtime = nil,
    hydrated_root = nil,
    witness = nil,
    orig_init = nil,
    orig_update = nil,
    orig_on_cleared = nil,
    orig_end_turn = nil,
    orig_conduct_move = nil,
    orig_can_move = nil,
    orig_plan_attacks = nil,
    orig_espionage = nil,
    front_threat = {},
    cap_tanks = {},
    cap_arty = {},
    cap_air = {},
    targets_ready = false,
}

local function num(v, fallback)
    local n = tonumber(v)
    return n == nil and fallback or n
end

-- Accepts Lua tables, LuaJIT FFI cdata (real engine LuaHeatMapData*), and userdata proxies; rejects nil.
local function is_indexable(v)
    if v == nil then
        return false
    end
    local t = type(v)
    return t == 'table' or t == 'cdata' or t == 'userdata'
end

local function emit_witness(event_name, ...)
    local w = HOST.witness
    if type(w) == 'table' and type(w[event_name]) == 'function' then
        pcall(w[event_name], ...)
    end
end

local function capture_orig_callbacks(ai)
    if type(ai) ~= 'table' then
        return
    end
    HOST.orig_on_cleared = HOST.orig_on_cleared or ai.OnAIClearedToStart
    HOST.orig_end_turn = HOST.orig_end_turn or ai.EndTurn
    HOST.orig_conduct_move = HOST.orig_conduct_move or ai.ConductMovement
    HOST.orig_can_move = HOST.orig_can_move or ai.CanMoveCorps
    HOST.orig_plan_attacks = HOST.orig_plan_attacks or ai.PlanAttacks
    HOST.orig_espionage = HOST.orig_espionage or ai.ConductEspionage
end

---@param deps table
---@param orig_init function?
---@param orig_update function?
---@param ai table?
---@return boolean
function M.bootstrap(deps, orig_init, orig_update, ai)
    if HOST.deps_ok and HOST.orig_init ~= nil then
        return true
    end
    if type(deps) ~= 'table' then
        return false
    end
    local core, store, util, data, rule = deps.core, deps.store, deps.util, deps.data, deps.rule
    HOST.deps_ok = type(core) == 'table'
        and type(store) == 'table'
        and type(util) == 'table'
        and type(data) == 'table'
        and type(rule) == 'table'
    if not HOST.deps_ok then
        return false
    end
    HOST.core, HOST.store, HOST.util, HOST.data, HOST.rule = core, store, util, data, rule
    HOST.orig_init = HOST.orig_init or orig_init
    HOST.orig_update = HOST.orig_update or orig_update
    capture_orig_callbacks(ai)
    return true
end

---@param w table?
function M.attach_witness(w)
    HOST.witness = type(w) == 'table' and w or nil
end

local function make_runtime_config()
    return {
        schema = 3,
        log_prefix = 'V2 strat ',
        enabled = true,
        effects = false,
        receipt = false,
        max_active = 2,
        max_round = 1000,
    }
end

local function ensure_runtime(env_state)
    if not HOST.deps_ok then
        return nil
    end
    local saved = type(env_state) == 'table' and env_state.root or nil
    if HOST.runtime ~= nil and HOST.hydrated_root == saved then
        return HOST.runtime
    end
    local cfg = make_runtime_config()
    local rt = {
        config = cfg,
        core = HOST.core,
        store = HOST.store,
        util = HOST.util,
        log = {
            result = function() end,
            candidate = function() end,
            ignored = function() end,
            event = function() end,
        },
        modules = { { rule = HOST.rule, data = HOST.data } },
    }
    local is_load = saved ~= nil
    local ok, loaded = pcall(HOST.store.start, rt, 0, saved, is_load)
    local root = (ok and type(loaded) == 'table') and loaded or HOST.store.start(rt, 0, nil, false)
    rt.root = root
    HOST.runtime = rt
    HOST.hydrated_root = root
    if type(env_state) == 'table' then
        env_state.root = root
        env_state.disabled = false
    end
    return rt
end

---@param env_state table?
---@return table?
function M.store_root(env_state)
    local rt = ensure_runtime(env_state)
    return rt and rt.root or nil
end

local function slot_data(rt)
    local slot = rt and rt.root and rt.root.slots and rt.root.slots.enemy_commander_strategic
    if type(slot) == 'table' and slot.disabled ~= true and type(slot.data) == 'table' then
        return slot.data
    end
    return nil
end

local function dispatch_event(env_state, ev_kind, payload)
    local rt = ensure_runtime(env_state)
    if not rt then
        return nil
    end
    HOST.core.dispatch(rt, rt.root, { kind = ev_kind, round = 0, payload = payload })
    if type(env_state) == 'table' then
        env_state.root = rt.root
    end
    HOST.hydrated_root = rt.root
    return slot_data(rt)
end

---@param ai table
---@param game table?
---@param cfg table
---@return number
function M.estimate_gross_income(ai, game, cfg)
    local base = cfg.default_base_income
    if type(game) == 'table' and type(game.Get_Object_Attribute_Value) == 'function' and ai.AIPlayer then
        local ok, v = pcall(game.Get_Object_Attribute_Value, ai.AIPlayer, 'StrategicResourcesPerTurn')
        if ok and type(v) == 'number' and v > 0 then
            base = v
        end
    end
    local owned = num(ai.TotalOwnedRegions, 0)
    if owned <= 0 then
        owned = cfg.default_owned_regions
    end
    return base + cfg.income_per_region * owned
end

---@param pgai table?
---@param corps_type any
---@param fallback_cost number
---@return number
function M.first_buildable_cost(pgai, corps_type, fallback_cost)
    if type(pgai) ~= 'table' or type(pgai.AIUtilStrategic_Get_Buildable_Object_List_Count) ~= 'function' then
        return fallback_cost
    end
    local ok_cnt, cnt = pcall(pgai.AIUtilStrategic_Get_Buildable_Object_List_Count, corps_type)
    if not ok_cnt or type(cnt) ~= 'number' or cnt <= 0 then
        return fallback_cost
    end
    local ok_lst, lst = pcall(pgai.AIUtilStrategic_Get_Buildable_Object_List, corps_type)
    if not ok_lst or not is_indexable(lst) or lst[0] == nil then
        return fallback_cost
    end
    local c = tonumber(lst[0].BuildCost)
    return (c and c > 0) and c or fallback_cost
end

---@param ai table
---@return table<integer, boolean>
function M.planned_attack_set(ai)
    local set = {}
    if type(ai.AssaultsPlanned) ~= 'table' then
        return set
    end
    for i = 1, #ai.AssaultsPlanned do
        local a = ai.AssaultsPlanned[i]
        if a and a.AttackingRegion ~= nil then
            set[a.AttackingRegion] = true
        end
    end
    return set
end

---@param pgai table?
---@param rid integer
---@param cat any
---@param fallback number?
---@return number
function M.live_corps(pgai, rid, cat, fallback)
    if type(pgai) == 'table' and type(pgai.AIUtilStrategic_Get_Region_Corps_Type_Count) == 'function' then
        local ok, v = pcall(pgai.AIUtilStrategic_Get_Region_Corps_Type_Count, rid, cat)
        if ok and type(v) == 'number' then
            return v
        end
    end
    return num(fallback, 0)
end

local function max_adjacent_enemy_inf(ai, rid)
    local adj_max = 0
    local fronts = ai:Get_Region_Fronts(rid, false)
    if type(fronts) ~= 'table' then
        return 0
    end
    for j = 1, #fronts do
        local e_inf = num(ai.RegionInfantry[fronts[j]], 0)
        if e_inf > adj_max then
            adj_max = e_inf
        end
    end
    return adj_max
end

---@param ai table
---@param def_ratio number
---@return table, table<integer, number>
function M.collect_front_stats(ai, def_ratio)
    local hm_size = num(ai.HeatMapSize, 0)
    local stats = {
        inf_total = 0,
        front_count = 0,
        empty_fronts = 0,
        max_enemy_front = 0,
        sum_enemy_front = 0,
        front_def_need = 0,
    }
    local front_threat = {}
    if hm_size <= 0 or not is_indexable(ai.HeatMap) or type(ai.RegionInfantry) ~= 'table' then
        return stats, front_threat
    end
    if next(ai.RegionInfantry) == nil then
        return stats, front_threat
    end
    for i = 0, hm_size - 1 do
        local entry = ai.HeatMap[i]
        if entry and entry.AIOwned then
            local rid = entry.RegionID
            local my_inf = num(ai.RegionInfantry[rid], 0)
            stats.inf_total = stats.inf_total + my_inf
            if entry.FrontLine and not entry.Surrounded then
                stats.front_count = stats.front_count + 1
                if my_inf == 0 then
                    stats.empty_fronts = stats.empty_fronts + 1
                end
                local adj_max = max_adjacent_enemy_inf(ai, rid)
                front_threat[rid] = adj_max
                if adj_max > stats.max_enemy_front then
                    stats.max_enemy_front = adj_max
                end
                stats.sum_enemy_front = stats.sum_enemy_front + adj_max
                stats.front_def_need = stats.front_def_need + math.max(1, math.ceil(adj_max * def_ratio))
            end
        end
    end
    return stats, front_threat
end

---@param ai table
---@return table[]
function M.collect_heatmap_rows(ai)
    local rows = {}
    local hm_size = num(ai.HeatMapSize, 0)
    if hm_size <= 0 or not is_indexable(ai.HeatMap) then
        return rows
    end
    for i = 0, hm_size - 1 do
        local e = ai.HeatMap[i]
        if e then
            rows[#rows + 1] = {
                RegionID = e.RegionID,
                AIOwned = e.AIOwned == true,
                Fatigue = num(e.Fatigue, 0),
                AttackedThisTurn = e.AttackedThisTurn == true,
                CurStars = num(e.CurStars, 0),
                MaxStars = num(e.MaxStars, 0),
            }
        end
    end
    return rows
end

local function get_planned_target_corps(ai, rid)
    if type(ai.AssaultsPlanned) ~= 'table' or not is_indexable(ai.HeatMap) then
        return 0, false
    end
    for i = 1, #ai.AssaultsPlanned do
        local a = ai.AssaultsPlanned[i]
        if a and a.AttackingRegion == rid then
            local tidx = ai:GetHeatMapIndexFromRegionID(a.DefendingRegion)
            local tcorps = 0
            if tidx and ai.HeatMap[tidx] then
                tcorps = num(ai.HeatMap[tidx].Corps, 0)
            end
            return tcorps, true
        end
    end
    return 0, false
end

local function scan_adjacent_enemies(ai, pgai, rid)
    if not is_indexable(ai.HeatMap) then
        return 0, 0
    end
    local fronts = ai:Get_Region_Fronts(rid, false)
    local max_inf, air = 0, 0
    if type(fronts) ~= 'table' then
        return 0, 0
    end
    for j = 1, #fronts do
        local eid = fronts[j]
        local eidx = ai:GetHeatMapIndexFromRegionID(eid)
        if eidx and ai.HeatMap[eidx] and not ai.HeatMap[eidx].Surrounded then
            local ei = M.live_corps(pgai, eid, ai.TYPE_INFANTRY, ai.RegionInfantry and ai.RegionInfantry[eid])
            if ei > max_inf then
                max_inf = ei
            end
            air = air + M.live_corps(pgai, eid, ai.TYPE_AIRCRAFT, ai.RegionAircraft and ai.RegionAircraft[eid])
        end
    end
    return max_inf, air
end

local function read_existing_structures(pgai, game, rid, rule)
    local slist = pgai.AIUtilStrategic_Get_Region_Structures(rid)
    local scnt = num(pgai.AIUtilStrategic_Get_Region_Structures_Count(rid), 0)
    local existing, completed, ex_names = {}, {}, {}
    if not is_indexable(slist) then
        return existing, completed, ex_names, 0
    end
    for j = 0, scnt - 1 do
        local item = slist[j]
        if item then
            local ex_name = game.Char_Ptr_To_LuaString(item.Name, 0)
            local ex_cat = game.Char_Ptr_To_LuaString(item.Category, 0)
            existing[ex_cat] = rule.parse_structure_level(ex_name)
            completed[ex_cat] = item.BuildCompleted == true
            ex_names[ex_cat] = ex_name
        end
    end
    return existing, completed, ex_names, scnt
end

local function build_region_context(ai, pgai, entry, existing, scnt, heat_tbl)
    local rid = entry.RegionID
    local my_inf = M.live_corps(pgai, rid, ai.TYPE_INFANTRY, ai.RegionInfantry and ai.RegionInfantry[rid])
    local my_tanks = M.live_corps(pgai, rid, ai.TYPE_TANK, ai.RegionTanks and ai.RegionTanks[rid])
    local my_arty = M.live_corps(pgai, rid, ai.TYPE_ARTILLERY, ai.RegionArtillery and ai.RegionArtillery[rid])
    local my_air = M.live_corps(pgai, rid, ai.TYPE_AIRCRAFT, ai.RegionAircraft and ai.RegionAircraft[rid])
    local tcorps, is_atk = get_planned_target_corps(ai, rid)
    if is_atk and tcorps <= 0 then
        is_atk = false
    end
    local enemy_max_inf, enemy_air = scan_adjacent_enemies(ai, pgai, rid)
    local conns = type(ai.RegionConnections) == 'table' and ai.RegionConnections[rid] or nil
    return {
        surrounded = entry.Surrounded == true,
        frontline = entry.FrontLine == true,
        my_inf = my_inf,
        my_tanks = my_tanks,
        my_arty = my_arty,
        my_air = my_air,
        total_corps = my_inf + my_tanks + my_arty + my_air,
        planned_target_corps = tcorps,
        is_planned_atk = is_atk,
        enemy_max_inf = enemy_max_inf,
        enemy_air = enemy_air,
        fatigue = num(entry.Fatigue, 0),
        heat = (type(heat_tbl) == 'table' and num(heat_tbl[rid], 0)) or 0,
        stars_lost = math.max(0, num(entry.MaxStars, 0) - num(entry.CurStars, 0)),
        sup_bank = num(ai.StrategicSupplyBalance, 0),
        game_round = num(ai.GameRound, 1),
        conn_cnt = type(conns) == 'table' and #conns or 0,
        existing_count = scnt,
        depot_lvl = num(existing.SupplyDepot, 0),
    }
end

local function offer_is_upgrade_or_new(b_name, b_cat, next_lvl, existing, completed, ex_names)
    local cur_lvl = existing[b_cat]
    if cur_lvl == nil then
        return true
    end
    if completed[b_cat] ~= true then
        return false
    end
    return ex_names[b_cat] ~= b_name and next_lvl > cur_lvl
end

local function append_region_candidates(candidates, ai, pgai, game, entry, rule, cfg, heat_tbl)
    local rid = entry.RegionID
    local bcnt = num(pgai.AIUtilStrategic_Get_Buildable_Structure_List_Count(rid), 0)
    if bcnt <= 0 then
        return
    end
    local blist = pgai.AIUtilStrategic_Get_Buildable_Structure_List(rid)
    if not is_indexable(blist) then
        return
    end
    local existing, completed, ex_names, scnt = read_existing_structures(pgai, game, rid, rule)
    local ctx = build_region_context(ai, pgai, entry, existing, scnt, heat_tbl)
    for k = 0, bcnt - 1 do
        local offer = blist[k]
        if offer then
            local b_name = game.Char_Ptr_To_LuaString(offer.Name, 0)
            local b_cat = game.Char_Ptr_To_LuaString(offer.Category, 0)
            local b_cost = num(offer.BuildCost, 0)
            local next_lvl = rule.parse_structure_level(b_name)
            if offer_is_upgrade_or_new(b_name, b_cat, next_lvl, existing, completed, ex_names) then
                ctx.category = b_cat
                ctx.cost = b_cost
                ctx.cur_lvl = num(existing[b_cat], 0)
                ctx.next_lvl = next_lvl
                local score, essential = rule.score_building_candidate(ctx, cfg)
                if score > 0 then
                    candidates[#candidates + 1] = {
                        RegionID = rid,
                        Name = b_name,
                        Category = b_cat,
                        Cost = b_cost,
                        Level = next_lvl,
                        IsUpgrade = existing[b_cat] ~= nil,
                        IsEssential = essential == true,
                        Score = score,
                    }
                end
            end
        end
    end
end

---@param ai table
---@param pgai table
---@param game table
---@param rule table
---@param cfg table
---@param heat_tbl table<integer, number>?
---@return table[]
function M.gather_building_candidates(ai, pgai, game, rule, cfg, heat_tbl)
    local candidates = {}
    local hm_size = num(ai.HeatMapSize, 0)
    if hm_size <= 0 or not is_indexable(ai.HeatMap) then
        return candidates
    end
    for i = 0, hm_size - 1 do
        local entry = ai.HeatMap[i]
        if entry and entry.AIOwned and entry.FrontLine and not entry.Surrounded then
            append_region_candidates(candidates, ai, pgai, game, entry, rule, cfg, heat_tbl)
        end
    end
    return candidates
end

---@param ai table
---@param pgai table
---@return table<integer, table>
function M.snapshot_support_counts(ai, pgai)
    local snap = {}
    local hm_size = num(ai.HeatMapSize, 0)
    if hm_size <= 0 or not is_indexable(ai.HeatMap) then
        return snap
    end
    local types = { ai.TYPE_TANK, ai.TYPE_ARTILLERY, ai.TYPE_AIRCRAFT }
    for i = 0, hm_size - 1 do
        local e = ai.HeatMap[i]
        if e and e.AIOwned then
            local rid = e.RegionID
            local row = {}
            for t = 1, #types do
                local cat = types[t]
                if cat ~= nil then
                    row[cat] = M.live_corps(pgai, rid, cat, 0)
                end
            end
            snap[rid] = row
        end
    end
    return snap
end

local function support_order_tally(orders, inf_type)
    local inbound, outbound = {}, {}
    for i = 1, #orders do
        local ord = orders[i]
        if ord and ord.Type ~= nil and ord.Type ~= inf_type then
            local ikey = tostring(ord.To) .. ':' .. tostring(ord.Type)
            inbound[ikey] = (inbound[ikey] or 0) + 1
            local okey = tostring(ord.From) .. ':' .. tostring(ord.Type)
            outbound[okey] = (outbound[okey] or 0) + 1
        end
    end
    return inbound, outbound
end

---@param ai table
---@param pgai table
---@param before_snap table<integer, table>
---@return table[]
function M.inspect_support_stack_moves(ai, pgai, before_snap)
    local events = {}
    if type(ai.MovementOrders) ~= 'table' or #ai.MovementOrders == 0 then
        return events
    end
    local inbound, outbound = support_order_tally(ai.MovementOrders, ai.TYPE_INFANTRY)
    local seen = {}
    for i = 1, #ai.MovementOrders do
        local ord = ai.MovementOrders[i]
        if ord and ord.Type ~= nil and ord.Type ~= ai.TYPE_INFANTRY then
            local key = tostring(ord.To) .. ':' .. tostring(ord.Type)
            if not seen[key] and (outbound[key] or 0) == 0 and (inbound[key] or 0) > 0 then
                seen[key] = true
                local row = before_snap[ord.To]
                local before_cnt = row and num(row[ord.Type], 0) or 0
                if before_cnt >= 1 then
                    local after_cnt = M.live_corps(pgai, ord.To, ord.Type, before_cnt)
                    events[#events + 1] = {
                        region = ord.To,
                        corps_type = ord.Type,
                        before = before_cnt,
                        after = after_cnt,
                        accepted = after_cnt > before_cnt,
                    }
                end
            end
        end
    end
    return events
end

local function espionage_cost_for_type(pgai, mtype)
    if mtype == nil or type(pgai) ~= 'table' then
        return 0
    end
    local fn = pgai.AIUtilStrategic_Get_Espionage_Mission_Resource_Cost
    if type(fn) ~= 'function' then
        return 0
    end
    local ok, v = pcall(fn, mtype)
    return (ok and type(v) == 'number' and v > 0) and v or 0
end

local function max_active_espionage_cost(ai, pgai, cfg)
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
            local c = espionage_cost_for_type(pgai, checks[i][2])
            if c > best then
                best = c
            end
        end
    end
    return best > 0 and best or cfg.default_espionage_cost
end

local function ensure_cashflow_for_round(env_state, ai, game)
    local rt = ensure_runtime(env_state)
    local sd = slot_data(rt)
    local round = math.max(0, math.floor(num(ai.GameRound, 0)))
    if sd and sd.cashflow_round == round and sd.reserve_major ~= nil then
        return sd
    end
    local cfg = HOST.data
    return dispatch_event(env_state, 'strat_cashflow', {
        gross = M.estimate_gross_income(ai, game, cfg),
        gold = num(ai.StrategicGoldBalance, 0),
        chunk = num(ai.StrategicGoldToSupplyConversionAmount, cfg.default_supply_chunk),
        round = round,
    })
end

local function analyze_front_and_set_limits(env_state, ai, game, pgai)
    local cfg = HOST.data
    local sd = ensure_cashflow_for_round(env_state, ai, game)
    local def_ratio = num(ai.Defense_CorpsVersusEnemyRatio, cfg.default_def_ratio)
    local pri_mult = num(ai.AttackPlanning_PrimaryAssaultScoreTarget, cfg.default_pri_mult)
    local stats, front_threat = M.collect_front_stats(ai, def_ratio)
    local costs = {
        inf = M.first_buildable_cost(pgai, ai.TYPE_INFANTRY, cfg.default_inf_cost),
        tank = M.first_buildable_cost(pgai, ai.TYPE_TANK, cfg.default_tank_cost),
        arty = M.first_buildable_cost(pgai, ai.TYPE_ARTILLERY, cfg.default_arty_cost),
        air = M.first_buildable_cost(pgai, ai.TYPE_AIRCRAFT, cfg.default_air_cost),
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
    HOST.front_threat = front_threat
    return sd
end

local function build_support_targets(env_state, ai)
    local cfg = HOST.data
    local sd = slot_data(ensure_runtime(env_state))
    local regions = type(ai.OwnedRegions) == 'table' and ai.OwnedRegions or {}
    local planned = M.planned_attack_set(ai)
    local pri_mult = num(ai.AttackPlanning_PrimaryAssaultScoreTarget, cfg.default_pri_mult)
    local def_ratio = num(ai.Defense_CorpsVersusEnemyRatio, cfg.default_def_ratio)
    local rail = ai._v2_c_stack_safety_rail
    if rail == nil then
        rail = (sd and sd.cpp_refused_stack == true) and 1 or cfg.rail_default_support_stack
    end
    local caps =
        HOST.rule.compute_support_targets(regions, HOST.front_threat, planned, pri_mult, def_ratio, rail)
    HOST.cap_tanks, HOST.cap_arty, HOST.cap_air = caps.tanks, caps.arty, caps.air
end

local function run_conduct_espionage(env_state, ai, game, pgai)
    ai:UpdateCurrency(true)
    local sd = ensure_cashflow_for_round(env_state, ai, game)
    local reserve_major = sd and sd.reserve_major or 1000
    local cost = max_active_espionage_cost(ai, pgai, HOST.data)
    if (num(ai.StrategicGoldBalance, 0) - cost) < reserve_major then
        return
    end
    if type(HOST.orig_espionage) == 'function' then
        return HOST.orig_espionage(ai)
    end
end

local function desired_supply_target(ai)
    if num(ai.StrategicGoldBalance, 0) > num(ai.Gold_ConvertAbundantSupplyTotal, 0) then
        return num(ai.Supply_DesiredMaximumBalance, 3000)
    end
    return num(ai.Supply_DesiredMinimumBalance, 1500)
end

local function run_convert_currency(env_state, ai, game, pgai)
    ai:UpdateCurrency(true)
    local cfg = HOST.data
    local sd = ensure_cashflow_for_round(env_state, ai, game)
    local reserve_major = sd and sd.reserve_major or 1000
    local reserve_inf = sd and sd.reserve_inf or cfg.default_supply_chunk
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
        local ratio = pgai.AIUtilStrategic_Get_Strategic_Resource_To_Supply_Conversion_Rate()
        local supply_amt = math.floor((chunk * ratio) + 0.5)
        pgai.AIUtilStrategic_Convert_Resources_To_Supply(chunk)
        ai.StrategicGoldBalance = gold - chunk
        ai.StrategicSupplyBalance = num(ai.StrategicSupplyBalance, 0) + supply_amt
        count = count + 1
    end
end

local function run_purchase(env_state, ai, game, pgai)
    ai:UpdateCurrency(true)
    local sd = analyze_front_and_set_limits(env_state, ai, game, pgai)
    local reserve_inf = sd and sd.reserve_inf or HOST.data.default_supply_chunk
    if num(ai.StrategicGoldBalance, 0) <= reserve_inf then
        return
    end
    ai:BuildCorpsShoppingList()
    ai:PurchaseUnits()
end

local function run_purchase_units(env_state, ai, game, pgai)
    local cfg = HOST.data
    local sd = ensure_cashflow_for_round(env_state, ai, game)
    local reserve_major = sd and sd.reserve_major or 1000
    local reserve_inf = sd and sd.reserve_inf or cfg.default_supply_chunk
    local inf_cost = M.first_buildable_cost(pgai, ai.TYPE_INFANTRY, cfg.default_inf_cost)
    local idx = 1
    while idx <= #ai.CorpsShoppingList do
        ai:UpdateCurrency(true)
        local build_obj = ai.CorpsShoppingList[idx]
        local build_cost = num(ai.CorpsShoppingListPrices[idx], 0)
        local req_floor = (build_cost <= inf_cost * cfg.inf_cost_mult_floor) and reserve_inf or reserve_major
        if (num(ai.StrategicGoldBalance, 0) - build_cost) >= req_floor then
            local ok = pgai.AIUtilStrategic_Build_Object(build_obj, 0)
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

local function run_conduct_movement(env_state, ai, game, pgai)
    analyze_front_and_set_limits(env_state, ai, game, pgai)
    HOST.targets_ready = false
    local before_snap = M.snapshot_support_counts(ai, pgai)
    local res = type(HOST.orig_conduct_move) == 'function' and HOST.orig_conduct_move(ai) or nil
    local stack_events = M.inspect_support_stack_moves(ai, pgai, before_snap)
    for i = 1, #stack_events do
        local ev = stack_events[i]
        if not ev.accepted then
            dispatch_event(env_state, 'strat_stack_refused', {})
        end
        emit_witness('on_support_stack_check', ev)
    end
    return res
end

local function run_can_move_corps(env_state, ai, regions, from_idx, to_idx, move_type, nat_check)
    local is_air = move_type == ai.MOVEMENT_TYPE_AIRCRAFT
    local is_arty = move_type == ai.MOVEMENT_TYPE_ARTILLERY
    local is_tank = move_type == ai.MOVEMENT_TYPE_TANKS
    if not (is_air or is_arty or is_tank) then
        if type(HOST.orig_can_move) == 'function' then
            return HOST.orig_can_move(ai, regions, from_idx, to_idx, move_type, nat_check)
        end
        return 0, 'no stock can_move'
    end
    if not HOST.targets_ready then
        build_support_targets(env_state, ai)
        HOST.targets_ready = true
    end
    local src = regions[from_idx]
    local dst = regions[to_idx]
    local cap_tbl, cur_dst, cur_src, mov_src
    if is_air then
        cap_tbl, cur_dst, cur_src, mov_src = HOST.cap_air, dst.Aircraft, src.Aircraft, src.MovableAircraft
    elseif is_arty then
        cap_tbl, cur_dst, cur_src, mov_src = HOST.cap_arty, dst.Artillery, src.Artillery, src.MovableArtillery
    else
        cap_tbl, cur_dst, cur_src, mov_src = HOST.cap_tanks, dst.Tanks, src.Tanks, src.MovableTanks
    end
    local planned = M.planned_attack_set(ai)
    return HOST.rule.can_move_support(
        src,
        dst,
        cap_tbl,
        planned,
        cur_src,
        cur_dst,
        mov_src,
        nat_check,
        ai.NationalityFrench
    )
end

local function execute_building_selection(ai, pgai, sorted, reserve_inf, reserve_major, cap, one_per_region)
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
            local gold = num(ai.StrategicGoldBalance, 0)
            local floor_g = HOST.rule.required_build_floor(c, reserve_inf, reserve_major, cfg)
            if (gold - c.Cost) >= floor_g then
                local ok = pgai.AIUtilStrategic_Build_Object(c.Name, c.RegionID)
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

local function run_build_structures(env_state, ai, game, pgai)
    ai:UpdateCurrency(true)
    local cfg = HOST.data
    local sd = ensure_cashflow_for_round(env_state, ai, game)
    local rows = M.collect_heatmap_rows(ai)
    sd = dispatch_event(env_state, 'strat_heat', { rows = rows }) or sd
    local use_floor = ai._v2_n_disable_cash_floor ~= true
    local reserve_inf = use_floor and (sd and sd.reserve_inf or cfg.default_supply_chunk) or 0
    local reserve_major = use_floor and (sd and sd.reserve_major or 1000) or 0
    if num(ai.StrategicGoldBalance, 0) <= reserve_inf then
        return
    end
    local cap = tonumber(ai._v2_build_cap)
    if cap == nil then
        cap = cfg.rail_default_build_cap
    end
    local one_per_region = ai._v2_n_one_per_region ~= false
    local heat_tbl = sd and sd.combat_heat or {}
    local candidates = M.gather_building_candidates(ai, pgai, game, HOST.rule, cfg, heat_tbl)
    if #candidates == 0 then
        return
    end
    local sorted = HOST.rule.sort_building_candidates(candidates)
    execute_building_selection(ai, pgai, sorted, reserve_inf, reserve_major, cap, one_per_region)
end

local function install_hooks(ai, hooks)
    if not HOST.deps_ok or type(ai) ~= 'table' or type(hooks) ~= 'table' then
        return false
    end
    ai.ConductEspionage = hooks.espionage
    ai.OnAIClearedToStart = hooks.on_cleared
    ai.EndTurn = hooks.end_turn
    ai.ConvertCurrencyToSupply = hooks.convert
    ai.Purchase = hooks.purchase
    ai.PurchaseUnits = hooks.purchase_units
    ai.PlanAttacks = hooks.plan_attacks
    ai.ConductMovement = hooks.movement
    ai.CanMoveCorps = hooks.can_move
    ai.BuildStructures = hooks.build_structures
    return true
end

local OPS = {
    espionage = function(env_state, ai, game, pgai)
        return run_conduct_espionage(env_state, ai, game, pgai)
    end,
    convert = function(env_state, ai, game, pgai)
        return run_convert_currency(env_state, ai, game, pgai)
    end,
    purchase = function(env_state, ai, game, pgai)
        return run_purchase(env_state, ai, game, pgai)
    end,
    purchase_units = function(env_state, ai, game, pgai)
        return run_purchase_units(env_state, ai, game, pgai)
    end,
    movement = function(env_state, ai, game, pgai)
        return run_conduct_movement(env_state, ai, game, pgai)
    end,
    can_move = function(env_state, ai, _, _, regions, from_idx, to_idx, move_type, nat_check)
        return run_can_move_corps(env_state, ai, regions, from_idx, to_idx, move_type, nat_check)
    end,
    build_structures = function(env_state, ai, game, pgai)
        return run_build_structures(env_state, ai, game, pgai)
    end,
    on_cleared = function(env_state, ai, game, _, data, params)
        ai:UpdateCurrency(true)
        ensure_cashflow_for_round(env_state, ai, game)
        emit_witness('on_turn_cleared', ai)
        if type(HOST.orig_on_cleared) == 'function' then
            return HOST.orig_on_cleared(data, params)
        end
    end,
    end_turn = function(env_state, ai)
        ai:UpdateCurrency(true)
        dispatch_event(env_state, 'strat_cashflow', {
            end_turn = true,
            gold = num(ai.StrategicGoldBalance, 0),
        })
        if type(HOST.orig_end_turn) == 'function' then
            return HOST.orig_end_turn(ai)
        end
    end,
    plan_attacks = function(env_state, ai, game, pgai)
        analyze_front_and_set_limits(env_state, ai, game, pgai)
        if type(HOST.orig_plan_attacks) == 'function' then
            return HOST.orig_plan_attacks(ai)
        end
    end,
    init = function(env_state, ai, game, pgai, player_id, faction_type, hooks)
        if HOST.deps_ok and type(ai) == 'table' then
            install_hooks(ai, hooks)
        end
        if type(HOST.orig_init) == 'function' then
            HOST.orig_init(player_id, faction_type)
        end
        if HOST.deps_ok and type(ai) == 'table' then
            analyze_front_and_set_limits(env_state, ai, game, pgai)
            emit_witness('on_init', ai)
        end
    end,
    update = function(env_state, ai, game, pgai, hooks)
        if type(HOST.orig_update) == 'function' then
            HOST.orig_update()
        end
        if HOST.deps_ok and type(ai) == 'table' then
            local rt = ensure_runtime(env_state)
            if rt and ai.BuildStructures ~= hooks.build_structures then
                install_hooks(ai, hooks)
                analyze_front_and_set_limits(env_state, ai, game, pgai)
                emit_witness('on_rehydrated', ai)
            end
        end
    end,
}

---@param op string
---@param env_state table?
---@param ai table?
---@param game table?
---@param pgai table?
---@param ... any
---@return any
function M.handle(op, env_state, ai, game, pgai, ...)
    if not HOST.deps_ok then
        return nil
    end
    local fn = OPS[op]
    if type(fn) == 'function' then
        return fn(env_state, ai, game, pgai, ...)
    end
    return nil
end

---@param flag boolean
function M.set_targets_ready(flag)
    HOST.targets_ready = flag == true
end

return M
