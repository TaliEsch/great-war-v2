-- Stage 6a + 6b Strategic Enemy Commander pure rules (gq-ai-desk-3 Arm C + gq-ai-desk-4 Arm N).
-- Pure deterministic Lua 5.1: zero engine calls, zero RNG, zero difficulty reads.
---@class V2StrategicState: V2RuleState
---@field schema? integer
---@field gross? number
---@field ema_net? number
---@field ema_drain? number
---@field econ_health? number
---@field reserve_inf? number
---@field reserve_major? number
---@field last_end_gold? number
---@field cashflow_round? integer
---@field cpp_refused_stack? boolean -- legacy read-only field kept for save compatibility
---@field combat_heat? table<integer, number>

---@class V2StrategicEvent: V2Event
---@field payload? table

local M = {
    id = 'enemy_commander_strategic',
    version = 1,
    events = {
        strat_cashflow = true,
        strat_heat = true,
    },
}

local STATE_KEYS = {
    schema = 'number',
    gross = 'number',
    ema_net = 'number',
    ema_drain = 'number',
    econ_health = 'number',
    reserve_inf = 'number',
    reserve_major = 'number',
    last_end_gold = 'number',
    cashflow_round = 'number',
    cpp_refused_stack = 'boolean',
    combat_heat = 'table',
}

local function num(v, fallback)
    local n = tonumber(v)
    if n == nil then
        return fallback
    end
    return n
end

local function clamp(v, lo, hi)
    if v < lo then
        return lo
    end
    if v > hi then
        return hi
    end
    return v
end

local function is_finite_num(v)
    return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge
end

local function valid_heat_table(tbl)
    for k, v in pairs(tbl) do
        if type(k) ~= 'number' or k < 0 or math.floor(k) ~= k then
            return false
        end
        if not is_finite_num(v) or v < 0 then
            return false
        end
    end
    return true
end

---@param state V2StrategicState
---@param cfg table
---@param round integer
---@param util table
---@return boolean
function M.valid(state, cfg, round, util)
    if type(state) ~= 'table' or type(cfg) ~= 'table' or type(util) ~= 'table' then
        return false
    end
    if type(round) ~= 'number' or round < 0 or math.floor(round) ~= round then
        return false
    end
    for k, v in pairs(state) do
        local expect = STATE_KEYS[k]
        if expect == nil or type(v) ~= expect then
            return false
        end
        if expect == 'number' and not is_finite_num(v) then
            return false
        end
        if k == 'combat_heat' and not valid_heat_table(v) then
            return false
        end
    end
    return true
end

---@param name any
---@return number
function M.parse_structure_level(name)
    if type(name) ~= 'string' then
        return 1
    end
    local d = string.match(name, '_0?(%d+)$')
    return tonumber(d) or 1
end

---@param gross number
---@param cur_gold number
---@param last_end_gold number?
---@param prev_net number?
---@param prev_drain number?
---@param chunk number?
---@param cfg table
---@return table
function M.compute_cashflow(gross, cur_gold, last_end_gold, prev_net, prev_drain, chunk, cfg)
    local g = math.max(1, num(gross, cfg.default_base_income))
    local gold = num(cur_gold, 0)
    local alpha = cfg.ema_alpha
    local ema_net = g
    local ema_drain = 0
    if last_end_gold ~= nil then
        local net_inflow = gold - num(last_end_gold, 0)
        local observed_drain = math.max(0, g - net_inflow)
        ema_net = alpha * net_inflow + (1.0 - alpha) * num(prev_net, g)
        ema_drain = alpha * observed_drain + (1.0 - alpha) * num(prev_drain, 0)
    end
    local econ_health = clamp(ema_net / g, cfg.econ_health_min, cfg.econ_health_max)
    local inf_floor = math.max(1, num(chunk, cfg.default_supply_chunk))
    local major_floor = math.max(inf_floor, math.floor(math.max(cfg.major_income_share * g, ema_drain)))
    return {
        gross = g,
        ema_net = ema_net,
        ema_drain = ema_drain,
        econ_health = econ_health,
        reserve_inf = inf_floor,
        reserve_major = major_floor,
    }
end

