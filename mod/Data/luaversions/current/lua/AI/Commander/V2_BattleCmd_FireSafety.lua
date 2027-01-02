-- Acoustic counter-battery confirmation, friendly-fire kinematic clearance, aligned barrage
-- lift timing, smoke-on-ray geometry, and gas FilterTech evaluation for FireSupportDesk.
-- Reuses `V2_BattleCmd_Core` for geometry, smoke rays, tech checks, and the single IntelStore.
-- Pure `stds.v2` Lua: zero globals, zero `require`, zero RNG, deterministic.

local M = {
    id = 'fire_safety',
    version = 2,
}

local FIXED_KINDS = {
    mg = true,
    mortar = true,
    at_gun = true,
    trench_gun = true,
    gun = true,
    artillery = true,
    balloon = true,
    trench = true,
    wire = true,
}

M.FIXED_KINDS = FIXED_KINDS

-- Track enemy battery firing bearings (acoustic fixes require >= 2 fixes unless visually confirmed).
function M.update_acoustic_contacts(state, now, acoustic_events, cfg, core)
    local disc = cfg.discipline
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
                if core.dist(ac[j].x, ac[j].y, ev.x, ev.y) <= disc.cb_confirm_radius then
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

local function append_acoustic_cb_reqs(reqs, acoustic_contacts, now, disc, core)
    for i = 1, #acoustic_contacts do
        local ac = acoustic_contacts[i]
        if ac.confirmed == true and (now - ac.last_t) <= disc.cb_acoustic_ttl_s then
            local dup = false
            for j = 1, #reqs do
                if core.dist(reqs[j].x, reqs[j].y, ac.x, ac.y) <= disc.cb_confirm_radius then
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

local function append_visible_arty_cb_reqs(reqs, seen_ids, visible_enemies)
    if type(visible_enemies) ~= 'table' then
        return
    end
    for i = 1, #visible_enemies do
        local e = visible_enemies[i]
        local is_gun = e
            and e.visible == true
            and e.alive ~= false
            and (e.is_artillery == true or e.kind == 'artillery' or e.kind == 'gun')
        if is_gun and e.id ~= nil and not seen_ids[e.id] then
            seen_ids[e.id] = true
            reqs[#reqs + 1] = {
                id = 'cb_vis_' .. tostring(e.id),
                kind = 'counter_battery',
                x = e.x,
                y = e.y,
                confirmed = true,
                visual = true,
                cluster_size = 1,
            }
        end
    end
end

-- Generate counter-battery requests from `Core.IntelStore`, live visible artillery, and acoustic fixes.
function M.build_counter_battery_requests(intel, state, now, cfg, core, visible_enemies)
    local reqs, seen_ids = {}, {}
    local contacts = type(intel) == 'table' and type(intel.contacts) == 'table' and intel.contacts or {}
    for id, rec in pairs(contacts) do
        local is_gun = rec.is_artillery == true or rec.kind == 'artillery' or rec.kind == 'gun'
        if is_gun and (rec.confidence or 0.0) >= 0.5 then
            seen_ids[id] = true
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
    append_visible_arty_cb_reqs(reqs, seen_ids, visible_enemies)
    append_acoustic_cb_reqs(reqs, state.acoustic_contacts, now, cfg.discipline, core)
    for i = 1, #reqs do
        local cnt = 1
        for j = 1, #reqs do
            if i ~= j and core.dist(reqs[i].x, reqs[i].y, reqs[j].x, reqs[j].y) <= 1300.0 then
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

