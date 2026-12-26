-- Pure deterministic Stage 2/M3 Enemy Commander pre-battle artillery planner,
-- fog-legal siege-fire target scorer, sector reserve partitioner, and stock-override detector.
-- Pure Lua 5.1: zero globals, zero engine calls, zero sibling imports, zero free Supply supplements,
-- zero level-scaled caps, bounded 15% persona tilt.

---@class V2PrebattleContext
---@field supply? number
---@field mode? 'offense'|'defense'
---@field offensive? boolean
---@field era? 'early'|'mid'|'late'
---@field persona_id? string
---@field planned_axis? table
---@field enemy_works? table[]
---@field concrete_count? integer
---@field existing_light? integer
---@field existing_heavy? integer
---@field classify_object? fun(type_name: string?): string?, boolean

---@class V2PrebattlePlan
---@field mode 'offense'|'defense'
---@field era string
---@field persona_id? string
---@field light_batteries integer
---@field heavy_batteries integer
---@field total_light_batteries integer
---@field total_heavy_batteries integer
---@field bombardment_days integer
---@field bombardment_target? table
---@field cost_light integer
---@field cost_heavy integer
---@field cost_bombardment integer
---@field total_cost integer
---@field reserve_floor integer
---@field budget_available number
---@field remaining_supply number

---@class V2SiegeContext
---@field supply? number
---@field cooldown_s? number
---@field era? 'early'|'mid'|'late'
---@field persona_id? string
---@field planned_axis? table
---@field uses_so_far? integer
---@field classify_object? fun(type_name: string?): string?, boolean

---@class V2SiegeDecision
---@field eligible boolean
---@field reason 'ok'|'era_unavailable'|'insufficient_supply'|'on_cooldown'|'no_valid_target'
---@field target? table
---@field score number
---@field cost integer

---@class V2ReservePartition
---@field sector_assignments table<any, table[]>
---@field defenders table[]
---@field assault_reserve table[]
---@field offensive_pool table[]
---@field support_units table[]
---@field unmet_sectors any[]
---@field enemy_arty_target_priority integer
---@field stock_arty_target_priority integer
---@field target_priorities table<string, integer>

---@class V2OverrideDiagnostic
---@field overridden boolean
---@field missing string[]
---@field replaced string[]
---@field type_mismatch string[]
---@field checked integer
---@field receipt string

local MAX_SIEGE_USES = 1000
local MAX_STORED_IDS = 128

local M = {
    id = 'enemy_commander_prebattle',
    version = 1,
    events = {
        prebattle_plan = true,
        siege_decide = true,
        siege_fired = true,
        reserve_partition = true,
    },
}

local REVEALED_WORK_KINDS = {
    HQ = true,
    SPUR_MG_CONCRETE = true,
    SPUR_MORTAR_CONCRETE = true,
    FORT_TURRET = true,
    FIRING_TRENCH = true,
    BUNKER = true,
    CONTROL_POINT = true,
    SPUR_MG = true,
    SPUR_MORTAR = true,
    WIRE = true,
}

local HARD_WORK_KINDS = {
    SPUR_MG_CONCRETE = true,
    SPUR_MORTAR_CONCRETE = true,
    FORT_TURRET = true,
}

local ASSAULT_ROLES = {
    stormtrooper = true,
    grenadier = true,
    raider = true,
    assault = true,
}

local DEFENDER_ROLES = {
    infantry = true,
    mg = true,
    garrison = true,
}

local SUPPORT_ROLES = {
    artillery = true,
    support = true,
}

local function clamp(value, lo, hi)
    if value < lo then
        return lo
    end
    if value > hi then
        return hi
    end
    return value
end

local function num(value, fallback)
    local n = tonumber(value)
    if n == nil or n ~= n or n == math.huge or n == -math.huge then
        return fallback
    end
    return n
end

local function is_finite_number(value)
    return type(value) == 'number' and value == value and value ~= math.huge and value ~= -math.huge
end

local function finite_xy(tbl)
    if type(tbl) ~= 'table' then
        return nil, nil
    end
    local x = num(tbl.x, nil)
    local y = num(tbl.y, nil)
    if x == nil or y == nil then
        return nil, nil
    end
    return x, y
end

local function dist(ax, ay, bx, by)
    local dx = ax - bx
    local dy = ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function contains_any(upper, patterns)
    if upper == '' or type(patterns) ~= 'table' then
        return false
    end
    for i = 1, #patterns do
        if string.find(upper, patterns[i], 1, true) ~= nil then
            return true
        end
    end
    return false
end

local function is_alive_entry(entry)
    if type(entry) ~= 'table' or entry.destroyed == true or entry.alive == false then
        return false
    end
    if entry.hp ~= nil then
        local hp = num(entry.hp, nil)
        if hp == nil or hp <= 0 then
            return false
        end
    end
    return true
