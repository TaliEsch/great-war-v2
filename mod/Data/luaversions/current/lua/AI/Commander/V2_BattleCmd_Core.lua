-- Shared Core for the unified Battle Commander (`new-battle-commander` OpenSpec).
-- Pure `stds.v2` Lua: SeedRng, Fog-strict IntelStore, FieldMap (trench BFS, XML fire arcs,
-- smoke ray blocking), Single-Owner UnitRegistry, CapabilityProfile, FireSupportDesk,
-- ReinforcementDesk, and one-line DecisionLog. Reuses `V2_AI_UnitTraits` for unit roles.

local M = {}

local DEG_PER_RAD = 180.0 / 3.141592653589793
local PI = 3.141592653589793
local LN2 = 0.6931471805599453
local MAX_LOG_LEN = 220

-- Pure Lua atan2(y, x) because `stds.v2` exposes only basic math.* functions.
local function atan_approx(z)
    local a = math.abs(z)
    local inv = false
    if a > 1.0 then
        a = 1.0 / a
        inv = true
    end
    local a2 = a * a
    local r = a * (0.9998660 + a2 * (-0.3302995 + a2 * (0.1801410 + a2 * (-0.0851330 + a2 * 0.0208351))))
    if inv then
        r = (PI * 0.5) - r
    end
    return z < 0 and -r or r
end

local function atan2_deg(dy, dx)
    local rad
    if dx > 0 then
        rad = atan_approx(dy / dx)
    elseif dx < 0 then
        rad = atan_approx(dy / dx) + (dy >= 0 and PI or -PI)
    elseif dy > 0 then
        rad = PI * 0.5
    elseif dy < 0 then
        rad = -PI * 0.5
    else
        return 0.0
    end
    local deg = math.fmod(rad * DEG_PER_RAD, 360.0)
    return deg < 0 and (deg + 360.0) or deg
end

local function angle_diff_deg(a, b)
    local d = math.fmod(a - b + 540.0, 360.0) - 180.0
    return math.abs(d)
end

-- Shared pure-Lua geometry, tech, and weather helpers (single source across all Commander modules).
function M.sq_dist(ax, ay, bx, by)
    local dx = (bx or 0.0) - (ax or 0.0)
    local dy = (by or 0.0) - (ay or 0.0)
    return dx * dx + dy * dy
end

function M.dist(ax, ay, bx, by)
    return math.sqrt(M.sq_dist(ax, ay, bx, by))
end

M.atan2_deg = atan2_deg
M.angle_diff_deg = angle_diff_deg

-- Bhaskara I sine approximation on [0, 180] deg (<0.0016 error) using stds.v2 math only.
function M.sin_deg(deg)
    local d = math.fmod(tonumber(deg) or 0.0, 360.0)
    if d < 0.0 then
        d = d + 360.0
    end
    local sign = 1.0
    if d >= 180.0 then
        d = d - 180.0
        sign = -1.0
    end
    local p = d * (180.0 - d)
    return sign * (4.0 * p) / (40500.0 - p)
end

function M.cos_deg(deg)
    return M.sin_deg((tonumber(deg) or 0.0) + 90.0)
end

-- Clockwise azimuth from +Y axis (matches rolling barrage facing convention).
function M.rolling_facing_deg(dx, dy)
    if math.abs(dx or 0.0) < 1e-9 and math.abs(dy or 0.0) < 1e-9 then
        return 0.0
    end
    return math.fmod(90.0 - atan2_deg(dy or 0.0, dx or 0.0) + 360.0, 360.0)
end

function M.has_tech(techs, key)
    return key == nil or (type(techs) == 'table' and techs[key] == true)
end

function M.weather_locked(weather, lockouts)
    if type(lockouts) ~= 'table' or weather == nil then
        return false
    end
    if type(weather) == 'string' then
        return lockouts[weather] == true
    end
    if type(weather) ~= 'table' then
        return false
    end
    for k in pairs(lockouts) do
        if weather[k] == true then
            return true
        end
    end
    return false
end