local function build_impact_points(weapon_spec, tx, ty, facing, core)
    local pts = { { x = tx, y = ty } }
    if weapon_spec.id == 'rolling' and weapon_spec.steps and weapon_spec.step_dist then
        local f = tonumber(facing) or 0.0
        local dx_s = core.sin_deg(f) * weapon_spec.step_dist
        local dy_s = core.cos_deg(f) * weapon_spec.step_dist
        for s = 1, weapon_spec.steps - 1 do
            pts[#pts + 1] = { x = tx + dx_s * s, y = ty + dy_s * s }
        end
    end
    return pts
end

local function projected_friendly_dist(f, px, py, active_s, core)
    local fx, fy = f.x or 0.0, f.y or 0.0
    local vx, vy = tonumber(f.vx) or 0.0, tonumber(f.vy) or 0.0
    if f.trenched == true or active_s <= 0.0 or (vx * vx + vy * vy) <= 100.0 then
        return math.huge
    end
    local sdx, sdy = vx * active_s, vy * active_s
    local l2 = sdx * sdx + sdy * sdy
    local t = math.max(0.0, math.min(1.0, ((px - fx) * sdx + (py - fy) * sdy) / l2))
    return core.dist(fx + t * sdx, fy + t * sdy, px, py)
end

-- Shared FF radii and active hazard projection window (used by both FF gate and lift timing).
function M.compute_ff_bounds(weapon_spec, disc)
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

local function check_point_ff(px, py, friendlies, r_open, r_tr, active_s, nearest, core)
    for i = 1, #friendlies do
        local f = friendlies[i]
        if type(f) == 'table' and f.alive ~= false and not f.is_aircraft and not f.is_artillery then
            local limit = (f.trenched == true) and r_tr or r_open
            local d = core.dist(f.x, f.y, px, py)
            nearest = math.min(nearest, d)
            if limit > 0.0 and d < limit then
                return false, d, f.id
            end
            local dp = projected_friendly_dist(f, px, py, active_s, core)
            nearest = math.min(nearest, dp)
            if limit > 0.0 and dp < limit then
                return false, dp, f.id
            end
        end
    end
    return true, nearest, nil
end

-- Friendly-fire clearance including rolling steps and kinematic projection of moving troops.
function M.check_friendly_fire(weapon_spec, tx, ty, friendlies, cfg, core, facing)
    if weapon_spec.is_smoke == true or type(friendlies) ~= 'table' then
        return true, math.huge, nil
    end
    local r_open, r_tr, active_s = M.compute_ff_bounds(weapon_spec, cfg.discipline)
    local pts = build_impact_points(weapon_spec, tx, ty, facing, core)
    local nearest = math.huge
    for p = 1, #pts do
        local ok, d, blk = check_point_ff(pts[p].x, pts[p].y, friendlies, r_open, r_tr, active_s, nearest, core)
        if not ok then
            return false, d, blk
        end
        nearest = d
    end
    return true, nearest, nil
end

-- Barrage lift timing aligned with `compute_ff_bounds` active projection window (zero gap).
function M.compute_barrage_lift(vanguard, target, weapon_spec, eff_speed, cfg, core)
    local disc = cfg.discipline
    local spd = math.max(1.0, tonumber(eff_speed) or disc.default_infantry_speed)
    local r_open, _, active_s = M.compute_ff_bounds(weapon_spec, disc)
    local hazard_r = math.max(r_open, (weapon_spec.radius or 1200.0) + 150.0)
    local d_center = core.dist(vanguard.x, vanguard.y, target.x, target.y)
    local eta_s = math.max(0.0, d_center - hazard_r) / spd
    local shell_flight_s = tonumber(weapon_spec.delay_s) or 3.0
    local lift_cutoff_s = active_s
    if d_center <= hazard_r or eta_s <= lift_cutoff_s then
        local dx = target.x - vanguard.x
        local dy = target.y - vanguard.y
        local mag = math.max(1.0, math.sqrt(dx * dx + dy * dy))
        local shift_u = (weapon_spec.radius or 1200.0) + 450.0
        return {
            action = 'lift',
            eta_to_hazard_s = eta_s,
            shell_flight_s = shell_flight_s,
            lift_cutoff_s = lift_cutoff_s,
            aim_x = target.x + (dx / mag) * shift_u,
            aim_y = target.y + (dy / mag) * shift_u,
            reason = 'infantry_arriving_lift_barrage',
        }
    end
    if eta_s > (lift_cutoff_s + disc.barrage_lead_window_s) then
        return {
            action = 'hold',
            eta_to_hazard_s = eta_s,
            shell_flight_s = shell_flight_s,
            lift_cutoff_s = lift_cutoff_s,
            aim_x = target.x,
            aim_y = target.y,
            reason = 'infantry_too_far_save_shells',
        }
    end
    return {
        action = 'fire',
        eta_to_hazard_s = eta_s,
        shell_flight_s = shell_flight_s,
        lift_cutoff_s = lift_cutoff_s,
        aim_x = target.x,
        aim_y = target.y,
        reason = 'timed_barrage_before_arrival',
    }
end

-- Place smoke squarely on the ray between enemy watcher and exposed crossing midpoint.
function M.compute_smoke_point(watcher, crossing_from, crossing_to, cfg, core)
    local disc = cfg.discipline
    local mid_x = (crossing_from.x + crossing_to.x) * 0.5
    local mid_y = (crossing_from.y + crossing_to.y) * 0.5
    local d_ray = core.dist(watcher.x, watcher.y, mid_x, mid_y)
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

function M.ray_already_smoked(state, pending, now, x0, y0, x1, y1, margin_s, core)
    if core.smoke_blocks_ray(state.smoke_clouds, now, x0, y0, x1, y1, margin_s) then
        return true
    end
    if type(pending) == 'table' and type(pending.smoke_clouds) == 'table' then
        return core.smoke_blocks_ray(pending.smoke_clouds, now, x0, y0, x1, y1, margin_s)
    end
    return false
end

local function resolve_gas_tier(techs, core)
    if core.has_tech(techs, 'TECH_TWAR_GasWeaponry_3') then
        return 'Mustard'
    end
    if core.has_tech(techs, 'TECH_TWAR_GasWeaponry_2') then
        return 'Phosgene'
    end
    if core.has_tech(techs, 'TECH_TWAR_GasWeaponry_1') then
        return 'Chlorine'
    end
    return 'Tear'
end

local function count_packed_enemies(visible_enemies, tx, ty, radius, core)
    local packed = 0
    if type(visible_enemies) ~= 'table' then
        return 0
    end
    for i = 1, #visible_enemies do
        local e = visible_enemies[i]
        if e and e.visible == true and e.alive ~= false and not e.is_tank and not e.is_aircraft then
            if core.dist(e.x, e.y, tx, ty) <= radius then
                packed = packed + 1
            end
        end
    end
    return packed
end

local ANCHOR_KINDS = { artillery = true, gun = true, mg = true }

local function check_gas_value_and_filters(
    target,
    visible_enemies,
    techs,
    enemy_filter_lvl,
    is_assaulting,
    cfg,
    core
)
    local disc = cfg.discipline
    local packed = count_packed_enemies(visible_enemies, target.x, target.y, disc.gas_cluster_radius, core)
    local is_anchor = ANCHOR_KINDS[target.kind] == true or target.is_anchor == true
    if packed < disc.gas_min_cluster and not is_anchor then
        return false, 'low_value_single_target', 'none'
    end
    local tier = resolve_gas_tier(techs, core)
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

local function list_has_gas(clouds, now, x, y, radius, core)
    for i = 1, #(clouds or {}) do
        local z = clouds[i]
        if z.expires_at > now and core.dist(x, y, z.x, z.y) <= (radius or z.radius) * 0.75 then
            return true
        end
    end
    return false
end

-- Evaluate Gas (80 Supply): supply floor, cluster/anchor gate, zero FF, and FilterTech ladder.
function M.evaluate_gas(
    state,
    pending,
    now,
    target,
    visible_enemies,
    friendlies,
    techs,
    supply,
    enemy_filter_lvl,
    is_assaulting,
    cfg,
    core
)
    local wspec = cfg.weapons.gas
    local disc = cfg.discipline
    if not core.has_tech(techs, wspec.tech) then
        return false, 'missing_gas_tech', 'none'
    end
    if supply < math.max(disc.gas_min_supply, wspec.cost + disc.min_supply_floor) then
        return false, 'below_gas_supply_floor', 'none'
    end
    if
        list_has_gas(state.gas_clouds, now, target.x, target.y, disc.gas_active_radius, core)
        or list_has_gas(pending and pending.gas_clouds, now, target.x, target.y, disc.gas_active_radius, core)
    then
        return false, 'area_already_gassed', 'none'
    end
    if not M.check_friendly_fire(wspec, target.x, target.y, friendlies, cfg, core) then
        return false, 'friendly_in_gas_hazard', 'none'
    end
    return check_gas_value_and_filters(
        target,
        visible_enemies,
        techs,
        enemy_filter_lvl,
        is_assaulting,
        cfg,
        core
    )
end

local function point_clears_markers(mx, my, items, min_dist, core)
    for i = 1, #(items or {}) do
        local it = items[i]
        if it and it.x ~= nil and it.y ~= nil and core.dist(mx, my, it.x, it.y) < min_dist then
            return false
        end
    end
    return true
end

local function point_clears_friendlies_kinematic(mx, my, friendlies, min_dist, core)
    for i = 1, #(friendlies or {}) do
        local f = friendlies[i]
        if type(f) == 'table' and f.alive ~= false and not f.is_aircraft and not f.is_artillery then
            if core.dist(mx, my, f.x or 0.0, f.y or 0.0) < min_dist then
                return false
            end
            if projected_friendly_dist(f, mx, my, 5.0, core) < min_dist then
                return false
            end
        end
    end
    return true
end

local function is_valid_undermine_work(w, failed_ids)
    if type(w) ~= 'table' or w.alive == false or w.kind ~= 'trench' or w.is_comm == true then
        return false
    end
    if w.x == nil or w.y == nil then
        return false
    end
    return not (type(failed_ids) == 'table' and w.id ~= nil and failed_ids[w.id] == true)
end

local function collect_safe_undermine_sites(ctx, pcfg, core)
    local works = ctx.revealed_enemy_works or {}
    local hq = ctx.hq or { x = 0.0, y = 0.0 }
    local ff_r = pcfg.undermine_ff_clearance or 1800.0
    local cp_r = pcfg.undermine_cp_clearance or 600.0
    local out = {}
    for i = 1, #works do
        local w = works[i]
        if is_valid_undermine_work(w, ctx.undermine_failed_ids) then
            local mx = w.x + (pcfg.undermine_offset_x or 480.0)
            local my = w.y
            local cp_ok = point_clears_markers(mx, my, ctx.control_points, cp_r, core)
            local hq_ok = cp_ok and point_clears_markers(mx, my, { ctx.hq, ctx.enemy_hq }, ff_r, core)
            if hq_ok and point_clears_friendlies_kinematic(mx, my, ctx.friendlies, ff_r, core) then
                out[#out + 1] = {
                    trench_id = w.id,
                    x = mx,
                    y = my,
                    d = core.dist(hq.x or 0.0, hq.y or 0.0, w.x, w.y),
                }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.d ~= b.d then
            return a.d < b.d
        end
        return tostring(a.trench_id) < tostring(b.trench_id)
    end)
    return out
