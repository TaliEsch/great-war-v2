-- End-Game Diplomacy (Surrender & Ceasefire with Re-Offer Cooldown), Difficulty Reading
-- Without Cheats, Surrender Settings, Allied/Map-Script RPCs, and Contested Rally Redirection
-- (Gaps 10 & 11 for the unified Battle Commander).
-- Pure `stds.v2` Lua 5.1: zero globals, zero top-level `require`, SaveLoad-safe plain tables.
-- Respects OWNER-DECISIONS.md (25 Dec): full-strength AI at every difficulty, zero cheats.

local M = {
    id = 'diplomacy_rpc',
    version = 1,
}

local DIFFICULTY_NAMES = {
    [0] = 'VeryEasy',
    [1] = 'Easy',
    [2] = 'Normal',
    [3] = 'Hard',
    [4] = 'VeryHard',
}

local RPC_ALIASES = {
    ManualAttack = 'AISendAttack',
    RallyUnits = 'AIRallyUnits',
    ReturnToDefense = 'AIReturnToDefense',
    ContinueAttacking = 'AIContinueAttacking',
    RedirectRally = 'AIRedirectRally',
}

local DEFAULT_REOFFER_COOLDOWN_S = 300.0
local DEFAULT_STOP_SURRENDER_REM_S = 210.0
local RALLY_TTL_S = 90.0
local ATTACK_TTL_S = 120.0
local RPC_WALK_COOLDOWN_S = 18.0
local CONTESTED_RALLY_DIST_U = 1400.0
local SAFE_RALLY_MIN_ENEMY_DIST_U = 1800.0

local function dist(x1, y1, x2, y2)
    return math.sqrt(((x2 or 0.0) - (x1 or 0.0)) ^ 2 + ((y2 or 0.0) - (y1 or 0.0)) ^ 2)
end

local function copy_num_map(src)
    local out = {}
    if type(src) ~= 'table' then
        return out
    end
    for k, v in pairs(src) do
        local n = tonumber(v)
        if n ~= nil and (type(k) == 'string' or type(k) == 'number') then
            out[tostring(k)] = n
        end
    end
    return out
end

local function copy_directive(d)
    if type(d) ~= 'table' then
        return nil
    end
    return {
        force_name = d.force_name ~= nil and tostring(d.force_name) or nil,
        target_id = d.target_id,
        x = tonumber(d.x),
        y = tonumber(d.y),
        count = tonumber(d.count) or 4,
        hold_ground = d.hold_ground == true,
        requested_at = tonumber(d.requested_at) or 0.0,
        ttl_s = tonumber(d.ttl_s) or RALLY_TTL_S,
    }
end

function M.new_state()
    return {
        surrender_disabled = false,
        last_offer_t = nil,
        last_offer_kind = nil,
        offer_count = 0,
        role_override = nil,
        targeting_priorities = {},
        rally = nil,
        manual_attack = nil,
        force_redirect_rally = false,
    }
end

function M.export_state(st)
    if type(st) ~= 'table' then
        return nil
    end
    return {
        surrender_disabled = st.surrender_disabled == true,
        last_offer_t = tonumber(st.last_offer_t),
        last_offer_kind = type(st.last_offer_kind) == 'string' and st.last_offer_kind or nil,
        offer_count = tonumber(st.offer_count) or 0,
        role_override = type(st.role_override) == 'string' and st.role_override or nil,
        targeting_priorities = copy_num_map(st.targeting_priorities),
        rally = copy_directive(st.rally),
        manual_attack = copy_directive(st.manual_attack),
        force_redirect_rally = st.force_redirect_rally == true,
    }
end

function M.hydrate_state(saved)
    local st = M.new_state()
    if type(saved) ~= 'table' then
        return st
    end
    st.surrender_disabled = saved.surrender_disabled == true
    st.last_offer_t = tonumber(saved.last_offer_t)
    st.last_offer_kind = type(saved.last_offer_kind) == 'string' and saved.last_offer_kind or nil
    st.offer_count = tonumber(saved.offer_count) or 0
    st.role_override = type(saved.role_override) == 'string' and saved.role_override or nil
    st.targeting_priorities = copy_num_map(saved.targeting_priorities)
    st.rally = copy_directive(saved.rally)
    st.manual_attack = copy_directive(saved.manual_attack)
    st.force_redirect_rally = saved.force_redirect_rally == true
    return st
