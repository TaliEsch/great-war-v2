-- Observation balloon lifecycle and weather-gated aircraft mission arbitration.
-- Pure `stds.v2` Lua: zero globals, zero `require`, zero RNG, deterministic.

local M = {
    id = 'air_balloon',
    version = 1,
}

local function dist_ab(ax, ay, bx, by)
    return math.sqrt(((bx or 0.0) - (ax or 0.0)) ^ 2 + ((by or 0.0) - (ay or 0.0)) ^ 2)
end

local function has_air_tech(techs, key)
    return key == nil or (type(techs) == 'table' and techs[key] == true)
end

local function weather_locked(weather, lockouts)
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

local function push_log(state, now, action, weapon, reason, max_hist)
    local logs = state.logs
    local cap = max_hist or 64
    if #logs >= cap then
        table.remove(logs, 1)
    end
    local line = string.format(
        't=%.1f layer=fire_support action=%s weapon=%s reason=%s',
        tonumber(now) or 0.0,
        tostring(action or 'none'),
        tostring(weapon or 'none'),
        tostring(reason or 'ok')
    )
    logs[#logs + 1] = (#line > 250) and string.sub(line, 1, 250) or line
end

function M.can_spend_reactive_air(state, now, cost, purse_supply, cfg)
    local win = cfg.balloon.reactive_air_window_s or 180.0
    local total = 0.0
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

local function count_balloon_threats(balloon_info, enemy_aircraft, bcfg)
    local threats, tx, ty = 0, balloon_info.x, balloon_info.y
    if type(enemy_aircraft) ~= 'table' then
        return 0, tx, ty
    end
    for i = 1, #enemy_aircraft do
        local ea = enemy_aircraft[i]
        if ea and ea.alive ~= false and bcfg.retract_triggers[ea.role] == true then
            if dist_ab(ea.x, ea.y, balloon_info.x, balloon_info.y) <= bcfg.retract_threat_radius then
                threats = threats + 1
                tx, ty = ea.x, ea.y
            end
        end
    end
    return threats, tx, ty
end

local function count_covering_aa(balloon_info, friendly_aa, radius)
    local cnt = 0
    if type(friendly_aa) ~= 'table' then
        return 0
    end
    for i = 1, #friendly_aa do
        local aa = friendly_aa[i]
        if aa and aa.alive ~= false and aa.suppressed ~= true then
            if dist_ab(aa.x, aa.y, balloon_info.x, balloon_info.y) <= radius then
                cnt = cnt + 1
            end
        end
    end
    return cnt
end

local function step_lost_balloon_fallback(state, now, balloon_info, air_wings, supply, techs, air_locked, cfg)
    local bcfg, bstate = cfg.balloon, state.balloon
    if balloon_info and balloon_info.exists == true and balloon_info.alive == false then
        bstate.lost = true
    end
    bstate.raised = false
    if
        not bstate.lost
        or air_locked
        or (now - bstate.last_recon_fallback_t) < bcfg.recon_fallback_interval_s
    then
        return {}
    end
    local rspec = cfg.aircraft.recon
    if (tonumber(air_wings) or 0) <= 0 or not has_air_tech(techs, rspec.tech) then
        return {}
    end
    if supply < (rspec.cost + cfg.discipline.min_supply_floor) then
        return {}
    end
    bstate.last_recon_fallback_t = now
    push_log(state, now, 'air_recon', 'recon', 'balloon_lost_recon_fallback', cfg.max_log_history)
    return {
        {
            kind = 'air_mission',
            mission = 'recon',
            role = rspec.role,
            x = (balloon_info and balloon_info.front_x) or 0.0,
            y = (balloon_info and balloon_info.front_y) or 0.0,
            cost = rspec.cost,
            reason = 'balloon_lost_recon_fallback',
        },
    }
end

local function try_balloon_fighter_cover(
    state,
    now,
    balloon_info,
    threat_x,
    threat_y,
    air_wings,
    supply,
    purse_supply,
    techs,
    air_locked,
    cfg
)
    local fspec = cfg.aircraft.air_superiority
    local f_cd = state.air_cooldowns.air_superiority or -999.0
    if air_locked or (tonumber(air_wings) or 0) <= 0 or not has_air_tech(techs, fspec.tech) then
        return nil
    end
    if (now - f_cd) < fspec.cooldown_s or supply < (fspec.cost + cfg.discipline.min_supply_floor) then
        return nil
    end
    if not M.can_spend_reactive_air(state, now, fspec.cost, purse_supply, cfg) then
        return nil
    end
    state.air_cooldowns.air_superiority = now
    state.reactive_air_spend[#state.reactive_air_spend + 1] = { t = now, cost = fspec.cost }
    push_log(state, now, 'air_intercept', 'air_superiority', 'protect_balloon_and_front', cfg.max_log_history)
    return {
        kind = 'air_mission',
        mission = 'air_superiority',
        role = fspec.role,
        x = (balloon_info.x + threat_x) * 0.5,
        y = (balloon_info.y + threat_y) * 0.5,
        cost = fspec.cost,
        reason = 'protect_balloon_and_front',
    }
end

-- Balloon lifecycle: retract on buster/fighter within 5000 u (never Recon), AA screens single
-- sorties first, cap reactive fighters <= 25% purse/3 min, re-raise 20 s after clear.
function M.step_balloon(
    state,
    now,
    balloon_info,
    enemy_aircraft,
    friendly_aa,
    air_wings,
    supply,
    purse_supply,
    techs,
    weather,
    cfg
)
    local air_locked = weather_locked(weather, cfg.weather_lockouts.air)
    if not balloon_info or balloon_info.exists ~= true or balloon_info.alive == false then
        return step_lost_balloon_fallback(state, now, balloon_info, air_wings, supply, techs, air_locked, cfg)
    end
    local bcfg, bstate = cfg.balloon, state.balloon
    local fog_locked = weather_locked(weather, cfg.weather_lockouts.balloon)
    bstate.raised = balloon_info.raised == true
    local threats, tx, ty = count_balloon_threats(balloon_info, enemy_aircraft, bcfg)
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
            bstate.raised = false
            push_log(state, now, 'balloon_retract', 'balloon', 'hostile_buster_or_fighter', cfg.max_log_history)
        end
        local aa_cnt = count_covering_aa(balloon_info, friendly_aa, bcfg.aa_screen_radius)
        if aa_cnt == 0 or threats > bcfg.aa_max_single_sorties then
            local fcmd = try_balloon_fighter_cover(
                state,
                now,
                balloon_info,
                tx,
                ty,
                air_wings,
                supply,
                purse_supply,
                techs,
                air_locked,
                cfg
            )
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
        bstate.raised = true
        push_log(state, now, 'balloon_raise', 'balloon', 'airspace_clear', cfg.max_log_history)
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

local function air_mission_eligible(key, spec, state, now, ctx_air, supply, cfg)
    if not spec or not has_air_tech(ctx_air.techs, spec.tech) then
        return false
    end
    if spec.offense_only == true and ctx_air.is_offense ~= true then
        return false
    end
    if (now - (state.air_cooldowns[key] or -999.0)) < (spec.cooldown_s or 30.0) then
        return false
    end
    local min_s = math.max(spec.min_supply or 0, spec.cost + cfg.discipline.min_supply_floor)
    if supply < min_s then
        return false
    end
    local purse = ctx_air.purse_supply or supply
    if key == 'air_superiority' and not M.can_spend_reactive_air(state, now, spec.cost, purse, cfg) then
        return false
    end
    return true
end

-- Arbitrate one aircraft mission request under weather, tech, cooldown, and purse-cap gates.
function M.try_air_mission(req, state, now, ctx_air, supply, cfg)
    if (tonumber(ctx_air.air_wings) or 0) <= 0 or weather_locked(ctx_air.weather, cfg.weather_lockouts.air) then
        return nil
    end
    local key = pick_air_mission_key(req, ctx_air.is_offense == true, ctx_air.is_assaulting == true)
    local spec = key and cfg.aircraft[key] or nil
    if not key or not spec or not air_mission_eligible(key, spec, state, now, ctx_air, supply, cfg) then
        return nil
    end
    state.air_cooldowns[key] = now
    if key == 'air_superiority' then
        state.reactive_air_spend[#state.reactive_air_spend + 1] = { t = now, cost = spec.cost }
    end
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
