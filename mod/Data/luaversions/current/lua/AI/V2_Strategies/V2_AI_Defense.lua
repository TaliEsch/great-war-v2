-- Tactical yield-ground defence adapter: live reserve/supply/threat queries, prepared rear
-- trench finder, comm-trench withdrawal, yielded-trench filtering, defensive artillery
-- killbox (fail-closed), zero defensive bombers, and reserve-gated counterattack.
local M = {}

local unit_traits = nil

---Attach the shared `V2_AI_UnitTraits` module (optional; keeps standalone tests working if nil).
---@param traits table?
function M.set_unit_traits(traits)
    unit_traits = type(traits) == 'table' and traits or nil
end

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
-- Max distance from an owned defensive work (wire/spur/connector) to link it to its firing trench sector.
local DEF_WORK_SECTOR_LINK_RADIUS_SQ = 3500 * 3500
-- Stock firing trenches span 1,920 world units end-to-end (XML ConnectorPoints at X = +/-960).
local TRENCH_HALF_LEN = 960
local PI = 3.141592653589793

local DEF_WORK_PATTERNS = {
    'FIRING_TRENCH',
    'TRENCH_BASIC',
    'TRENCH_ADVANCED',
    'TRENCH_CONNECTOR',
    'COMMUNICATION_TRENCH',
    'TRENCH_SPUR_MG',
    'TRENCH_SPUR_MORTAR',
    'TRENCH_SPUR_ANTIAIR',
    'TRENCH_TRIANGLE_TEST',
    'TURRET_MG',
    'TURRET_MORTAR',
    'BARBWIRE',
    'BARBED_WIRE',
    'RAZORWIRE',
    'RAZOR_WIRE',
    'TRENCH_RESERVE_BUNKER',
}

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

local function read_extra_reserves(game, data)
    if unit_traits ~= nil and type(unit_traits.count_extra_reserves) == 'function' then
        return unit_traits.count_extra_reserves(game, data)
    end
    return 0
end

---Read live AI infantry company reserve count from the engine attribute (plus any registered
---mod reserve counters, e.g. OTT Weapons Companies; fallback: DefensiveCompanies:Count).
---@param game table
---@param data table?
---@return integer
function M.read_reserves(game, data)
    if type(data) ~= 'table' or data.AIPlayer == nil then
        return 0
    end
    local base = 0
    if type(game.Get_Object_Attribute_Value) == 'function' then
        local ok, value = pcall(game.Get_Object_Attribute_Value, data.AIPlayer, 'InfantryCompanyCount')
        if ok and type(value) == 'number' and value > 0 then
            base = math.floor(value)
        end
    end
    local total = base + read_extra_reserves(game, data)
    if total > 0 then
        return total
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

---Extract live company references from a stock Assets container (`GetObjects` or `GetList`).
---@param container table?
---@return table[]
function M.extract_company_refs(container)
    return extract_company_refs(container)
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