end

-- ==========================================================================
-- 1. Difficulty Reading Without Cheats (Gap 11)
-- ==========================================================================

local function clamp_diff_idx(raw)
    if type(raw) ~= 'number' then
        return nil
    end
    local idx = math.floor(raw)
    if idx < 0 or idx > 4 then
        return nil
    end
    return idx
end

-- Read campaign difficulty index (0..4) and canonical name; never enables cheats or slows AI.
function M.read_campaign_difficulty(api)
    local pg_game = type(api) == 'table' and api.PGGame or nil
    local misc = type(api) == 'table' and api.Misc or nil
    local idx = nil
    if type(pg_game) == 'table' and type(pg_game.Get_Campaign_Difficulty) == 'function' then
        local ok, val = pcall(pg_game.Get_Campaign_Difficulty)
        if ok then
            idx = clamp_diff_idx(val)
        end
    end
    if idx == nil and type(misc) == 'table' and type(misc.GetDifficulty) == 'function' then
        local ok, val = pcall(misc.GetDifficulty, 0)
        if ok then
            idx = clamp_diff_idx(val)
        end
    end
    idx = idx or 2
    return DIFFICULTY_NAMES[idx] or 'Normal', idx
end

-- ==========================================================================
-- 2. End-Game Diplomacy: Surrender, Defensive/Offensive Ceasefire, Cooldown (Gap 10)
-- ==========================================================================

function M.is_campaign_battle(api)
    local pg_game = type(api) == 'table' and api.PGGame or nil
    if type(pg_game) ~= 'table' or type(pg_game.Get_Is_Campaign) ~= 'function' then
        return true
    end
    local ok, is_camp = pcall(pg_game.Get_Is_Campaign)
    return not (ok and is_camp == false)
end

local function count_live_companies(cos)
    local n = 0
    for i = 1, #(cos or {}) do
        if cos[i] and cos[i].valid ~= false then
            n = n + 1
        end
    end
    return n
end

local function is_surrender_permitted(cfg, state, snap)
    if type(state) == 'table' and state.surrender_disabled == true then
        return false
    end
    if type(snap) == 'table' and snap.allow_surrender == false then
        return false
    end
    local rem = type(snap) == 'table' and tonumber(snap.time_remaining_s) or nil
    local stop_rem = cfg.stop_surrender_remaining_s or DEFAULT_STOP_SURRENDER_REM_S
    if rem ~= nil and rem < stop_rem then
        return false
    end
    return true
end

local function collect_endgame_metrics(snap, contacts)
    local live = count_live_companies(snap.own_companies)
    local res = tonumber(snap.corps_stock) or 0
    local sup = tonumber(snap.supply) or 0
    local own_f = tonumber(snap.own_flags_held) or #(snap.own_flags or {})
    local enemy_f = tonumber(snap.enemy_flags_held) or #(snap.enemy_flags or {})
    local lost_n = #(snap.lost_targets or {})
    local foe_n = #(contacts or {})
    return {
        live = live,
        res = res,
        sup = sup,
        own_f = own_f,
        enemy_f = enemy_f,
        lost_n = lost_n,
        foe_n = foe_n,
    }
end

local function evaluate_surrender_case(role, m, floor)
    local collapsed = m.live == 0 and m.res == 0 and m.own_f == 0 and m.sup < floor
    if collapsed then
        return 'surrender', 'collapsed_no_forces_or_flags'
    end
    if role == 'attack' then
        return nil, nil
    end
    local force_low = (m.live + m.res) <= 2
    local line_broken = m.own_f == 0 or m.lost_n >= 2
    local outnumbered = m.sup < floor or m.foe_n >= math.max(1, m.live * 2)
    if force_low and line_broken and outnumbered then
        return 'surrender', 'defence_overwhelmed_surrender'
    end
    return nil, nil