end

-- Plan in-battle undermining (`UNDERMINE_MOAB_00`) strictly under fair fog, fair Supply, and 1800 u FF clearance.
function M.plan_undermine(ctx, cfg, core)
    local pcfg = cfg.prebattle
    local supply = tonumber(ctx.supply) or 0.0
    if pcfg.undermine_enabled ~= true then
        return { place = false, cost = 0, reason = 'undermine_disabled_by_mod' }
    end
    if ctx.undermine_used == true then
        return { place = false, cost = 0, reason = 'undermine_already_used' }
    end
    if ctx.is_offense ~= true then
        return { place = false, cost = 0, reason = 'defense_no_undermine' }
    end
    if not core.has_tech(ctx.techs, pcfg.undermine_tech) then
        return { place = false, cost = 0, reason = 'missing_death_from_below_tech' }
    end
    local reserve_floor = tonumber(ctx.undermine_reserve_floor)
        or tonumber(ctx.reserve_floor)
        or pcfg.undermine_reserve_floor
    if supply < (pcfg.undermine_cost + reserve_floor) then
        return { place = false, cost = 0, reason = 'preserve_reserve_floor' }
    end
    local candidates = collect_safe_undermine_sites(ctx, pcfg, core)
    if #candidates == 0 then
        return { place = false, cost = 0, reason = 'no_safe_undermine_trench' }
    end
    local best = candidates[1]
    return {
        place = true,
        object_type = 'UNDERMINE_MOAB_00',
        trench_id = best.trench_id,
        x = best.x,
        y = best.y,
        cost = pcfg.undermine_cost,
        reason = 'safe_front_trench_undermine',
    }
end

return M