end

local function resolve_era(cfg, era_id)
    if type(era_id) == 'string' and type(cfg.eras) == 'table' and cfg.eras[era_id] ~= nil then
        return cfg.eras[era_id]
    end
    return cfg.eras.mid
end

local function resolve_tilt(cfg, persona_id, field)
    local max_tilt = num(cfg.invariants and cfg.invariants.persona_tilt_max, 0.15)
    local raw = 1.0
    if type(persona_id) == 'string' and type(cfg.personas) == 'table' then
        local spec = cfg.personas[persona_id]
        if type(spec) == 'table' and is_finite_number(spec[field]) then
            raw = spec[field]
        end
    end
    return clamp(raw, 1.0 - max_tilt, 1.0 + max_tilt)
end

local function resolve_mode(ctx)
    if ctx.mode == 'defense' or ctx.offensive == false then
        return 'defense'
    end
    return 'offense'
end

local function classify_work_kind(work, classify_fn)
    if not is_alive_entry(work) then
        return nil
    end
    if type(work.kind) == 'string' then
        return REVEALED_WORK_KINDS[work.kind] and work.kind or nil
    end
    if type(classify_fn) == 'function' and type(work.type_name) == 'string' then
        local kind, revealed = classify_fn(work.type_name)
        if revealed == true and type(kind) == 'string' and REVEALED_WORK_KINDS[kind] then
            return kind
        end
    end
    return nil
end

local function is_hard_work_near_axis(w, axis, radius, classify_fn)
    local kind = classify_work_kind(w, classify_fn)
    if not kind or not HARD_WORK_KINDS[kind] then
        return false
    end
    local wx, wy = finite_xy(w)
    if wx == nil or wy == nil then
        return false
    end
    if not axis then
        return true
    end
    return dist(wx, wy, axis.x, axis.y) <= radius
end

local function count_concrete_near_axis(ctx, radius, axis)
    local explicit = math.max(0, math.floor(num(ctx.concrete_count, 0)))
    if type(ctx.enemy_works) ~= 'table' then
        return explicit
    end
    local counted = 0
    for i = 1, #ctx.enemy_works do
        if is_hard_work_near_axis(ctx.enemy_works[i], axis, radius, ctx.classify_object) then
            counted = counted + 1
        end
    end
    return math.max(explicit, counted)
end

local function compute_reserve_floor(supply, mode, pre)
    if mode == 'defense' then
        local frac = math.floor(supply * pre.live_reserve_fraction_defense)
        return math.max(pre.live_reserve_floor_defense, frac)
    end
    local frac = math.floor(supply * pre.live_reserve_fraction_offense)
    return math.max(pre.live_reserve_floor_offense, frac)
end

local function score_light_step(state, ctx_info, pre, costs)
    if not ctx_info.era.has_light_arty or state.total_light >= ctx_info.era.max_light then
        return -1
    end
    if state.budget < costs.light_arty then
        return -1
    end
    local base = ctx_info.mode == 'defense' and pre.defense_light_base or pre.offense_light_base
    local def_mult = ctx_info.mode == 'defense' and ctx_info.tilt_def or 1.0
    local value = base * def_mult * ctx_info.tilt_light / (1.0 + pre.light_diminishing * state.total_light)
    return value / costs.light_arty
end

local function score_heavy_step(state, ctx_info, pre, costs)
    if not ctx_info.era.has_heavy_arty or state.total_heavy >= ctx_info.era.max_heavy then
        return -1
    end
    if state.budget < costs.heavy_arty then
        return -1
    end
    local base = ctx_info.mode == 'defense' and pre.defense_heavy_base or pre.offense_heavy_base
    local def_mult = ctx_info.mode == 'defense' and ctx_info.tilt_def or 1.0
    local hard_mult = 1.0 + ctx_info.hard_heavy_bonus
    local value = base
        * def_mult
        * hard_mult
        * ctx_info.tilt_heavy
        / (1.0 + pre.heavy_diminishing * state.total_heavy)
    return value / costs.heavy_arty
end

local function score_bombardment_step(state, ctx_info, pre)
    local total_bat = state.total_light + state.total_heavy
    if total_bat < pre.bombardment_min_batteries or state.days >= ctx_info.max_days then
        return -1
    end
    local day_cost = pre.bombardment_day_cost
    if state.budget < day_cost then
        return -1
    end
    local base = ctx_info.mode == 'defense' and pre.defense_bombardment_base or pre.offense_bombardment_base
    local axis_mult = ctx_info.has_axis and 1.0 or 0.78
    local heavy_synergy = 1.0 + 0.12 * math.min(3, state.total_heavy)
    local hard_mult = 1.0 + ctx_info.hard_bomb_bonus
    local denom = 1.0 + pre.bombardment_diminishing * state.days
    local value = base * axis_mult * heavy_synergy * hard_mult * ctx_info.tilt_bomb / denom
    return value / day_cost
