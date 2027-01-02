-- Combined-arms tank coordination and anti-tank defence for the unified Battle Commander.
-- Pure `stds.v2` Lua: zero globals, zero `require`, fog-strict, deterministic.
-- Tank movement orders return to the commander for UnitRegistry-owned execution; fire requests
-- feed into FireSupportDesk (zero second unit order path).

local M = {
    id = 'tank_coord',
    version = 1,
}

local function dist_2d(ax, ay, bx, by)
    local dx = (bx or 0.0) - (ax or 0.0)
    local dy = (by or 0.0) - (ay or 0.0)
    return math.sqrt(dx * dx + dy * dy)
end

-- Pure-Lua atan2 in degrees (<0.25 deg max error) using only stds.v2 math ops.
local function bearing_deg(dy, dx)
    local ax = math.abs(dx)
    local ay = math.abs(dy)
    if ax < 1e-9 and ay < 1e-9 then
        return 0.0
    end
    local deg
    if ax >= ay then
        local z = ay / ax
        deg = 45.0 * z + z * (1.0 - z) * (14.0 + 3.83 * z)
    else
        local z = ax / ay
        deg = 90.0 - (45.0 * z + z * (1.0 - z) * (14.0 + 3.83 * z))
    end
    if dx < 0.0 then
        deg = 180.0 - deg
    end
    if dy < 0.0 then
        deg = 360.0 - deg
    end
    return math.fmod(deg + 360.0, 360.0)
end

local function angle_delta_deg(a, b)
    local d = math.fmod(a - b + 540.0, 360.0) - 180.0
    return math.abs(d)
end

-- True when (x, y) lies inside a spotted, unsuppressed enemy AT gun's firing arc + safety margin.
function M.in_at_gun_danger(x, y, at_gun, cfg)
    if not at_gun or at_gun.alive == false or at_gun.visible ~= true or at_gun.suppressed == true then
        return false, math.huge
    end
    local tcfg = cfg.tanks
    local is_fort = at_gun.is_fort == true
    local base_r = tonumber(at_gun.range_u)
        or (is_fort and tcfg.fort_cannon_range_u or tcfg.field_cannon_range_u)
    local half_arc = tonumber(at_gun.half_arc_deg)
        or (is_fort and tcfg.fort_cannon_half_arc_deg or tcfg.field_cannon_half_arc_deg)
    local d = dist_2d(at_gun.x, at_gun.y, x, y)
    if d > (base_r + tcfg.at_avoid_margin_u) then
        return false, d
    end
    if half_arc >= 180.0 or d <= 1.0 then
        return true, d
    end
    local brg = bearing_deg(y - at_gun.y, x - at_gun.x)
    local facing = math.fmod((tonumber(at_gun.facing) or 0.0) + 360.0, 360.0)
    return angle_delta_deg(brg, facing) <= (half_arc + 5.0), d
end

local function find_blocking_at_gun(x, y, target_x, target_y, at_guns, cfg)
    if type(at_guns) ~= 'table' then
        return nil
    end
    local pts = {
        { x = x, y = y },
        { x = (x + target_x) * 0.5, y = (y + target_y) * 0.5 },
        { x = target_x, y = target_y },
    }
    for i = 1, #at_guns do
        local g = at_guns[i]
        for p = 1, #pts do
            if M.in_at_gun_danger(pts[p].x, pts[p].y, g, cfg) then
                return g
            end
        end
    end
    return nil
end

local function escort_status(tank, escorts, axis_target)
    if type(escorts) ~= 'table' or #escorts == 0 then
        return { count = 0, fit = 0, pinned = 0, lead_u = math.huge, cx = tank.x, cy = tank.y }
    end
    local sx, sy, cnt, fit, pinned = 0.0, 0.0, 0, 0, 0
    for i = 1, #escorts do
        local e = escorts[i]
        if e and e.alive ~= false and not e.is_tank and not e.is_artillery and not e.is_aircraft then
            cnt = cnt + 1
            sx = sx + (e.x or 0.0)
            sy = sy + (e.y or 0.0)
            if e.suppressed == true then
                pinned = pinned + 1
            else
                fit = fit + 1
            end
        end
    end
    if cnt == 0 then
        return { count = 0, fit = 0, pinned = 0, lead_u = math.huge, cx = tank.x, cy = tank.y }
    end
    local cx, cy = sx / cnt, sy / cnt
    local d_esc = dist_2d(cx, cy, axis_target.x, axis_target.y)
    local d_tk = dist_2d(tank.x, tank.y, axis_target.x, axis_target.y)
    return { count = cnt, fit = fit, pinned = pinned, lead_u = d_esc - d_tk, cx = cx, cy = cy }
