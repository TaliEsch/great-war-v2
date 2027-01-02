-- Observation balloon lifecycle and weather-gated aircraft mission arbitration.
-- Non-mutating planning: state commits (`air_cooldowns`, `reactive_air_spend`, `balloon.raised`,
-- `last_recon_fallback_t`) happen ONLY on confirmed execution receipts in `FireSupport.commit_results`.
-- Reuses `V2_BattleCmd_Core` for geometry, tech, and weather helpers. Pure `stds.v2` Lua.

local M = {
    id = 'air_balloon',
    version = 2,
}

function M.can_spend_reactive_air(state, pending, now, cost, purse_supply, cfg)
    local win = cfg.balloon.reactive_air_window_s or 180.0
    local total = (type(pending) == 'table' and tonumber(pending.reactive_air_cost)) or 0.0
    local list = state.reactive_air_spend
    for i = #list, 1, -1 do
        if (now - list[i].t) > win then
            table.remove(list, i)
        else
            total = total + list[i].cost
        end
    end
    local cap = (tonumber(purse_supply) or 0.0) * (cfg.balloon.reactive_air_purse_cap_frac or 0.25)
    return (total + cost) <= cap
end

local function air_cd_ready(state, pending, key, now, cd_s)
    local last_c = state.air_cooldowns[key] or -999.0
    local last_p = (type(pending) == 'table' and pending.air_cooldowns and pending.air_cooldowns[key]) or -999.0
    return (now - math.max(last_c, last_p)) >= (cd_s or 30.0)
end

local function reserve_pending_air(pending, key, now, cost)
    if type(pending) ~= 'table' then
        return
    end
    pending.air_cooldowns = pending.air_cooldowns or {}
    pending.air_cooldowns[key] = now
    if key == 'air_superiority' then
        pending.reactive_air_cost = (pending.reactive_air_cost or 0.0) + (tonumber(cost) or 0.0)
    end
end

local function count_balloon_threats(balloon_info, enemy_aircraft, bcfg, core)
    local threats, tx, ty = 0, balloon_info.x, balloon_info.y
    if type(enemy_aircraft) ~= 'table' then
        return 0, tx, ty
    end
    for i = 1, #enemy_aircraft do
        local ea = enemy_aircraft[i]
        if ea and ea.alive ~= false and bcfg.retract_triggers[ea.role] == true then
            if core.dist(ea.x, ea.y, balloon_info.x, balloon_info.y) <= bcfg.retract_threat_radius then
                threats = threats + 1
                tx, ty = ea.x, ea.y
            end
        end
    end
    return threats, tx, ty
end

local function count_covering_aa(balloon_info, friendly_aa, radius, core)
    local cnt = 0
    if type(friendly_aa) ~= 'table' then
        return 0
    end
    for i = 1, #friendly_aa do
        local aa = friendly_aa[i]
        if aa and aa.alive ~= false and aa.suppressed ~= true then
            if core.dist(aa.x, aa.y, balloon_info.x, balloon_info.y) <= radius then
                cnt = cnt + 1
            end
        end
    end
    return cnt
end

local function resolve_recon_fallback_xy(balloon_info, silent_front_target, intel)
    if type(balloon_info) == 'table' and balloon_info.front_x ~= nil and balloon_info.front_y ~= nil then
        return balloon_info.front_x, balloon_info.front_y
    end
    if
        type(silent_front_target) == 'table'
        and silent_front_target.x ~= nil
        and silent_front_target.y ~= nil
    then
        return silent_front_target.x, silent_front_target.y
    end
    local contacts = type(intel) == 'table' and type(intel.contacts) == 'table' and intel.contacts or {}
    local sx, sy, n = 0.0, 0.0, 0
    for _, c in pairs(contacts) do
        if c and c.x ~= nil and c.y ~= nil then
            sx = sx + c.x
            sy = sy + c.y
            n = n + 1
        end
    end
    if n > 0 then
        return sx / n, sy / n
    end
    return nil, nil