end

local function pick_best_purchase(state, ctx_info, pre, costs)
    local min_eff = ctx_info.mode == 'defense' and pre.min_efficiency_defense or pre.min_efficiency_offense
    local l_eff = score_light_step(state, ctx_info, pre, costs)
    local h_eff = score_heavy_step(state, ctx_info, pre, costs)
    local b_eff = score_bombardment_step(state, ctx_info, pre)
    local best_kind = nil
    local best_eff = min_eff
    if l_eff >= best_eff then
        best_kind, best_eff = 'light', l_eff
    end
    if h_eff > best_eff then
        best_kind, best_eff = 'heavy', h_eff
    end
    if b_eff > best_eff then
        best_kind = 'bombard'
    end
    return best_kind
end

local function apply_purchase(state, kind, pre, costs)
    if kind == 'light' then
        state.light = state.light + 1
        state.total_light = state.total_light + 1
        state.budget = state.budget - costs.light_arty
    elseif kind == 'heavy' then
        state.heavy = state.heavy + 1
        state.total_heavy = state.total_heavy + 1
        state.budget = state.budget - costs.heavy_arty
    elseif kind == 'bombard' then
        state.days = state.days + 1
        state.budget = state.budget - pre.bombardment_day_cost
    end
end

local function is_plain_id(v)
    return type(v) == 'string' or is_finite_number(v)
end

local function sanitize_axis(axis)
    local ax, ay = finite_xy(axis)
    if ax == nil or ay == nil then
        return nil
    end
    local clean_id = is_plain_id(axis.id) and axis.id or nil
    local clean_kind = type(axis.kind) == 'string' and axis.kind or nil
    return { id = clean_id, x = ax, y = ay, kind = clean_kind }
end

local function build_plan_context(c, cfg, mode, era, axis)
    local pre = cfg.prebattle
    local concrete_n = count_concrete_near_axis(c, cfg.siege.axis_proximity_radius, axis)
    local mode_max_days = mode == 'defense' and pre.defense_max_bombardment_days or pre.max_bombardment_days
    return {
        mode = mode,
        era = era,
        has_axis = axis ~= nil,
        max_days = math.min(era.max_bombardment_days, mode_max_days),
        tilt_light = resolve_tilt(cfg, c.persona_id, 'light_mult'),
        tilt_heavy = resolve_tilt(cfg, c.persona_id, 'heavy_mult'),
        tilt_bomb = resolve_tilt(cfg, c.persona_id, 'bombardment_mult'),
        tilt_def = resolve_tilt(cfg, c.persona_id, 'defense_arty_mult'),
        hard_heavy_bonus = math.min(pre.max_concrete_bonus, concrete_n * pre.concrete_heavy_bonus),
        hard_bomb_bonus = math.min(pre.max_concrete_bonus, concrete_n * pre.concrete_bombardment_bonus),
    }
end

---Plan honest Supply-scored pre-battle light/heavy artillery battery counts and bombardment days (0..4)
---for both offense and supply-scaled defence aimed at the planned axis.
---@param ctx V2PrebattleContext?
---@param cfg V2PrebattleData
---@return V2PrebattlePlan
function M.plan_prebattle_artillery(ctx, cfg)
    local c = type(ctx) == 'table' and ctx or {}
    local pre = cfg.prebattle
    local costs = cfg.costs
    local supply = math.max(0, num(c.supply, 0))
    local mode = resolve_mode(c)
    local era = resolve_era(cfg, c.era)
    local reserve_floor = compute_reserve_floor(supply, mode, pre)
    local budget = math.max(0, supply - reserve_floor)
    local axis = sanitize_axis(c.planned_axis)
    local ctx_info = build_plan_context(c, cfg, mode, era, axis)
    local state = {
        light = 0,
        heavy = 0,
        total_light = math.max(0, math.floor(num(c.existing_light, 0))),
        total_heavy = math.max(0, math.floor(num(c.existing_heavy, 0))),
        days = 0,
        budget = budget,
    }
    local max_steps = era.max_light + era.max_heavy + pre.max_bombardment_days
    for _ = 1, max_steps do
        local choice = pick_best_purchase(state, ctx_info, pre, costs)
        if not choice then
            break
        end
        apply_purchase(state, choice, pre, costs)
    end
    local cost_light = state.light * costs.light_arty
    local cost_heavy = state.heavy * costs.heavy_arty
    local cost_bombardment = state.days * pre.bombardment_day_cost
    local total_cost = cost_light + cost_heavy + cost_bombardment
    local persona_id = type(c.persona_id) == 'string' and c.persona_id or nil
    local bombard_target = state.days > 0 and axis or nil
    return {
        mode = mode,
        era = era.id,
        persona_id = persona_id,
        light_batteries = state.light,
        heavy_batteries = state.heavy,
        total_light_batteries = state.total_light,
        total_heavy_batteries = state.total_heavy,
        bombardment_days = state.days,
        bombardment_target = bombard_target,
        cost_light = cost_light,
        cost_heavy = cost_heavy,
        cost_bombardment = cost_bombardment,
        total_cost = total_cost,
        reserve_floor = reserve_floor,
        budget_available = budget,
        remaining_supply = supply - total_cost,
    }
