-- Single-owner FireSupportDesk for the unified Battle Commander (`new-battle-commander`).
-- Owns all artillery gun leases, request arbitration, weapon matching, double-tap/split/re-aim
-- discipline, and plain SaveLoad-safe state; delegates ballistics/intel to `V2_BattleCmd_FireSafety`
-- and balloon/aircraft rules to `V2_BattleCmd_AirBalloon`. Pure `stds.v2` Lua (zero globals/require).

local M = {
    id = 'fire_support',
    version = 1,
}

local MAX_STR_LEN = 250

local function dist_fs(ax, ay, bx, by)
    return math.sqrt(((bx or 0.0) - (ax or 0.0)) ^ 2 + ((by or 0.0) - (ay or 0.0)) ^ 2)
end

local function tech_ready(techs, key)
    return key == nil or (type(techs) == 'table' and techs[key] == true)
end

local function arty_weather_blocked(weather, cfg)
    local lockouts = cfg.weather_lockouts.artillery
    if type(weather) ~= 'table' or type(lockouts) ~= 'table' then
        return false
    end
    for k in pairs(lockouts) do
        if weather[k] == true then
            return true
        end
    end
    return false
end

local function clamp_str(s)
    local out = tostring(s or '')
    return (#out > MAX_STR_LEN) and string.sub(out, 1, MAX_STR_LEN) or out
end

local function log_line(state, now, action, weapon, reason, max_hist)
    local logs = state.logs
    local cap = max_hist or 64
    if #logs >= cap then
        table.remove(logs, 1)
    end
    logs[#logs + 1] = clamp_str(
        string.format(
            't=%.1f layer=fire_support action=%s weapon=%s reason=%s',
            tonumber(now) or 0.0,
            tostring(action or 'none'),
            tostring(weapon or 'none'),
            tostring(reason or 'ok')
        )
    )
end

function M.new_state()
    return {
        leases = {},
        recent_strikes = {},
        acoustic_contacts = {},
        intel = {},
        smoke_clouds = {},
        gas_clouds = {},
        reactive_air_spend = {},
        air_cooldowns = {},
        balloon = {
            raised = false,
            last_threat_t = -999.0,
            last_recon_fallback_t = -999.0,
            lost = false,
        },
        last_enemy_seen_t = 0.0,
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
        intel = copy_plain(state.intel) or {},
        smoke_clouds = copy_plain(state.smoke_clouds) or {},
        gas_clouds = copy_plain(state.gas_clouds) or {},
        reactive_air_spend = copy_plain(state.reactive_air_spend) or {},
        air_cooldowns = copy_plain(state.air_cooldowns) or {},
        balloon = copy_plain(state.balloon) or M.new_state().balloon,
        last_enemy_seen_t = tonumber(state.last_enemy_seen_t) or 0.0,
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
    st.intel = exported.intel
    st.smoke_clouds = exported.smoke_clouds
    st.gas_clouds = exported.gas_clouds
    st.reactive_air_spend = exported.reactive_air_spend
    st.air_cooldowns = exported.air_cooldowns
    st.last_enemy_seen_t = exported.last_enemy_seen_t
    st.logs = exported.logs
    if type(exported.balloon) == 'table' then
        st.balloon.raised = exported.balloon.raised == true
        st.balloon.lost = exported.balloon.lost == true
        st.balloon.last_threat_t = tonumber(exported.balloon.last_threat_t) or -999.0
        st.balloon.last_recon_fallback_t = tonumber(exported.balloon.last_recon_fallback_t) or -999.0
    end
    return st
end

local function is_double_tap(state, now, tx, ty, cfg)
    local disc = cfg.discipline
    for i = 1, #state.recent_strikes do
        local s = state.recent_strikes[i]
        if (now - s.t) < disc.double_tap_window_s and dist_fs(s.x, s.y, tx, ty) < disc.double_tap_radius then
            return true
        end
    end
    return false
end

local function compute_heavy_split_offset(state, now, tx, ty, trench_facing_deg, safety, cfg)
    local near_hits = 0
    for i = 1, #state.recent_strikes do
        local s = state.recent_strikes[i]
        if s.weapon == 'heavy_area' and (now - s.t) < 22.0 and dist_fs(s.x, s.y, tx, ty) < 1100.0 then
            near_hits = near_hits + 1
        end
    end
    if near_hits == 0 then
        return tx, ty
    end
    local sign = (math.fmod(near_hits, 2) == 1) and 1.0 or -1.0
    local angle = math.fmod((tonumber(trench_facing_deg) or 90.0) + 90.0, 360.0)
    local off = cfg.discipline.heavy_split_offset_u or 420.0
    return tx + safety.cos_deg(angle) * off * sign, ty + safety.sin_deg(angle) * off * sign
end

local function gun_eligible(state, now, g, wspec, tx, ty, request_id)
    if not g or g.alive == false or g.battery_class ~= wspec.battery_class then
        return false, math.huge
    end
    local lease = state.leases[g.id]
    if lease ~= nil and lease.locked_until_t > now and lease.request_id ~= request_id then
        return false, math.huge
    end
    if (tonumber(g.ready_at) or 0.0) > now or g.busy == true then
        return false, math.huge
    end
    local d = dist_fs(g.x, g.y, tx, ty)
    if (wspec.min_range and d < wspec.min_range) or (wspec.max_range and d > wspec.max_range) then
        return false, d
    end
    return true, d
end

local function find_available_gun(state, now, guns, wspec, tx, ty, request_id)
    if type(guns) ~= 'table' then
        return nil
    end
    local best, best_d = nil, math.huge
    for i = 1, #guns do
        local g = guns[i]
        local ok, d = gun_eligible(state, now, g, wspec, tx, ty, request_id)
        if ok and (d < best_d or (d == best_d and best and tostring(g.id) < tostring(best.id))) then
            best, best_d = g, d
        end
    end
    return best
end

local function weapon_allowed(wspec, techs, supply, floor_supply, siege_count, weather, cfg)
    if arty_weather_blocked(weather, cfg) or not tech_ready(techs, wspec.tech) then
        return false
    end
    if wspec.requires_siege_count == true and (tonumber(siege_count) or 0) <= 0 then
        return false
    end
    local min_sup = math.max(floor_supply or cfg.discipline.min_supply_floor, wspec.min_supply or 0)
    return supply >= wspec.cost and supply >= min_sup
end

local function choose_pin_weapon(req, techs, supply, siege_cnt, weather, cfg)
    local w, disc = cfg.weapons, cfg.discipline
    if
        req.kind == 'barrage_lift'
        and req.trenched == true
        and (req.deep_lines or 1) >= 2
        and supply >= disc.plentiful_supply
        and weapon_allowed(w.rolling, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg)
    then
        return w.rolling, 'rolling_barrage_deep_lines'
    end
    if weapon_allowed(w.light_suppress, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg) then
        return w.light_suppress, 'light_suppression_efficient'
    end
    if weapon_allowed(w.heavy_area, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg) then
        return w.heavy_area, 'heavy_fallback_pin'
    end
    return nil, 'no_pin_weapon'
end

local function choose_hard_target_weapon(req, techs, supply, siege_cnt, weather, cfg)
    local w, disc = cfg.weapons, cfg.discipline
    if
        req.is_concrete == true
        and (req.cluster_size or 1) >= 2
        and supply >= w.siege.min_supply
        and weapon_allowed(w.siege, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg)
    then
        return w.siege, 'siege_hard_cluster'
    end
    if
        req.kind == 'counter_mg'
        and req.is_concrete ~= true
        and (req.nearby_enemies or 0) >= 2
        and weapon_allowed(w.light_suppress, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg)
    then
        return w.light_suppress, 'light_suppress_mg_and_cluster'
    end
    if weapon_allowed(w.heavy_area, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg) then
        return w.heavy_area, 'heavy_destruction'
    end
    if
        req.kind ~= 'anti_tank'
        and weapon_allowed(w.light_suppress, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg)
    then
        return w.light_suppress, 'light_fallback_suppress'
    end
    return nil, 'no_heavy_weapon'
end

local function choose_clump_weapon(req, techs, supply, siege_cnt, weather, cfg)
    local w, disc = cfg.weapons, cfg.discipline
    local hard = (tonumber(req.trench_tier) or 1) >= 2 or req.is_concrete == true
    if
        not hard
        and (req.cluster_size or 1) >= 2
        and supply >= disc.plentiful_supply
        and weapon_allowed(w.airburst, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg)
    then
        return w.airburst, 'airburst_open_or_basic_clump'
    end
    if weapon_allowed(w.heavy_area, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg) then
        return w.heavy_area, 'heavy_anti_clump'
    end
    if weapon_allowed(w.light_suppress, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg) then
        return w.light_suppress, 'light_anti_clump'
    end
    return nil, 'no_clump_weapon'
end

local function choose_cb_weapon(req, techs, supply, siege_cnt, weather, cfg)
    local w, disc = cfg.weapons, cfg.discipline
    if req.confirmed ~= true then
        return nil, 'unconfirmed_cb_forbidden'
    end
    if supply < 200.0 then
        return nil, 'preserve_supply_for_front'
    end
    if
        (req.cluster_size or 1) >= 2
        and supply >= w.siege.min_supply
        and weapon_allowed(w.siege, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg)
    then
        return w.siege, 'siege_confirmed_battery_cluster'
    end
    if weapon_allowed(w.heavy_area, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg) then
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

local function choose_gas_weapon(req, state, now, ctx, supply, safety, cfg)
    local ok_g, r_g = safety.evaluate_gas(
        state,
        now,
        req,
        ctx.visible_enemies,
        ctx.friendlies,
        ctx.techs,
        supply,
        ctx.enemy_filter_level or 0,
        ctx.is_assaulting == true,
        cfg
    )
    local w, disc = cfg.weapons, cfg.discipline
    local siege_cnt = ctx.siege_count or 0
    if
        ok_g and weapon_allowed(w.gas, ctx.techs, supply, disc.min_supply_floor, siege_cnt, ctx.weather, cfg)
    then
        return w.gas, r_g
    end
    return nil, r_g
end

local function choose_artillery_weapon(req, state, now, ctx, supply, safety, cfg)
    local techs, weather, siege_cnt = ctx.techs, ctx.weather, ctx.siege_count or 0
    local w, disc, kind = cfg.weapons, cfg.discipline, req.kind
    if kind == 'smoke_screen' then
        if weapon_allowed(w.smoke, techs, supply, disc.emergency_smoke_floor, siege_cnt, weather, cfg) then
            return w.smoke, 'smoke_screen_crossing'
        end
        return nil, 'smoke_unavailable'
    end
    if kind == 'counter_battery' then
        return choose_cb_weapon(req, techs, supply, siege_cnt, weather, cfg)
    end
    if kind == 'gas_anchor' then
        return choose_gas_weapon(req, state, now, ctx, supply, safety, cfg)
    end
    if kind == 'barrage_lift' or kind == 'pin_target' then
        return choose_pin_weapon(req, techs, supply, siege_cnt, weather, cfg)
    end
    if HARD_TARGET_KINDS[kind] then
        return choose_hard_target_weapon(req, techs, supply, siege_cnt, weather, cfg)
    end
    if kind == 'anti_clump' then
        return choose_clump_weapon(req, techs, supply, siege_cnt, weather, cfg)
    end
    if kind == 'counter_balloon' then
        if weapon_allowed(w.heavy_area, techs, supply, disc.min_supply_floor, siege_cnt, weather, cfg) then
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

local function check_vacated_reaim(state, now, visible_enemies, cfg)
    local reaims = {}
    local vac_d = cfg.discipline.vacate_reaim_dist_u or 650.0
    for gid, lease in pairs(state.leases) do
        if lease.locked_until_t > now and lease.target_x ~= nil and lease.kind ~= 'smoke_screen' then
            local any_near = false
            if type(visible_enemies) == 'table' then
                for i = 1, #visible_enemies do
                    local e = visible_enemies[i]
                    if e and e.visible == true and e.alive ~= false then
                        if dist_fs(e.x, e.y, lease.target_x, lease.target_y) <= vac_d then
                            any_near = true
                            break
                        end
                    end
                end
            end
            if not any_near then
                reaims[#reaims + 1] = gid
            end
        end
    end
    for i = 1, #reaims do
        state.leases[reaims[i]] = nil
        log_line(
            state,
            now,
            'reaim_release',
            tostring(reaims[i]),
            'defenders_vacated_target',
            cfg.max_log_history
        )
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
        if is_bal and e.raised ~= false then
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

local function append_quiet_recon_req(all, state, now, ctx, safety, cfg)
    local exp_cos = tonumber(ctx.expected_enemy_cos) or 0
    if exp_cos <= 0 or ctx.silent_front_target == nil then
        return
    end
    local seen_cos = 0
    for _, rec in pairs(state.intel) do
        if not safety.FIXED_KINDS[rec.kind] then
            seen_cos = seen_cos + 1
        end
    end
    local low_ratio = (seen_cos / exp_cos) < cfg.intel.accounted_mass_recon_thresh
    if low_ratio and (now - state.last_enemy_seen_t) >= cfg.intel.silent_front_recon_s then
        all[#all + 1] = {
            id = 'auto_recon_quiet',
            kind = 'recon',
            x = ctx.silent_front_target.x,
            y = ctx.silent_front_target.y,
        }
    end
end

local function gather_sorted_requests(state, now, ctx, safety, cfg)
    local all = {}
    if type(ctx.requests) == 'table' then
        for i = 1, #ctx.requests do
            local r = ctx.requests[i]
            if type(r) == 'table' and r.kind ~= nil then
                all[#all + 1] = r
            end
        end
    end
    append_enemy_balloon_reqs(all, ctx.visible_enemies)
    local cb = safety.build_counter_battery_requests(state, now, cfg)
    for i = 1, #cb do
        all[#all + 1] = cb[i]
    end
    append_quiet_recon_req(all, state, now, ctx, safety, cfg)
    local prios = cfg.priorities
    table.sort(all, function(a, b)
        local pa = a.priority or prios[a.kind] or 99
        local pb = b.priority or prios[b.kind] or 99
        if pa ~= pb then
            return pa < pb
        end
        return tostring(a.id or '') < tostring(b.id or '')
    end)
    return all
end

local function has_visible_enemy_near(visible_enemies, x, y, radius)
    if type(visible_enemies) ~= 'table' then
        return false
    end
    for i = 1, #visible_enemies do
        local ee = visible_enemies[i]
        if ee and ee.visible == true and ee.alive ~= false and dist_fs(ee.x, ee.y, x, y) <= radius then
            return true
        end
    end
    return false
end

local function resolve_smoke_aim(req, state, now, facing, safety, cfg)
    local mx = (req.crossing_from.x + req.crossing_to.x) * 0.5
    local my = (req.crossing_from.y + req.crossing_to.y) * 0.5
    local margin = cfg.discipline.smoke_reapply_margin_s
    if safety.ray_already_smoked(state, now, req.watcher.x, req.watcher.y, mx, my, margin) then
        return false, req.x, req.y, facing, 'ray_already_smoked'
    end
    local sx, sy, ok_s = safety.compute_smoke_point(req.watcher, req.crossing_from, req.crossing_to, cfg)
    return ok_s, sx, sy, facing, ok_s and 'smoke_blocks_watcher_ray' or 'invalid_smoke_geometry'
end

local function resolve_lift_aim(req, wspec, facing, ctx, safety, cfg)
    local lift = safety.compute_barrage_lift(req.vanguard, req, wspec, req.eff_speed, cfg)
    if lift.action == 'hold' then
        return false, req.x, req.y, facing, lift.reason
    end
    if lift.action == 'lift' then
        if not has_visible_enemy_near(ctx.visible_enemies, lift.aim_x, lift.aim_y, wspec.radius or 1200.0) then
            return false, req.x, req.y, facing, 'lifted_cease_fire_infantry_arriving'
        end
    end
    local out_facing = facing
    if wspec.id == 'rolling' then
        out_facing = safety.rolling_facing_deg(lift.aim_x - req.vanguard.x, lift.aim_y - req.vanguard.y)
    end
    return true, lift.aim_x, lift.aim_y, out_facing, lift.reason
end

local function resolve_artillery_aim(req, wspec, reason, state, now, ctx, safety, cfg)
    local tx, ty = req.x, req.y
    local facing = tonumber(req.facing) or 0.0
    if req.kind == 'smoke_screen' and req.watcher and req.crossing_from and req.crossing_to then
        return resolve_smoke_aim(req, state, now, facing, safety, cfg)
    end
    if req.kind == 'barrage_lift' and req.vanguard then
        local ok_l, lx, ly, lf, lr = resolve_lift_aim(req, wspec, facing, ctx, safety, cfg)
        if not ok_l then
            return false, lx, ly, lf, lr
        end
        tx, ty, facing, reason = lx, ly, lf, lr
    elseif wspec.id == 'heavy_area' and req.trench_facing ~= nil then
        tx, ty = compute_heavy_split_offset(state, now, tx, ty, req.trench_facing, safety, cfg)
    end
    if not wspec.is_smoke and is_double_tap(state, now, tx, ty, cfg) then
        return false, tx, ty, facing, 'prevented_double_tap'
    end
    if not safety.check_friendly_fire(wspec, tx, ty, ctx.friendlies, cfg, facing) then
        return false, tx, ty, facing, 'blocked_friendly_fire'
    end
    return true, tx, ty, facing, reason
end

local function record_artillery_fire(state, now, gun, wspec, req, tx, ty, facing, reason, cfg)
    state.leases[gun.id] = {
        gun_id = gun.id,
        request_id = req.id,
        kind = req.kind,
        weapon = wspec.id,
        locked_until_t = now + wspec.lockout_s,
        target_x = tx,
        target_y = ty,
    }
    state.recent_strikes[#state.recent_strikes + 1] = { t = now, x = tx, y = ty, weapon = wspec.id }
    if wspec.is_smoke then
        state.smoke_clouds[#state.smoke_clouds + 1] = {
            x = tx,
            y = ty,
            radius = wspec.radius,
            expires_at = now + wspec.delay_s + wspec.duration_s,
        }
    elseif wspec.is_gas then
        state.gas_clouds[#state.gas_clouds + 1] = {
            x = tx,
            y = ty,
            radius = wspec.radius,
            expires_at = now + wspec.delay_s + wspec.duration_s,
        }
    end
    log_line(state, now, 'fire_' .. req.kind, wspec.id, reason, cfg.max_log_history)
    return {
        kind = 'artillery_fire',
        gun_id = gun.id,
        weapon = wspec.id,
        ability = wspec.ability,
        x = tx,
        y = ty,
        facing = facing,
        cost = wspec.cost,
        request_id = req.id,
        reason = reason,
    }
end

local function dispatch_artillery_or_fallback(req, state, now, ctx, ctx_air, supply, air_wings, mods, cfg)
    local safety, air = mods.safety, mods.air
    local wspec, reason = choose_artillery_weapon(req, state, now, ctx, supply, safety, cfg)
    if not wspec then
        return nil, supply, air_wings
    end
    local ok_aim, tx, ty, facing, aim_reason =
        resolve_artillery_aim(req, wspec, reason, state, now, ctx, safety, cfg)
    if not ok_aim then
        log_line(state, now, 'hold_' .. req.kind, wspec.id, aim_reason, cfg.max_log_history)
        return nil, supply, air_wings
    end
    local gun = find_available_gun(state, now, ctx.guns, wspec, tx, ty, req.id)
    if gun then
        local cmd = record_artillery_fire(state, now, gun, wspec, req, tx, ty, facing, aim_reason, cfg)
        return cmd, math.max(0.0, supply - wspec.cost), air_wings
    end
    if air and ctx.is_offense == true and (req.kind == 'counter_mg' or req.kind == 'anti_tank') then
        ctx_air.air_wings = air_wings
        local bcmd = air.try_air_mission(req, state, now, ctx_air, supply, cfg)
        if bcmd then
            log_line(state, now, 'air_fallback', bcmd.mission, bcmd.reason, cfg.max_log_history)
            return bcmd, math.max(0.0, supply - bcmd.cost), math.max(0, air_wings - 1)
        end
    end
    return nil, supply, air_wings
end

local AIR_PRIMARY_KINDS = { counter_balloon = true, air_intercept = true, recon = true, trench_harass = true }
local AIR_ONLY_KINDS = { air_intercept = true, recon = true, trench_harass = true }
local FOG_EXEMPT_KINDS = { smoke_screen = true, recon = true, air_intercept = true }

local function process_one_request(req, state, now, ctx, ctx_air, supply, air_wings, mods, cfg)
    local fog_exempt = FOG_EXEMPT_KINDS[req.kind] == true or req.revealed_work == true or req.confirmed == true
    if not fog_exempt and req.visible == false then
        log_line(state, now, 'skip', 'none', 'fog_unseen_target', cfg.max_log_history)
        return nil, supply, air_wings
    end
    if mods.air and AIR_PRIMARY_KINDS[req.kind] then
        ctx_air.air_wings = air_wings
        local acmd = mods.air.try_air_mission(req, state, now, ctx_air, supply, cfg)
        if acmd then
            log_line(state, now, 'air_dispatch', acmd.mission, acmd.reason, cfg.max_log_history)
            return acmd, math.max(0.0, supply - acmd.cost), math.max(0, air_wings - 1)
        end
        if AIR_ONLY_KINDS[req.kind] then
            return nil, supply, air_wings
        end
    end
    return dispatch_artillery_or_fallback(req, state, now, ctx, ctx_air, supply, air_wings, mods, cfg)
end

-- Single FireSupportDesk arbitration beat. `mods` supplies `{ safety = FireSafety, air = AirBalloon }`.
function M.step_desk(state, ctx, cfg, mods)
    local safety, air = mods.safety, mods.air
    local now = tonumber(ctx.now) or 0.0
    local supply = tonumber(ctx.supply) or 0.0
    local air_wings = tonumber(ctx.air_wings) or 0
    local cmds = {}

    prune_expired_state(state, now)
    safety.update_intel(state, now, ctx.visible_enemies, ctx.observers, ctx.acoustic_events, cfg)
    check_vacated_reaim(state, now, ctx.visible_enemies, cfg)

    local bcmds = air
            and air.step_balloon(
                state,
                now,
                ctx.balloon,
                ctx.enemy_aircraft,
                ctx.friendly_aa,
                air_wings,
                supply,
                ctx.purse_supply or supply,
                ctx.techs,
                ctx.weather,
                cfg
            )
        or {}
    for i = 1, #bcmds do
        local c = bcmds[i]
        cmds[#cmds + 1] = c
        supply = c.cost and math.max(0.0, supply - c.cost) or supply
        air_wings = (c.kind == 'air_mission') and math.max(0, air_wings - 1) or air_wings
    end

    local all_reqs = gather_sorted_requests(state, now, ctx, safety, cfg)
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
            process_one_request(all_reqs[i], state, now, ctx, ctx_air, supply, air_wings, mods, cfg)
        supply, air_wings = new_sup, new_wings
        if cmd then
            cmds[#cmds + 1] = cmd
        end
    end
    return cmds
end

return M
