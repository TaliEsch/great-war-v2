-- Stage 5 Pure Design-C Tactical Trench Siting Module.
-- Pure Lua 5.1: zero globals, zero upvalues in callbacks, zero engine calls,
-- zero difficulty queries (full AI strength at every difficulty),
-- zero free-Supply supplements, deterministic Lehmer Park-Miller PRNG,
-- and strict kept-trench protection on the universal (20, 420) mod (480, 800) lattice.

---@class V2TrenchDoctrine
---@field supply integer
---@field prebattle_budget integer
---@field belt_shares V2TrenchBeltShares
---@field new_firing_target integer
---@field new_comm_target integer
---@field heavy_arty_target integer
---@field light_arty_target integer
---@field spur_target integer
---@field wire_target integer
---@field balloon_target integer
---@field upgrade_target integer
---@field mortar_share number
---@field jitter number
---@field offensive boolean
---@field displaced boolean
---@field front_age integer
---@field year integer

local M = {}

local function clamp(v, lo, hi)
    if v < lo then
        return lo
    end
    if v > hi then
        return hi
    end
    return v
end

local function make_rng(seed)
    local s = math.floor(math.abs(tonumber(seed) or 1)) % 2147483647
    if s <= 0 then
        s = 1
    end
    return function()
        s = (s * 48271) % 2147483647
        return s / 2147483647
    end
end

local function dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

---Quantise a world coordinate pair to a stable 20-unit lattice vertex key.
---@param x number
---@param y number
---@return string
function M.vkey(x, y)
    return string.format('%d,%d', math.floor(x / 20 + 0.5) * 20, math.floor(y / 20 + 0.5) * 20)
end

---Build a canonical undirected edge key from two lattice vertex keys.
---@param v0 string
---@param v1 string
---@return string
function M.edge_key(v0, v1)
    return v0 <= v1 and (v0 .. '|' .. v1) or (v1 .. '|' .. v0)
end

local function make_uf()
    local parent = {}
    local function find(a)
        local p = parent[a]
        if p == nil then
            parent[a] = a
            return a
        end
        while p ~= parent[p] do
            parent[p] = parent[parent[p]]
            p = parent[p]
        end
        parent[a] = p
        return p
    end
    local function union(a, b)
        local ra, rb = find(a), find(b)
        if ra ~= rb then
            parent[ra] = rb
            return true
        end
        return false
    end
    return { find = find, union = union }
end

local TYPE_MATCHERS = {
    { pat = 'COMMAND', cat = 'HQ' },
    { pat = 'COMMUNICATION_TRENCH', cat = 'COMM' },
    { pat = 'FIRING_TRENCH', cat = 'TRENCH' },
    { pat = 'TRENCH_TRIANGLE', cat = 'TRENCH' },
    { pat = 'BARBWIRE', cat = 'WIRE' },
    { pat = 'RAZORWIRE', cat = 'WIRE' },
    { pat = 'BALLOON', cat = 'BALLOON' },
    { pat = 'ARTILLERY', cat = 'ARTY' },
    { pat = 'FIELD_GUN', cat = 'ARTY' },
    { pat = 'BUNKER', cat = 'BUNKER' },
    { pat = 'SPUR', cat = 'SPUR' },
}

---Classify a stock or V2 structure ObjectType string into a Design-C category.
---@param obj_type string?
---@return string
function M.classify_existing(obj_type)
    local u = string.upper(tostring(obj_type or ''))
    if u == 'H' then
        return 'HQ'
    end
    for i = 1, #TYPE_MATCHERS do
        if string.find(u, TYPE_MATCHERS[i].pat, 1, true) then
            return TYPE_MATCHERS[i].cat
        end
    end
    return 'OTHER'
end

local function endpoint_span(cat, suf)
    local half = (cat == 'COMM') and 0.5 or 1.0
    if suf == '_01' or suf == '_04' then
        return 480 * half, 800 * half
    end
    if suf == '_02' or suf == '_05' then
        return 480 * half, -800 * half
    end
    return 960 * half, 0
end

local LATTICE_CATS = { TRENCH = true, HQ = true, BUNKER = true, COMM = true }