local function is_visible_enemy(game, server, data, ref, free_vision)
    -- Stock Is_Object_In_State(..., 'IsInBrush') may return nil when not in brush; require explicit true.
    if
        not ref
        or game.Is_Object_Valid(ref) ~= true
        or game.Get_Object_Owner_Player(ref) == data.AIPlayer
        or (data.HumanPlayer ~= nil and game.Get_Object_Owner_Player(ref) ~= data.HumanPlayer)
        or (free_vision ~= true and game.Is_Object_In_State(ref, 'IsInBrush') == true)
    then
        return nil, nil
    end
    local ex, ey = safe_pos(game, ref)
    if ex == nil or ey == nil then
        return nil, nil
    end
    if free_vision == true then
        return ex, ey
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
    local ex, ey = is_visible_enemy(game, ctx.server, ctx.data, ref, ctx.free_vision == true)
    if ex ~= nil and ey ~= nil then
        seen[id] = true
        out[#out + 1] = { x = ex, y = ey, tank = is_tank_object(game, ctx.data, ref) }
    end
end

local function collect_visible_enemies(ctx)
    local out = {}
    local seen = {}
    local data = ctx.data
    local has_can_see = type(ctx.server) == 'table' and type(ctx.server.Can_See_Position) == 'function'
    if type(data) ~= 'table' or data.AIPlayer == nil or (ctx.free_vision ~= true and not has_can_see) then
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
    local hq_id = game.Get_Object_ID(data.MyHQTrench)
    local list, fwd = collect_owned_trenches(game, data, hqx, hqy, hq_id)
    return list, fwd, hqx, hqy, hq_id
end

local function is_defensive_work_name(name)
    if type(name) ~= 'string' then
        return false
    end
    local upper = string.upper(name)
    if
        string.find(upper, 'HQ', 1, true)
        or string.find(upper, 'ARTILLERY', 1, true)
        or string.find(upper, 'FIELD_GUN', 1, true)
        or string.find(upper, 'BALLOON', 1, true)
    then
        return false
    end
    for i = 1, #DEF_WORK_PATTERNS do
        if string.find(upper, DEF_WORK_PATTERNS[i], 1, true) then
            return true
        end
    end
    return false
end

local function dist_pt_seg_sq(px, py, ax, ay, bx, by)
    local vx, vy = bx - ax, by - ay
    local len2 = vx * vx + vy * vy
    if len2 <= 1e-6 then
        return dist_sq(px, py, ax, ay)
    end
    local t = ((px - ax) * vx + (py - ay) * vy) / len2
    if t < 0 then
        t = 0
    elseif t > 1 then
        t = 1
    end
    return dist_sq(px, py, ax + t * vx, ay + t * vy)
end

local function cos_sin_deg(deg)
    -- Pure deterministic Taylor cos/sin in degrees (avoids platform-dependent libm trig).
    local a = deg % 360
    if a > 180 then
        a = a - 360
    end
    local sign_c = 1
    if a > 90 then
        a = 180 - a
        sign_c = -1
    elseif a < -90 then
        a = -180 - a
        sign_c = -1
    end
    local r = a * (PI / 180)
    local r2 = r * r
    local s = r * (1 - r2 / 6 * (1 - r2 / 20 * (1 - r2 / 42)))
    local c = sign_c * (1 - r2 / 2 * (1 - r2 / 12 * (1 - r2 / 30)))
    return c, s
end

local function trench_endpoints(game, ref, cx, cy)
    if type(game.Get_Object_Facing) == 'function' then
        local ok, deg = pcall(game.Get_Object_Facing, ref)
        if ok and type(deg) == 'number' and deg >= -360 and deg <= 360 then
            -- Firing trenches face perpendicular to their 1,920-unit span (90/270 deg = east-west).
            local c, s = cos_sin_deg(deg)
            local dx = -TRENCH_HALF_LEN * s
            local dy = TRENCH_HALF_LEN * c
            return cx - dx, cy - dy, cx + dx, cy + dy
        end
    end
    return cx, cy, cx, cy
end

local function nearest_point_dist_sq(x, y, points, sector_id)
    local best_d2, best_sec = math.huge, nil
    for i = 1, #points do
        local p = points[i]
        if sector_id == nil or p.sector_id == sector_id then
            local d2 = p.ax ~= nil and dist_pt_seg_sq(x, y, p.ax, p.ay, p.bx, p.by) or dist_sq(x, y, p.x, p.y)
            if d2 < best_d2 then
                best_d2, best_sec = d2, p.sector_id
            end
        end
    end
    return best_d2, best_sec
end

local function is_building_object(game, ref)
    if type(game.Get_Object_Classification) ~= 'function' then
        return true
    end
    local ok_c, cls = pcall(game.Get_Object_Classification, ref)
    return not ok_c or type(cls) ~= 'string' or string.upper(cls) == 'BUILDING'
end

local function try_add_defensive_work(game, ref, anchors, hq_id, points, seen)
    if
        not ref
        or game.Is_Object_Valid(ref) ~= true
        or type(game.Get_Object_ID) ~= 'function'
        or not is_building_object(game, ref)
    then
        return
    end
    local id = game.Get_Object_ID(ref)
    if id == nil or id == hq_id or seen[id] or not is_defensive_work_name(game.Get_Object_Type_Name(ref)) then
        return
    end
    local wx, wy = safe_pos(game, ref)
    if wx == nil or wy == nil then
        return
    end
    local d2, sec = nearest_point_dist_sq(wx, wy, anchors, nil)
    if sec ~= nil and d2 <= DEF_WORK_SECTOR_LINK_RADIUS_SQ then
        seen[id] = true
        points[#points + 1] = { id = id, sector_id = sec, x = wx, y = wy }
    end
end

---Iterate all objects currently owned by `ai_player` via `PGGame.Collect_Player_Objects`.
---@param game table
---@param ai_player any
---@param fn fun(ref: any)
function M.for_each_player_object(game, ai_player, fn)
    if
        ai_player == nil
        or type(fn) ~= 'function'
        or type(game.Create_ObjectSet) ~= 'function'
        or type(game.Collect_Player_Objects) ~= 'function'
        or type(game.ObjectSet_Values) ~= 'function'
    then
        return
    end
    local ok_set, set = pcall(game.Create_ObjectSet)
    if not ok_set or not set or not pcall(game.Collect_Player_Objects, set, ai_player) then
        return
    end
    for ref in game.ObjectSet_Values(set) do
        fn(ref)
    end
end

local function append_player_defensive_works(game, data, anchors, hq_id, points, seen)
    M.for_each_player_object(game, data.AIPlayer, function(ref)
        try_add_defensive_work(game, ref, anchors, hq_id, points, seen)
    end)
end

local function collect_owned_line_points(game, data, trenches, hq_id)
    local anchors, points, seen = {}, {}, {}
    if type(trenches) ~= 'table' then
        return points
    end
    for i = 1, #trenches do
        local t = trenches[i]
        local ax, ay, bx, by = trench_endpoints(game, t.ref, t.x, t.y)
        local pt = { id = t.id, sector_id = t.id, x = t.x, y = t.y, ax = ax, ay = ay, bx = bx, by = by }
        seen[t.id] = true
        anchors[#anchors + 1] = pt
        points[#points + 1] = pt
    end
    append_player_defensive_works(game, data, anchors, hq_id, points, seen)
    return points
end

local function enemy_sector_dist_sq(ex, ey, fx, fy, line_points, target_id)
    local d2 = dist_sq(ex, ey, fx, fy)
    if #line_points > 0 and target_id ~= nil then
        local seg_d2 = nearest_point_dist_sq(ex, ey, line_points, target_id)
        if seg_d2 < d2 then
            return seg_d2
        end
    end
    return d2
end

---Load all owned defensive line points (firing-trench segments + linked spurs/wire/connectors) once per tick.
---@param game table
---@param data table?
---@return table
function M.load_line_points(game, data)
    local trenches, _, _, _, hq_id = load_owned_trenches(game, data)
    return trenches ~= nil and collect_owned_line_points(game, data, trenches, hq_id) or {}
end

local function load_sector_line_points(ctx, target_obj)
    local game = ctx.game
    local target_id = (target_obj ~= nil and type(game.Get_Object_ID) == 'function')
            and game.Get_Object_ID(target_obj)
        or nil
    if target_id == nil then
        return nil, {}
    end
    if type(ctx.line_points) == 'table' then
        return target_id, ctx.line_points
    end
    local line_points = M.load_line_points(game, ctx.data)
    ctx.line_points = line_points
    return target_id, line_points
end

---Observe Fog-of-War honest visible enemy tank threat, forward contest, and visible enemy count.
---Measures enemy distance against the nearest owned defensive work/segment on the sector line.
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
    local target_id, line_points = load_sector_line_points(ctx, target_obj)
    local tank_threat = false
    local enemies = collect_visible_enemies(ctx)
    for i = 1, #enemies do
        local e = enemies[i]
        local d2 = enemy_sector_dist_sq(e.x, e.y, fx, fy, line_points, target_id)
        if d2 <= CONTEST_RADIUS_SQ then
            contested = true
        end
        if d2 <= TANK_THREAT_RADIUS_SQ and e.tank then
            tank_threat = true
        end
    end
    return tank_threat, contested, #enemies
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

local function trench_threat_rank(item, enemies, line_points, bleeding_sectors)
    local best_prio, best_d = 3, math.huge
    for i = 1, #enemies do
        local e = enemies[i]
        local d2 = dist_sq(e.x, e.y, item.x, item.y)
        if #line_points > 0 then
            local seg_d2 = nearest_point_dist_sq(e.x, e.y, line_points, item.id)
            if seg_d2 < d2 then
                d2 = seg_d2
            end
        end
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
    if best_prio == 3 and type(bleeding_sectors) == 'table' and (bleeding_sectors[item.id] or 0) > 0 then
        best_prio = 2
    end
    return best_prio, best_d
end

local function pick_threatened_trench(list, enemies, line_points, bleeding_sectors)
    local chosen, best_prio, best_d = nil, 3, math.huge
    for i = 1, #list do
        local item = list[i]
        local prio, d2 = trench_threat_rank(item, enemies, line_points, bleeding_sectors)
        if prio < best_prio or (prio == best_prio and prio < 3 and d2 < best_d) then
            chosen, best_prio, best_d = item, prio, d2
        end
    end
    return chosen
end

---Scan all owned firing trenches for Fog-of-War visible assault pressure (measured from nearest
---owned defensive work on each sector) or active sector losses, returning that trench + local rear.
---@param ctx table
---@param bleeding_sectors table<integer, number>?
---@return any, any
function M.find_threatened_forward_and_rear(ctx, bleeding_sectors)
    local list, default_fwd, hqx, hqy, hq_id = load_owned_trenches(ctx.game, ctx.data)
    if default_fwd == nil then
        return nil, nil
    end
    local line_points = type(ctx.line_points) == 'table' and ctx.line_points
        or collect_owned_line_points(ctx.game, ctx.data, list, hq_id)
    ctx.line_points = line_points
    local threatened = pick_threatened_trench(list, collect_visible_enemies(ctx), line_points, bleeding_sectors)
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

local function push_ai_company(game, ai_player, ref, out, seen)
    if
        not ref
        or game.Is_Object_Valid(ref) ~= true
        or (ai_player ~= nil and game.Get_Object_Owner_Player(ref) ~= ai_player)
    then
        return
    end
    local id = type(game.Get_Object_ID) == 'function' and game.Get_Object_ID(ref) or nil
    local key = id ~= nil and id or ref
    if not seen[key] then
        seen[key] = true
        out[#out + 1] = ref
    end
end

local function append_ai_companies(game, ai_player, container, out, seen, limit)
    local refs = extract_company_refs(container)
    for i = 1, #refs do
        if #out >= limit then
            break
        end
        push_ai_company(game, ai_player, refs[i], out, seen)
    end
end

local function append_engine_ai_companies(game, ai_player, out, seen, limit)
    if
        ai_player == nil
        or #out >= limit
        or type(game.Create_ObjectSet) ~= 'function'
        or type(game.Collect_Objects_By_Classification) ~= 'function'
        or type(game.ObjectSet_Values) ~= 'function'
    then
        return
    end
    local ok_set, set = pcall(game.Create_ObjectSet)
    if not ok_set or not set or not pcall(game.Collect_Objects_By_Classification, set, 'Company') then
        return
    end
    for ref in game.ObjectSet_Values(set) do
        if #out >= limit then
            break
        end
        push_ai_company(game, ai_player, ref, out, seen)
    end
end

local function gather_ai_companies(game, data, limit, include_all)
    local out = {}
    local seen = {}
    local ai_player = type(data) == 'table' and data.AIPlayer or nil
    local assets = type(data) == 'table' and type(data.Assets) == 'table' and data.Assets or nil
    append_ai_companies(game, ai_player, assets and assets.DefensiveCompanies, out, seen, limit)
    if include_all then
        append_engine_ai_companies(game, ai_player, out, seen, limit)
        append_ai_companies(game, ai_player, assets and assets.OffensiveCompanies, out, seen, limit)
        append_ai_companies(
            game,
            ai_player,
            type(data) == 'table' and data.OwnedForces or nil,
            out,
            seen,
            limit
        )
    end
    return out
end

local function assign_company_sector(game, ref, line_points, is_def)
    if type(line_points) ~= 'table' or #line_points == 0 then
        return 0
    end
    local cx, cy = safe_pos(game, ref)
    if cx == nil or cy == nil then
        return is_def and 0 or false
    end
    local d2, sec = nearest_point_dist_sq(cx, cy, line_points, nil)
    if d2 <= DEF_SECTOR_LOSS_RADIUS_SQ and sec ~= nil then
        return sec
    end
    if is_def then
        return sec or 0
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

local TRACKED_ROLES = {
    TANK = 'tank',
    TANK_LIGHT = 'tank',
    ARTILLERY = 'artillery',
    ARTILLERY_HEAVY = 'artillery',
    ARTILLERY_LIGHT = 'artillery',
    TRENCH_ARTILLERY_HEAVY = 'artillery',
    INFANTRY = 'infantry',
    INFANTRY_STORMTROOPER = 'infantry',
}

local function match_any_substr(haystack, needles)
    for i = 1, #needles do
        if string.find(haystack, needles[i], 1, true) ~= nil then
            return true
        end
    end
    return false
end

local function fallback_role_from_name(upper)
    if
        match_any_substr(upper, { 'AIRCRAFT', 'BALLOON', 'BOMBER', 'FIGHTER', 'RECON', 'SUPPLY', 'SUPPORT' })
    then
        return 'support', true
    end
    if match_any_substr(upper, { 'ANTITANK', 'ANTI_TANK' }) then
        return 'infantry', true
    end
    if match_any_substr(upper, { 'TANK', 'ARMOR', 'VEHICLE' }) then
        return 'tank', true
    end
    if match_any_substr(upper, { 'ARTY', 'ARTILLERY', 'HOWITZER', 'MORTAR', 'SIEGE' }) then
        return 'artillery', true
    end
    if match_any_substr(upper, { 'INF', 'FLAME', 'STORM', 'RAIDER', 'PIONEER' }) then
        return 'infantry', true
    end
    return 'infantry', false
end

---Assign a company role (`infantry`/`tank`/`artillery`/`support`) from engine category/name without
---relying on a closed stock name list; unknown mod/DLC types default to `infantry` with `known=false`.
---@param game table
---@param data table?
---@param ref any
---@return 'infantry'|'tank'|'artillery'|'support', boolean
function M.classify_company_role(game, data, ref, cache)
    if unit_traits ~= nil and type(unit_traits.classify_role) == 'function' then
        return unit_traits.classify_role(game, data, ref, cache)
    end
    local name = ref and type(game.Get_Object_Type_Name) == 'function' and game.Get_Object_Type_Name(ref) or nil
    if type(name) == 'string' then
        local tracked = type(data) == 'table'
                and type(data.ObjectsToTrack) == 'table'
                and data.ObjectsToTrack[name]
            or nil
        if tracked ~= nil and TRACKED_ROLES[tracked] ~= nil then
            return TRACKED_ROLES[tracked], true
        end
        return fallback_role_from_name(string.upper(name))
    end
    return 'infantry', true
end

---Watch ALL living ground AI companies on the battlefield (excluding transient support/air sorties),
---assigning each to its nearest owned trench sector (or `false` when far from every owned line).
---@param game table
---@param data table?
---@param cached_line_points table?
---@return integer, number, table, table, table, boolean, table
function M.read_company_health_map(game, data, cached_line_points)
    local def_ids = collect_def_ids(game, data)
    local all = gather_ai_companies(game, data, 128, true)
    local line_points = type(cached_line_points) == 'table' and cached_line_points
        or M.load_line_points(game, data)
    local count, total_hp, unknown_role = 0, 0, false
    local hp_map, alive_ids, sector_map = {}, {}, {}
    for i = 1, #all do
        local ref = all[i]
        local role, role_known = M.classify_company_role(game, data, ref)
        if not role_known then
            unknown_role = true
        end
        if role ~= 'support' then
            local id = object_id(game, ref)
            local is_def = id ~= nil and def_ids[id] == true
            local sec = assign_company_sector(game, ref, line_points, is_def)
            if type(id) == 'number' then
                alive_ids[id] = true
                sector_map[id] = sec
            end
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
    return count, total_hp, hp_map, alive_ids, sector_map, unknown_role, all
end

local function ref_is_alive(game, ref)
    if ref == nil or game.Is_Object_Valid(ref) ~= true then
        return false
    end
    if type(game.Is_Object_In_State) == 'function' then
        local ok_d, dead = pcall(game.Is_Object_In_State, ref, 'Dead')
        if ok_d and dead == true then
            return false
        end
    end
    return true
end

local function is_company_alive_in_engine(game, id, prev_refs)
    if type(game) ~= 'table' then
        return false
    end
    if type(prev_refs) == 'table' and prev_refs[id] ~= nil and not ref_is_alive(game, prev_refs[id]) then
        return false
    end
    if type(game.Get_Object_By_ID) == 'function' then
        local ok, ref = pcall(game.Get_Object_By_ID, id)
        return ok and ref_is_alive(game, ref)
    end
    -- Stock build 17044257 lacks Get_Object_By_ID: trust live prev_refs handle and never fabricate a wipe.
    return true
end

local function company_hp_drop(prev_hp, cur_hp, peak_hp, still_alive)
    if type(prev_hp) ~= 'number' or prev_hp <= 0 then
        return 0
    end
    local ref_peak = (type(peak_hp) == 'number' and peak_hp >= prev_hp) and peak_hp or prev_hp
    local drop = 0
    if type(cur_hp) == 'number' then
        drop = prev_hp - cur_hp
    elseif not still_alive then
        -- Watched ground combat companies exclude support/air sorties, so engine deletion is a wipe.
        drop = prev_hp
    end
    if drop > math.max(0.005, ref_peak * 0.005) then
        return (drop / math.max(ref_peak, 0.01)) * 3.0
    end
    return 0
end

local function resolve_company_sector(id, prev_sector, cur_sector)
    if type(cur_sector) == 'table' and cur_sector[id] ~= nil then
        return cur_sector[id]
    end
    if type(prev_sector) == 'table' then
        return prev_sector[id]
    end
    return nil
end

local function accumulate_sector_loss(sec, amount, sector_loss, far_loss, by_sector)
    if sec == false then
        return sector_loss, far_loss + amount
    end
    if type(sec) == 'number' and sec > 0 then
        by_sector[sec] = (by_sector[sec] or 0) + amount
    end
    return sector_loss + amount, far_loss
end

local function sum_hp_map_losses(prev_map, cur_map, peaks, alive, prev_sec, cur_sec, game, by_sector, prev_refs)
    local sector_loss, far_loss = 0, 0
    local counted = {}
    if type(prev_map) ~= 'table' or type(cur_map) ~= 'table' then
        return sector_loss, far_loss, counted
    end
    for id, prev_hp in pairs(prev_map) do
        local still_alive = (alive ~= nil and alive[id] == true)
            or is_company_alive_in_engine(game, id, prev_refs)
        local drop = company_hp_drop(prev_hp, cur_map[id], peaks[id], still_alive)
        if drop > 0 then
            counted[id] = true
            local sec = resolve_company_sector(id, prev_sec, cur_sec)
            sector_loss, far_loss = accumulate_sector_loss(sec, drop, sector_loss, far_loss, by_sector)
        end
    end
    return sector_loss, far_loss, counted
end

local function sum_deleted_company_losses(
    prev_alive,
    alive,
    counted,
    peaks,
    prev_sec,
    cur_sec,
    game,
    by_sector,
    prev_refs
)
    local sector_loss, far_loss = 0, 0
    if type(prev_alive) ~= 'table' or alive == nil then
        return sector_loss, far_loss
    end
    for id in pairs(prev_alive) do
        local had_positive_hp = type(peaks[id]) == 'number' and peaks[id] > 0
        if
            not alive[id]
            and not counted[id]
            and not had_positive_hp
            and not is_company_alive_in_engine(game, id, prev_refs)
        then
            local sec = resolve_company_sector(id, prev_sec, cur_sec)
            sector_loss, far_loss = accumulate_sector_loss(sec, 3.0, sector_loss, far_loss, by_sector)
        end
    end
    return sector_loss, far_loss
end

---Compute scale-agnostic HP attrition across ALL watched AI ground companies, splitting losses into
---defensive-sector attrition (per nearest trench sector) vs `far_loss` (bleeding elsewhere).
---Also counts engine-deleted ground companies from `prev_alive_ids` when verified dead
---via `prev_refs` or `Get_Object_By_ID`.
---@param prev_map table<integer, number>?
---@param cur_map table<integer, number>?
---@param peak_map table<integer, number>?
---@param alive_ids table<integer, boolean>?
---@param prev_sector table<integer, integer|boolean>?
---@param cur_sector table<integer, integer|boolean>?
---@param prev_alive_ids table<integer, boolean>?
---@param game table?
---@param prev_refs table<integer, any>?
---@return number, number, table<integer, number>
function M.compute_classified_hp_loss(
    prev_map,
    cur_map,
    peak_map,
    alive_ids,
    prev_sector,
    cur_sector,
    prev_alive_ids,
    game,
    prev_refs
)
    local by_sector = {}
    local peaks = type(peak_map) == 'table' and peak_map or (type(prev_map) == 'table' and prev_map or {})
    local alive = type(alive_ids) == 'table' and alive_ids or nil
    local sec_a, far_a, counted =
        sum_hp_map_losses(prev_map, cur_map, peaks, alive, prev_sector, cur_sector, game, by_sector, prev_refs)
    local sec_b, far_b = sum_deleted_company_losses(
        prev_alive_ids,
        alive,
        counted,
        peaks,
        prev_sector,
        cur_sector,
        game,
        by_sector,
        prev_refs
    )
    return sec_a + sec_b, far_a + far_b, by_sector
end

-- Individual soldier HP in stock XML sits in [3..12], whereas company totals are [225..1400] (or 0..1 fraction).
-- Scaling per-soldier ObjectHealthChanged drops by 75 soldiers and hard-capping cumulative loss per company ID
-- at 3.0 loss units (1.0 company-equivalent) prevents 1 company taking rifle fire from fabricating 8+ lost companies.
local SOLDIER_HP_MAX = 15.0
local SOLDIER_COMPANY_SIZE = 75.0
local MAX_COMPANY_LOSS_UNITS = 3.0

local function compute_damage_scale(dmg_data, id, dmg_peaks, dmg_totals)
    if type(dmg_data) ~= 'table' or type(id) ~= 'number' then
        return 0
    end
    local old_hp = tonumber(dmg_data.OldHealth)
    local new_hp = tonumber(dmg_data.NewHealth)
    if old_hp == nil or new_hp == nil or new_hp >= old_hp then
        return 0
    end
    local peak = old_hp
    if type(dmg_peaks) == 'table' then
        peak = math.max(tonumber(dmg_peaks[id]) or 0, old_hp)
        dmg_peaks[id] = peak
    end
    local denom = (peak > 1.0 and peak <= SOLDIER_HP_MAX) and (peak * SOLDIER_COMPANY_SIZE)
        or math.max(peak, 1.0)
    local raw = math.min(MAX_COMPANY_LOSS_UNITS, ((old_hp - new_hp) / denom) * MAX_COMPANY_LOSS_UNITS)
    if type(dmg_totals) ~= 'table' then
        return raw
    end
    local used = tonumber(dmg_totals[id]) or 0
    local room = math.max(0, MAX_COMPANY_LOSS_UNITS - used)
    local clamped = math.min(raw, room)
    dmg_totals[id] = used + clamped
    return clamped
end

local function damage_event_object(dmg_data, params)
    if type(dmg_data) == 'table' and dmg_data.Object ~= nil then
        return dmg_data.Object
    end
    if type(params) == 'table' and params.object ~= nil then
        return params.object
    end
    return nil
end

local function resolve_damage_sector(game, data, obj, id, line_points, company_sector)
    if type(company_sector) == 'table' and id ~= nil and company_sector[id] ~= nil then
        return company_sector[id]
    end
    if obj == nil or type(line_points) ~= 'table' or #line_points == 0 then
        return 0
    end
    local def_ids = collect_def_ids(game, data)
    local is_def = id ~= nil and def_ids[id] == true
    return assign_company_sector(game, obj, line_points, is_def)
end

local function is_non_damage_health_event(dmg_data)
    if type(dmg_data) ~= 'table' then
        return false
    end
    local old_hp = tonumber(dmg_data.OldHealth)
    local new_hp = tonumber(dmg_data.NewHealth)
    return old_hp ~= nil and new_hp ~= nil and new_hp >= old_hp
end

---Accumulate an engine `ObjectHealthChanged` callback (`V2_BestAI_ObjectDamaged`) into plain pending state.
---@param game table
---@param data table?
---@param pending table
---@param dmg_data table?
---@param params table?
---@param line_points table?
---@param company_sector table<integer, integer|boolean>?
---@param dmg_peaks table<integer, number>?
---@param dmg_totals table<integer, number>?
---@return boolean
function M.record_damage_event(
    game,
    data,
    pending,
    dmg_data,
    params,
    line_points,
    company_sector,
    dmg_peaks,
    dmg_totals
)
    if type(pending) ~= 'table' or is_non_damage_health_event(dmg_data) then
        return false
    end
    local obj = damage_event_object(dmg_data, params)
    if obj ~= nil and M.classify_company_role(game, data, obj) == 'support' then
        return false
    end
    local id = obj ~= nil and object_id(game, obj) or nil
    pending.hits = (pending.hits or 0) + 1
    local scaled = compute_damage_scale(dmg_data, id, dmg_peaks, dmg_totals)
    if scaled <= 0 then
        return true
    end
    local sec = resolve_damage_sector(game, data, obj, id, line_points, company_sector)
    pending.by_sector = type(pending.by_sector) == 'table' and pending.by_sector or {}
    pending.sector_loss, pending.far_loss =
        accumulate_sector_loss(sec, scaled, pending.sector_loss or 0, pending.far_loss or 0, pending.by_sector)
    return true
end

---Register additive engine `ObjectHealthChanged` callbacks on any newly observed AI ground combat companies.
---@param game table
---@param data table?
---@param registered_ids table<integer, boolean>
---@param handler fun(dmg_data: table?, params: table?)
---@param handles table<integer, any>?
---@param companies table?
---@return integer
function M.ensure_damage_signals(game, data, registered_ids, handler, handles, companies)
    if
        type(game) ~= 'table'
        or type(game.Register_Object_Signal) ~= 'function'
        or type(registered_ids) ~= 'table'
        or type(handler) ~= 'function'
    then
        return 0
    end
    local all = type(companies) == 'table' and companies or gather_ai_companies(game, data, 128, true)
    local added = 0
    for i = 1, #all do
        local ref = all[i]
        local id = object_id(game, ref)
        if
            type(id) == 'number'
            and not registered_ids[id]
            and M.classify_company_role(game, data, ref) ~= 'support'
        then
            local ok, sig = pcall(game.Register_Object_Signal, ref, 'ObjectHealthChanged', handler)
            if ok and sig ~= nil and sig ~= false then
                registered_ids[id] = true
                if type(handles) == 'table' then
                    handles[id] = sig
                end
                added = added + 1
            end
        end
    end
    return added
end

---Unregister any active `ObjectHealthChanged` handles tracked in `handles` (used on V2 rollback).
---@param game table
---@param handles table<integer, any>?
function M.unregister_damage_signals(game, handles)
    if type(handles) ~= 'table' then
        return
    end
    local can_unreg = type(game) == 'table' and type(game.Unregister_Object_Signal) == 'function'
    for id, sig in pairs(handles) do
        if can_unreg and sig ~= nil then
            pcall(game.Unregister_Object_Signal, sig)
        end
        handles[id] = nil
    end
end

local function classify_raw_hp(hp)
    if type(hp) ~= 'number' then
        return 'nil'
    end
    if hp <= 0 then
        return 'zero'
    end
    return hp <= 1.0 and 'frac' or 'raw'
end

local function pick_probe_company(game, data, all, prev_id)
    local chosen, chosen_id = nil, nil
    for i = 1, #all do
        local ref = all[i]
        if M.classify_company_role(game, data, ref) ~= 'support' then
            local id = object_id(game, ref)
            if chosen == nil or (prev_id ~= nil and id == prev_id) then
                chosen, chosen_id = ref, id
                if prev_id ~= nil and id == prev_id then
                    return chosen, chosen_id
                end
            end
        end
    end
    return chosen, chosen_id
end

---Probe raw `PGGame.Get_Company_Health` on one live ground AI company for diagnostic witness telemetry.
---@param game table
---@param data table?
---@param prev_probe table?
---@param companies table?
---@return table?
function M.probe_company_health(game, data, prev_probe, companies)
    local all = type(companies) == 'table' and companies or gather_ai_companies(game, data, 32, true)
    local prev_id = type(prev_probe) == 'table' and prev_probe.id or nil
    local chosen, chosen_id = pick_probe_company(game, data, all, prev_id)
    if chosen == nil then
        return nil
    end
    local hp = read_company_hp(game, chosen)
    local prev_hp = type(prev_probe) == 'table' and prev_probe.hp or nil
    local dropped = prev_id ~= nil
        and chosen_id == prev_id
        and type(prev_hp) == 'number'
        and type(hp) == 'number'
        and hp < prev_hp - 1e-6
    return {
        id = chosen_id,
        hp = hp,
        kind = classify_raw_hp(hp),
        dropped = dropped,
    }
end

---Compute aggregate HP attrition across watched companies (sector + far combined).
---@param prev_map table<integer, number>?
---@param cur_map table<integer, number>?
---@param peak_map table<integer, number>?
---@param alive_ids table<integer, boolean>?
---@return number
function M.compute_present_hp_loss(prev_map, cur_map, peak_map, alive_ids)
    local sector_loss, far_loss = M.compute_classified_hp_loss(prev_map, cur_map, peak_map, alive_ids, nil, nil)
    return sector_loss + far_loss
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

---Resolve an artillery emplacement or battery reference to its firing company object.
---@param game table
---@param bat any
---@return any
function M.resolve_artillery_company(game, bat)
    return resolve_artillery_company(game, bat)
end

---Return true when an artillery battery is heavy (`ARTILLERY_HEAVY` / `TRENCH_ARTILLERY_HEAVY`).
---@param game table
---@param data table?
---@param firing any
---@param base any
---@return boolean
function M.is_heavy_battery(game, data, firing, base)
    return is_heavy_battery(game, data, firing, base)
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
        local role = M.classify_company_role(ctx.game, ctx.data, friendlies[i])
        if role ~= 'support' then
            local fx, fy = safe_pos(ctx.game, friendlies[i])
            if fx ~= nil and fy ~= nil and dist_sq(x, y, fx, fy) < ARTY_FF_CLEARANCE_SQ then
                return true
            end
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

local function clamp_to_playable_bounds(game, x, y)
    if type(game.Get_Map_Playable_Boundary_Coordinates) ~= 'function' then
        return x, y
    end
    local ok_b, b = pcall(game.Get_Map_Playable_Boundary_Coordinates)
    if ok_b and type(b) == 'table' and type(b.MinX) == 'number' and type(b.MaxX) == 'number' then
        x = math.max(b.MinX, math.min(b.MaxX, x))
    end
    if ok_b and type(b) == 'table' and type(b.MinY) == 'number' and type(b.MaxY) == 'number' then
        y = math.max(b.MinY, math.min(b.MaxY, y))
    end
    return x, y
end

local function adjust_passable_point(ctx, x, y)
    local game = type(ctx) == 'table' and ctx.game or nil
    if type(game) ~= 'table' then
        return x, y
    end
    x, y = clamp_to_playable_bounds(game, x, y)
    local ai_player = type(ctx.data) == 'table' and ctx.data.AIPlayer or nil
    if ai_player ~= nil and type(game.Get_Nearest_Passable_Point) == 'function' then
        local ok_p, suc, nx, ny = pcall(game.Get_Nearest_Passable_Point, ai_player, 'GroundNormal', x, y)
        if ok_p and suc == true and type(nx) == 'number' and type(ny) == 'number' then
            return nx, ny
        end
    end
    return x, y
end

---Ungarrison a company first when it currently occupies a trench so follow-on orders execute.
---@param ctx table
---@param company any
---@return boolean
function M.ungarrison_if_occupied(ctx, company)
    if
        company == nil
        or type(ctx) ~= 'table'
        or type(ctx.game) ~= 'table'
        or type(ctx.server) ~= 'table'
        or type(ctx.game.Get_Trench_Occupied_By_Company) ~= 'function'
        or type(ctx.server.Order_Company_Ungarrison) ~= 'function'
    then
        return false
    end
    local ok_occ, tr = pcall(ctx.game.Get_Trench_Occupied_By_Company, company)
    if ok_occ and tr ~= nil then
        local ok_u = pcall(ctx.server.Order_Company_Ungarrison, company)
        return ok_u
    end
    return false
end

---Issue an ungarrison-safe stock ground movement order (`'MoveToLocation'`, never artillery-only `'Attack'`),
---clamping to playable map bounds and snapping to nearest passable ground point like stock `Misc.lua:121-139`.
---@param ctx table
---@param company any
---@param x number
---@param y number
---@return boolean
function M.issue_ground_move(ctx, company, x, y)
    if
        company == nil
        or type(ctx) ~= 'table'
        or type(ctx.server) ~= 'table'
        or type(ctx.server.Order_Company_With_Target_Position) ~= 'function'
    then
        return false
    end
    M.ungarrison_if_occupied(ctx, company)
    local tx, ty = adjust_passable_point(ctx, x, y)
    local ok, ordered = pcall(ctx.server.Order_Company_With_Target_Position, company, 'MoveToLocation', tx, ty)
    return ok and ordered ~= false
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
    if tx == nil or ty == nil then
        return 0
    end
    local companies = collect_occupants(ctx.game, ctx.data, rear)
    if #companies == 0 then
        companies = gather_ai_companies(ctx.game, ctx.data, 2, false)
    end
    local sent = 0
    for i = 1, math.min(2, #companies) do
        if M.issue_ground_move(ctx, companies[i], tx, ty) then
            sent = sent + 1
        end
    end
    return sent
end

---Compute affordable infantry/stormtrooper reinforcement companies from `AvailableReinforcements`.
---Fixes stock `OffenseManager.lua:954-970`, which charged 10/20 once per company TYPE (including
---0-amount rows left behind by `DefenseManager:378-388`) instead of per company. Budgets cheapest
---first (`INFANTRY` at 10 Supply, then `INFANTRY_STORMTROOPER` at 20 Supply).
---@param gd table?
---@param currency number?
---@return integer
function M.reinforcements_available(gd, currency)
    if
        type(gd) ~= 'table'
        or type(gd.AvailableReinforcements) ~= 'table'
        or type(gd.ObjectsToTrack) ~= 'table'
    then
        return 0
    end
    local budget = tonumber(currency) or 0
    if budget < 10 then
        return 0
    end
    local inf_avail, storm_avail = 0, 0
    for company_type, amount in pairs(gd.AvailableReinforcements) do
        local qty = tonumber(amount) or 0
        if qty > 0 then
            local track = gd.ObjectsToTrack[company_type]
            if track == 'INFANTRY' then
                inf_avail = inf_avail + math.floor(qty)
            elseif track == 'INFANTRY_STORMTROOPER' then
                storm_avail = storm_avail + math.floor(qty)
            end
        end
    end
    local buy_inf = math.min(inf_avail, math.floor(budget / 10))
    local rem = budget - (buy_inf * 10)
    local buy_storm = math.min(storm_avail, math.floor(rem / 20))
    return buy_inf + buy_storm
end

local function count_active_attackers(assets)
    if type(assets) ~= 'table' then
        return 0
    end
    local af = assets.AttackForce and assets.AttackForce:Count() or 0
    local rf = assets.RallyForce and assets.RallyForce:Count() or 0
    return af + rf
end

local function has_count_container(tbl)
    return type(tbl) == 'table' and type(tbl.Count) == 'function'
end

local function is_weak_opponent_rush_check(game, om)
    local gd = type(om) == 'table' and om.GameplayData or nil
    if type(gd) ~= 'table' or not gd.IsNotHistorical or gd.DisableAttack then
        return false
    end
    if
        type(game) ~= 'table'
        or type(game.Get_Player_Currency) ~= 'function'
        or type(game.Get_Player_Population) ~= 'function'
        or type(om.GetPriorityTargets) ~= 'function'
        or not has_count_container(gd.EnemyForces)
    then
        return false
    end
    local pop = tonumber(game.Get_Player_Population(om.Player)) or 0
    local enemy_fielded = tonumber(gd.EnemyForces:Count()) or 0
    local enemy_reinf = tonumber(gd.EnemyReinforcementCount) or 0
    local enemy_curr = tonumber(game.Get_Player_Currency(gd.HumanPlayer)) or 0
    return (enemy_fielded + math.min(enemy_reinf, enemy_curr * 0.1)) < math.ceil(pop * 0.25)
end

local function average_priority_targets(res)
    local total = 0
    for i = 1, #res do
        local entry = res[i]
        total = total + (type(entry) == 'table' and tonumber(entry.value) or 0)
    end
    local out = {}
    for i = 1, #res do
        out[i] = res[i]
    end
    local first = {}
    if type(res[1]) == 'table' then
        for k, v in pairs(res[1]) do
            first[k] = v
        end
    end
    first.value = total / #res
    out[1] = first
    return out
end

---Guard stock `OffenseManager.Director` against `OffenseManager.lua:463` (`targets[1].value`
---instead of `targets[i].value` in the weak-opponent rush check). Only when the weak-opponent
---precondition holds, intercepts the first `GetPriorityTargets(false, nil, nil, true)` call
---(line 459, leaving line 518 untouched) and sets a shallow-copied `res[1].value = total / #res`
---so stock's `targets[1].value * #targets` evaluates to the exact sum and stock runs its own rush.
---@param game table?
---@param data table?
---@param orig_director fun(data: table?): any
---@return any
function M.run_director_with_rush_fix(game, data, orig_director)
    local om = type(data) == 'table' and data.self or nil
    if type(om) ~= 'table' or not is_weak_opponent_rush_check(game, om) then
        return orig_director(data)
    end
    local orig_gpt = om.GetPriorityTargets
    local adjusted = false
    om.GetPriorityTargets = function(self, a, b, c, only_enemy)
        local res, owned = orig_gpt(self, a, b, c, only_enemy)
        if
            not adjusted
            and a == false
            and b == nil
            and c == nil
            and only_enemy == true
            and type(res) == 'table'
            and #res > 0
        then
            adjusted = true
            return average_priority_targets(res), owned
        end
        return res, owned
    end
    local ok, res = pcall(orig_director, data)
    om.GetPriorityTargets = orig_gpt
    if not ok then
        error(res)
    end
    return res
end

local function count_manual_attack_companies(gd)
    local n = 0
    if type(gd) == 'table' and type(gd.ManualAttackCompanies) == 'table' then
        for _, v in pairs(gd.ManualAttackCompanies) do
            if v then
                n = n + 1
            end
        end
    end
    return n
end

local function pick_unscouted_target(om, targets)
    for i = 1, #targets do
        local entry = targets[i]
        local alt = type(entry) == 'table' and entry.target or nil
        if alt ~= nil and not om.ScoutedTargets[alt] then
            return alt
        end
    end
    return nil
end

local function valid_fallback_scout_om(om)
    local gd = type(om) == 'table' and om.GameplayData or nil
    local assets = type(om) == 'table' and om.Assets or nil
    if
        type(gd) ~= 'table'
        or type(assets) ~= 'table'
        or type(om) ~= 'table'
        or type(om.ScoutedTargets) ~= 'table'
        or type(om.GetPriorityTargets) ~= 'function'
        or type(om.ManualAttack) ~= 'function'
    then
        return nil, nil
    end
    if
        not has_count_container(assets.DefensiveCompanies)
        or not has_count_container(assets.AttackForce)
        or not has_count_container(assets.RallyForce)
    then
        return nil, nil
    end
    return gd, assets
end

local function fallback_scout_ready(om, gd, assets, reinforcements)
    if (tonumber(om.ScoutTimer) or 0) > 0 then
        om.ScoutTimer = om.ScoutTimer - 1
        return false
    end
    if (tonumber(gd.EnemyIsAdvancing) or 0) > 0 or count_active_attackers(assets) > 0 then
        return false
    end
    local min_co = gd.ScoutingPermissionMinimumCompanies or 25
    if (assets.DefensiveCompanies:Count() + (tonumber(reinforcements) or 0)) < min_co then
        return false
    end
    return count_manual_attack_companies(gd) == 0
end

local function dispatch_fallback_scouts(om, gd, targets)
    local missions = om.FirstScoutingMissionsComplete and 1 or 3
    local dispatched = 0
    for _ = 1, missions do
        local target = pick_unscouted_target(om, targets)
        if target == nil then
            break
        end
        local before = count_manual_attack_companies(gd)
        local ok = om:ManualAttack({
            AnyInfantryCount = 1,
            Target = target,
            SkipAttackSignal = true,
        })
        if ok and count_manual_attack_companies(gd) > before then
            om.ScoutedTargets[target] = true
            dispatched = dispatched + 1
        else
            break
        end
    end
    return dispatched
end

---Fallback-only `OffenseManager:ScoutCheck` fix (`OffenseManager.lua:910-952`):
---marks a target scouted and completes the initial scouting pass ONLY when `ManualAttack`
---actually dispatches a company into `GameplayData.ManualAttackCompanies` (catching stock
---`OffenseManager.lua:1556-1570`, where `ManualAttack` can return `true` after `Attack()` returns nil).
---@param om table?
---@param reinforcements number?
---@param orig_scout? fun(self: table?, reinforcements: number?): any
---@return integer
function M.run_fallback_scout_check(om, reinforcements, orig_scout)
    local gd, assets = valid_fallback_scout_om(om)
    if gd == nil or type(om) ~= 'table' then
        if type(orig_scout) == 'function' then
            orig_scout(om, reinforcements)
        end
        return 0
    end
    if not fallback_scout_ready(om, gd, assets, reinforcements) then
        return 0
    end
    local targets = om:GetPriorityTargets(false, gd.Distance_ScoutTarget, nil, true)
    if type(targets) ~= 'table' or not next(targets) then
        return 0
    end
    local dispatched = dispatch_fallback_scouts(om, gd, targets)
    if dispatched > 0 then
        om.FirstScoutingMissionsComplete = true
        om.ScoutTimer = 7
    end
    return dispatched
end

---Guard stock `OffenseManager:Attack` against `OffenseManager.lua:1265` (`Get_Nearest_Passable_Point`
---called with unset global `player` == nil instead of `self.Player` on long >6000u deviation routes).
---Snaps `deviationTarget` with `self.Player` right before stock line 1265 runs.
---@param game table?
---@param om table?
---@param attack_data table?
---@param orig_attack fun(self: table?, attack_data: table?): any
---@return any
function M.run_offense_attack_with_deviation_fix(game, om, attack_data, orig_attack)
    if
        type(om) ~= 'table'
        or type(attack_data) ~= 'table'
        or attack_data.deviation ~= true
        or type(om.GetPriorityTargets) ~= 'function'
        or om.Player == nil
        or type(game) ~= 'table'
    then
        return orig_attack(om, attack_data)
    end
    local orig_gpt = om.GetPriorityTargets
    local ctx = { game = game, data = { AIPlayer = om.Player } }
    om.GetPriorityTargets = function(self, a, b, positions, d)
        local res, owned = orig_gpt(self, a, b, positions, d)
        if type(positions) == 'table' and type(res) == 'table' and type(res[1]) == 'table' then
            local dt = res[1]
            if type(dt.x) == 'number' and type(dt.y) == 'number' then
                dt.x, dt.y = adjust_passable_point(ctx, dt.x, dt.y)
            end
        end
        return res, owned
    end
    local ok, res = pcall(orig_attack, om, attack_data)
    om.GetPriorityTargets = orig_gpt
    if not ok then
        error(res)
    end
    return res
end

local function resolve_defensive_allocs(gd)
    if type(gd) ~= 'table' then
        return nil, nil
    end
    local pre = type(gd.Allocations) == 'table' and gd.Allocations.PreBattle or nil
    local allocs = type(pre) == 'table' and pre.DefensiveUnits or nil
    local avail = gd.AvailableReinforcements
    if type(allocs) ~= 'table' or type(avail) ~= 'table' then
        return nil, nil
    end
    return allocs, avail
end

local function resolve_ai_alloc_tables(ai_alloc, allocs)
    if type(ai_alloc) ~= 'table' then
        return nil, nil
    end
    local base_map = type(ai_alloc.BaseAllocations) == 'table' and ai_alloc.BaseAllocations or nil
    local cur_map = type(ai_alloc.CurrentAllocations) == 'table' and ai_alloc.CurrentAllocations or nil
    local base_tbl = base_map ~= nil and type(base_map[allocs]) == 'table' and base_map[allocs] or nil
    local cur_tbl = cur_map ~= nil and type(cur_map[allocs]) == 'table' and cur_map[allocs] or nil
    return base_tbl, cur_tbl
end

local function has_positive_alloc(tbl)
    if type(tbl) ~= 'table' then
        return false
    end
    for _, weight in pairs(tbl) do
        if (tonumber(weight) or 0) > 0 then
            return true
        end
    end
    return false
end

local function restore_refilled_allocs(allocs, avail, backup, base_tbl, cur_tbl)
    for k, saved_weight in pairs(backup) do
        if (tonumber(avail[k]) or 0) > 0 then
            if allocs[k] == nil then
                allocs[k] = saved_weight
            end
            if base_tbl ~= nil and base_tbl[k] == nil then
                base_tbl[k] = saved_weight
            end
            if cur_tbl ~= nil and cur_tbl[k] == nil then
                cur_tbl[k] = saved_weight
            end
            backup[k] = nil
        end
    end
end

local function ensure_nonempty_current_allocs(base_tbl, cur_tbl)
    if cur_tbl == nil or base_tbl == nil then
        return
    end
    if not has_positive_alloc(cur_tbl) and has_positive_alloc(base_tbl) then
        for k, weight in pairs(base_tbl) do
            cur_tbl[k] = weight
        end
    end
end

---Fix stock `DefenseManager.lua:268/392` (`local allocated` out of scope at line 392):
---prunes depleted or permanently-failed (`AvailableReinforcements[k] <= 0`) unit classes from
---`Allocations.PreBattle.DefensiveUnits` and stock `AIAllocation.{Base,Current}Allocations`
---so in-battle draws never keep rolling dead rows (repopulating `CurrentAllocations` from
---`BaseAllocations` if pruning empties mid-cycle entries, avoiding `math.random(0)`), while
---NEVER dropping classes whose stock is still `> 0` and restoring pruned classes on refill.
---@param gd table?
---@param backup table
---@param ai_alloc table?
function M.sync_defensive_allocations(gd, backup, ai_alloc)
    local allocs, avail = resolve_defensive_allocs(gd)
    if allocs == nil or avail == nil or type(backup) ~= 'table' then
        return
    end
    local base_tbl, cur_tbl = resolve_ai_alloc_tables(ai_alloc, allocs)
    restore_refilled_allocs(allocs, avail, backup, base_tbl, cur_tbl)
    local drop = {}
    for k, weight in pairs(allocs) do
        if weight ~= nil and (tonumber(avail[k]) or 0) <= 0 then
            drop[#drop + 1] = k
        end
    end
    for i = 1, #drop do
        local k = drop[i]
        backup[k] = allocs[k]
        allocs[k] = nil
        if base_tbl ~= nil then
            base_tbl[k] = nil
        end
        if cur_tbl ~= nil then
            cur_tbl[k] = nil
        end
    end
    ensure_nonempty_current_allocs(base_tbl, cur_tbl)
end

---Fix stock `Trench_Equivalents.lua:190` (A11): unsuffixed `TRENCH_SPUR_MG_VICKERS` is
---mislabeled `'Faction2'` instead of `'Faction1'`, causing `PreBattleManager:GetBaseObjectType`
---to swap it to German for Allies and leave it Allied for Germans across 44 template mentions.
---@param pbm table?
---@return boolean
function M.fix_vickers_nationality(pbm)
    local eq = type(pbm) == 'table' and pbm.EquivalenceData or nil
    local nat = type(eq) == 'table' and eq.Nationalities or nil
    if type(nat) == 'table' and nat.TRENCH_SPUR_MG_VICKERS == 'Faction2' then
        nat.TRENCH_SPUR_MG_VICKERS = 'Faction1'
        return true
    end
    return false
end

local DEMOLITION_TARGET_PRIORITY = {
    TURRET_MG_VICKERS = 1,
    TURRET_MG_GERMAN = 1,
    TURRET_MORTAR_BRITISH_HEAVY = 1,
    TURRET_MORTAR_GERMAN = 1,
    COMPANY_ARTY_GERMAN_HOWITZER_00 = 2,
    COMPANY_ARTY_GERMAN_LIGHT_FIELD_GUN_00 = 2,
    COMPANY_ARTY_FRENCH_75 = 2,
    COMPANY_ARTY_BRITISH_BL60 = 2,
    GRID_PLACE_RAZORWIRE_00 = 3,
    GRID_PLACE_RAZORWIRE_01 = 3,
    GRID_PLACE_RAZORWIRE_02 = 3,
    GRID_PLACE_RAZORWIRE_03 = 3,
    GRID_PLACE_RAZORWIRE_04 = 3,
    GRID_PLACE_RAZORWIRE_05 = 3,
    GRID_PLACE_BARBWIRE_00 = 4,
    GRID_PLACE_BARBWIRE_01 = 4,
    GRID_PLACE_BARBWIRE_02 = 4,
    GRID_PLACE_BARBWIRE_03 = 4,
    GRID_PLACE_BARBWIRE_04 = 4,
    GRID_PLACE_BARBWIRE_05 = 4,
}

local function is_dead_target(game, obj)
    if type(game.Is_Object_In_State) ~= 'function' then
        return false
    end
    local ok, dead = pcall(game.Is_Object_In_State, obj, 'Dead')
    return ok and dead == true
end

local function dist_sq_to_hq(game, obj, hqx, hqy)
    local ox, oy = M.target_pos(game, obj)
    if ox == nil or oy == nil then
        return 0
    end
    local dx, dy = ox - hqx, oy - hqy
    return dx * dx + dy * dy
end

local function collect_demolition_candidates(game, objs, human_player, hq)
    local hqx, hqy = M.target_pos(game, hq)
    local entries = {}
    for _, obj in pairs(objs) do
        if
            obj ~= nil
            and game.Is_Object_Valid(obj) == true
            and game.Get_Object_Owner_Player(obj) == human_player
            and not is_dead_target(game, obj)
        then
            local prio = DEMOLITION_TARGET_PRIORITY[game.Get_Object_Type_Name(obj)]
            if prio ~= nil then
                local d2 = (hqx ~= nil and hqy ~= nil) and dist_sq_to_hq(game, obj, hqx, hqy) or 0
                entries[#entries + 1] = { obj = obj, prio = prio, d2 = d2 }
            end
        end
    end
    table.sort(entries, function(a, b)
        if a.prio ~= b.prio then
            return a.prio < b.prio
        end
        return a.d2 > b.d2
    end)
    return entries
end

local function pick_lowest_hp_turret(game, entries)
    if type(game.Get_Company_Health) ~= 'function' then
        return nil
    end
    local focus, focus_hp = nil, math.huge
    for i = 1, #entries do
        if entries[i].prio == 1 then
            local hp = tonumber(game.Get_Company_Health(entries[i].obj)) or 0
            if hp > 0 and hp < focus_hp then
                focus, focus_hp = entries[i].obj, hp
            end
        end
    end
    return focus
end

local function valid_demolition_env(game, misc, mgr, targets)
    local gd = type(mgr) == 'table' and mgr.GameplayData or nil
    if
        type(gd) ~= 'table'
        or gd.HumanPlayer == nil
        or type(targets) ~= 'table'
        or targets[1] == nil
        or type(misc) ~= 'table'
        or type(misc.GetObjectsInRadius) ~= 'function'
    then
        return nil
    end
    if
        type(game) ~= 'table'
        or type(game.Is_Object_Valid) ~= 'function'
        or type(game.Get_Object_Owner_Player) ~= 'function'
        or type(game.Get_Object_Type_Name) ~= 'function'
    then
        return nil
    end
    return gd
end

---Fix stock `AbilityManager.lua:373-381` (A07): stock DEMOLITION `targetFilter` duplicated
---`GRID_PLACE_RAZORWIRE_03` and `GRID_PLACE_BARBWIRE_04`, omitting `_02` razorwire and `_03`
---barbwire shapes. Keeps all viable priority 1-4 targets ordered by `(prio ASC, HQ dist DESC)`
---and focuses the lowest positive-HP live turret when present (matching stock lines 390-414).
---@param game table?
---@param misc table?
---@param mgr table?
---@param targets table?
---@param distance number?
---@param orig_sort fun(self: table?, targets: table?, style: string?, distance: number?): table
---@return table
function M.sort_demolition_artillery_targets(game, misc, mgr, targets, distance, orig_sort)
    local gd = valid_demolition_env(game, misc, mgr, targets)
    if gd == nil or type(game) ~= 'table' or type(misc) ~= 'table' or type(targets) ~= 'table' then
        return orig_sort(mgr, targets, 'DEMOLITION', distance)
    end
    local cx, cy = M.target_pos(game, targets[1])
    if cx == nil or cy == nil then
        return orig_sort(mgr, targets, 'DEMOLITION', distance)
    end
    local objs = misc.GetObjectsInRadius({ x = cx, y = cy }, distance or 0)
    if type(objs) ~= 'table' or not next(objs) then
        return {}
    end
    local entries = collect_demolition_candidates(game, objs, gd.HumanPlayer, gd.MyHQTrench)
    if #entries == 0 then
        return {}
    end
    local focus = pick_lowest_hp_turret(game, entries)
    if focus ~= nil then
        return { focus }
    end
    local ordered = {}
    for i = 1, #entries do
        ordered[i] = entries[i].obj
    end
    return ordered
end

local A6V_TO_A7V = {
    COMPANY_TANK_GERMAN_STURMPANZERWAGENA6V = 'COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V',
    COMPANY_TANK_GERMAN_FLAKPANZERA6V = 'COMPANY_TANK_GERMAN_FLAKPANZERA7V',
}

---Fix stock `ATTACK_ALLIES.lua:105-106` & `DEFEND_ALLIES.lua:104-105` typos: copy the
---misspelt `...A6V` entries in `GameplayData.AttackTargeting` onto the real `...A7V`
---keys without overwriting any explicit `...A7V` weight already present.
---@param gd table?
---@return boolean
function M.fix_attack_targeting_a7v(gd)
    local at = type(gd) == 'table' and gd.AttackTargeting or nil
    if type(at) ~= 'table' then
        return false
    end
    local changed = false
    for bad_key, good_key in pairs(A6V_TO_A7V) do
        if at[good_key] == nil and at[bad_key] ~= nil then
            at[good_key] = at[bad_key]
            changed = true
        end
    end
    return changed
end

local function is_finite_num(v)
    return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge
end

local function step_toward(cur, target, step)
    if cur > target then
        return math.max(target, cur - step)
    end
    if cur < target then
        return math.min(target, cur + step)
    end
    return cur
end

local function is_tank_type(ct)
    return ct == 'TANK' or ct == 'TANK_LIGHT'
end

local function is_infantry_type(ct)
    return ct == 'INFANTRY' or ct == 'INFANTRY_STORMTROOPER'
end

---Compute a danger-retreat target from `(cx, cy)` toward `(hx, hy)`: clamps both X and Y
---toward home HQ (never overshooting or marching away when aligned or closer than a full
---step), fixing stock `CompanyBehaviors.lua:493-496`/`:522-526` where X moved away from `homeX`.
---@param cx number?
---@param cy number?
---@param hx number?
---@param hy number?
---@param step_x number?
---@param step_y number?
---@return number?, number?
function M.compute_retreat_step(cx, cy, hx, hy, step_x, step_y)
    if
        not (
            is_finite_num(cx)
            and is_finite_num(cy)
            and is_finite_num(hx)
            and is_finite_num(hy)
            and is_finite_num(step_x)
            and is_finite_num(step_y)
        )
        or step_x < 0
        or step_y < 0
    then
        return nil, nil
    end
    return step_toward(cx, hx, step_x), step_toward(cy, hy, step_y)
end

---Compute a tank patrol point offset `dist_capture` behind anchor `(ax, ay)` along the
---rearward unit vector toward home HQ `(hx, hy)` (falling back to enemy HQ `(ex, ey)` ->
---home HQ when the anchor coincides with home HQ). Accounts for both sides and rotated
---fronts, fixing stock `CompanyBehaviors.lua:1162` (`targetX = targetX - Distance_Capture`).
---@param ax number?
---@param ay number?
---@param hx number?
---@param hy number?
---@param ex number?
---@param ey number?
---@param dist_capture number?
---@return number?, number?
function M.compute_tank_patrol_offset(ax, ay, hx, hy, ex, ey, dist_capture)
    if
        not (
            is_finite_num(ax)
            and is_finite_num(ay)
            and is_finite_num(hx)
            and is_finite_num(hy)
            and is_finite_num(dist_capture)
        ) or dist_capture <= 0
    then
        return nil, nil
    end
    local dx, dy = hx - ax, hy - ay
    local len = math.sqrt(dx * dx + dy * dy)
    if len <= 1 and is_finite_num(ex) and is_finite_num(ey) then
        dx, dy = hx - ex, hy - ey
        len = math.sqrt(dx * dx + dy * dy)
    end
    if len <= 1 then
        return nil, nil
    end
    return ax + (dx / len) * dist_capture, ay + (dy / len) * dist_capture
end

local function danger_retreat_kind(self_beh, params, gd)
    local comp = params.Company
    local prev_map = type(gd.CompanyPreviousActions) == 'table' and gd.CompanyPreviousActions or nil
    local prev = prev_map and prev_map[comp] or nil
    local cur_arty = type(prev) == 'table' and tonumber(prev.artilleryDamage) or 0
    if is_tank_type(params.CompanyType) and (cur_arty - 1) > 0 then
        return 'tank', cur_arty
    end
    if
        is_infantry_type(params.CompanyType)
        and type(self_beh) == 'table'
        and self_beh.inDangerState ~= nil
        and self_beh.inDangerState ~= false
    then
        return 'infantry', cur_arty
    end
    return nil, cur_arty
end

local function ensure_prev_action(gd, comp)
    if type(gd.CompanyPreviousActions) ~= 'table' then
        gd.CompanyPreviousActions = {}
    end
    local prev = gd.CompanyPreviousActions[comp]
    if type(prev) ~= 'table' then
        prev = {}
        gd.CompanyPreviousActions[comp] = prev
    end
    return prev
end

---Runtime wrapper for stock `CompanyBehaviors.EngageCombat.CheckForDanger`.
---Fixes inverted retreat X on tank artillery-damage and infantry `inDangerState` branches
---while preserving good Y and delegating all other / uncertain cases straight to stock.
---@param game table?
---@param misc table?
---@param self_beh table?
---@param params table?
---@param orig_fn fun(self: table?, params: table?): boolean?
---@return boolean?
function M.check_for_danger_fixed(game, misc, self_beh, params, orig_fn)
    if type(params) ~= 'table' then
        return orig_fn(self_beh, params)
    end
    local gd = params.GameplayData
    if
        type(gd) ~= 'table'
        or type(game) ~= 'table'
        or type(misc) ~= 'table'
        or type(misc.MoveToAdjustedPosition) ~= 'function'
        or gd.MyHQTrench == nil
    then
        return orig_fn(self_beh, params)
    end
    local kind, cur_arty = danger_retreat_kind(self_beh, params, gd)
    if kind == nil then
        return orig_fn(self_beh, params)
    end
    local hx, hy = M.target_pos(game, gd.MyHQTrench)
    local cx, cy = M.target_pos(game, params.Company)
    local step_y = (kind == 'tank') and 500 or 1000
    local nx, ny = M.compute_retreat_step(cx, cy, hx, hy, 1000, step_y)
    if nx == nil or ny == nil then
        return orig_fn(self_beh, params)
    end
    local prev = ensure_prev_action(gd, params.Company)
    prev.artilleryDamage = math.max(cur_arty - 1, 0)
    misc.MoveToAdjustedPosition({
        player = gd.AIPlayer,
        company = params.Company,
        x = nx,
        y = ny,
        GameplayData = gd,
    })
    if kind == 'infantry' then
        prev.isAfraid = true
    end
    return true
end

local function is_valid_owned_cp(game, misc, obj, ai_player)
    if obj == nil or not misc.IsObjectValid(obj) then
        return false
    end
    return game.Get_Object_Owner_Player(obj) == ai_player
end

local function find_next_owned_cp(game, misc, cps, start_idx, ai_player)
    if type(cps) ~= 'table' or #cps == 0 then
        return nil, nil
    end
    local n = #cps
    local base = tonumber(start_idx) or 0
    for step = 1, n do
        local idx = ((base + step - 1) % n) + 1
        local cand = cps[idx]
        if is_valid_owned_cp(game, misc, cand, ai_player) then
            return cand, idx
        end
    end
    return nil, nil
end

local function pick_tank_patrol_anchor(game, misc, self_beh, params, gd)
    if not params.Trench then
        return params.Target, true, nil, nil, false
    end
    local old_dest = type(self_beh) == 'table' and self_beh.memorizedDestination or nil
    local old_idx = type(self_beh) == 'table' and tonumber(self_beh.v2PatrolIdx) or 0
    local dest = old_dest
    ---@type number?
    local next_idx = old_idx
    if not is_valid_owned_cp(game, misc, dest, gd.AIPlayer) then
        dest, next_idx = find_next_owned_cp(game, misc, gd.MyControlPoints, old_idx, gd.AIPlayer)
        if dest == nil then
            return nil, false, nil, nil, old_dest ~= nil
        end
    end
    if
        type(misc.CheckProximity) == 'function'
        and misc.CheckProximity(params.Company, dest, gd.Distance_Combat)
    then
        local nxt, nxt_idx = find_next_owned_cp(game, misc, gd.MyControlPoints, next_idx, gd.AIPlayer)
        if nxt ~= nil and nxt_idx ~= nil then
            dest, next_idx = nxt, nxt_idx
        end
    end
    return dest, true, dest, next_idx, false
end

local function tank_control_area_ready(misc, params, gd)
    if type(params) ~= 'table' or not is_tank_type(params.CompanyType) or type(gd) ~= 'table' then
        return false
    end
    if type(misc) ~= 'table' or type(misc.IsObjectValid) ~= 'function' then
        return false
    end
    if type(misc.MoveToAdjustedPosition) ~= 'function' then
        return false
    end
    if
        gd.IsNotHistorical
        and type(misc.IsCompanyInTrench) == 'function'
        and misc.IsCompanyInTrench(params.Company)
    then
        return false
    end
    return true
end

local function resolve_tank_patrol_point(game, anchor, gd, scatter)
    local ax, ay = M.target_pos(game, anchor)
    local hx, hy = M.target_pos(game, gd.MyHQTrench)
    local ehq = type(gd.AttackTargets) == 'table' and gd.AttackTargets.HQTrench or nil
    local ex, ey = M.target_pos(game, ehq)
    local tx, ty = M.compute_tank_patrol_offset(ax, ay, hx, hy, ex, ey, tonumber(gd.Distance_Capture))
    if tx == nil or ty == nil then
        return nil, nil
    end
    local sx = type(scatter) == 'table' and tonumber(scatter.x) or 0
    local sy = type(scatter) == 'table' and tonumber(scatter.y) or 0
    return tx + sx, ty + sy
end

local function commit_patrol_state(self_beh, trench, dest, idx)
    if trench and type(self_beh) == 'table' then
        self_beh.memorizedDestination = dest
        self_beh.v2PatrolIdx = idx
    end
end

local function clear_stale_patrol_dest(self_beh, clear_stale)
    if clear_stale and type(self_beh) == 'table' then
        self_beh.memorizedDestination = nil
    end
end

local function has_active_delay(self_beh)
    if type(self_beh) ~= 'table' then
        return false
    end
    local dt = tonumber(self_beh.DelayTimer) or 0
    if dt <= 0 then
        return false
    end
    local rem = math.max(0, dt - 1)
    self_beh.DelayTimer = rem
    return rem > 0
end

---Runtime wrapper for stock `CompanyBehaviors.ControlArea.STATE_IDLE.ENTER`.
---Fixes West-only `targetX - Distance_Capture` for defending tanks across both sides and
---rotated fronts, delegating infantry and uncertain geometry straight to stock without
---mutating patrol state before geometry succeeds.
---@param game table?
---@param misc table?
---@param self_beh table?
---@param params table?
---@param orig_fn fun(self: table?, params: table?)
function M.control_area_enter_fixed(game, misc, self_beh, params, orig_fn)
    if type(game) ~= 'table' or type(misc) ~= 'table' or type(params) ~= 'table' then
        return orig_fn(self_beh, params)
    end
    ---@type table?
    local gd = params.GameplayData
    if type(gd) ~= 'table' or not tank_control_area_ready(misc, params, gd) then
        return orig_fn(self_beh, params)
    end
    if not misc.IsObjectValid(params.Company) or not misc.IsObjectValid(params.Target) then
        return
    end
    local prev = ensure_prev_action(gd, params.Company)
    if prev.isAttacking or prev.isAfraid or has_active_delay(self_beh) then
        return
    end
    local anchor, ok_anchor, commit_dest, commit_idx, clear_stale =
        pick_tank_patrol_anchor(game, misc, self_beh, params, gd)
    if not ok_anchor then
        clear_stale_patrol_dest(self_beh, clear_stale)
        return
    end
    local tx, ty = resolve_tank_patrol_point(game, anchor, gd, params.DestinationScatter)
    if tx == nil or ty == nil then
        return orig_fn(self_beh, params)
    end
    commit_patrol_state(self_beh, params.Trench, commit_dest, commit_idx)
    misc.MoveToAdjustedPosition({
        player = gd.AIPlayer,
        company = params.Company,
        x = tx,
        y = ty,
        target = params.Target,
        GameplayData = gd,
    })
end

return M
