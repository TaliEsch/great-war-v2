-- Tactical yield-ground defence adapter: live reserve/supply/threat queries, prepared rear
-- trench finder, comm-trench withdrawal, yielded-trench filtering, defensive artillery
-- killbox (fail-closed), zero defensive bombers, and reserve-gated counterattack.
local M = {}

local LIGHT_SUPPRESSION = 'UNIVERSAL_LIGHT_ARTILLERY_SUPPRESSION_BARRAGE_ABILITY_ITEM'
local HEAVY_AREA = 'UNIVERSAL_ARTILLERY_AREA_BARRAGE_ABILITY_ITEM'
-- Assault detection radii around any owned forward trench, aligned to real stock
-- TGWAI.lua combat scale (Distance_ArtillerySpotting=3500, Distance_Combat=4500) so
-- wire-breach tank assaults (~3000-3500 units) register while south-bank staging (~5800) does not.
local TANK_THREAT_RADIUS_SQ = 4200 * 4200
local CONTEST_RADIUS_SQ = 3600 * 3600
-- Max distance from the contested sector to shift defensive fire onto an assaulting visible enemy.
local ARTY_ENEMY_RADIUS_SQ = 4500 * 4500
-- Max distance from any owned firing trench to count OwnedForces combat HP attrition.
local DEF_SECTOR_LOSS_RADIUS_SQ = 5000 * 5000
-- Minimum standoff from occupied friendly trenches/companies so defensive shells never hit own troops.
local ARTY_FF_CLEARANCE_SQ = 350 * 350
-- Minimum step toward HQ along the front-to-rear depth axis separating a rear line from
-- staggered front trenches (handles off-center corner HQs like French Woods).
local REAR_AXIS_DEPTH_STEP = 600
-- Minimum lateral span needed for a multi-sector trench list to identify the front line axis.
local FRONT_SPAN_MIN = 1500

local function dist_sq(ax, ay, bx, by)
    local dx = ax - bx
    local dy = ay - by
    return dx * dx + dy * dy
end

local function safe_pos(game, obj)
    if not obj or game.Is_Object_Valid(obj) ~= true then
        return nil, nil
    end
    local x = game.Get_Object_X(obj)
    local y = game.Get_Object_Y(obj)
    if type(x) ~= 'number' or type(y) ~= 'number' then
        return nil, nil
    end
    return x, y
end

---Return true when an air mission name is a bomber or harassment sortie banned on defence.
---@param mission string?
---@return boolean
function M.is_bomber_mission(mission)
    if type(mission) ~= 'string' then
        return false
    end
    local upper = string.upper(mission)
    return string.find(upper, 'BOMBER', 1, true) ~= nil
        or string.find(upper, 'BOMBING', 1, true) ~= nil
        or string.find(upper, 'HARASSMENT', 1, true) ~= nil
end

---Read live AI infantry company reserve count from the engine attribute (fallback: DefensiveCompanies:Count).
---@param game table
---@param data table?
---@return integer
function M.read_reserves(game, data)
    if type(data) ~= 'table' or data.AIPlayer == nil then
        return 0
    end
    if type(game.Get_Object_Attribute_Value) == 'function' then
        local ok, value = pcall(game.Get_Object_Attribute_Value, data.AIPlayer, 'InfantryCompanyCount')
        if ok and type(value) == 'number' and value > 0 then
            return math.floor(value)
        end
    end
    local dc = type(data.Assets) == 'table' and data.Assets.DefensiveCompanies
    if type(dc) == 'table' and type(dc.Count) == 'function' then
        local ok_c, count = pcall(dc.Count, dc)
        if ok_c and type(count) == 'number' and count > 0 then
            return math.floor(count)
        end
    end
    return 0
end

---Read live AI Supply balance.
---@param game table
---@param data table?
---@return number
function M.read_supply(game, data)
    if type(data) ~= 'table' or data.AIPlayer == nil or type(game.Get_Player_Currency) ~= 'function' then
        return 0
    end
    local ok, value = pcall(game.Get_Player_Currency, data.AIPlayer)
    if ok and type(value) == 'number' then
        return value
    end
    return 0