end

local function standoff_point(origin_x, origin_y, target_x, target_y, standoff_u)
    local dx = origin_x - target_x
    local dy = origin_y - target_y
    local d = math.max(1.0, math.sqrt(dx * dx + dy * dy))
    return target_x + (dx / d) * standoff_u, target_y + (dy / d) * standoff_u
end

local function build_at_avoid_decision(tk, esc, blocking_at, tcfg, at_req_emitted, fire_reqs)
    local safe_r = (blocking_at.range_u or tcfg.fort_cannon_range_u) + tcfg.at_avoid_margin_u + 150.0
    local sx, sy = standoff_point(esc.cx, esc.cy, blocking_at.x, blocking_at.y, safe_r)
    if not at_req_emitted[blocking_at.id] then
        at_req_emitted[blocking_at.id] = true
        fire_reqs[#fire_reqs + 1] = {
            id = 'tank_clear_at_' .. tostring(blocking_at.id),
            kind = 'counter_mg',
            x = blocking_at.x,
            y = blocking_at.y,
            visible = true,
            is_structure = true,
            is_concrete = blocking_at.is_concrete == true or blocking_at.is_fort == true,
        }
    end
    return {
        tank_id = tk.id,
        action = 'hold_outside_at',
        x = sx,
        y = sy,
        reason = 'avoid_spotted_unsuppressed_at_gun',
    }
end

local function build_pinned_standoff_decision(tk, esc, target, mgs, tcfg, state_flags, fire_reqs)
    local sx, sy = standoff_point(tk.x, tk.y, target.x, target.y, tcfg.standoff_min_u)
    local fire_tgt = mgs[1]
    if not state_flags.smoke_emitted and fire_tgt then
        state_flags.smoke_emitted = true
        fire_reqs[#fire_reqs + 1] = {
            id = 'tank_smoke_pinned_' .. tostring(fire_tgt.id),
            kind = 'smoke_screen',
            x = fire_tgt.x,
            y = fire_tgt.y,
            watcher = { x = fire_tgt.x, y = fire_tgt.y },
            crossing_from = { x = esc.cx, y = esc.cy },
            crossing_to = { x = target.x, y = target.y },
        }
    end
    return {
        tank_id = tk.id,
        action = 'standoff_suppress',
        x = sx,
        y = sy,
        target_id = fire_tgt and fire_tgt.id or nil,
        reason = 'escorts_pinned_halt_standoff',
    }
end

local function step_one_attack_tank(tk, ctx, cfg, at_req_emitted, state_flags, fire_reqs)
    local tcfg = cfg.tanks
    local target = ctx.axis_target
    local esc = escort_status(tk, ctx.escorts or {}, target)
    local blocking_at = find_blocking_at_gun(tk.x, tk.y, target.x, target.y, ctx.spotted_at_guns or {}, cfg)
    if blocking_at ~= nil then
        return build_at_avoid_decision(tk, esc, blocking_at, tcfg, at_req_emitted, fire_reqs)
    end
    if esc.count == 0 then
        return {
            tank_id = tk.id,
            action = 'hold_await_infantry',
            x = tk.x,
            y = tk.y,
            reason = 'zero_infantry_escorts_no_solo_charge',
        }
    end
    if esc.fit == 0 and esc.pinned > 0 then
        return build_pinned_standoff_decision(
            tk,
            esc,
            target,
            ctx.spotted_mgs or {},
            tcfg,
            state_flags,
            fire_reqs
        )
    end
    if esc.lead_u > tcfg.max_lead_over_escort_u then
        return {
            tank_id = tk.id,
            action = 'leash_wait',
            x = tk.x,
            y = tk.y,
            reason = 'leash_exceeded_wait_for_wave1',
        }
    end
    local adv_x, adv_y = target.x, target.y
    local reason = 'advance_with_infantry_escort'
    if ctx.wire_target and ctx.wire_target.alive ~= false then
        adv_x, adv_y = ctx.wire_target.x, ctx.wire_target.y
        reason = 'crush_wire_for_escorts'
    end
    return { tank_id = tk.id, action = 'advance_escorted', x = adv_x, y = adv_y, reason = reason }