---Infer exact universal `(20, 420) mod (480, 800)` lattice endpoints from centre + ObjectType.
---@param x number
---@param y number
---@param obj_type string?
---@param cat string
---@return string?, string?
function M.infer_endpoints(x, y, obj_type, cat)
    if not LATTICE_CATS[cat] then
        return nil, nil
    end
    local suf = string.sub(string.upper(tostring(obj_type or '')), -3)
    local dx, dy = endpoint_span(cat, suf)
    return M.vkey(x - dx, y - dy), M.vkey(x + dx, y + dy)
end

---Check whether a kept trench roughly faces the enemy side (NORTH faces ~270 deg, SOUTH faces ~90 deg).
---@param facing number?
---@param side string
---@return boolean
function M.is_facing_enemy(facing, side)
    local f = (tonumber(facing) or 0) % 360
    if side == 'NORTH' then
        return f >= 190 and f <= 350
    end
    return f >= 10 and f <= 170
end

local function pick_base_belts(cfg, offensive, year, age, displaced, kept_firing)
    local prof = cfg.belt_profiles
    if offensive then
        return prof.attack
    end
    if year <= 1914 or age == 0 then
        return prof.early_1914
    end
    if year >= 1917 or age >= 5 then
        return prof.late_elastic
    end
    if displaced and kept_firing == 0 then
        return prof.displaced_1916
    end
    return prof.mid_1916
end

local function normalize_belts(base, tilt)
    local f = math.max(0.05, base.front + (tilt and tilt.front_delta or 0))
    local s = math.max(0.05, base.support + (tilt and tilt.support_delta or 0))
    local r = math.max(0.05, base.reserve + (tilt and tilt.reserve_delta or 0))
    local h = math.max(0.03, base.hq + (tilt and tilt.hq_delta or 0))
    local sum = f + s + r + h
    return { front = f / sum, support = s / sum, reserve = r / sum, hq = h / sum }
end

local function compute_arty_targets(offensive, base_supply)
    if base_supply < 450 then
        return offensive and 0 or 1, offensive and 1 or 0
    end
    if base_supply < 750 then
        return 1, 1
    end
    return offensive and 1 or 2, offensive and 2 or 1
end

local function compute_support_counts(offensive, age, base_supply)
    local spur = offensive and 2 or (3 + math.min(2, math.floor(age / 3)))
    if base_supply < 500 then
        spur = math.min(spur, 2)
    end
    local wire = offensive and 2 or (6 + math.min(4, age))
    if base_supply < 400 then
        wire = math.min(wire, 3)
    end
    local balloon = ((base_supply >= 1250) or (offensive and base_supply >= 900)) and 1 or 0
    return spur, wire, balloon
end

local function compute_trench_counts(cfg, offensive, age, base_supply, bonus_segs, kept_firing)
    local base_firing = offensive and (10 + math.min(6, age)) or (16 + math.min(10, age * 2))
    if base_supply < 500 then
        base_firing = math.max(6, math.floor(base_firing * (base_supply / 500)))
    end
    local extra_firing = math.floor(bonus_segs * 0.67)
    local extra_comm = bonus_segs - extra_firing
    local comm_ratio = cfg.fixed_comm_ratio * (offensive and 0.85 or 1.0)
    local comm_target = math.max(4, math.floor(base_firing * comm_ratio + 0.5)) + extra_comm
    if base_supply < 300 then
        comm_target = math.min(comm_target, 4)
    end
    return math.max(0, base_firing - kept_firing) + extra_firing, comm_target
end

local function compute_budget_and_bonus(cfg, supply, offensive, displaced, kept_firing, tilt)
    local bonus_segs = (displaced and kept_firing == 0 and supply >= cfg.displaced_bonus_supply)
            and cfg.displaced_bonus_segments
        or 0
    local base_supply = supply - bonus_segs * 2
    local base_pct = offensive and cfg.attack_budget_pct or cfg.defend_budget_pct
    local pct = clamp(base_pct + (tilt and tilt.budget_delta or 0), cfg.min_budget_pct, cfg.max_budget_pct)
    local budget = math.min(supply, math.floor(base_supply * pct) + bonus_segs * 2)
    return budget, base_supply, bonus_segs
end