end

local function evaluate_ceasefire_case(role, cfg, m)
    local max_live = cfg.max_live_companies or 3
    local max_res = cfg.max_reserve_companies or 2
    local floor = cfg.min_supply_floor or 60
    if m.live <= max_live and m.res <= max_res and m.sup < floor then
        local reason = role == 'attack' and 'exhausted_force_and_supply' or 'defence_exhausted_ceasefire'
        return 'ceasefire', reason
    end
    if role == 'attack' and m.lost_n >= 2 and m.live <= (max_live + 1) and m.res <= max_res then
        return 'ceasefire', 'offensive_failed_and_lost_line'
    end
    return nil, 'combat_power_remaining'
end

local function is_in_reoffer_cooldown(state, t, cd)
    return type(state) == 'table' and state.last_offer_t ~= nil and (t - state.last_offer_t) < cd
end

local function is_total_collapse(m, floor)
    return m.live == 0 and m.res == 0 and m.own_f == 0 and m.sup < floor
end

-- Evaluate whether either Attack or Defence should offer surrender or ceasefire (with cooldown).
function M.evaluate_endgame_offer(data, state, role, snap, now_s, contacts)
    local cfg = type(data) == 'table' and data.CEASEFIRE or {}
    local t = tonumber(now_s) or 0.0
    if t < (cfg.min_elapsed_s or 300) then
        return nil, 'too_early_never_habit'
    end
    if is_in_reoffer_cooldown(state, t, cfg.reoffer_cooldown_s or DEFAULT_REOFFER_COOLDOWN_S) then
        return nil, 'reoffer_cooldown'
    end
    local m = collect_endgame_metrics(snap or {}, contacts)
    local floor = cfg.min_supply_floor or 60
    if m.own_f >= m.enemy_f and not is_total_collapse(m, floor) then
        return nil, 'ahead_or_tied_on_flags'
    end
    if is_surrender_permitted(cfg, state, snap) then
        local skind, sreason = evaluate_surrender_case(role, m, floor)
        if skind ~= nil then
            return skind, sreason
        end
    end
    return evaluate_ceasefire_case(role, cfg, m)
end

local function endgame_event_name(is_allies, offer_kind)
    if offer_kind == 'surrender' then
        return is_allies and 'HARDCHOICE_AI_SURRENDER_AS_ALLIED_00' or 'HARDCHOICE_AI_SURRENDER_AS_GERMANS_00'
    end
    return is_allies and 'HARDCHOICE_AI_CEASE_FIRE_AS_ALLIED_00' or 'HARDCHOICE_AI_CEASE_FIRE_AS_GERMANS_00'
end

local function is_allied_player(api, player)
    local pg_game = type(api) == 'table' and api.PGGame or nil
    if player == nil or type(pg_game) ~= 'table' or type(pg_game.Get_Player_Faction) ~= 'function' then
        return false
    end
    local ok_f, fac = pcall(pg_game.Get_Player_Faction, player)
    return ok_f and fac == 'Faction1'
end

-- Dispatch real stock HARDCHOICE_AI_{CEASE_FIRE,SURRENDER}_AS_* event in Campaign mode.
function M.dispatch_endgame_event(api, player, offer_kind, state, now_s)
    if (offer_kind ~= 'ceasefire' and offer_kind ~= 'surrender') or not M.is_campaign_battle(api) then
        return false, nil
    end
    local misc = type(api) == 'table' and api.Misc or nil
    if type(misc) ~= 'table' or type(misc.StartTacticalStrategicGameEvent) ~= 'function' then
        return false, nil
    end
    local ev_name = endgame_event_name(is_allied_player(api, player), offer_kind)
    local ok = pcall(misc.StartTacticalStrategicGameEvent, ev_name)
    if ok and type(state) == 'table' then
        state.last_offer_t = tonumber(now_s) or 0.0
        state.last_offer_kind = offer_kind
        state.offer_count = (state.offer_count or 0) + 1
    end
    return ok, ev_name