end

-- Coordinate attacking tanks with Wave 1 escorts and spotted AT guns; returns (orders, fire_reqs).
function M.step_attack_tanks(ctx, cfg)
    local orders, fire_reqs = {}, {}
    local tanks = ctx.tanks or {}
    if not ctx.axis_target or #tanks == 0 then
        return orders, fire_reqs
    end
    local live_tanks = {}
    for i = 1, #tanks do
        if tanks[i] and tanks[i].alive ~= false then
            live_tanks[#live_tanks + 1] = tanks[i]
        end
    end
    table.sort(live_tanks, function(a, b)
        return tostring(a.id) < tostring(b.id)
    end)
    local at_req_emitted = {}
    local state_flags = { smoke_emitted = false }
    for i = 1, #live_tanks do
        orders[#orders + 1] =
            step_one_attack_tank(live_tanks[i], ctx, cfg, at_req_emitted, state_flags, fire_reqs)
    end
    return orders, fire_reqs
end

local function partition_visible_armor(visible)
    local enemy_tanks, enemy_inf = {}, {}
    for i = 1, #visible do
        local e = visible[i]
        if e and e.visible == true and e.alive ~= false and not e.is_aircraft and not e.is_artillery then
            if e.is_tank == true then
                enemy_tanks[#enemy_tanks + 1] = e
            elseif e.kind == 'infantry' or not e.is_structure then
                enemy_inf[#enemy_inf + 1] = e
            end
        end
    end
    table.sort(enemy_tanks, function(a, b)
        return tostring(a.id) < tostring(b.id)
    end)
    return enemy_tanks, enemy_inf
end

-- Evaluate anti-tank defence (fog-strict): lone tanks cannot capture flags/HQ, so weight 0.25x,
-- refuse flag-strip / HQ panic, assign Heavy/AT to tanks and Light pin to accompanying escorts.
function M.step_defense_anti_tank(ctx, cfg)
    local tcfg = cfg.tanks
    local enemy_tanks, enemy_inf = partition_visible_armor(ctx.visible_enemies or {})
    local assessments, fire_reqs, escort_req_added = {}, {}, {}
    for i = 1, #enemy_tanks do
        local tk = enemy_tanks[i]
        local nearby = {}
        for j = 1, #enemy_inf do
            if dist_2d(tk.x, tk.y, enemy_inf[j].x, enemy_inf[j].y) <= tcfg.lone_tank_escort_radius_u then
                nearby[#nearby + 1] = enemy_inf[j]
            end
        end
        local is_lone = (#nearby == 0)
        assessments[#assessments + 1] = {
            tank_id = tk.id,
            is_lone = is_lone,
            escort_count = #nearby,
            garrison_weight = is_lone and tcfg.lone_tank_garrison_weight or 1.0,
            allow_flag_strip = not is_lone,
            allow_hq_scramble = not is_lone,
            recommended_weapon = 'heavy_area_or_at',
            reason = is_lone and 'lone_tank_cannot_capture_no_panic' or 'escorted_armor_split_fire',
        }
        fire_reqs[#fire_reqs + 1] = {
            id = 'def_at_' .. tostring(tk.id),
            kind = 'anti_tank',
            x = tk.x,
            y = tk.y,
            visible = true,
            is_tank = true,
            tank_count = #enemy_tanks,
        }
        if not is_lone and not escort_req_added[nearby[1].id] then
            escort_req_added[nearby[1].id] = true
            fire_reqs[#fire_reqs + 1] = {
                id = 'def_strip_escort_' .. tostring(nearby[1].id),
                kind = 'pin_target',
                x = nearby[1].x,
                y = nearby[1].y,
                visible = true,
                trenched = false,
            }
        end
    end
    return assessments, fire_reqs
end

return M
