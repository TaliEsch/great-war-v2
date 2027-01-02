-- Standalone Emergency Mode for the Battle Commander (pure `stds.v2` Lua).
-- Zero dependence on Core, Data, Shell, Defence, Attack, Siting, Support, or Diplomacy modules.
-- When the main commander fails during a battle, this simple, fault-isolated controller takes
-- over instead of immediately handing back to the base game's stock AI:
--   1. man_trenches   - move idle infantry into open friendly trenches
--   2. hold_flags     - cover undefended friendly flags or pull back toward HQ
--   3. shoot_visible  - fire artillery at visible enemies with strict friendly-fire clearance
--   4. buy_infantry   - reinforce infantry fairly (corps stock + Supply floor, zero cheats)
--   5. advance_attack - keep an attack moving toward enemy flags or visible enemies
-- Each part runs inside its own pcall: a faulty part switches ONLY itself off while the rest
-- continue running. If all 5 parts fail, signals `all_parts_disabled = true` so the caller can
-- fall back to the stock AI as last resort. Strict fair-sight (`vision_fn`) and Save/Load safe.

local M = {
    id = 'emergency',
    version = 1,
}

M.PARTS = {
    'man_trenches',
    'hold_flags',
    'shoot_visible',
    'buy_infantry',
    'advance_attack',
}

local MAX_STR = 120
local ORDER_COOLDOWN_S = 12.0
local FLAG_COOLDOWN_S = 14.0
local ATTACK_COOLDOWN_S = 16.0
local FIRE_COOLDOWN_S = 20.0
local BUY_COOLDOWN_S = 18.0
local FIRE_MIN_SUPPLY = 100.0
local FIRE_FF_CLEAR_U = 1450.0
local BUY_MIN_SUPPLY = 160.0
local FLAG_COVER_RADIUS_U = 2400.0
local HQ_HOLD_RADIUS_U = 3200.0

local function dist(ax, ay, bx, by)
    local dx = (tonumber(bx) or 0.0) - (tonumber(ax) or 0.0)
    local dy = (tonumber(by) or 0.0) - (tonumber(ay) or 0.0)
    return math.sqrt(dx * dx + dy * dy)
end

local function trim_str(v)
    local s = tostring(v or '')
    if #s > MAX_STR then
        return string.sub(s, 1, MAX_STR)
    end
    return s
end

local function copy_bool_map(src)
    local out = {}
    if type(src) == 'table' then
        for k, v in pairs(src) do
            if type(k) == 'string' and v == true then
                out[k] = true
            end
        end
    end
    return out
end

local function copy_str_map(src)
    local out = {}
    if type(src) == 'table' then
        for k, v in pairs(src) do
            if type(k) == 'string' and v ~= nil then
                out[k] = trim_str(v)
            end
        end
    end
    return out
end

local function copy_num_map(src)
    local out = {}
    if type(src) == 'table' then
        for k, v in pairs(src) do
            local n = tonumber(v)
            if (type(k) == 'number' or type(k) == 'string') and n ~= nil then
                out[k] = n
            end
        end
    end
    return out
end

function M.new_state()
    return {
        active = false,
        reason = '',
        stage = '',
        activated_t = -1,
        disabled_parts = {},
        part_errors = {},
        last_order_t = {},
        last_fire_t = -1e9,
        last_buy_t = -1e9,
        ticks = 0,
    }
end

function M.activate(st, now_s, reason, stage)
    if type(st) ~= 'table' then
        return
    end
    st.active = true
    st.activated_t = tonumber(now_s) or 0.0
    st.reason = trim_str(reason or 'commander_error')
    st.stage = trim_str(stage or 'unknown')
end

function M.export_state(st)
    if type(st) ~= 'table' then
        return M.new_state()
    end
    return {
        active = st.active == true,
        reason = trim_str(st.reason),
        stage = trim_str(st.stage),
        activated_t = tonumber(st.activated_t) or -1,
        disabled_parts = copy_bool_map(st.disabled_parts),
        part_errors = copy_str_map(st.part_errors),
        last_order_t = copy_num_map(st.last_order_t),
        last_fire_t = tonumber(st.last_fire_t) or -1e9,
        last_buy_t = tonumber(st.last_buy_t) or -1e9,
        ticks = tonumber(st.ticks) or 0,
    }
end

