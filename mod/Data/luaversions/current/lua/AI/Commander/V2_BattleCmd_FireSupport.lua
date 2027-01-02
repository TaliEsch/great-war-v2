-- Single-owner FireSupportDesk for the unified Battle Commander (`new-battle-commander`).
-- Uses `V2_BattleCmd_Core`'s single `IntelStore`, geometry/weather helpers, and higher=higher
-- `V2_BattleCmd_Data.FIRE_PRIORITY`. Plans without mutating persistent cooldown/cloud state;
-- commits leases, strikes, clouds, cooldowns, and balloon flags ONLY via `commit_results`.
-- Pure `stds.v2` Lua (zero globals, zero `require`).

local M = {
    id = 'fire_support',
    version = 2,
}

local MAX_STR_LEN = 250

local function clamp_str(s)
    local out = tostring(s or '')
    return (#out > MAX_STR_LEN) and string.sub(out, 1, MAX_STR_LEN) or out
end

local function push_log(state, now, action, reason, cfg, core)
    local logs = state.logs
    local cap = (cfg and cfg.max_log_history) or 64
    if #logs >= cap then
        table.remove(logs, 1)
    end
    local line = core.format_decision(now, 'support', 'fire_support', action, 1, reason)
    logs[#logs + 1] = clamp_str(line)
end

function M.new_state()
    return {
        leases = {},
        recent_strikes = {},
        acoustic_contacts = {},
        smoke_clouds = {},
        gas_clouds = {},
        reactive_air_spend = {},
        air_cooldowns = {},
        balloon = {
            raised = false,
            seen_alive = false,
            last_threat_t = -999.0,
            last_recon_fallback_t = -999.0,
            lost = false,
        },
        undermine_used = false,
        undermine_last_try_t = -999.0,
        undermine_failed_ids = {},
        logs = {},
    }
end

local function copy_plain(v)
    local tv = type(v)
    if tv == 'number' or tv == 'boolean' then
        return v
    end
    if tv == 'string' then
        return clamp_str(v)
    end
    if tv ~= 'table' then
        return nil
    end
    local out = {}
    for k, val in pairs(v) do
        if type(k) == 'string' or type(k) == 'number' then
            local cp = copy_plain(val)
            if cp ~= nil then
                out[k] = cp
            end
        end
    end
    return out
end

-- Export SaveLoad-safe plain-data snapshot (zero functions, zero handles, strings <= 250 B).
function M.export_state(state)
    if type(state) ~= 'table' then
        return M.new_state()
    end
    return {
        leases = copy_plain(state.leases) or {},
        recent_strikes = copy_plain(state.recent_strikes) or {},
        acoustic_contacts = copy_plain(state.acoustic_contacts) or {},
        smoke_clouds = copy_plain(state.smoke_clouds) or {},
        gas_clouds = copy_plain(state.gas_clouds) or {},
        reactive_air_spend = copy_plain(state.reactive_air_spend) or {},
        air_cooldowns = copy_plain(state.air_cooldowns) or {},
        balloon = copy_plain(state.balloon) or M.new_state().balloon,
        undermine_used = state.undermine_used == true,
        undermine_last_try_t = tonumber(state.undermine_last_try_t) or -999.0,
        undermine_failed_ids = copy_plain(state.undermine_failed_ids) or {},
        logs = copy_plain(state.logs) or {},
    }
end

-- Hydrate plain-data state cleanly after mid-battle Save/Load.
function M.hydrate_state(saved)
    local st = M.new_state()
    if type(saved) ~= 'table' then
        return st
    end
    local exported = M.export_state(saved)
    st.leases = exported.leases
    st.recent_strikes = exported.recent_strikes
    st.acoustic_contacts = exported.acoustic_contacts
    st.smoke_clouds = exported.smoke_clouds
    st.gas_clouds = exported.gas_clouds
    st.reactive_air_spend = exported.reactive_air_spend
    st.air_cooldowns = exported.air_cooldowns
    st.undermine_used = exported.undermine_used == true
    st.undermine_last_try_t = tonumber(exported.undermine_last_try_t) or -999.0
    st.undermine_failed_ids = type(exported.undermine_failed_ids) == 'table' and exported.undermine_failed_ids
        or {}
    st.logs = exported.logs
    if type(exported.balloon) == 'table' then
        st.balloon.raised = exported.balloon.raised == true
        st.balloon.seen_alive = exported.balloon.seen_alive == true
        st.balloon.lost = exported.balloon.lost == true
        st.balloon.last_threat_t = tonumber(exported.balloon.last_threat_t) or -999.0
        st.balloon.last_recon_fallback_t = tonumber(exported.balloon.last_recon_fallback_t) or -999.0
    end
    return st
end

local function list_has_double_tap(strikes, now, tx, ty, win_s, min_r, core)
    for i = 1, #(strikes or {}) do
        local s = strikes[i]
        if
            s.weapon ~= 'gas'
            and s.weapon ~= 'smoke'
            and (now - s.t) < win_s
            and core.dist(s.x, s.y, tx, ty) < min_r
        then
            return true
        end
    end
    return false
end

local function is_double_tap(state, pending, now, tx, ty, cfg, core, was_split)
    local disc = cfg.discipline
    local min_r = was_split and (disc.heavy_split_min_sep_u or 350.0) or disc.double_tap_radius
    return list_has_double_tap(state.recent_strikes, now, tx, ty, disc.double_tap_window_s, min_r, core)
        or list_has_double_tap(pending.strikes, now, tx, ty, disc.double_tap_window_s, min_r, core)
end

local function count_near_heavy(strikes, now, tx, ty, core)
    local cnt = 0
    for i = 1, #(strikes or {}) do
        local s = strikes[i]
        if s.weapon == 'heavy_area' and (now - s.t) < 22.0 and core.dist(s.x, s.y, tx, ty) < 1100.0 then
            cnt = cnt + 1
        end
    end
    return cnt
end

local function compute_heavy_split_offset(state, pending, now, tx, ty, trench_facing_deg, core, cfg)
    local near_hits = count_near_heavy(state.recent_strikes, now, tx, ty, core)
        + count_near_heavy(pending.strikes, now, tx, ty, core)
    if near_hits == 0 then
        return tx, ty, false
    end
    local sign = (math.fmod(near_hits, 2) == 1) and 1.0 or -1.0
    local angle = math.fmod((tonumber(trench_facing_deg) or 90.0) + 90.0, 360.0)
    local off = cfg.discipline.heavy_split_offset_u or 420.0
    return tx + core.cos_deg(angle) * off * sign, ty + core.sin_deg(angle) * off * sign, true
end

local function gun_is_free(state, pending, now, g)
    if not g or g.alive == false or (tonumber(g.ready_at) or 0.0) > now or g.busy == true then
        return false
    end
    local lease = state.leases[g.id]
    if lease ~= nil and lease.locked_until_t > now then
        return false
    end
    if pending.leases[g.id] ~= nil then
        return false
    end
    return true
end

local function count_available_classes(state, pending, now, guns)
    local counts = { light = 0, heavy = 0, siege = 0 }
    if type(guns) ~= 'table' then
        return counts
    end
    for i = 1, #guns do
        local g = guns[i]
        if gun_is_free(state, pending, now, g) and g.battery_class then
            counts[g.battery_class] = (counts[g.battery_class] or 0) + 1
        end
    end
    return counts
end

local function find_available_gun(state, pending, now, guns, wspec, tx, ty, core)
    if type(guns) ~= 'table' then
        return nil
    end
    local best, best_d = nil, math.huge
    for i = 1, #guns do
        local g = guns[i]
        if g and g.battery_class == wspec.battery_class and gun_is_free(state, pending, now, g) then
            local d = core.dist(g.x, g.y, tx, ty)
            local in_rng = (not wspec.min_range or d >= wspec.min_range)
                and (not wspec.max_range or d <= wspec.max_range)
            if in_rng and (d < best_d or (d == best_d and best and tostring(g.id) < tostring(best.id))) then
                best, best_d = g, d
            end
        end
    end
    return best
end

local function weapon_allowed(wspec, gate, floor_override, cfg, core)
    if
        core.weather_locked(gate.weather, cfg.weather_lockouts.artillery)
        or not core.has_tech(gate.techs, wspec.tech)
    then
        return false
    end
    if gate.avail_cls ~= nil and (gate.avail_cls[wspec.battery_class] or 0) <= 0 then
        return false
    end
    if wspec.requires_siege_count == true and (tonumber(gate.siege_cnt) or 0) <= 0 then
        return false
    end
    local min_sup = math.max(floor_override or cfg.discipline.min_supply_floor, wspec.min_supply or 0)
    return gate.supply >= wspec.cost and gate.supply >= min_sup
end

local function choose_pin_weapon(req, gate, cfg, core)
    local w, disc = cfg.weapons, cfg.discipline
    if
        req.kind == 'barrage_lift'
        and req.trenched == true
        and (req.deep_lines or 1) >= 2
        and gate.supply >= disc.plentiful_supply
        and weapon_allowed(w.rolling, gate, nil, cfg, core)
    then
        return w.rolling, 'rolling_barrage_deep_lines'
    end
    if weapon_allowed(w.light_suppress, gate, nil, cfg, core) then
        return w.light_suppress, 'light_suppression_efficient'
    end
    if weapon_allowed(w.heavy_area, gate, nil, cfg, core) then
        return w.heavy_area, 'heavy_fallback_pin'
    end
    return nil, 'no_pin_weapon'
end

local function choose_hard_target_weapon(req, gate, cfg, core)
    local w = cfg.weapons
    if
        req.is_concrete == true
        and (req.cluster_size or 1) >= 2
        and weapon_allowed(w.siege, gate, nil, cfg, core)
    then
        return w.siege, 'siege_hard_cluster'
    end
    if
        req.kind == 'counter_mg'
        and req.is_concrete ~= true
        and (req.nearby_enemies or 0) >= 2
        and weapon_allowed(w.light_suppress, gate, nil, cfg, core)
    then
        return w.light_suppress, 'light_suppress_mg_and_cluster'
    end
    if weapon_allowed(w.heavy_area, gate, nil, cfg, core) then
        return w.heavy_area, 'heavy_destruction'
    end
    if req.kind ~= 'anti_tank' and weapon_allowed(w.light_suppress, gate, nil, cfg, core) then
        return w.light_suppress, 'light_fallback_suppress'
    end
    return nil, 'no_heavy_weapon'
end

local function choose_clump_weapon(req, gate, cfg, core)
    local w, disc = cfg.weapons, cfg.discipline
    local hard = (tonumber(req.trench_tier) or 1) >= 2 or req.is_concrete == true
    if
        not hard
        and (req.cluster_size or 1) >= 2
        and gate.supply >= disc.plentiful_supply
        and weapon_allowed(w.airburst, gate, nil, cfg, core)
    then
        return w.airburst, 'airburst_open_or_basic_clump'
    end
    if weapon_allowed(w.heavy_area, gate, nil, cfg, core) then
        return w.heavy_area, 'heavy_anti_clump'
    end
    if weapon_allowed(w.light_suppress, gate, nil, cfg, core) then
        return w.light_suppress, 'light_anti_clump'
    end
    return nil, 'no_clump_weapon'
end

local function choose_cb_weapon(req, gate, cfg, core)
    local w = cfg.weapons
    if req.confirmed ~= true then
        return nil, 'unconfirmed_cb_forbidden'
    end
    if gate.supply < 200.0 then
        return nil, 'preserve_supply_for_front'
    end
    if (req.cluster_size or 1) >= 2 and weapon_allowed(w.siege, gate, nil, cfg, core) then
        return w.siege, 'siege_confirmed_battery_cluster'
    end
    if weapon_allowed(w.heavy_area, gate, nil, cfg, core) then
        return w.heavy_area, 'heavy_confirmed_counter_battery'
    end
    return nil, 'no_cb_heavy_ready'
end

local HARD_TARGET_KINDS = {
    counter_mg = true,
    anti_tank = true,
    wire_breach = true,
    seal_lost_flag = true,
}

local function choose_gas_weapon(req, state, pending, now, ctx, gate, safety, cfg, core)
    local ok_g, r_g = safety.evaluate_gas(
        state,
        pending,
        now,
        req,
        ctx.visible_enemies,
        ctx.friendlies,
        ctx.techs,
        gate.supply,
        ctx.enemy_filter_level or 0,
        ctx.is_assaulting == true,
        cfg,
        core
    )
    if ok_g and weapon_allowed(cfg.weapons.gas, gate, nil, cfg, core) then
        return cfg.weapons.gas, r_g
    end
    return nil, r_g
end

local function choose_artillery_weapon(req, state, pending, now, ctx, supply, avail_cls, safety, cfg, core)
    local gate = {
        techs = ctx.techs,
        weather = ctx.weather,
        supply = supply,
        siege_cnt = ctx.siege_count or 0,
        avail_cls = avail_cls,
    }
    local w, disc, kind = cfg.weapons, cfg.discipline, req.kind
    if kind == 'smoke_screen' then
        if weapon_allowed(w.smoke, gate, disc.emergency_smoke_floor, cfg, core) then
            return w.smoke, 'smoke_screen_crossing'
        end
        return nil, 'smoke_unavailable'
    end
    if kind == 'counter_battery' then
        return choose_cb_weapon(req, gate, cfg, core)
    end
    if kind == 'gas_cluster' then
        return choose_gas_weapon(req, state, pending, now, ctx, gate, safety, cfg, core)
    end
    if kind == 'barrage_lift' or kind == 'pin_target' then
        return choose_pin_weapon(req, gate, cfg, core)
    end
    if HARD_TARGET_KINDS[kind] then
        return choose_hard_target_weapon(req, gate, cfg, core)
    end
    if kind == 'anti_clump' then
        return choose_clump_weapon(req, gate, cfg, core)
    end
    if kind == 'counter_balloon' then
        if weapon_allowed(w.heavy_area, gate, nil, cfg, core) then
            return w.heavy_area, 'heavy_balloon_fallback'
        end
        return nil, 'no_balloon_arty'
    end
    return nil, 'unhandled_request_kind'
end

local function prune_expired_state(state, now)
    for gid, lease in pairs(state.leases) do
        if lease.locked_until_t <= now then
            state.leases[gid] = nil
        end
    end
    local rs = state.recent_strikes
    for i = #rs, 1, -1 do
        if (now - rs[i].t) > 30.0 then
            table.remove(rs, i)
        end
    end
    local sc = state.smoke_clouds
    for i = #sc, 1, -1 do
        if sc[i].expires_at <= now then
            table.remove(sc, i)
        end
    end
    local gc = state.gas_clouds
    for i = #gc, 1, -1 do
        if gc[i].expires_at <= now then
            table.remove(gc, i)
        end
    end
end

local function append_enemy_balloon_reqs(all, visible_enemies)
    if type(visible_enemies) ~= 'table' then
        return
    end
    for i = 1, #visible_enemies do
        local e = visible_enemies[i]
        local is_bal = e
            and e.visible == true
            and e.alive ~= false
            and (e.is_balloon == true or e.kind == 'balloon')
        if is_bal and e.raised == true then
            all[#all + 1] = {
                id = 'hunt_bal_' .. tostring(e.id),
                kind = 'counter_balloon',
                x = e.x,
                y = e.y,
                is_structure = true,
            }
        end
    end
end

local function count_accounted_contacts(intel, safety, min_conf)
    local contacts = type(intel) == 'table' and type(intel.contacts) == 'table' and intel.contacts or nil
    if contacts == nil then
        return 0
    end
    local seen = 0
    for _, rec in pairs(contacts) do
        local fresh = rec.confidence == nil or rec.confidence >= min_conf
        if not rec.is_static and not safety.FIXED_KINDS[rec.kind] and fresh then
            seen = seen + 1
        end
    end
    return seen
end

local function append_quiet_recon_req(all, intel, now, ctx, safety, cfg)
    local exp_cos = tonumber(ctx.expected_enemy_cos) or 0
    if exp_cos <= 0 or ctx.silent_front_target == nil then
        return
    end
    local min_conf = (cfg.intel and cfg.intel.min_confidence) or 0.20
    local seen_cos = count_accounted_contacts(intel, safety, min_conf)
    local last_seen = (type(intel) == 'table' and tonumber(intel.last_enemy_seen_t)) or 0.0
    local low_ratio = (seen_cos / exp_cos) < cfg.intel.accounted_mass_recon_thresh
    if low_ratio and (now - last_seen) >= cfg.intel.silent_front_recon_s then
        all[#all + 1] = {
            id = 'auto_recon_quiet',
            kind = 'recon',
            x = ctx.silent_front_target.x,
            y = ctx.silent_front_target.y,
        }
    end
end

local INTERCEPT_AIR_ROLES = {
    BOMBING_RUN = true,
    HARASSMENT = true,
    BALLOON_BUSTING = true,
    AIR_SUPERIORITY = true,
}

local function balloon_phase_owns_threat(ea, ctx, cfg, core)
    local bal = ctx and ctx.balloon
    if not (bal and bal.exists == true and bal.alive ~= false) then
        return false
    end
    local bcfg = cfg and cfg.balloon
    if not (bcfg and bcfg.retract_triggers and bcfg.retract_triggers[ea.role] == true) then
        return false
    end
    return core.dist(ea.x, ea.y, bal.x, bal.y) <= (bcfg.retract_threat_radius or 5000.0)
end

local function is_interceptable_air(e, require_flag)
    if type(e) ~= 'table' or e.alive == false or e.x == nil or e.y == nil then
        return false
    end
    if require_flag and not (e.visible == true and e.is_aircraft == true) then
        return false
    end
    return e.role == nil or INTERCEPT_AIR_ROLES[e.role] == true
end

local function append_air_threat_list(all, seen, list, ctx, cfg, core, require_flag)
    for i = 1, #(list or {}) do
        local e = list[i]
        local key = (type(e) == 'table' and e.id) or i
        if is_interceptable_air(e, require_flag) and not seen[key] then
            if not balloon_phase_owns_threat(e, ctx, cfg, core) then
                seen[key] = true
                all[#all + 1] = {
                    id = 'air_int_' .. tostring(key),
                    kind = 'air_intercept',
                    x = e.x,
                    y = e.y,
                    target_id = e.id,
                }
            end
        end
    end
end

local function append_enemy_air_intercept_reqs(all, ctx, cfg, core)
    local seen = {}
    append_air_threat_list(all, seen, ctx.enemy_aircraft, ctx, cfg, core, false)
    append_air_threat_list(all, seen, ctx.visible_enemies, ctx, cfg, core, true)
end

local function gather_sorted_requests(intel, state, now, ctx, safety, cfg, core)
    local all = {}
    if type(ctx.requests) == 'table' then
        for i = 1, #ctx.requests do
            local r = ctx.requests[i]
            if type(r) == 'table' and r.kind ~= nil then
                all[#all + 1] = r
            end
        end
    end
    append_enemy_air_intercept_reqs(all, ctx, cfg, core)
    append_enemy_balloon_reqs(all, ctx.visible_enemies)
    local cb = safety.build_counter_battery_requests(intel, state, now, cfg, core, ctx.visible_enemies)
    for i = 1, #cb do
        all[#all + 1] = cb[i]
    end
    append_quiet_recon_req(all, intel, now, ctx, safety, cfg)
    local prios = cfg.priorities
    table.sort(all, function(a, b)
        local pa = a.priority or prios[a.kind] or 10
        local pb = b.priority or prios[b.kind] or 10
        if pa ~= pb then
            return pa > pb
        end
        return tostring(a.id or '') < tostring(b.id or '')
    end)
    return all
end

local function has_visible_enemy_near(visible_enemies, x, y, radius, core)
    if type(visible_enemies) ~= 'table' then
        return false
    end
    for i = 1, #visible_enemies do
        local ee = visible_enemies[i]
        if ee and ee.visible == true and ee.alive ~= false and core.dist(ee.x, ee.y, x, y) <= radius then
            return true
        end
    end
    return false
end

local function resolve_smoke_aim(req, state, pending, now, facing, safety, cfg, core)
    local mx = (req.crossing_from.x + req.crossing_to.x) * 0.5
    local my = (req.crossing_from.y + req.crossing_to.y) * 0.5
    local margin = cfg.discipline.smoke_reapply_margin_s
    if safety.ray_already_smoked(state, pending, now, req.watcher.x, req.watcher.y, mx, my, margin, core) then
        return false, req.x, req.y, facing, 'ray_already_smoked'
    end
    local sx, sy, ok_s = safety.compute_smoke_point(req.watcher, req.crossing_from, req.crossing_to, cfg, core)
    return ok_s, sx, sy, facing, ok_s and 'smoke_blocks_watcher_ray' or 'invalid_smoke_geometry'
end

local function resolve_lift_aim(req, wspec, facing, ctx, safety, cfg, core)
    local lift = safety.compute_barrage_lift(req.vanguard, req, wspec, req.eff_speed, cfg, core)
    if lift.action == 'hold' then
        return false, req.x, req.y, facing, lift.reason
    end
    if lift.action == 'lift' then
        if
            not has_visible_enemy_near(
                ctx.visible_enemies,
                lift.aim_x,
                lift.aim_y,
                wspec.radius or 1200.0,
                core
            )
        then
            return false, req.x, req.y, facing, 'lifted_cease_fire_infantry_arriving'
        end
    end
    local out_facing = facing
    if wspec.id == 'rolling' then
        out_facing = core.rolling_facing_deg(lift.aim_x - req.vanguard.x, lift.aim_y - req.vanguard.y)
    end
    return true, lift.aim_x, lift.aim_y, out_facing, lift.reason
end

local function area_already_smoked(clouds, now, tx, ty, r_check, margin, core)
    for i = 1, #(clouds or {}) do
        local z = clouds[i]
        if ((z.expires_at or z.expires_t or 0) - margin) > now and core.dist(tx, ty, z.x, z.y) <= r_check then
            return true
        end
    end
    return false
end

local function resolve_smoke_without_watcher(tx, ty, facing, wspec, state, pending, now, cfg, core)
    local margin = cfg.discipline.smoke_reapply_margin_s or 8.0
    local r_check = (wspec.radius or 1350.0) * 0.75
    if
        area_already_smoked(state.smoke_clouds, now, tx, ty, r_check, margin, core)
        or area_already_smoked(pending.smoke_clouds, now, tx, ty, r_check, margin, core)
    then
        return false, tx, ty, facing, 'area_already_smoked'
    end
    return true, tx, ty, facing, nil
end

local function check_he_double_tap(wspec, state, pending, now, tx, ty, cfg, core, was_split)
    if wspec.is_smoke or wspec.is_gas then
        return false
    end
    return is_double_tap(state, pending, now, tx, ty, cfg, core, was_split)
end

local LEADABLE_REQUEST_KINDS = {
    pin_target = true,
    anti_tank = true,
    anti_clump = true,
    barrage_lift = true,
}

local function find_visible_lead_target(visible_enemies, target_id)
    if target_id == nil or type(visible_enemies) ~= 'table' then
        return nil
    end
    for i = 1, #visible_enemies do
        local e = visible_enemies[i]
        if e and e.id == target_id and e.visible == true and e.alive ~= false then
            return e
        end
    end
    return nil
end

local function apply_moving_target_lead(req, wspec, tx, ty, facing, ctx, safety, cfg, core)
    if not LEADABLE_REQUEST_KINDS[req.kind] or wspec.is_smoke then
        return tx, ty, false
    end
    local e = find_visible_lead_target(ctx.visible_enemies, req.target_id)
    if not (e and e.trenched ~= true and e.has_lead == true) then
        return tx, ty, false
    end
    local delay_s = tonumber(wspec.delay_s) or 3.0
    local lx = tx + (tonumber(e.lead_vx) or 0.0) * delay_s
    local ly = ty + (tonumber(e.lead_vy) or 0.0) * delay_s
    if not safety.check_friendly_fire(wspec, lx, ly, ctx.friendlies, cfg, core, facing) then
        return tx, ty, false
    end
    return lx, ly, true
end

local function resolve_safe_lead_fallback(
    was_led,
    wspec,
    state,
    pending,
    now,
    base_x,
    base_y,
    facing,
    was_split,
    ctx,
    safety,
    cfg,
    core
)
    if not was_led then
        return nil, nil
    end
    if not safety.check_friendly_fire(wspec, base_x, base_y, ctx.friendlies, cfg, core, facing) then
        return nil, nil
    end
    if check_he_double_tap(wspec, state, pending, now, base_x, base_y, cfg, core, was_split) then
        return nil, nil
    end
    return base_x, base_y
end

local function resolve_artillery_aim(req, wspec, reason, state, pending, now, ctx, safety, cfg, core)
    local tx, ty = req.x, req.y
    local facing = tonumber(req.facing) or 0.0
    local was_split = false
    local base_x, base_y = tx, ty
    if req.kind == 'smoke_screen' then
        if req.watcher and req.crossing_from and req.crossing_to then
            return resolve_smoke_aim(req, state, pending, now, facing, safety, cfg, core)
        end
        local ok_sm, sx, sy, sf, sr =
            resolve_smoke_without_watcher(tx, ty, facing, wspec, state, pending, now, cfg, core)
        if not ok_sm then
            return false, sx, sy, sf, sr
        end
    end
    if req.kind == 'barrage_lift' and req.vanguard then
        local ok_l, lx, ly, lf, lr = resolve_lift_aim(req, wspec, facing, ctx, safety, cfg, core)
        if not ok_l then
            return false, lx, ly, lf, lr
        end
        tx, ty, facing, reason = lx, ly, lf, lr
        base_x, base_y = tx, ty
    elseif wspec.id == 'heavy_area' and req.trench_facing ~= nil then
        tx, ty, was_split =
            compute_heavy_split_offset(state, pending, now, tx, ty, req.trench_facing, core, cfg)
        base_x, base_y = tx, ty
    end
    local was_led
    tx, ty, was_led = apply_moving_target_lead(req, wspec, tx, ty, facing, ctx, safety, cfg, core)
    if check_he_double_tap(wspec, state, pending, now, tx, ty, cfg, core, was_split) then
        return false, tx, ty, facing, 'prevented_double_tap'
    end
    if not was_led and not safety.check_friendly_fire(wspec, tx, ty, ctx.friendlies, cfg, core, facing) then
        return false, tx, ty, facing, 'blocked_friendly_fire'
    end
    local fb_x, fb_y = resolve_safe_lead_fallback(
        was_led,
        wspec,
        state,
        pending,
        now,
        base_x,
        base_y,
        facing,
        was_split,
        ctx,
        safety,
        cfg,
        core
    )
    return true, tx, ty, facing, reason, was_led, fb_x, fb_y
end

local function reserve_pending_artillery(pending, now, gun, wspec, req, aim)
    local tx, ty, facing, reason = aim.x, aim.y, aim.facing, aim.reason
    pending.leases[gun.id] = true
    pending.strikes[#pending.strikes + 1] = { t = now, x = tx, y = ty, weapon = wspec.id }
    if wspec.is_smoke then
        local exp = now + wspec.delay_s + wspec.duration_s
        pending.smoke_clouds[#pending.smoke_clouds + 1] = {
            x = tx,
            y = ty,
            radius = wspec.radius,
            start_t = now,
            expires_t = exp,
            expires_at = exp,
        }
    elseif wspec.is_gas then
        pending.gas_clouds[#pending.gas_clouds + 1] = {
            x = tx,
            y = ty,
            radius = wspec.radius,
            expires_at = now + wspec.delay_s + wspec.duration_s,
        }
    end
    return {
        kind = 'artillery_fire',
        gun_id = gun.id,
        weapon = wspec.id,
        ability = wspec.ability,
        x = tx,
        y = ty,
        base_x = aim.base_x,
        base_y = aim.base_y,
        led = aim.led == true,
        facing = facing,
        cost = wspec.cost,
        lead_s = wspec.delay_s,
        target_id = req.target_id,
        request_id = req.id,
        request_kind = req.kind,
        reason = reason,
    }
end

local BOMBING_FALLBACK_KINDS = {
    counter_mg = true,
    anti_tank = true,
    counter_battery = true,
}

local function try_offensive_bombing_fallback(
    req,
    state,
    pending,
    now,
    ctx,
    ctx_air,
    supply,
    air_wings,
    air,
    cfg,
    core
)
    if not air or ctx.is_offense ~= true or not BOMBING_FALLBACK_KINDS[req.kind] then
        return nil, supply, air_wings
    end
    ctx_air.air_wings = air_wings
    local bcmd = air.try_air_mission(req, state, pending, now, ctx_air, supply, cfg, core)
    if bcmd then
        return bcmd, math.max(0.0, supply - bcmd.cost), math.max(0, air_wings - 1)
    end
    return nil, supply, air_wings
end

local function dispatch_artillery_or_fallback(
    req,
    state,
    pending,
    now,
    ctx,
    ctx_air,
    supply,
    air_wings,
    mods,
    cfg
)
    local core, safety, air = mods.core, mods.safety, mods.air
    local avail_cls = count_available_classes(state, pending, now, ctx.guns)
    local wspec, reason =
        choose_artillery_weapon(req, state, pending, now, ctx, supply, avail_cls, safety, cfg, core)
    if not wspec then
        return try_offensive_bombing_fallback(
            req,
            state,
            pending,
            now,
            ctx,
            ctx_air,
            supply,
            air_wings,
            air,
            cfg,
            core
        )
    end
    local ok_aim, tx, ty, facing, aim_reason, was_led, base_x, base_y =
        resolve_artillery_aim(req, wspec, reason, state, pending, now, ctx, safety, cfg, core)
    if not ok_aim then
        push_log(state, now, 'hold_' .. req.kind, aim_reason, cfg, core)
        return nil, supply, air_wings
    end
    local gun = find_available_gun(state, pending, now, ctx.guns, wspec, tx, ty, core)
    if gun then
        local aim = {
            x = tx,
            y = ty,
            facing = facing,
            reason = aim_reason,
            led = was_led,
            base_x = base_x,
            base_y = base_y,
        }
        local cmd = reserve_pending_artillery(pending, now, gun, wspec, req, aim)
        return cmd, math.max(0.0, supply - wspec.cost), air_wings
    end
    return try_offensive_bombing_fallback(
        req,
        state,
        pending,
        now,
        ctx,
        ctx_air,
        supply,
        air_wings,
        air,
        cfg,
        core
    )
end

local AIR_PRIMARY_KINDS = { counter_balloon = true, air_intercept = true, recon = true, trench_harass = true }
local AIR_ONLY_KINDS = { air_intercept = true, recon = true, trench_harass = true }
local FOG_EXEMPT_KINDS = { smoke_screen = true, recon = true, air_intercept = true }

local function find_revealed_trench(works, req, core)
    for i = 1, #works do
        local w = works[i]
        if w and w.kind == 'trench' then
            local match_id = req.target_id ~= nil and w.id == req.target_id
            local match_xy = w.x ~= nil and w.y ~= nil and core.dist(w.x, w.y, req.x, req.y) <= 200.0
            if match_id or match_xy then
                return w
            end
        end
    end
    return nil
end

local function validate_trench_harass_live(req, ctx, core)
    if type(ctx.revealed_enemy_works) ~= 'table' then
        return true, req
    end
    local w = find_revealed_trench(ctx.revealed_enemy_works, req, core)
    if not w or w.is_concrete == true or (tonumber(w.trench_tier) or 1) >= 2 then
        return false, nil
    end
    return true, req
end

local function is_live_visible_infantry(e)
    return type(e) == 'table'
        and e.visible == true
        and e.alive ~= false
        and not e.is_tank
        and not e.is_structure
        and not e.is_aircraft
        and not e.is_artillery
end

local function refine_anti_clump_live(req, ctx, core)
    local vis = ctx.visible_enemies
    if type(vis) ~= 'table' then
        return req
    end
    local open_n, total_n = 0, 0
    for i = 1, #vis do
        local e = vis[i]
        if is_live_visible_infantry(e) and core.dist(e.x, e.y, req.x, req.y) <= 1200.0 then
            total_n = total_n + 1
            if e.trenched ~= true then
                open_n = open_n + 1
            end
        end
    end
    if open_n < 2 then
        if total_n == 0 and req.visible ~= true then
            return nil
        end
        local copy = {}
        for k, v in pairs(req) do
            copy[k] = v
        end
        copy.trench_tier = math.max(tonumber(req.trench_tier) or 1, 2)
        return copy
    end
    return req
end

local function process_one_request(req, state, pending, now, ctx, ctx_air, supply, air_wings, mods, cfg)
    local core = mods.core
    local fog_exempt = FOG_EXEMPT_KINDS[req.kind] == true or req.revealed_work == true or req.confirmed == true
    if not fog_exempt and req.visible == false then
        push_log(state, now, 'skip_' .. tostring(req.kind), 'fog_unseen_target', cfg, core)
        return nil, supply, air_wings
    end
    if req.kind == 'trench_harass' then
        local ok_h = validate_trench_harass_live(req, ctx, core)
        if not ok_h then
            push_log(state, now, 'skip_trench_harass', 'fog_or_hard_trench', cfg, core)
            return nil, supply, air_wings
        end
    elseif req.kind == 'anti_clump' then
        req = refine_anti_clump_live(req, ctx, core)
        if not req then
            push_log(state, now, 'skip_anti_clump', 'fog_or_decayed_clump', cfg, core)
            return nil, supply, air_wings
        end
    end
    if mods.air and AIR_PRIMARY_KINDS[req.kind] then
        ctx_air.air_wings = air_wings
        local acmd = mods.air.try_air_mission(req, state, pending, now, ctx_air, supply, cfg, core)
        if acmd then
            return acmd, math.max(0.0, supply - acmd.cost), math.max(0, air_wings - 1)
        end
        if AIR_ONLY_KINDS[req.kind] then
            return nil, supply, air_wings
        end
    end
    return dispatch_artillery_or_fallback(req, state, pending, now, ctx, ctx_air, supply, air_wings, mods, cfg)
end

local function new_pending_beat()
    return {
        leases = {},
        strikes = {},
        smoke_clouds = {},
        gas_clouds = {},
        air_cooldowns = {},
        reactive_air_cost = 0.0,
    }
end

local function run_balloon_phase(state, pending, now, ctx, intel, supply, air_wings, air, cfg, core)
    if not air then
        return {}, supply, air_wings
    end
    local bcmds = air.step_balloon(state, pending, now, {
        balloon = ctx.balloon,
        enemy_aircraft = ctx.enemy_aircraft,
        friendly_aa = ctx.friendly_aa,
        air_wings = air_wings,
        supply = supply,
        purse_supply = ctx.purse_supply or supply,
        techs = ctx.techs,
        weather = ctx.weather,
        silent_front_target = ctx.silent_front_target,
        intel = intel,
    }, cfg, core)
    local out = {}
    for i = 1, #bcmds do
        local c = bcmds[i]
        out[#out + 1] = c
        if c.cost then
            supply = math.max(0.0, supply - c.cost)
        end
        if c.kind == 'air_mission' then
            air_wings = math.max(0, air_wings - 1)
        end
    end
    return out, supply, air_wings
end

local function run_undermine_phase(state, now, ctx, supply, safety, cfg, core)
    if
        not (safety and type(safety.plan_undermine) == 'function')
        or ctx.in_battle == false
        or ctx.is_offense ~= true
        or state.undermine_used == true
    then
        return nil, supply
    end
    local cd = (cfg.prebattle and cfg.prebattle.undermine_cooldown_s) or 30.0
    if (now - (tonumber(state.undermine_last_try_t) or -999.0)) < cd then
        return nil, supply
    end
    local plan = safety.plan_undermine({
        supply = supply,
        is_offense = true,
        undermine_used = state.undermine_used == true,
        undermine_failed_ids = state.undermine_failed_ids,
        techs = ctx.techs,
        revealed_enemy_works = ctx.revealed_enemy_works,
        control_points = ctx.control_points,
        friendlies = ctx.friendlies,
        hq = ctx.hq,
        enemy_hq = ctx.enemy_hq,
    }, cfg, core)
    if not (plan and plan.place == true) then
        return nil, supply
    end
    local cmd = {
        kind = 'undermine_moab',
        object_type = plan.object_type or 'UNDERMINE_MOAB_00',
        trench_id = plan.trench_id,
        x = plan.x,
        y = plan.y,
        cost = plan.cost,
        reason = plan.reason,
    }
    return cmd, math.max(0.0, supply - (tonumber(plan.cost) or 0.0))
end

-- Single FireSupportDesk arbitration beat. Does NOT commit cooldowns/leases/clouds before execution;
-- callers MUST invoke `M.commit_results(state, now, cmds, results, cfg, core)` after execution.
function M.step_desk(state, ctx, cfg, mods)
    local core, safety, air = mods.core, mods.safety, mods.air
    local now = tonumber(ctx.now) or 0.0
    local supply = tonumber(ctx.supply) or 0.0
    local air_wings = tonumber(ctx.air_wings) or 0
    local intel = ctx.intel or { contacts = {}, last_enemy_seen_t = 0.0 }
    local pending = new_pending_beat()

    prune_expired_state(state, now)
    safety.update_acoustic_contacts(state, now, ctx.acoustic_events, cfg, core)

    local cmds, rem_sup, rem_wings =
        run_balloon_phase(state, pending, now, ctx, intel, supply, air_wings, air, cfg, core)
    supply, air_wings = rem_sup, rem_wings

    local mine_cmd, sup_after_mine = run_undermine_phase(state, now, ctx, supply, safety, cfg, core)
    if mine_cmd then
        cmds[#cmds + 1] = mine_cmd
        supply = sup_after_mine
    end

    local all_reqs = gather_sorted_requests(intel, state, now, ctx, safety, cfg, core)
    local ctx_air = {
        techs = ctx.techs,
        weather = ctx.weather,
        air_wings = air_wings,
        is_offense = ctx.is_offense,
        is_assaulting = ctx.is_assaulting,
        purse_supply = ctx.purse_supply or supply,
    }
    for i = 1, #all_reqs do
        local cmd, new_sup, new_wings =
            process_one_request(all_reqs[i], state, pending, now, ctx, ctx_air, supply, air_wings, mods, cfg)
        supply, air_wings = new_sup, new_wings
        if cmd then
            cmds[#cmds + 1] = cmd
        end
    end
    return cmds
end

local function commit_artillery_receipt(state, now, c, r, cfg, core)
    local wspec = cfg.weapons[c.weapon]
    if not wspec then
        return
    end
    local ax = (type(r) == 'table' and tonumber(r.x)) or c.x
    local ay = (type(r) == 'table' and tonumber(r.y)) or c.y
    state.leases[c.gun_id] = {
        gun_id = c.gun_id,
        request_id = c.request_id,
        kind = c.request_kind or 'artillery_fire',
        weapon = wspec.id,
        locked_until_t = now + wspec.lockout_s,
        target_x = ax,
        target_y = ay,
    }
    state.recent_strikes[#state.recent_strikes + 1] = { t = now, x = ax, y = ay, weapon = wspec.id }
    if wspec.is_smoke then
        local exp = now + wspec.delay_s + wspec.duration_s
        state.smoke_clouds[#state.smoke_clouds + 1] = {
            x = ax,
            y = ay,
            radius = wspec.radius,
            start_t = now,
            expires_t = exp,
            expires_at = exp,
        }
    elseif wspec.is_gas then
        state.gas_clouds[#state.gas_clouds + 1] = {
            x = ax,
            y = ay,
            radius = wspec.radius,
            expires_at = now + wspec.delay_s + wspec.duration_s,
        }
    end
    push_log(state, now, 'fire_' .. tostring(c.weapon), c.reason, cfg, core)
end

local function commit_air_receipt(state, now, c, cfg, core)
    state.air_cooldowns[c.mission] = now
    if c.mission == 'air_superiority' then
        state.reactive_air_spend[#state.reactive_air_spend + 1] = { t = now, cost = tonumber(c.cost) or 0.0 }
    end
    if c.is_balloon_fallback == true then
        state.balloon.last_recon_fallback_t = now
    end
    push_log(state, now, 'air_' .. tostring(c.mission), c.reason, cfg, core)
end

local function commit_undermine_receipt(state, now, c, r, cfg, core)
    state.undermine_last_try_t = now
    if r.ok == true then
        state.undermine_used = true
        push_log(state, now, 'undermine_moab', c.reason, cfg, core)
        return 1
    end
    if c.trench_id ~= nil then
        state.undermine_failed_ids = state.undermine_failed_ids or {}
        state.undermine_failed_ids[c.trench_id] = true
    end
    push_log(state, now, 'undermine_rejected', r.reason or 'engine_rejected', cfg, core)
    return 0
end

-- Commit persistent leases, strikes, smoke/gas clouds, cooldowns, reactive air spend, and balloon
-- state ONLY for commands whose engine execution receipt confirmed `ok == true`.
function M.commit_results(state, now, cmds, results, cfg, core)
    if type(cmds) ~= 'table' or type(results) ~= 'table' then
        return 0
    end
    local committed = 0
    for i = 1, #cmds do
        local c = cmds[i]
        local r = results[i]
        if type(c) == 'table' and type(r) == 'table' then
            if c.kind == 'undermine_moab' then
                committed = committed + commit_undermine_receipt(state, now, c, r, cfg, core)
            elseif r.ok == true then
                if c.kind == 'artillery_fire' then
                    commit_artillery_receipt(state, now, c, r, cfg, core)
                    committed = committed + 1
                elseif c.kind == 'balloon_toggle' then
                    state.balloon.raised = c.target_raised == true
                    local act = c.target_raised and 'balloon_raise' or 'balloon_retract'
                    push_log(state, now, act, c.reason, cfg, core)
                    committed = committed + 1
                elseif c.kind == 'air_mission' then
                    commit_air_receipt(state, now, c, cfg, core)
                    committed = committed + 1
                end
            end
        end
    end
    return committed
end

return M
