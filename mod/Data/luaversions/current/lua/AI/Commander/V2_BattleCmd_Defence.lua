-- Unified Defence, Flexible Need-Based Garrison, Counterattack/Seal, Flank Refusal,
-- Relief Rotation, Scout-Before-Raid, and Clock-Hold (`new-battle-commander` Step 2).
-- Runs strictly inside the 4-layer single-owner architecture (`UnitRegistry` + `FireSupportDesk`).

local M = {}

local math_sqrt = math.sqrt

local function dist(ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    return math_sqrt(dx * dx + dy * dy)
end

local function dist_sq(ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    return dx * dx + dy * dy
end

-- Lone enemy tanks (no accompanying enemy infantry within 1200u) cannot capture flags or HQ.
local LONE_TANK_INF_RADIUS_SQ = 1200 * 1200

local function is_lone_tank(enemy, all_enemies)
    if not enemy.is_tank then
        return false
    end
    local ex, ey = enemy.x, enemy.y
    for i = 1, #all_enemies do
        local other = all_enemies[i]
        if
            other.id ~= enemy.id
            and not other.is_static
            and not other.is_tank
            and not other.is_artillery
            and not other.is_aircraft
        then
            local dx, dy = other.x - ex, other.y - ey
            if dx * dx + dy * dy <= LONE_TANK_INF_RADIUS_SQ then
                return false
            end
        end
    end
    return true
end

local function build_lone_tank_map(all_enemies)
    local lone = {}
    for i = 1, #all_enemies do
        local e = all_enemies[i]
        if e.is_tank and e.id ~= nil then
            lone[e.id] = is_lone_tank(e, all_enemies)
        end
    end
    return lone
end

-- Enemy threat weight in GarrisonNeed (lone tanks 0.25x, distant uncommitted 0.35x).
local function enemy_threat_weight(data, enemy, all_enemies, trench_dist_sq, lone_map, far_dist_sq)
    local is_lone
    if lone_map ~= nil and enemy.id ~= nil then
        is_lone = lone_map[enemy.id] == true
    else
        is_lone = is_lone_tank(enemy, all_enemies)
    end
    if is_lone then
        return data.LONE_TANK_NEED_WEIGHT or 0.25
    end
    if trench_dist_sq > far_dist_sq and not enemy.firing and not enemy.under_barrage then
        return data.UNCOMMITTED_FAR_NEED_WEIGHT or 0.35
    end
    if enemy.is_tank then
        return 1.20
    end
    if enemy.is_stormtrooper then
        return 1.30
    end
    return 1.00
end

local function pick_nearest_open_trench_idx(c, trenches, rem_slots)
    local best_i, best_d = nil, 1e18
    for i = 1, #trenches do
        if (rem_slots[i] or 0) > 0 then
            local tr = trenches[i]
            local d = (c.x and tr.x) and dist(c.x, c.y, tr.x, tr.y) or i
            if c.occupied_trench_id == tr.id then
                d = -1.0
            end
            if d < best_d then
                best_d, best_i = d, i
            end
        end
    end
    return best_i
end

local function init_trench_slots(trenches)
    local slots = {}
    for i = 1, #trenches do
        local s = tonumber(trenches[i].free_slots or trenches[i].max_occ) or 2
        slots[i] = math.max(0, math.floor(s))
    end
    return slots
end

local function find_trench_idx_by_id(trenches, tid)
    if tid == nil then
        return nil
    end
    for i = 1, #trenches do
        if trenches[i].id == tid then
            return i
        end
    end
    return nil
end

local function intermediate_cover_xy(hq, flag, slot_idx)
    local fx, fy = flag.x or 0.0, flag.y or 0.0
    local hx, hy = (hq and hq.x) or fx, (hq and hq.y) or (fy - 2500.0)
    local spread = ((slot_idx % 5) - 2) * 340.0
    return hx + (fx - hx) * 0.48 + spread, hy + (fy - hy) * 0.48
end

local function pick_deploy_flag(c, flags, flag_counts)
    local best_fl, best_key, best_d = nil, nil, 1e18
    for i = 1, #flags do
        local fl = flags[i]
        local fk = fl.id or i
        if (flag_counts[fk] or 0) < 2 then
            local d = (c.x and fl.x) and dist(c.x, c.y, fl.x, fl.y) or i
            if d < best_d then
                best_d, best_fl, best_key = d, fl, fk
            end
        end
    end
    return best_fl, best_key
end

local function non_trench_deploy_assignment(c, opts, flag_counts, res_idx)
    local flags = type(opts) == 'table' and opts.own_flags or nil
    if type(flags) ~= 'table' or #flags == 0 then
        return nil
    end
    local best_fl, best_key = pick_deploy_flag(c, flags, flag_counts)
    if best_fl and best_key ~= nil then
        flag_counts[best_key] = (flag_counts[best_key] or 0) + 1
        return {
            unit_id = c.id,
            trench_id = nil,
            x = best_fl.x,
            y = best_fl.y,
            role = 'GARRISON',
            reason = 'flag_cover_no_trench',
        }
    end
    local fl = flags[(res_idx % #flags) + 1]
    local rx, ry = intermediate_cover_xy(opts.own_hq, fl, res_idx)
    return {
        unit_id = c.id,
        trench_id = nil,
        x = rx,
        y = ry,
        role = 'RESERVE',
        reason = 'intermediate_reserve_cover',
    }
end

local function consume_reserve_junction_slot(reserve_id, rear_idx, rear_slots, front_idx, front_slots)
    if reserve_id == nil then
        return false
    end
    if rear_idx then
        if (rear_slots[rear_idx] or 0) <= 0 then
            return false
        end
        rear_slots[rear_idx] = rear_slots[rear_idx] - 1
        return true
    end
    if front_idx then
        if (front_slots[front_idx] or 0) <= 0 then
            return false
        end
        front_slots[front_idx] = front_slots[front_idx] - 1
        return true
    end
    return true
end

local function assign_rear_or_reserve_unit(
    c,
    rear_trenches,
    rear_slots,
    front_slots,
    reserve_junction_id,
    res_rear_idx,
    res_front_idx,
    opts,
    flag_counts,
    counts
)
    local ri = pick_nearest_open_trench_idx(c, rear_trenches, rear_slots)
    if
        counts.reserve == 0
        and consume_reserve_junction_slot(
            reserve_junction_id,
            res_rear_idx,
            rear_slots,
            res_front_idx,
            front_slots
        )
    then
        counts.reserve = counts.reserve + 1
        return {
            unit_id = c.id,
            trench_id = reserve_junction_id,
            role = 'RESERVE',
            reason = 'uncommitted_central_reserve',
        }
    end
    if ri then
        rear_slots[ri] = rear_slots[ri] - 1
        counts.rear = counts.rear + 1
        return {
            unit_id = c.id,
            trench_id = rear_trenches[ri].id,
            role = 'GARRISON',
            reason = 'depth_support_cover',
        }
    end
    local alt = non_trench_deploy_assignment(c, opts, flag_counts, counts.reserve)
    counts.reserve = counts.reserve + 1
    return alt or { unit_id = c.id, trench_id = nil, role = 'RESERVE', reason = 'depth_mobile_reserve' }
end

-- Depth deployment: occupy front posts, strictly more behind than front,
-- >=1 uncommitted central reserve, 0 static HQ companies while lanes are screened.
-- Respects trench slot caps; falls back to flag/intermediate cover when trenches are full or absent.
function M.plan_depth_deployment(companies, front_trenches, rear_trenches, reserve_junction_id, opts)
    local infantry = {}
    for i = 1, #companies do
        if companies[i].is_tank ~= true then
            infantry[#infantry + 1] = companies[i]
        end
    end
    local assignments, assigned, flag_counts = {}, {}, {}
    local front_slots = init_trench_slots(front_trenches)
    local rear_slots = init_trench_slots(rear_trenches)
    local res_rear_idx = find_trench_idx_by_id(rear_trenches, reserve_junction_id)
    local res_front_idx = find_trench_idx_by_id(front_trenches, reserve_junction_id)
    local front_n = 0
    local counts = { rear = 0, reserve = 0 }
    local max_front = math.min(#front_trenches, math.floor((#infantry - 1) / 2))
    if max_front < #front_trenches and #infantry >= (#front_trenches * 2 + 1) then
        max_front = #front_trenches
    end
    for i = 1, #infantry do
        local c = infantry[i]
        if front_n < max_front then
            local fi = pick_nearest_open_trench_idx(c, front_trenches, front_slots)
            if fi then
                front_slots[fi] = front_slots[fi] - 1
                assigned[c.id] = true
                front_n = front_n + 1
                assignments[#assignments + 1] = {
                    unit_id = c.id,
                    trench_id = front_trenches[fi].id,
                    role = 'SCREEN',
                    reason = 'depth_front_screen',
                }
            end
        end
    end
    for i = 1, #infantry do
        local c = infantry[i]
        if not assigned[c.id] then
            assigned[c.id] = true
            assignments[#assignments + 1] = assign_rear_or_reserve_unit(
                c,
                rear_trenches,
                rear_slots,
                front_slots,
                reserve_junction_id,
                res_rear_idx,
                res_front_idx,
                opts,
                flag_counts,
                counts
            )
        end
    end
    return {
        assignments = assignments,
        front_count = front_n,
        behind_count = counts.rear + counts.reserve,
        reserve_count = counts.reserve,
        static_hq_count = 0,
    }
end

local THREAT_MAX_DIST_SQ = 5200 * 5200
local THREAT_CLOSE_DIST_SQ = 2800 * 2800
local CLOSE_INF_DIST_SQ = 1500 * 1500
local FLAG_PROTECT_DIST_SQ = 2600 * 2600

local function compute_trench_threat(data, tr, enemies, lone_map, far_dist_sq)
    local threat = 0.0
    local close_inf = 0
    local tx, ty = tr.x, tr.y
    for j = 1, #enemies do
        local e = enemies[j]
        if not e.is_static then
            local dx, dy = e.x - tx, e.y - ty
            local d2 = dx * dx + dy * dy
            if d2 <= THREAT_MAX_DIST_SQ then
                local w = enemy_threat_weight(data, e, enemies, d2, lone_map, far_dist_sq)
                threat = threat + w * (d2 <= THREAT_CLOSE_DIST_SQ and 1.15 or 0.55)
                if not e.is_tank and d2 <= CLOSE_INF_DIST_SQ and (e.hp or 1.0) >= 0.50 then
                    close_inf = close_inf + 1
                end
            end
        end
    end
    return threat, close_inf
end

local function flag_protect_bonus(tr, flags)
    local bonus = tr.covers_lost_flank and 1.50 or 0.0
    local near_flag = false
    local tx, ty = tr.x, tr.y
    for k = 1, #flags do
        local f = flags[k]
        local dx, dy = f.x - tx, f.y - ty
        if dx * dx + dy * dy <= FLAG_PROTECT_DIST_SQ then
            bonus = bonus + 1.65
            near_flag = true
        end
    end
    return bonus, near_flag
end

local function score_one_trench(data, tr, enemies, flags, opts, lone_map, far_dist_sq)
    if tr.under_lethal_fire then
        return { trench_id = tr.id, need = 0.0, want = 0, close_inf = 0, reason = 'withdraw_under_lethal_fire' }
    end
    local threat, close_inf = compute_trench_threat(data, tr, enemies, lone_map, far_dist_sq)
    local protect, near_flag = flag_protect_bonus(tr, flags)
    local need = threat + protect
    local want = 0
    local reason = opts.all_in_breakthrough and 'all_in_breakthrough' or 'enemy_pinned_or_low_threat'
    if close_inf >= 2 and tr.is_front then
        want, reason = 2, 'reinforce_against_double_up'
    elseif not tr.is_comm and need >= 1.60 then
        want, reason = 2, near_flag and 'double_stack_flag_cover' or 'high_threat_or_key_cover'
    elseif not tr.is_comm and need >= 0.80 then
        want, reason = 1, 'screen_or_flag_cover'
    end
    return { trench_id = tr.id, need = need, want = want, close_inf = close_inf, reason = reason }
end

-- Dynamic GarrisonNeed per own trench (zero fixed minimum; records explicit empty reason).
function M.evaluate_garrison_need(data, trenches, enemies, flags, opts)
    opts = type(opts) == 'table' and opts or {}
    local far_d = data.UNCOMMITTED_FAR_DIST_U or 3500
    local far_dist_sq = far_d * far_d
    local lone_map = build_lone_tank_map(enemies)
    local results = {}
    for i = 1, #trenches do
        results[#results + 1] = score_one_trench(data, trenches[i], enemies, flags, opts, lone_map, far_dist_sq)
    end
    return results
end

local function inspect_breach_enemies(target, enemies)
    local support_behind = 0
    local total_near = 0
    local has_tanks = false
    for i = 1, #enemies do
        local e = enemies[i]
        local d = dist(target.x, target.y, e.x, e.y)
        if d <= 2500 then
            total_near = total_near + 1
            if e.is_tank then
                has_tanks = true
            end
            if d > 1200 then
                support_behind = support_behind + 1
            end
        end
    end
    return support_behind, has_tanks, total_near
end

local function collect_retake_units(target, own_companies, max_dist)
    local limit = tonumber(max_dist) or 14000
    local ready = {}
    for i = 1, #own_companies do
        local c = own_companies[i]
        if
            c.valid ~= false
            and c.is_tank ~= true
            and (c.hp or 1.0) >= 0.55
            and not c.suppressed
            and not c.holding_contested_other_flag
        then
            local d = dist(c.x, c.y, target.x, target.y)
            if d <= limit then
                ready[#ready + 1] = { c = c, d = d }
            end
        end
    end
    table.sort(ready, function(a, b)
        return a.d < b.d
    end)
    local out = {}
    for i = 1, #ready do
        out[i] = ready[i].c
    end
    return out
end

local function check_counterattack_guards(target, support_behind, has_tanks, total_near, commit_n, opts)
    if has_tanks and not opts.tanks_suppressed then
        return {
            action = 'SEAL_ANTI_ARMOR',
            units = {},
            fire = 'counter_armor',
            reason = 'shell_tanks_before_retake',
        }
    end
    if target.has_active_mg and not opts.mg_suppressed_or_smoked then
        return {
            action = 'COUNTERATTACK_PREPARED',
            units = {},
            fire = 'counter_mg',
            reason = 'suppress_active_mg_first',
        }
    end
    if opts.comm_route_beaten or (support_behind > commit_n * 1.5) then
        return {
            action = 'COUNTERATTACK_PREPARED',
            units = {},
            fire = 'pin_target',
            reason = 'avoid_gegenstoss_killbox',
        }
    end
    if total_near > commit_n and not target.allow_outnumbered then
        return {
            action = 'SEAL',
            units = {},
            fire = 'pin_target',
            reason = 'outnumbered_at_breach_seal_and_shell',
        }
    end
    return nil
end

-- Immediate counterattack vs prepared counterattack vs seal with anti-armor and bait guards.
function M.decide_counterattack(target, own_companies, enemies, opts)
    opts = type(opts) == 'table' and opts or {}
    local support_behind, has_tanks, total_near = inspect_breach_enemies(target, enemies)
    local ready = collect_retake_units(target, own_companies, opts.max_retake_dist)
    if #ready < 2 then
        return { action = 'SEAL', units = {}, reason = 'insufficient_reserves_no_solo_rush' }
    end
    local commit_n = math.min(3, #ready)
    local guard = check_counterattack_guards(target, support_behind, has_tanks, total_near, commit_n, opts)
    if guard then
        return guard
    end
    local picked = {}
    for i = 1, commit_n do
        picked[i] = ready[i].id
    end
    local act = target.enemy_disordered and 'COUNTERATTACK_IMMEDIATE' or 'COUNTERATTACK_PREPARED'
    local reason = target.enemy_disordered and 'immediate_retake_disordered_enemy'
        or 'prepared_retake_under_cover'
    return { action = act, units = picked, reason = reason }
end

-- D14: wing flag lost -> move local support into side trench covering new flank while keeping front screen.
function M.plan_flank_refusal(lost_wing_pos, side_trenches, own_companies)
    local best_tr = nil
    local best_d = 1e18
    for i = 1, #side_trenches do
        local tr = side_trenches[i]
        if tr.covers_lost_wing and (tr.free_slots or 1) > 0 then
            local d = dist(tr.x, tr.y, lost_wing_pos.x, lost_wing_pos.y)
            if d < best_d then
                best_d = d
                best_tr = tr
            end
        end
    end
    if not best_tr then
        return nil, 'no_covering_side_trench'
    end
    for i = 1, #own_companies do
        local c = own_companies[i]
        if (c.hp or 1.0) >= 0.60 and not c.sole_front_screen then
            return { unit_id = c.id, trench_id = best_tr.id, reason = 'refuse_flank_keep_front_screen' }, nil
        end
    end
    return nil, 'no_spare_flank_holder'
end

-- D08: zero-gap covered relief rotation (relief enters BEFORE wounded withdraws).
function M.plan_relief_rotation(wounded_comp, fresh_comp, front_trench_id, rear_trench_id)
    if not wounded_comp or not fresh_comp then
        return nil
    end
    if (wounded_comp.hp or 1.0) >= 0.55 or (fresh_comp.hp or 0.0) < 0.72 then
        return nil
    end
    if fresh_comp.occupied_trench_id ~= front_trench_id then
        return {
            phase = 'relief_enter_first',
            unit_id = fresh_comp.id,
            trench_id = front_trench_id,
            reason = 'zero_gap_relief_takeover',
        }
    end
    return {
        phase = 'wounded_withdraw_after_handoff',
        unit_id = wounded_comp.id,
        trench_id = rear_trench_id,
        reason = 'relief_in_place_wounded_to_cover',
    }
end

-- Scout empty opposite wing first; cap at 1 scout if accounted enemy mass is <50% near woods;
-- withhold unsupported push if scouting reveals an armed MG.
function M.decide_empty_wing_raid(data, core, intel, expected_enemies, wing_info)
    if wing_info.revealed_loaded_mg then
        return { action = 'WITHHOLD', reason = 'scout_revealed_loaded_mg' }
    end
    if not wing_info.scouted_empty then
        return { action = 'SCOUT_FIRST', units_n = 1, reason = 'recon_vacated_wing_before_push' }
    end
    local ratio = core.intel_accounted_ratio(intel, expected_enemies)
    if wing_info.has_unscouted_woods_behind and ratio < (data.ACCOUNTED_MASS_RAID_FLOOR or 0.50) then
        return { action = 'CAP_SCOUT_ONLY', units_n = 1, reason = 'low_accounted_mass_ghost_trap_guard' }
    end
    if not wing_info.own_flags_covered then
        return { action = 'WITHHOLD', reason = 'retain_own_flag_cover_first' }
    end
    return { action = 'LIMITED_RAID', units_n = 2, reason = 'confirmed_empty_wing_exploit' }
end

-- Hold on the clock: <=120s left and ahead on flags -> 0 unforced sorties.
function M.is_clock_hold_active(
    data,
    time_remaining_s,
    own_flags,
    enemy_flags,
    trench_intact,
    under_bombardment
)
    local win = data.HOLD_CLOCK_WINDOW_S or 120
    if (tonumber(time_remaining_s) or 999) > win then
        return false
    end
    if (tonumber(own_flags) or 0) <= (tonumber(enemy_flags) or 0) then
        return false
    end
    return trench_intact ~= false and under_bombardment ~= true
end

-- HQ lane security: 0 static HQ while screened; forward block if faster, else <=2 scramblers.
function M.decide_hq_security(unblocked_enemy, eta_enemy_s, eta_forward_block_s, scramblers_avail)
    if not unblocked_enemy then
        return { action = 'ZERO_STATIC_HQ', units_n = 0, reason = 'lanes_screened' }
    end
    if eta_forward_block_s ~= nil and (eta_forward_block_s + 12.0) < eta_enemy_s then
        return {
            action = 'FORWARD_BLOCK',
            units_n = math.min(2, scramblers_avail),
            reason = 'intercept_ahead_of_hq',
        }
    end
    return { action = 'SCRAMBLE_HQ', units_n = math.min(2, scramblers_avail), reason = 'unblocked_hq_lane' }
end

local function queue_defense_fire(cmd, enemies, flags, own_cos)
    local core = cmd.core
    core.fire_clear(cmd.fire_desk)
    if type(core.feature_enabled) ~= 'function' or core.feature_enabled(cmd.data, 'support_producers') then
        core.queue_cluster_fire_requests(cmd.fire_desk, enemies, own_cos, cmd.data)
    end
    for i = 1, #enemies do
        local e = enemies[i]
        if e.is_tank then
            if type(cmd.run_fire_support) ~= 'function' then
                core.fire_request(cmd.fire_desk, {
                    kind = 'counter_mg',
                    x = e.x,
                    y = e.y,
                    target_id = e.id,
                    reason = 'heavy_or_at_on_tank',
                })
            end
        else
            local near_flag = false
            for f = 1, #(flags or {}) do
                if dist(e.x, e.y, flags[f].x, flags[f].y) <= 2600 then
                    near_flag = true
                    break
                end
            end
            if near_flag then
                core.fire_request(cmd.fire_desk, {
                    kind = 'pin_target',
                    priority = 82,
                    x = e.x,
                    y = e.y,
                    target_id = e.id,
                    reason = 'pin_assault_near_flag',
                })
            end
        end
    end
end

local function count_trench_occupants(companies)
    local occ = {}
    for i = 1, #companies do
        local tid = companies[i].occupied_trench_id
        if tid ~= nil and companies[i].valid ~= false then
            occ[tid] = (occ[tid] or 0) + 1
        end
    end
    return occ
end

local function count_close_enemies(tr, enemies, radius)
    local n = 0
    local r2 = radius * radius
    local tx, ty = tr.x, tr.y
    for i = 1, #(enemies or {}) do
        local e = enemies[i]
        local dx, dy = e.x - tx, e.y - ty
        if dx * dx + dy * dy <= r2 then
            n = n + 1
        end
    end
    return n
end

local CLOSE_1600_SQ = 1600 * 1600
local CLOSE_1900_SQ = 1900 * 1900
local MAX_SHIFT_DIST_SQ = 7000 * 7000

local function build_trench_close_counts(trenches, enemies)
    local c1600, c1900 = {}, {}
    local en = enemies or {}
    local trs = trenches or {}
    for i = 1, #trs do
        local tr = trs[i]
        local tx, ty = tr.x, tr.y
        local n16, n19 = 0, 0
        for j = 1, #en do
            local e = en[j]
            local dx, dy = e.x - tx, e.y - ty
            local d2 = dx * dx + dy * dy
            if d2 <= CLOSE_1900_SQ then
                n19 = n19 + 1
                if d2 <= CLOSE_1600_SQ then
                    n16 = n16 + 1
                end
            end
        end
        if tr.id ~= nil then
            c1600[tr.id] = n16
            c1900[tr.id] = n19
        end
    end
    return c1600, c1900
end

local function score_garrison_choice(c, tr, ev, cur_occ, enemies, c1600, c1900)
    local d = dist(c.x, c.y, tr.x, tr.y)
    -- Exposed company under fire dives straight into nearest safe trench.
    if c.occupied_trench_id == nil and c.under_fire then
        local hot16 = c1600 and c1600[tr.id] or count_close_enemies(tr, enemies, 1600)
        return 5000.0 - d - hot16 * 1800.0
    end
    -- Strongly prioritize unfilled flag/threat trenches over idle rear overflow trenches.
    local need_bonus = ev.want > cur_occ and 3500.0 or 0.0
    local sc = need_bonus + (ev.want - cur_occ) * 600.0 + ev.need * 900.0 - d * 0.15
    -- Never march a company >1600u over open ground into a hot beaten front trench.
    if d > 1600 then
        local hot = c1900 and c1900[tr.id] or count_close_enemies(tr, enemies, 1900)
        if hot >= 2 then
            sc = sc - 7500.0 - hot * 1200.0
        end
    end
    return sc
end

local function is_target_blocked(cmd, uid, tid, now_s)
    local all = cmd.order_failures
    local st = all and all[uid]
    local exp = st and st.blocked and st.blocked[tid]
    return exp ~= nil and now_s < exp
end

local function note_order_failed(cmd, uid, tid, now_s, is_api_fail)
    if tid == nil then
        return
    end
    cmd.order_failures = cmd.order_failures or {}
    local st = cmd.order_failures[uid]
    if not st then
        st = { counts = {}, blocked = {}, api_fail = {} }
        cmd.order_failures[uid] = st
    end
    if is_api_fail then
        st.api_fail[tid] = now_s + 12.0
    end
    local n = (st.counts[tid] or 0) + 1
    st.counts[tid] = n
    if n >= 2 then
        st.blocked[tid] = now_s + 60.0
        st.counts[tid] = 0
    end
end

local function has_recent_api_trench_failure(cmd, uid, now_s)
    local st = cmd.order_failures and cmd.order_failures[uid]
    if not st then
        return false
    end
    local active = false
    for tid, exp in pairs(st.api_fail) do
        if type(exp) == 'number' and now_s < exp then
            active = true
        else
            st.api_fail[tid] = nil
        end
    end
    return active
end

local function target_trench_still_open(trenches, tid, reserved_slots)
    for j = 1, #trenches do
        local tr = trenches[j]
        if tr.id == tid then
            local avail = (tr.free_slots or 1) - (reserved_slots[tid] or 0)
            return avail > 0 and not tr.under_lethal_fire
        end
    end
    return false
end

local function is_non_trench_walk_group(grp)
    return grp == 'relief'
        or grp == 'flag_garrison'
        or grp == 'reserve_cover'
        or grp == 'rally_hold'
        or (type(grp) == 'string' and string.sub(grp, 1, 8) == 'contest_')
end

local function non_trench_walk_ttl(grp)
    if grp == 'flag_garrison' then
        return 90.0
    end
    if grp == 'reserve_cover' then
        return 60.0
    end
    return 25.0
end

local function has_active_walk_commitment(cmd, existing, c, trenches, reserved_slots, now_s)
    if not existing or existing.target_id == nil or c.occupied_trench_id ~= nil then
        return false
    end
    local age = now_s - (existing.since_t or 0)
    if existing.sector_id == 'retake' or is_non_trench_walk_group(existing.group_id) then
        return age < non_trench_walk_ttl(existing.group_id)
    end
    if existing.group_id == 'garrison' then
        if age < 28.0 then
            if target_trench_still_open(trenches, existing.target_id, reserved_slots) then
                reserved_slots[existing.target_id] = (reserved_slots[existing.target_id] or 0) + 1
                return true
            end
        else
            -- Order expired after 28s with no effect: count toward 2-strike blacklist so unit tries another post.
            note_order_failed(cmd, c.id, existing.target_id, now_s, false)
            cmd.core.reg_set_target(cmd.registry, c.id, nil)
        end
    end
    return false
end

local function candidate_trench_eligible(c, tr, ev, cur_occ, avail, min_need, enemies, c1900)
    if not ev or avail <= 0 or tr.under_lethal_fire or tr.id == c.occupied_trench_id or ev.need < min_need then
        return false
    end
    local allow_cover = (c.occupied_trench_id == nil and not tr.is_comm)
    if not (ev.want > cur_occ or (allow_cover and ev.need >= 0.0)) then
        return false
    end
    if c.occupied_trench_id ~= nil then
        local hot19 = c1900 and c1900[tr.id] or count_close_enemies(tr, enemies, 1900)
        return dist_sq(c.x, c.y, tr.x, tr.y) <= MAX_SHIFT_DIST_SQ and hot19 < 2
    end
    return true
end

local function pick_best_trench_candidate(
    cmd,
    c,
    trenches,
    need_by_id,
    occ_by_id,
    reserved_slots,
    min_need,
    enemies,
    now_s,
    close_cache
)
    local c1600 = close_cache and close_cache.c1600 or nil
    local c1900 = close_cache and close_cache.c1900 or nil
    local best_tr, best_score, best_reason = nil, -1e9, 'screen_or_flag_cover'
    for j = 1, #trenches do
        local tr = trenches[j]
        local ev = need_by_id[tr.id]
        local cur_occ = (occ_by_id[tr.id] or 0) + (reserved_slots[tr.id] or 0)
        local avail = (tr.free_slots or 1) - (reserved_slots[tr.id] or 0)
        if
            not is_target_blocked(cmd, c.id, tr.id, now_s)
            and candidate_trench_eligible(c, tr, ev, cur_occ, avail, min_need or 0.0, enemies, c1900)
        then
            local sc = score_garrison_choice(c, tr, ev, cur_occ, enemies, c1600, c1900)
            if sc > best_score then
                best_score, best_tr, best_reason = sc, tr, ev.reason
            end
        end
    end
    return best_tr, best_reason
end

local function pick_flag_cover_point(flag, snap)
    local covers = snap.cover_points or {}
    local best_pt, best_d = nil, 1100.0
    for i = 1, #covers do
        local d = dist(covers[i].x, covers[i].y, flag.x, flag.y)
        if d < best_d then
            best_d, best_pt = d, covers[i]
        end
    end
    if best_pt then
        return best_pt.x, best_pt.y
    end
    local hq = snap.own_hq
    local fwd_y = (hq and hq.y and flag.y) and (hq.y > flag.y and -1.0 or 1.0) or 1.0
    return flag.x, flag.y + fwd_y * 280.0
end

local function pick_understaffed_flag(cmd, c, flags, flag_counts, now_s)
    local best_fl, best_key, best_d = nil, nil, 1e18
    for i = 1, #flags do
        local fl = flags[i]
        local fk = fl.id or i
        if (flag_counts[fk] or 0) < 2 and not is_target_blocked(cmd, c.id, fk, now_s) then
            local d = dist(c.x, c.y, fl.x, fl.y)
            if d < best_d then
                best_d, best_fl, best_key = d, fl, fk
            end
        end
    end
    return best_fl, best_key
end

local function is_company_holding_reserve_cover(cmd, c, snap)
    local cur = cmd.core.reg_owner(cmd.registry, c.id)
    if not (cur and cur.group_id == 'reserve_cover' and cur.target_id ~= nil) then
        return false
    end
    local hq = snap.own_hq
    return hq == nil or dist(c.x, c.y, hq.x, hq.y) > 1200.0
end

local function resolve_non_trench_post(cmd, c, snap, flags, flag_counts, reserve_slot, now_s)
    local best_fl, best_key = pick_understaffed_flag(cmd, c, flags, flag_counts, now_s)
    if best_fl and best_key ~= nil then
        local px, py = pick_flag_cover_point(best_fl, snap)
        if dist(c.x, c.y, px, py) <= 650.0 then
            cmd.core.reg_transfer(
                cmd.registry,
                c.id,
                'def',
                'flag_garrison',
                'GARRISON',
                now_s,
                'holding_flag_cover',
                false,
                best_key
            )
            flag_counts[best_key] = (flag_counts[best_key] or 0) + 1
            return nil
        end
        return {
            grp = 'flag_garrison',
            role = 'GARRISON',
            tid = best_key,
            x = px,
            y = py,
            reason = 'flag_garrison_no_trench',
            flag_key = best_key,
        }
    end
    if is_company_holding_reserve_cover(cmd, c, snap) then
        return nil
    end
    local fl = flags[(reserve_slot.n % #flags) + 1]
    local px, py = intermediate_cover_xy(snap.own_hq, fl, reserve_slot.n)
    reserve_slot.n = reserve_slot.n + 1
    local res_tid = -(1000 + reserve_slot.n)
    if dist(c.x, c.y, px, py) <= 520.0 then
        cmd.core.reg_transfer(
            cmd.registry,
            c.id,
            'def',
            'reserve_cover',
            'RESERVE',
            now_s,
            'holding_reserve_cover',
            false,
            res_tid
        )
        return nil
    end
    return {
        grp = 'reserve_cover',
        role = 'RESERVE',
        tid = res_tid,
        x = px,
        y = py,
        reason = 'intermediate_reserve_cover',
    }
end

local function assign_non_trench_cover_post(cmd, c, snap, flag_counts, reserve_slot, now_s)
    local flags = snap.own_flags or {}
    if #flags == 0 or type(cmd.issue_order) ~= 'function' then
        return 0
    end
    for i = 1, #flags do
        if dist(c.x, c.y, flags[i].x, flags[i].y) <= 1200.0 then
            return 0
        end
        local cx, cy = pick_flag_cover_point(flags[i], snap)
        if dist(c.x, c.y, cx, cy) <= 650.0 then
            return 0
        end
    end
    local post = resolve_non_trench_post(cmd, c, snap, flags, flag_counts, reserve_slot, now_s)
    if not post then
        return 0
    end
    if
        not cmd.core.reg_transfer(
            cmd.registry,
            c.id,
            'def',
            post.grp,
            post.role,
            now_s,
            post.reason,
            false,
            post.tid
        )
    then
        return 0
    end
    if cmd.issue_order(c.id, 'attack_move', post.tid, post.x, post.y) == false then
        cmd.core.reg_set_target(cmd.registry, c.id, nil)
        note_order_failed(cmd, c.id, post.tid, now_s, false)
        return 0
    end
    if post.flag_key ~= nil then
        flag_counts[post.flag_key] = (flag_counts[post.flag_key] or 0) + 1
    end
    return 1
end

local function assign_free_trench(
    cmd,
    c,
    snap,
    need_by_id,
    occ_by_id,
    reserved_slots,
    flag_counts,
    reserve_slot,
    now_s,
    min_need,
    enemies,
    close_cache
)
    local trenches = snap.own_trenches or {}
    local existing = cmd.core.reg_owner(cmd.registry, c.id)
    if has_active_walk_commitment(cmd, existing, c, trenches, reserved_slots, now_s) then
        return 0
    end
    local best_tr, best_reason = pick_best_trench_candidate(
        cmd,
        c,
        trenches,
        need_by_id,
        occ_by_id,
        reserved_slots,
        min_need,
        enemies,
        now_s,
        close_cache
    )
    if
        best_tr
        and cmd.core.reg_transfer(
            cmd.registry,
            c.id,
            'def',
            'garrison',
            'GARRISON',
            now_s,
            best_reason,
            false,
            best_tr.id
        )
        and type(cmd.issue_order) == 'function'
    then
        if cmd.issue_order(c.id, 'enter_trench', best_tr.id, best_tr.x, best_tr.y) == false then
            cmd.core.reg_set_target(cmd.registry, c.id, nil)
            note_order_failed(cmd, c.id, best_tr.id, now_s, true)
            return 0
        end
        cmd.core.reg_set_target(cmd.registry, c.id, best_tr.id)
        reserved_slots[best_tr.id] = (reserved_slots[best_tr.id] or 0) + 1
        if c.occupied_trench_id ~= nil then
            occ_by_id[c.occupied_trench_id] = math.max(0, (occ_by_id[c.occupied_trench_id] or 1) - 1)
        end
        return 1
    end
    if
        c.occupied_trench_id == nil
        and not best_tr
        and (#trenches == 0 or (now_s >= 15.0 and not has_recent_api_trench_failure(cmd, c.id, now_s)))
    then
        return assign_non_trench_cover_post(cmd, c, snap, flag_counts, reserve_slot, now_s)
    end
    return 0
end

local function try_lethal_withdrawal(cmd, c, snap, now_s)
    local safe_tr = snap.fallback_trench
    if
        safe_tr
        and safe_tr.id ~= c.occupied_trench_id
        and not safe_tr.under_lethal_fire
        and cmd.core.reg_transfer(cmd.registry, c.id, 'def', 'withdraw', 'RELIEF', now_s, 'lethal_fire', true)
        and type(cmd.issue_order) == 'function'
    then
        if cmd.issue_order(c.id, 'enter_trench', safe_tr.id, safe_tr.x, safe_tr.y) == false then
            return 0
        end
        return 1
    end
    return 0
end

local function can_shift_surplus_garrison(cmd, c, cur_ev, occ_by_id, now_s)
    local existing = cmd.core.reg_owner(cmd.registry, c.id)
    if existing and (now_s - (existing.since_t or 0)) < 25.0 then
        return false
    end
    if c.under_fire then
        return false
    end
    local cur_occ = occ_by_id[c.occupied_trench_id] or 1
    return (not cur_ev) or (cur_ev.need < 0.85 and cur_occ > cur_ev.want)
end

local function pick_defence_combat_target(x, y, enemies, max_d, now_s)
    local best, best_d = nil, max_d or 2000.0
    for i = 1, #(enemies or {}) do
        local e = enemies[i]
        local live_vis = e ~= nil
            and e.last_seen_t ~= nil
            and math.abs(now_s - e.last_seen_t) <= 0.001
            and (e.confidence or 0) >= 0.99
        if live_vis and e.id ~= nil and e.x ~= nil and e.y ~= nil and e.in_brush ~= true then
            local d = dist(x, y, e.x, e.y)
            if d < best_d then
                best_d, best = d, e
            end
        end
    end
    return best
end

local function is_defender_retreating(cmd, c, now_s)
    local cur = cmd.core.reg_owner(cmd.registry, c.id)
    if cur == nil or cur.group_id ~= 'retreat' then
        return false
    end
    return c.occupied_trench_id == nil or (now_s - (cur.since_t or 0)) < 6.0
end

local function try_shattered_retreat(cmd, c, now_s)
    if
        type(cmd.core.feature_enabled) == 'function'
        and not cmd.core.feature_enabled(cmd.data, 'gap1_combat_orders')
    then
        return 0, false
    end
    local retreat_hp = (cmd.data and cmd.data.RETREAT_HP_MAX) or 0.15
    if (c.hp or 1.0) > retreat_hp or type(cmd.issue_order) ~= 'function' then
        return 0, false
    end
    if is_defender_retreating(cmd, c, now_s) then
        return 0, true
    end
    if c.occupied_trench_id ~= nil and c.under_fire == true then
        return 0, false
    end
    if
        cmd.core.reg_transfer(
            cmd.registry,
            c.id,
            'def',
            'retreat',
            'RELIEF',
            now_s,
            'shattered_offmap_retreat',
            true
        )
    then
        if cmd.issue_order(c.id, 'retreat', nil, nil, nil) == false then
            cmd.core.reg_release(cmd.registry, c.id)
            return 0, false
        end
        return 1, true
    end
    return 0, false
end

local function step_one_defender(
    cmd,
    c,
    snap,
    need_by_id,
    occ_by_id,
    reserved_slots,
    flag_counts,
    reserve_slot,
    clock_hold,
    now_s,
    enemies,
    close_cache
)
    if c.is_tank == true then
        return 0
    end
    local ret_issued, ret_handled = try_shattered_retreat(cmd, c, now_s)
    if ret_handled then
        return ret_issued
    end
    local cur_ev = c.occupied_trench_id and need_by_id[c.occupied_trench_id] or nil
    if cur_ev and cur_ev.want == 0 and cur_ev.reason == 'withdraw_under_lethal_fire' then
        return try_lethal_withdrawal(cmd, c, snap, now_s)
    end
    if clock_hold then
        return 0
    end
    local min_need
    if c.occupied_trench_id == nil then
        min_need = 0.0
    elseif can_shift_surplus_garrison(cmd, c, cur_ev, occ_by_id, now_s) then
        min_need = 1.40
    else
        return 0
    end
    if close_cache and not close_cache.ready then
        close_cache.c1600, close_cache.c1900 = build_trench_close_counts(snap.own_trenches, enemies)
        close_cache.ready = true
    end
    return assign_free_trench(
        cmd,
        c,
        snap,
        need_by_id,
        occ_by_id,
        reserved_slots,
        flag_counts,
        reserve_slot,
        now_s,
        min_need,
        enemies,
        close_cache
    )
end

local function nearest_trench_to_point(trenches, x, y, max_r)
    local best = nil
    local best_d = max_r or 2200
    for i = 1, #trenches do
        local tr = trenches[i]
        if not tr.is_comm then
            local d = dist(tr.x, tr.y, x, y)
            if d < best_d then
                best_d = d
                best = tr
            end
        end
    end
    return best
end

local function is_active_other_retake(cur, grp, now_s)
    return cur ~= nil
        and cur.sector_id == 'retake'
        and cur.group_id ~= grp
        and (now_s - (cur.since_t or 0)) < 25.0
end

local function dispatch_retake_order(cmd, uid, cap_tr, ct, tgt)
    if cap_tr then
        return cmd.issue_order(uid, 'enter_trench', cap_tr.id, cap_tr.x, cap_tr.y)
    end
    if ct then
        return cmd.issue_order(uid, 'attack_target', ct.id, ct.x, ct.y)
    end
    return cmd.issue_order(uid, 'attack_move', tgt.id, tgt.x, tgt.y)
end

local function resolve_retake_target(snap, tgt, recent_enemies, now_s, combat_on)
    local cap_tr = nearest_trench_to_point(snap.all_trenches or snap.own_trenches or {}, tgt.x, tgt.y, 2100)
    if cap_tr then
        return cap_tr, nil, cap_tr.id
    end
    local ct = combat_on and pick_defence_combat_target(tgt.x, tgt.y, recent_enemies, 1800.0, now_s) or nil
    return nil, ct, (ct and ct.id) or tgt.id
end

local function issue_retake_group(cmd, tgt, dec, snap, recent_enemies, reserved_units, now_s)
    if not (dec.units and #dec.units >= 2 and type(cmd.issue_order) == 'function') then
        return 0
    end
    local combat_on = type(cmd.core.feature_enabled) ~= 'function'
        or cmd.core.feature_enabled(cmd.data, 'gap1_combat_orders')
    local cap_tr, ct, tid = resolve_retake_target(snap, tgt, recent_enemies, now_s, combat_on)
    local grp = 'retake_' .. tostring(tgt.id)
    local issued = 0
    for j = 1, #dec.units do
        local uid = dec.units[j]
        local cur = cmd.core.reg_owner(cmd.registry, uid)
        if
            not reserved_units[uid]
            and not is_active_other_retake(cur, grp, now_s)
            and cmd.core.reg_transfer(cmd.registry, uid, 'retake', grp, 'ASSAULT', now_s, dec.reason, true, tid)
        then
            reserved_units[uid] = true
            if dispatch_retake_order(cmd, uid, cap_tr, ct, tgt) ~= false then
                issued = issued + 1
            else
                cmd.core.reg_set_target(cmd.registry, uid, nil)
            end
        end
    end
    return issued
end

local function collect_recent_contacts(cmd, now_s)
    local out = {}
    for _, c in pairs(cmd.intel.contacts) do
        if (now_s - (c.last_seen_t or -999)) <= 35.0 then
            out[#out + 1] = c
        end
    end
    return out
end

local function execute_lost_target_retakes(cmd, snap, reserved_units, now_s)
    local lost = snap.lost_targets or {}
    if #lost == 0 then
        return 0
    end
    local recent_enemies = collect_recent_contacts(cmd, now_s)
    cmd.retake_cooldowns = cmd.retake_cooldowns or {}
    local issued = 0
    for i = 1, #lost do
        local tgt = lost[i]
        local opts = {
            tanks_suppressed = tgt.tanks_suppressed,
            mg_suppressed_or_smoked = tgt.mg_suppressed_or_smoked,
            comm_route_beaten = tgt.comm_route_beaten,
            max_retake_dist = 5500,
        }
        local dec = M.decide_counterattack(tgt, snap.own_companies or {}, recent_enemies, opts)
        if dec.fire then
            cmd.core.fire_request(cmd.fire_desk, {
                kind = dec.fire == 'counter_mg' and 'counter_mg' or 'pin_target',
                x = tgt.x,
                y = tgt.y,
                target_id = tgt.id,
                reason = dec.reason,
            })
        end
        local last_try = cmd.retake_cooldowns[tgt.id] or -999
        if (now_s - last_try) >= 35.0 then
            local sent = issue_retake_group(cmd, tgt, dec, snap, recent_enemies, reserved_units, now_s)
            if sent > 0 then
                cmd.retake_cooldowns[tgt.id] = now_s
                issued = issued + sent
            end
        end
    end
    return issued
end

local function dispatch_fire_order(cmd, snap, now_s)
    if type(cmd.run_fire_support) == 'function' then
        local fired, receipt = cmd.run_fire_support(cmd, snap, now_s)
        local spent = type(receipt) == 'table' and (tonumber(receipt.spent_supply) or 0) or 0
        return math.floor(tonumber(fired) or 0), spent
    end
    if type(cmd.issue_fire) ~= 'function' then
        return 0, 0
    end
    local req = cmd.core.fire_pop_best(cmd.fire_desk, snap.own_companies or {}, {
        weather = snap.weather,
        supply = snap.supply,
    })
    if req and cmd.issue_fire(req) ~= false then
        return 1, tonumber(req.cost) or 0
    end
    return 0, 0
end

local function dispatch_fire_and_reinforce(cmd, snap, now_s)
    local issued, fire_spent = dispatch_fire_order(cmd, snap, now_s)
    local rem_supply = math.max(0, (tonumber(snap.supply) or 0) - (fire_spent or 0))
    local last_reinf = cmd.last_reinforce_t or -999
    local reinf_cd = now_s < 45.0 and 4.0 or 12.0
    if
        type(cmd.issue_reinforce) == 'function'
        and (now_s - last_reinf) >= reinf_cd
        and snap.corps_stock
        and snap.corps_stock > 0
    then
        local deficit = math.max(0, (snap.desired_companies or 16) - #(snap.own_companies or {}))
        local n_call, tr_id = cmd.core.plan_reinforcement_batch(
            cmd.data,
            rem_supply,
            snap.corps_stock,
            deficit,
            snap.staging_trench_id
        )
        if n_call > 0 and cmd.issue_reinforce(n_call, tr_id, now_s) ~= false then
            cmd.last_reinforce_t = now_s
            issued = issued + 1
        end
    end
    return issued
end

local DECISIONS_CAP = 512

local function record_decision(cmd, line)
    if #cmd.decisions >= DECISIONS_CAP then
        table.remove(cmd.decisions, 1)
    end
    cmd.decisions[#cmd.decisions + 1] = line
end

local function is_relief_eligible(c, reserved_units)
    return c.valid ~= false and not reserved_units[c.id] and not c.is_tank
end

local function is_fresh_reserve(c, fallback_id)
    if (c.hp or 0.0) < 0.72 or c.under_fire then
        return false
    end
    return c.occupied_trench_id == nil or c.occupied_trench_id == fallback_id
end

local function find_partner_in_trench(companies, trench_id, wounded_id, reserved_units)
    for i = 1, #companies do
        local c = companies[i]
        if
            is_relief_eligible(c, reserved_units)
            and c.id ~= wounded_id
            and c.occupied_trench_id == trench_id
            and (c.hp or 0.0) >= 0.72
        then
            return c
        end
    end
    return nil
end

local function find_relief_pair(companies, fallback_id, reserved_units, retreat_hp)
    local wounded, fresh = nil, nil
    local min_relief_hp = tonumber(retreat_hp) or 0.15
    for i = 1, #companies do
        local c = companies[i]
        if is_relief_eligible(c, reserved_units) then
            local in_front = c.occupied_trench_id ~= nil and c.occupied_trench_id ~= fallback_id
            local hp = c.hp or 1.0
            if not wounded and in_front and hp > min_relief_hp and hp < 0.55 then
                wounded = c
            elseif not fresh and is_fresh_reserve(c, fallback_id) then
                fresh = c
            end
        end
    end
    if wounded then
        local on_site =
            find_partner_in_trench(companies, wounded.occupied_trench_id, wounded.id, reserved_units)
        if on_site then
            return wounded, on_site
        end
    end
    return wounded, fresh
end

local function find_trench_pos(trenches, trench_id, fallback)
    for i = 1, #(trenches or {}) do
        if trenches[i].id == trench_id then
            return trenches[i].x, trenches[i].y
        end
    end
    return fallback.x, fallback.y
end

local function trench_has_free_slot(trenches, trench_id)
    for i = 1, #(trenches or {}) do
        if trenches[i].id == trench_id then
            return (trenches[i].free_slots or 1) > 0
        end
    end
    return true
end

local function is_relief_walk_active(cur, tid, now_s)
    return cur ~= nil
        and cur.group_id == 'relief'
        and cur.target_id == tid
        and (now_s - (cur.since_t or 0)) < 25.0
end

local function step_relief_rotations(cmd, snap, reserved_units, now_s)
    local fallback = snap.fallback_trench
    if not fallback or type(cmd.issue_order) ~= 'function' then
        return 0
    end
    local retreat_hp = (cmd.data and cmd.data.RETREAT_HP_MAX) or 0.15
    local wounded, fresh = find_relief_pair(snap.own_companies or {}, fallback.id, reserved_units, retreat_hp)
    local step = (wounded and fresh)
        and M.plan_relief_rotation(wounded, fresh, wounded.occupied_trench_id, fallback.id)
    if not step then
        return 0
    end
    if step.phase == 'relief_enter_first' and not trench_has_free_slot(snap.own_trenches, step.trench_id) then
        return 0
    end
    if is_relief_walk_active(cmd.core.reg_owner(cmd.registry, step.unit_id), step.trench_id, now_s) then
        reserved_units[step.unit_id] = true
        return 0
    end
    if
        cmd.core.reg_transfer(
            cmd.registry,
            step.unit_id,
            'def',
            'relief',
            'RELIEF',
            now_s,
            step.reason,
            true,
            step.trench_id
        )
    then
        reserved_units[step.unit_id] = true
        local tx, ty = find_trench_pos(snap.own_trenches, step.trench_id, fallback)
        if cmd.issue_order(step.unit_id, 'enter_trench', step.trench_id, tx, ty) == false then
            cmd.core.reg_set_target(cmd.registry, step.unit_id, nil)
            return 0
        end
        return 1
    end
    return 0
end

local function collect_targetable_enemies(cmd)
    local enemies = {}
    for _, c in pairs(cmd.intel.contacts) do
        if cmd.core.intel_targetable(cmd.intel, c.id) then
            enemies[#enemies + 1] = c
        end
    end
    return enemies
end

local function company_is_walking_on_order(cmd, c, now_s)
    if c.occupied_trench_id ~= nil then
        return false
    end
    local existing = cmd.core.reg_owner(cmd.registry, c.id)
    if not existing or existing.target_id == nil then
        return false
    end
    local age = now_s - (existing.since_t or 0)
    if existing.sector_id == 'retake' or is_non_trench_walk_group(existing.group_id) then
        return age < non_trench_walk_ttl(existing.group_id)
    end
    return existing.group_id == 'garrison' and age < 28.0
end

local function company_has_unblocked_open_trench(cmd, uid, trenches, reserved_slots, now_s)
    for i = 1, #(trenches or {}) do
        local tr = trenches[i]
        local avail = (tr.free_slots or 0) - (reserved_slots[tr.id] or 0)
        if
            not tr.is_comm
            and not tr.under_lethal_fire
            and avail > 0
            and not is_target_blocked(cmd, uid, tr.id, now_s)
        then
            return true
        end
    end
    return false
end

local function is_company_at_flag_post(cmd, c, snap)
    local cur = cmd.core.reg_owner(cmd.registry, c.id)
    if cur and cur.group_id == 'flag_garrison' and cur.target_id ~= nil then
        return true
    end
    local flags = snap.own_flags or {}
    for i = 1, #flags do
        if dist(c.x, c.y, flags[i].x, flags[i].y) <= 1200.0 then
            return true
        end
        local cx, cy = pick_flag_cover_point(flags[i], snap)
        if dist(c.x, c.y, cx, cy) <= 650.0 then
            return true
        end
    end
    return false
end

local function needs_lethal_withdrawal(c, need_by_id, snap)
    local cur_ev = c.occupied_trench_id and need_by_id[c.occupied_trench_id] or nil
    local fb = snap.fallback_trench
    return cur_ev ~= nil
        and cur_ev.want == 0
        and cur_ev.reason == 'withdraw_under_lethal_fire'
        and fb ~= nil
        and fb.id ~= c.occupied_trench_id
        and not fb.under_lethal_fire
end

local function company_needs_action(cmd, c, need_by_id, snap, reserved_slots, clock_hold, now_s)
    if c.is_tank == true or is_defender_retreating(cmd, c, now_s) then
        return false
    end
    if needs_lethal_withdrawal(c, need_by_id, snap) then
        return true
    end
    if clock_hold or c.occupied_trench_id ~= nil or company_is_walking_on_order(cmd, c, now_s) then
        return false
    end
    if company_has_unblocked_open_trench(cmd, c.id, snap.own_trenches, reserved_slots, now_s) then
        return true
    end
    if has_recent_api_trench_failure(cmd, c.id, now_s) then
        return true
    end
    if #(snap.own_trenches or {}) > 0 and now_s < 15.0 then
        return false
    end
    return #(snap.own_flags or {}) > 0
        and not is_company_at_flag_post(cmd, c, snap)
        and not is_company_holding_reserve_cover(cmd, c, snap)
end

local function is_active_contest_for_flag(cur, fk, occ_tr_id, now_s)
    return cur ~= nil
        and cur.target_id ~= nil
        and cur.group_id == ('contest_' .. tostring(fk))
        and occ_tr_id ~= cur.target_id
        and (now_s - (cur.since_t or 0)) < non_trench_walk_ttl(cur.group_id)
end

local function is_active_contest_for_other_flag(cur, fk, occ_tr_id, now_s)
    return cur ~= nil
        and cur.target_id ~= nil
        and type(cur.group_id) == 'string'
        and string.sub(cur.group_id, 1, 8) == 'contest_'
        and cur.group_id ~= ('contest_' .. tostring(fk))
        and occ_tr_id ~= cur.target_id
        and (now_s - (cur.since_t or 0)) < non_trench_walk_ttl(cur.group_id)
end

local function is_company_defending_flag(cmd, c, fl, fk, tr_by_id, now_s)
    if c.valid == false or c.is_tank == true then
        return false
    end
    local cur = cmd.core.reg_owner(cmd.registry, c.id)
    if is_active_contest_for_flag(cur, fk, c.occupied_trench_id, now_s) then
        return true
    end
    if is_active_contest_for_other_flag(cur, fk, c.occupied_trench_id, now_s) then
        return false
    end
    local tr = c.occupied_trench_id and tr_by_id[c.occupied_trench_id] or nil
    if tr then
        return dist(tr.x, tr.y, fl.x, fl.y) <= 2600.0
    end
    if dist(c.x, c.y, fl.x, fl.y) <= 2400.0 then
        return true
    end
    return cur ~= nil
        and cur.group_id == 'flag_garrison'
        and cur.target_id == fk
        and (now_s - (cur.since_t or 0)) < non_trench_walk_ttl(cur.group_id)
end

local function is_company_guarding_other_flag(cmd, c, fl_id, flags, flag_counts, tr_by_id, now_s)
    for i = 1, #(flags or {}) do
        local ofl = flags[i]
        local ofk = ofl.id or i
        if ofk ~= fl_id and (flag_counts[ofk] or 0) <= 2 then
            if is_company_defending_flag(cmd, c, ofl, ofk, tr_by_id, now_s) then
                return true
            end
        end
    end
    return false
end

local function count_flag_defenders(cmd, flags, companies, trenches, now_s)
    local counts, tr_by_id = {}, {}
    for i = 1, #(trenches or {}) do
        tr_by_id[trenches[i].id] = trenches[i]
    end
    for f = 1, #(flags or {}) do
        local fl = flags[f]
        local fk = fl.id or f
        local n = 0
        for i = 1, #companies do
            if is_company_defending_flag(cmd, companies[i], fl, fk, tr_by_id, now_s) then
                n = n + 1
            end
        end
        counts[fk] = n
    end
    return counts, tr_by_id
end

local function prereserve_contest_trench_walkers(cmd, companies, tr_by_id, reserved_slots, now_s)
    for i = 1, #companies do
        local c = companies[i]
        if c.valid ~= false then
            local cur = cmd.core.reg_owner(cmd.registry, c.id)
            if
                cur
                and cur.target_id ~= nil
                and c.occupied_trench_id ~= cur.target_id
                and tr_by_id[cur.target_id] ~= nil
                and type(cur.group_id) == 'string'
                and string.sub(cur.group_id, 1, 8) == 'contest_'
                and (now_s - (cur.since_t or 0)) < 25.0
            then
                reserved_slots[cur.target_id] = (reserved_slots[cur.target_id] or 0) + 1
            end
        end
    end
end

local function flag_has_threat(fl, enemies)
    if fl.contested == true then
        return true
    end
    for i = 1, #(enemies or {}) do
        if not enemies[i].is_static and dist(fl.x, fl.y, enemies[i].x, enemies[i].y) <= 2600.0 then
            return true
        end
    end
    return false
end

local function open_trench_near_flag(cmd, uid, trenches, fl, reserved_slots, now_s)
    local best, best_d = nil, 2600.0
    for i = 1, #(trenches or {}) do
        local tr = trenches[i]
        local avail = (tr.free_slots or 1) - (reserved_slots[tr.id] or 0)
        if
            not tr.is_comm
            and avail > 0
            and not tr.under_lethal_fire
            and not is_target_blocked(cmd, uid, tr.id, now_s)
        then
            local d = dist(tr.x, tr.y, fl.x, fl.y)
            if d < best_d then
                best_d, best = d, tr
            end
        end
    end
    return best
end

local function is_unit_busy_urgent(cur, now_s)
    if not cur or cur.target_id == nil or (now_s - (cur.since_t or 0)) >= 25.0 then
        return false
    end
    return cur.sector_id == 'retake'
        or (type(cur.group_id) == 'string' and string.sub(cur.group_id, 1, 8) == 'contest_')
end

local function collect_contest_candidates(
    cmd,
    companies,
    fl,
    fk,
    flags,
    flag_counts,
    tr_by_id,
    reserved_units,
    now_s
)
    local cands = {}
    for i = 1, #companies do
        local c = companies[i]
        local cur = cmd.core.reg_owner(cmd.registry, c.id)
        if
            c.valid ~= false
            and c.is_tank ~= true
            and not reserved_units[c.id]
            and not is_unit_busy_urgent(cur, now_s)
            and not is_company_guarding_other_flag(cmd, c, fk, flags, flag_counts, tr_by_id, now_s)
            and (c.hp or 1.0) >= 0.45
            and dist(c.x, c.y, fl.x, fl.y) > 1200.0
        then
            cands[#cands + 1] = { c = c, d = dist(c.x, c.y, fl.x, fl.y) }
        end
    end
    table.sort(cands, function(a, b)
        return a.d < b.d
    end)
    return cands
end

local function collect_source_flags(cmd, u, dst_fk, flags, tr_by_id, now_s)
    local out = {}
    for i = 1, #(flags or {}) do
        local ofl = flags[i]
        local ofk = ofl.id or i
        if ofk ~= dst_fk and is_company_defending_flag(cmd, u, ofl, ofk, tr_by_id, now_s) then
            out[#out + 1] = ofk
        end
    end
    return out
end

local function dispatch_contest_unit(
    cmd,
    u,
    fl,
    fk,
    snap,
    reserved_units,
    reserved_slots,
    flag_counts,
    tr_by_id,
    now_s
)
    local src_flags = collect_source_flags(cmd, u, fk, snap.own_flags, tr_by_id, now_s)
    local grp = 'contest_' .. tostring(fk)
    local tr = open_trench_near_flag(cmd, u.id, snap.own_trenches, fl, reserved_slots, now_s)
    local tid = tr and tr.id or fk
    if
        not cmd.core.reg_transfer(
            cmd.registry,
            u.id,
            'def',
            grp,
            'RESERVE',
            now_s,
            'reinforce_contested_flag',
            true,
            tid
        )
    then
        return 0
    end
    local ok_o
    if tr then
        ok_o = cmd.issue_order(u.id, 'enter_trench', tr.id, tr.x, tr.y)
    else
        ok_o = cmd.issue_order(u.id, 'attack_move', fk, fl.x, fl.y)
    end
    if ok_o == false then
        cmd.core.reg_set_target(cmd.registry, u.id, nil)
        note_order_failed(cmd, u.id, tid, now_s, tr ~= nil)
        return 0
    end
    for i = 1, #src_flags do
        flag_counts[src_flags[i]] = math.max(0, (flag_counts[src_flags[i]] or 0) - 1)
    end
    reserved_units[u.id] = true
    if tr then
        reserved_slots[tr.id] = (reserved_slots[tr.id] or 0) + 1
    end
    flag_counts[fk] = (flag_counts[fk] or 0) + 1
    return 1
end

local function reinforce_contested_flags(
    cmd,
    snap,
    enemies,
    reserved_units,
    reserved_slots,
    flag_counts,
    tr_by_id,
    now_s
)
    if type(cmd.issue_order) ~= 'function' then
        return 0
    end
    local flags = snap.own_flags or {}
    local companies = snap.own_companies or {}
    local issued = 0
    for f = 1, #flags do
        local fl = flags[f]
        local fk = fl.id or f
        local need = 2 - (flag_counts[fk] or 0)
        if need > 0 and flag_has_threat(fl, enemies) then
            local cands = collect_contest_candidates(
                cmd,
                companies,
                fl,
                fk,
                flags,
                flag_counts,
                tr_by_id,
                reserved_units,
                now_s
            )
            local sent = 0
            for k = 1, #cands do
                if sent >= need then
                    break
                end
                local u = cands[k].c
                if not is_company_guarding_other_flag(cmd, u, fk, flags, flag_counts, tr_by_id, now_s) then
                    local ok_s = dispatch_contest_unit(
                        cmd,
                        u,
                        fl,
                        fk,
                        snap,
                        reserved_units,
                        reserved_slots,
                        flag_counts,
                        tr_by_id,
                        now_s
                    )
                    sent = sent + ok_s
                    issued = issued + ok_s
                end
            end
        end
    end
    return issued
end

local function step_defence_extensions(
    cmd,
    snap,
    enemies,
    reserved_units,
    reserved_slots,
    flag_counts,
    tr_by_id,
    clock_hold,
    now_s
)
    local issued = 0
    local dipl = type(cmd.diplomacy_rpc) == 'table' and cmd.diplomacy_rpc or nil
    if dipl and type(dipl.step_if_enabled) == 'function' then
        issued = issued + dipl.step_if_enabled(cmd, snap, enemies, reserved_units, reserved_slots, now_s)
    end
    local feat_fn = cmd.core and cmd.core.feature_enabled
    if
        type(feat_fn) == 'function'
        and feat_fn(cmd.data, 'gap7_defence_tanks', cmd.features)
        and type(cmd.defence_ops) == 'table'
    then
        if type(cmd.defence_ops.step_defence_tanks) == 'function' then
            local scfg = type(cmd.support) == 'table' and cmd.support.cfg or nil
            issued = issued
                + cmd.defence_ops.step_defence_tanks(
                    cmd,
                    snap,
                    enemies,
                    reserved_units,
                    clock_hold,
                    now_s,
                    cmd.tank_coord,
                    scfg
                )
        end
        if type(cmd.defence_ops.step_flank_and_hq) == 'function' then
            issued = issued
                + cmd.defence_ops.step_flank_and_hq(
                    cmd,
                    M,
                    snap,
                    enemies,
                    reserved_units,
                    reserved_slots,
                    flag_counts,
                    tr_by_id,
                    clock_hold,
                    now_s
                )
        end
    end
    return issued
end

local function step_company_garrisons(cmd, snap, need_by_id, reserved_units, clock_hold, now_s, enemies)
    local reserved_slots, live_set = {}, {}
    local issued, has_idle_or_threat = 0, false
    local companies = snap.own_companies or {}
    local occ_by_id = count_trench_occupants(companies)
    local flag_counts, tr_by_id = count_flag_defenders(cmd, snap.own_flags, companies, snap.own_trenches, now_s)
    prereserve_contest_trench_walkers(cmd, companies, tr_by_id, reserved_slots, now_s)
    local reserve_slot = { n = 0 }
    local close_cache = { ready = false, c1600 = nil, c1900 = nil }
    if not clock_hold then
        issued = issued
            + reinforce_contested_flags(
                cmd,
                snap,
                enemies,
                reserved_units,
                reserved_slots,
                flag_counts,
                tr_by_id,
                now_s
            )
    end
    issued = issued
        + step_defence_extensions(
            cmd,
            snap,
            enemies,
            reserved_units,
            reserved_slots,
            flag_counts,
            tr_by_id,
            clock_hold,
            now_s
        )
    for i = 1, #companies do
        local c = companies[i]
        if c.valid ~= false then
            live_set[c.id] = true
            if not reserved_units[c.id] then
                issued = issued
                    + step_one_defender(
                        cmd,
                        c,
                        snap,
                        need_by_id,
                        occ_by_id,
                        reserved_slots,
                        flag_counts,
                        reserve_slot,
                        clock_hold,
                        now_s,
                        enemies,
                        close_cache
                    )
            end
        end
    end
    for i = 1, #companies do
        local c = companies[i]
        if c.valid ~= false and not reserved_units[c.id] then
            if company_needs_action(cmd, c, need_by_id, snap, reserved_slots, clock_hold, now_s) then
                has_idle_or_threat = true
                break
            end
        end
    end
    cmd.core.reg_prune_dead(cmd.registry, live_set)
    return issued, has_idle_or_threat
end

local function check_defence_endgame(cmd, snap, enemies, now_s)
    local dipl = type(cmd.diplomacy_rpc) == 'table' and cmd.diplomacy_rpc or nil
    if not (dipl and type(dipl.step_endgame_offer) == 'function') then
        return nil, nil
    end
    local _, kind, reason = dipl.step_endgame_offer(cmd, 'defend', snap, now_s, enemies)
    return kind, reason
end

local function resolve_defence_action_reason(endgame_kind, endgame_reason, clock_hold, issued)
    if endgame_kind == 'surrender' then
        return 'SURRENDER_OFFER', endgame_reason or 'surrender'
    end
    if endgame_kind == 'ceasefire' then
        return 'CEASEFIRE_OFFER', endgame_reason or 'ceasefire'
    end
    if clock_hold then
        return 'CLOCK_HOLD', 'clock_hold'
    end
    return issued > 0 and 'DEFENCE_STEP' or 'HOLD_LINE', issued > 0 and 'need_based' or 'positions_held'
end

-- Single-owner sector executor plugging cleanly into `V2_BattleCmd_Shell.step_plugin`.
function M.step_defence(cmd, ctx, snap)
    local now_s = ctx.now
    local enemies = collect_targetable_enemies(cmd)
    queue_defense_fire(cmd, enemies, snap.own_flags, snap.own_companies)
    local endgame_kind, endgame_reason = check_defence_endgame(cmd, snap, enemies, now_s)
    local clock_hold = M.is_clock_hold_active(
        cmd.data,
        snap.time_remaining_s,
        snap.own_flags_held,
        snap.enemy_flags_held,
        snap.trench_intact,
        snap.under_bombardment
    )
    local reserved_units = {}
    local issued = execute_lost_target_retakes(cmd, snap, reserved_units, now_s)
    if not clock_hold then
        issued = issued + step_relief_rotations(cmd, snap, reserved_units, now_s)
    end
    local evals =
        M.evaluate_garrison_need(cmd.data, snap.own_trenches or {}, enemies, snap.own_flags or {}, snap)
    local need_by_id = {}
    for i = 1, #evals do
        need_by_id[evals[i].trench_id] = evals[i]
    end
    local garr_issued, has_idle_or_threat =
        step_company_garrisons(cmd, snap, need_by_id, reserved_units, clock_hold, now_s, enemies)
    issued = issued + garr_issued + dispatch_fire_and_reinforce(cmd, snap, now_s)
    local action, reason = resolve_defence_action_reason(endgame_kind, endgame_reason, clock_hold, issued)
    if issued > 0 or endgame_kind ~= nil then
        local line = cmd.core.format_decision(now_s, cmd.side, 'sector', action, issued, reason)
        record_decision(cmd, line)
        ctx.log(line)
        if issued > 0 then
            ctx.note_valid_order(now_s)
        end
    end
    return {
        action = action,
        reason = reason,
        issued = issued,
        issued_valid_order = issued > 0,
        has_idle_or_threat = has_idle_or_threat,
        clock_hold = clock_hold,
        endgame_offer = endgame_kind,
    }
end

return M