-- Fast pure-Lua exp(-x) for x >= 0 (Padé/Taylor accurate to <0.5% for contact decay).
local function exp_neg(x)
    if x <= 0 then
        return 1.0
    end
    if x >= 20.0 then
        return 0.0
    end
    local n = math.floor(x / LN2)
    local r = x - n * LN2
    local term = 1.0 - r * (1.0 - r * (0.5 - r * (0.1666667 - r * 0.0416667)))
    local pow2 = 1.0
    for _ = 1, n do
        pow2 = pow2 * 0.5
    end
    return math.max(0.0, term * pow2)
end

-- ==========================================================================
-- 1. SeedRng (non-predictable yet 100% repeatable choice among near-equal plans)
-- ==========================================================================

function M.new_rng(seed)
    local raw = math.floor(math.abs(tonumber(seed) or 1917))
    local s = math.fmod(raw * 48271 + 1013904223, 2147483647)
    if s <= 0 then
        s = 1917
    end
    local rng = { state = s }
    M.rng_next(rng)
    return rng
end

function M.restore_rng(saved_state)
    local raw = math.floor(math.abs(tonumber(saved_state) or 1917))
    local s = math.fmod(raw, 2147483647)
    if s <= 0 then
        s = 1917
    end
    return { state = s }
end

function M.rng_next(rng)
    local s = math.fmod(rng.state * 48271, 2147483647)
    if s <= 0 then
        s = 1
    end
    rng.state = s
    return s / 2147483647.0
end

