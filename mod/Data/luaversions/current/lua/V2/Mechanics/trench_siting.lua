-- Stage 5 Pure Design-C Tactical Trench Siting Mechanic (`V2/Core` + `V2/Store` contract).
-- Pure Lua 5.1: zero globals, zero engine calls, zero handles in state, zero difficulty
-- queries (full AI strength at every difficulty), zero free-Supply supplements, deterministic
-- Park-Miller Lehmer PRNG, and strict kept-trench protection on the (20, 420) mod (480, 800) lattice.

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
---@field mortar_share number
---@field jitter number
---@field offensive boolean
---@field displaced boolean
---@field front_age integer
---@field year integer

local M = {
    id = 'trench_siting',
    version = 1,
    events = {
        siting_start = true,
        siting_propose = true,
        siting_result = true,
    },
}

local DEF_PHASES = { 'TRENCH', 'COMM', 'ARTY_HEAVY', 'ARTY_LIGHT', 'SPUR', 'BALLOON', 'WIRE', 'DONE' }
local OFF_PHASES = { 'TRENCH', 'COMM', 'ARTY_LIGHT', 'ARTY_HEAVY', 'SPUR', 'BALLOON', 'WIRE', 'DONE' }
local VALID_PHASES = {
    TRENCH = true,
    COMM = true,
    ARTY_HEAVY = true,
    ARTY_LIGHT = true,
    SPUR = true,
    BALLOON = true,
    WIRE = true,
    DONE = true,
}
local CAT_KEYS = { 'TRENCH', 'COMM', 'ARTY_HEAVY', 'ARTY_LIGHT', 'SPUR', 'BALLOON', 'WIRE' }
local ZONE_KEYS = { 'front', 'support', 'reserve', 'hq' }
local FLANK_KEYS = { 'west', 'center', 'east' }

local function clamp(v, lo, hi)
    if v < lo then
        return lo
    end
    if v > hi then
        return hi
    end
    return v
end

local function normalize_seed(seed)
    local s = math.floor(math.abs(tonumber(seed) or 1)) % 2147483647
    return s <= 0 and 1 or s
end

local function step_rng(rng_state)
    local next_s = (rng_state * 48271) % 2147483647
    if next_s <= 0 then
        next_s = 1
    end
    return next_s, next_s / 2147483647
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

---Return true when an ObjectType name matches a verified build-17044257 HQ structure.
---@param obj_type string?
---@return boolean
function M.is_hq_type(obj_type)
    if type(obj_type) ~= 'string' then
        return false
    end
    local u = string.upper(obj_type)
    return u == 'H' or u == 'TRENCH_HQ_TRIANGLE' or string.match(u, '^STRUCTURE_FACTION%d_HQ_') ~= nil
end