end

local function extract_company_refs(container)
    local out = {}
    if type(container) ~= 'table' then
        return out
    end
    if type(container.GetObjects) == 'function' then
        local ok, objs = pcall(container.GetObjects, container)
        if ok and type(objs) == 'table' then
            for _, ref in pairs(objs) do
                out[#out + 1] = ref
            end
            return out
        end
    end
    if type(container.GetList) == 'function' then
        local ok, items = pcall(container.GetList, container)
        if ok and type(items) == 'table' then
            for _, entry in pairs(items) do
                local ref = type(entry) == 'table' and entry.gameReference or entry
                if ref ~= nil then
                    out[#out + 1] = ref
                end
            end
        end
    end
    return out
end

local function is_tank_object(game, data, ref)
    local name = game.Get_Object_Type_Name(ref)
    local kind = type(data.ObjectsToTrack) == 'table' and name ~= nil and data.ObjectsToTrack[name] or nil
    if kind ~= nil then
        return kind == 'TANK' or kind == 'TANK_LIGHT'
    end
    return type(name) == 'string' and string.find(string.upper(name), 'TANK', 1, true) ~= nil
end

local function has_lost_control_point(game, data)
    if type(data.MyControlPoints) ~= 'table' or data.HumanPlayer == nil then
        return false
    end
    for _, cp in pairs(data.MyControlPoints) do
        if cp and game.Is_Object_Valid(cp) == true and game.Get_Object_Owner_Player(cp) == data.HumanPlayer then
            return true
        end
    end
    return false
end

local function resolve_target_pos(game, target_obj, fallback_x, fallback_y)
    local tx, ty = safe_pos(game, target_obj)
    if tx ~= nil and ty ~= nil then
        return tx, ty
    end
    if type(fallback_x) == 'number' and type(fallback_y) == 'number' then
        return fallback_x, fallback_y
    end
    return nil, nil
end

---Resolve coordinates from a live object or fallback numbers.
---@param game table
---@param target_obj any
---@param fallback_x number?
---@param fallback_y number?
---@return number?, number?
function M.target_pos(game, target_obj, fallback_x, fallback_y)
    return resolve_target_pos(game, target_obj, fallback_x, fallback_y)
end

---Resolve a yielded forward trench object (even if enemy-captured) and its coordinates.
---@param game table
---@param yielded_id integer?
---@param saved_x number?
---@param saved_y number?
---@return any, number?, number?
function M.resolve_yielded_target(game, yielded_id, saved_x, saved_y)
    local obj = nil
    if type(yielded_id) == 'number' and type(game.Get_Object_By_ID) == 'function' then
        local ok, found = pcall(game.Get_Object_By_ID, yielded_id)
        if ok and found and game.Is_Object_Valid(found) == true then
            obj = found
        end
    end
    local tx, ty = resolve_target_pos(game, obj, saved_x, saved_y)
    return obj, tx, ty
end

local function is_visible_enemy(game, server, data, ref)
    -- Stock Is_Object_In_State(..., 'IsInBrush') may return nil when not in brush; require explicit true.
    if
        not ref
        or game.Is_Object_Valid(ref) ~= true
        or game.Get_Object_Owner_Player(ref) == data.AIPlayer
        or (data.HumanPlayer ~= nil and game.Get_Object_Owner_Player(ref) ~= data.HumanPlayer)
        or game.Is_Object_In_State(ref, 'IsInBrush') == true
    then
        return nil, nil
    end
    local ex, ey = safe_pos(game, ref)
    if ex == nil or ey == nil then
        return nil, nil
    end
    local ok_see, can_see = pcall(server.Can_See_Position, data.AIPlayer, ex, ey)
    if not ok_see or can_see ~= true then
        return nil, nil
    end
    return ex, ey
end

local function append_visible_enemy(ctx, ref, seen, out)
    local game = ctx.game
    if not ref or game.Is_Object_Valid(ref) ~= true then
        return
    end
    local id = type(game.Get_Object_ID) == 'function' and game.Get_Object_ID(ref) or ref
    if id == nil or seen[id] then
        return
    end
    local ex, ey = is_visible_enemy(game, ctx.server, ctx.data, ref)
    if ex ~= nil and ey ~= nil then
        seen[id] = true
        out[#out + 1] = { x = ex, y = ey, tank = is_tank_object(game, ctx.data, ref) }
    end
end

local function collect_visible_enemies(ctx)
    local out = {}
    local seen = {}
    local data = ctx.data
    if
        type(data) ~= 'table'
        or data.AIPlayer == nil
        or type(ctx.server) ~= 'table'
        or type(ctx.server.Can_See_Position) ~= 'function'
    then
        return out
    end
    local spotted_map = type(data.SpottedEnemyCompanies) == 'table' and data.SpottedEnemyCompanies or nil
    if spotted_map then
        for ref, spotted in pairs(spotted_map) do
            if spotted == true then
                append_visible_enemy(ctx, ref, seen, out)
            end
        end
    end
    local enemy_refs = extract_company_refs(data.EnemyForces)
    for i = 1, #enemy_refs do
        local ref = enemy_refs[i]
        if not spotted_map or spotted_map[ref] ~= false then
            append_visible_enemy(ctx, ref, seen, out)
        end
    end
    return out
end

---Observe Fog-of-War honest visible enemy tank threat, forward contest, and visible enemy count.
---@param ctx table
---@param target_obj any
---@param fallback_x number?
---@param fallback_y number?
---@return boolean, boolean, integer
function M.observe_threat(ctx, target_obj, fallback_x, fallback_y)
    local game, data = ctx.game, ctx.data
    if type(data) ~= 'table' then
        return false, false, 0
    end
    local contested = has_lost_control_point(game, data)
    local fx, fy = resolve_target_pos(game, target_obj, fallback_x, fallback_y)
    if fx == nil or fy == nil then
        return false, contested, 0
    end
    local tank_threat = false
    local enemies = collect_visible_enemies(ctx)
    for i = 1, #enemies do
        local e = enemies[i]
        local d2 = dist_sq(e.x, e.y, fx, fy)
        if d2 <= CONTEST_RADIUS_SQ then
            contested = true
        end
        if d2 <= TANK_THREAT_RADIUS_SQ and e.tank then
            tank_threat = true
        end
    end
    return tank_threat, contested, #enemies
end

local function is_firing_trench(game, data, ref)
    if not ref or game.Is_Object_Valid(ref) ~= true then
        return false
    end
    if data.AIPlayer ~= nil and game.Get_Object_Owner_Player(ref) ~= data.AIPlayer then
        return false
    end
    local name = game.Get_Object_Type_Name(ref)
    return type(data.ObjectsToTrack) ~= 'table' or data.ObjectsToTrack[name] == 'TRENCH'
end

local function collect_owned_trenches(game, data, hqx, hqy, hq_id)
    local list = {}
    local fwd = nil
    for _, ref in pairs(data.Assets.DefensiveTrenches) do
        local id = is_firing_trench(game, data, ref) and game.Get_Object_ID(ref) or nil
        local x, y = nil, nil
        if id ~= nil and id ~= hq_id then
            x, y = safe_pos(game, ref)
        end
        if x ~= nil and y ~= nil then
            local item = { ref = ref, id = id, x = x, y = y, d = dist_sq(x, y, hqx, hqy) }
            list[#list + 1] = item
            if fwd == nil or item.d > fwd.d then
                fwd = item
            end
        end
    end
    return list, fwd
end

---Return `(has_front_axis, depth_is_x)` from the trench bounding box and HQ offset.
---Multi-sector front lines run along the widest lateral span, so depth is perpendicular
---unless all trenches lie on a single 1D depth ray collinear with HQ.
local function front_depth_axis(list, hqx, hqy)
    if #list < 3 or type(hqx) ~= 'number' or type(hqy) ~= 'number' then
        return false, false
    end
    local min_x, max_x = math.huge, -math.huge
    local min_y, max_y = math.huge, -math.huge
    local sum_x, sum_y = 0, 0
    for i = 1, #list do
        local p = list[i]
        sum_x = sum_x + p.x
        sum_y = sum_y + p.y
        min_x = math.min(min_x, p.x)
        max_x = math.max(max_x, p.x)
        min_y = math.min(min_y, p.y)
        max_y = math.max(max_y, p.y)
    end
    local span_x = max_x - min_x
    local span_y = max_y - min_y
    if math.max(span_x, span_y) < FRONT_SPAN_MIN then
        return false, false
    end
    local depth_is_x = span_y > span_x
    local narrow_span = depth_is_x and span_x or span_y
    local perp_hq = depth_is_x and math.abs(sum_x / #list - hqx) or math.abs(sum_y / #list - hqy)
    if narrow_span < REAR_AXIS_DEPTH_STEP and perp_hq < REAR_AXIS_DEPTH_STEP then
        return false, false
    end
    return true, depth_is_x
end

local function is_behind_on_axis(item, fwd, hqx, hqy, use_x)
    if type(hqx) ~= 'number' or type(hqy) ~= 'number' then
        return false
    end
    if use_x then
        return math.abs(item.x - hqx) <= math.abs(fwd.x - hqx) - REAR_AXIS_DEPTH_STEP
    end
    return math.abs(item.y - hqy) <= math.abs(fwd.y - hqy) - REAR_AXIS_DEPTH_STEP
end

local function nearest_matching_rear(list, fwd, pred)
    local rear, rear_gap = nil, math.huge
    for i = 1, #list do
        local item = list[i]
        if item.id ~= fwd.id and pred(item) then
            local gap = dist_sq(item.x, item.y, fwd.x, fwd.y)
            if gap < rear_gap then
                rear, rear_gap = item.ref, gap
            end
        end
    end
    return rear
end

local function pick_rear_trench(list, fwd, hqx, hqy)
    local has_front, use_x = front_depth_axis(list, hqx, hqy)
    if has_front then
        return nearest_matching_rear(list, fwd, function(item)
            return is_behind_on_axis(item, fwd, hqx, hqy, use_x)
        end)
    end
    return nearest_matching_rear(list, fwd, function(item)
        return item.d < fwd.d * 0.85
    end)
end

local function trench_threat_rank(item, enemies)
    local best_prio, best_d = 3, math.huge
    for i = 1, #enemies do
        local e = enemies[i]
        local d2 = dist_sq(e.x, e.y, item.x, item.y)
        local prio = 3
        if e.tank and d2 <= TANK_THREAT_RADIUS_SQ then
            prio = 1
        elseif d2 <= CONTEST_RADIUS_SQ then
            prio = 2
        end
        if prio < best_prio or (prio == best_prio and d2 < best_d) then
            best_prio, best_d = prio, d2
        end
    end
    return best_prio, best_d
end

local function pick_threatened_trench(list, enemies)
    local chosen, best_prio, best_d = nil, 3, math.huge
    for i = 1, #list do
        local item = list[i]
        local prio, d2 = trench_threat_rank(item, enemies)
        if prio < best_prio or (prio == best_prio and prio < 3 and d2 < best_d) then
            chosen, best_prio, best_d = item, prio, d2
        end
    end
    return chosen
end

local function load_owned_trenches(game, data)
    if
        type(data) ~= 'table'
        or type(data.Assets) ~= 'table'
        or type(data.Assets.DefensiveTrenches) ~= 'table'
    then
        return nil, nil
    end
    local hqx, hqy = safe_pos(game, data.MyHQTrench)
    if hqx == nil or hqy == nil then
        return nil, nil
    end
    local list, fwd = collect_owned_trenches(game, data, hqx, hqy, game.Get_Object_ID(data.MyHQTrench))
    return list, fwd, hqx, hqy
end

---Scan all owned firing trenches for Fog-of-War visible assault pressure and return that trench + its local rear.
---@param ctx table
---@return any, any
function M.find_threatened_forward_and_rear(ctx)
    local list, default_fwd, hqx, hqy = load_owned_trenches(ctx.game, ctx.data)
    if default_fwd == nil then
        return nil, nil
    end
    local threatened = pick_threatened_trench(list, collect_visible_enemies(ctx))
    local chosen = threatened or default_fwd
    return chosen.ref, pick_rear_trench(list, chosen, hqx, hqy)
end

---Find the local staging rear trench behind a yielded sector `(tx, ty)`, excluding `excluded_id`.
---@param game table
---@param data table?
---@param excluded_id integer?
---@param tx number?
---@param ty number?
---@return any
function M.find_staging_rear(game, data, excluded_id, tx, ty)
    local list, _, hqx, hqy = load_owned_trenches(game, data)
    if list == nil then
        return nil
    end
    if tx ~= nil and ty ~= nil then
        local yielded = { id = excluded_id, x = tx, y = ty, d = dist_sq(tx, ty, hqx, hqy) }
        local local_rear = pick_rear_trench(list, yielded, hqx, hqy)
        if local_rear ~= nil then
            return local_rear
        end
    end
    local best, best_score = nil, tx ~= nil and ty ~= nil and math.huge or -1
    for i = 1, #list do
        local item = list[i]
        if item.id ~= excluded_id then
            if tx ~= nil and ty ~= nil then
                local gap = dist_sq(item.x, item.y, tx, ty)
                if gap < best_score then
                    best, best_score = item.ref, gap
                end
            elseif item.d > best_score then
                best, best_score = item.ref, item.d
            end
        end
    end
    return best
end

---Filter a yielded trench out of a defensive trench allocation list.
---@param trenches table?
---@param game table
---@param yielded_id integer?
---@return table?
function M.filter_yielded_trenches(trenches, game, yielded_id)
    if type(trenches) ~= 'table' or yielded_id == nil then
        return trenches
    end
    local out = {}
    for _, ref in pairs(trenches) do
        if ref and game.Is_Object_Valid(ref) == true and game.Get_Object_ID(ref) ~= yielded_id then
            out[#out + 1] = ref
        end
    end
    return out
end

---Mark or unmark a trench as dangerous in stock TrenchManager to block re-feeding.
---@param dm table?
---@param trench any
---@param dangerous integer
function M.mark_trench_dangerous(dm, trench, dangerous)
    local tm = type(dm) == 'table' and dm.TrenchManager or nil
    if type(tm) == 'table' and type(tm.SetTrenchDangerous) == 'function' and trench ~= nil then
        pcall(tm.SetTrenchDangerous, tm, trench, dangerous)
    end
end

local function collect_occupants(game, data, trench)
    local out = {}
    if not trench or type(game.Create_ObjectSet) ~= 'function' then
        return out
    end
    local ai_player = type(data) == 'table' and data.AIPlayer or nil
    local set = game.Create_ObjectSet()
    game.Get_Companies_Occupying_Trench(trench, set)
    for company in game.ObjectSet_Values(set) do
        if
            company
            and game.Is_Object_Valid(company) == true
            and (ai_player == nil or game.Get_Object_Owner_Player(company) == ai_player)
        then
            out[#out + 1] = company
        end
    end
    return out
end

local function append_ai_companies(game, ai_player, container, out, seen, limit)
    local refs = extract_company_refs(container)
    for i = 1, #refs do
        if #out >= limit then
            break
        end
        local ref = refs[i]
        if
            ref
            and game.Is_Object_Valid(ref) == true
            and (ai_player == nil or game.Get_Object_Owner_Player(ref) == ai_player)
        then
            local id = type(game.Get_Object_ID) == 'function' and game.Get_Object_ID(ref) or nil
            local key = id ~= nil and id or ref
            if not seen[key] then
                seen[key] = true
                out[#out + 1] = ref
            end
        end
    end
end

local function gather_ai_companies(game, data, limit, include_owned)
    local out = {}
    local seen = {}
    local ai_player = type(data) == 'table' and data.AIPlayer or nil
    local dc = type(data) == 'table' and data.Assets and data.Assets.DefensiveCompanies
    append_ai_companies(game, ai_player, dc, out, seen, limit)
    if include_owned then
        local owned = type(data) == 'table' and data.OwnedForces or nil
        append_ai_companies(game, ai_player, owned, out, seen, limit)
    end
    return out
end

local function in_defensive_sector(game, ref, trenches)
    if type(trenches) ~= 'table' or #trenches == 0 then
        return true
    end
    local cx, cy = safe_pos(game, ref)
    if cx == nil or cy == nil then
        return true
    end
    for i = 1, #trenches do
        if dist_sq(cx, cy, trenches[i].x, trenches[i].y) <= DEF_SECTOR_LOSS_RADIUS_SQ then
            return true
        end
    end
    return false
end

local function object_id(game, ref)
    if type(game.Get_Object_ID) == 'function' then
        return game.Get_Object_ID(ref)
    end
    return nil
end

local function collect_def_ids(game, data)
    local def_only = gather_ai_companies(game, data, 64, false)
    local def_ids = {}
    for i = 1, #def_only do
        local id = object_id(game, def_only[i])
        if id ~= nil then
            def_ids[id] = true
        end
    end
    return def_ids
end

local function read_company_hp(game, ref)
    if type(game.Get_Company_Health) ~= 'function' then
        return nil
    end
    local ok_h, hp = pcall(game.Get_Company_Health, ref)
    if ok_h and type(hp) == 'number' and hp >= 0 then
        return hp
    end
    return nil
end

---Read live defensive-sector company count, aggregate HP, per-ID health map, and all valid living AI IDs.
---Includes DefensiveCompanies plus OwnedForces fighting within DEF_SECTOR_LOSS_RADIUS of owned trenches.
---@param game table
---@param data table?
---@return integer, number, table<integer, number>, table<integer, boolean>
function M.read_company_health_map(game, data)
    local def_ids = collect_def_ids(game, data)
    local all = gather_ai_companies(game, data, 64, true)
    local trenches = load_owned_trenches(game, data)
    local count, total_hp = 0, 0
    local hp_map, alive_ids = {}, {}
    for i = 1, #all do
        local ref = all[i]
        local id = object_id(game, ref)
        if type(id) == 'number' then
            alive_ids[id] = true
        end
        if (id ~= nil and def_ids[id]) or in_defensive_sector(game, ref, trenches) then
            count = count + 1
            local hp = read_company_hp(game, ref)
            if hp ~= nil then
                total_hp = total_hp + hp
                if type(id) == 'number' then
                    hp_map[id] = hp
                end
            end
        end
    end
    return count, total_hp, hp_map, alive_ids
end

local function company_hp_drop(prev_hp, cur_hp, peak_hp, still_alive)
    if type(prev_hp) ~= 'number' or prev_hp <= 0 then
        return 0
    end
    local ref_peak = (type(peak_hp) == 'number' and peak_hp >= prev_hp) and peak_hp or prev_hp
    local drop = 0
    if type(cur_hp) == 'number' then
        drop = prev_hp - cur_hp
    elseif not still_alive and prev_hp < ref_peak * 0.99 then
        drop = prev_hp
    end
    if drop > math.max(0.005, ref_peak * 0.005) then
        return (drop / math.max(ref_peak, 0.01)) * 3.0
    end
    return 0
end

---Compute scale-agnostic HP attrition normalized by each company's peak observed HP.
---Counts lethal vanish ONLY for dead/invalid companies already wounded (<99% peak),
---never healthy transfers or living wounded companies stepping outside the sector radius.
---@param prev_map table<integer, number>?
---@param cur_map table<integer, number>?
---@param peak_map table<integer, number>?
---@param alive_ids table<integer, boolean>?
---@return number
function M.compute_present_hp_loss(prev_map, cur_map, peak_map, alive_ids)
    if type(prev_map) ~= 'table' or type(cur_map) ~= 'table' then
        return 0
    end
    local peaks = type(peak_map) == 'table' and peak_map or prev_map
    local alive = type(alive_ids) == 'table' and alive_ids or nil
    local delta = 0
    for id, prev_hp in pairs(prev_map) do
        local still_alive = alive ~= nil and alive[id] == true
        delta = delta + company_hp_drop(prev_hp, cur_map[id], peaks[id], still_alive)
    end
    return delta
end

---Order forward trench defenders to withdraw to the prepared rear trench via comm trench routing.
---@param ctx table
---@param fwd any
---@param rear any
---@return integer
function M.withdraw_to_rear(ctx, fwd, rear)
    if not rear or type(ctx.server.Order_Company_Garrison_Trench) ~= 'function' then
        return 0
    end
    local companies = collect_occupants(ctx.game, ctx.data, fwd)
    if #companies == 0 then
        companies = gather_ai_companies(ctx.game, ctx.data, 2, false)
    end
    local moved = 0
    for i = 1, #companies do
        local ok = pcall(ctx.server.Order_Company_Garrison_Trench, companies[i], rear)
        if ok then
            moved = moved + 1
        end
    end
    return moved
end

local function resolve_artillery_company(game, bat)
    if type(game.Get_Company_From_Object) == 'function' then
        local ok, company = pcall(game.Get_Company_From_Object, bat)
        if ok and company ~= nil and game.Is_Object_Valid(company) == true then
            return company
        end
    end
    return bat
end

local function is_heavy_obj(game, data, obj)
    local name = obj and game.Get_Object_Type_Name(obj) or nil
    local kind = type(data) == 'table'
            and type(data.ObjectsToTrack) == 'table'
            and name ~= nil
            and data.ObjectsToTrack[name]
        or nil
    return kind == 'ARTILLERY_HEAVY' or kind == 'TRENCH_ARTILLERY_HEAVY'
end

local function is_heavy_battery(game, data, firing, base)
    if is_heavy_obj(game, data, firing) or is_heavy_obj(game, data, base) then
        return true
    end
    local heavies = type(data) == 'table' and type(data.Assets) == 'table' and data.Assets.ARTILLERY_HEAVY
    if type(heavies) == 'table' then
        for _, item in pairs(heavies) do
            if item == base or item == firing then
                return true
            end
        end
    end
    return false
end

local function is_battery_ready(game, firing)
    if not firing or game.Is_Object_Valid(firing) ~= true then
        return false
    end
    return game.Is_Object_In_State(firing, 'BarrageInProgress') ~= true
        and game.Is_Object_In_State(firing, 'CombatAbilityInUse') ~= true
end

---Find a ready artillery company not currently executing a barrage.
---@param game table
---@param data table?
---@return any, string?
function M.find_ready_artillery(game, data)
    local list = type(data) == 'table' and data.AllMyArtillery
    if type(list) ~= 'table' then
        return nil, nil
    end
    for _, base in pairs(list) do
        if base and game.Is_Object_Valid(base) == true then
            local firing = resolve_artillery_company(game, base)
            if is_battery_ready(game, firing) then
                return firing, is_heavy_battery(game, data, firing, base) and HEAVY_AREA or LIGHT_SUPPRESSION
            end
        end
    end
    return nil, nil
end

local function try_fire_battery(ctx, firing, ability, tx, ty)
    if type(ctx.server.Can_Ability_Target_Position) == 'function' then
        local ok_can, can = pcall(ctx.server.Can_Ability_Target_Position, firing, ability, tx, ty)
        if not ok_can or can ~= true then
            return false
        end
    end
    local ok, fired = pcall(ctx.server.Use_Ability_Item_With_Target_Position, firing, ability, tx, ty)
    return ok and fired == true
end

local function near_friendly_troops(ctx, x, y, occupied, tx, ty)
    if occupied and dist_sq(x, y, tx, ty) < ARTY_FF_CLEARANCE_SQ then
        return true
    end
    local friendlies = gather_ai_companies(ctx.game, ctx.data, 64, true)
    for i = 1, #friendlies do
        local fx, fy = safe_pos(ctx.game, friendlies[i])
        if fx ~= nil and fy ~= nil and dist_sq(x, y, fx, fy) < ARTY_FF_CLEARANCE_SQ then
            return true
        end
    end
    return false
end

local function find_nearest_visible_enemy(ctx, tx, ty, occupied)
    local enemies = collect_visible_enemies(ctx)
    local best_x, best_y, best_d = nil, nil, ARTY_ENEMY_RADIUS_SQ + 1
    for i = 1, #enemies do
        local e = enemies[i]
        if not near_friendly_troops(ctx, e.x, e.y, occupied, tx, ty) then
            local d2 = dist_sq(e.x, e.y, tx, ty)
            if d2 <= ARTY_ENEMY_RADIUS_SQ and d2 < best_d then
                best_x, best_y, best_d = e.x, e.y, d2
            end
        end
    end
    return best_x, best_y
end

local function select_arty_aim_point(ctx, target_obj, fallback_x, fallback_y)
    local tx, ty = resolve_target_pos(ctx.game, target_obj, fallback_x, fallback_y)
    if tx == nil or ty == nil then
        return nil, nil
    end
    local occupied = target_obj ~= nil and #collect_occupants(ctx.game, ctx.data, target_obj) > 0
    local ex, ey = find_nearest_visible_enemy(ctx, tx, ty, occupied)
    if ex ~= nil and ey ~= nil then
        return ex, ey
    end
    if occupied or near_friendly_troops(ctx, tx, ty, false, tx, ty) then
        return nil, nil
    end
    return tx, ty
end

---Fire defensive artillery onto assaulting enemies or a cleared yielded sector (fails closed).
---@param ctx table
---@param target_obj any
---@param fallback_x number?
---@param fallback_y number?
---@return boolean
function M.fire_defensive_artillery(ctx, target_obj, fallback_x, fallback_y)
    local list = type(ctx.data) == 'table' and ctx.data.AllMyArtillery
    if type(list) ~= 'table' then
        return false
    end
    local tx, ty = select_arty_aim_point(ctx, target_obj, fallback_x, fallback_y)
    if tx == nil or ty == nil then
        return false
    end
    for _, base in pairs(list) do
        if base and ctx.game.Is_Object_Valid(base) == true then
            local firing = resolve_artillery_company(ctx.game, base)
            if is_battery_ready(ctx.game, firing) then
                local ability = is_heavy_battery(ctx.game, ctx.data, firing, base) and HEAVY_AREA
                    or LIGHT_SUPPRESSION
                if try_fire_battery(ctx, firing, ability, tx, ty) then
                    return true
                end
            end
        end
    end
    return false
end

---Order available reserves to counterattack the yielded forward sector.
---@param ctx table
---@param target_obj any
---@param fallback_x number?
---@param fallback_y number?
---@param rear any
---@return integer
function M.launch_counterattack(ctx, target_obj, fallback_x, fallback_y, rear)
    local tx, ty = resolve_target_pos(ctx.game, target_obj, fallback_x, fallback_y)
    if tx == nil or ty == nil or type(ctx.server.Order_Company_With_Target_Position) ~= 'function' then
        return 0
    end
    local companies = collect_occupants(ctx.game, ctx.data, rear)
    if #companies == 0 then
        companies = gather_ai_companies(ctx.game, ctx.data, 2, false)
    end
    local sent = 0
    for i = 1, math.min(2, #companies) do
        local ok = pcall(ctx.server.Order_Company_With_Target_Position, companies[i], 'Attack', tx, ty)
        if ok then
            sent = sent + 1
        end
    end
    return sent
end

return M