function M.hydrate_state(saved)
    local st = M.new_state()
    if type(saved) ~= 'table' then
        return st
    end
    st.active = saved.active == true
    st.reason = trim_str(saved.reason)
    st.stage = trim_str(saved.stage)
    st.activated_t = tonumber(saved.activated_t) or -1
    st.disabled_parts = copy_bool_map(saved.disabled_parts)
    st.part_errors = copy_str_map(saved.part_errors)
    st.last_order_t = copy_num_map(saved.last_order_t)
    st.last_fire_t = tonumber(saved.last_fire_t) or -1e9
    st.last_buy_t = tonumber(saved.last_buy_t) or -1e9
    st.ticks = tonumber(saved.ticks) or 0
    return st
end

function M.all_parts_disabled(st)
    if type(st) ~= 'table' or type(st.disabled_parts) ~= 'table' then
        return false
    end
    for i = 1, #M.PARTS do
        if not st.disabled_parts[M.PARTS[i]] then
            return false
        end
    end
    return true
end

-- Strict fair-sight filter: never targets or senses hidden enemies.
local function filter_visible_enemies(raw_enemies, vision_fn)
    local out = {}
    if type(raw_enemies) ~= 'table' or type(vision_fn) ~= 'function' then
        return out
    end
    for i = 1, #raw_enemies do
        local e = raw_enemies[i]
        if type(e) == 'table' and e.x ~= nil and e.y ~= nil then
            local ok, vis = pcall(vision_fn, e.x, e.y, e.id)
            if ok and vis == true then
                out[#out + 1] = e
            end
        end
    end
    return out
end

local function unit_ready_for_order(st, uid, now_s, cooldown_s, reserved)
    if uid == nil or reserved[uid] then
        return false
    end
    local prev = st.last_order_t[uid]
    return prev == nil or (now_s - prev) >= cooldown_s
end

local function pick_nearest_idle_infantry(st, companies, tx, ty, now_s, cooldown_s, reserved)
    local best, best_d = nil, 1e18
    for i = 1, #(companies or {}) do
        local c = companies[i]
        if
            type(c) == 'table'
            and c.valid ~= false
            and c.is_tank ~= true
            and c.occupied_trench_id == nil
            and unit_ready_for_order(st, c.id, now_s, cooldown_s, reserved)
        then
            local d = dist(c.x, c.y, tx, ty)
            if d < best_d then
                best, best_d = c, d
            end
        end
    end
    return best, best_d
end

local function issue_unit_order(st, api, uid, kind, tid, x, y, now_s, reserved)
    if type(api.issue_order) ~= 'function' then
        return 0
    end
    local res = api.issue_order(uid, kind, tid, x, y)
    if res == false then
        return 0
    end
    st.last_order_t[uid] = now_s
    reserved[uid] = true
    return 1
end

-- Part 1: Man open friendly trenches with idle un-trenched infantry.
local function part_man_trenches(st, _, snap, _, api, now_s, reserved)
    local trs = snap.own_trenches or {}
    local cos = snap.own_companies or {}
    local issued = 0
    for i = 1, #trs do
        local tr = trs[i]
        local slots = type(tr) == 'table' and tonumber(tr.free_slots) or 0
        if type(tr) == 'table' and not tr.is_comm and not tr.under_lethal_fire and slots > 0 then
            for _ = 1, slots do
                local c = pick_nearest_idle_infantry(st, cos, tr.x, tr.y, now_s, ORDER_COOLDOWN_S, reserved)
                if c == nil then
                    break
                end
                issued = issued
                    + issue_unit_order(st, api, c.id, 'enter_trench', tr.id, tr.x, tr.y, now_s, reserved)
            end
        end
    end
    return issued
end

local function has_friendly_near(companies, x, y, radius)
    for i = 1, #(companies or {}) do
        local c = companies[i]
        if type(c) == 'table' and c.valid ~= false and dist(c.x, c.y, x, y) <= radius then
            return true
        end
    end
    return false
end

local function rally_idle_to_fallback(st, cos, anchor, api, now_s, reserved)
    if type(anchor) ~= 'table' or anchor.x == nil or anchor.y == nil then
        return 0
    end
    local issued = 0
    for i = 1, #cos do
        local c = cos[i]
        if
            type(c) == 'table'
            and c.valid ~= false
            and c.is_tank ~= true
            and c.occupied_trench_id == nil
            and unit_ready_for_order(st, c.id, now_s, FLAG_COOLDOWN_S, reserved)
            and dist(c.x, c.y, anchor.x, anchor.y) > HQ_HOLD_RADIUS_U
        then
            issued = issued
                + issue_unit_order(
                    st,
                    api,
                    c.id,
                    'attack_move',
                    anchor.id or -9001,
                    anchor.x,
                    anchor.y,
                    now_s,
                    reserved
                )
        end
    end
    return issued
end

-- Part 2: Hold undefended friendly flags or pull defending stragglers toward HQ/fallback.
local function part_hold_flags(st, role, snap, _, api, now_s, reserved)
    local flags = snap.own_flags or {}
    local cos = snap.own_companies or {}
    local issued = 0
    for i = 1, #flags do
        local fl = flags[i]
        if type(fl) == 'table' and fl.x ~= nil and fl.y ~= nil then
            if fl.contested == true or not has_friendly_near(cos, fl.x, fl.y, FLAG_COVER_RADIUS_U) then
                local c = pick_nearest_idle_infantry(st, cos, fl.x, fl.y, now_s, FLAG_COOLDOWN_S, reserved)
                if c ~= nil then
                    issued = issued
                        + issue_unit_order(st, api, c.id, 'attack_move', fl.id, fl.x, fl.y, now_s, reserved)
                end
            end
        end
    end
    if role ~= 'attack' and #flags == 0 then
        local anchor = snap.fallback_trench or snap.own_hq
        issued = issued + rally_idle_to_fallback(st, cos, anchor, api, now_s, reserved)
    end
    return issued
end

local function is_fire_target_safe(ex, ey, companies)
    for i = 1, #(companies or {}) do
        local c = companies[i]
        if type(c) == 'table' and c.valid ~= false and dist(c.x, c.y, ex, ey) < FIRE_FF_CLEAR_U then
            return false
        end
    end
    return true
end

local function min_dist_to_flags(x, y, flags)
    local best = 1e18
    for i = 1, #(flags or {}) do
        local fl = flags[i]
        if type(fl) == 'table' and fl.x ~= nil and fl.y ~= nil then
            local d = dist(x, y, fl.x, fl.y)
            if d < best then
                best = d
            end
        end
    end
    return best
end

-- Part 3: Fire artillery at spotted visible enemies while enforcing friendly-fire clearance.
local function part_shoot_visible(st, _, snap, visible_enemies, api, now_s, _)
    if type(api.issue_fire) ~= 'function' or #visible_enemies == 0 then
        return 0
    end
    if (now_s - (st.last_fire_t or -1e9)) < FIRE_COOLDOWN_S then
        return 0
    end
    if (tonumber(snap.supply) or 0.0) < FIRE_MIN_SUPPLY then
        return 0
    end
    local best, best_d = nil, 1e18
    local ref_flags = #(snap.own_flags or {}) > 0 and snap.own_flags or snap.enemy_flags
    for i = 1, #visible_enemies do
        local e = visible_enemies[i]
        if is_fire_target_safe(e.x, e.y, snap.own_companies) then
            local d = min_dist_to_flags(e.x, e.y, ref_flags)
            if d < best_d then
                best, best_d = e, d
            end
        end
    end
    if best == nil then
        return 0
    end
    local ok_fire = api.issue_fire({
        kind = 'pin_target',
        x = best.x,
        y = best.y,
        target_id = best.id,
        reason = 'emergency_fire',
    })
    if ok_fire == false then
        return 0
    end
    st.last_fire_t = now_s
    return 1
end

local function count_live_infantry(cos)
    local n = 0
    for i = 1, #(cos or {}) do
        local c = cos[i]
        if type(c) == 'table' and c.valid ~= false and c.is_tank ~= true then
            n = n + 1
        end
    end
    return n
end

-- Part 4: Buy infantry reinforcements fairly from corps stock above Supply floor.
local function part_buy_infantry(st, _, snap, visible_enemies, api, now_s, _)
    if type(api.issue_reinforce) ~= 'function' then
        return 0
    end
    if (now_s - (st.last_buy_t or -1e9)) < BUY_COOLDOWN_S then
        return 0
    end
    local stock = tonumber(snap.corps_stock) or 0
    local supply = tonumber(snap.supply) or 0.0
    if stock <= 0 or supply < BUY_MIN_SUPPLY then
        return 0
    end
    local live_inf = count_live_infantry(snap.own_companies)
    local desired = math.min(12, math.max(6, #visible_enemies + 3))
    if live_inf >= desired then
        return 0
    end
    local ok_buy = api.issue_reinforce(1, snap.staging_trench_id)
    if ok_buy == false then
        return 0
    end
    st.last_buy_t = now_s
    return 1
end

local function pick_advance_target(role, snap, visible_enemies)
    if role == 'attack' then
        local eflags = snap.enemy_flags or {}
        if #eflags > 0 and type(eflags[1]) == 'table' then
            return eflags[1]
        end
        if #visible_enemies > 0 then
            return visible_enemies[1]
        end
        return nil
    end
    local lost = snap.lost_targets or {}
    if #lost > 0 and type(lost[1]) == 'table' then
        return lost[1]
    end
    return nil
end

-- Part 5: Keep an attack moving (or send spare reserves to contest a lost flag on defence).
local function part_advance_attack(st, role, snap, visible_enemies, api, now_s, reserved)
    local tgt = pick_advance_target(role, snap, visible_enemies)
    if tgt == nil or tgt.x == nil or tgt.y == nil then
        return 0
    end
    local limit = role == 'attack' and 4 or 2
    local cos = snap.own_companies or {}
    local issued = 0
    for i = 1, #cos do
        if issued >= limit then
            break
        end
        local c = cos[i]
        if
            type(c) == 'table'
            and c.valid ~= false
            and (role == 'attack' or c.occupied_trench_id == nil)
            and unit_ready_for_order(st, c.id, now_s, ATTACK_COOLDOWN_S, reserved)
        then
            issued = issued
                + issue_unit_order(st, api, c.id, 'attack_move', tgt.id, tgt.x, tgt.y, now_s, reserved)
        end
    end
    return issued
end

local PART_FUNCS = {
    man_trenches = part_man_trenches,
    hold_flags = part_hold_flags,
    shoot_visible = part_shoot_visible,
    buy_infantry = part_buy_infantry,
    advance_attack = part_advance_attack,
}

local function log_msg(api, msg)
    if type(api) == 'table' and type(api.log) == 'function' then
        pcall(api.log, msg)
    end
end

local function prune_dead_cooldowns(st, companies)
    local alive = {}
    for i = 1, #(companies or {}) do
        local c = companies[i]
        if type(c) == 'table' and c.id ~= nil and c.valid ~= false then
            alive[c.id] = true
        end
    end
    for uid in pairs(st.last_order_t) do
        if not alive[uid] then
            st.last_order_t[uid] = nil
        end
    end
end

local function has_idle_work_remaining(st, snap, reserved, now_s)
    local cos = snap.own_companies or {}
    local trs = snap.own_trenches or {}
    local open_tr = false
    for i = 1, #trs do
        if type(trs[i]) == 'table' and not trs[i].is_comm and (tonumber(trs[i].free_slots) or 0) > 0 then
            open_tr = true
            break
        end
    end
    if not open_tr then
        return false
    end
    for i = 1, #cos do
        local c = cos[i]
        if
            type(c) == 'table'
            and c.valid ~= false
            and c.is_tank ~= true
            and c.occupied_trench_id == nil
            and unit_ready_for_order(st, c.id, now_s, ORDER_COOLDOWN_S, reserved)
        then
            return true
        end
    end
    return false
end

local function run_one_part(st, name, role, snap, visible_enemies, api, t, reserved, part_overrides)
    if st.disabled_parts[name] then
        return 0, 0
    end
    local fn = (type(part_overrides) == 'table' and type(part_overrides[name]) == 'function')
            and part_overrides[name]
        or PART_FUNCS[name]
    local ok, res = pcall(fn, st, role, snap, visible_enemies, api, t, reserved)
    if ok then
        return 1, tonumber(res) or 0
    end
    st.disabled_parts[name] = true
    st.part_errors[name] = trim_str(res)
    log_msg(api, 'emergency_part_off part=' .. name .. ' err=' .. st.part_errors[name])
    return 0, 0
end

-- Execute one tick of Emergency Mode. Each of the 5 parts is isolated inside pcall:
-- if one part fails, ONLY that part disables itself and the remaining parts continue.
function M.step(st, role, snap, api, now_s, part_overrides)
    st = type(st) == 'table' and st or M.new_state()
    snap = type(snap) == 'table' and snap or {}
    api = type(api) == 'table' and api or {}
    local t = tonumber(now_s) or 0.0
    st.ticks = (st.ticks or 0) + 1
    prune_dead_cooldowns(st, snap.own_companies)

    local visible_enemies = filter_visible_enemies(snap.raw_enemies, api.vision_fn)
    local reserved = {}
    local issued, active_parts = 0, 0

    for i = 1, #M.PARTS do
        local act_n, ord_n =
            run_one_part(st, M.PARTS[i], role, snap, visible_enemies, api, t, reserved, part_overrides)
        active_parts = active_parts + act_n
        issued = issued + ord_n
    end

    local all_dead = M.all_parts_disabled(st)
    return {
        action = all_dead and 'EMERGENCY_EXHAUSTED' or 'EMERGENCY_ACTIVE',
        issued = issued,
        issued_valid_order = issued > 0,
        has_idle_or_threat = issued == 0 and has_idle_work_remaining(st, snap, reserved, t),
        active_parts = active_parts,
        all_parts_disabled = all_dead,
        visible_enemy_count = #visible_enemies,
    }
end

return M