local function compute_support_build_caps(inf_total, inf_deficit, max_planned, costs, econ_health)
    if inf_deficit > 0 then
        return 0, 0, 0
    end
    local inf_cost = costs.inf
    local branch_budget = (inf_total * inf_cost / 3.0) * econ_health
    local axis_bonus = math.floor(max_planned * econ_health)
    local tanks = math.floor(branch_budget / math.max(inf_cost, costs.tank)) + axis_bonus
    local arty = math.floor(branch_budget / math.max(inf_cost, costs.arty)) + axis_bonus
    local air = math.floor(branch_budget / math.max(inf_cost, costs.air)) + axis_bonus
    return tanks, arty, air
end

---@param stats table
---@param supply table
---@param costs table
---@param ratios table
---@param econ_health number?
---@param cfg table
---@return table
function M.compute_dynamic_limits(stats, supply, costs, ratios, econ_health, cfg)
    local front_count = stats.front_count > 0 and stats.front_count or cfg.default_front_count
    local inf_total = stats.inf_total > 0 and stats.inf_total or cfg.default_inf_total
    local max_enemy = num(stats.max_enemy_front, 0)
    local avg_enemy = num(stats.sum_enemy_front, 0) / front_count
    local avg_inf = inf_total / front_count
    local def_ratio = num(ratios.def_ratio, cfg.default_def_ratio)
    local pri_mult = num(ratios.pri_mult, cfg.default_pri_mult)
    local min_atk_cfg = num(ratios.min_attack_corps, cfg.default_min_attack_corps)

    -- Safety rail (d): frontline garrison floor clamped strictly to [1, 2].
    local density_def = math.floor((avg_inf * 0.5) + 0.5)
    local enemy_def = math.max(1, math.ceil(avg_enemy * def_ratio))
    local min_def =
        clamp(math.min(density_def, enemy_def), cfg.rail_min_defense_floor, cfg.rail_min_defense_ceil)
    local max_def =
        math.max(min_def + 1, math.min(math.ceil(max_enemy * def_ratio) + 1, math.ceil(avg_inf) + 2))

    -- Safety rail (b): Behavior_MaximumAttackCorps <= 12 (matches stock AutoResolve attackerTotal cap).
    local engine_max_atk = cfg.rail_max_attack_corps
    local spare_inf = math.max(0, inf_total - num(stats.front_def_need, 0))
    local sup_now = num(supply.balance, 0)
    local sup_min = math.max(1, num(supply.assault_min, cfg.default_supply_assault_min))
    local sup_slots = math.floor(sup_now / sup_min)
    local target_need = math.min(engine_max_atk, math.ceil(math.max(2, max_enemy) * pri_mult))
    local per_axis_spare = math.max(min_atk_cfg, target_need - min_def)
    local inf_slots = math.floor(spare_inf / per_axis_spare)
    local max_planned = math.max(1, math.min(math.max(1, sup_slots), math.max(1, inf_slots)))
    local max_per_turn = math.max(max_planned, sup_slots + 1)

    local spare_share = min_def + math.floor(spare_inf / math.max(1, max_planned))
    local max_atk = math.min(
        engine_max_atk,
        math.max(min_atk_cfg, math.min(target_need, math.max(min_def + 2, spare_share)))
    )

    local sup_des = num(supply.desired_min, cfg.default_supply_desired_min)
    local wait_turns = (sup_now >= sup_des and spare_inf >= per_axis_spare) and 0 or 1

    local global_inf_deficit = math.max(0, num(stats.front_def_need, 0) - inf_total)
    local inf_deficit = global_inf_deficit + num(stats.empty_fronts, 0)
    local inf_queue = math.max(2, math.min(math.ceil(front_count / 3), 2 + inf_deficit))
    local health = num(econ_health, 1.0)
    local max_tanks, max_arty, max_air =
        compute_support_build_caps(inf_total, global_inf_deficit, max_planned, costs, health)

    return {
        min_def = min_def,
        max_def = max_def,
        max_atk = max_atk,
        max_planned = max_planned,
        max_per_turn = max_per_turn,
        wait_turns = wait_turns,
        inf_build_count = inf_queue,
        max_tanks = max_tanks,
        max_arty = max_arty,
        max_air = max_air,
    }