end

-- ==========================================================================
-- 3. Allied / Map-Script RPC Handling & Targeting Priorities (Gap 11)
-- ==========================================================================

local function ensure_cmd_state(cmd)
    if type(cmd.diplomacy_state) ~= 'table' then
        cmd.diplomacy_state = M.new_state()
    end
    return cmd.diplomacy_state
end

local function sum_composition_count(comp)
    if type(comp) ~= 'table' then
        return 0
    end
    local total = 0
    for _, v in pairs(comp) do
        local n = tonumber(v)
        if n ~= nil and n > 0 then
            total = total + math.floor(n)
        end
    end
    return total
end

local function resolve_target_from_ref(pg_game, ref)
    if ref == nil or type(pg_game) ~= 'table' then
        return nil, nil, nil
    end
    local ok_x, x = pcall(pg_game.Get_Object_X, ref)
    local ok_y, y = pcall(pg_game.Get_Object_Y, ref)
    local ok_id, oid = pcall(pg_game.Get_Object_ID, ref)
    if ok_x and ok_y and type(x) == 'number' and type(y) == 'number' then
        return ok_id and oid or nil, x, y
    end
    return nil, nil, nil
end

local function resolve_target_xy_id(target, api)
    if target == nil then
        return nil, nil, nil
    end
    local pg_game = type(api) == 'table' and api.PGGame or nil
    if
        type(target) == 'string'
        and type(pg_game) == 'table'
        and type(pg_game.Get_Object_By_Name) == 'function'
    then
        local ok_o, ref = pcall(pg_game.Get_Object_By_Name, target)
        if ok_o and ref ~= nil then
            return resolve_target_from_ref(pg_game, ref)
        end
        return nil, nil, nil
    end
    if type(target) == 'table' then
        local x = tonumber(target.x or target.X)
        local y = tonumber(target.y or target.Y)
        if x ~= nil and y ~= nil then
            return target.id, x, y
        end
    end
    return resolve_target_from_ref(pg_game, target)
end

local function extract_requested_count(data)
    if type(data) ~= 'table' then
        return 4
    end
    local direct = tonumber(data.AnyInfantryCount or data.count)
    if direct ~= nil and direct > 0 then
        return math.floor(direct)
    end
    if type(data.Companies) == 'table' and #data.Companies > 0 then
        return #data.Companies
    end
    local comp_n = sum_composition_count(data.Composition)
    return comp_n > 0 and comp_n or 4
end

local function record_rally_rpc(st, data, now_s, api)
    local d = type(data) == 'table' and data or {}
    local raw_tgt = d.RallyTarget or d.RallyPoint or d.Target or d
    local tid, tx, ty = resolve_target_xy_id(raw_tgt, api)
    st.rally = {
        force_name = d.ForceName ~= nil and tostring(d.ForceName) or 'rally',
        target_id = tid,
        x = tx,
        y = ty,
        count = extract_requested_count(d),
        hold_ground = false,
        requested_at = now_s,
        ttl_s = RALLY_TTL_S,
    }
    st.force_redirect_rally = false
end

local function record_attack_rpc(cmd, st, data, now_s, api)
    local d = type(data) == 'table' and data or {}
    local raw_tgt = d.Target or (type(d.Targets) == 'table' and d.Targets[1] or nil) or d
    local tid, tx, ty = resolve_target_xy_id(raw_tgt, api)
    st.manual_attack = {
        force_name = d.ForceName ~= nil and tostring(d.ForceName) or 'manual',
        target_id = tid,
        x = tx,
        y = ty,
        count = extract_requested_count(d),
        hold_ground = d.HoldGround == true,
        requested_at = now_s,
        ttl_s = ATTACK_TTL_S,
    }
    cmd.posture = 'STEP_ASSAULT'
end

