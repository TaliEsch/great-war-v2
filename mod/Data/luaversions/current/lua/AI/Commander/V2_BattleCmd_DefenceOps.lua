-- Defensive Armor Counter-Attack, Flank Refusal, HQ Security, and Live Battlefield Sensing
-- (Gap 7 for the unified Battle Commander).
-- Pure `stds.v2` Lua 5.1: zero globals, zero top-level `require`, SaveLoad-safe plain tables.
-- All unit orders flow through `UnitRegistry` (`cmd.registry`) and `cmd.issue_order` (single owner).

local M = {
    id = 'defence_ops',
    version = 1,
}

-- Campaign match duration extra seconds by build-17044257 difficulty index (0..4),
-- matching stock FAR_20x22_MAP_03.lua (base 1200s + extra = 35/30/25/20/20 min).
local BASE_BATTLE_TIME_S = 1200.0
local CAMPAIGN_EXTRA_TIME_S = {
    [0] = 900.0,
    [1] = 600.0,
    [2] = 300.0,
    [3] = 0.0,
    [4] = 0.0,
}

local BOMBARDMENT_WINDOW_S = 12.0
local ARTY_ACOUSTIC_WINDOW_S = 15.0
local TANK_REORDER_COOLDOWN_S = 10.0
local TANK_RESERVE_COOLDOWN_S = 18.0
local TANK_LOW_HP_PULLBACK = 0.25
local FLANK_WALK_COOLDOWN_S = 25.0

local function dist(ax, ay, bx, by)
    local dx = (bx or 0.0) - (ax or 0.0)
    local dy = (by or 0.0) - (ay or 0.0)
    return math.sqrt(dx * dx + dy * dy)
end

local function pcall_num(fn, ...)
    if type(fn) ~= 'function' then
        return nil
    end
    local ok, val = pcall(fn, ...)
    if ok and type(val) == 'number' then
        return val
    end
    return nil
end

local function check_obj_state(pg_game, ref, state_name, cache)
    if ref == nil or type(pg_game) ~= 'table' or type(pg_game.Is_Object_In_State) ~= 'function' then
        return false
    end
    if type(cache) == 'table' and cache[state_name] ~= nil then
        if not cache[state_name] then
            return false
        end
    elseif type(pg_game.Is_Object_State_String_Valid) == 'function' then
        local ok_v, valid = pcall(pg_game.Is_Object_State_String_Valid, state_name)
        local is_valid = ok_v and valid == true
        if type(cache) == 'table' then
            cache[state_name] = is_valid
        end
        if not is_valid then
            return false
        end
    end
    local ok, res = pcall(pg_game.Is_Object_In_State, ref, state_name)
    return ok and res == true
end

local function pcall_str(fn, ...)
    if type(fn) ~= 'function' then
        return nil
    end
    local ok, val = pcall(fn, ...)
    if ok and type(val) == 'string' and val ~= '' then
        return val
    end
    return nil
end

function M.capture_start_clock(api)
    local pg_game = type(api) == 'table' and api.PGGame or nil
    return type(pg_game) == 'table' and pcall_num(pg_game.Get_Game_Time) or nil
end

function M.capture_start_clock_if_enabled(api, core, data, features)
    if type(core) ~= 'table' or type(core.feature_enabled) ~= 'function' then
        return nil
    end
    if not core.feature_enabled(data, 'gap7_defence_tanks', features) then
        return nil
    end
    return M.capture_start_clock(api)
end

function M.advance_elapsed(api, cur_elapsed, start_clock)
    local next_t = (tonumber(cur_elapsed) or 0.0) + 1.0
    local pg_game = type(api) == 'table' and api.PGGame or nil
    local gt = type(pg_game) == 'table' and pcall_num(pg_game.Get_Game_Time) or nil
    if gt ~= nil then
        local delta = gt - (tonumber(start_clock) or 0.0)
        if delta > next_t then
            return delta
        end
    end
    return next_t
end

function M.restore_start_clock(api, saved_start, elapsed_s)
    local num = tonumber(saved_start)
    if num ~= nil then
        return num
    end
    local gt = M.capture_start_clock(api)
    if gt ~= nil then
        return gt - (tonumber(elapsed_s) or 0.0)
    end
    return nil
end

function M.new_runtime()
    return {
        battle_time_limit_s = nil,
        last_bombardment_t = nil,
        last_enrich_t = nil,
        prev_flag_progress = {},
        prev_comp_hp = {},
    }
end

function M.export_state(rt)
    if type(rt) ~= 'table' then
        return nil
    end
    return {
        battle_time_limit_s = tonumber(rt.battle_time_limit_s),
        last_bombardment_t = tonumber(rt.last_bombardment_t),
    }
end