local TYPE_MATCHERS = {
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
    if M.is_hq_type(obj_type) then
        return 'HQ'
    end
    local u = string.upper(tostring(obj_type or ''))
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

local function first_str(a, b, fallback)
    if type(a) == 'string' and a ~= '' then
        return a
    end
    if type(b) == 'string' and b ~= '' then
        return b
    end
    return fallback
end

---Resolve faction-appropriate artillery, mortar, and balloon ObjectType names from static data.
---@param cfg V2TrenchSitingData
---@param faction string?
---@param opts table?
---@return V2TrenchFactionTypes
function M.resolve_faction_types(cfg, faction, opts)
    local o = type(opts) == 'table' and opts or {}
    local by_f = type(cfg.faction_types) == 'table' and cfg.faction_types or {}
    local base = (type(faction) == 'string' and by_f[faction]) or by_f.Faction2 or {}
    return {
        heavy_arty = first_str(o.heavy_arty_type, base.heavy_arty, 'TRENCH_ARTILLERY_COMPANY_GERMAN_00'),
        light_arty = first_str(o.light_arty_type, base.light_arty, 'TRENCH_LIGHT_FIELD_GUN_COMPANY_GERMAN_00'),
        mortar = first_str(o.mortar_type, base.mortar, 'TRENCH_SPUR_MORTAR_GERMAN'),
        balloon = first_str(o.balloon_type, base.balloon, 'TRENCH_SPUR_OBS_BALLOON_CP'),
    }
end

local PRICE_BY_CAT = {
    TRENCH = 'FIRING_TRENCH_BASIC',
    COMM = 'COMMUNICATION_TRENCH',
    SPUR = 'TRENCH_SPUR_MG',
    ARTY_HEAVY = 'TRENCH_ARTILLERY_HEAVY',
    ARTY_LIGHT = 'TRENCH_ARTILLERY_LIGHT',
    BALLOON = 'TRENCH_SPUR_OBS_BALLOON',
}

---Preserve a `_01.._05` triangle-grid rotation suffix from `source_type` onto `base_type`.
---@param base_type string?
---@param source_type string?
---@return string?
function M.with_rotation_suffix(base_type, source_type)
    if type(base_type) ~= 'string' or base_type == '' then
        return base_type
    end
    local clean_base = string.gsub(base_type, '_0[1-5]$', '')
    local suf = type(source_type) == 'string' and string.match(source_type, '(_0[1-5])$') or nil
    return suf and (clean_base .. suf) or clean_base
end

---Return the verified stock fallback TacticalPrice for a structure category/type.
---@param cfg V2TrenchSitingData
---@param obj_type string?
---@param cat string
---@return integer
function M.default_price(cfg, obj_type, cat)
    local upper = string.upper(tostring(obj_type or ''))
    if cat == 'WIRE' then
        local is_razor = string.find(upper, 'RAZOR', 1, true) ~= nil
        return cfg.default_prices[is_razor and 'GRID_PLACE_RAZORWIRE' or 'GRID_PLACE_BARBWIRE']
    end
    if cat == 'SPUR' and string.find(upper, 'MORTAR', 1, true) ~= nil then
        return cfg.default_prices.TRENCH_SPUR_MORTAR
    end
    local key = PRICE_BY_CAT[cat]
    return key and cfg.default_prices[key] or 0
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

local function make_template_candidate(idx, entry, side, bounds_box, faction_spec)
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
    local mortar_type = (cat == 'SPUR' and type(faction_spec) == 'table')
            and M.with_rotation_suffix(faction_spec.mortar, obj_type)
        or nil
    return dedup,
        {
            id = 'tpl_' .. tostring(idx),
            cat = cat,
            object_type = obj_type,
            mortar_type = mortar_type,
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

---Convert one or more normalized stock template lists into a deduplicated Design-C candidate pool.
---@param templates table[]
---@param side string
---@param faction_spec V2TrenchFactionTypes?
---@return table[]
function M.merge_template_pool(templates, side, faction_spec)
    local xmin, xmax, ymin, ymax = template_bounds(templates)
    local box = { xmin, xmax, ymin, ymax }
    local out, seen, idx = {}, {}, 0
    for ti = 1, #templates do
        local list = templates[ti]
        if type(list) == 'table' then
            for i = 1, #list do
                idx = idx + 1
                local key, cand = make_template_candidate(idx, list[i], side, box, faction_spec)
                if key and cand and not seen[key] then
                    seen[key] = true
                    out[#out + 1] = cand
                end
            end
        end
    end
    return out
end

local function record_live_edge(board, v0, v1)
    if not (v0 and v1) then
        return
    end
    board.occupied_edges[M.edge_key(v0, v1)] = true
    board.live_vertices[v0] = (board.live_vertices[v0] or 0) + 1
    board.live_vertices[v1] = (board.live_vertices[v1] or 0) + 1
    board.uf.union(v0, v1)
end

local function register_existing_work(board, w, player, side, cfg)
    if w.dead then
        return
    end
    local cat = M.classify_existing(w.object_type)
    local v0, v1 = M.infer_endpoints(w.x, w.y, w.object_type, cat)
    if v0 and v1 then
        board.occupied_edges[M.edge_key(v0, v1)] = true
    end
    local br = cfg.clearance[cat] or cfg.clearance.OTHER
    board.occupied_points[#board.occupied_points + 1] = { x = w.x, y = w.y, r = br, cat = cat }
    if w.owner ~= player then
        return
    end
    record_live_edge(board, v0, v1)
    if cat == 'HQ' and v0 then
        board.hq_vertex = v0
    elseif cat == 'TRENCH' and M.is_facing_enemy(w.facing, side) then
        board.kept_firing = board.kept_firing + 1
        local z = w.zone or 'front'
        local fl = w.flank or 'center'
        if board.kept_belts[z] ~= nil then
            board.kept_belts[z] = board.kept_belts[z] + 1
        end
        if board.kept_flanks[fl] ~= nil then
            board.kept_flanks[fl] = board.kept_flanks[fl] + 1
        end
        board.firing_list[#board.firing_list + 1] =
            { x = w.x, y = w.y, v0 = v0, v1 = v1, zone = z, flank = fl, kept = true }
    end
end

local function is_finite_num(n)
    return type(n) == 'number' and math.abs(n) < math.huge
end

local function normalize_nobuild_zones(zones)
    local out = {}
    if type(zones) ~= 'table' then
        return out
    end
    for i = 1, #zones do
        if #out >= 16 then
            break
        end
        local z = zones[i]
        if type(z) == 'table' then
            local x, y = tonumber(z.x), tonumber(z.y)
            local r = tonumber(z.radius or z.r)
            if is_finite_num(x) and is_finite_num(y) and is_finite_num(r) and r > 0 then
                out[#out + 1] = { x = x, y = y, r2 = r * r }
            end
        end
    end
    return out
end

local function in_nobuild_zone(zones, x, y)
    if type(zones) ~= 'table' or #zones == 0 then
        return false
    end
    for i = 1, #zones do
        local z = zones[i]
        local dx, dy = x - z.x, y - z.y
        if (dx * dx + dy * dy) <= z.r2 then
            return true
        end
    end
    return false
end

---Initialize pure transient board geometry from plain existing-work snapshots (no handles).
---@param existing table[]
---@param player any
---@param side string
---@param cfg V2TrenchSitingData
---@param nobuild_zones table[]?
---@return table
function M.init_board(existing, player, side, cfg, nobuild_zones)
    local board = {
        occupied_edges = {},
        occupied_points = {},
        nobuild_zones = normalize_nobuild_zones(nobuild_zones),
        live_vertices = {},
        uf = make_uf(),
        hq_vertex = nil,
        kept_firing = 0,
        kept_belts = { front = 0, support = 0, reserve = 0, hq = 0 },
        kept_flanks = { west = 0, center = 0, east = 0 },
        firing_list = {},
        built_arty = {},
        built_spurs = {},
    }
    for i = 1, #existing do
        register_existing_work(board, existing[i], player, side, cfg)
    end
    return board
end

---Record a confirmed built proposal onto the transient geometry board.
---@param board table
---@param prop table
---@param cfg V2TrenchSitingData
function M.board_record_built(board, prop, cfg)
    record_live_edge(board, prop.v0, prop.v1)
    local br = cfg.clearance[prop.cat] or cfg.clearance.OTHER
    board.occupied_points[#board.occupied_points + 1] = { x = prop.x, y = prop.y, r = br, cat = prop.cat }
    if prop.cat == 'TRENCH' then
        board.firing_list[#board.firing_list + 1] = {
            x = prop.x,
            y = prop.y,
            v0 = prop.v0,
            v1 = prop.v1,
            zone = prop.zone or 'front',
            flank = prop.flank or 'center',
            kept = false,
            is_diag = prop.is_diag == true,
        }
    elseif prop.cat == 'ARTY_HEAVY' or prop.cat == 'ARTY_LIGHT' then
        board.built_arty[#board.built_arty + 1] = { x = prop.x, y = prop.y }
    elseif prop.cat == 'SPUR' then
        board.built_spurs[#board.built_spurs + 1] = { x = prop.x, y = prop.y }
    end
end

---Partition a candidate list by category and attach deterministic Park-Miller jitter.
---@param candidates table[]
---@param seed integer
---@param jitter number
---@return table
function M.prepare_pool(candidates, seed, jitter)
    local rs = normalize_seed(seed)
    local pool = { TRENCH = {}, COMM = {}, ARTY = {}, SPUR = {}, WIRE = {}, BALLOON = {} }
    for i = 1, #candidates do
        local c = candidates[i]
        local list = pool[c.cat]
        if list then
            local copy = {}
            for k, v in pairs(c) do
                copy[k] = v
            end
            local r
            rs, r = step_rng(rs)
            copy._noise = (r - 0.5) * jitter
            list[#list + 1] = copy
        end
    end
    return pool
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

local function is_blocked(board, cand, min_clear)
    if cand.v0 and cand.v1 and board.occupied_edges[M.edge_key(cand.v0, cand.v1)] then
        return true
    end
    for i = 1, #board.occupied_points do
        local p = board.occupied_points[i]
        local req = effective_clear_radius(cand.cat, p.cat, math.min(min_clear, p.r))
        if dist(cand.x, cand.y, p.x, p.y) < req then
            return true
        end
    end
    return false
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

local function shares_vertex(a, b)
    return a.v0 == b.v0 or a.v0 == b.v1 or a.v1 == b.v0 or a.v1 == b.v1
end

local function firing_crowd_penalty(board, cfg, c)
    local crowd, diag_touch = 0, false
    local lim = cfg.crowd_dist
    for j = 1, #board.firing_list do
        local f = board.firing_list[j]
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

local function firing_conn_bonus(board, c)
    local v0_deg = c.v0 and board.live_vertices[c.v0] or 0
    local v1_deg = c.v1 and board.live_vertices[c.v1] or 0
    if v0_deg == 1 or v1_deg == 1 then
        return c.is_diag and 0.16 or 0.36
    end
    if v0_deg >= 2 or v1_deg >= 2 then
        return -0.25
    end
    return 0
end

local function score_firing_cand(sd, board, cfg, c)
    local total_target = math.max(1, sd.kept_firing + sd.targets.TRENCH)
    local total_now = math.max(1, sd.kept_firing + sd.by_cat.TRENCH)
    local z = c.zone or 'front'
    local fl = c.flank or 'center'
    local belt_need = ((sd.belt_shares[z] or 0.25) - (sd.belt_counts[z] or 0) / total_target) * 3.2
    local flank_need = (0.33 - (sd.flank_counts[fl] or 0) / total_now) * 0.95 + (sd.flank_bias[fl] or 0)
    local orient_val = c.is_diag and (-0.18 + sd.diag_bias) or 0.18
    local terrain_val = 0.55 * (c.elev or 0.5)
        + 0.48 * (c.road or 0)
        + 0.42 * (c.flag_score or 0)
        + 0.22 * (c.wood_edge or 0)
        + orient_val
    return belt_need
        + flank_need
        + terrain_val
        + firing_conn_bonus(board, c)
        - firing_crowd_penalty(board, cfg, c)
        + c._noise
end

local function touches_hq_component(board, c, v0_live, v1_live)
    if not board.hq_vertex then
        return false
    end
    local hq_r = board.uf.find(board.hq_vertex)
    return (v0_live and board.uf.find(c.v0) == hq_r) or (v1_live and board.uf.find(c.v1) == hq_r)
end

local function comm_link_score(board, c, v0_live, v1_live)
    if v0_live and v1_live then
        return board.uf.find(c.v0) ~= board.uf.find(c.v1) and 1.40 or 0.15
    end
    return 0.55 + 0.35 * (c.spine_val or 0)
end

local function score_comm_cand(board, c)
    local v0_live = c.v0 ~= nil and (board.live_vertices[c.v0] or 0) > 0
    local v1_live = c.v1 ~= nil and (board.live_vertices[c.v1] or 0) > 0
    if not (v0_live or v1_live) then
        return nil
    end
    local base = comm_link_score(board, c, v0_live, v1_live)
    local hq_b = touches_hq_component(board, c, v0_live, v1_live) and 0.25 or 0
    return base + hq_b + 0.20 * (c.flag_score or 0) + c._noise * 0.6
end

local function score_arty_cand(board, cfg, c)
    local min_d = min_dist_to_list(c.x, c.y, board.built_arty)
    if min_d < cfg.arty_spacing then
        return nil
    end
    return 0.60 * (c.rear_safety or 0.5) + 0.30 * (c.road or 0) + 0.25 * math.min(1.0, min_d / 6000) + c._noise
end

local function score_spur_cand(board, cfg, c)
    if c.anchor_v and (board.live_vertices[c.anchor_v] or 0) <= 0 then
        return nil
    end
    if min_dist_to_list(c.x, c.y, board.built_spurs) < cfg.spur_spacing then
        return nil
    end
    local z_bonus = c.zone == 'front' and 0.25 or (c.zone == 'support' and 0.20 or 0.05)
    return 0.55 * (c.road or 0) + 0.50 * (c.elev or 0.5) + 0.45 * (c.flag_score or 0) + z_bonus + c._noise
end

local function screens_any_firing(sd, board, cfg, c)
    local ahead_min = cfg.wire_ahead_min
    local d_min, d_max = cfg.wire_min_dist, cfg.wire_max_dist
    for j = 1, #board.firing_list do
        local f = board.firing_list[j]
        local d = dist(c.x, c.y, f.x, f.y)
        local ahead = (sd.side == 'NORTH') and (c.y < f.y - ahead_min) or (c.y > f.y + ahead_min)
        if ahead and d >= d_min and d <= d_max then
            return true
        end
    end
    return false
end

local function score_wire_cand(sd, board, cfg, c)
    if not screens_any_firing(sd, board, cfg, c) then
        return nil
    end
    local z_bonus = c.zone == 'front' and 0.35 or 0.15
    return 0.50 * (c.road or 0) + 0.45 * (c.flag_score or 0) + z_bonus + c._noise
end

local function score_balloon_cand(c)
    return 0.6 * (c.rear_safety or 0.5) + 0.3 * (c.elev or 0.5) + c._noise
end

local PHASE_SPEC = {
    TRENCH = { pool_key = 'TRENCH', clear_r = 1050, count_dd = true },
    COMM = { pool_key = 'COMM', clear_r = 450, count_dd = false },
    ARTY_HEAVY = { pool_key = 'ARTY', clear_r = 1200, count_dd = false },
    ARTY_LIGHT = { pool_key = 'ARTY', clear_r = 1200, count_dd = false },
    SPUR = { pool_key = 'SPUR', clear_r = 350, count_dd = false },
    BALLOON = { pool_key = 'BALLOON', clear_r = 1200, count_dd = false },
    WIRE = { pool_key = 'WIRE', clear_r = 550, count_dd = false },
}

local function score_for_phase(phase, sd, board, cfg, c)
    if phase == 'TRENCH' then
        return score_firing_cand(sd, board, cfg, c)
    end
    if phase == 'COMM' then
        return score_comm_cand(board, c)
    end
    if phase == 'ARTY_HEAVY' or phase == 'ARTY_LIGHT' then
        return score_arty_cand(board, cfg, c)
    end
    if phase == 'SPUR' then
        return score_spur_cand(board, cfg, c)
    end
    if phase == 'BALLOON' then
        return score_balloon_cand(c)
    end
    if phase == 'WIRE' then
        return score_wire_cand(sd, board, cfg, c)
    end
    return nil
end

local function compact_candidate(best, phase)
    return {
        id = best.id,
        cat = phase,
        object_type = best.object_type,
        mortar_type = best.mortar_type,
        x = best.x,
        y = best.y,
        facing = best.facing,
        zone = best.zone or 'front',
        flank = best.flank or 'center',
        v0 = best.v0,
        v1 = best.v1,
        is_diag = best.is_diag == true,
    }
end

---Select the single highest-scoring unblocked candidate for `slot_data.phase` (pure).
---@param slot_data table
---@param board table
---@param pool table
---@param cfg V2TrenchSitingData
---@return table?, integer
function M.select_next_candidate(slot_data, board, pool, cfg)
    local spec = PHASE_SPEC[slot_data.phase]
    if not spec then
        return nil, 0
    end
    local list = pool[spec.pool_key] or {}
    local best, best_score, dd = nil, -1e9, 0
    for i = 1, #list do
        local c = list[i]
        if not c._used then
            if in_nobuild_zone(board.nobuild_zones, c.x, c.y) then
                c._used = true
            elseif is_blocked(board, c, spec.clear_r) then
                c._used = true
                if spec.count_dd then
                    dd = dd + 1
                end
            else
                local sc = score_for_phase(slot_data.phase, slot_data, board, cfg, c)
                if sc and sc > best_score then
                    best, best_score = c, sc
                end
            end
        end
    end
    if not best then
        return nil, dd
    end
    best._used = true
    return compact_candidate(best, slot_data.phase), dd
end

local function next_active_phase(state, start_after)
    local order = state.offensive and OFF_PHASES or DEF_PHASES
    local seen = start_after == nil
    for i = 1, #order do
        local ph = order[i]
        if ph == 'DONE' then
            return 'DONE'
        end
        if seen then
            local target = state.targets[ph] or 0
            local built = state.by_cat[ph] or 0
            local blocked_fog = ph == 'BALLOON' and state.foggy == true
            if target > built and not blocked_fog then
                return ph
            end
        elseif ph == start_after then
            seen = true
        end
    end
    return 'DONE'
end

local function init_counters(keys, src)
    local out = {}
    for i = 1, #keys do
        local k = keys[i]
        local v = type(src) == 'table' and tonumber(src[k]) or 0
        out[k] = math.max(0, math.floor(v or 0))
    end
    return out
end

local function step_start(p, cfg)
    local doc = M.compute_doctrine({
        supply = p.supply,
        front_age = p.front_age,
        year = p.year,
        offensive = p.offensive,
        displaced = p.displaced,
        kept_firing = p.kept_firing,
        persona_id = p.persona_id,
    }, cfg)
    local rs = normalize_seed(p.seed)
    local rw, rc, re, rd
    rs, rw = step_rng(rs)
    rs, rc = step_rng(rs)
    rs, re = step_rng(rs)
    rs, rd = step_rng(rs)
    local ftypes = M.resolve_faction_types(cfg, p.faction, p)
    local st = {
        side = p.side == 'SOUTH' and 'SOUTH' or 'NORTH',
        rng_state = rs,
        offensive = doc.offensive,
        foggy = p.foggy == true,
        mortars_ok = p.mortars_ok == true,
        heavy_arty_type = ftypes.heavy_arty,
        light_arty_type = ftypes.light_arty,
        mortar_type = ftypes.mortar,
        balloon_type = ftypes.balloon,
        start_supply = doc.supply,
        prebattle_budget = doc.prebattle_budget,
        remaining_budget = doc.prebattle_budget,
        spent = 0,
        kept_firing = math.max(0, math.floor(tonumber(p.kept_firing) or 0)),
        attempted_calls = 0,
        refused_calls = 0,
        double_dig_prevented = 0,
        targets = {
            TRENCH = doc.new_firing_target,
            COMM = doc.new_comm_target,
            ARTY_HEAVY = doc.heavy_arty_target,
            ARTY_LIGHT = doc.light_arty_target,
            SPUR = doc.spur_target,
            BALLOON = doc.balloon_target,
            WIRE = doc.wire_target,
        },
        belt_shares = doc.belt_shares,
        mortar_share = doc.mortar_share,
        jitter = doc.jitter,
        flank_bias = { west = (rw - 0.5) * 0.28, center = (rc - 0.5) * 0.20, east = (re - 0.5) * 0.28 },
        diag_bias = (rd - 0.5) * 0.14,
        belt_counts = init_counters(ZONE_KEYS, p.kept_belts),
        flank_counts = init_counters(FLANK_KEYS, p.kept_flanks),
        by_cat = init_counters(CAT_KEYS, nil),
        by_zone = init_counters(ZONE_KEYS, nil),
        proposal = nil,
        phase = 'DONE',
    }
    st.phase = next_active_phase(st, nil)
    return st
end

local function resolve_proposal_type(state, cand, mortar_voter_ok)
    local ph = state.phase
    if ph == 'ARTY_HEAVY' then
        return state.heavy_arty_type, false
    end
    if ph == 'ARTY_LIGHT' then
        return state.light_arty_type, false
    end
    if ph == 'BALLOON' then
        return state.balloon_type, false
    end
    if ph == 'SPUR' and state.mortars_ok and mortar_voter_ok ~= false then
        local mtype = M.with_rotation_suffix(cand.mortar_type or state.mortar_type, cand.object_type)
        if type(mtype) == 'string' and mtype ~= '' then
            if cand.zone ~= 'front' then
                return mtype, true
            end
            local next_rs, roll = step_rng(state.rng_state)
            state.rng_state = next_rs
            if roll < state.mortar_share then
                return mtype, true
            end
        end
    end
    return cand.object_type, false
end

local function resolve_price(cfg, ph, obj_type, used_mortar, p)
    local raw = used_mortar and p.mortar_price or p.price
    if type(raw) == 'number' then
        return math.max(0, math.floor(raw))
    end
    return M.default_price(cfg, obj_type, ph)
end

local function build_proposal(ph, cand, obj_type, price)
    return {
        id = tostring(cand.id or ''),
        cat = ph,
        object_type = obj_type,
        x = cand.x,
        y = cand.y,
        facing = cand.facing,
        zone = cand.zone or 'front',
        flank = cand.flank or 'center',
        v0 = cand.v0,
        v1 = cand.v1,
        is_diag = cand.is_diag == true,
        add_pop = ph == 'ARTY_HEAVY' or ph == 'ARTY_LIGHT',
        price = price,
    }
end

local function step_propose(state, p, cfg)
    if state.phase == 'DONE' or state.proposal ~= nil then
        return state
    end
    local dd = math.max(0, math.floor(tonumber(p.double_dig_skipped) or 0))
    state.double_dig_prevented = state.double_dig_prevented + dd
    local ph = state.phase
    if (state.by_cat[ph] or 0) >= (state.targets[ph] or 0) or type(p.candidate) ~= 'table' then
        state.phase = next_active_phase(state, ph)
        return state
    end
    local obj_type, used_mortar = resolve_proposal_type(state, p.candidate, p.mortar_voter_ok)
    local price = resolve_price(cfg, ph, obj_type, used_mortar, p)
    local live_supply = math.max(0, math.floor(tonumber(p.live_supply) or 0))
    if price > state.remaining_budget or price > live_supply then
        state.phase = next_active_phase(state, ph)
        return state
    end
    local allowed = used_mortar and (p.mortar_voter_ok ~= false) or (p.voter_ok ~= false)
    if allowed then
        state.proposal = build_proposal(ph, p.candidate, obj_type, price)
    end
    return state
end

local function inc_map(tbl, key)
    if key ~= nil and tbl[key] ~= nil then
        tbl[key] = tbl[key] + 1
    end
end

local function record_accepted_prop(state, prop, actual_cost)
    local cost = prop.price
    if type(actual_cost) == 'number' and actual_cost >= 0 then
        cost = math.floor(actual_cost)
    end
    state.remaining_budget = math.max(0, state.remaining_budget - cost)
    state.spent = state.spent + cost
    state.by_cat[prop.cat] = (state.by_cat[prop.cat] or 0) + 1
    if prop.cat == 'TRENCH' then
        inc_map(state.belt_counts, prop.zone)
        inc_map(state.flank_counts, prop.flank)
        inc_map(state.by_zone, prop.zone)
    end
    if state.by_cat[prop.cat] >= (state.targets[prop.cat] or 0) then
        state.phase = next_active_phase(state, prop.cat)
    end
end

local function step_result(state, p)
    local prop = state.proposal
    if type(prop) ~= 'table' then
        return state
    end
    state.proposal = nil
    state.attempted_calls = state.attempted_calls + 1
    if p.accepted == true then
        record_accepted_prop(state, prop, p.actual_cost)
    else
        state.refused_calls = state.refused_calls + 1
    end
    return state
end

local function valid_count_map(tbl, keys, util)
    if type(tbl) ~= 'table' then
        return false
    end
    for i = 1, #keys do
        if not util.integer(tbl[keys[i]], 0, 100000) then
            return false
        end
    end
    return true
end

local function valid_proposal(prop, util)
    if prop == nil then
        return true
    end
    if type(prop) ~= 'table' or type(prop.id) ~= 'string' then
        return false
    end
    if VALID_PHASES[prop.cat] ~= true or prop.cat == 'DONE' then
        return false
    end
    if type(prop.object_type) ~= 'string' or prop.object_type == '' then
        return false
    end
    return type(prop.x) == 'number'
        and type(prop.y) == 'number'
        and type(prop.facing) == 'number'
        and type(prop.add_pop) == 'boolean'
        and util.integer(prop.price, 0, 100000)
end

local function valid_scalars(state, util)
    if state.side ~= 'NORTH' and state.side ~= 'SOUTH' then
        return false
    end
    if VALID_PHASES[state.phase] ~= true or not util.integer(state.rng_state, 1, 2147483646) then
        return false
    end
    local caps = {
        { 'start_supply', 1000000 },
        { 'prebattle_budget', 1000000 },
        { 'remaining_budget', 1000000 },
        { 'spent', 1000000 },
        { 'kept_firing', 1000 },
        { 'attempted_calls', 10000 },
        { 'refused_calls', 10000 },
        { 'double_dig_prevented', 10000 },
    }
    for i = 1, #caps do
        if not util.integer(state[caps[i][1]], 0, caps[i][2]) then
            return false
        end
    end
    return true
end

local function valid_tables(state, util)
    return valid_count_map(state.targets, CAT_KEYS, util)
        and valid_count_map(state.by_cat, CAT_KEYS, util)
        and valid_count_map(state.by_zone, ZONE_KEYS, util)
        and valid_count_map(state.belt_counts, ZONE_KEYS, util)
        and valid_count_map(state.flank_counts, FLANK_KEYS, util)
        and type(state.belt_shares) == 'table'
        and type(state.flank_bias) == 'table'
end

---Validate persisted plain `trench_siting` slot state (`V2/Core` + `V2/Store` contract).
---@param state table
---@param cfg V2TrenchSitingData
---@param round integer
---@param util V2Util
---@return boolean
function M.valid(state, cfg, round, util)
    if type(state) ~= 'table' or type(cfg) ~= 'table' or not util.integer(round, 0, 500) then
        return false
    end
    if next(state) == nil then
        return true
    end
    return valid_scalars(state, util) and valid_tables(state, util) and valid_proposal(state.proposal, util)
end

---Pure `V2/Core` reducer for Stage 5 Design-C trench siting (zero engine calls, zero intents).
---@param state table
---@param event table
---@param cfg V2TrenchSitingData
---@return table, table
function M.step(state, event, cfg)
    local p = type(event) == 'table' and type(event.payload) == 'table' and event.payload or {}
    if event.kind == 'siting_start' then
        return step_start(p, cfg), {}
    end
    if next(state) == nil then
        return state, {}
    end
    if event.kind == 'siting_propose' then
        return step_propose(state, p, cfg), {}
    end
    if event.kind == 'siting_result' then
        return step_result(state, p), {}
    end
    return state, {}
end

return M