local function switch_role(cmd, st, role)
    cmd.role = role
    cmd.side = role == 'attack' and 'atk' or 'def'
    cmd.posture = role == 'attack' and 'STEP_ASSAULT' or 'HOLD_IN_DEPTH'
    st.role_override = role
end

local function has_attack_payload(data)
    return type(data) == 'table' and (data.Target ~= nil or data.Targets ~= nil or data.ForceName ~= nil)
end

local RPC_HANDLERS = {
    AIDisableSurrender = function(cmd, st)
        st.surrender_disabled = true
        cmd.surrender_disabled = true
    end,
    AIReturnToDefense = function(cmd, st)
        switch_role(cmd, st, 'defend')
        st.manual_attack = nil
    end,
    AIContinueAttacking = function(cmd, st, data, t, api)
        switch_role(cmd, st, 'attack')
        if has_attack_payload(data) then
            record_attack_rpc(cmd, st, data, t, api)
        end
    end,
    AIRallyUnits = function(_, st, data, t, api)
        record_rally_rpc(st, data, t, api)
    end,
    AISendAttack = function(cmd, st, data, t, api)
        record_attack_rpc(cmd, st, data, t, api)
    end,
    AISetTargetingPriorities = function(_, st, data)
        if type(data) == 'table' then
            st.targeting_priorities = copy_num_map(data)
        end
    end,
    AIRedirectRally = function(_, st)
        st.force_redirect_rally = true
    end,
}

-- Handle any allied / map-script RPC or direct OffenseManager hook call.
function M.handle_rpc(cmd, name, data, now_s, api)
    if type(cmd) ~= 'table' then
        return false
    end
    local canon = RPC_ALIASES[tostring(name or '')] or tostring(name or '')
    local handler = RPC_HANDLERS[canon]
    if handler == nil then
        return false
    end
    handler(cmd, ensure_cmd_state(cmd), data, tonumber(now_s) or 0.0, api)
    return true
end

local function lookup_priority_weight(prios, cand)
    if type(prios) ~= 'table' or type(cand) ~= 'table' then
        return nil
    end
    local keys = { cand.name, cand.obj_type, cand.id ~= nil and tostring(cand.id) or nil }
    for i = 1, 3 do
        local k = keys[i]
        if k ~= nil and prios[k] ~= nil then
            return tonumber(prios[k])
        end
    end
    return nil
end

-- Score delta applied to attack axis selection from AISetTargetingPriorities weights.
function M.priority_score_delta(cmd, cand)
    local st = type(cmd) == 'table' and cmd.diplomacy_state or nil
    local w = lookup_priority_weight(st and st.targeting_priorities, cand)
    if w == nil then
        return 0.0
    end
    if w <= 0.0 then
        return -9000.0
    end
    return (w - 1.0) * 3500.0
end

-- Boost fire-support request priority if target matches AISetTargetingPriorities.
function M.boost_fire_priority(cmd, base_prio, name_or_type, target_id)
    local st = type(cmd) == 'table' and cmd.diplomacy_state or nil
    local w = lookup_priority_weight(
        st and st.targeting_priorities,
        { name = name_or_type, obj_type = name_or_type, id = target_id }
    )
    if w == nil then
        return base_prio
    end
    if w <= 0.0 then
        return math.max(1, base_prio - 30)
    end
    return base_prio + math.min(25, math.floor(w * 3))
end

-- ==========================================================================
-- 4. Executing Allied Rally/Attack Directives & Contested Rally Redirection
-- ==========================================================================

local function is_point_contested(x, y, enemies, radius_u)
    local r = radius_u or CONTESTED_RALLY_DIST_U
    for i = 1, #(enemies or {}) do
        local e = enemies[i]
        if dist(x, y, e.x, e.y) <= r then
            return true
        end
    end
    return false
end