end

local function collect_visible_companies(spotted)
    local out = {}
    if type(spotted) ~= 'table' then
        return out
    end
    for i = 1, #spotted do
        local s = spotted[i]
        if is_alive_entry(s) and s.visible == true then
            local sx, sy = finite_xy(s)
            if sx ~= nil and sy ~= nil then
                out[#out + 1] = { id = s.id, x = sx, y = sy }
            end
        end
    end
    return out
end

local function count_nearby_visible(visible, x, y, radius)
    local n = 0
    for i = 1, #visible do
        if dist(x, y, visible[i].x, visible[i].y) <= radius then
            n = n + 1
        end
    end
    return n
end

local function axis_bonus_for(axis, x, y, siege_cfg)
    if axis and dist(x, y, axis.x, axis.y) <= siege_cfg.axis_proximity_radius then
        return siege_cfg.axis_proximity_bonus
    end
    return 0.0
end

local function better_candidate(cand, best)
    if not best then
        return true
    end
    if cand.score ~= best.score then
        return cand.score > best.score
    end
    local cid = tostring(cand.id or '')
    local bid = tostring(best.id or '')
    if cid ~= bid then
        return cid < bid
    end
    if cand.x ~= best.x then
        return cand.x < best.x
    end
    return cand.y < best.y
end

local function score_single_work(w, visible, axis, siege_cfg, work_mult, classify_fn)
    local kind = classify_work_kind(w, classify_fn)
    if not kind then
        return nil
    end
    local wx, wy = finite_xy(w)
    if wx == nil or wy == nil then
        return nil
    end
    local base = siege_cfg.work_scores[kind]
    if not base then
        return nil
    end
    local hp_term = math.max(0, num(w.hp, 0)) * siege_cfg.hp_weight
    local near_vis =
        math.min(siege_cfg.work_spotted_cap, count_nearby_visible(visible, wx, wy, siege_cfg.cluster_radius))
    local raw = (base + hp_term + near_vis * siege_cfg.work_spotted_bonus) * work_mult
        + axis_bonus_for(axis, wx, wy, siege_cfg)
    if raw < siege_cfg.min_score then
        return nil
    end
    return {
        id = is_plain_id(w.id) and w.id or nil,
        x = wx,
        y = wy,
        kind = kind,
        target_type = 'work',
        score = raw,
    }
end

local function best_work_candidate(works, visible, axis, siege_cfg, work_mult, classify_fn)
    if type(works) ~= 'table' then
        return nil
    end
    local best = nil
    for i = 1, #works do
        local cand = score_single_work(works[i], visible, axis, siege_cfg, work_mult, classify_fn)
        if cand and better_candidate(cand, best) then
            best = cand
        end
    end
    return best
end

local function best_massed_infantry_candidate(visible, axis, siege_cfg)
    local best = nil
    local min_cnt = siege_cfg.min_massed_infantry
    for i = 1, #visible do
        local anchor = visible[i]
        local sx, sy, cnt = 0, 0, 0
        for j = 1, #visible do
            local other = visible[j]
            if dist(anchor.x, anchor.y, other.x, other.y) <= siege_cfg.cluster_radius then
                sx, sy, cnt = sx + other.x, sy + other.y, cnt + 1
            end
        end
        if cnt >= min_cnt then
            local cx, cy = sx / cnt, sy / cnt
            local score = siege_cfg.massed_infantry_base_score
                + (cnt - min_cnt) * siege_cfg.massed_infantry_per_company
                + axis_bonus_for(axis, cx, cy, siege_cfg)
            local cand = {
                id = is_plain_id(anchor.id) and anchor.id or nil,
                x = cx,
                y = cy,
                kind = 'MASSED_INFANTRY',
                target_type = 'massed_infantry',
                company_count = cnt,
                score = score,
            }
            if better_candidate(cand, best) then
                best = cand
            end
        end
    end
    return best
end

local function is_cooldown_blocked(raw_cd)
    if raw_cd == nil then
        return false
    end
    local cd = num(raw_cd, nil)
    return cd == nil or cd > 0
end

---Select the best fog-legal siege-fire target (high-HP revealed works or LOS-spotted massed infantry >= 3)
---gated solely by era availability, Supply >= cost, and finite cooldown <= 0 (zero hidden-unit leaks).
---@param ctx V2SiegeContext?
---@param works table[]?
---@param spotted table[]?
---@param cfg V2PrebattleData
---@return V2SiegeDecision
function M.score_siege_target(ctx, works, spotted, cfg)
    local c = type(ctx) == 'table' and ctx or {}
    local siege_cfg = cfg.siege
    local cost = siege_cfg.cost
    local era = resolve_era(cfg, c.era)
    if era.has_siege ~= true then
        return { eligible = false, reason = 'era_unavailable', target = nil, score = 0, cost = cost }
    end
    if num(c.supply, 0) < cost then
        return { eligible = false, reason = 'insufficient_supply', target = nil, score = 0, cost = cost }
    end
    if is_cooldown_blocked(c.cooldown_s) then
        return { eligible = false, reason = 'on_cooldown', target = nil, score = 0, cost = cost }
    end
    local axis = sanitize_axis(c.planned_axis)
    local visible = collect_visible_companies(spotted)
    local work_mult = resolve_tilt(cfg, c.persona_id, 'siege_work_mult')
    local best = best_work_candidate(works, visible, axis, siege_cfg, work_mult, c.classify_object)
    local massed = best_massed_infantry_candidate(visible, axis, siege_cfg)
    if massed and better_candidate(massed, best) then
        best = massed
    end
    if not best then
        return { eligible = false, reason = 'no_valid_target', target = nil, score = 0, cost = cost }
    end
    return { eligible = true, reason = 'ok', target = best, score = best.score, cost = cost }
end

local function is_assault_specialist(co, role, upper, part_cfg)
    if co.is_assault == true then
        return true
    end
    if role and ASSAULT_ROLES[role] then
        return true
    end
    return contains_any(upper, part_cfg.assault_patterns)
end

local function is_name_defender(upper, part_cfg)
    if upper == '' or contains_any(upper, part_cfg.non_defender_patterns) then
        return false
    end
    return contains_any(upper, part_cfg.defender_patterns)
end

local function classify_company(co, part_cfg)
    local role = type(co.role) == 'string' and string.lower(co.role) or nil
    local upper = type(co.type_name) == 'string' and string.upper(co.type_name) or ''
    if is_assault_specialist(co, role, upper, part_cfg) then
        return 'assault_specialist'
    end
    if role and SUPPORT_ROLES[role] then
        return 'support'
    end
    if contains_any(upper, part_cfg.antitank_patterns) then
        return 'line_defender'
    end
    if role == 'tank' or contains_any(upper, part_cfg.tank_patterns) then
        return 'tank'
    end
    if (role and DEFENDER_ROLES[role]) or is_name_defender(upper, part_cfg) then
        return 'line_defender'
    end
    return 'support'
end

local function merge_sector_entry(by_id, list, s, default_floor)
    local sx, sy = finite_xy(s)
    local tl = num(s.threat_level, 1.0)
    local needed = math.max(default_floor, math.floor(num(s.min_defenders, default_floor)))
    local prev = by_id[s.id]
    if prev then
        if tl > prev.threat_level then
            prev.threat_level = tl
        end
        if needed > prev.needed then
            prev.needed = needed
        end
        if prev.x == nil and sx ~= nil and sy ~= nil then
            prev.x, prev.y = sx, sy
        end
        return
    end
    local entry = { id = s.id, x = sx, y = sy, threat_level = tl, needed = needed }
    by_id[s.id] = entry
    list[#list + 1] = entry
end

local function collect_threatened_sectors(sectors, default_floor)
    local list, by_id = {}, {}
    if type(sectors) ~= 'table' then
        return list
    end
    for i = 1, #sectors do
        local s = sectors[i]
        if type(s) == 'table' and s.id ~= nil and (s.threatened == true or num(s.threat_level, 0) > 0) then
            merge_sector_entry(by_id, list, s, default_floor)
        end
    end
    table.sort(list, function(a, b)
        if a.threat_level ~= b.threat_level then
            return a.threat_level > b.threat_level
        end
        return tostring(a.id) < tostring(b.id)
    end)
    return list
end

local function defender_rank(co, sector)
    local same = (co.sector_id ~= nil and co.sector_id == sector.id) and 0 or 1
    local d = 1e9
    local cx, cy = finite_xy(co)
    if sector.x ~= nil and sector.y ~= nil and cx ~= nil and cy ~= nil then
        d = dist(cx, cy, sector.x, sector.y)
    end
    return same, d, tostring(co.id or '')
end

local function is_better_defender(same, d, id_s, b_same, b_d, b_id, best_idx)
    if same ~= b_same then
        return same < b_same
    end
    if d ~= b_d then
        return d < b_d
    end
    return best_idx == nil or id_s < b_id
end

local function take_best_defender(pool, sector)
    local best_idx, b_same, b_d, b_id = nil, 9, math.huge, ''
    for i = 1, #pool do
        local same, d, id_s = defender_rank(pool[i], sector)
        if is_better_defender(same, d, id_s, b_same, b_d, b_id, best_idx) then
            best_idx, b_same, b_d, b_id = i, same, d, id_s
        end
    end
    if not best_idx then
        return nil
    end
    return table.remove(pool, best_idx)
end

local function bucket_companies(companies, part_cfg)
    local line_pool, assault_reserve, tanks, support_units = {}, {}, {}, {}
    if type(companies) ~= 'table' then
        return line_pool, assault_reserve, tanks, support_units
    end
    for i = 1, #companies do
        local co = companies[i]
        if is_alive_entry(co) then
            local bucket = classify_company(co, part_cfg)
            if bucket == 'assault_specialist' then
                assault_reserve[#assault_reserve + 1] = co
            elseif bucket == 'line_defender' then
                line_pool[#line_pool + 1] = co
            elseif bucket == 'tank' then
                tanks[#tanks + 1] = co
            else
                support_units[#support_units + 1] = co
            end
        end
    end
    return line_pool, assault_reserve, tanks, support_units
end

---Enforce per-sector defence floors (>= 1 infantry/MG/anti-tank per threatened sector when available)
---while reserving stormtroopers/grenadiers strictly for offensive assault waves, routing tanks to
---`offensive_pool`, and raising enemy artillery targeting priority from stock 7 to 3.
---@param companies table[]?
---@param sectors table[]?
---@param cfg V2PrebattleData
---@return V2ReservePartition
function M.partition_sector_reserves(companies, sectors, cfg)
    local part_cfg = cfg.partition
    local line_pool, assault_reserve, tanks, support_units = bucket_companies(companies, part_cfg)
    local threatened = collect_threatened_sectors(sectors, part_cfg.min_defenders_per_threatened_sector)
    local sector_assignments = {}
    local defenders = {}
    local unmet_sectors = {}
    for i = 1, #threatened do
        local sec = threatened[i]
        local assigned = {}
        for _ = 1, sec.needed do
            local picked = take_best_defender(line_pool, sec)
            if not picked then
                break
            end
            assigned[#assigned + 1] = picked
            defenders[#defenders + 1] = picked
        end
        sector_assignments[sec.id] = assigned
        if #assigned < sec.needed then
            unmet_sectors[#unmet_sectors + 1] = sec.id
        end
    end
    local offensive_pool = {}
    for i = 1, #assault_reserve do
        offensive_pool[#offensive_pool + 1] = assault_reserve[i]
    end
    for i = 1, #tanks do
        offensive_pool[#offensive_pool + 1] = tanks[i]
    end
    for i = 1, #line_pool do
        offensive_pool[#offensive_pool + 1] = line_pool[i]
    end
    return {
        sector_assignments = sector_assignments,
        defenders = defenders,
        assault_reserve = assault_reserve,
        offensive_pool = offensive_pool,
        support_units = support_units,
        unmet_sectors = unmet_sectors,
        enemy_arty_target_priority = part_cfg.enemy_arty_target_priority,
        stock_arty_target_priority = part_cfg.stock_arty_target_priority,
        target_priorities = { enemy_artillery = part_cfg.enemy_arty_target_priority },
    }
end

local function lookup_symbol(tbl, symbol)
    if type(tbl) ~= 'table' or type(symbol) ~= 'string' or symbol == '' then
        return nil
    end
    if tbl[symbol] ~= nil then
        return tbl[symbol]
    end
    local cur = tbl
    for part in string.gmatch(symbol, '[^%.]+') do
        if type(cur) ~= 'table' then
            return nil
        end
        cur = cur[part]
    end
    return cur
end

local function check_descriptor(sym, val, spec, diag)
    if type(spec.expected_type) == 'string' and type(val) ~= spec.expected_type then
        diag.type_mismatch[#diag.type_mismatch + 1] = sym
        return
    end
    if spec.ref ~= nil and val ~= spec.ref then
        diag.replaced[#diag.replaced + 1] = sym
    end
    if type(spec.keys) == 'table' then
        for i = 1, #spec.keys do
            local k = spec.keys[i]
            if type(val) ~= 'table' or val[k] == nil then
                diag.missing[#diag.missing + 1] = sym .. '.' .. tostring(k)
            end
        end
    end
end

local function is_descriptor_spec(spec)
    return spec.expected_type ~= nil or spec.ref ~= nil or spec.keys ~= nil
end

local function check_table_spec(sym, val, spec, diag)
    if is_descriptor_spec(spec) then
        check_descriptor(sym, val, spec, diag)
    elseif val ~= spec then
        diag.replaced[#diag.replaced + 1] = sym
    end
end

local function check_single_symbol(sym, spec, actual_table, diag)
    diag.checked = diag.checked + 1
    local val = lookup_symbol(actual_table, sym)
    if val == nil then
        diag.missing[#diag.missing + 1] = sym
        return
    end
    if spec == nil or spec == true then
        return
    end
    local st = type(spec)
    if st == 'string' then
        if type(val) ~= spec then
            diag.type_mismatch[#diag.type_mismatch + 1] = sym
        end
    elseif st == 'function' then
        if val ~= spec then
            diag.replaced[#diag.replaced + 1] = sym
        end
    elseif st == 'table' then
        check_table_spec(sym, val, spec, diag)
    else
        diag.type_mismatch[#diag.type_mismatch + 1] = sym
    end
end

local function sorted_string_keys(tbl)
    local keys = {}
    for k in pairs(tbl) do
        if type(k) == 'string' then
            keys[#keys + 1] = k
        end
    end
    table.sort(keys)
    return keys
end

local function build_override_receipt(diag)
    if not diag.overridden then
        return 'stock_intact'
    end
    return string.format(
        'stock_override_detected:missing=%d,replaced=%d,type_mismatch=%d',
        #diag.missing,
        #diag.replaced,
        #diag.type_mismatch
    )
end

---Detect when another user mod replaced or removed an expected stock AI function/table,
---returning a structured diagnostic rather than failing silently. Supports list, map, or mixed specs.
---@param expected_symbols table?
---@param actual_table table?
---@return V2OverrideDiagnostic
function M.detect_stock_override(expected_symbols, actual_table)
    local diag = {
        overridden = false,
        missing = {},
        replaced = {},
        type_mismatch = {},
        checked = 0,
        receipt = 'stock_intact',
    }
    if type(expected_symbols) ~= 'table' then
        return diag
    end
    for i = 1, #expected_symbols do
        local sym = expected_symbols[i]
        if type(sym) == 'string' then
            check_single_symbol(sym, nil, actual_table, diag)
        else
            diag.type_mismatch[#diag.type_mismatch + 1] = tostring(i)
            diag.checked = diag.checked + 1
        end
    end
    local keys = sorted_string_keys(expected_symbols)
    for i = 1, #keys do
        local sym = keys[i]
        check_single_symbol(sym, expected_symbols[sym], actual_table, diag)
    end
    diag.overridden = (#diag.missing > 0) or (#diag.replaced > 0) or (#diag.type_mismatch > 0)
    diag.receipt = build_override_receipt(diag)
    return diag
end

local function extract_ids(list)
    local out = {}
    local limit = math.min(#list, MAX_STORED_IDS)
    for i = 1, limit do
        local id = list[i] and list[i].id or nil
        if is_plain_id(id) then
            out[#out + 1] = id
        end
    end
    return out
end

local function compact_plan_summary(plan)
    return {
        mode = plan.mode,
        era = plan.era,
        light_batteries = plan.light_batteries,
        heavy_batteries = plan.heavy_batteries,
        bombardment_days = plan.bombardment_days,
        bombardment_target = plan.bombardment_target,
        total_cost = plan.total_cost,
        reserve_floor = plan.reserve_floor,
        remaining_supply = plan.remaining_supply,
    }
end

local function compact_siege_summary(dec)
    local t = type(dec.target) == 'table' and dec.target or nil
    return {
        eligible = dec.eligible == true,
        reason = dec.reason,
        cost = dec.cost,
        target_id = t and t.id or nil,
        target_x = t and t.x or nil,
        target_y = t and t.y or nil,
    }
end

local function compact_partition_summary(part)
    local sec_ids = {}
    for sec_id, assigned in pairs(part.sector_assignments) do
        if is_plain_id(sec_id) then
            sec_ids[sec_id] = extract_ids(assigned)
        end
    end
    local unmet = {}
    for i = 1, math.min(#part.unmet_sectors, MAX_STORED_IDS) do
        if is_plain_id(part.unmet_sectors[i]) then
            unmet[#unmet + 1] = part.unmet_sectors[i]
        end
    end
    return {
        sector_assignments = sec_ids,
        defenders = extract_ids(part.defenders),
        assault_reserve = extract_ids(part.assault_reserve),
        offensive_pool = extract_ids(part.offensive_pool),
        support_units = extract_ids(part.support_units),
        unmet_sectors = unmet,
        enemy_arty_target_priority = part.enemy_arty_target_priority,
    }
end

local function valid_id_list(list)
    if type(list) ~= 'table' or #list > MAX_STORED_IDS then
        return false
    end
    local n = 0
    for k, v in pairs(list) do
        if type(k) ~= 'number' or k < 1 or k > #list or math.floor(k) ~= k or not is_plain_id(v) then
            return false
        end
        n = n + 1
    end
    return n == #list
end

local function valid_target_point(t)
    if t == nil then
        return true
    end
    if type(t) ~= 'table' then
        return false
    end
    if t.id ~= nil and not is_plain_id(t.id) then
        return false
    end
    if t.kind ~= nil and type(t.kind) ~= 'string' then
        return false
    end
    return is_finite_number(t.x) and is_finite_number(t.y)
end

local function valid_plan_summary(p, util)
    if p == nil then
        return true
    end
    return type(p) == 'table'
        and (p.mode == 'offense' or p.mode == 'defense')
        and type(p.era) == 'string'
        and util.integer(p.light_batteries, 0, 100)
        and util.integer(p.heavy_batteries, 0, 100)
        and util.integer(p.bombardment_days, 0, 10)
        and valid_target_point(p.bombardment_target)
        and util.integer(p.total_cost, 0, 1000000)
        and util.integer(p.reserve_floor, 0, 1000000)
        and is_finite_number(p.remaining_supply)
        and p.remaining_supply >= 0
end

local function valid_siege_summary(s, util)
    if s == nil then
        return true
    end
    if type(s) ~= 'table' or type(s.eligible) ~= 'boolean' or type(s.reason) ~= 'string' then
        return false
    end
    if not util.integer(s.cost, 0, 100000) then
        return false
    end
    if s.target_id ~= nil and not is_plain_id(s.target_id) then
        return false
    end
    if s.eligible then
        return is_finite_number(s.target_x) and is_finite_number(s.target_y)
    end
    local x_ok = s.target_x == nil or is_finite_number(s.target_x)
    local y_ok = s.target_y == nil or is_finite_number(s.target_y)
    return x_ok and y_ok
end

local function valid_sector_assignments(tbl)
    if type(tbl) ~= 'table' then
        return false
    end
    local count = 0
    for sec_id, ids in pairs(tbl) do
        count = count + 1
        if count > MAX_STORED_IDS or not is_plain_id(sec_id) or not valid_id_list(ids) then
            return false
        end
    end
    return true
end

local function valid_partition_summary(part, util)
    if part == nil then
        return true
    end
    return type(part) == 'table'
        and valid_sector_assignments(part.sector_assignments)
        and valid_id_list(part.defenders)
        and valid_id_list(part.assault_reserve)
        and valid_id_list(part.offensive_pool)
        and valid_id_list(part.support_units)
        and valid_id_list(part.unmet_sectors)
        and util.integer(part.enemy_arty_target_priority, 1, 10)
end

---Validate persisted plain `enemy_commander_prebattle` slot state (`V2/Core` + `V2/Store`).
---@param state table
---@param cfg V2PrebattleData
---@param round integer
---@param util V2Util
---@return boolean
function M.valid(state, cfg, round, util)
    local ok_hdr = type(state) == 'table' and type(cfg) == 'table' and util.integer(round, 0, 500)
    if not ok_hdr then
        return false
    end
    if next(state) == nil then
        return true
    end
    local uses_ok = state.siege_uses == nil or util.integer(state.siege_uses, 0, MAX_SIEGE_USES)
    return uses_ok
        and valid_plan_summary(state.last_plan, util)
        and valid_siege_summary(state.last_siege, util)
        and valid_partition_summary(state.last_partition, util)
end

---Pure `V2/Core` reducer for Stage 2/M3 pre-battle artillery, siege fire, and reserve partitioning.
---Persists actionable plain outputs; `siege_uses` increments only on confirmed `siege_fired` receipts.
---@param state table
---@param event table
---@param cfg V2PrebattleData
---@return table, table
function M.step(state, event, cfg)
    local p = type(event) == 'table' and type(event.payload) == 'table' and event.payload or {}
    if event.kind == 'prebattle_plan' then
        state.last_plan = compact_plan_summary(M.plan_prebattle_artillery(p, cfg))
        state.siege_uses = state.siege_uses or 0
        return state, {}
    end
    if event.kind == 'siege_decide' then
        local dec = M.score_siege_target(p.ctx or p, p.enemy_works, p.spotted, cfg)
        state.last_siege = compact_siege_summary(dec)
        state.siege_uses = state.siege_uses or 0
        return state, {}
    end
    if event.kind == 'siege_fired' then
        local cur = state.siege_uses or 0
        if p.confirmed == true and cur < MAX_SIEGE_USES then
            state.siege_uses = cur + 1
        else
            state.siege_uses = cur
        end
        return state, {}
    end
    if event.kind == 'reserve_partition' then
        local part = M.partition_sector_reserves(p.companies, p.sectors, cfg)
        state.last_partition = compact_partition_summary(part)
        state.siege_uses = state.siege_uses or 0
        return state, {}
    end
    return state, {}
end

return M