end

local function trim_excess_support(caps, items, excess)
    table.sort(items, function(a, b)
        if a.weight ~= b.weight then
            return a.weight < b.weight
        end
        return a.rid > b.rid
    end)
    for i = 1, #items do
        local rid = items[i].rid
        while excess > 0 and caps[rid] > 0 do
            caps[rid] = caps[rid] - 1
            excess = excess - 1
        end
    end
end

local function distribute_remainder_support(caps, items, left, rail_cap)
    table.sort(items, function(a, b)
        if a.is_atk ~= b.is_atk then
            return a.is_atk
        end
        if a.rem_q ~= b.rem_q then
            return a.rem_q > b.rem_q
        end
        if a.weight ~= b.weight then
            return a.weight > b.weight
        end
        return a.rid < b.rid
    end)
    while left > 0 do
        local moved = false
        for i = 1, #items do
            local rid = items[i].rid
            if left > 0 and (rail_cap <= 0 or caps[rid] < rail_cap) then
                caps[rid] = caps[rid] + 1
                left = left - 1
                moved = true
            end
        end
        if not moved then
            break
        end
    end
end

local function apportion_support(total, weights, sum_w, planned, rail_cap)
    local caps, items, assigned = {}, {}, 0
    if total <= 0 or sum_w <= 0 then
        return caps
    end
    for rid, w in pairs(weights) do
        if w > 0 then
            local exact = total * (w / sum_w)
            local base = math.floor(exact)
            local is_atk = planned[rid] == true
            if is_atk and base < 1 then
                base = 1
            end
            if rail_cap > 0 and base > rail_cap then
                base = rail_cap
            end
            caps[rid] = base
            assigned = assigned + base
            -- Quantize exact - base once for strict weak ordering; rounded-up regions get rem_q < 0.
            local rem_q = math.floor((exact - base) * 1e6 + 0.5)
            items[#items + 1] = { rid = rid, weight = w, is_atk = is_atk, rem_q = rem_q }
        else
            caps[rid] = 0
        end
    end
    if assigned > total then
        trim_excess_support(caps, items, assigned - total)
    elseif assigned < total then
        distribute_remainder_support(caps, items, total - assigned, rail_cap)
    end
    return caps
end

local function owned_region_set(regions)
    local owned = {}
    for i = 1, #regions do
        local r = regions[i]
        if type(r) == 'table' and r.Region ~= nil then
            owned[r.Region] = true
        end
    end
    return owned
end

local function enqueue_friendly_neighbors(adj, owned, visited, queue, to_rid)
    if type(adj) ~= 'table' then
        return false
    end
    for i = 1, #adj do
        local nb = adj[i]
        if nb == to_rid then
            return true
        end
        if owned[nb] and not visited[nb] then
            visited[nb] = true
            queue[#queue + 1] = nb
        end
    end
    return false
end

---Check whether two owned regions are linked by a path through friendly owned regions.
---Returns true when adjacency data is absent so minimal mocks do not block movement.
---@param regions table[]
---@param connections table<integer, integer[]>?
---@param from_rid integer?
---@param to_rid integer?
---@return boolean
function M.has_friendly_path(regions, connections, from_rid, to_rid)
    if from_rid == nil or to_rid == nil or from_rid == to_rid then
        return true
    end
    if type(connections) ~= 'table' or next(connections) == nil or type(regions) ~= 'table' then
        return true
    end
    local owned = owned_region_set(regions)
    if not owned[from_rid] or not owned[to_rid] then
        return false
    end
    local queue, head, visited = { from_rid }, 1, { [from_rid] = true }
    while head <= #queue do
        local cur = queue[head]
        head = head + 1
        if enqueue_friendly_neighbors(connections[cur], owned, visited, queue, to_rid) then
            return true
        end
    end
    return false
end

---@param regions table[]
---@param front_threat table<integer, number>?
---@param planned_set table<integer, boolean>?
---@param pri_mult number
---@param def_ratio number
---@param rail_cap number?
---@return table
function M.compute_support_targets(regions, front_threat, planned_set, pri_mult, def_ratio, rail_cap)
    local weights = {}
    local sum_w = 0
    local total_tanks, total_arty, total_air = 0, 0, 0
    local threat_map = front_threat or {}
    local planned = planned_set or {}

    for i = 1, #regions do
        local r = regions[i]
        total_tanks = total_tanks + num(r.Tanks, 0)
        total_arty = total_arty + num(r.Artillery, 0)
        total_air = total_air + num(r.Aircraft, 0)
        if r.FrontLine and not r.Surrounded then
            local threat = num(threat_map[r.Region], 0)
            local w = 0
            if planned[r.Region] then
                w = math.max(2, threat) * pri_mult
            elseif threat > 0 then
                w = threat * def_ratio
            end
            weights[r.Region] = w
            sum_w = sum_w + w
        end
    end

    local rail = num(rail_cap, 3)
    local cap_tanks = apportion_support(total_tanks, weights, sum_w, planned, rail)
    local cap_arty = apportion_support(total_arty, weights, sum_w, planned, rail)
    local cap_air = apportion_support(total_air, weights, sum_w, planned, rail)
    return { tanks = cap_tanks, arty = cap_arty, air = cap_air }
end

local function same_nationality(src, dst, nat_french)
    local ref = num(nat_french, 0)
    local from_n = math.max(0, ref - num(src.Nationality, 0)) > 0 and 1 or 0
    local to_n = math.max(0, ref - num(dst.Nationality, 0)) > 0 and 1 or 0
    return from_n == to_n
end

---@param src table
---@param dst table
---@param cap_tbl table<integer, integer>
---@param planned_set table<integer, boolean>?
---@param cur_src number
---@param cur_dst number
---@param mov_src number
---@param nat_check integer?
---@param nat_french integer?
---@return integer, string?
function M.can_move_support(src, dst, cap_tbl, planned_set, cur_src, cur_dst, mov_src, nat_check, nat_french)
    if nat_check == 1 and not same_nationality(src, dst, nat_french) then
        return 0, 'region nationalities do not match.'
    end
    if not dst.FrontLine then
        return 0, 'not frontline'
    end
    if src.Surrounded or dst.Surrounded then
        return 0, 'surrounded'
    end
    if num(mov_src, 0) < 1 then
        return 0, 'no movable support'
    end
    local dst_cap = num(cap_tbl[dst.Region], 0)
    if num(cur_dst, 0) >= dst_cap then
        return 0, 'dest at dynamic cap'
    end
    if src.FrontLine then
        local planned = planned_set or {}
        local is_dst_atk = planned[dst.Region] == true
        local is_src_atk = planned[src.Region] == true
        local src_cap = num(cap_tbl[src.Region], 0)
        if not (is_dst_atk and not is_src_atk) and num(cur_src, 0) <= src_cap then
            return 0, 'donor at or below dynamic target'
        end
    end
    return 1, nil
end

---@param prev_heat table<integer, number>?
---@param rows table[]
---@param cfg table
---@return table<integer, number>
function M.update_combat_heat(prev_heat, rows, cfg)
    local heat = {}
    local old = prev_heat or {}
    for i = 1, #rows do
        local e = rows[i]
        local rid = e.RegionID
        if type(rid) == 'number' and rid >= 0 and math.floor(rid) == rid then
            local next_h = num(old[rid], 0) * cfg.heat_decay
            if e.AIOwned then
                local fat = num(e.Fatigue, 0)
                if fat > 0 then
                    next_h = next_h + fat
                end
                if e.AttackedThisTurn then
                    next_h = next_h + cfg.heat_attacked_bonus
                end
                local lost_stars = math.max(0, num(e.MaxStars, 0) - num(e.CurStars, 0))
                if lost_stars > 0 then
                    next_h = next_h + cfg.heat_star_loss_weight * lost_stars
                end
            else
                next_h = next_h * cfg.heat_enemy_decay
            end
            if next_h >= cfg.heat_floor then
                heat[rid] = next_h
            end
        end
    end
    return heat
end

local function depot_avail_after_init(free_sup, cap, bank_avail, init_use)
    local tot = free_sup + math.min(cap, bank_avail)
    return math.max(0, tot - math.min(init_use, math.floor(tot * 0.5)))
end

local function depot_supply_mods(ctx, inf_calc, cfg)
    local dep_inf = math.min(100, inf_calc * 20)
    local dep_tanks = math.min(5, ctx.my_tanks * 5)
    local dep_arty = math.min(4, (inf_calc > 0 and 2 or 0) + ctx.my_arty)
    local est_use = dep_inf * 8.5 + dep_tanks * 65 + dep_arty * 80
    local free_sup = inf_calc * 155
    local cur_cap = cfg.depot_cap[ctx.cur_lvl] or 0
    local next_cap = cfg.depot_cap[ctx.next_lvl] or (cur_cap + 200)
    local trenches = math.ceil(dep_inf / 10)
    local init_use = trenches * 20 + math.ceil(trenches / 3) * 50
    local bank_avail = math.max(0, ctx.sup_bank - (ctx.is_planned_atk and 100 or 0))
    local cur_avail = depot_avail_after_init(free_sup, cur_cap, bank_avail, init_use)
    local next_avail = depot_avail_after_init(free_sup, next_cap, bank_avail, init_use)
    local cur_mod = est_use > 0 and math.min(1.0, cur_avail / est_use) or 1.0
    local next_mod = est_use > 0 and math.min(1.0, next_avail / est_use) or 1.0
    local closed = math.max(0, math.min(est_use, next_avail) - math.min(est_use, cur_avail))
    return cur_mod, math.max(0, next_mod - cur_mod), closed, math.max(0, next_cap - cur_cap)
end

local function is_essential_depot_level0(ctx, cur_mod)
    if ctx.cur_lvl ~= 0 then
        return false
    end
    if ctx.is_planned_atk then
        return true
    end
    return (ctx.enemy_max_inf >= 3 or ctx.heat >= 0.8) and cur_mod < 0.75
end

local function score_supply_depot(ctx, fight_weight, cfg)
    local inf_calc = ctx.my_inf
    if ctx.is_planned_atk then
        inf_calc = math.min(12, math.max(ctx.my_inf, math.ceil(ctx.planned_target_corps * 1.8)))
    end
    if inf_calc <= 0 and ctx.total_corps <= 0 then
        return -1, false
    end
    local cur_mod, delta_mod, closed, gain_cap = depot_supply_mods(ctx, inf_calc, cfg)
    if delta_mod > 0.01 then
        local benefit = delta_mod * (1600 + 1350 * fight_weight) + closed * (0.45 * fight_weight)
        local essential = is_essential_depot_level0(ctx, cur_mod)
        if ctx.is_planned_atk and ctx.cur_lvl == 0 then
            benefit = benefit + 500
        end
        return benefit, essential
    end
    if ctx.is_planned_atk and ctx.cur_lvl == 0 and gain_cap > 0 then
        -- Stock CanConductAssault refuses planned assaults when HeatMap[atk].Structures < 1,
        -- so a bare launchpad must clear the `- ctx.cost` subtraction to build its first depot.
        if num(ctx.existing_count, 0) == 0 then
            return num(ctx.cost, 0) + 250, false
        end
        return 250, false
    end
    return -1, false
end

local function score_hospital(ctx, threat_intensity, cfg)
    if ctx.my_inf <= 0 and not ctx.is_planned_atk then
        return -1
    end
    local dead_co = math.min(100, math.max(20, ctx.my_inf * 20)) * 0.65
    local nw_saved = dead_co * 0.025
    local gold_saved = dead_co * 2.0 * 0.10
    local fights = (ctx.is_planned_atk and 2.5 or 0.0)
        + 1.6 * math.min(2.5, ctx.heat)
        + (ctx.fatigue > 0 and 1.0 or 0.0)
        + (ctx.stars_lost > 0 and 0.9 or 0.0)
        + 0.35 * threat_intensity
    return fights * (nw_saved * cfg.nw_gold_value + gold_saved)
end

local function score_airfield_or_garage(ctx, threat_intensity, cfg, is_air)
    local corps = is_air and ctx.my_air or ctx.my_tanks
    if corps <= 0 then
        return -1
    end
    local sup_delta = (cfg.corps_supply_delta[ctx.next_lvl] or 5) * corps
    local atk_w = is_air and 2.0 or 2.2
    local contest = (is_air and ctx.enemy_air > 0) and 1.35 or 1.0
    local replenish_val = is_air and 15.0 or 35.0
    local fights = (ctx.is_planned_atk and atk_w or 0.0)
        + 1.2 * math.min(2.0, ctx.heat)
        + 0.3 * threat_intensity
    return fights * contest * (sup_delta * 2.2 + replenish_val * math.min(3, corps))
end

local function score_canteen(ctx)
    if ctx.my_inf < 2 then
        return -1
    end
    if ctx.fatigue <= 0 and ctx.heat < 1.2 then
        return -1
    end
    local morale_delta = ctx.next_lvl == 1 and 10 or 15
    local pressure = ctx.fatigue * 1.4 + math.max(0, ctx.heat - 1.0) * 1.2 + (ctx.is_planned_atk and 0.6 or 0.0)
    return pressure * morale_delta * 14.0
end

local function score_safehouse(ctx, cfg)
    if ctx.game_round <= cfg.safehouse_min_round then
        return -1
    end
    if ctx.existing_count < 2 and ctx.depot_lvl < 2 then
        return -1
    end
    local sab_w = ctx.game_round >= cfg.safehouse_sabotage_round and 1.8 or 0.8
    local hub_w = ctx.conn_cnt == 6 and 1.25 or 1.0
    local infra = ctx.existing_count * 120 + ctx.depot_lvl * 100
    return sab_w * hub_w * (infra * 0.35 + (ctx.next_lvl >= 2 and 80 or 40))
end

local CATEGORY_SCORERS = {
    SupplyDepot = function(ctx, fight_weight, _, cfg)
        return score_supply_depot(ctx, fight_weight, cfg)
    end,
    Hospital = function(ctx, _, threat_intensity, cfg)
        return score_hospital(ctx, threat_intensity, cfg), false
    end,
    Airfield = function(ctx, _, threat_intensity, cfg)
        return score_airfield_or_garage(ctx, threat_intensity, cfg, true), false
    end,
    Garage = function(ctx, _, threat_intensity, cfg)
        return score_airfield_or_garage(ctx, threat_intensity, cfg, false), false
    end,
    Canteen = function(ctx)
        return score_canteen(ctx), false
    end,
    SafeHouse = function(ctx, _, _, cfg)
        return score_safehouse(ctx, cfg), false
    end,
}

---@param ctx table
---@param cfg table
---@return number, boolean
function M.score_building_candidate(ctx, cfg)
    if ctx.surrounded or not ctx.frontline or num(ctx.next_lvl, 0) <= num(ctx.cur_lvl, 0) then
        return -1, false
    end
    local scorer = CATEGORY_SCORERS[ctx.category]
    if not scorer then
        return -1, false
    end
    local threat_intensity = math.min(2.5, ctx.enemy_max_inf / 3.0)
    local fight_weight = (ctx.is_planned_atk and 2.4 or 0.0)
        + 0.75 * math.min(2.0, ctx.heat)
        + 0.45 * threat_intensity
        + (ctx.fatigue > 0 and 0.60 or 0.0)
        + (ctx.stars_lost > 0 and 0.40 or 0.0)
    local benefit, essential = scorer(ctx, fight_weight, threat_intensity, cfg)
    if benefit < 0 then
        return -1, false
    end
    local pmult = ctx.persona_mult ~= nil and clamp(num(ctx.persona_mult, 1.0), 0.85, 1.30) or 1.0
    return benefit * pmult - ctx.cost, essential == true
end

---@param cand table
---@param reserve_inf number
---@param reserve_major number
---@param cfg table
---@return number
function M.required_build_floor(cand, reserve_inf, reserve_major, cfg)
    if cand.IsEssential then
        return reserve_inf
    end
    if cand.IsUpgrade and cand.Category ~= 'SupplyDepot' then
        return math.floor(reserve_major * cfg.upgrade_reserve_mult)
    end
    return reserve_major
end

---@param candidates table[]
---@return table[]
function M.sort_building_candidates(candidates)
    local list = {}
    for i = 1, #candidates do
        list[i] = candidates[i]
    end
    table.sort(list, function(a, b)
        if a.Score ~= b.Score then
            return a.Score > b.Score
        end
        if a.RegionID ~= b.RegionID then
            return a.RegionID < b.RegionID
        end
        return a.Name < b.Name
    end)
    return list
end

local function clone_state(state)
    local next_st = {}
    for k, v in pairs(state) do
        if k == 'combat_heat' and type(v) == 'table' then
            local h = {}
            for rk, rv in pairs(v) do
                h[rk] = rv
            end
            next_st.combat_heat = h
        else
            next_st[k] = v
        end
    end
    return next_st
end

local function step_cashflow(next_st, p, cfg)
    if p.end_turn == true then
        next_st.last_end_gold = num(p.gold, 0)
        next_st.cashflow_round = nil
        return next_st
    end
    local cf = M.compute_cashflow(
        p.gross,
        p.gold,
        next_st.last_end_gold,
        next_st.ema_net,
        next_st.ema_drain,
        p.chunk,
        cfg
    )
    next_st.schema = cfg.schema
    next_st.gross = cf.gross
    next_st.ema_net = cf.ema_net
    next_st.ema_drain = cf.ema_drain
    next_st.econ_health = cf.econ_health
    next_st.reserve_inf = cf.reserve_inf
    next_st.reserve_major = cf.reserve_major
    next_st.cashflow_round = math.floor(num(p.round, 0))
    return next_st
end

---@param state V2StrategicState
---@param event V2StrategicEvent
---@param cfg table
---@return V2StrategicState, table[]
function M.step(state, event, cfg)
    local next_st = clone_state(state)
    local p = type(event.payload) == 'table' and event.payload or {}
    if event.kind == 'strat_cashflow' then
        return step_cashflow(next_st, p, cfg), {}
    elseif event.kind == 'strat_heat' then
        next_st.schema = cfg.schema
        next_st.combat_heat =
            M.update_combat_heat(next_st.combat_heat, type(p.rows) == 'table' and p.rows or {}, cfg)
        return next_st, {}
    end
    return next_st, {}
end

local RESEARCH_ORDER_KEYS = {
    'Balanced_1914_Allied',
    'Balanced_1914_German',
    'Balanced_1916_Allied',
    'Balanced_1916_German',
    'Balanced_1918_German',
}

---@param campaign_num number?
---@param faction_type number?
---@return string
function M.select_research_order_key(campaign_num, faction_type)
    local cn = num(campaign_num, 5)
    local is_allied = faction_type == 11
    if cn < 3 then
        return is_allied and 'Balanced_1914_Allied' or 'Balanced_1914_German'
    end
    if cn < 5 then
        return is_allied and 'Balanced_1916_Allied' or 'Balanced_1916_German'
    end
    return 'Balanced_1918_German'
end

local function append_unique(out, seen, list)
    if type(list) ~= 'table' then
        return
    end
    for i = 1, #list do
        local node = list[i]
        if type(node) == 'string' and not seen[node] then
            seen[node] = true
            out[#out + 1] = node
        end
    end
end

local function opener_for_key(tree_key, cfg)
    if tree_key == 'Balanced_1914_Allied' then
        return nil
    end
    if tree_key == 'Balanced_1914_German' then
        return cfg.research_opener_1914_german
    end
    return cfg.research_opener_late
end

---@param tree_key string
---@param cfg table
---@return string[]
function M.build_research_order(tree_key, cfg)
    local out = {}
    if type(cfg) ~= 'table' then
        return out
    end
    local seen = {}
    append_unique(out, seen, opener_for_key(tree_key, cfg))
    append_unique(out, seen, cfg.research_tail)
    return out
end

---@param cfg table
---@return table<string, string[]>
function M.build_all_research_orders(cfg)
    local orders = {}
    for i = 1, #RESEARCH_ORDER_KEYS do
        local key = RESEARCH_ORDER_KEYS[i]
        orders[key] = M.build_research_order(key, cfg)
    end
    return orders
end

return M