function M.pick_near_best(rng, candidates, band)
    if type(candidates) ~= 'table' or #candidates == 0 then
        return nil
    end
    local best = candidates[1].score or 0
    for i = 2, #candidates do
        if (candidates[i].score or 0) > best then
            best = candidates[i].score or 0
        end
    end
    local tol = math.abs(best) * (tonumber(band) or 0.10)
    local pool = {}
    for i = 1, #candidates do
        if (candidates[i].score or 0) >= (best - tol - 1e-6) then
            pool[#pool + 1] = candidates[i]
        end
    end
    if #pool <= 1 then
        return pool[1]
    end
    local idx = math.floor(M.rng_next(rng) * #pool) + 1
    if idx > #pool then
        idx = #pool
    end
    return pool[idx]
end

-- ==========================================================================
-- 2. Fog-Strict IntelStore (sees only legal contacts, decays when lost)
-- ==========================================================================

function M.new_intel(data)
    return {
        data = data,
        contacts = {},
        last_enemy_seen_t = 0.0,
    }
end

function M.query_vision(vision_fn, observer_id, target_id, x, y)
    if type(vision_fn) ~= 'function' then
        return false, false, false
    end
    local ok, vis, by_balloon, in_brush = pcall(vision_fn, observer_id, target_id, x, y)
    if not ok then
        return false, false, false
    end
    return vis == true, by_balloon == true, in_brush == true
end

local function build_intel_contact(e, now_s, by_balloon, in_brush)
    local kind = e.kind or 'company'
    return {
        id = e.id,
        x = e.x,
        y = e.y,
        last_seen_t = now_s,
        kind = kind,
        is_static = e.is_static == true,
        is_mg = e.is_mg == true or kind == 'mg',
        is_tank = e.is_tank == true or kind == 'tank',
        is_stormtrooper = e.is_stormtrooper == true,
        is_artillery = e.is_artillery == true or kind == 'artillery' or kind == 'gun',
        is_balloon = e.is_balloon == true or kind == 'balloon',
        is_concrete = e.is_concrete == true,
        trenched = e.trenched == true or e.in_trench == true,
        trench_tier = tonumber(e.trench_tier),
        suppressed = e.suppressed == true,
        raised = e.raised,
        hp = tonumber(e.hp),
        firing = e.firing == true,
        under_barrage = e.under_barrage == true,
        strength = tonumber(e.strength) or 1.0,
        by_balloon = by_balloon,
        in_brush = in_brush,
        confidence = 1.0,
    }
end

function M.intel_update(intel, now_s, observer_id, raw_enemies, vision_fn)
    local d = intel.data
    local seen_now = {}
    for i = 1, #raw_enemies do
        local e = raw_enemies[i]
        if e.valid ~= false then
            local vis, by_balloon, in_brush = M.query_vision(vision_fn, observer_id, e.id, e.x, e.y)
            if vis then
                seen_now[e.id] = true
                intel.last_enemy_seen_t = now_s
                intel.contacts[e.id] = build_intel_contact(e, now_s, by_balloon, in_brush)
            end
        end
    end
    for id, c in pairs(intel.contacts) do
        if not seen_now[id] then
            local spot_vis = M.query_vision(vision_fn, observer_id, nil, c.x, c.y)
            if spot_vis then
                intel.contacts[id] = nil
            else
                local dt = math.max(0.0, now_s - (c.last_seen_t or now_s))
                local hl = c.is_static and d.INTEL_HALF_LIFE_STATIC_S or d.INTEL_HALF_LIFE_MOBILE_S
                c.confidence = exp_neg((dt * LN2) / math.max(1.0, hl))
                if c.confidence < 0.05 then
                    intel.contacts[id] = nil
                end
            end
        end
    end
end

function M.intel_targetable(intel, contact_id)
    local c = intel.contacts[contact_id]
    if not c then
        return false
    end
    return (c.confidence or 0) >= (intel.data.INTEL_MIN_TARGET_CONF or 0.20)
end

function M.intel_accounted_ratio(intel, expected_companies)
    local exp = math.max(1, tonumber(expected_companies) or 1)
    local seen = 0
    for _, c in pairs(intel.contacts) do
        if not c.is_static and (c.confidence or 0) >= (intel.data.INTEL_MIN_TARGET_CONF or 0.20) then
            seen = seen + 1
        end
    end
    return math.min(1.0, seen / exp)
end

-- ==========================================================================
-- 3. FieldMap (trench graph BFS, XML fire arcs, smoke ray blocking)
-- ==========================================================================

function M.new_field_map(data)
    return {
        data = data,
        trenches = {},
        adj = {},
        sectors = {},
        smoke = {},
    }
end

function M.field_add_trench(fmap, id, x, y, facing, tier, is_comm)
    fmap.trenches[id] = {
        id = id,
        x = x,
        y = y,
        facing = math.fmod((tonumber(facing) or 0) + 360.0, 360.0),
        tier = tier or 1,
        is_comm = is_comm == true,
    }
    if not fmap.adj[id] then
        fmap.adj[id] = {}
    end
end

function M.field_connect(fmap, a, b)
    if not fmap.adj[a] then
        fmap.adj[a] = {}
    end
    if not fmap.adj[b] then
        fmap.adj[b] = {}
    end
    fmap.adj[a][b] = true
    fmap.adj[b][a] = true
end

function M.field_mark_destroyed(fmap, id)
    local tr = fmap.trenches[id]
    if tr then
        tr.destroyed = true
    end
    if fmap.adj[id] then
        for nbr in pairs(fmap.adj[id]) do
            if fmap.adj[nbr] then
                fmap.adj[nbr][id] = nil
            end
        end
        fmap.adj[id] = nil
    end
end

function M.field_bfs_path(fmap, start_id, goal_id)
    if start_id == goal_id then
        return { start_id }, 0.0
    end
    if not fmap.adj[start_id] or not fmap.adj[goal_id] then
        return nil, nil
    end
    local queue = { start_id }
    local head = 1
    local prev = { [start_id] = 0 }
    while head <= #queue do
        local cur = queue[head]
        head = head + 1
        if cur == goal_id then
            break
        end
        for nxt in pairs(fmap.adj[cur]) do
            if prev[nxt] == nil then
                prev[nxt] = cur
                queue[#queue + 1] = nxt
            end
        end
    end
    if prev[goal_id] == nil then
        return nil, nil
    end
    local rev = {}
    local node = goal_id
    while node ~= 0 do
        rev[#rev + 1] = node
        node = prev[node]
    end
    local path = {}
    local dist = 0.0
    for i = #rev, 1, -1 do
        path[#path + 1] = rev[i]
        if #path > 1 then
            local ta = fmap.trenches[path[#path - 1]]
            local tb = fmap.trenches[path[#path]]
            if ta and tb then
                dist = dist + math.sqrt((tb.x - ta.x) ^ 2 + (tb.y - ta.y) ^ 2)
            end
        end
    end
    return path, dist
end

function M.build_sector(data, id, kind, x, y, facing, tier)
    local f = math.fmod((tonumber(facing) or 0) + 360.0, 360.0)
    if kind == 'trench' then
        local t = data.TRENCH_TIERS[tier or 1] or data.TRENCH_TIERS[1]
        return {
            id = id,
            kind = 'trench',
            x = x,
            y = y,
            bearing = f,
            half_arc_deg = t.half_arc_deg,
            min_range_u = 0,
            range_u = t.range_u,
        }
    end
    local w = data.WEAPON_ARCS[kind]
    if not w then
        return nil
    end
    local bearing = w.flip_facing and math.fmod(f + 180.0, 360.0) or f
    return {
        id = id,
        kind = kind,
        x = x,
        y = y,
        bearing = bearing,
        half_arc_deg = w.half_arc_deg,
        min_range_u = w.min_range_u,
        range_u = w.range_u,
    }
end

function M.sector_covers_point(sector, tx, ty)
    local dx = tx - sector.x
    local dy = ty - sector.y
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist < (sector.min_range_u or 0) - 1e-6 or dist > sector.range_u + 1e-6 then
        return false
    end
    if sector.half_arc_deg >= 180 or dist <= 1.0 then
        return true
    end
    return angle_diff_deg(atan2_deg(dy, dx), sector.bearing) <= sector.half_arc_deg + 1e-6
end

function M.distinct_angles_cover(sectors, tx, ty, min_sep_deg)
    local sep_req = tonumber(min_sep_deg) or 20.0
    local hits = {}
    for i = 1, #sectors do
        if M.sector_covers_point(sectors[i], tx, ty) then
            hits[#hits + 1] = sectors[i]
        end
    end
    for i = 1, #hits do
        local b1 = atan2_deg(ty - hits[i].y, tx - hits[i].x)
        for j = i + 1, #hits do
            if hits[i].id ~= hits[j].id then
                local b2 = atan2_deg(ty - hits[j].y, tx - hits[j].x)
                if angle_diff_deg(b1, b2) >= sep_req then
                    return true
                end
            end
        end
    end
    return false
end

local function dist_pt_seg_sq(px, py, ax, ay, bx, by)
    local dx = bx - ax
    local dy = by - ay
    local denom = dx * dx + dy * dy
    if denom <= 1e-6 then
        return (px - ax) ^ 2 + (py - ay) ^ 2
    end
    local t = ((px - ax) * dx + (py - ay) * dy) / denom
    t = math.max(0.0, math.min(1.0, t))
    local cx = ax + t * dx
    local cy = ay + t * dy
    return (px - cx) ^ 2 + (py - cy) ^ 2
end

function M.smoke_blocks_ray(smoke_list, now_s, x0, y0, x1, y1, margin_s)
    local margin = tonumber(margin_s) or 0.0
    for i = 1, #(smoke_list or {}) do
        local z = smoke_list[i]
        local exp_t = z.expires_t or z.expires_at or 0
        if (exp_t - margin) > now_s and (z.start_t or 0) <= now_s then
            if dist_pt_seg_sq(z.x, z.y, x0, y0, x1, y1) <= (z.radius * z.radius) then
                return true
            end
        end
    end
    return false
end

-- ==========================================================================
-- 4. Single-Owner UnitRegistry (zero tug-of-war across layers)
-- ==========================================================================

function M.new_registry(data)
    return {
        data = data,
        owners = {},
        transfers = {},
    }
end

function M.reg_owner(reg, unit_id)
    return reg.owners[unit_id]
end

function M.reg_can_issue(reg, unit_id, group_id)
    local rec = reg.owners[unit_id]
    return rec ~= nil and rec.group_id == group_id
end

function M.reg_set_target(reg, unit_id, target_id)
    local rec = reg.owners[unit_id]
    if rec ~= nil then
        rec.target_id = target_id
    end
end

function M.reg_release(reg, unit_id)
    if reg ~= nil and type(reg.owners) == 'table' and unit_id ~= nil then
        reg.owners[unit_id] = nil
    end
end

local function is_transfer_locked(cur, group_id, target_id, t, emergency)
    if not cur or emergency or t >= (cur.lock_until_t or 0) then
        return false
    end
    local target_changed = target_id ~= nil and cur.target_id ~= nil and cur.target_id ~= target_id
    return cur.group_id ~= group_id or target_changed
end

function M.reg_transfer(reg, unit_id, sector_id, group_id, role, now_s, reason, emergency, target_id)
    local cur = reg.owners[unit_id]
    local t = tonumber(now_s) or 0
    if is_transfer_locked(cur, group_id, target_id, t, emergency) then
        return false, 'locked'
    end
    local lock_s = reg.data.OWNER_LOCK_S or 8.0
    reg.owners[unit_id] = {
        sector_id = sector_id,
        group_id = group_id,
        role = role,
        since_t = t,
        target_id = target_id,
        lock_until_t = t + lock_s,
        reason = tostring(reason or 'assigned'),
    }
    local max_n = reg.data.MAX_LOG_HISTORY or 200
    if #reg.transfers >= max_n then
        table.remove(reg.transfers, 1)
    end
    reg.transfers[#reg.transfers + 1] = {
        t = t,
        unit_id = unit_id,
        from_group = cur and cur.group_id or nil,
        to_group = group_id,
        sector_id = sector_id,
        role = role,
        reason = tostring(reason or 'assigned'),
    }
    return true, nil
end

function M.reg_prune_dead(reg, live_set)
    for uid in pairs(reg.owners) do
        if not live_set[uid] then
            reg.owners[uid] = nil
        end
    end
end

-- ==========================================================================
-- 5. CapabilityProfile (data-driven EARLY/MIDDLE/LATE/UNEVEN + difficulty)
-- ==========================================================================

local function tech_tier_score(tech_set, tkeys)
    local score = 0
    if tech_set[tkeys.trench_l3] then
        score = score + 2
    elseif tech_set[tkeys.trench_l2] then
        score = score + 1
    end
    if tech_set[tkeys.mortar] then
        score = score + 1
    end
    if tech_set[tkeys.smoke] then
        score = score + 1
    end
    if tech_set[tkeys.tank_1] then
        score = score + 1
    end
    if tech_set[tkeys.concrete_mg] or tech_set[tkeys.razorwire] then
        score = score + 1
    end
    return score
end

local function compute_uneven_bias(own, foe, tk)
    if foe == nil then
        return 'even'
    end
    local delta = tech_tier_score(own, tk) - tech_tier_score(foe, tk)
    if delta >= 2 then
        return 'ahead'
    end
    if delta <= -2 then
        return 'behind'
    end
    return 'even'
end

local function extract_tech_flags(own, tk)
    return {
        wire = own[tk.wire] == true,
        razorwire = own[tk.razorwire] == true,
        mortar = own[tk.mortar] == true,
        concrete_mg = own[tk.concrete_mg] == true,
        concrete_mortar = own[tk.concrete_mortar] == true,
        sniper = own[tk.sniper] == true,
        smoke = own[tk.smoke] == true,
        rolling_barrage = own[tk.rolling_barrage] == true,
        gas = own[tk.gas] == true,
        airburst = own[tk.airburst] == true,
        siege_arty = own[tk.siege_arty] == true,
        ammo_dump = own[tk.ammo_dump] == true,
        bunker = own[tk.bunker] == true,
        aa_spur = own[tk.air_aa_spur] == true,
        air_harass = own[tk.air_harass] == true,
        air = own[tk.air_1] == true or own[tk.air_2] == true,
        tanks = own[tk.tank_1] == true,
    }
end

function M.build_capability_profile(data, own_techs, observed_enemy_techs, difficulty_name)
    local tk = data.TECHS
    local own = type(own_techs) == 'table' and own_techs or {}
    local foe = type(observed_enemy_techs) == 'table' and observed_enemy_techs or nil
    local trench_tier = own[tk.trench_l3] and 3 or (own[tk.trench_l2] and 2 or 1)
    local level = trench_tier == 3 and 'late' or (trench_tier == 2 and 'middle' or 'early')
    local bias = compute_uneven_bias(own, foe, tk)
    local profile = extract_tech_flags(own, tk)
    profile.level = level
    profile.trench_tier = trench_tier
    profile.uneven_bias = bias
    profile.weights = data.POSTURE_WEIGHTS[bias]
    profile.cadence_mult = data.DIFFICULTY_CADENCE[difficulty_name or 'Normal'] or 1.0
    return profile
end

-- ==========================================================================
-- 6. FireSupportDesk & ReinforcementDesk (single desk per side)
-- ==========================================================================

function M.new_fire_desk(data)
    return {
        data = data,
        requests = {},
    }
end

function M.fire_clear(desk)
    desk.requests = {}
end

function M.fire_request(desk, req)
    local prio = req.priority or desk.data.FIRE_PRIORITY[req.kind] or 10
    local copy = {}
    for k, v in pairs(req) do
        copy[k] = v
    end
    copy.priority = prio
    copy.is_air = req.is_air == true
    copy.reason = tostring(req.reason or req.kind)
    desk.requests[#desk.requests + 1] = copy
end

-- Shared switch contract (Battle 22417): absent data/FEATURES or nil key = enabled;
-- explicit false disables ONLY that feature.
function M.feature_enabled(data, key, overrides)
    if key == nil then
        return true
    end
    if type(overrides) == 'table' and overrides[key] ~= nil then
        return overrides[key] ~= false
    end
    local feats = type(data) == 'table' and data.FEATURES or nil
    if type(feats) == 'table' and feats[key] ~= nil then
        return feats[key] ~= false
    end
    return true
end

-- Stable per-side switch metadata for comparison runs (Prep 22386, outside action streams).
function M.describe_features(data, overrides)
    local seen, names = {}, {}
    local feats = type(data) == 'table' and type(data.FEATURES) == 'table' and data.FEATURES or {}
    local ov = type(overrides) == 'table' and overrides or {}
    for k in pairs(feats) do
        seen[k] = true
    end
    for k in pairs(ov) do
        seen[k] = true
    end
    for k in pairs(seen) do
        names[#names + 1] = tostring(k)
    end
    table.sort(names)
    local defaults, effective = {}, {}
    for i = 1, #names do
        local k = names[i]
        defaults[k] = feats[k] ~= false
        effective[k] = M.feature_enabled(data, k, ov)
    end
    return {
        names = names,
        defaults = defaults,
        effective = effective,
    }
end

local HE_FF_KINDS = {
    barrage_lift = true,
    pin_target = true,
    anti_clump = true,
    counter_mg = true,
    wire_breach = true,
    seal_lost_flag = true,
    anti_tank = true,
    counter_battery = true,
}

local function has_friendly_in_radius(friendlies, x, y, radius)
    local r2 = radius * radius
    for i = 1, #friendlies do
        local f = friendlies[i]
        if f.valid ~= false and ((f.x - x) ^ 2 + (f.y - y) ^ 2) <= r2 then
            return true
        end
    end
    return false
end

local function request_is_safe(desk, r, friendlies, ctx_opts)
    local opts = type(ctx_opts) == 'table' and ctx_opts or {}
    if r.is_air and M.weather_locked(opts.weather, desk.data.AIR_LOCKOUT_WEATHERS) then
        return false
    end
    if r.kind == 'gas_cluster' then
        if opts.supply ~= nil and opts.supply < desk.data.GAS_MIN_SUPPLY then
            return false
        end
        return not has_friendly_in_radius(friendlies or {}, r.x, r.y, desk.data.GAS_FRIENDLY_SAFE_RADIUS_U)
    end
    if HE_FF_KINDS[r.kind] then
        return not has_friendly_in_radius(friendlies or {}, r.x, r.y, desk.data.HE_FRIENDLY_SAFE_RADIUS_U)
    end
    return true
end

function M.fire_pop_best(desk, friendlies, ctx_opts)
    table.sort(desk.requests, function(a, b)
        return a.priority > b.priority
    end)
    for i = 1, #desk.requests do
        local r = desk.requests[i]
        if request_is_safe(desk, r, friendlies, ctx_opts) then
            table.remove(desk.requests, i)
            return r
        end
    end
    return nil
end

local function count_cluster_neighbors(contacts, idx, r2, open_only)
    local c = contacts[idx]
    local n = 0
    for j = 1, #contacts do
        local o = contacts[j]
        if o and not o.is_tank and not o.is_static and (not open_only or not o.trenched) then
            local dx, dy = o.x - c.x, o.y - c.y
            if (dx * dx + dy * dy) <= r2 then
                n = n + 1
            end
        end
    end
    return n
end

local function pick_best_cluster(contacts, radius_u, min_n, open_only, friendlies, safe_r)
    local r2 = radius_u * radius_u
    local safe_best, safe_n = nil, min_n - 1
    for i = 1, #(contacts or {}) do
        local c = contacts[i]
        if c and not c.is_tank and not c.is_static and (not open_only or not c.trenched) then
            local n = count_cluster_neighbors(contacts, i, r2, open_only)
            if n > safe_n and not has_friendly_in_radius(friendlies or {}, c.x, c.y, safe_r) then
                safe_best, safe_n = c, n
            end
        end
    end
    return safe_best, safe_n
end

-- Shared FF-safe fire-support cluster producer for Attack and Defence (`gas_cluster` + `anti_clump`).
function M.queue_cluster_fire_requests(desk, contacts, friendlies, data)
    local gas_r = data.GAS_FRIENDLY_SAFE_RADIUS_U or 1650
    local he_r = data.HE_FRIENDLY_SAFE_RADIUS_U or 1450
    local g_tgt, g_n = pick_best_cluster(contacts, 1200.0, 3, false, friendlies, gas_r)
    if g_tgt then
        M.fire_request(desk, {
            kind = 'gas_cluster',
            x = g_tgt.x,
            y = g_tgt.y,
            target_id = g_tgt.id,
            cluster_size = g_n,
            trenched = g_tgt.trenched == true,
            reason = 'dense_enemy_cluster_gas',
        })
    end
    local c_tgt, c_n = pick_best_cluster(contacts, 1200.0, 2, true, friendlies, he_r)
    if c_tgt then
        M.fire_request(desk, {
            kind = 'anti_clump',
            x = c_tgt.x,
            y = c_tgt.y,
            target_id = c_tgt.id,
            cluster_size = c_n,
            trench_tier = 1,
            reason = 'open_enemy_clump_airburst',
        })
    end
end

function M.plan_reinforcement_batch(data, supply, stock_avail, deficit_companies, support_trench_id)
    local cfg = data.REINFORCE
    local spendable = (tonumber(supply) or 0) - cfg.reserve_keep_supply
    local afford = math.floor(spendable / cfg.company_cost_estimate)
    local want = math.min(tonumber(deficit_companies) or 0, tonumber(stock_avail) or 0, afford, cfg.max_batch)
    if want < cfg.min_batch then
        return 0, nil, 'hold_for_batch_or_supply'
    end
    if support_trench_id == nil then
        return want, nil, 'batched_to_hq_cover'
    end
    return want, support_trench_id, 'batched_to_support_trench'
end

-- ==========================================================================
-- 8. One-Line Decision Explainability Logger
-- ==========================================================================

function M.format_decision(t, side, layer, action, units_n, reason)
    local line = string.format(
        't=%.1f side=%s layer=%s action=%s units=%d reason=%s',
        tonumber(t) or 0,
        tostring(side or 'cmd'),
        tostring(layer or 'plan'),
        tostring(action or 'hold'),
        tonumber(units_n) or 0,
        tostring(reason or 'none')
    )
    if #line > MAX_LOG_LEN then
        return string.sub(line, 1, MAX_LOG_LEN)
    end
    return line
end

return M