---Compute honest situational pre-battle doctrine (zero difficulty scaling, zero free Supply).
---@param ctx table
---@param cfg V2TrenchSitingData
---@return V2TrenchDoctrine
function M.compute_doctrine(ctx, cfg)
    local supply = math.max(0, math.floor(tonumber(ctx.supply) or 0))
    local age = math.max(0, math.floor(tonumber(ctx.front_age) or 0))
    local year = math.floor(tonumber(ctx.year) or 1916)
    local offensive, displaced = ctx.offensive == true, ctx.displaced == true
    local kept_firing = math.max(0, math.floor(tonumber(ctx.kept_firing) or 0))
    local tilt = type(ctx.persona_id) == 'string' and cfg.persona_tilts[ctx.persona_id] or nil
    local belts = normalize_belts(pick_base_belts(cfg, offensive, year, age, displaced, kept_firing), tilt)
    local budget, base_supply, bonus_segs =
        compute_budget_and_bonus(cfg, supply, offensive, displaced, kept_firing, tilt)
    local new_firing, new_comm =
        compute_trench_counts(cfg, offensive, age, base_supply, bonus_segs, kept_firing)
    local heavy, light = compute_arty_targets(offensive, base_supply)
    local spur, wire, balloon = compute_support_counts(offensive, age, base_supply)
    return {
        supply = supply,
        prebattle_budget = budget,
        belt_shares = belts,
        new_firing_target = new_firing,
        new_comm_target = new_comm,
        heavy_arty_target = heavy,
        light_arty_target = light,
        spur_target = spur,
        wire_target = wire,
        balloon_target = balloon,
        upgrade_target = math.min(cfg.max_trench_upgrades, math.floor(supply / cfg.upgrade_supply_step)),
        mortar_share = tilt and tilt.mortar_share or cfg.default_mortar_share,
        jitter = cfg.fixed_jitter,
        offensive = offensive,
        displaced = displaced,
        front_age = age,
        year = year,
    }
end

local function infer_band(y, side, y_min, y_max)
    local span = math.max(1, y_max - y_min)
    local depth = (side == 'NORTH') and ((y - y_min) / span) or ((y_max - y) / span)
    if depth < 0.28 then
        return 'front'
    end
    if depth < 0.58 then
        return 'support'
    end
    if depth < 0.82 then
        return 'reserve'
    end
    return 'hq'
end

local function infer_flank(x, x_min, x_max)
    local span = math.max(1, x_max - x_min)
    local frac = (x - x_min) / span
    if frac < 0.33 then
        return 'west'
    end
    if frac > 0.67 then
        return 'east'
    end
    return 'center'
end

local function template_bounds(templates)
    local xmin, xmax, ymin, ymax = math.huge, -math.huge, math.huge, -math.huge
    for ti = 1, #templates do
        local list = templates[ti]
        if type(list) == 'table' then
            for i = 1, #list do
                local pos = list[i] and list[i].Position
                if type(pos) == 'table' and tonumber(pos.X) and tonumber(pos.Y) then
                    xmin, xmax = math.min(xmin, pos.X), math.max(xmax, pos.X)
                    ymin, ymax = math.min(ymin, pos.Y), math.max(ymax, pos.Y)
                end
            end
        end
    end
    if xmin > xmax then
        return -10000, 10000, -10000, 10000
    end
    return xmin, xmax, ymin, ymax
end

local DIAG_SUFFIXES = { _01 = true, _02 = true, _04 = true, _05 = true }
local SKIP_TEMPLATE_CATS = { OTHER = true, HQ = true, BUNKER = true }

local function extract_template_xy(entry)
    if type(entry) ~= 'table' or type(entry.Position) ~= 'table' or type(entry.ObjectType) ~= 'string' then
        return nil, nil, nil
    end
    local x, y = tonumber(entry.Position.X), tonumber(entry.Position.Y)
    if x == nil or y == nil then
        return nil, nil, nil
    end
    return x, y, entry.ObjectType
end

local function make_template_candidate(idx, entry, side, bounds_box)
    local x, y, obj_type = extract_template_xy(entry)
    if not (x and y and obj_type) then
        return nil, nil
    end
    local cat = M.classify_existing(obj_type)
    if SKIP_TEMPLATE_CATS[cat] then
        return nil, nil
    end
    local v0, v1 = M.infer_endpoints(x, y, obj_type, cat)
    local suf = string.sub(string.upper(obj_type), -3)
    local dedup = cat .. ':' .. M.vkey(x, y) .. ':' .. suf
    return dedup,
        {
            id = 'tpl_' .. tostring(idx),
            cat = cat,
            object_type = obj_type,
            x = x,
            y = y,
            facing = tonumber(entry.Facing) or (side == 'NORTH' and 270 or 90),
            zone = infer_band(y, side, bounds_box[3], bounds_box[4]),
            flank = infer_flank(x, bounds_box[1], bounds_box[2]),
            v0 = v0,
            v1 = v1,
            is_diag = DIAG_SUFFIXES[suf] == true,
            elev = 0.5,
            road = 0.0,
            flag_score = 0.0,
            wood_edge = 0.0,
            rear_safety = 0.5,
        }