-- Pick nearest safe own firing trench clear of visible enemies for redirected rally/staging.
function M.find_safe_redirect_trench(trenches, ref_x, ref_y, enemies, reserved_slots, exclude_id)
    local best, best_d = nil, 1e18
    for i = 1, #(trenches or {}) do
        local tr = trenches[i]
        local avail = (tr.free_slots or 1)
            - (type(reserved_slots) == 'table' and (reserved_slots[tr.id] or 0) or 0)
        if
            not tr.is_comm
            and not tr.under_lethal_fire
            and tr.id ~= exclude_id
            and avail > 0
            and not is_point_contested(tr.x, tr.y, enemies, SAFE_RALLY_MIN_ENEMY_DIST_U)
        then
            local d = dist(tr.x, tr.y, ref_x, ref_y)
            if d < best_d then
                best_d, best = d, tr
            end
        end
    end
    return best
end

local function is_directive_expired(dir, now_s)
    if type(dir) ~= 'table' then
        return true
    end
    return (now_s - (dir.requested_at or 0.0)) > (dir.ttl_s or RALLY_TTL_S)
end

local function resolve_directive_coords(dir, fallback_list)
    if dir.x ~= nil and dir.y ~= nil then
        return dir.x, dir.y, dir.target_id
    end
    if type(fallback_list) == 'table' and #fallback_list > 0 then
        return fallback_list[1].x, fallback_list[1].y, fallback_list[1].id
    end
    return nil, nil, nil
end

