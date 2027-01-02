-- Step 3 Combined-Arms Attack & Step-by-Step Consolidation (`new-battle-commander` OpenSpec).
-- Pure `stds.v2` Lua 5.1: zero globals, zero engine handles, SaveLoad-safe plain attack state.
-- Pluggable `step_attack(cmd, ctx, snap)` inside the single-owner `V2_BattleCmd_Shell`:
--   * Fog-strict weak-spot axis scoring, flank roll-up, time reachability when clock supplied (A01, A07, A13, A14)
--   * Covered staging through connected trenches & known wire-breach routing (A02, A06, MERGE #6)
--   * Pin-and-manoeuvre, barrage-lift timing, smoke sightline screening (A01, A03, A04, MERGE #1)
--   * Two-lane staggered waves, second-point reserve-fixing pressure, tank leash (A11, A12, MERGE #5)
--   * Halt/bypass call-off, bite-and-hold line consolidation, early support move (A05, A07, A13, A14)
--   * Batched reinforcements & campaign ceasefire dispatch (MERGE #10, #11)

local M = {}

local function dist(ax, ay, bx, by)
    local dx = (bx or 0) - (ax or 0)
    local dy = (by or 0) - (ay or 0)
    return math.sqrt(dx * dx + dy * dy)
end

local function clamp(v, lo, hi)
    if v < lo then
        return lo
    end
    if v > hi then
        return hi
    end
    return v
end

local function point_to_segment_dist(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local len2 = dx * dx + dy * dy
    if len2 <= 1e-6 then
        return dist(px, py, ax, ay)
    end
    local t = clamp(((px - ax) * dx + (py - ay) * dy) / len2, 0.0, 1.0)
    return dist(px, py, ax + t * dx, ay + t * dy)
end

local function atk_cfg(data)
    return type(data) == 'table' and data.ATTACK or {}
end

local function ensure_attack_state(cmd)
    if type(cmd.attack) ~= 'table' then
        cmd.attack = {
            phase = 'RECON',
            phase_since_t = 0.0,
            assault_since_t = -1.0,
            axis_id = nil,
            axis_x = nil,
            axis_y = nil,
            axis_kind = nil,
            secondary_id = nil,
            last_captured_x = nil,
            last_captured_y = nil,
            initial_enemy_flags = nil,
            initial_enemy_flag_ids = nil,
            captured_flags = 0,
            axis_losses = 0.0,
            prev_live_inf = nil,
            failed_axes = {},
            early_gun_target_id = nil,
            ceasefire_offered = false,
            last_reinforce_t = -999.0,
            last_fire_t = -999.0,
            barrage_end_t = 0.0,
            suppression_end_t = 0.0,
        }
    end
    return cmd.attack
end

local function export_id_map(tbl)
    local ids, vals = {}, {}
    for k, v in pairs(tbl or {}) do
        if type(k) == 'number' and type(v) == 'number' then
            ids[#ids + 1] = k
            vals[#vals + 1] = v
        end
    end
    return ids, vals
end

local function export_id_set(tbl)
    local ids = {}
    for k, v in pairs(tbl or {}) do
        if v and type(k) == 'number' then
            ids[#ids + 1] = k
        end
    end
    table.sort(ids)
    return ids
end

function M.export_state(cmd)
    local st = ensure_attack_state(cmd)
    local failed_ids, failed_exp = export_id_map(st.failed_axes)
    return {
        phase = st.phase,
        phase_since_t = st.phase_since_t,
        assault_since_t = st.assault_since_t,
        axis_id = st.axis_id,
        axis_x = st.axis_x,
        axis_y = st.axis_y,
        axis_kind = st.axis_kind,
        secondary_id = st.secondary_id,
        last_captured_x = st.last_captured_x,
        last_captured_y = st.last_captured_y,
        initial_enemy_flags = st.initial_enemy_flags,
        initial_enemy_flag_ids = export_id_set(st.initial_enemy_flag_ids),
        captured_flags = st.captured_flags,
        axis_losses = st.axis_losses,
        prev_live_inf = st.prev_live_inf,
        failed_ids = failed_ids,
        failed_exp = failed_exp,
        early_gun_target_id = st.early_gun_target_id,
        ceasefire_offered = st.ceasefire_offered == true,
        last_reinforce_t = st.last_reinforce_t,
        last_fire_t = st.last_fire_t,
        barrage_end_t = st.barrage_end_t,
        suppression_end_t = st.suppression_end_t,
    }
end

local function hydrate_pairs(ids, vals)
    local out = {}
    if type(ids) == 'table' and type(vals) == 'table' then
        for i = 1, #ids do
            out[ids[i]] = tonumber(vals[i]) or 0
        end
    end
    return out
end

local function hydrate_set(ids)
    if type(ids) ~= 'table' or #ids == 0 then
        return nil
    end
    local out = {}
    for i = 1, #ids do
        out[ids[i]] = true
    end
    return out
end

function M.hydrate_state(cmd, saved)
    if type(saved) ~= 'table' then
        return false
    end
    local st = ensure_attack_state(cmd)
    st.phase = tostring(saved.phase or 'RECON')
    st.phase_since_t = tonumber(saved.phase_since_t) or 0.0
    st.assault_since_t = tonumber(saved.assault_since_t) or -1.0
    st.axis_id = saved.axis_id
    st.axis_x = tonumber(saved.axis_x)
    st.axis_y = tonumber(saved.axis_y)
    st.axis_kind = saved.axis_kind
    st.secondary_id = saved.secondary_id
    st.last_captured_x = tonumber(saved.last_captured_x)
    st.last_captured_y = tonumber(saved.last_captured_y)
    st.initial_enemy_flags = tonumber(saved.initial_enemy_flags)
    st.initial_enemy_flag_ids = hydrate_set(saved.initial_enemy_flag_ids)
    st.captured_flags = tonumber(saved.captured_flags) or 0
    st.axis_losses = tonumber(saved.axis_losses) or 0.0
    st.prev_live_inf = tonumber(saved.prev_live_inf)
    st.early_gun_target_id = saved.early_gun_target_id
    st.ceasefire_offered = saved.ceasefire_offered == true
    st.last_reinforce_t = tonumber(saved.last_reinforce_t) or -999.0
    st.last_fire_t = tonumber(saved.last_fire_t) or -999.0
    st.barrage_end_t = tonumber(saved.barrage_end_t) or 0.0
    st.suppression_end_t = tonumber(saved.suppression_end_t) or 0.0
    st.failed_axes = hydrate_pairs(saved.failed_ids, saved.failed_exp)
    return true
end

local function prune_failed_axes(failed_axes, now_s)
    for id, exp_t in pairs(failed_axes) do
        if (tonumber(exp_t) or 0) <= now_s then
            failed_axes[id] = nil
        end
    end
end

local function nearest_own_trench_dist(own_trenches, ax, ay, hq)
    local best = hq and dist(hq.x, hq.y, ax, ay) or 12000.0
    for i = 1, #(own_trenches or {}) do
        local tr = own_trenches[i]
        if not tr.is_comm then
            local d = dist(tr.x, tr.y, ax, ay)
            if d < best then
                best = d
            end
        end
    end
    return best
end

local function tally_sector_weapon(w, axis, rad, mg_r, mort_r, counts)
    if w.destroyed == true then
        return
    end
    local d = dist(w.x, w.y, axis.x, axis.y)
    if w.is_mg and d <= mg_r then
        if w.is_concrete then
            counts.concrete_mgs = counts.concrete_mgs + 1
        else
            counts.mgs = counts.mgs + 1
        end
    elseif w.is_mortar and d <= mort_r then
        counts.mortars = counts.mortars + 1
    elseif w.is_wire and d <= rad then
        counts.wires = counts.wires + 1
    elseif w.is_at_cannon and d <= mg_r then
        counts.at_cannons = counts.at_cannons + 1
    end
end

-- Fog-strict sector assessment using revealed static works and spotted ground contacts only.
function M.assess_sector(data, axis, enemy_weapons, contacts)
    local cfg = atk_cfg(data)
    local rad = cfg.sector_radius_u or 2800.0
    local mg_r = cfg.mg_threat_radius_u or 4000.0
    local mort_r = cfg.mortar_threat_radius_u or 4800.0
    local counts = { mgs = 0, concrete_mgs = 0, mortars = 0, wires = 0, at_cannons = 0 }
    for i = 1, #(enemy_weapons or {}) do
        tally_sector_weapon(enemy_weapons[i], axis, rad, mg_r, mort_r, counts)
    end
    local spotted_defs = 0.0
    for i = 1, #(contacts or {}) do
        local c = contacts[i]
        if not c.is_static and dist(c.x, c.y, axis.x, axis.y) <= rad then
            spotted_defs = spotted_defs + (c.is_tank and 1.3 or 1.0)
        end
    end
    counts.spotted_defs = spotted_defs
    counts.is_strongpoint = (counts.mgs + counts.concrete_mgs >= 2)
        or (counts.concrete_mgs >= 1)
        or (spotted_defs >= 3.0)
    return counts
end

local function is_axis_time_reachable(cfg, d_jump, time_remaining_s)
    if type(time_remaining_s) ~= 'number' then
        return true
    end
    local speed = math.max(50.0, cfg.infantry_speed_u or 150.0)
    return ((d_jump / speed) + 90.0) <= time_remaining_s
end

local function candidate_bonuses(cfg, cand, st, failed_axes)
    local bonus = 0.0
    if cand.kind == 'CONTROL_POINT' and math.abs(cand.x or 0) >= 2200.0 then
        bonus = bonus + (cfg.flank_edge_bonus or 550.0)
    end
    if cand.kind == 'CONTROL_POINT' and st.last_captured_x ~= nil then
        local d_last = dist(cand.x, cand.y, st.last_captured_x, st.last_captured_y)
        if d_last <= (cfg.flank_rollup_dist_u or 5200.0) then
            bonus = bonus + (cfg.flank_rollup_bonus or 900.0)
        end
    end
    if failed_axes and failed_axes[cand.id] ~= nil then
        bonus = bonus - (cfg.failed_axis_penalty or 7500.0)
    end
    return bonus
end

local function score_candidate_axis(cfg, cand, intel, d_jump, st, failed_axes)
    local base = cfg.cp_base_score or 5000.0
    if cand.kind == 'HQ' then
        local bt = (st.captured_flags or 0) >= 2 and (cfg.hq_breakthrough_bonus or 4500.0) or 0.0
        base = (cfg.hq_base_score or 1200.0) + bt
    end
    local pen = (d_jump / 1000.0) * (cfg.dist_penalty_per_1000u or 240.0)
        + intel.mgs * (cfg.mg_penalty or 950.0)
        + intel.concrete_mgs * (cfg.concrete_mg_penalty or 1500.0)
        + intel.mortars * (cfg.mortar_penalty or 420.0)
        + intel.wires * (cfg.wire_penalty or 240.0)
        + intel.spotted_defs * (cfg.spotted_defender_penalty or 720.0)
    return base - pen + candidate_bonuses(cfg, cand, st, failed_axes)
end

local function collect_axis_candidates(cfg, snap, st)
    local cands = {}
    local eflags = snap.enemy_flags or {}
    for i = 1, #eflags do
        local f = eflags[i]
        cands[#cands + 1] = { id = f.id, x = f.x, y = f.y, kind = 'CONTROL_POINT' }
    end
    local ehq = snap.enemy_hq
    if ehq ~= nil and (#eflags == 0 or (st.captured_flags or 0) >= 2) then
        local live_n = #(snap.own_companies or {})
        local res_frac = (snap.corps_stock or 0) / math.max(1, snap.desired_companies or 16)
        local min_res = cfg.min_hq_push_reserve_frac or 0.30
        if #eflags == 0 or res_frac >= min_res or live_n >= 10 then
            cands[#cands + 1] = { id = ehq.id or -1, x = ehq.x, y = ehq.y, kind = 'HQ' }
        end
    end
    return cands
end

-- Rule 1 (A01, A07, A13, A14): fog-strict weak-spot axis selection with reachability & flank roll-up.
function M.select_weak_spot_axis(data, snap, contacts, st, now_s)
    local cfg = atk_cfg(data)
    prune_failed_axes(st.failed_axes or {}, now_s or 0)
    local cands = collect_axis_candidates(cfg, snap, st)
    if #cands == 0 then
        return nil, nil, 'no_enemy_objectives_remaining', nil
    end
    local scored, reachable = {}, {}
    for i = 1, #cands do
        local c = cands[i]
        local intel = M.assess_sector(data, c, snap.enemy_weapons, contacts)
        local d_jump = nearest_own_trench_dist(snap.own_trenches, c.x, c.y, snap.own_hq)
        local row = {
            cand = c,
            intel = intel,
            score = score_candidate_axis(cfg, c, intel, d_jump, st, st.failed_axes),
            reachable = is_axis_time_reachable(cfg, d_jump, snap.time_remaining_s),
        }
        scored[#scored + 1] = row
        if row.reachable then
            reachable[#reachable + 1] = row
        end
    end
    local pool = #reachable > 0 and reachable or scored
    table.sort(pool, function(a, b)
        if a.score == b.score then
            return (a.cand.id or 0) < (b.cand.id or 0)
        end
        return a.score > b.score
    end)
    local best = pool[1]
    local secondary = (#pool >= 2 and pool[2].cand.kind == 'CONTROL_POINT') and pool[2].cand or nil
    local reason = best.cand.kind == 'HQ' and 'breakthrough_enemy_hq'
        or (best.intel.is_strongpoint and 'strongpoint_prep_required' or 'weak_spot_flank_axis')
    return best.cand, best.intel, reason, secondary
end

-- Rule 2 (A06): choose covered connected trench path when within staging deadline.
function M.plan_covered_staging_route(core, field_map, start_tr_id, goal_tr_id, deadline_s, open_dist_u)
    local open_s = (tonumber(open_dist_u) or 1500) / 150.0
    if start_tr_id ~= nil and goal_tr_id ~= nil and field_map ~= nil then
        local path = core.field_bfs_path(field_map, start_tr_id, goal_tr_id)
        if path and #path >= 2 then
            local covered_s = math.max(1.0, (#path - 1) * 6.0)
            if deadline_s == nil or covered_s <= deadline_s then
                return {
                    mode = 'covered_trench',
                    path = path,
                    exposed_s = 0.0,
                    reason = 'connected_trench_cover',
                }
            end
        end
    end
    return { mode = 'direct_staging', path = {}, exposed_s = open_s, reason = 'no_covered_path_in_deadline' }
end

local function find_blocking_wire(from_pos, to_pos, wires, block_r)
    for i = 1, #(wires or {}) do
        local w = wires[i]
        if
            w.destroyed ~= true
            and point_to_segment_dist(w.x, w.y, from_pos.x, from_pos.y, to_pos.x, to_pos.y) <= block_r
        then
            return w
        end
    end
    return nil
end

local function find_best_safe_breach(from_pos, to_pos, breaches)
    local best_br, best_d = nil, 1e18
    for i = 1, #(breaches or {}) do
        local b = breaches[i]
        if b.safe ~= false then
            local d = dist(from_pos.x, from_pos.y, b.x, b.y) + dist(b.x, b.y, to_pos.x, to_pos.y)
            if d < best_d then
                best_d, best_br = d, b
            end
        end
    end
    return best_br
end

local function find_covering_mg(wire, enemy_weapons, mg_r)
    for i = 1, #(enemy_weapons or {}) do
        local mg = enemy_weapons[i]
        if
            mg.is_mg
            and mg.destroyed ~= true
            and mg.suppressed ~= true
            and dist(mg.x, mg.y, wire.x, wire.y) <= mg_r
        then
            return mg
        end
    end
    return nil
end

-- Rule 3 (A02, MERGE #6): wire-MG lockout and routing through known wire breach.
function M.plan_wire_breach_crossing(data, from_pos, to_pos, wires, breaches, enemy_weapons)
    local cfg = atk_cfg(data)
    local blocked_wire = find_blocking_wire(from_pos, to_pos, wires, cfg.wire_block_radius_u or 1200.0)
    if not blocked_wire then
        return { action = 'DIRECT_CLEAR', waypoint = nil, blocked = false, reason = 'lane_clear_of_wire' }
    end
    local best_br = find_best_safe_breach(from_pos, to_pos, breaches)
    if best_br then
        return {
            action = 'ROUTE_BREACH',
            waypoint = { x = best_br.x, y = best_br.y, id = best_br.id },
            blocked = false,
            reason = 'known_wire_breach_gap',
        }
    end
    local mg = find_covering_mg(blocked_wire, enemy_weapons, cfg.mg_threat_radius_u or 4000.0)
    if mg then
        return {
            action = 'LOCKOUT_SUPPRESS_AND_BREACH',
            waypoint = nil,
            blocked = true,
            mg_target = mg,
            wire_target = blocked_wire,
            reason = 'wire_mg_lockout',
        }
    end
    return {
        action = 'BREACH_WIRE',
        waypoint = nil,
        blocked = true,
        wire_target = blocked_wire,
        reason = 'breach_uncovered_wire',
    }
end

-- Rule 4 (A04): place smoke strictly across the observer-to-crossing sightline ray.
function M.compute_smoke_screen_point(observer_pos, crossing_from, crossing_to)
    local mid_x = (crossing_from.x + crossing_to.x) * 0.5
    local mid_y = (crossing_from.y + crossing_to.y) * 0.5
    if not observer_pos then
        return { x = mid_x, y = mid_y, reason = 'smoke_crossing_midpoint' }
    end
    local sx = observer_pos.x + (mid_x - observer_pos.x) * 0.40
    local sy = observer_pos.y + (mid_y - observer_pos.y) * 0.40
    return { x = sx, y = sy, reason = 'smoke_observer_sightline' }
end

-- Rule 5 (A03): barrage-lift departure timing & friendly-safety check.
function M.is_barrage_safe_to_fire(data, tx, ty, own_companies)
    local lift_r = atk_cfg(data).barrage_lift_radius_u or 1050.0
    for i = 1, #(own_companies or {}) do
        local c = own_companies[i]
        if c.valid ~= false and dist(c.x, c.y, tx, ty) <= lift_r then
            return false
        end
    end
    return true
end

function M.should_launch_on_barrage_lift(now_s, barrage_end_t, suppression_end_t, transit_s)
    local arrival_t = now_s + (tonumber(transit_s) or 8.0)
    return arrival_t >= (tonumber(barrage_end_t) or 0) and arrival_t <= (tonumber(suppression_end_t) or 1e9)
end

local function find_lead_infantry(wave_infantry, axis)
    local lead_inf, best_d = nil, 1e18
    for i = 1, #(wave_infantry or {}) do
        local inf = wave_infantry[i]
        if inf.valid ~= false and inf.is_tank ~= true then
            local d = dist(inf.x, inf.y, axis.x, axis.y)
            if d < best_d then
                best_d, lead_inf = d, inf
            end
        end
    end
    return lead_inf, best_d
end

local function find_unsuppressed_at_cannon(axis, enemy_weapons, at_r)
    for i = 1, #(enemy_weapons or {}) do
        local w = enemy_weapons[i]
        if
            w.is_at_cannon
            and w.destroyed ~= true
            and w.suppressed ~= true
            and dist(axis.x, axis.y, w.x, w.y) <= at_r
        then
            return w
        end
    end
    return nil
end

local function find_suppressing_mg(lead_inf, enemy_weapons)
    local best, best_d = nil, 2600.0
    for i = 1, #(enemy_weapons or {}) do
        local w = enemy_weapons[i]
        if w.is_mg and w.destroyed ~= true and w.suppressed ~= true and w.id ~= nil then
            local d = dist(lead_inf.x, lead_inf.y, w.x, w.y)
            if d < best_d then
                best_d, best = d, w
            end
        end
    end
    return best
end

-- Rule 6 (MERGE #5): tank-infantry leash (<=600 u ahead of Wave 1) & AT cannon avoidance.
function M.plan_tank_escort(data, tank, wave_infantry, axis, enemy_weapons)
    local cfg = atk_cfg(data)
    local lead_inf, best_d = find_lead_infantry(wave_infantry, axis)
    if not lead_inf then
        return { action = 'HOLD_NO_ESCORT', reason = 'tanks_wait_for_infantry_escort' }
    end
    if lead_inf.suppressed == true then
        local mg = find_suppressing_mg(lead_inf, enemy_weapons)
        return {
            action = 'HALT_SUPPRESS_MG',
            x = tank.x,
            y = tank.y,
            mg_id = mg and mg.id or nil,
            reason = 'escort_pinned_halt_and_cover',
        }
    end
    local at = find_unsuppressed_at_cannon(axis, enemy_weapons, cfg.at_cannon_radius_u or 2500.0)
    if at then
        return {
            action = 'AVOID_AT_CANNON',
            fire_target = at,
            reason = 'unsuppressed_at_cannon_covering_lane',
        }
    end
    local leash = data.TANK_LEASH_U or 600.0
    if (best_d - dist(tank.x, tank.y, axis.x, axis.y)) > leash then
        return {
            action = 'HOLD_LEASH',
            x = lead_inf.x,
            y = lead_inf.y,
            reason = 'within_600u_infantry_leash',
        }
    end
    return { action = 'ADVANCE_WITH_WAVE', x = axis.x, y = axis.y, reason = 'escorted_armor_advance' }
end

local function contact_near_any_flag(c, flags, radius)
    for f = 1, #flags do
        if dist(c.x, c.y, flags[f].x, flags[f].y) <= radius then
            return true
        end
    end
    return false
end

local function count_own_line_threats(contacts, hq, hq_r, own_flags, threat_r)
    local near_hq, near_line = 0, 0
    for i = 1, #(contacts or {}) do
        local c = contacts[i]
        if not c.is_static then
            if hq and dist(c.x, c.y, hq.x, hq.y) <= hq_r then
                near_hq = near_hq + 1
            end
            if contact_near_any_flag(c, own_flags, threat_r) then
                near_line = near_line + 1
            end
        end
    end
    return near_hq, near_line
end

-- Rule 7 (Flexible own-line defense, never a permanent garrison).
function M.compute_own_line_need(data, snap, contacts, post_calloff)
    local cfg = atk_cfg(data)
    if #(snap.lost_targets or {}) > 0 then
        return cfg.retake_holders or 6, 'retake_lost_own_flag'
    end
    local near_hq, near_line = count_own_line_threats(
        contacts,
        snap.own_hq,
        cfg.hq_crisis_radius_u or 3800.0,
        snap.own_flags or {},
        cfg.own_line_threat_radius_u or 4600.0
    )
    if near_hq >= 2 then
        return cfg.crisis_holders or 4, 'own_hq_crisis'
    end
    if near_line >= 2 then
        return math.min(cfg.max_line_holders or 3, near_line), 'own_line_local_threat'
    end
    return post_calloff and 2 or 0, post_calloff and 'post_calloff_cover_screen' or 'no_own_line_threat'
end

-- Rule 8 (A14): early mobile gun repositioning before the first flag falls.
function M.plan_early_gun_reposition(data, snap, current_axis, next_axis)
    if not (current_axis and next_axis) then
        return nil
    end
    if (tonumber(current_axis.capture_progress_frac) or 0.0) < 0.60 then
        return nil
    end
    local mobile_guns = snap.mobile_guns or {}
    if #mobile_guns < 2 then
        return nil
    end
    local cfg = atk_cfg(data)
    local d_next = nearest_own_trench_dist(snap.own_trenches, next_axis.x, next_axis.y, snap.own_hq)
    if not is_axis_time_reachable(cfg, d_next, snap.time_remaining_s) then
        return nil
    end
    local spare = mobile_guns[2]
    return {
        gun_id = spare.id,
        next_axis_id = next_axis.id,
        x = (spare.x + next_axis.x) * 0.5,
        y = (spare.y + next_axis.y) * 0.5,
        reason = 'early_mobile_gun_reposition',
    }
end

local function collect_targetable_contacts(cmd)
    local out = {}
    for _, c in pairs(cmd.intel.contacts) do
        if cmd.core.intel_targetable(cmd.intel, c.id) then
            out[#out + 1] = c
        end
    end
    return out
end

local function sort_trench_rows(rows)
    table.sort(rows, function(a, b)
        return a.s < b.s
    end)
    local out = {}
    for i = 1, #rows do
        out[i] = rows[i].tr
    end
    return out
end

-- Select enemy firing trenches strictly INSIDE flag capture radius first, front-most first.
local function select_front_enemy_trenches(enemy_trenches, axis, max_r, cap_r, own_hq)
    local hq_y = own_hq and own_hq.y or 0.0
    local inside, outside = {}, {}
    for i = 1, #(enemy_trenches or {}) do
        local tr = enemy_trenches[i]
        if not tr.is_comm then
            local d_flag = dist(tr.x, tr.y, axis.x, axis.y)
            if d_flag <= max_r then
                local row = {
                    tr = tr,
                    s = math.abs((tr.y or 0) - hq_y) * 0.90 + d_flag * 0.45 - math.abs(tr.x or 0) * 0.10,
                }
                if d_flag <= cap_r then
                    inside[#inside + 1] = row
                else
                    outside[#outside + 1] = row
                end
            end
        end
    end
    local res = sort_trench_rows(inside)
    local tail = sort_trench_rows(outside)
    for i = 1, #tail do
        res[#res + 1] = tail[i]
    end
    return res
end

local function collect_axis_all_trenches(snap, axis, rad)
    local src = snap.all_trenches or snap.enemy_trenches or {}
    local rows = {}
    for i = 1, #src do
        local tr = src[i]
        local d = dist(tr.x, tr.y, axis.x, axis.y)
        if not tr.is_comm and d <= rad then
            rows[#rows + 1] = { tr = tr, s = d }
        end
    end
    return sort_trench_rows(rows)
end

local function select_jump_off_trenches(own_trenches, axis, band_u)
    local scored = {}
    for i = 1, #(own_trenches or {}) do
        local tr = own_trenches[i]
        if not tr.is_comm then
            scored[#scored + 1] = { tr = tr, d = dist(tr.x, tr.y, axis.x, axis.y) }
        end
    end
    table.sort(scored, function(a, b)
        return a.d < b.d
    end)
    if #scored == 0 then
        return {}
    end
    local limit = scored[1].d + band_u
    local out = {}
    for i = 1, #scored do
        if scored[i].d <= limit then
            out[#out + 1] = scored[i].tr
        end
    end
    return out
end

local function count_in_trenches(companies, tr_list)
    local set = {}
    for i = 1, #tr_list do
        set[tr_list[i].id] = true
    end
    local n = 0
    for i = 1, #companies do
        if companies[i].occupied_trench_id ~= nil and set[companies[i].occupied_trench_id] then
            n = n + 1
        end
    end
    return n
end

-- Count friendly infantry inside ANY firing trench (own or enemy) within capture radius of axis.
-- Crucial: once our infantry take an enemy trench, its owner flips to us and moves into `own_trenches`!
local function count_in_axis_foothold(companies, snap, axis, cap_r)
    local near = collect_axis_all_trenches(snap, axis, cap_r)
    return count_in_trenches(companies, near)
end

local function count_advancing_near_axis(companies, axis, threshold_d)
    local n = 0
    for i = 1, #companies do
        local c = companies[i]
        if dist(c.x, c.y, axis.x, axis.y) <= threshold_d then
            n = n + 1
        end
    end
    return n
end

local function collect_wire_list(weapons)
    local out = {}
    for i = 1, #(weapons or {}) do
        if weapons[i].is_wire and weapons[i].destroyed ~= true then
            out[#out + 1] = weapons[i]
        end
    end
    return out
end

local function queue_wire_and_mg_fire(cmd, snap, axis, jump, own_cos)
    local cfg = atk_cfg(cmd.data)
    local weapons = snap.enemy_weapons or {}
    if #jump > 0 then
        local wp = M.plan_wire_breach_crossing(
            cmd.data,
            jump[1],
            axis,
            collect_wire_list(weapons),
            snap.wire_breaches,
            weapons
        )
        if wp.mg_target and M.is_barrage_safe_to_fire(cmd.data, wp.mg_target.x, wp.mg_target.y, own_cos) then
            cmd.core.fire_request(cmd.fire_desk, {
                kind = 'counter_mg',
                x = wp.mg_target.x,
                y = wp.mg_target.y,
                target_id = wp.mg_target.id,
                reason = 'suppress_wire_covering_mg',
            })
        end
        if
            wp.wire_target and M.is_barrage_safe_to_fire(cmd.data, wp.wire_target.x, wp.wire_target.y, own_cos)
        then
            cmd.core.fire_request(cmd.fire_desk, {
                kind = 'barrage_lift',
                x = wp.wire_target.x,
                y = wp.wire_target.y,
                target_id = wp.wire_target.id,
                reason = 'breach_lane_wire',
            })
        end
    end
    local mg_r = cfg.mg_threat_radius_u or 4000.0
    for i = 1, #weapons do
        local w = weapons[i]
        if
            w.is_mg
            and w.destroyed ~= true
            and w.suppressed ~= true
            and dist(w.x, w.y, axis.x, axis.y) <= mg_r
            and M.is_barrage_safe_to_fire(cmd.data, w.x, w.y, own_cos)
        then
            cmd.core.fire_request(cmd.fire_desk, {
                kind = 'counter_mg',
                x = w.x,
                y = w.y,
                target_id = w.id,
                reason = 'suppress_covering_mg',
            })
            break
        end
    end
end

local function pick_vanguard_company(own_cos, target)
    local best, best_d = nil, 1e18
    for i = 1, #(own_cos or {}) do
        local c = own_cos[i]
        if c and c.valid ~= false and not c.is_tank and c.x ~= nil and c.y ~= nil then
            local d = dist(c.x, c.y, target.x, target.y)
            if d < best_d then
                best, best_d = c, d
            end
        end
    end
    return best
end

local function queue_trench_harass_fire(cmd, enemy_axis_trs)
    for i = 1, #(enemy_axis_trs or {}) do
        local tr = enemy_axis_trs[i]
        if tr and tr.visible ~= false and tr.is_concrete ~= true and (tonumber(tr.tier) or 1) <= 1 then
            cmd.core.fire_request(cmd.fire_desk, {
                kind = 'trench_harass',
                x = tr.x,
                y = tr.y,
                target_id = tr.id,
                visible = tr.visible,
                trench_tier = tonumber(tr.tier) or 1,
                is_concrete = false,
                reason = 'harass_soft_front_trench',
            })
            return
        end
    end
end

local function queue_barrage_and_pin(cmd, st, axis, enemy_axis_trs, own_cos, contacts)
    local cfg = atk_cfg(cmd.data)
    local deep_n = math.max(1, #(enemy_axis_trs or {}))
    for i = 1, math.min(2, #enemy_axis_trs) do
        local tr = enemy_axis_trs[i]
        if M.is_barrage_safe_to_fire(cmd.data, tr.x, tr.y, own_cos) then
            local vg = pick_vanguard_company(own_cos, tr)
            local facing = (vg and cmd.core.rolling_facing_deg)
                    and cmd.core.rolling_facing_deg(tr.x - vg.x, tr.y - vg.y)
                or 0.0
            cmd.core.fire_request(cmd.fire_desk, {
                kind = 'barrage_lift',
                x = tr.x,
                y = tr.y,
                target_id = tr.id,
                trenched = true,
                deep_lines = deep_n,
                facing = facing,
                vanguard = (st.phase == 'ASSAULT') and vg or nil,
                reason = 'prep_and_lift_enemy_trench',
            })
        end
    end
    if
        type(cmd.core.feature_enabled) ~= 'function'
        or cmd.core.feature_enabled(cmd.data, 'support_producers')
    then
        queue_trench_harass_fire(cmd, enemy_axis_trs)
        cmd.core.queue_cluster_fire_requests(cmd.fire_desk, contacts, own_cos, cmd.data)
    end
    local sec_r = cfg.sector_radius_u or 2800.0
    for i = 1, #contacts do
        local e = contacts[i]
        if
            dist(e.x, e.y, axis.x, axis.y) <= sec_r and M.is_barrage_safe_to_fire(cmd.data, e.x, e.y, own_cos)
        then
            cmd.core.fire_request(cmd.fire_desk, {
                kind = 'pin_target',
                x = e.x,
                y = e.y,
                target_id = e.id,
                reason = 'pin_sector_defenders',
            })
            break
        end
    end
end

local function should_fire_this_tick(cfg, st, snap, staged_n, own_n, now_s)
    local cd = cfg.fire_cooldown_s or 22.0
    if (now_s - (st.last_fire_t or -999.0)) < cd then
        return false
    end
    local sup = tonumber(snap.supply) or 0
    if st.phase == 'ASSAULT' then
        return sup >= (cfg.fire_supply_floor or 160.0)
    end
    if st.phase == 'STAGE_AND_PREP' then
        local min_stage = math.min(cfg.min_assault_size or 4, math.max(1, own_n or 1))
        local ready = (staged_n >= min_stage) or ((now_s - (st.phase_since_t or now_s)) >= 12.0)
        return ready and sup >= (cfg.prep_fire_supply_floor or 320.0)
    end
    return false
end

local function queue_at_cannon_fire(cmd, snap, axis, tanks, own_cos)
    if #(tanks or {}) == 0 then
        return
    end
    local at =
        find_unsuppressed_at_cannon(axis, snap.enemy_weapons, atk_cfg(cmd.data).at_cannon_radius_u or 2500.0)
    if at and M.is_barrage_safe_to_fire(cmd.data, at.x, at.y, own_cos) then
        cmd.core.fire_request(cmd.fire_desk, {
            kind = 'barrage_lift',
            x = at.x,
            y = at.y,
            target_id = at.id,
            reason = 'suppress_at_cannon_for_tanks',
        })
    end
end

local function queue_attack_fire(cmd, st, snap, axis, enemy_axis_trs, own_cos, tanks, contacts, now_s)
    cmd.core.fire_clear(cmd.fire_desk)
    if not axis then
        return
    end
    local cfg = atk_cfg(cmd.data)
    local jump = select_jump_off_trenches(snap.own_trenches, axis, cfg.jump_off_band_u or 2600.0)
    local staged_n = count_in_trenches(own_cos, jump)
    if not should_fire_this_tick(cfg, st, snap, staged_n, #own_cos, now_s) then
        return
    end
    queue_wire_and_mg_fire(cmd, snap, axis, jump, own_cos)
    queue_at_cannon_fire(cmd, snap, axis, tanks, own_cos)
    if cmd.profile and (cmd.profile.smoke or cmd.profile.has_smoke) and #jump > 0 then
        local obs_pt = enemy_axis_trs[1] or axis
        local sp = M.compute_smoke_screen_point(obs_pt, jump[1], obs_pt)
        cmd.core.fire_request(cmd.fire_desk, {
            kind = 'smoke_screen',
            x = sp.x,
            y = sp.y,
            watcher = obs_pt,
            crossing_from = jump[1],
            crossing_to = obs_pt,
            target_id = axis.id,
            reason = sp.reason,
        })
    end
    queue_barrage_and_pin(cmd, st, axis, enemy_axis_trs, own_cos, contacts)
end

local function is_walking_attack_order(cmd, c, now_s, commit_s, breach_wp)
    if c.occupied_trench_id ~= nil then
        return false
    end
    local rec = cmd.core.reg_owner(cmd.registry, c.id)
    if not rec then
        return false
    end
    if rec.group_id == 'breach_walk' then
        if breach_wp ~= nil and dist(c.x, c.y, breach_wp.x, breach_wp.y) <= 450.0 then
            return false
        end
        return (now_s - (rec.since_t or 0)) < commit_s
    end
    local limit = rec.group_id == 'assault' and math.max(commit_s, 70.0) or commit_s
    return (now_s - (rec.since_t or 0)) < limit
end

local function build_trench_id_set(trenches)
    local set = {}
    for i = 1, #(trenches or {}) do
        set[trenches[i].id] = true
    end
    return set
end

local function find_trench_by_id(trenches, tr_id)
    if tr_id == nil then
        return nil
    end
    for i = 1, #(trenches or {}) do
        if trenches[i].id == tr_id then
            return trenches[i]
        end
    end
    return nil
end

local function nearest_open_trench(c, trenches, reserved)
    local best, best_d = nil, 1e18
    for i = 1, #(trenches or {}) do
        local tr = trenches[i]
        local avail = (tr.free_slots or 2) - (reserved[tr.id] or 0)
        if not tr.is_comm and avail > 0 then
            local d = dist(c.x, c.y, tr.x, tr.y)
            if d < best_d then
                best_d, best = d, tr
            end
        end
    end
    return best
end

local function feat_on(cmd, key)
    return type(cmd.core.feature_enabled) ~= 'function' or cmd.core.feature_enabled(cmd.data, key)
end

local function issue_trench_step(cmd, c, tr, grp, role, reason, reserved, now_s, emergency)
    if not tr or type(cmd.issue_order) ~= 'function' then
        return 0
    end
    if c.occupied_trench_id == tr.id then
        reserved[tr.id] = (reserved[tr.id] or 0) + 1
        return 0
    end
    local is_em = emergency == true or grp == 'retreat' or grp == 'assault' or grp == 'consolidate'
    if cmd.core.reg_transfer(cmd.registry, c.id, 'atk', grp, role, now_s, reason, is_em, tr.id) then
        cmd.issue_order(c.id, 'enter_trench', tr.id, tr.x, tr.y)
        reserved[tr.id] = (reserved[tr.id] or 0) + 1
        return 1
    end
    return 0
end

local function partition_attack_forces(own_cos, cfg)
    local fresh, tired, shattered, tanks = {}, {}, {}, {}
    local fresh_hp = cfg.fresh_hp_min or 0.50
    local shat_hp = cfg.shattered_hp_max or 0.25
    for i = 1, #own_cos do
        local c = own_cos[i]
        if c.valid ~= false then
            if c.is_tank == true then
                tanks[#tanks + 1] = c
            elseif (c.hp or 1.0) < shat_hp then
                shattered[#shattered + 1] = c
            elseif (c.hp or 1.0) >= fresh_hp then
                fresh[#fresh + 1] = c
            else
                tired[#tired + 1] = c
            end
        end
    end
    return fresh, tired, shattered, tanks
end

local function is_live_visible_contact(ct, now_s)
    return ct ~= nil
        and ct.last_seen_t ~= nil
        and math.abs(now_s - ct.last_seen_t) <= 0.001
        and (ct.confidence or 0) >= 0.99
        and ct.id ~= nil
        and ct.x ~= nil
        and ct.y ~= nil
end

local function pick_visible_combat_target(c, contacts, max_d, now_s)
    local best, best_score = nil, 1e18
    for i = 1, #(contacts or {}) do
        local ct = contacts[i]
        if is_live_visible_contact(ct, now_s) then
            local d = dist(c.x, c.y, ct.x, ct.y)
            if d <= max_d and (ct.in_brush ~= true or d <= 350.0) then
                local bonus = (ct.is_mg or ct.is_tank or ct.is_static) and -250.0 or 0.0
                local score = d + bonus
                if score < best_score then
                    best_score, best = score, ct
                end
            end
        end
    end
    return best
end

local function is_already_retreating_offmap(cmd, c, now_s)
    local cur = cmd.core.reg_owner(cmd.registry, c.id)
    if cur == nil or cur.group_id ~= 'retreat_offmap' then
        return false
    end
    return c.occupied_trench_id == nil or (now_s - (cur.since_t or 0)) < 6.0
end

local function try_attack_offmap_retreat(cmd, c, now_s)
    if type(cmd.issue_order) ~= 'function' or is_already_retreating_offmap(cmd, c, now_s) then
        return 0
    end
    if
        cmd.core.reg_transfer(
            cmd.registry,
            c.id,
            'atk',
            'retreat_offmap',
            'RELIEF',
            now_s,
            'shattered_offmap_retreat',
            true
        )
    then
        if cmd.issue_order(c.id, 'retreat', nil, nil, nil) == false then
            cmd.core.reg_release(cmd.registry, c.id)
            return 0
        end
        return 1
    end
    return 0
end

local function order_shattered_to_rear(cmd, shattered, snap, reserved, now_s, commit_s)
    local cfg = atk_cfg(cmd.data)
    local retreat_hp = cfg.retreat_hp_max or cmd.data.RETREAT_HP_MAX or 0.15
    local fallback = snap.fallback_trench
    local allow_offmap = feat_on(cmd, 'gap1_combat_orders')
    local issued = 0
    for i = 1, #shattered do
        local c = shattered[i]
        local want_offmap = allow_offmap and c.is_tank ~= true and ((c.hp or 1.0) <= retreat_hp or not fallback)
        if want_offmap and is_already_retreating_offmap(cmd, c, now_s) then
            issued = issued + 0
        elseif want_offmap and try_attack_offmap_retreat(cmd, c, now_s) > 0 then
            issued = issued + 1
        elseif
            fallback
            and c.occupied_trench_id ~= fallback.id
            and not is_walking_attack_order(cmd, c, now_s, commit_s)
        then
            issued = issued
                + issue_trench_step(
                    cmd,
                    c,
                    fallback,
                    'retreat',
                    'RELIEF',
                    'shattered_rear_cover',
                    reserved,
                    now_s
                )
        end
    end
    return issued
end

-- Pick the top 2 front-most flag trenches (never split onto non-flag outer flanks when a flag trench exists).
local function pick_lane_targets(enemy_axis_trs, axis, cap_r)
    if #enemy_axis_trs >= 2 and dist(enemy_axis_trs[2].x, enemy_axis_trs[2].y, axis.x, axis.y) <= cap_r then
        return { enemy_axis_trs[1], enemy_axis_trs[2] }
    end
    if #enemy_axis_trs >= 1 then
        return { enemy_axis_trs[1] }
    end
    return { { id = nil, x = axis.x, y = axis.y } }
end

local function order_one_stormer(cmd, c, tgt, axis, contacts, reserved, now_s)
    if tgt.id ~= nil then
        return issue_trench_step(cmd, c, tgt, 'assault', 'ASSAULT', 'storm_axis_trench', reserved, now_s)
    end
    if type(cmd.issue_order) == 'function' then
        local ct = feat_on(cmd, 'gap1_combat_orders') and pick_visible_combat_target(c, contacts, 2400.0, now_s)
            or nil
        if
            cmd.core.reg_transfer(
                cmd.registry,
                c.id,
                'atk',
                'assault',
                'ASSAULT',
                now_s,
                ct and 'engage_axis_target' or 'storm_axis_flag',
                true,
                ct and ct.id or axis.id
            )
        then
            local ok_o
            if ct then
                ok_o = cmd.issue_order(c.id, 'attack_target', ct.id, ct.x, ct.y)
            else
                ok_o = cmd.issue_order(c.id, 'attack_move', axis.id, axis.x, axis.y)
            end
            if ok_o == false then
                cmd.core.reg_release(cmd.registry, c.id)
                return 0
            end
            return 1
        end
    end
    return 0
end

local function route_or_storm_unit(cmd, c, tgt, axis, wire_plan, contacts, reserved, now_s)
    if wire_plan and wire_plan.action == 'LOCKOUT_SUPPRESS_AND_BREACH' then
        return 0
    end
    if
        wire_plan
        and wire_plan.action == 'ROUTE_BREACH'
        and wire_plan.waypoint ~= nil
        and dist(c.x, c.y, wire_plan.waypoint.x, wire_plan.waypoint.y) > 450.0
        and dist(c.x, c.y, axis.x, axis.y) > dist(wire_plan.waypoint.x, wire_plan.waypoint.y, axis.x, axis.y)
        and type(cmd.issue_order) == 'function'
    then
        if
            cmd.core.reg_transfer(
                cmd.registry,
                c.id,
                'atk',
                'breach_walk',
                'ASSAULT',
                now_s,
                'route_wire_breach',
                true,
                wire_plan.waypoint.id
            )
        then
            cmd.issue_order(
                c.id,
                'attack_move',
                wire_plan.waypoint.id,
                wire_plan.waypoint.x,
                wire_plan.waypoint.y
            )
            return 1
        end
        return 0
    end
    return order_one_stormer(cmd, c, tgt, axis, contacts, reserved, now_s)
end

local function step_one_wave_company(
    cmd,
    c,
    i,
    lanes,
    axis,
    max_launch_d,
    lane_wire,
    jump,
    snap,
    contacts,
    reserved,
    now_s
)
    if dist(c.x, c.y, axis.x, axis.y) <= max_launch_d then
        local tgt = (i <= 4 or #lanes == 1) and lanes[1] or lanes[2]
        return route_or_storm_unit(cmd, c, tgt, axis, lane_wire, contacts, reserved, now_s)
    end
    local jtr = nearest_open_trench(c, jump, reserved) or nearest_open_trench(c, snap.own_trenches, reserved)
    return issue_trench_step(cmd, c, jtr, 'stage', 'STAGE', 'stage_followup_jump_off', reserved, now_s)
end

local function resolve_lane_wire_plan(cmd, st, jump, target_lane, tanks, snap, now_s)
    if #jump == 0 then
        return nil
    end
    local weapons = snap.enemy_weapons or {}
    local wp = M.plan_wire_breach_crossing(
        cmd.data,
        jump[1],
        target_lane,
        collect_wire_list(weapons),
        snap.wire_breaches,
        weapons
    )
    if
        wp
        and wp.action == 'LOCKOUT_SUPPRESS_AND_BREACH'
        and (#(tanks or {}) > 0 or (now_s - (st.assault_since_t or now_s)) >= 18.0)
    then
        return nil
    end
    return wp
end

local function order_assault_wave(
    cmd,
    st,
    wave,
    tanks,
    enemy_axis_trs,
    axis,
    snap,
    contacts,
    reserved,
    now_s,
    commit_s
)
    local issued = 0
    local cfg = atk_cfg(cmd.data)
    local cap_r = cfg.flag_capture_radius_u or 1450.0
    local lanes = pick_lane_targets(enemy_axis_trs, axis, cap_r)
    local axis_tr_set = build_trench_id_set(collect_axis_all_trenches(snap, axis, cap_r))
    local jump = select_jump_off_trenches(snap.own_trenches, axis, cfg.jump_off_band_u or 2600.0)
    local d_jump = nearest_own_trench_dist(snap.own_trenches, axis.x, axis.y, snap.own_hq)
    local max_launch_d = d_jump + (cfg.jump_off_band_u or 2600.0) + 1200.0
    local lane_wire = resolve_lane_wire_plan(cmd, st, jump, lanes[1], tanks, snap, now_s)
    local breach_wp = lane_wire and lane_wire.waypoint or nil
    for i = 1, #wave do
        local c = wave[i]
        local in_foothold = c.occupied_trench_id ~= nil and axis_tr_set[c.occupied_trench_id] == true
        if not in_foothold and not is_walking_attack_order(cmd, c, now_s, commit_s, breach_wp) then
            issued = issued
                + step_one_wave_company(
                    cmd,
                    c,
                    i,
                    lanes,
                    axis,
                    max_launch_d,
                    lane_wire,
                    jump,
                    snap,
                    contacts,
                    reserved,
                    now_s
                )
        end
    end
    return issued
end

local function order_consolidate_garrison(cmd, wave, axis, snap, reserved, now_s, commit_s)
    local cfg = atk_cfg(cmd.data)
    local cap_r = cfg.flag_capture_radius_u or 1450.0
    local near_trs = collect_axis_all_trenches(snap, axis, cap_r)
    if #near_trs == 0 then
        near_trs = collect_axis_all_trenches(snap, axis, cfg.trench_capture_radius_u or 2200.0)
    end
    local near_set = build_trench_id_set(near_trs)
    local issued = 0
    local want = math.min(#wave, cfg.consolidate_garrison_n or 4)
    for i = 1, want do
        local c = wave[i]
        local already_in = c.occupied_trench_id ~= nil and near_set[c.occupied_trench_id] == true
        if not already_in and not is_walking_attack_order(cmd, c, now_s, commit_s) then
            local tr = nearest_open_trench(c, near_trs, reserved)
                or nearest_open_trench(c, snap.own_trenches, reserved)
            issued = issued
                + issue_trench_step(
                    cmd,
                    c,
                    tr,
                    'consolidate',
                    'HOLD',
                    'consolidate_flag_trench',
                    reserved,
                    now_s
                )
        end
    end
    return issued
end

local function sort_pool_by_dist(pool, x, y)
    local sorted = {}
    for i = 1, #pool do
        sorted[i] = pool[i]
    end
    table.sort(sorted, function(a, b)
        return dist(a.x, a.y, x, y) < dist(b.x, b.y, x, y)
    end)
    return sorted
end

local function assign_flag_hold_detachment(
    cmd,
    fl,
    trs,
    pool,
    reserved,
    assigned,
    per_flag,
    max_d,
    now_s,
    commit_s
)
    local tr_set = build_trench_id_set(trs)
    local cands = sort_pool_by_dist(pool, fl.x, fl.y)
    local issued, held = 0, 0
    for i = 1, #cands do
        local c = cands[i]
        if held >= per_flag then
            break
        end
        if
            not assigned[c.id]
            and dist(c.x, c.y, fl.x, fl.y) <= max_d
            and not is_walking_attack_order(cmd, c, now_s, commit_s)
        then
            if c.occupied_trench_id ~= nil and tr_set[c.occupied_trench_id] then
                assigned[c.id] = true
                held = held + 1
            else
                local tr = nearest_open_trench(c, trs, reserved)
                local n =
                    issue_trench_step(cmd, c, tr, 'hold_cap', 'HOLD', 'hold_captured_flag', reserved, now_s)
                if n > 0 then
                    assigned[c.id] = true
                    held = held + 1
                    issued = issued + n
                end
            end
        end
    end
    return issued
end

-- Keep 2 companies in firing trenches on EVERY already-captured enemy flag so counterattacks cannot retake it.
local function order_captured_flag_garrisons(cmd, st, pool, snap, reserved, assigned, now_s, commit_s)
    if type(st.initial_enemy_flag_ids) ~= 'table' then
        return 0
    end
    local cfg = atk_cfg(cmd.data)
    local cap_r = cfg.flag_capture_radius_u or 1450.0
    local per_flag = cfg.hold_detachment_per_flag or 2
    local issued = 0
    local own_flags = snap.own_flags or {}
    for f = 1, #own_flags do
        local fl = own_flags[f]
        if st.initial_enemy_flag_ids[fl.id] and not (st.phase == 'CONSOLIDATE' and st.axis_id == fl.id) then
            local trs = collect_axis_all_trenches(snap, fl, cap_r)
            issued = issued
                + assign_flag_hold_detachment(
                    cmd,
                    fl,
                    trs,
                    pool,
                    reserved,
                    assigned,
                    per_flag,
                    cap_r + 2200.0,
                    now_s,
                    commit_s
                )
        end
    end
    return issued
end

local function assign_one_own_line_holder(cmd, c, trs, tr_set, own_trs, reserved, now_s)
    if c.occupied_trench_id ~= nil and tr_set[c.occupied_trench_id] then
        return 0, true
    end
    local tr = nearest_open_trench(c, trs, reserved) or nearest_open_trench(c, own_trs, reserved)
    local n = issue_trench_step(cmd, c, tr, 'own_line', 'HOLD', 'defend_or_retake_own_flag', reserved, now_s)
    return n, n > 0
end

local function resolve_own_line_defense_zone(cmd, snap)
    local lost = snap.lost_targets or {}
    local target = lost[1] or (snap.own_flags and snap.own_flags[1]) or snap.own_hq
    if not target then
        return nil, nil
    end
    local cap_r = atk_cfg(cmd.data).flag_capture_radius_u or 1450.0
    local trs = #lost > 0 and collect_axis_all_trenches(snap, target, cap_r + 600.0)
        or (snap.own_trenches or {})
    return target, trs
end

local function order_own_line_defense(cmd, hold_n, pool, snap, reserved, assigned, now_s, commit_s)
    if hold_n <= 0 then
        return 0
    end
    local target, trs = resolve_own_line_defense_zone(cmd, snap)
    if not target then
        return 0
    end
    local tr_set = build_trench_id_set(trs)
    local cands = sort_pool_by_dist(pool, target.x, target.y)
    local issued, sent = 0, 0
    for i = 1, #cands do
        local c = cands[i]
        if sent >= hold_n then
            break
        end
        if not assigned[c.id] and not is_walking_attack_order(cmd, c, now_s, commit_s) then
            local n, took = assign_one_own_line_holder(cmd, c, trs, tr_set, snap.own_trenches, reserved, now_s)
            if took then
                assigned[c.id] = true
                sent = sent + 1
                issued = issued + n
            end
        end
    end
    return issued
end

local function resolve_covered_stage_trench(cmd, c, tr, all_own_trs, reserved)
    if not tr or c.occupied_trench_id == nil or cmd.field_map == nil then
        return tr
    end
    local cfg = atk_cfg(cmd.data)
    local route = M.plan_covered_staging_route(
        cmd.core,
        cmd.field_map,
        c.occupied_trench_id,
        tr.id,
        cfg.stage_max_s or 30.0,
        dist(c.x, c.y, tr.x, tr.y)
    )
    if route.mode == 'covered_trench' and #(route.path or {}) >= 2 then
        local hop = find_trench_by_id(all_own_trs, route.path[2])
        if hop and not hop.is_comm and ((hop.free_slots or 2) - (reserved[hop.id] or 0)) > 0 then
            return hop
        end
    end
    return tr
end

local function try_open_ground_engage(cmd, c, step_tr, contacts, axis, now_s)
    if
        not feat_on(cmd, 'gap1_combat_orders')
        or c.occupied_trench_id ~= nil
        or type(cmd.issue_order) ~= 'function'
    then
        return 0
    end
    local ct = pick_visible_combat_target(c, contacts, 2200.0, now_s)
    if not ct then
        return 0
    end
    if step_tr and axis and dist(c.x, c.y, axis.x, axis.y) >= dist(step_tr.x, step_tr.y, axis.x, axis.y) then
        return 0
    end
    if
        cmd.core.reg_transfer(
            cmd.registry,
            c.id,
            'atk',
            'engage',
            'ASSAULT',
            now_s,
            'engage_forward_contact',
            true,
            ct.id
        )
    then
        if cmd.issue_order(c.id, 'attack_target', ct.id, ct.x, ct.y) == false then
            cmd.core.reg_release(cmd.registry, c.id)
            return 0
        end
        return 1
    end
    return 0
end

local function step_along_vec(ax, ay, bx, by, max_step, frac)
    local dx, dy = bx - ax, by - ay
    local d = math.sqrt(dx * dx + dy * dy)
    if d <= 1.0 then
        return ax, ay
    end
    local step = math.min(max_step, d * frac)
    return ax + (dx / d) * step, ay + (dy / d) * step
end

local function pick_stage_rally_xy(jump_trs, all_own_trs, own_hq, axis)
    local anchor = (jump_trs and jump_trs[1]) or (all_own_trs and all_own_trs[1]) or nil
    if anchor then
        if own_hq then
            return step_along_vec(anchor.x, anchor.y, own_hq.x or 0, own_hq.y or 0, 900.0, 0.35)
        end
        return anchor.x, anchor.y
    end
    if not own_hq then
        return nil, nil
    end
    local hx, hy = own_hq.x or 0, own_hq.y or 0
    if axis then
        return step_along_vec(hx, hy, axis.x, axis.y, 1800.0, 0.25)
    end
    return hx, hy
end

local function count_jump_slot_capacity(jump_trs, own_cos)
    local occ_by_id = {}
    for i = 1, #(own_cos or {}) do
        local tid = own_cos[i].occupied_trench_id
        if tid ~= nil then
            occ_by_id[tid] = (occ_by_id[tid] or 0) + 1
        end
    end
    local cap = 0
    for i = 1, #(jump_trs or {}) do
        local tr = jump_trs[i]
        local free = math.max(0, tonumber(tr.free_slots) or 0)
        local occ = occ_by_id[tr.id] or 0
        cap = cap + math.max(occ + free, 2)
    end
    return cap
end

local function count_assembled_behind(fresh_inf, jump_trs, all_own_trs, own_hq, axis)
    local rx, ry = pick_stage_rally_xy(jump_trs, all_own_trs, own_hq, axis)
    local n = 0
    for i = 1, #(fresh_inf or {}) do
        local c = fresh_inf[i]
        if c.occupied_trench_id == nil then
            local near = false
            for j = 1, #(jump_trs or {}) do
                if dist(c.x, c.y, jump_trs[j].x, jump_trs[j].y) <= 1800.0 then
                    near = true
                    break
                end
            end
            if not near and rx ~= nil and dist(c.x, c.y, rx, ry) <= 2200.0 then
                near = true
            end
            if near then
                n = n + 1
            end
        end
    end
    return n
end

local function order_stage_in_jump_off(
    cmd,
    group,
    jump_trs,
    all_own_trs,
    reserved,
    now_s,
    commit_s,
    contacts,
    axis,
    own_hq
)
    local issued = 0
    local jump_set = build_trench_id_set(jump_trs)
    local rx, ry = pick_stage_rally_xy(jump_trs, all_own_trs, own_hq, axis)
    for i = 1, #group do
        local c = group[i]
        if
            not (c.occupied_trench_id and jump_set[c.occupied_trench_id])
            and not is_walking_attack_order(cmd, c, now_s, commit_s)
        then
            local goal = nearest_open_trench(c, jump_trs, reserved)
                or nearest_open_trench(c, all_own_trs, reserved)
            local step_tr = resolve_covered_stage_trench(cmd, c, goal, all_own_trs, reserved)
            local eng = try_open_ground_engage(cmd, c, step_tr, contacts, axis, now_s)
            if eng > 0 then
                issued = issued + eng
            elseif step_tr ~= nil then
                issued = issued
                    + issue_trench_step(
                        cmd,
                        c,
                        step_tr,
                        'stage',
                        'STAGE',
                        'stage_jump_off_cover',
                        reserved,
                        now_s
                    )
            elseif
                c.occupied_trench_id == nil
                and rx ~= nil
                and dist(c.x, c.y, rx, ry) > 1200.0
                and type(cmd.issue_order) == 'function'
            then
                cmd.core.reg_transfer(
                    cmd.registry,
                    c.id,
                    'atk',
                    'stage',
                    'STAGE',
                    now_s,
                    'stage_behind_jump_off',
                    false
                )
                if cmd.core.reg_can_issue(cmd.registry, c.id, 'stage') then
                    cmd.issue_order(c.id, 'move', nil, rx, ry)
                    issued = issued + 1
                end
            end
        end
    end
    return issued
end

local function apply_tank_plan(cmd, tk, plan, axis, now_s)
    if plan.action == 'AVOID_AT_CANNON' then
        cmd.core.reg_transfer(cmd.registry, tk.id, 'atk', 'tank_hold', 'HOLD', now_s, plan.reason, true)
        return 0
    end
    if
        plan.action == 'HALT_SUPPRESS_MG'
        or plan.action == 'ADVANCE_WITH_WAVE'
        or plan.action == 'HOLD_LEASH'
    then
        if
            cmd.core.reg_transfer(
                cmd.registry,
                tk.id,
                'atk',
                'tank_escort',
                'ASSAULT',
                now_s,
                plan.reason,
                true
            )
        then
            local use_mg_tgt = plan.action == 'HALT_SUPPRESS_MG'
                and plan.mg_id ~= nil
                and feat_on(cmd, 'gap1_combat_orders')
            local order_kind = use_mg_tgt and 'attack_target'
                or (plan.action == 'HALT_SUPPRESS_MG' and 'move' or 'attack_move')
            local tid = order_kind == 'attack_target' and plan.mg_id or axis.id
            cmd.issue_order(tk.id, order_kind, tid, plan.x, plan.y)
            return 1
        end
    end
    return 0
end

local function order_tanks(cmd, tanks, wave, axis, snap, now_s, commit_s)
    if not axis or type(cmd.issue_order) ~= 'function' then
        return 0
    end
    local issued = 0
    for i = 1, #tanks do
        local tk = tanks[i]
        if not is_walking_attack_order(cmd, tk, now_s, commit_s) then
            local plan = M.plan_tank_escort(cmd.data, tk, wave, axis, snap.enemy_weapons)
            issued = issued + apply_tank_plan(cmd, tk, plan, axis, now_s)
        end
    end
    return issued
end

local function apply_support_receipt(st, receipt, now_s)
    if type(receipt) ~= 'table' then
        return
    end
    local assault_fired = receipt.assault_arty_fired
    if assault_fired == true or (assault_fired == nil and receipt.arty_fired == true) then
        st.last_fire_t = now_s
    end
    if receipt.lift_fired == true then
        st.barrage_end_t = now_s + 10.0
        st.suppression_end_t = now_s + 26.0
    end
end

local function dispatch_fire_queue(cmd, st, snap, now_s)
    if type(cmd.run_fire_support) == 'function' then
        local fired_raw, receipt = cmd.run_fire_support(cmd, snap, now_s)
        apply_support_receipt(st, receipt, now_s)
        local spent = type(receipt) == 'table' and (tonumber(receipt.spent_supply) or 0) or 0
        return math.floor(tonumber(fired_raw) or 0), spent
    end
    if type(cmd.issue_fire) ~= 'function' then
        return 0, 0
    end
    local issued, spent = 0, 0
    for _ = 1, 2 do
        local req = cmd.core.fire_pop_best(cmd.fire_desk, snap.own_companies or {}, {
            weather = snap.weather,
            supply = math.max(0, (tonumber(snap.supply) or 0) - spent),
        })
        if not req then
            break
        end
        if cmd.issue_fire(req) ~= false then
            st.last_fire_t = now_s
            spent = spent + (tonumber(req.cost) or 0)
            if req.kind == 'barrage_lift' then
                st.barrage_end_t = now_s + 10.0
                st.suppression_end_t = now_s + 26.0
            end
            issued = issued + 1
        end
    end
    return issued, spent
end

local function dispatch_reinforcement_batch(cmd, st, snap, now_s, rem_supply)
    local stock = snap.corps_stock or 0
    if type(cmd.issue_reinforce) ~= 'function' or stock <= 0 then
        return 0
    end
    if (now_s - (st.last_reinforce_t or -999.0)) < (now_s < 45.0 and 5.0 or 12.0) then
        return 0
    end
    local need = (snap.desired_companies or 16) - #(snap.own_companies or {})
    if need <= 0 then
        return 0
    end
    local sup = rem_supply ~= nil and rem_supply or snap.supply
    local batch_n, stage_id =
        cmd.core.plan_reinforcement_batch(cmd.data, sup, stock, need, snap.staging_trench_id)
    if batch_n <= 0 or cmd.issue_reinforce(batch_n, stage_id, now_s) == false then
        return 0
    end
    st.last_reinforce_t = now_s
    return 1
end

local function dispatch_attack_support_and_reinf(cmd, snap, now_s)
    local st = ensure_attack_state(cmd)
    local fire_n, fire_spent = dispatch_fire_queue(cmd, st, snap, now_s)
    local rem_supply = math.max(0, (tonumber(snap.supply) or 0) - (fire_spent or 0))
    return fire_n + dispatch_reinforcement_batch(cmd, st, snap, now_s, rem_supply)
end

local function track_losses_and_captures(st, snap, own_inf_n)
    local eflags = snap.enemy_flags or {}
    if st.initial_enemy_flags == nil then
        st.initial_enemy_flags = #eflags
        st.initial_enemy_flag_ids = {}
        for i = 1, #eflags do
            st.initial_enemy_flag_ids[eflags[i].id] = true
        end
    else
        local gained = math.max(0, st.initial_enemy_flags - #eflags)
        if gained > st.captured_flags then
            st.captured_flags = gained
        end
    end
    if st.prev_live_inf ~= nil and own_inf_n < st.prev_live_inf then
        st.axis_losses = st.axis_losses + (st.prev_live_inf - own_inf_n)
    end
    st.prev_live_inf = own_inf_n
end

local function find_flag_by_id(flags, target_id)
    if target_id == nil then
        return nil
    end
    for i = 1, #(flags or {}) do
        if flags[i].id == target_id then
            return {
                id = flags[i].id,
                x = flags[i].x,
                y = flags[i].y,
                kind = 'CONTROL_POINT',
                capture_progress_frac = flags[i].capture_progress_frac,
            }
        end
    end
    return nil
end

local function find_active_axis(snap, st)
    if st.axis_id == nil then
        return nil
    end
    local fl = find_flag_by_id(snap.enemy_flags, st.axis_id)
    if fl then
        return fl
    end
    if snap.enemy_hq and (snap.enemy_hq.id or -1) == st.axis_id then
        return { id = st.axis_id, x = snap.enemy_hq.x, y = snap.enemy_hq.y, kind = 'HQ' }
    end
    return nil
end

local function step_call_off_phase(st, cfg, fresh_n, now_s)
    local elapsed = now_s - (st.phase_since_t or now_s)
    local ready = (elapsed >= (cfg.rebuild_min_s or 18.0) and fresh_n >= (cfg.min_assault_size or 4))
        or elapsed >= (cfg.rebuild_max_s or 34.0)
    if not ready then
        return true, nil, 'call_off_rebuilding_in_cover'
    end
    st.phase, st.phase_since_t, st.axis_id, st.axis_x, st.axis_y, st.axis_losses =
        'RECON', now_s, nil, nil, nil, 0.0
    return false, nil, nil
end

local function step_consolidate_phase(st, cfg, active, fresh_n, now_s)
    local elapsed = now_s - (st.phase_since_t or now_s)
    local flag_still_flipping = active ~= nil and elapsed < (cfg.consolidate_max_s or 34.0)
    if
        flag_still_flipping
        or elapsed < (cfg.consolidate_min_s or 14.0)
        or fresh_n < (cfg.min_assault_size or 4)
    then
        local ref = active
            or {
                id = st.axis_id,
                x = st.axis_x or 0,
                y = st.axis_y or 0,
                kind = st.axis_kind or 'CONTROL_POINT',
            }
        return true, ref, 'consolidate_bite_and_hold'
    end
    st.phase, st.phase_since_t, st.axis_id, st.axis_x, st.axis_y, st.axis_losses =
        'RECON', now_s, nil, nil, nil, 0.0
    return false, nil, nil
end

local function strike_hazard_window(s, weapons)
    local w = type(weapons) == 'table' and weapons[s.weapon] or nil
    -- Fallback matches typical heavy HE barrage duration (22s) and HE_FRIENDLY_SAFE_RADIUS_U (1450u).
    local dur = w and ((tonumber(w.delay_s) or 0) + (tonumber(w.duration_s) or 0)) or 22.0
    local rad = (w and tonumber(w.radius)) or 1450.0
    return dur, rad
end

local function own_hazard_blocks_assault(support_state, active, arrival_t, weapons)
    if type(support_state) ~= 'table' or active == nil then
        return false
    end
    local clouds = support_state.gas_clouds or {}
    for i = 1, #clouds do
        local z = clouds[i]
        if
            (z.expires_at or 0) > arrival_t
            and dist(z.x, z.y, active.x, active.y) <= ((z.radius or 1450.0) + 200.0)
        then
            return true
        end
    end
    local strikes = support_state.recent_strikes or {}
    for i = 1, #strikes do
        local s = strikes[i]
        local dur, rad = strike_hazard_window(s, weapons)
        if
            s.weapon ~= 'smoke'
            and ((s.t or 0) + dur) > arrival_t
            and dist(s.x, s.y, active.x, active.y) <= rad
        then
            return true
        end
    end
    return false
end

local function check_launch_safety_window(cmd, st, cfg, active, snap, now_s)
    local d_jump = nearest_own_trench_dist(snap.own_trenches, active.x, active.y, snap.own_hq)
    local transit_s = d_jump / math.max(50.0, cfg.infantry_speed_u or 150.0)
    local weapons = type(cmd.support) == 'table'
            and type(cmd.support.cfg) == 'table'
            and cmd.support.cfg.weapons
        or nil
    if own_hazard_blocks_assault(cmd.support_state, active, now_s + transit_s, weapons) then
        return 'waiting_own_hazard_clear'
    end
    if now_s < (st.barrage_end_t or 0.0) then
        local lift_window_end = math.max(st.suppression_end_t or 0.0, now_s + transit_s)
        if not M.should_launch_on_barrage_lift(now_s, st.barrage_end_t, lift_window_end, transit_s) then
            return 'waiting_barrage_lift_window'
        end
    end
    return nil
end

local function is_stage_ready(jump_cap, staged_in_tr, staged_behind, want_total, elapsed, stage_max)
    if jump_cap > 0 then
        local trench_target = math.min(want_total, jump_cap)
        return (staged_in_tr >= trench_target and (staged_in_tr + staged_behind) >= want_total)
            or (staged_in_tr >= jump_cap and elapsed >= 8.0)
            or elapsed >= stage_max
    end
    -- 0-trench field: assemble behind the forward rally anchor, never stall on unreachable trench slots.
    return staged_behind >= want_total or elapsed >= math.min(stage_max, 12.0)
end

local function step_stage_phase(cmd, st, cfg, active, snap, fresh_inf, now_s)
    local jump = select_jump_off_trenches(snap.own_trenches, active, cfg.jump_off_band_u or 2600.0)
    local staged_in_tr = count_in_trenches(fresh_inf, jump)
    local jump_cap = count_jump_slot_capacity(jump, snap.own_companies)
    local staged_behind = count_assembled_behind(fresh_inf, jump, snap.own_trenches, snap.own_hq, active)
    local elapsed = now_s - (st.phase_since_t or now_s)
    local wave_n = math.min(#fresh_inf, cfg.target_assault_size or 8)
    local want_total = math.min(#fresh_inf, math.ceil(wave_n * (cfg.stage_ready_frac or 0.65)))
    local ready =
        is_stage_ready(jump_cap, staged_in_tr, staged_behind, want_total, elapsed, cfg.stage_max_s or 30.0)
    if #fresh_inf >= (cfg.min_assault_size or 4) and ready then
        local wait_reason = check_launch_safety_window(cmd, st, cfg, active, snap, now_s)
        if wait_reason ~= nil then
            return active, wait_reason
        end
        st.phase, st.phase_since_t, st.assault_since_t = 'ASSAULT', now_s, now_s
        return active, 'assault_synchronized_wave'
    end
    return active, 'staging_and_fire_prep'
end

local function compute_assault_stall_limit(cfg, snap, active)
    local d_jump = nearest_own_trench_dist(snap.own_trenches, active.x, active.y, snap.own_hq)
    local cross_s = d_jump / math.max(50.0, cfg.crossing_speed_u or 115.0)
    local stall_s = math.max(cfg.call_off_stall_s or 64.0, cross_s + (cfg.stall_margin_s or 42.0))
    return stall_s, d_jump
end

local function step_assault_phase(st, cfg, active, snap, combat_inf, now_s)
    local cap_r = cfg.flag_capture_radius_u or 1450.0
    local occ_foothold = count_in_axis_foothold(combat_inf, snap, active, cap_r)
    if occ_foothold >= (cfg.consolidate_foothold_n or 2) then
        st.phase, st.phase_since_t, st.axis_losses = 'CONSOLIDATE', now_s, 0.0
        return active, 'foothold_secured_consolidating'
    end
    local stall_s, d_jump = compute_assault_stall_limit(cfg, snap, active)
    local closing_n = count_advancing_near_axis(combat_inf, active, math.max(cap_r + 800.0, d_jump * 0.55))
    local stalled = (now_s - (st.assault_since_t or now_s)) >= stall_s and occ_foothold == 0 and closing_n < 2
    local bled_out = st.axis_losses >= (cfg.call_off_loss_threshold or 5.5)
        and occ_foothold == 0
        and closing_n < 4
    if stalled or bled_out then
        st.failed_axes[active.id] = now_s + (cfg.failed_axis_ttl_s or 110.0)
        st.phase, st.phase_since_t, st.axis_id, st.axis_x, st.axis_y, st.axis_losses =
            'CALL_OFF', now_s, nil, nil, nil, 0.0
        return nil, stalled and 'call_off_stalled_shift_flank' or 'call_off_losses_shift_flank'
    end
    return active, 'assault_in_progress'
end

local function update_phase_machine(cmd, st, snap, contacts, fresh_inf, combat_inf, now_s)
    local cfg = atk_cfg(cmd.data)
    local active = find_active_axis(snap, st)
    if st.phase == 'CALL_OFF' then
        local stay, ax, rsn = step_call_off_phase(st, cfg, #fresh_inf, now_s)
        if stay then
            return ax, rsn
        end
    end
    if st.axis_id ~= nil and active == nil then
        st.last_captured_x, st.last_captured_y = st.axis_x, st.axis_y
        if st.phase ~= 'CONSOLIDATE' then
            st.phase, st.phase_since_t, st.axis_losses = 'CONSOLIDATE', now_s, 0.0
        end
    end
    if st.phase == 'CONSOLIDATE' then
        local stay, ax, rsn = step_consolidate_phase(st, cfg, active, #fresh_inf, now_s)
        if stay then
            return ax, rsn
        end
        active = nil
    end
    if not active then
        local best, _, reason, sec = M.select_weak_spot_axis(cmd.data, snap, contacts, st, now_s)
        if not best then
            return nil, reason
        end
        st.axis_id, st.axis_x, st.axis_y, st.axis_kind = best.id, best.x, best.y, best.kind
        st.secondary_id = sec and sec.id or nil
        st.phase, st.phase_since_t, st.axis_losses = 'STAGE_AND_PREP', now_s, 0.0
        return best, reason
    end
    if st.phase == 'STAGE_AND_PREP' then
        return step_stage_phase(cmd, st, cfg, active, snap, fresh_inf, now_s)
    end
    if st.phase == 'ASSAULT' then
        return step_assault_phase(st, cfg, active, snap, combat_inf, now_s)
    end
    return active, 'attack_hold'
end

local function order_remaining_into_cover(cmd, pool, assigned, snap, reserved, now_s, commit_s)
    local issued = 0
    local own_trs = snap.own_trenches or {}
    local own_set = {}
    for i = 1, #own_trs do
        own_set[own_trs[i].id] = true
    end
    for i = 1, #pool do
        local c = pool[i]
        if
            not assigned[c.id]
            and not (c.occupied_trench_id and own_set[c.occupied_trench_id])
            and not is_walking_attack_order(cmd, c, now_s, commit_s)
        then
            local tr = nearest_open_trench(c, own_trs, reserved)
            issued = issued
                + issue_trench_step(cmd, c, tr, 'cover', 'HOLD', 'hold_nearest_cover', reserved, now_s)
        end
    end
    return issued
end

local function build_assault_wave(fresh, tired, hold_n, assigned, cfg, axis)
    local wave, pool = {}, {}
    for i = 1, #fresh do
        if not assigned[fresh[i].id] then
            pool[#pool + 1] = fresh[i]
        end
    end
    if #pool < (cfg.min_assault_size or 4) then
        for i = 1, #tired do
            if not assigned[tired[i].id] then
                pool[#pool + 1] = tired[i]
            end
        end
    end
    if axis then
        table.sort(pool, function(a, b)
            return dist(a.x, a.y, axis.x, axis.y) < dist(b.x, b.y, axis.x, axis.y)
        end)
    end
    local avail = math.max(0, #pool - hold_n)
    local want = clamp(
        math.floor(avail * (cfg.assault_share or 0.65) + 0.5),
        cfg.min_assault_size or 4,
        cfg.max_assault_size or 10
    )
    for i = 1, math.min(want, #pool) do
        wave[i] = pool[i]
    end
    return wave
end

local function order_feint_group(cmd, st, fresh, assigned, snap, reserved, now_s, commit_s)
    local cfg = atk_cfg(cmd.data)
    if #fresh < (cfg.feint_min_available or 13) then
        return 0
    end
    local sec = find_flag_by_id(snap.enemy_flags, st.secondary_id)
    if not sec then
        return 0
    end
    local feint_trs = select_jump_off_trenches(snap.own_trenches, sec, cfg.jump_off_band_u or 2600.0)
    local feint, want = {}, cfg.feint_size or 2
    for i = #fresh, 1, -1 do
        local c = fresh[i]
        if not assigned[c.id] and #feint < want then
            assigned[c.id] = true
            feint[#feint + 1] = c
        end
    end
    return order_stage_in_jump_off(cmd, feint, feint_trs, snap.own_trenches, reserved, now_s, commit_s)
end

local function maybe_reposition_early_gun(cmd, st, snap, axis)
    local sec = find_flag_by_id(snap.enemy_flags, st.secondary_id)
    local axis_prog = axis
    if axis and axis.capture_progress_frac == nil and st.phase == 'CONSOLIDATE' then
        axis_prog = {
            id = axis.id,
            x = axis.x,
            y = axis.y,
            kind = axis.kind,
            capture_progress_frac = 0.65,
        }
    end
    local plan = M.plan_early_gun_reposition(cmd.data, snap, axis_prog, sec)
    if plan and st.early_gun_target_id ~= plan.next_axis_id and type(cmd.issue_order) == 'function' then
        st.early_gun_target_id = plan.next_axis_id
        cmd.issue_order(plan.gun_id, 'move', plan.next_axis_id, plan.x, plan.y)
        return 1
    end
    return 0
end

local function execute_phase_orders(
    cmd,
    st,
    axis,
    wave,
    tanks,
    enemy_axis_trs,
    snap,
    contacts,
    reserved,
    now_s,
    commit_s
)
    local cfg = atk_cfg(cmd.data)
    if axis and st.phase == 'ASSAULT' then
        local tank_orders = type(cmd.run_fire_support) == 'function' and 0
            or order_tanks(cmd, tanks, wave, axis, snap, now_s, commit_s)
        return order_assault_wave(
            cmd,
            st,
            wave,
            tanks,
            enemy_axis_trs,
            axis,
            snap,
            contacts,
            reserved,
            now_s,
            commit_s
        ) + tank_orders + maybe_reposition_early_gun(cmd, st, snap, axis)
    end
    if axis and st.phase == 'CONSOLIDATE' then
        return order_consolidate_garrison(cmd, wave, axis, snap, reserved, now_s, commit_s)
            + maybe_reposition_early_gun(cmd, st, snap, axis)
    end
    if axis and st.phase == 'STAGE_AND_PREP' then
        local jump = select_jump_off_trenches(snap.own_trenches, axis, cfg.jump_off_band_u or 2600.0)
        return order_stage_in_jump_off(
            cmd,
            wave,
            jump,
            snap.own_trenches,
            reserved,
            now_s,
            commit_s,
            contacts,
            axis,
            snap.own_hq
        )
    end
    if st.phase == 'CALL_OFF' then
        return order_stage_in_jump_off(
            cmd,
            wave,
            snap.own_trenches or {},
            snap.own_trenches,
            reserved,
            now_s,
            commit_s
        )
    end
    return 0
end

local function check_objective_ceasefire(cmd, st, snap, live_n, now_s)
    if type(cmd.should_ceasefire) ~= 'function' then
        return false, 'continue'
    end
    local want_cf, cf_reason = cmd.should_ceasefire(
        cmd.data,
        now_s,
        live_n,
        snap.corps_stock or 0,
        snap.supply or 0,
        snap.own_flags_held or #(snap.own_flags or {}),
        snap.enemy_flags_held or #(snap.enemy_flags or {})
    )
    if want_cf then
        if not st.ceasefire_offered and type(cmd.issue_ceasefire) == 'function' then
            cmd.issue_ceasefire(cf_reason)
        end
        st.ceasefire_offered = true
    end
    return want_cf, cf_reason
end

local function has_unactioned_attack_work(cmd, axis, wave, now_s, commit_s)
    if not axis then
        return false
    end
    for i = 1, #wave do
        local c = wave[i]
        if
            c.occupied_trench_id == nil
            and not is_already_retreating_offmap(cmd, c, now_s)
            and not is_walking_attack_order(cmd, c, now_s, commit_s)
        then
            return true
        end
    end
    return false
end

local function prune_dead_units(cmd, own_cos)
    local live_set = {}
    for i = 1, #own_cos do
        if own_cos[i].valid ~= false then
            live_set[own_cos[i].id] = true
        end
    end
    cmd.core.reg_prune_dead(cmd.registry, live_set)
end

local function append_attack_log(cmd, line)
    local log_buf = cmd.decisions
    local limit = cmd.data.MAX_LOG_HISTORY or 200
    while #log_buf >= limit do
        table.remove(log_buf, 1)
    end
    log_buf[#log_buf + 1] = line
end

local function merge_combat_infantry(fresh, tired)
    local out = {}
    for i = 1, #fresh do
        out[#out + 1] = fresh[i]
    end
    for i = 1, #tired do
        out[#out + 1] = tired[i]
    end
    return out
end

local function execute_attack_company_orders(
    cmd,
    st,
    axis,
    enemy_axis_trs,
    forces,
    snap,
    contacts,
    now_s,
    commit_s
)
    if not feat_on(cmd, 'attack_orders') then
        return {}, 0
    end
    local cfg = atk_cfg(cmd.data)
    local reserved, assigned = {}, {}
    local issued = order_shattered_to_rear(cmd, forces.shattered, snap, reserved, now_s, commit_s)
    issued = issued
        + order_captured_flag_garrisons(cmd, st, forces.combat_inf, snap, reserved, assigned, now_s, commit_s)
    local hold_n = M.compute_own_line_need(cmd.data, snap, contacts, st.phase == 'CALL_OFF')
    issued = issued
        + order_own_line_defense(cmd, hold_n, forces.combat_inf, snap, reserved, assigned, now_s, commit_s)
    local wave = build_assault_wave(forces.fresh, forces.tired, 0, assigned, cfg, axis)
    for i = 1, #wave do
        assigned[wave[i].id] = true
    end
    if feat_on(cmd, 'attack_groups') then
        issued = issued + order_feint_group(cmd, st, forces.fresh, assigned, snap, reserved, now_s, commit_s)
    end
    issued = issued
        + execute_phase_orders(
            cmd,
            st,
            axis,
            wave,
            forces.tanks,
            enemy_axis_trs,
            snap,
            contacts,
            reserved,
            now_s,
            commit_s
        )
    issued = issued + order_remaining_into_cover(cmd, forces.fresh, assigned, snap, reserved, now_s, commit_s)
    issued = issued + order_remaining_into_cover(cmd, forces.tired, assigned, snap, reserved, now_s, commit_s)
    return wave, issued
end

local function is_planned_attack_wait(phase, reason)
    return phase == 'STAGE_AND_PREP'
        or reason == 'waiting_barrage_lift_window'
        or reason == 'waiting_own_hazard_clear'
end

-- Single-owner sector executor plugging cleanly into `V2_BattleCmd_Shell.step_plugin` for `role == 'attack'`.
function M.step_attack(cmd, ctx, snap)
    local now_s = ctx.now
    local cfg = atk_cfg(cmd.data)
    local st = ensure_attack_state(cmd)
    local own_cos = snap.own_companies or {}
    local contacts = collect_targetable_contacts(cmd)
    local fresh, tired, shattered, tanks = partition_attack_forces(own_cos, cfg)
    local combat_inf = merge_combat_infantry(fresh, tired)
    track_losses_and_captures(st, snap, #combat_inf + #shattered)

    local want_cf, cf_reason = check_objective_ceasefire(cmd, st, snap, #combat_inf, now_s)
    local axis, reason = update_phase_machine(cmd, st, snap, contacts, fresh, combat_inf, now_s)
    local enemy_axis_trs = axis
            and select_front_enemy_trenches(
                snap.enemy_trenches,
                axis,
                cfg.trench_capture_radius_u or 2200.0,
                cfg.flag_capture_radius_u or 1450.0,
                snap.own_hq
            )
        or {}
    queue_attack_fire(cmd, st, snap, axis, enemy_axis_trs, own_cos, tanks, contacts, now_s)

    local commit_s = cfg.walk_commit_s or 24.0
    local wave, issued = execute_attack_company_orders(
        cmd,
        st,
        axis,
        enemy_axis_trs,
        { fresh = fresh, tired = tired, shattered = shattered, tanks = tanks, combat_inf = combat_inf },
        snap,
        contacts,
        now_s,
        commit_s
    )
    issued = issued + dispatch_attack_support_and_reinf(cmd, snap, now_s)
    prune_dead_units(cmd, own_cos)

    local action = want_cf and 'CEASEFIRE_OFFER' or st.phase
    local final_reason = want_cf and cf_reason or reason
    if issued > 0 then
        local line = cmd.core.format_decision(now_s, cmd.side, 'sector', action, issued, final_reason)
        append_attack_log(cmd, line)
        ctx.log(line)
        ctx.note_valid_order(now_s)
    end
    local planned_wait = is_planned_attack_wait(st.phase, final_reason)
    return {
        action = action,
        reason = final_reason,
        phase = st.phase,
        axis_id = st.axis_id,
        issued = issued,
        issued_valid_order = issued > 0,
        planned_wait = planned_wait,
        has_idle_or_threat = not planned_wait
            and issued == 0
            and has_unactioned_attack_work(cmd, axis, wave, now_s, commit_s),
        ceasefire = want_cf,
    }
end

return M