function M.hydrate_state(saved)
    local rt = M.new_runtime()
    if type(saved) == 'table' then
        rt.battle_time_limit_s = tonumber(saved.battle_time_limit_s)
        rt.last_bombardment_t = tonumber(saved.last_bombardment_t)
    end
    return rt
end

-- ==========================================================================
-- 1. Live Battlefield Sensing: Contested Flags, Bombardment, Battle Clock
-- ==========================================================================

local function is_campaign_mode(pg_game)
    if type(pg_game) ~= 'table' or type(pg_game.Get_Is_Campaign) ~= 'function' then
        return true
    end
    local ok_c, camp = pcall(pg_game.Get_Is_Campaign)
    return not (ok_c and camp == false)
end

local function campaign_time_limit_s(pg_game, difficulty_idx)
    if type(pg_game) == 'table' then
        local custom_m = pcall_num(pg_game.Get_Campaign_Custom_Difficulty_BattleTimeLimit)
        if custom_m ~= nil and custom_m > 0 then
            return custom_m * 60.0
        end
    end
    local idx = tonumber(difficulty_idx)
    if idx == nil and type(pg_game) == 'table' then
        idx = pcall_num(pg_game.Get_Campaign_Difficulty)
    end
    local extra = (idx ~= nil and CAMPAIGN_EXTRA_TIME_S[math.floor(idx)]) or CAMPAIGN_EXTRA_TIME_S[2]
    return BASE_BATTLE_TIME_S + extra
end

local function resolve_battle_time_limit_s(api, difficulty_idx)
    local pg_game = type(api) == 'table' and api.PGGame or nil
    if is_campaign_mode(pg_game) then
        return campaign_time_limit_s(pg_game, difficulty_idx)
    end
    local pg_srv = type(api) == 'table' and api.PGServer or nil
    local skirmish_m = type(pg_srv) == 'table'
            and pcall_num(pg_srv.Request_Instance_Setting_Int, 'match_time_minutes')
        or nil
    if skirmish_m ~= nil and skirmish_m > 0 then
        return skirmish_m * 60.0
    end
    return BASE_BATTLE_TIME_S
end

local function flag_progress_dropping(fl_id, prog, max_v, rt, advance_trackers)
    if prog == nil or max_v == nil or max_v <= 0 or fl_id == nil then
        return false
    end
    local prev = rt.prev_flag_progress[fl_id]
    if advance_trackers then
        rt.prev_flag_progress[fl_id] = prog
    end
    return prev ~= nil and prog < prev and prog < max_v
end

local function inspect_one_flag(pg_game, ref, fl, own_team, is_own_flag, rt, state_cache, advance_trackers)
    if fl.name == nil then
        fl.name = pcall_str(pg_game.Get_Object_Name, ref)
    end
    if fl.obj_type == nil then
        fl.obj_type = pcall_str(pg_game.Get_Object_Type_Name, ref)
    end
    local cap_team = pcall_num(pg_game.Get_Capture_Point_Capturing_Team, ref)
    local prog = pcall_num(pg_game.Get_Capture_Point_Progress, ref)
    local max_v = pcall_num(pg_game.Get_Capture_Point_Max_Value, ref)
    if prog ~= nil and max_v ~= nil and max_v > 0 then
        fl.capture_progress_frac = math.max(0.0, math.min(1.0, prog / max_v))
    end
    if not is_own_flag then
        fl.contested = (cap_team ~= nil and own_team ~= nil and cap_team == own_team)
        return
    end
    local enemy_cap = cap_team ~= nil and cap_team > 0 and own_team ~= nil and cap_team ~= own_team
    local state_contest = check_obj_state(pg_game, ref, 'EnemyCaptureInProgress', state_cache)
    local dropping = flag_progress_dropping(fl.id, prog, max_v, rt, advance_trackers)
    fl.contested = fl.contested == true or enemy_cap or state_contest or dropping
end

local function annotate_flag_list(pg_game, flags, own_team, is_own_flag, rt, refs_by_id, state_cache, advance)
    if type(flags) ~= 'table' or type(pg_game) ~= 'table' then
        return
    end
    for i = 1, #flags do
        local fl = flags[i]
        local ref = (type(refs_by_id) == 'table' and fl.id ~= nil) and refs_by_id[fl.id] or nil
        if ref ~= nil then
            inspect_one_flag(pg_game, ref, fl, own_team, is_own_flag, rt, state_cache, advance)
        end
    end
end

local function has_recent_acoustic_shelling(support_rt, now_s)
    if type(support_rt) ~= 'table' then
        return false
    end
    local q = support_rt.acoustic_queue
    if type(q) == 'table' and #q > 0 then
        return true
    end
    local last_t = tonumber(support_rt.last_enemy_arty_t)
    return last_t ~= nil and (now_s - last_t) <= ARTY_ACOUSTIC_WINDOW_S