local function collect_rpc_force_candidates(own_cos, gx, gy, reserved_units, min_hp)
    local cands = {}
    for i = 1, #(own_cos or {}) do
        local c = own_cos[i]
        if c and c.valid ~= false and not reserved_units[c.id] and (c.hp or 1.0) >= min_hp then
            cands[#cands + 1] = { c = c, d = dist(c.x, c.y, gx, gy) }
        end
    end
    table.sort(cands, function(a, b)
        return a.d < b.d
    end)
    return cands
end

local function nearest_trench_within(trenches, gx, gy, max_r, reserved_slots)
    local best, best_d = nil, max_r
    for i = 1, #(trenches or {}) do
        local tr = trenches[i]
        local avail = (tr.free_slots or 1) - (reserved_slots[tr.id] or 0)
        if not tr.is_comm and not tr.under_lethal_fire and avail > 0 then
            local d = dist(tr.x, tr.y, gx, gy)
            if d < best_d then
                best_d, best = d, tr
            end
        end
    end
    return best
end

local function is_rpc_walk_active(cur, grp, dest_id, now_s)
    return cur ~= nil
        and cur.group_id == grp
        and cur.target_id == dest_id
        and (now_s - (cur.since_t or 0.0)) < RPC_WALK_COOLDOWN_S
end

local function order_one_rpc_unit(
    cmd,
    u,
    grp,
    role_tag,
    target_tr,
    gx,
    gy,
    tid,
    reserved_units,
    reserved_slots,
    now_s
)
    local dest_id = target_tr and target_tr.id or tid
    if is_rpc_walk_active(cmd.core.reg_owner(cmd.registry, u.id), grp, dest_id, now_s) then
        reserved_units[u.id] = true
        return 0
    end
    if target_tr and u.occupied_trench_id == target_tr.id then
        reserved_units[u.id] = true
        return 0
    end
    if not cmd.core.reg_transfer(cmd.registry, u.id, 'rpc', grp, role_tag, now_s, grp, true, dest_id) then
        return 0
    end
    local use_tr = target_tr ~= nil and u.is_tank ~= true
    local ok_o = use_tr and cmd.issue_order(u.id, 'enter_trench', target_tr.id, target_tr.x, target_tr.y)
        or cmd.issue_order(u.id, 'attack_move', dest_id, gx, gy)
    if ok_o == false then
        cmd.core.reg_set_target(cmd.registry, u.id, nil)
        return 0
    end
    if use_tr then
        reserved_slots[target_tr.id] = (reserved_slots[target_tr.id] or 0) + 1
    end
    reserved_units[u.id] = true
    return 1
end

local function execute_manual_attack(cmd, st, snap, enemies, reserved_units, reserved_slots, now_s)
    if is_directive_expired(st.manual_attack, now_s) then
        st.manual_attack = nil
        return 0
    end
    local gx, gy, tid = resolve_directive_coords(st.manual_attack, snap.enemy_flags)
    if gx == nil or gy == nil then
        return 0
    end
    local cands = collect_rpc_force_candidates(snap.own_companies, gx, gy, reserved_units, 0.40)
    local want = math.min(st.manual_attack.count or 4, #cands)
    local issued = 0
    for i = 1, want do
        local u = cands[i].c
        local tr =
            nearest_trench_within(snap.all_trenches or snap.enemy_trenches, gx, gy, 1500.0, reserved_slots)
        issued = issued
            + order_one_rpc_unit(
                cmd,
                u,
                'rpc_attack',
                'ASSAULT',
                tr,
                gx,
                gy,
                tid or -4100,
                reserved_units,
                reserved_slots,
                now_s
            )
    end
    for i = 1, #(enemies or {}) do
        if dist(enemies[i].x, enemies[i].y, gx, gy) <= 2200.0 then
            cmd.core.fire_request(cmd.fire_desk, {
                kind = 'pin_target',
                x = enemies[i].x,
                y = enemies[i].y,
                target_id = enemies[i].id,
                reason = 'support_rpc_manual_attack',
            })
            break
        end
    end
    return issued
end

local function execute_rally_directive(cmd, st, snap, enemies, reserved_units, reserved_slots, now_s)
    if is_directive_expired(st.rally, now_s) then
        st.rally = nil
        return 0
    end
    local gx, gy, tid = resolve_directive_coords(st.rally, snap.own_trenches)
    if gx == nil or gy == nil then
        return 0
    end
    if st.force_redirect_rally or is_point_contested(gx, gy, enemies, CONTESTED_RALLY_DIST_U) then
        local excl_id = tid
        if excl_id == nil then
            local cur_tr = nearest_trench_within(snap.own_trenches, gx, gy, 300.0, {})
            excl_id = cur_tr and cur_tr.id or nil
        end
        local safe_tr = M.find_safe_redirect_trench(snap.own_trenches, gx, gy, enemies, reserved_slots, excl_id)
        if safe_tr ~= nil then
            st.rally.x, st.rally.y, st.rally.target_id = safe_tr.x, safe_tr.y, safe_tr.id
            gx, gy, tid = safe_tr.x, safe_tr.y, safe_tr.id
        end
    end
    local cands = collect_rpc_force_candidates(snap.own_companies, gx, gy, reserved_units, 0.35)
    local want = math.min(st.rally.count or 4, #cands)
    local issued = 0
    for i = 1, want do
        local u = cands[i].c
        local tr = nearest_trench_within(snap.own_trenches, gx, gy, 1800.0, reserved_slots)
        issued = issued
            + order_one_rpc_unit(
                cmd,
                u,
                'rpc_rally',
                'STAGE',
                tr,
                gx,
                gy,
                tid or -4200,
                reserved_units,
                reserved_slots,
                now_s
            )
    end
    return issued
end

local function build_trench_map(trenches)
    local out = {}
    for i = 1, #(trenches or {}) do
        out[trenches[i].id] = trenches[i]
    end
    return out
end

local function needs_rally_redirect(c, cur, tr_by_id, enemies, force_flag)
    if not cur or (cur.group_id ~= 'stage' and cur.group_id ~= 'rpc_rally') then
        return false, nil
    end
    if force_flag then
        return true, c.occupied_trench_id or cur.target_id
    end
    local tid = c.occupied_trench_id or cur.target_id
    local tr = tid ~= nil and tr_by_id[tid] or nil
    if tr == nil then
        return false, nil
    end
    local dist_lim = cur.group_id == 'rpc_rally' and CONTESTED_RALLY_DIST_U or 650.0
    if tr.under_lethal_fire or is_point_contested(tr.x, tr.y, enemies, dist_lim) then
        return true, tr.id
    end
    return false, nil
end

-- Redirect staging / rally companies whenever enemies contest their staging trench (om_RedirectRally).
function M.step_redirect_contested_rally(cmd, snap, enemies, reserved_units, reserved_slots, now_s)
    if type(cmd.issue_order) ~= 'function' then
        return 0
    end
    local st = ensure_cmd_state(cmd)
    local tr_by_id = build_trench_map(snap.own_trenches)
    local issued = 0
    local cos = snap.own_companies or {}
    for i = 1, #cos do
        local c = cos[i]
        if c and c.valid ~= false and c.is_tank ~= true and not reserved_units[c.id] then
            local cur = cmd.core.reg_owner(cmd.registry, c.id)
            local redir, bad_tid = needs_rally_redirect(c, cur, tr_by_id, enemies, st.force_redirect_rally)
            if redir then
                local safe_tr =
                    M.find_safe_redirect_trench(snap.own_trenches, c.x, c.y, enemies, reserved_slots, bad_tid)
                if
                    safe_tr ~= nil
                    and cmd.core.reg_transfer(
                        cmd.registry,
                        c.id,
                        'rpc',
                        'rpc_rally',
                        'STAGE',
                        now_s,
                        'redirect_contested_rally',
                        true,
                        safe_tr.id
                    )
                then
                    if cmd.issue_order(c.id, 'enter_trench', safe_tr.id, safe_tr.x, safe_tr.y) ~= false then
                        reserved_units[c.id] = true
                        reserved_slots[safe_tr.id] = (reserved_slots[safe_tr.id] or 0) + 1
                        issued = issued + 1
                    else
                        cmd.core.reg_set_target(cmd.registry, c.id, nil)
                    end
                end
            end
        end
    end
    return issued
end

-- Feature-gated entry point for Attack & Defence endgame surrender/ceasefire offers.
-- Returns (handled_or_nil, kind, reason); nil means feature disabled (caller may use legacy path).
function M.step_endgame_offer(cmd, role, snap, now_s, contacts)
    local feat_fn = cmd.core and cmd.core.feature_enabled
    if type(feat_fn) ~= 'function' or not feat_fn(cmd.data, 'gap10_surrender_ceasefire', cmd.features) then
        return nil, nil, nil
    end
    local kind, reason = M.evaluate_endgame_offer(cmd.data, cmd.diplomacy_state, role, snap, now_s, contacts)
    if kind ~= nil then
        local ok = true
        if type(cmd.issue_endgame) == 'function' then
            ok = cmd.issue_endgame(kind, reason, now_s)
        elseif type(cmd.issue_ceasefire) == 'function' then
            ok = cmd.issue_ceasefire(reason, kind, now_s)
        end
        if ok == false then
            return false, nil, 'endgame_dispatch_declined'
        end
        return true, kind, reason
    end
    return false, nil, reason
end

-- Execute active allied/map-script rally and manual-attack RPC directives on tick.
function M.step_rpc_directives(cmd, snap, enemies, reserved_units, reserved_slots, now_s)
    if type(cmd.issue_order) ~= 'function' then
        return 0
    end
    local st = ensure_cmd_state(cmd)
    local issued = M.step_redirect_contested_rally(cmd, snap, enemies, reserved_units, reserved_slots, now_s)
    if st.manual_attack ~= nil then
        issued = issued + execute_manual_attack(cmd, st, snap, enemies, reserved_units, reserved_slots, now_s)
    end
    if st.rally ~= nil then
        issued = issued + execute_rally_directive(cmd, st, snap, enemies, reserved_units, reserved_slots, now_s)
    end
    st.force_redirect_rally = false
    return issued
end

-- Feature-gated wrapper used by both Attack and Defence ticks for Gap 11 RPC directives.
function M.step_if_enabled(cmd, snap, enemies, reserved_units, reserved_slots, now_s)
    local feat_fn = cmd.core and cmd.core.feature_enabled
    if type(feat_fn) ~= 'function' or not feat_fn(cmd.data, 'gap11_difficulty_rpcs', cmd.features) then
        return 0
    end
    return M.step_rpc_directives(cmd, snap, enemies, reserved_units, reserved_slots, now_s)
end

return M