end

local function lost_recon_ready(state, pending, now, opts, air_locked, cfg, core)
    local bcfg, bstate = cfg.balloon, state.balloon
    if
        not bstate.lost
        or air_locked
        or (now - bstate.last_recon_fallback_t) < bcfg.recon_fallback_interval_s
    then
        return false
    end
    local rspec = cfg.aircraft.recon
    if (tonumber(opts.air_wings) or 0) <= 0 or not core.has_tech(opts.techs, rspec.tech) then
        return false
    end
    if (tonumber(opts.supply) or 0.0) < (rspec.cost + cfg.discipline.min_supply_floor) then
        return false
    end
    return air_cd_ready(state, pending, 'recon', now, rspec.cooldown_s)
end

local function step_lost_balloon_fallback(state, pending, now, opts, air_locked, cfg, core)
    local bstate = state.balloon
    local balloon_info = opts.balloon
    if
        bstate.seen_alive == true
        or (balloon_info and balloon_info.exists == true and balloon_info.alive == false)
    then
        bstate.lost = true
    end
    bstate.raised = false
    if not lost_recon_ready(state, pending, now, opts, air_locked, cfg, core) then
        return {}
    end
    local rx, ry = resolve_recon_fallback_xy(balloon_info, opts.silent_front_target, opts.intel)
    if rx == nil or ry == nil then
        return {}
    end
    local rspec = cfg.aircraft.recon
    reserve_pending_air(pending, 'recon', now, rspec.cost)
    return {
        {
            kind = 'air_mission',
            mission = 'recon',
            role = rspec.role,
            x = rx,
            y = ry,
            cost = rspec.cost,
            is_balloon_fallback = true,
            reason = 'balloon_lost_recon_fallback',
        },
    }
end

local function try_balloon_fighter_cover(state, pending, now, opts, threat_x, threat_y, air_locked, cfg, core)
    local fspec = cfg.aircraft.air_superiority
    if air_locked or (tonumber(opts.air_wings) or 0) <= 0 or not core.has_tech(opts.techs, fspec.tech) then
        return nil
    end
    if
        not air_cd_ready(state, pending, 'air_superiority', now, fspec.cooldown_s)
        or (tonumber(opts.supply) or 0.0) < (fspec.cost + cfg.discipline.min_supply_floor)
    then
        return nil
    end
    if not M.can_spend_reactive_air(state, pending, now, fspec.cost, opts.purse_supply, cfg) then
        return nil
    end
    reserve_pending_air(pending, 'air_superiority', now, fspec.cost)
    return {
        kind = 'air_mission',
        mission = 'air_superiority',
        role = fspec.role,
        x = (opts.balloon.x + threat_x) * 0.5,
        y = (opts.balloon.y + threat_y) * 0.5,
        cost = fspec.cost,
        reason = 'protect_balloon_and_front',
    }
end