end

local function company_bombard_flags(c, rt, advance_trackers)
    local cur_hp = tonumber(c.hp) or 1.0
    local prev_hp = rt.prev_comp_hp[c.id]
    if advance_trackers then
        rt.prev_comp_hp[c.id] = cur_hp
    end
    local drop = prev_hp ~= nil and (prev_hp - cur_hp) or 0.0
    local supp = c.suppressed == true or c.in_gas == true
    local heavy = (supp and drop >= 0.06) or (c.occupied_trench_id ~= nil and drop >= 0.12)
    return supp, heavy
end

local function sense_company_bombardment(own_cos, rt, advance_trackers)
    local suppressed_n, heavy_hits = 0, 0
    local live_ids = {}
    for i = 1, #(own_cos or {}) do
        local c = own_cos[i]
        if c and c.id ~= nil and c.valid ~= false then
            live_ids[c.id] = true
            local supp, heavy = company_bombard_flags(c, rt, advance_trackers)
            if supp then
                suppressed_n = suppressed_n + 1
            end
            if heavy then
                heavy_hits = heavy_hits + 1
            end
        end
    end
    if advance_trackers then
        for cid in pairs(rt.prev_comp_hp) do
            if not live_ids[cid] then
                rt.prev_comp_hp[cid] = nil
            end
        end
    end
    return heavy_hits >= 1 or suppressed_n >= 2
end

-- Enrich a live snapshot with flag contestation, bombardment status, and battle time remaining.
function M.enrich_snapshot(api, rt, snap, opts)
    if type(rt) ~= 'table' or type(snap) ~= 'table' then
        return snap
    end
    opts = type(opts) == 'table' and opts or {}
    local now_s = tonumber(opts.now_s) or 0.0
    local advance = (rt.last_enrich_t == nil or rt.last_enrich_t ~= now_s)
    local pg_game = type(api) == 'table' and api.PGGame or nil
    annotate_flag_list(
        pg_game,
        snap.own_flags,
        opts.own_team,
        true,
        rt,
        opts.refs_by_id,
        opts.state_cache,
        advance
    )
    annotate_flag_list(
        pg_game,
        snap.enemy_flags,
        opts.own_team,
        false,
        rt,
        opts.refs_by_id,
        opts.state_cache,
        advance
    )
    if
        has_recent_acoustic_shelling(opts.support_rt, now_s)
        or sense_company_bombardment(snap.own_companies, rt, advance)
    then
        rt.last_bombardment_t = now_s
    end
    if advance then
        rt.last_enrich_t = now_s
    end
    snap.under_bombardment = rt.last_bombardment_t ~= nil
        and (now_s - rt.last_bombardment_t) <= BOMBARDMENT_WINDOW_S
    if rt.battle_time_limit_s == nil then
        rt.battle_time_limit_s = resolve_battle_time_limit_s(api, opts.difficulty_idx)
    end
    snap.time_remaining_s = math.max(0.0, rt.battle_time_limit_s - now_s)
    return snap
end

-- ==========================================================================
-- 2. Defensive Tank Spawning Policy & Live Counter-Attack Control
-- ==========================================================================

local function count_own_by_role(own_cos)
    local inf_n, tank_n = 0, 0
    for i = 1, #(own_cos or {}) do
        local c = own_cos[i]
        if c and c.valid ~= false then
            if c.is_tank == true then
                tank_n = tank_n + 1
            else
                inf_n = inf_n + 1
            end
        end
    end
    return inf_n, tank_n
end

local function has_breakthrough_alarm(snap)
    if #(snap.lost_targets or {}) > 0 then
        return true
    end
    local flags = snap.own_flags or {}
    for i = 1, #flags do
        if flags[i].contested == true then
            return true
        end
    end
    return false
end

local function can_spawn_live_defence_tank(tank_n, sup, snap)
    if tank_n >= 2 or sup < 260.0 then
        return false
    end
    return has_breakthrough_alarm(snap) or (tank_n == 0 and sup >= 450.0)
end

-- Decide how many defensive tanks may spawn without starving infantry garrisons or fair Supply.
function M.plan_defence_tank_spawn(role, supply, reserve_floor, snap, is_prebattle)
    if role == 'attack' or type(snap) ~= 'table' then
        return 0
    end
    local inf_n, tank_n = count_own_by_role(snap.own_companies)
    if inf_n < 4 then
        return 0
    end
    local sup = tonumber(supply) or 0.0
    if is_prebattle then
        local floor = tonumber(reserve_floor) or 150.0
        return (tank_n == 0 and sup >= (floor + 240.0)) and 1 or 0
    end
    return can_spawn_live_defence_tank(tank_n, sup, snap) and 1 or 0
end