end

---Convert one or more stock template lists into a deduplicated Design-C candidate pool.
---@param templates table[]
---@param side string
---@return table[]
function M.merge_template_pool(templates, side)
    local xmin, xmax, ymin, ymax = template_bounds(templates)
    local box = { xmin, xmax, ymin, ymax }
    local out, seen, idx = {}, {}, 0
    for ti = 1, #templates do
        local list = templates[ti]
        if type(list) == 'table' then
            for i = 1, #list do
                idx = idx + 1
                local key, cand = make_template_candidate(idx, list[i], side, box)
                if key and cand and not seen[key] then
                    seen[key] = true
                    out[#out + 1] = cand
                end
            end
        end
    end
    return out
end

local PRICE_BY_CAT = {
    TRENCH = 'FIRING_TRENCH_BASIC',
    COMM = 'COMMUNICATION_TRENCH',
    SPUR = 'TRENCH_SPUR_MG',
    ARTY_HEAVY = 'TRENCH_ARTILLERY_HEAVY',
    ARTY_LIGHT = 'TRENCH_ARTILLERY_LIGHT',
    BALLOON = 'TRENCH_SPUR_OBS_BALLOON',
}

local function get_price(engine, cfg, obj_type, cat)
    if type(engine.get_default_price) == 'function' then
        local p = engine.get_default_price(obj_type)
        if type(p) == 'number' and p >= 0 then
            return p
        end
    end
    if cat == 'WIRE' then
        local is_razor = string.find(string.upper(tostring(obj_type or '')), 'RAZOR', 1, true) ~= nil
        return cfg.default_prices[is_razor and 'GRID_PLACE_RAZORWIRE' or 'GRID_PLACE_BARBWIRE']
    end
    local key = PRICE_BY_CAT[cat]
    return key and cfg.default_prices[key] or 0
end

local function effective_clear_radius(cand_cat, occ_cat, base_req)
    if cand_cat == 'COMM' and (occ_cat == 'TRENCH' or occ_cat == 'HQ') then
        return 620
    end
    if cand_cat == 'SPUR' and (occ_cat == 'TRENCH' or occ_cat == 'COMM' or occ_cat == 'HQ') then
        return 260
    end
    if cand_cat == 'WIRE' and occ_cat == 'TRENCH' then
        return 650
    end
    return base_req
end

local function is_blocked(st, cand, min_clear)
    if cand.v0 and cand.v1 and st.occupied_edges[M.edge_key(cand.v0, cand.v1)] then
        return true
    end
    for i = 1, #st.occupied_points do
        local p = st.occupied_points[i]
        local req = effective_clear_radius(cand.cat, p.cat, math.min(min_clear, p.r))
        if dist(cand.x, cand.y, p.x, p.y) < req then
            return true
        end
    end
    return false
end

local function record_live_edge(st, v0, v1)
    if not (v0 and v1) then
        return
    end
    st.occupied_edges[M.edge_key(v0, v1)] = true
    st.live_vertices[v0] = (st.live_vertices[v0] or 0) + 1
    st.live_vertices[v1] = (st.live_vertices[v1] or 0) + 1
    st.uf.union(v0, v1)
end

local function record_kept_firing(st, w, v0, v1)
    st.kept_firing = st.kept_firing + 1
    local z = w.zone or 'front'
    local fl = w.flank or 'center'
    if st.belt_counts[z] ~= nil then
        st.belt_counts[z] = st.belt_counts[z] + 1
    end
    if st.flank_counts[fl] ~= nil then
        st.flank_counts[fl] = st.flank_counts[fl] + 1
    end
    st.firing_list[#st.firing_list + 1] =
        { x = w.x, y = w.y, v0 = v0, v1 = v1, zone = z, flank = fl, kept = true }
end

local function register_existing_work(st, w, cfg)
    if w.dead then
        return
    end
    local cat = M.classify_existing(w.object_type)
    local v0, v1 = M.infer_endpoints(w.x, w.y, w.object_type, cat)
    if v0 and v1 then
        st.occupied_edges[M.edge_key(v0, v1)] = true
    end
    local br = cfg.clearance[cat] or cfg.clearance.OTHER
    st.occupied_points[#st.occupied_points + 1] = { x = w.x, y = w.y, r = br, cat = cat }
    if w.owner ~= st.player then
        return
    end
    record_live_edge(st, v0, v1)
    if cat == 'HQ' and v0 then
        st.hq_vertex = v0
    elseif cat == 'TRENCH' and M.is_facing_enemy(w.facing, st.side) then
        record_kept_firing(st, w, v0, v1)
    end
end

local function partition_pool(candidates, rng, jitter)
    local pool = { TRENCH = {}, COMM = {}, ARTY = {}, SPUR = {}, WIRE = {}, BALLOON = {} }
    for i = 1, #candidates do
        local c = candidates[i]
        local list = pool[c.cat]
        if list then
            local copy = {}
            for k, v in pairs(c) do
                copy[k] = v
            end
            copy._noise = (rng() - 0.5) * jitter
            list[#list + 1] = copy
        end
    end
    return pool
end

local function commit_built_work(st, cand, cat_key, actual_cost)
    st.remaining_budget = math.max(0, st.remaining_budget - actual_cost)
    st.stats.spent = st.stats.spent + actual_cost
    st.stats.by_cat[cat_key] = (st.stats.by_cat[cat_key] or 0) + 1
    record_live_edge(st, cand.v0, cand.v1)
    local br = st.cfg.clearance[cat_key] or st.cfg.clearance.OTHER
    st.occupied_points[#st.occupied_points + 1] = { x = cand.x, y = cand.y, r = br, cat = cat_key }
    st.built[#st.built + 1] = {
        id = cand.id,
        cat = cat_key,
        object_type = cand.object_type,
        x = cand.x,
        y = cand.y,
        facing = cand.facing,
        zone = cand.zone,
        flank = cand.flank,
        cost = actual_cost,
        v0 = cand.v0,
        v1 = cand.v1,
    }
end

local function try_build(st, cand, cat_key, add_pop)
    local price = get_price(st.engine, st.cfg, cand.object_type, cat_key)
    local live_supply = st.engine.get_currency(st.player)
    if price > st.remaining_budget or price > live_supply then
        return false, 'budget'
    end
    if st.engine.can_build_structure and not st.engine.can_build_structure(st.player, cand.object_type) then
        return false, 'voter'
    end
    st.stats.attempted_calls = st.stats.attempted_calls + 1
    local obj, err = st.engine.request_create_structure(
        st.player,
        cand.object_type,
        cand.x,
        cand.y,
        cand.facing,
        add_pop == true,
        false
    )
    if not obj then
        st.stats.refused_calls = st.stats.refused_calls + 1
        cand._refused = true
        return false, err or 'refused'
    end
    local delta = live_supply - st.engine.get_currency(st.player)
    commit_built_work(st, cand, cat_key, delta < 0 and price or delta)
    return true, obj
end

local function pick_best_candidate(st, list, clear_r, score_fn, count_double_dig)
    local best, best_score = nil, -1e9
    for i = 1, #list do
        local c = list[i]
        if not c._used and not c._refused then
            if is_blocked(st, c, clear_r) then
                c._used = true
                if count_double_dig then
                    st.stats.double_dig_prevented = st.stats.double_dig_prevented + 1
                end
            else
                local sc = score_fn(c)
                if sc and sc > best_score then
                    best, best_score = c, sc
                end
            end
        end
    end
    return best
end

local function shares_vertex(a, b)
    return a.v0 == b.v0 or a.v0 == b.v1 or a.v1 == b.v0 or a.v1 == b.v1
end

local function firing_crowd_penalty(st, c)
    local crowd, diag_touch = 0, false
    local lim = st.cfg.crowd_dist
    for j = 1, #st.firing_list do
        local f = st.firing_list[j]
        if dist(c.x, c.y, f.x, f.y) < lim then
            crowd = crowd + 1
        end
        if c.is_diag and f.is_diag and shares_vertex(c, f) then
            diag_touch = true
        end
    end
    local pen = crowd >= 2 and ((crowd - 1) * 0.30) or 0
    return diag_touch and (pen + 0.55) or pen
end

local function firing_conn_bonus(st, c)
    local v0_deg = c.v0 and st.live_vertices[c.v0] or 0
    local v1_deg = c.v1 and st.live_vertices[c.v1] or 0
    if v0_deg == 1 or v1_deg == 1 then
        return c.is_diag and 0.16 or 0.36
    end
    if v0_deg >= 2 or v1_deg >= 2 then
        return -0.25
    end
    return 0
end

local function score_firing_cand(st, c, total_target, total_now)
    local z = c.zone or 'front'
    local fl = c.flank or 'center'
    local belt_need = ((st.doc.belt_shares[z] or 0.25) - (st.belt_counts[z] or 0) / math.max(total_target, 1))
        * 3.2
    local flank_need = (0.33 - (st.flank_counts[fl] or 0) / total_now) * 0.95 + (st.flank_bias[fl] or 0)
    local orient_val = c.is_diag and (-0.18 + st.diag_bias) or 0.18
    local terrain_val = 0.55 * (c.elev or 0.5)
        + 0.48 * (c.road or 0)
        + 0.42 * (c.flag_score or 0)
        + 0.22 * (c.wood_edge or 0)
        + orient_val
    return belt_need
        + flank_need
        + terrain_val
        + firing_conn_bonus(st, c)
        - firing_crowd_penalty(st, c)
        + c._noise
end

local function record_new_firing(st, best)
    local z, fl = best.zone or 'front', best.flank or 'center'
    st.belt_counts[z] = (st.belt_counts[z] or 0) + 1
    st.flank_counts[fl] = (st.flank_counts[fl] or 0) + 1
    st.stats.by_zone[z] = (st.stats.by_zone[z] or 0) + 1
    st.firing_list[#st.firing_list + 1] = {
        x = best.x,
        y = best.y,
        v0 = best.v0,
        v1 = best.v1,
        zone = z,
        flank = fl,
        kept = false,
        is_diag = best.is_diag == true,
    }
end

local function phase_firing(st)
    local total_target = st.kept_firing + st.doc.new_firing_target
    local built = 0
    while built < st.doc.new_firing_target do
        local total_now = math.max(1, st.kept_firing + built)
        local best = pick_best_candidate(st, st.pool.TRENCH, 1050, function(c)
            return score_firing_cand(st, c, total_target, total_now)
        end, true)
        if not best then
            break
        end
        best._used = true
        local ok, reason = try_build(st, best, 'TRENCH', false)
        if ok then
            built = built + 1
            record_new_firing(st, best)
        elseif reason == 'budget' then
            break
        end
    end
end

local function touches_hq_component(st, c, v0_live, v1_live)
    if not st.hq_vertex then
        return false
    end
    local hq_r = st.uf.find(st.hq_vertex)
    return (v0_live and st.uf.find(c.v0) == hq_r) or (v1_live and st.uf.find(c.v1) == hq_r)
end

local function comm_link_score(st, c, v0_live, v1_live)
    if v0_live and v1_live then
        return st.uf.find(c.v0) ~= st.uf.find(c.v1) and 1.40 or 0.15
    end
    return 0.55 + 0.35 * (c.spine_val or 0)
end

local function score_comm_cand(st, c)
    local v0_live = c.v0 ~= nil and (st.live_vertices[c.v0] or 0) > 0
    local v1_live = c.v1 ~= nil and (st.live_vertices[c.v1] or 0) > 0
    if not (v0_live or v1_live) then
        return nil
    end
    local base = comm_link_score(st, c, v0_live, v1_live)
    local hq_b = touches_hq_component(st, c, v0_live, v1_live) and 0.25 or 0
    return base + hq_b + 0.20 * (c.flag_score or 0) + c._noise * 0.6
end

local function phase_comm(st)
    local built = 0
    while built < st.doc.new_comm_target do
        local best = pick_best_candidate(st, st.pool.COMM, 450, function(c)
            return score_comm_cand(st, c)
        end, false)
        if not best then
            break
        end
        best._used = true
        local ok, reason = try_build(st, best, 'COMM', false)
        if ok then
            built = built + 1
        elseif reason == 'budget' then
            break
        end
    end
end

local function min_dist_to_list(x, y, list)
    local best = 999999
    for i = 1, #list do
        local d = dist(x, y, list[i].x, list[i].y)
        if d < best then
            best = d
        end
    end
    return best
end

local function score_arty_cand(st, c, built_arty)
    local min_d = min_dist_to_list(c.x, c.y, built_arty)
    if min_d < st.cfg.arty_spacing then
        return nil
    end
    return 0.60 * (c.rear_safety or 0.5) + 0.30 * (c.road or 0) + 0.25 * math.min(1.0, min_d / 6000) + c._noise
end

local function build_arty_kind(st, built_arty, kind_key, obj_type_name, target_n)
    local n = 0
    while n < target_n do
        local best = pick_best_candidate(st, st.pool.ARTY, 1200, function(c)
            return score_arty_cand(st, c, built_arty)
        end, false)
        if not best then
            break
        end
        best._used = true
        best.object_type = obj_type_name
        local ok, reason = try_build(st, best, kind_key, true)
        if ok then
            n = n + 1
            built_arty[#built_arty + 1] = { x = best.x, y = best.y }
        elseif reason == 'budget' then
            break
        end
    end
end

local function phase_arty(st, opts)
    local built_arty = {}
    local heavy_type = opts.heavy_arty_type or 'TRENCH_ARTILLERY_COMPANY_GERMAN_00'
    local light_type = opts.light_arty_type or 'TRENCH_LIGHT_FIELD_GUN_COMPANY_GERMAN_00'
    if st.doc.offensive then
        build_arty_kind(st, built_arty, 'ARTY_LIGHT', light_type, st.doc.light_arty_target)
        build_arty_kind(st, built_arty, 'ARTY_HEAVY', heavy_type, st.doc.heavy_arty_target)
    else
        build_arty_kind(st, built_arty, 'ARTY_HEAVY', heavy_type, st.doc.heavy_arty_target)
        build_arty_kind(st, built_arty, 'ARTY_LIGHT', light_type, st.doc.light_arty_target)
    end
end

local function score_spur_cand(st, c, built_spurs)
    if c.anchor_v and (st.live_vertices[c.anchor_v] or 0) <= 0 then
        return nil
    end
    if min_dist_to_list(c.x, c.y, built_spurs) < st.cfg.spur_spacing then
        return nil
    end
    local z_bonus = c.zone == 'front' and 0.25 or (c.zone == 'support' and 0.20 or 0.05)
    return 0.55 * (c.road or 0) + 0.50 * (c.elev or 0.5) + 0.45 * (c.flag_score or 0) + z_bonus + c._noise
end

local function phase_spurs(st)
    local built_spurs = {}
    local mortars_ok = st.engine.has_tech and st.engine.has_tech(st.player, 'TECH_TWAR_IndirectWeapon_1')
        or false
    while #built_spurs < st.doc.spur_target do
        local best = pick_best_candidate(st, st.pool.SPUR, 350, function(c)
            return score_spur_cand(st, c, built_spurs)
        end, false)
        if not best then
            break
        end
        best._used = true
        if mortars_ok and best.mortar_type and (best.zone ~= 'front' or st.rng() < st.doc.mortar_share) then
            best.object_type = best.mortar_type
        end
        local ok, reason = try_build(st, best, 'SPUR', false)
        if ok then
            built_spurs[#built_spurs + 1] = { x = best.x, y = best.y }
        elseif reason == 'budget' then
            break
        end
    end
end

local function phase_balloon(st, foggy)
    if foggy or st.doc.balloon_target <= 0 then
        return
    end
    local best = pick_best_candidate(st, st.pool.BALLOON, 1200, function(c)
        return 0.6 * (c.rear_safety or 0.5) + 0.3 * (c.elev or 0.5) + c._noise
    end, false)
    if best then
        best._used = true
        try_build(st, best, 'BALLOON', false)
    end
end

local function screens_any_firing(st, c)
    local ahead_min = st.cfg.wire_ahead_min
    local d_min, d_max = st.cfg.wire_min_dist, st.cfg.wire_max_dist
    for j = 1, #st.firing_list do
        local f = st.firing_list[j]
        local d = dist(c.x, c.y, f.x, f.y)
        local ahead = (st.side == 'NORTH') and (c.y < f.y - ahead_min) or (c.y > f.y + ahead_min)
        if ahead and d >= d_min and d <= d_max then
            return true
        end
    end
    return false
end

local function score_wire_cand(st, c)
    if not screens_any_firing(st, c) then
        return nil
    end
    local z_bonus = c.zone == 'front' and 0.35 or 0.15
    return 0.50 * (c.road or 0) + 0.45 * (c.flag_score or 0) + z_bonus + c._noise
end

local function phase_wire(st)
    local built = 0
    while built < st.doc.wire_target do
        local best = pick_best_candidate(st, st.pool.WIRE, 550, function(c)
            return score_wire_cand(st, c)
        end, false)
        if not best then
            break
        end
        best._used = true
        local ok, reason = try_build(st, best, 'WIRE', false)
        if ok then
            built = built + 1
        elseif reason == 'budget' then
            break
        end
    end
end

local function init_plan_state(engine, player, cfg, side, rng, start_currency)
    return {
        engine = engine,
        player = player,
        cfg = cfg,
        side = side,
        rng = rng,
        occupied_edges = {},
        occupied_points = {},
        live_vertices = {},
        uf = make_uf(),
        hq_vertex = nil,
        kept_firing = 0,
        belt_counts = { front = 0, support = 0, reserve = 0, hq = 0 },
        flank_counts = { west = 0, center = 0, east = 0 },
        firing_list = {},
        built = {},
        flank_bias = {
            west = (rng() - 0.5) * 0.28,
            center = (rng() - 0.5) * 0.20,
            east = (rng() - 0.5) * 0.28,
        },
        diag_bias = (rng() - 0.5) * 0.14,
        stats = {
            start_supply = start_currency,
            prebattle_budget = 0,
            spent = 0,
            kept_firing = 0,
            refused_calls = 0,
            attempted_calls = 0,
            double_dig_prevented = 0,
            by_cat = { TRENCH = 0, COMM = 0, ARTY_HEAVY = 0, ARTY_LIGHT = 0, SPUR = 0, WIRE = 0, BALLOON = 0 },
            by_zone = { front = 0, support = 0, reserve = 0, hq = 0 },
        },
    }
end

local function read_engine_context(engine)
    return {
        front_age = engine.get_front_age and engine.get_front_age() or 0,
        year = engine.get_campaign_year and engine.get_campaign_year() or 1916,
        offensive = engine.is_offensive and engine.is_offensive() or false,
        foggy = engine.is_foggy and engine.is_foggy() or false,
    }
end

---Score and build fortifications from a Design-C candidate pool (or stock-template union fallback).
---@param engine table
---@param player any
---@param candidates table[]
---@param cfg V2TrenchSitingData
---@param opts table?
---@return table[], table
function M.plan_and_build(engine, player, candidates, cfg, opts)
    local o = type(opts) == 'table' and opts or {}
    local rng = make_rng(o.seed or 1)
    local start_currency = engine.get_currency(player)
    local st = init_plan_state(engine, player, cfg, o.side or 'NORTH', rng, start_currency)
    local existing = engine.get_existing_works and engine.get_existing_works() or {}
    for i = 1, #existing do
        register_existing_work(st, existing[i], cfg)
    end
    local ectx = read_engine_context(engine)
    local displaced = o.displaced
    if displaced == nil then
        displaced = (not ectx.offensive) and (ectx.front_age >= 1) and (st.kept_firing == 0)
    end
    st.doc = M.compute_doctrine({
        supply = start_currency,
        front_age = ectx.front_age,
        year = ectx.year,
        offensive = ectx.offensive,
        displaced = displaced,
        kept_firing = st.kept_firing,
        persona_id = o.persona_id,
    }, cfg)
    st.remaining_budget = st.doc.prebattle_budget
    st.stats.prebattle_budget = st.doc.prebattle_budget
    st.stats.kept_firing = st.kept_firing
    st.pool = partition_pool(candidates, rng, st.doc.jitter)

    phase_firing(st)
    phase_comm(st)
    phase_arty(st, o)
    phase_spurs(st)
    phase_balloon(st, ectx.foggy)
    phase_wire(st)

    st.stats.end_supply = engine.get_currency(player)
    st.stats.doctrine = st.doc
    return st.built, st.stats
end

return M