-- Balloon lifecycle: retract on buster/fighter within 5000 u (never Recon), AA screens single
-- sorties first, cap reactive fighters <= 25% purse/3 min, re-raise 20 s after clear.
function M.step_balloon(state, pending, now, opts, cfg, core)
    local air_locked = core.weather_locked(opts.weather, cfg.weather_lockouts.air)
    local balloon_info = opts.balloon
    if not balloon_info or balloon_info.exists ~= true or balloon_info.alive == false then
        return step_lost_balloon_fallback(state, pending, now, opts, air_locked, cfg, core)
    end
    local bcfg, bstate = cfg.balloon, state.balloon
    bstate.seen_alive = true
    bstate.lost = false
    bstate.raised = balloon_info.raised == true
    local fog_locked = core.weather_locked(opts.weather, cfg.weather_lockouts.balloon)
    local threats, tx, ty = count_balloon_threats(balloon_info, opts.enemy_aircraft, bcfg, core)
    local cmds = {}
    if threats > 0 then
        bstate.last_threat_t = now
        if bstate.raised then
            cmds[#cmds + 1] = {
                kind = 'balloon_toggle',
                balloon_id = balloon_info.id,
                target_raised = false,
                reason = 'hostile_buster_or_fighter_within_5000u',
            }
        end
        local aa_cnt = count_covering_aa(balloon_info, opts.friendly_aa, bcfg.aa_screen_radius, core)
        if aa_cnt == 0 or threats > bcfg.aa_max_single_sorties then
            local fcmd = try_balloon_fighter_cover(state, pending, now, opts, tx, ty, air_locked, cfg, core)
            if fcmd then
                cmds[#cmds + 1] = fcmd
            end
        end
        return cmds
    end
    if not bstate.raised and not fog_locked and (now - bstate.last_threat_t) >= bcfg.reraise_clear_delay_s then
        cmds[#cmds + 1] = {
            kind = 'balloon_toggle',
            balloon_id = balloon_info.id,
            target_raised = true,
            reason = 'airspace_clear_raise_balloon',
        }
    end
    return cmds
end

local DIRECT_AIR_MISSIONS = {
    counter_balloon = 'balloon_busting',
    air_intercept = 'air_superiority',
    recon = 'recon',
}

local BOMBING_ELIGIBLE = {
    counter_mg = true,
    anti_tank = true,
    counter_battery = true,
}

local function pick_air_mission_key(req, is_offense, is_assaulting)
    local direct = DIRECT_AIR_MISSIONS[req.kind]
    if direct then
        return direct
    end
    if req.kind == 'trench_harass' and is_offense then
        local soft = (tonumber(req.trench_tier) or 1) <= 1 and req.is_concrete ~= true
        return soft and 'harassment' or nil
    end
    if BOMBING_ELIGIBLE[req.kind] and is_offense and is_assaulting then
        local hard_or_armor = req.is_concrete == true or req.is_tank == true or req.kind == 'anti_tank'
        return hard_or_armor and 'bombing_run' or nil
    end
    return nil
end

local function air_mission_eligible(key, spec, state, pending, now, ctx_air, supply, cfg, core)
    if not spec or not core.has_tech(ctx_air.techs, spec.tech) then
        return false
    end
    if spec.offense_only == true and ctx_air.is_offense ~= true then
        return false
    end
    if not air_cd_ready(state, pending, key, now, spec.cooldown_s) then
        return false
    end
    local min_s = math.max(spec.min_supply or 0, spec.cost + cfg.discipline.min_supply_floor)
    if supply < min_s then
        return false
    end
    local purse = ctx_air.purse_supply or supply
    if
        key == 'air_superiority' and not M.can_spend_reactive_air(state, pending, now, spec.cost, purse, cfg)
    then
        return false
    end
    return true
end

-- Arbitrate one aircraft mission request without mutating persistent state before confirmation.
function M.try_air_mission(req, state, pending, now, ctx_air, supply, cfg, core)
    if
        (tonumber(ctx_air.air_wings) or 0) <= 0
        or core.weather_locked(ctx_air.weather, cfg.weather_lockouts.air)
    then
        return nil
    end
    local key = pick_air_mission_key(req, ctx_air.is_offense == true, ctx_air.is_assaulting == true)
    local spec = key and cfg.aircraft[key] or nil
    if
        not key
        or not spec
        or not air_mission_eligible(key, spec, state, pending, now, ctx_air, supply, cfg, core)
    then
        return nil
    end
    reserve_pending_air(pending, key, now, spec.cost)
    return {
        kind = 'air_mission',
        mission = key,
        role = spec.role,
        x = req.x,
        y = req.y,
        cost = spec.cost,
        request_id = req.id,
        reason = 'air_' .. key .. '_for_' .. req.kind,
    }
end

return M