local function collect_own_tanks(own_cos)
    local tanks = {}
    for i = 1, #(own_cos or {}) do
        local c = own_cos[i]
        if c and c.valid ~= false and c.is_tank == true then
            tanks[#tanks + 1] = c
        end
    end
    table.sort(tanks, function(a, b)
        return tostring(a.id) < tostring(b.id)
    end)
    return tanks
end

local function min_dist_to_points(x, y, pts)
    local best = 1e18
    for i = 1, #(pts or {}) do
        local d = dist(x, y, pts[i].x, pts[i].y)
        if d < best then
            best = d
        end
    end
    return best
end

local function min_dist_to_contested_flags(x, y, flags)
    local best = 1e18
    for i = 1, #(flags or {}) do
        if flags[i].contested == true then
            local d = dist(x, y, flags[i].x, flags[i].y)
            if d < best then
                best = d
            end
        end
    end
    return best
end

local function score_enemy_breakthrough(e, snap)
    if e.is_static then
        return 0.0, false
    end
    local d_contest = min_dist_to_contested_flags(e.x, e.y, snap.own_flags)
    local d_lost = min_dist_to_points(e.x, e.y, snap.lost_targets)
    local d_hq = snap.own_hq and dist(e.x, e.y, snap.own_hq.x, snap.own_hq.y) or 1e18
    local d_flag = min_dist_to_points(e.x, e.y, snap.own_flags)
    local d_tr = min_dist_to_points(e.x, e.y, snap.own_trenches)
    local score
    local urgent = false
    if d_contest <= 3200.0 or d_lost <= 3200.0 then
        score, urgent = 120.0, true
    elseif d_hq <= 3800.0 then
        score, urgent = 110.0, true
    elseif d_flag <= 2800.0 then
        score = 80.0
    elseif d_tr <= 3000.0 then
        score = 60.0
    elseif d_flag <= 4600.0 or d_tr <= 4200.0 then
        score = 35.0
    else
        return 0.0, false
    end
    return score + (e.is_tank and 18.0 or 12.0), urgent
end

local function pick_tank_breakthrough_target(tk, snap, enemies, clock_hold)
    local best_tgt, best_sc, best_reason = nil, 0.0, 'counterattack_breakthrough'
    for i = 1, #(enemies or {}) do
        local e = enemies[i]
        local sc, urgent = score_enemy_breakthrough(e, snap)
        if sc > 0.0 and (not clock_hold or urgent) then
            local net = sc - dist(tk.x, tk.y, e.x, e.y) * 0.006
            if net > best_sc then
                best_sc = net
                best_tgt = { id = e.id, x = e.x, y = e.y, urgent = urgent }
                best_reason = urgent and 'counterattack_urgent_breach' or 'counterattack_breakthrough'
            end
        end
    end
    local lost = snap.lost_targets or {}
    for i = 1, #lost do
        local lt = lost[i]
        local net = 90.0 - dist(tk.x, tk.y, lt.x, lt.y) * 0.006
        if net > best_sc then
            best_sc = net
            best_tgt = { id = lt.id, x = lt.x, y = lt.y, urgent = true }
            best_reason = 'counterattack_lost_flag'
        end
    end
    return best_tgt, best_reason
end

local function path_hits_at_gun(tk, tx, ty, steps, w, core, tank_coord, support_cfg)
    local probe = {
        id = w.id,
        x = w.x,
        y = w.y,
        visible = true,
        alive = true,
        suppressed = false,
        is_fort = (w.is_fort == true or w.is_concrete == true),
        facing = w.facing,
    }
    for s = 1, steps do
        local frac = s / steps
        local px = tk.x + (tx - tk.x) * frac
        local py = tk.y + (ty - tk.y) * frac
        if tank_coord.in_at_gun_danger(px, py, probe, support_cfg, core) then
            return true
        end
    end
    return false
end

local function find_blocking_enemy_at_gun(tk, tx, ty, snap, core, tank_coord, support_cfg)
    local tcfg = type(support_cfg) == 'table' and support_cfg.tanks or nil
    if not (tank_coord and tcfg and tcfg.field_cannon_range_u and core) then
        return nil
    end
    local weapons = snap.enemy_weapons or {}
    local steps = math.max(2, math.ceil(dist(tk.x, tk.y, tx, ty) / 1000.0))
    for i = 1, #weapons do
        local w = weapons[i]
        if w.is_at_cannon and w.visible ~= false and not w.destroyed and not w.suppressed then
            if path_hits_at_gun(tk, tx, ty, steps, w, core, tank_coord, support_cfg) then
                return w
            end
        end
    end
    return nil
end

local function compute_tank_reserve_xy(snap)
    local flags = snap.own_flags or {}
    local hq = snap.own_hq
    if #flags == 0 then
        if snap.fallback_trench then
            return snap.fallback_trench.x, snap.fallback_trench.y
        end
        return hq and hq.x or nil, hq and hq.y or nil
    end
    local sx, sy = 0.0, 0.0
    for i = 1, #flags do
        sx = sx + flags[i].x
        sy = sy + flags[i].y
    end
    local cx, cy = sx / #flags, sy / #flags
    if not hq then
        return cx, cy
    end
    local dx, dy = hq.x - cx, hq.y - cy
    local d = math.max(1.0, math.sqrt(dx * dx + dy * dy))
    local back = math.min(1400.0, d * 0.45)
    return cx + (dx / d) * back, cy + (dy / d) * back
end

local function issue_tank_move(
    cmd,
    tk,
    grp,
    target_id,
    x,
    y,
    reason,
    cooldown_s,
    now_s,
    reserved_units,
    order_kind
)
    local cur = cmd.core.reg_owner(cmd.registry, tk.id)
    if
        cur
        and cur.group_id == grp
        and cur.target_id == target_id
        and (now_s - (cur.since_t or 0.0)) < cooldown_s
    then
        reserved_units[tk.id] = true
        return 0
    end
    if not cmd.core.reg_transfer(cmd.registry, tk.id, 'def', grp, 'ARMOR', now_s, reason, true, target_id) then
        return 0
    end
    if cmd.issue_order(tk.id, order_kind or 'attack_move', target_id, x, y) == false then
        cmd.core.reg_set_target(cmd.registry, tk.id, nil)
        return 0
    end
    reserved_units[tk.id] = true
    return 1
end

local function step_one_defence_tank(
    cmd,
    tk,
    snap,
    enemies,
    reserved_units,
    clock_hold,
    now_s,
    tank_coord,
    support_cfg
)
    if (tk.hp or 1.0) < TANK_LOW_HP_PULLBACK then
        local rx, ry = compute_tank_reserve_xy(snap)
        if rx ~= nil and dist(tk.x, tk.y, rx, ry) > 650.0 then
            return issue_tank_move(
                cmd,
                tk,
                'def_tank_pullback',
                -2001,
                rx,
                ry,
                'wounded_tank_pullback',
                TANK_RESERVE_COOLDOWN_S,
                now_s,
                reserved_units,
                'move'
            )
        end
        reserved_units[tk.id] = true
        return 0
    end
    local tgt, reason = pick_tank_breakthrough_target(tk, snap, enemies, clock_hold)
    if tgt ~= nil then
        local at = find_blocking_enemy_at_gun(tk, tgt.x, tgt.y, snap, cmd.core, tank_coord, support_cfg)
        if at ~= nil then
            cmd.core.fire_request(cmd.fire_desk, {
                kind = 'counter_mg',
                x = at.x,
                y = at.y,
                target_id = at.id,
                is_structure = true,
                reason = 'clear_at_for_defence_tank',
            })
            local rx, ry = compute_tank_reserve_xy(snap)
            if rx ~= nil and dist(tk.x, tk.y, rx, ry) > 600.0 then
                return issue_tank_move(
                    cmd,
                    tk,
                    'def_tank_standoff',
                    at.id,
                    rx,
                    ry,
                    'avoid_enemy_at_gun',
                    TANK_REORDER_COOLDOWN_S,
                    now_s,
                    reserved_units
                )
            end
            reserved_units[tk.id] = true
            return 0
        end
        return issue_tank_move(
            cmd,
            tk,
            'def_tank',
            tgt.id,
            tgt.x,
            tgt.y,
            reason,
            TANK_REORDER_COOLDOWN_S,
            now_s,
            reserved_units
        )
    end
    if not clock_hold then
        local rx, ry = compute_tank_reserve_xy(snap)
        if rx ~= nil and dist(tk.x, tk.y, rx, ry) > 1200.0 then
            return issue_tank_move(
                cmd,
                tk,
                'def_tank_reserve',
                -2000,
                rx,
                ry,
                'central_mobile_armor_reserve',
                TANK_RESERVE_COOLDOWN_S,
                now_s,
                reserved_units
            )
        end
    end
    return 0
end

-- Coordinate friendly defending tanks against enemy breakthroughs (fog-strict, single-owner).
function M.step_defence_tanks(cmd, snap, enemies, reserved_units, clock_hold, now_s, tank_coord, support_cfg)
    if type(cmd.issue_order) ~= 'function' then
        return 0
    end
    local tanks = collect_own_tanks(snap.own_companies)
    local issued = 0
    for i = 1, #tanks do
        local tk = tanks[i]
        if not reserved_units[tk.id] then
            issued = issued
                + step_one_defence_tank(
                    cmd,
                    tk,
                    snap,
                    enemies,
                    reserved_units,
                    clock_hold,
                    now_s,
                    tank_coord,
                    support_cfg
                )
        end
    end
    return issued
end

-- ==========================================================================
-- 3. Flank Refusal (Bending Back a Threatened Flank) & HQ Lane Security
-- ==========================================================================

local function find_threatened_wing_pos(snap, enemies)
    local lost = snap.lost_targets or {}
    if #lost > 0 then
        return { id = lost[1].id, x = lost[1].x, y = lost[1].y }, true
    end
    local flags = snap.own_flags or {}
    local best_fl, best_pressure = nil, 0
    for i = 1, #flags do
        local fl = flags[i]
        local near_e = 0
        for j = 1, #(enemies or {}) do
            if not enemies[j].is_static and dist(fl.x, fl.y, enemies[j].x, enemies[j].y) <= 2800.0 then
                near_e = near_e + 1
            end
        end
        local pressure = near_e + (fl.contested == true and 2 or 0)
        if pressure >= 2 and pressure > best_pressure then
            best_pressure, best_fl = pressure, fl
        end
    end
    if best_fl ~= nil then
        return { id = best_fl.id, x = best_fl.x, y = best_fl.y }, false
    end
    return nil, false
end

local function trench_covers_flank(tr, wing_pos, hq, core, data)
    local d_wing = dist(tr.x, tr.y, wing_pos.x, wing_pos.y)
    if d_wing < 550.0 or d_wing > 4600.0 then
        return false
    end
    if hq ~= nil then
        local d_tr_hq = dist(tr.x, tr.y, hq.x, hq.y)
        local d_wing_hq = dist(wing_pos.x, wing_pos.y, hq.x, hq.y)
        if d_tr_hq > (d_wing_hq + 700.0) then
            return false
        end
    end
    if core and data and tr.facing ~= nil then
        local sec = core.build_sector(data, tr.id, 'trench', tr.x, tr.y, tr.facing, tr.tier)
        if sec and core.sector_covers_point(sec, wing_pos.x, wing_pos.y) then
            return true
        end
    end
    return d_wing <= 3600.0
end

local function build_flank_side_trenches(snap, wing_pos, reserved_slots, core, data)
    local out = {}
    local trs = snap.own_trenches or {}
    for i = 1, #trs do
        local tr = trs[i]
        local avail = (tr.free_slots or 1) - (reserved_slots[tr.id] or 0)
        if not tr.is_comm and not tr.under_lethal_fire and avail > 0 then
            if trench_covers_flank(tr, wing_pos, snap.own_hq, core, data) then
                out[#out + 1] = {
                    id = tr.id,
                    x = tr.x,
                    y = tr.y,
                    free_slots = avail,
                    covers_lost_wing = true,
                }
            end
        end
    end
    return out
end

local function is_sole_flag_screen(c, flags, flag_counts, tr_by_id)
    local tr = c.occupied_trench_id and tr_by_id and tr_by_id[c.occupied_trench_id] or nil
    local px, py = tr and tr.x or c.x, tr and tr.y or c.y
    for i = 1, #(flags or {}) do
        local fl = flags[i]
        local fk = fl.id or i
        if (flag_counts[fk] or 0) <= 1 and dist(px, py, fl.x, fl.y) <= 2600.0 then
            return true
        end
    end
    return false
end

local function collect_flank_candidates(snap, reserved_units, flag_counts, tr_by_id, side_set)
    local cands = {}
    local cos = snap.own_companies or {}
    for i = 1, #cos do
        local c = cos[i]
        if
            c
            and c.valid ~= false
            and c.is_tank ~= true
            and not reserved_units[c.id]
            and not (c.occupied_trench_id ~= nil and side_set[c.occupied_trench_id])
        then
            cands[#cands + 1] = {
                id = c.id,
                x = c.x,
                y = c.y,
                hp = c.hp,
                occupied_trench_id = c.occupied_trench_id,
                sole_front_screen = is_sole_flag_screen(c, snap.own_flags, flag_counts, tr_by_id),
            }
        end
    end
    return cands
end

local function find_trench_xy(trenches, tid)
    for i = 1, #(trenches or {}) do
        if trenches[i].id == tid then
            return trenches[i].x, trenches[i].y
        end
    end
    return nil, nil
end

local function pick_nearest_open_flank_holder(cands, bx, by)
    local best_c, best_d = nil, 1e18
    for i = 1, #cands do
        local c = cands[i]
        if (c.hp or 1.0) >= 0.60 and c.occupied_trench_id == nil and not c.sole_front_screen then
            local dc = dist(c.x, c.y, bx, by)
            if dc < best_d then
                best_d, best_c = dc, c
            end
        end
    end
    return best_c, best_d
end

local function unit_anchor_xy(unit, tr_by_id)
    local tid = unit.occupied_trench_id
    local tr = (tid ~= nil and type(tr_by_id) == 'table') and tr_by_id[tid] or nil
    if tr ~= nil then
        return tr.x, tr.y
    end
    return unit.x, unit.y
end

local function decrement_source_flag_count(unit, flags, flag_counts, tr_by_id)
    if type(unit) ~= 'table' or type(flag_counts) ~= 'table' then
        return
    end
    local px, py = unit_anchor_xy(unit, tr_by_id)
    local fl_list = flags or {}
    for i = 1, #fl_list do
        local fl = fl_list[i]
        local fk = fl.id or i
        if dist(px, py, fl.x, fl.y) <= 2600.0 and (flag_counts[fk] or 0) > 0 then
            flag_counts[fk] = flag_counts[fk] - 1
            return
        end
    end
end

local function find_company_by_id(cos, uid)
    for i = 1, #(cos or {}) do
        if cos[i].id == uid then
            return cos[i]
        end
    end
    return nil
end

local function bend_flank_in_open(cmd, wing_pos, cands, snap, reserved_units, flag_counts, tr_by_id, now_s)
    local hq = snap.own_hq
    if not hq then
        return 0
    end
    local dx, dy = hq.x - wing_pos.x, hq.y - wing_pos.y
    local d = math.max(1.0, math.sqrt(dx * dx + dy * dy))
    local bx = wing_pos.x + (dx / d) * math.min(1500.0, d * 0.45)
    local by = wing_pos.y + (dy / d) * math.min(1500.0, d * 0.45)
    local best_c, best_d = pick_nearest_open_flank_holder(cands, bx, by)
    if not best_c or best_d <= 550.0 then
        return 0
    end
    local cur = cmd.core.reg_owner(cmd.registry, best_c.id)
    if cur and cur.group_id == 'flank_refusal' and (now_s - (cur.since_t or 0.0)) < FLANK_WALK_COOLDOWN_S then
        reserved_units[best_c.id] = true
        return 0
    end
    local tid = -(3000 + (tonumber(wing_pos.id) or 1))
    if
        not cmd.core.reg_transfer(
            cmd.registry,
            best_c.id,
            'def',
            'flank_refusal',
            'GARRISON',
            now_s,
            'refuse_open_flank',
            true,
            tid
        )
    then
        return 0
    end
    if cmd.issue_order(best_c.id, 'attack_move', tid, bx, by) == false then
        cmd.core.reg_set_target(cmd.registry, best_c.id, nil)
        return 0
    end
    reserved_units[best_c.id] = true
    decrement_source_flag_count(best_c, snap.own_flags, flag_counts, tr_by_id)
    return 1
end

local function step_flank_refusal(
    cmd,
    defence_mod,
    snap,
    enemies,
    reserved_units,
    reserved_slots,
    flag_counts,
    tr_by_id,
    now_s
)
    local wing_pos = find_threatened_wing_pos(snap, enemies)
    if not wing_pos then
        return 0
    end
    local side_trs = build_flank_side_trenches(snap, wing_pos, reserved_slots, cmd.core, cmd.data)
    local side_set = {}
    for i = 1, #side_trs do
        side_set[side_trs[i].id] = true
    end
    local cands = collect_flank_candidates(snap, reserved_units, flag_counts, tr_by_id, side_set)
    if #side_trs > 0 then
        local plan = defence_mod.plan_flank_refusal(wing_pos, side_trs, cands)
        if not plan then
            return 0
        end
        local cur = cmd.core.reg_owner(cmd.registry, plan.unit_id)
        if
            cur
            and cur.group_id == 'flank_refusal'
            and cur.target_id == plan.trench_id
            and (now_s - (cur.since_t or 0.0)) < FLANK_WALK_COOLDOWN_S
        then
            reserved_units[plan.unit_id] = true
            reserved_slots[plan.trench_id] = (reserved_slots[plan.trench_id] or 0) + 1
            return 0
        end
        local tx, ty = find_trench_xy(side_trs, plan.trench_id)
        if
            tx ~= nil
            and cmd.core.reg_transfer(
                cmd.registry,
                plan.unit_id,
                'def',
                'flank_refusal',
                'GARRISON',
                now_s,
                plan.reason,
                true,
                plan.trench_id
            )
        then
            if cmd.issue_order(plan.unit_id, 'enter_trench', plan.trench_id, tx, ty) == false then
                cmd.core.reg_set_target(cmd.registry, plan.unit_id, nil)
                return 0
            end
            reserved_units[plan.unit_id] = true
            reserved_slots[plan.trench_id] = (reserved_slots[plan.trench_id] or 0) + 1
            decrement_source_flag_count(
                find_company_by_id(snap.own_companies, plan.unit_id),
                snap.own_flags,
                flag_counts,
                tr_by_id
            )
            return 1
        end
        return 0
    end
    return bend_flank_in_open(cmd, wing_pos, cands, snap, reserved_units, flag_counts, tr_by_id, now_s)
end

local function find_unblocked_hq_threat(hq, own_cos, enemies)
    local best_e, best_d = nil, 4000.0
    for i = 1, #(enemies or {}) do
        local e = enemies[i]
        if not e.is_tank and not e.is_static then
            local d = dist(e.x, e.y, hq.x, hq.y)
            if d < best_d then
                local screened = false
                for j = 1, #(own_cos or {}) do
                    local c = own_cos[j]
                    if
                        c.valid ~= false
                        and dist(c.x, c.y, e.x, e.y) <= 1600.0
                        and dist(c.x, c.y, hq.x, hq.y) <= d
                    then
                        screened = true
                        break
                    end
                end
                if not screened then
                    best_d, best_e = d, e
                end
            end
        end
    end
    return best_e, best_d
end

local function collect_hq_scramblers(snap, mid_x, mid_y, reserved_units, flag_counts, tr_by_id)
    local spares = {}
    local cos = snap.own_companies or {}
    for i = 1, #cos do
        local c = cos[i]
        if
            c.valid ~= false
            and c.is_tank ~= true
            and not reserved_units[c.id]
            and (c.hp or 1.0) >= 0.45
            and not is_sole_flag_screen(c, snap.own_flags, flag_counts, tr_by_id)
        then
            spares[#spares + 1] = { c = c, d = dist(c.x, c.y, mid_x, mid_y) }
        end
    end
    table.sort(spares, function(a, b)
        return a.d < b.d
    end)
    return spares
end

local function dispatch_one_hq_scrambler(cmd, u, gx, gy, reason, reserved_units, now_s)
    local cur = cmd.core.reg_owner(cmd.registry, u.id)
    if cur and cur.group_id == 'hq_security' and (now_s - (cur.since_t or 0.0)) < FLANK_WALK_COOLDOWN_S then
        reserved_units[u.id] = true
        return 0
    end
    if
        not cmd.core.reg_transfer(
            cmd.registry,
            u.id,
            'def',
            'hq_security',
            'RESERVE',
            now_s,
            reason,
            true,
            -2500
        )
    then
        return 0
    end
    if cmd.issue_order(u.id, 'attack_move', -2500, gx, gy) == false then
        cmd.core.reg_set_target(cmd.registry, u.id, nil)
        return 0
    end
    reserved_units[u.id] = true
    return 1
end

local function step_hq_security(cmd, defence_mod, snap, enemies, reserved_units, flag_counts, tr_by_id, now_s)
    local hq = snap.own_hq
    if not hq then
        return 0
    end
    local threat, d_enemy = find_unblocked_hq_threat(hq, snap.own_companies, enemies)
    if not threat then
        return 0
    end
    local mid_x, mid_y = (hq.x + threat.x) * 0.5, (hq.y + threat.y) * 0.5
    local spares = collect_hq_scramblers(snap, mid_x, mid_y, reserved_units, flag_counts, tr_by_id)
    if #spares == 0 then
        return 0
    end
    local dec = defence_mod.decide_hq_security(true, d_enemy / 150.0, spares[1].d / 150.0, #spares)
    local gx = dec.action == 'FORWARD_BLOCK' and mid_x or hq.x
    local gy = dec.action == 'FORWARD_BLOCK' and mid_y or hq.y
    local issued = 0
    for i = 1, math.min(dec.units_n or 0, #spares) do
        local u = spares[i].c
        if not is_sole_flag_screen(u, snap.own_flags, flag_counts, tr_by_id) then
            local n = dispatch_one_hq_scrambler(cmd, u, gx, gy, dec.reason, reserved_units, now_s)
            if n > 0 then
                decrement_source_flag_count(u, snap.own_flags, flag_counts, tr_by_id)
                issued = issued + n
            end
        end
    end
    return issued
end

-- Run flank refusal and HQ lane security when feature-enabled.
function M.step_flank_and_hq(
    cmd,
    defence_mod,
    snap,
    enemies,
    reserved_units,
    reserved_slots,
    flag_counts,
    tr_by_id,
    clock_hold,
    now_s
)
    if type(cmd.issue_order) ~= 'function' or type(defence_mod) ~= 'table' then
        return 0
    end
    local issued =
        step_hq_security(cmd, defence_mod, snap, enemies, reserved_units, flag_counts, tr_by_id, now_s)
    if not clock_hold or #(snap.lost_targets or {}) > 0 then
        issued = issued
            + step_flank_refusal(
                cmd,
                defence_mod,
                snap,
                enemies,
                reserved_units,
                reserved_slots,
                flag_counts,
                tr_by_id,
                now_s
            )
    end
    return issued
end

return M
