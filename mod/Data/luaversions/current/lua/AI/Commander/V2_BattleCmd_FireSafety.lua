-- Fog-strict intel memory, acoustic counter-battery confirmation, friendly-fire kinematic
-- clearance, barrage lift timing, smoke-on-ray geometry, and gas FilterTech evaluation.
-- Pure `stds.v2` Lua: zero globals, zero `require`, zero RNG, deterministic.

local M = {
    id = 'fire_safety',
    version = 1,
}

local function sq_dist(ax, ay, bx, by)
    local dx = (bx or 0.0) - (ax or 0.0)
    local dy = (by or 0.0) - (ay or 0.0)
    return dx * dx + dy * dy
end

local function euclid(ax, ay, bx, by)
    return math.sqrt(sq_dist(ax, ay, bx, by))
end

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
    local ax = math.abs(dx)
    local ay = math.abs(dy)
    if ax < 1e-9 and ay < 1e-9 then
        return 0.0
    end
    local a
    if ay >= ax then
        local z = ax / ay
        a = 45.0 * z + z * (1.0 - z) * (14.0 + 3.83 * z)
    else
        local z = ay / ax
        a = 90.0 - (45.0 * z + z * (1.0 - z) * (14.0 + 3.83 * z))
    end
    if dy < 0.0 then
        a = 180.0 - a
    end
    if dx < 0.0 then
        a = 360.0 - a
    end
    return math.fmod(a + 360.0, 360.0)
end

local FIXED_KINDS = {
    mg = true,
    mortar = true,
    trench_gun = true,
    gun = true,
    artillery = true,
    balloon = true,
    trench = true,
    wire = true,
}

M.FIXED_KINDS = FIXED_KINDS

local function observer_sees_spot(observers, x, y, clear_r)
    if type(observers) ~= 'table' then
        return false
    end
    for i = 1, #observers do
        local obs = observers[i]
        if obs and obs.alive ~= false then
            local vr = tonumber(obs.vision_radius) or 3200.0
            local d = euclid(obs.x, obs.y, x, y)
            if d <= vr and d <= math.max(vr, clear_r) then
                return true
            end
        end
    end
    return false
end

local function ingest_visible_contacts(state, now, visible_enemies)
    local seen_ids = {}
    if type(visible_enemies) ~= 'table' then
        return seen_ids
    end
    for i = 1, #visible_enemies do
        local e = visible_enemies[i]
        if type(e) == 'table' and e.visible == true and e.alive ~= false and e.id ~= nil then
            seen_ids[e.id] = true
            state.last_enemy_seen_t = now
            state.intel[e.id] = {
                id = e.id,
                x = e.x or 0.0,
                y = e.y or 0.0,
                kind = e.kind or 'infantry',
                last_seen_t = now,
                confidence = 1.0,
                trenched = e.trenched == true,
                trench_tier = tonumber(e.trench_tier) or 1,
                suppressed = e.suppressed == true,
                in_cover = e.in_cover == true,
                is_concrete = e.is_concrete == true,
                is_tank = e.is_tank == true,
                is_artillery = e.is_artillery == true,
                is_balloon = e.is_balloon == true,
                hp_frac = tonumber(e.hp_frac) or 1.0,
            }
        end
    end
    return seen_ids
end

local function decay_intel_contacts(state, now, seen_ids, observers, icfg)
    local to_drop = {}
    for id, rec in pairs(state.intel) do
        if not seen_ids[id] then
            local dt = math.max(0.0, now - (rec.last_seen_t or 0.0))
            local hl = FIXED_KINDS[rec.kind] and icfg.half_life_fixed_s or icfg.half_life_mobile_s
            local conf = 0.5 ^ (dt / math.max(1.0, hl))
            local seen_empty = observer_sees_spot(observers, rec.x, rec.y, icfg.visual_clear_radius_u)
            if conf < icfg.min_confidence or seen_empty then
                to_drop[#to_drop + 1] = id
            else
                rec.confidence = conf
            end
        end
    end
    for i = 1, #to_drop do
        state.intel[to_drop[i]] = nil
    end
end

local function update_acoustic_contacts(state, now, acoustic_events, disc)
    local ac = state.acoustic_contacts
    for i = #ac, 1, -1 do
        if (now - ac[i].last_t) > disc.cb_acoustic_ttl_s then
            table.remove(ac, i)
        end
    end
    if type(acoustic_events) ~= 'table' then
        return
    end
    for i = 1, #acoustic_events do
        local ev = acoustic_events[i]
        if type(ev) == 'table' and ev.x ~= nil and ev.y ~= nil then
            local matched = nil
            for j = 1, #ac do
                if euclid(ac[j].x, ac[j].y, ev.x, ev.y) <= disc.cb_confirm_radius then
                    matched = ac[j]
                    break
                end
            end
            if matched then
                matched.count = matched.count + 1
                matched.x = (matched.x + ev.x) * 0.5
                matched.y = (matched.y + ev.y) * 0.5
                matched.last_t = now
                matched.confirmed = matched.count >= disc.cb_confirm_count
            else
                ac[#ac + 1] = {
                    id = 'cb_' .. tostring(ev.id or (#ac + 1)),
                    x = ev.x,
                    y = ev.y,
                    first_t = now,
                    last_t = now,
                    count = 1,
                    confirmed = ev.visual_confirmed == true,
                }
            end
        end
    end
end

-- Update fog-strict contact memory and acoustic counter-battery bearings.
function M.update_intel(state, now, visible_enemies, observers, acoustic_events, cfg)
    local seen_ids = ingest_visible_contacts(state, now, visible_enemies)
    decay_intel_contacts(state, now, seen_ids, observers, cfg.intel)
    update_acoustic_contacts(state, now, acoustic_events, cfg.discipline)
end

local function append_acoustic_cb_reqs(reqs, acoustic_contacts, now, disc)
    for i = 1, #acoustic_contacts do
        local ac = acoustic_contacts[i]
        if ac.confirmed == true and (now - ac.last_t) <= disc.cb_acoustic_ttl_s then
            local dup = false
            for j = 1, #reqs do
                if euclid(reqs[j].x, reqs[j].y, ac.x, ac.y) <= disc.cb_confirm_radius then
                    dup = true
                    break
                end
            end
            if not dup then
                reqs[#reqs + 1] = {
                    id = ac.id,
                    kind = 'counter_battery',
                    x = ac.x,
                    y = ac.y,
                    confirmed = true,
                    visual = false,
                    cluster_size = 1,
                }
            end
        end
    end
end

-- Generate counter-battery requests strictly for visually spotted or >=2-fix acoustic batteries.
function M.build_counter_battery_requests(state, now, cfg)
    local reqs = {}
    for id, rec in pairs(state.intel) do
        local is_gun = rec.is_artillery == true or rec.kind == 'artillery' or rec.kind == 'gun'
        if is_gun and rec.confidence >= 0.5 then
            reqs[#reqs + 1] = {
                id = 'cb_vis_' .. tostring(id),
                kind = 'counter_battery',
                x = rec.x,
                y = rec.y,
                confirmed = true,
                visual = true,
                cluster_size = 1,
            }
        end
    end
    append_acoustic_cb_reqs(reqs, state.acoustic_contacts, now, cfg.discipline)
    for i = 1, #reqs do
        local cnt = 1
        for j = 1, #reqs do
            if i ~= j and euclid(reqs[i].x, reqs[i].y, reqs[j].x, reqs[j].y) <= 1300.0 then
                cnt = cnt + 1
            end
        end
        reqs[i].cluster_size = cnt
    end
    table.sort(reqs, function(a, b)
        return tostring(a.id) < tostring(b.id)
    end)
    return reqs
end

local function build_impact_points(weapon_spec, tx, ty, facing)
    local pts = { { x = tx, y = ty } }
    if weapon_spec.id == 'rolling' and weapon_spec.steps and weapon_spec.step_dist then
        local f = tonumber(facing) or 0.0
        local dx_s = M.sin_deg(f) * weapon_spec.step_dist
        local dy_s = M.cos_deg(f) * weapon_spec.step_dist
        for s = 1, weapon_spec.steps - 1 do
            pts[#pts + 1] = { x = tx + dx_s * s, y = ty + dy_s * s }
        end
    end
    return pts
end

local function projected_friendly_dist(f, px, py, active_s)
    local fx, fy = f.x or 0.0, f.y or 0.0
    local vx, vy = tonumber(f.vx) or 0.0, tonumber(f.vy) or 0.0
    if f.trenched == true or active_s <= 0.0 or (vx * vx + vy * vy) <= 100.0 then
        return math.huge
    end
    local sdx, sdy = vx * active_s, vy * active_s
    local l2 = sdx * sdx + sdy * sdy
    local t = math.max(0.0, math.min(1.0, ((px - fx) * sdx + (py - fy) * sdy) / l2))
    return euclid(fx + t * sdx, fy + t * sdy, px, py)
end

local function compute_ff_bounds(weapon_spec, disc)
    local r_open = weapon_spec.ff_open_radius or disc.ff_he_open_radius
    local r_tr = weapon_spec.ff_trench_radius or disc.ff_he_trench_radius
    local active_s = (tonumber(weapon_spec.delay_s) or 3.0) + (tonumber(weapon_spec.expiration_s) or 0.0)
    if weapon_spec.is_gas == true then
        r_open = math.max(r_open, disc.ff_gas_radius)
        r_tr = math.max(r_tr, disc.ff_gas_radius)
        active_s = (tonumber(weapon_spec.delay_s) or 4.0)
            + math.min(20.0, tonumber(weapon_spec.duration_s) or 20.0)
    end
    return r_open, r_tr, active_s
end

local function check_point_ff(px, py, friendlies, r_open, r_tr, active_s, nearest)
    for i = 1, #friendlies do
        local f = friendlies[i]
        if type(f) == 'table' and f.alive ~= false and not f.is_aircraft and not f.is_artillery then
            local limit = (f.trenched == true) and r_tr or r_open
            local d = euclid(f.x, f.y, px, py)
            nearest = math.min(nearest, d)
            if limit > 0.0 and d < limit then
                return false, d, f.id
            end
            local dp = projected_friendly_dist(f, px, py, active_s)
            nearest = math.min(nearest, dp)
            if limit > 0.0 and dp < limit then
                return false, dp, f.id
            end
        end
    end
    return true, nearest, nil
end

-- Friendly-fire clearance including rolling steps and kinematic projection of moving troops.
function M.check_friendly_fire(weapon_spec, tx, ty, friendlies, cfg, facing)
    if weapon_spec.is_smoke == true or type(friendlies) ~= 'table' then
        return true, math.huge, nil
    end
    local r_open, r_tr, active_s = compute_ff_bounds(weapon_spec, cfg.discipline)
    local pts = build_impact_points(weapon_spec, tx, ty, facing)
    local nearest = math.huge
    for p = 1, #pts do
        local ok, d, blk = check_point_ff(pts[p].x, pts[p].y, friendlies, r_open, r_tr, active_s, nearest)
        if not ok then
            return false, d, blk
        end
        nearest = d
    end
    return true, nearest, nil
end

-- Barrage lift timing based on real blast radius and active pulse duration.
function M.compute_barrage_lift(vanguard, target, weapon_spec, eff_speed, cfg)
    local disc = cfg.discipline
    local spd = math.max(1.0, tonumber(eff_speed) or disc.default_infantry_speed)
    local base_r = weapon_spec.ff_open_radius or disc.ff_he_open_radius
    local hazard_r = math.max(base_r, (weapon_spec.radius or 1200.0) + 150.0)
    local d_center = euclid(vanguard.x, vanguard.y, target.x, target.y)
    local eta_s = math.max(0.0, d_center - hazard_r) / spd
    local shell_flight_s = tonumber(weapon_spec.delay_s) or 3.0
    local lift_cutoff_s = shell_flight_s + disc.lift_buffer_s + (tonumber(weapon_spec.duration_s) or 0.0) * 0.45
    if d_center <= hazard_r or eta_s <= lift_cutoff_s then
        local dx = target.x - vanguard.x
        local dy = target.y - vanguard.y
        local mag = math.max(1.0, math.sqrt(dx * dx + dy * dy))
        local shift_u = (weapon_spec.radius or 1200.0) + 450.0
        return {
            action = 'lift',
            eta_to_hazard_s = eta_s,
            shell_flight_s = shell_flight_s,
            aim_x = target.x + (dx / mag) * shift_u,
            aim_y = target.y + (dy / mag) * shift_u,
            reason = 'infantry_arriving_lift_barrage',
        }
    end
    if eta_s > (shell_flight_s + disc.barrage_lead_window_s + (weapon_spec.duration_s or 20.0)) then
        return {
            action = 'hold',
            eta_to_hazard_s = eta_s,
            shell_flight_s = shell_flight_s,
            aim_x = target.x,
            aim_y = target.y,
            reason = 'infantry_too_far_save_shells',
        }
    end
    return {
        action = 'fire',
        eta_to_hazard_s = eta_s,
        shell_flight_s = shell_flight_s,
        aim_x = target.x,
        aim_y = target.y,
        reason = 'timed_barrage_before_arrival',
    }
end

-- Place smoke squarely on the ray between enemy watcher and exposed crossing midpoint.
function M.compute_smoke_point(watcher, crossing_from, crossing_to, cfg)
    local disc = cfg.discipline
    local mid_x = (crossing_from.x + crossing_to.x) * 0.5
    local mid_y = (crossing_from.y + crossing_to.y) * 0.5
    local d_ray = euclid(watcher.x, watcher.y, mid_x, mid_y)
    if d_ray < disc.smoke_min_ray_len then
        return watcher.x + (mid_x - watcher.x) * 0.25, watcher.y + (mid_y - watcher.y) * 0.25, true
    end
    local frac = disc.smoke_ray_frac or 0.60
    local sx = watcher.x + (mid_x - watcher.x) * frac
    local sy = watcher.y + (mid_y - watcher.y) * frac
    local dot = (sx - watcher.x) * (mid_x - watcher.x) + (sy - watcher.y) * (mid_y - watcher.y)
    if dot <= 0.0 then
        return mid_x, mid_y, false
    end
    return sx, sy, true
end

function M.ray_already_smoked(state, now, x0, y0, x1, y1, margin_s)
    local dx, dy = x1 - x0, y1 - y0
    local l2 = dx * dx + dy * dy
    for i = 1, #state.smoke_clouds do
        local z = state.smoke_clouds[i]
        if (z.expires_at - margin_s) > now then
            local hit
            if l2 <= 1e-6 then
                hit = sq_dist(x0, y0, z.x, z.y) <= z.radius * z.radius
            else
                local t = math.max(0.0, math.min(1.0, ((z.x - x0) * dx + (z.y - y0) * dy) / l2))
                hit = sq_dist(x0 + t * dx, y0 + t * dy, z.x, z.y) <= z.radius * z.radius
            end
            if hit then
                return true
            end
        end
    end
    return false
end

local function has_tech(techs, key)
    return key == nil or (type(techs) == 'table' and techs[key] == true)
end

local function resolve_gas_tier(techs)
    if has_tech(techs, 'TECH_TWAR_GasWeaponry_3') then
        return 'Mustard'
    end
    if has_tech(techs, 'TECH_TWAR_GasWeaponry_2') then
        return 'Phosgene'
    end
    if has_tech(techs, 'TECH_TWAR_GasWeaponry_1') then
        return 'Chlorine'
    end
    return 'Tear'
end

local function count_packed_enemies(visible_enemies, tx, ty, radius)
    local packed = 0
    if type(visible_enemies) ~= 'table' then
        return 0
    end
    for i = 1, #visible_enemies do
        local e = visible_enemies[i]
        if e and e.visible == true and e.alive ~= false and not e.is_tank and not e.is_aircraft then
            if euclid(e.x, e.y, tx, ty) <= radius then
                packed = packed + 1
            end
        end
    end
    return packed
end

local ANCHOR_KINDS = { artillery = true, gun = true, mg = true }

local function check_gas_value_and_filters(target, visible_enemies, techs, enemy_filter_lvl, is_assaulting, cfg)
    local disc = cfg.discipline
    local packed = count_packed_enemies(visible_enemies, target.x, target.y, disc.gas_cluster_radius)
    local is_anchor = ANCHOR_KINDS[target.kind] == true or target.is_anchor == true
    if packed < disc.gas_min_cluster and not is_anchor then
        return false, 'low_value_single_target', 'none'
    end
    local tier = resolve_gas_tier(techs)
    local flvl = math.max(0, math.min(3, math.floor(tonumber(enemy_filter_lvl) or 0)))
    local mult = (cfg.gas_filter_mult[flvl] and cfg.gas_filter_mult[flvl][tier]) or 1.0
    if mult <= 0.01 then
        if is_assaulting == true and packed >= disc.gas_min_cluster then
            return true, 'gas_morale_break_vs_filters', 'morale_break'
        end
        return false, 'blocked_by_enemy_filters_no_assault', 'none'
    end
    return true, 'gas_high_value_cluster', 'lethality_and_morale'
end

local function area_already_gassed(state, now, x, y, radius)
    for i = 1, #state.gas_clouds do
        local z = state.gas_clouds[i]
        if z.expires_at > now and euclid(x, y, z.x, z.y) <= (radius or z.radius) * 0.75 then
            return true
        end
    end
    return false
end

-- Evaluate Gas (80 Supply): supply floor, cluster/anchor gate, zero FF, and FilterTech ladder.
function M.evaluate_gas(
    state,
    now,
    target,
    visible_enemies,
    friendlies,
    techs,
    supply,
    enemy_filter_lvl,
    is_assaulting,
    cfg
)
    local wspec = cfg.weapons.gas
    local disc = cfg.discipline
    if not has_tech(techs, wspec.tech) then
        return false, 'missing_gas_tech', 'none'
    end
    if supply < math.max(disc.gas_min_supply, wspec.cost + disc.min_supply_floor) then
        return false, 'below_gas_supply_floor', 'none'
    end
    if area_already_gassed(state, now, target.x, target.y, disc.gas_active_radius) then
        return false, 'area_already_gassed', 'none'
    end
    if not M.check_friendly_fire(wspec, target.x, target.y, friendlies, cfg) then
        return false, 'friendly_in_gas_hazard', 'none'
    end
    return check_gas_value_and_filters(target, visible_enemies, techs, enemy_filter_lvl, is_assaulting, cfg)
end

return M
