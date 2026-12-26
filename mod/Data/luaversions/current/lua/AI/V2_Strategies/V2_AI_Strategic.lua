-- Stateless game-API strategic adapter helpers for Stage 6a + 6b Enemy Commander.
-- Reads TGWStrategicAI / PGGame / PGAI into plain tables (supporting LuaJIT FFI cdata HeatMap)
-- and detects whether C++ accepts or refuses stacking >1 support corps per type/hex.
-- Holds zero module-level state so build-17044257 non-caching Sandbox:restricted_require is safe.

local M = {}

local function num(v, fallback)
    local n = tonumber(v)
    return n == nil and fallback or n
end

-- Accepts Lua tables, LuaJIT FFI cdata (real engine LuaHeatMapData*), and userdata proxies; rejects nil.
---@param v any
---@return boolean
function M.is_indexable(v)
    if v == nil then
        return false
    end
    local t = type(v)
    return t == 'table' or t == 'cdata' or t == 'userdata'
end

---@param ai table
---@param game table?
---@param cfg table
---@return number
function M.estimate_gross_income(ai, game, cfg)
    local base = cfg.default_base_income
    if type(game) == 'table' and type(game.Get_Object_Attribute_Value) == 'function' and ai.AIPlayer then
        local ok, v = pcall(game.Get_Object_Attribute_Value, ai.AIPlayer, 'StrategicResourcesPerTurn')
        if ok and type(v) == 'number' and v > 0 then
            base = v
        end
    end
    local owned = num(ai.TotalOwnedRegions, 0)
    if owned <= 0 then
        owned = cfg.default_owned_regions
    end
    return base + cfg.income_per_region * owned
end

---@param pgai table?
---@param corps_type any
---@param fallback_cost number
---@return number
function M.first_buildable_cost(pgai, corps_type, fallback_cost)
    if
        type(pgai) ~= 'table'
        or type(pgai.AIUtilStrategic_Get_Buildable_Object_List) ~= 'function'
        or type(pgai.AIUtilStrategic_Get_Buildable_Object_List_Count) ~= 'function'
    then
        return fallback_cost
    end
    -- Build-17044257 C++ FFI: _List populates the static buffer whose length _Count then reads.
    local ok_lst, lst = pcall(pgai.AIUtilStrategic_Get_Buildable_Object_List, corps_type)
    if not ok_lst or not M.is_indexable(lst) then
        return fallback_cost
    end
    local ok_cnt, cnt = pcall(pgai.AIUtilStrategic_Get_Buildable_Object_List_Count, corps_type)
    if not ok_cnt or type(cnt) ~= 'number' or cnt <= 0 or lst[0] == nil then
        return fallback_cost
    end
    local c = tonumber(lst[0].BuildCost)
    return (c and c > 0) and c or fallback_cost
end

---@param ai table
---@return table<integer, boolean>
function M.planned_attack_set(ai)
    local set = {}
    if type(ai.AssaultsPlanned) ~= 'table' then
        return set
    end
    for i = 1, #ai.AssaultsPlanned do
        local a = ai.AssaultsPlanned[i]
        if a and a.AttackingRegion ~= nil then
            set[a.AttackingRegion] = true
        end
    end
    return set
end

---@param pgai table?
---@param rid integer
---@param cat any
---@param fallback number?
---@return number
function M.live_corps(pgai, rid, cat, fallback)
    if type(pgai) == 'table' and type(pgai.AIUtilStrategic_Get_Region_Corps_Type_Count) == 'function' then
        local ok, v = pcall(pgai.AIUtilStrategic_Get_Region_Corps_Type_Count, rid, cat)
        if ok and type(v) == 'number' then
            return v
        end
    end
    return num(fallback, 0)
end

local function max_adjacent_enemy_inf(ai, rid)
    local adj_max = 0
    local fronts = ai:Get_Region_Fronts(rid, false)
    if type(fronts) ~= 'table' then
        return 0
    end
    for j = 1, #fronts do
        local e_inf = num(ai.RegionInfantry[fronts[j]], 0)
        if e_inf > adj_max then
            adj_max = e_inf
        end
    end
    return adj_max
end

---@param ai table
---@param def_ratio number
---@return table, table<integer, number>
function M.collect_front_stats(ai, def_ratio)
    local hm_size = num(ai.HeatMapSize, 0)
    local stats = {
        inf_total = 0,
        front_count = 0,
        empty_fronts = 0,
        max_enemy_front = 0,
        sum_enemy_front = 0,
        front_def_need = 0,
    }
    local front_threat = {}
    if hm_size <= 0 or not M.is_indexable(ai.HeatMap) or type(ai.RegionInfantry) ~= 'table' then
        return stats, front_threat
    end
    if next(ai.RegionInfantry) == nil then
        return stats, front_threat
    end
    for i = 0, hm_size - 1 do
        local entry = ai.HeatMap[i]
        if entry and entry.AIOwned then
            local rid = entry.RegionID
            local my_inf = num(ai.RegionInfantry[rid], 0)
            stats.inf_total = stats.inf_total + my_inf
            if entry.FrontLine and not entry.Surrounded then
                stats.front_count = stats.front_count + 1
                if my_inf == 0 then
                    stats.empty_fronts = stats.empty_fronts + 1
                end
                local adj_max = max_adjacent_enemy_inf(ai, rid)
                front_threat[rid] = adj_max
                if adj_max > stats.max_enemy_front then
                    stats.max_enemy_front = adj_max
                end
                stats.sum_enemy_front = stats.sum_enemy_front + adj_max
                stats.front_def_need = stats.front_def_need + math.max(1, math.ceil(adj_max * def_ratio))
            end
        end
    end
    return stats, front_threat
end

local function compact_heat_row(e, prev)
    local rid = e.RegionID
    local owned = e.AIOwned == true
    local fat = num(e.Fatigue, 0)
    local atk = e.AttackedThisTurn == true
    local cur_s = num(e.CurStars, 0)
    local max_s = num(e.MaxStars, 0)
    if not ((owned and (fat > 0 or atk or max_s > cur_s)) or (rid ~= nil and prev[rid] ~= nil)) then
        return nil
    end
    local row = { RegionID = rid }
    if owned then
        row.AIOwned = true
    end
    if fat > 0 then
        row.Fatigue = fat
    end
    if atk then
        row.AttackedThisTurn = true
    end
    if max_s > cur_s then
        row.CurStars = cur_s
        row.MaxStars = max_s
    end
    return row
end

---@param ai table
---@param prev_heat table<integer, number>?
---@return table[]
function M.collect_heatmap_rows(ai, prev_heat)
    local rows = {}
    local hm_size = num(ai.HeatMapSize, 0)
    if hm_size <= 0 or not M.is_indexable(ai.HeatMap) then
        return rows
    end
    local prev = type(prev_heat) == 'table' and prev_heat or {}
    for i = 0, hm_size - 1 do
        local e = ai.HeatMap[i]
        local row = e and compact_heat_row(e, prev) or nil
        if row then
            rows[#rows + 1] = row
        end
    end
    return rows
end

local function get_planned_target_corps(ai, rid)
    if type(ai.AssaultsPlanned) ~= 'table' or not M.is_indexable(ai.HeatMap) then
        return 0, false
    end
    for i = 1, #ai.AssaultsPlanned do
        local a = ai.AssaultsPlanned[i]
        if a and a.AttackingRegion == rid then
            local tidx = ai:GetHeatMapIndexFromRegionID(a.DefendingRegion)
            local tcorps = 0
            if tidx and ai.HeatMap[tidx] then
                tcorps = num(ai.HeatMap[tidx].Corps, 0)
            end
            return tcorps, true
        end
    end
    return 0, false
end

local function scan_adjacent_enemies(ai, pgai, rid)
    if not M.is_indexable(ai.HeatMap) then
        return 0, 0
    end
    local fronts = ai:Get_Region_Fronts(rid, false)
    local max_inf, air = 0, 0
    if type(fronts) ~= 'table' then
        return 0, 0
    end
    for j = 1, #fronts do
        local eid = fronts[j]
        local eidx = ai:GetHeatMapIndexFromRegionID(eid)
        if eidx and ai.HeatMap[eidx] and not ai.HeatMap[eidx].Surrounded then
            local ei = M.live_corps(pgai, eid, ai.TYPE_INFANTRY, ai.RegionInfantry and ai.RegionInfantry[eid])
            if ei > max_inf then
                max_inf = ei
            end
            air = air + M.live_corps(pgai, eid, ai.TYPE_AIRCRAFT, ai.RegionAircraft and ai.RegionAircraft[eid])
        end
    end
    return max_inf, air
end

local function read_existing_structures(pgai, game, rid, rule)
    local slist = pgai.AIUtilStrategic_Get_Region_Structures(rid)
    local scnt = num(pgai.AIUtilStrategic_Get_Region_Structures_Count(rid), 0)
    local existing, completed, ex_names = {}, {}, {}
    if not M.is_indexable(slist) then
        return existing, completed, ex_names, 0
    end
    for j = 0, scnt - 1 do
        local item = slist[j]
        if item then
            local ex_name = game.Char_Ptr_To_LuaString(item.Name, 0)
            local ex_cat = game.Char_Ptr_To_LuaString(item.Category, 0)
            existing[ex_cat] = rule.parse_structure_level(ex_name)
            completed[ex_cat] = item.BuildCompleted == true
            ex_names[ex_cat] = ex_name
        end
    end
    return existing, completed, ex_names, scnt
end

local function build_region_context(ai, pgai, entry, existing, scnt, heat_tbl)
    local rid = entry.RegionID
    local my_inf = M.live_corps(pgai, rid, ai.TYPE_INFANTRY, ai.RegionInfantry and ai.RegionInfantry[rid])
    local my_tanks = M.live_corps(pgai, rid, ai.TYPE_TANK, ai.RegionTanks and ai.RegionTanks[rid])
    local my_arty = M.live_corps(pgai, rid, ai.TYPE_ARTILLERY, ai.RegionArtillery and ai.RegionArtillery[rid])
    local my_air = M.live_corps(pgai, rid, ai.TYPE_AIRCRAFT, ai.RegionAircraft and ai.RegionAircraft[rid])
    local tcorps, is_atk = get_planned_target_corps(ai, rid)
    if is_atk and tcorps <= 0 then
        is_atk = false
    end
    local enemy_max_inf, enemy_air = scan_adjacent_enemies(ai, pgai, rid)
    local conns = type(ai.RegionConnections) == 'table' and ai.RegionConnections[rid] or nil
    return {
        surrounded = entry.Surrounded == true,
        frontline = entry.FrontLine == true,
        my_inf = my_inf,
        my_tanks = my_tanks,
        my_arty = my_arty,
        my_air = my_air,
        total_corps = my_inf + my_tanks + my_arty + my_air,
        planned_target_corps = tcorps,
        is_planned_atk = is_atk,
        enemy_max_inf = enemy_max_inf,
        enemy_air = enemy_air,
        fatigue = num(entry.Fatigue, 0),
        heat = (type(heat_tbl) == 'table' and num(heat_tbl[rid], 0)) or 0,
        stars_lost = math.max(0, num(entry.MaxStars, 0) - num(entry.CurStars, 0)),
        sup_bank = num(ai.StrategicSupplyBalance, 0),
        game_round = num(ai.GameRound, 1),
        conn_cnt = type(conns) == 'table' and #conns or 0,
        existing_count = scnt,
        depot_lvl = num(existing.SupplyDepot, 0),
    }
end

local function offer_is_upgrade_or_new(b_name, b_cat, next_lvl, existing, completed, ex_names)
    local cur_lvl = existing[b_cat]
    if cur_lvl == nil then
        return true
    end
    if completed[b_cat] ~= true then
        return false
    end
    return ex_names[b_cat] ~= b_name and next_lvl > cur_lvl
end

local function append_region_candidates(candidates, ai, pgai, game, entry, rule, cfg, heat_tbl)
    local rid = entry.RegionID
    -- Build-17044257 C++ FFI: _List MUST be called before _Count (matching TGWStrategicAI.lua:1904-1905).
    local blist = pgai.AIUtilStrategic_Get_Buildable_Structure_List(rid)
    local bcnt = num(pgai.AIUtilStrategic_Get_Buildable_Structure_List_Count(rid), 0)
    if bcnt <= 0 or not M.is_indexable(blist) then
        return
    end
    local existing, completed, ex_names, scnt = read_existing_structures(pgai, game, rid, rule)
    local ctx = build_region_context(ai, pgai, entry, existing, scnt, heat_tbl)
    for k = 0, bcnt - 1 do
        local offer = blist[k]
        if offer then
            local b_name = game.Char_Ptr_To_LuaString(offer.Name, 0)
            local b_cat = game.Char_Ptr_To_LuaString(offer.Category, 0)
            local b_cost = num(offer.BuildCost, 0)
            local next_lvl = rule.parse_structure_level(b_name)
            if offer_is_upgrade_or_new(b_name, b_cat, next_lvl, existing, completed, ex_names) then
                ctx.category = b_cat
                ctx.cost = b_cost
                ctx.cur_lvl = num(existing[b_cat], 0)
                ctx.next_lvl = next_lvl
                local score, essential = rule.score_building_candidate(ctx, cfg)
                if score > 0 then
                    candidates[#candidates + 1] = {
                        RegionID = rid,
                        Name = b_name,
                        Category = b_cat,
                        Cost = b_cost,
                        Level = next_lvl,
                        IsUpgrade = existing[b_cat] ~= nil,
                        IsEssential = essential == true,
                        Score = score,
                    }
                end
            end
        end
    end
end

---@param ai table
---@param pgai table
---@param game table
---@param rule table
---@param cfg table
---@param heat_tbl table<integer, number>?
---@return table[]
function M.gather_building_candidates(ai, pgai, game, rule, cfg, heat_tbl)
    local candidates = {}
    local hm_size = num(ai.HeatMapSize, 0)
    if hm_size <= 0 or not M.is_indexable(ai.HeatMap) then
        return candidates
    end
    for i = 0, hm_size - 1 do
        local entry = ai.HeatMap[i]
        if entry and entry.AIOwned and entry.FrontLine and not entry.Surrounded then
            append_region_candidates(candidates, ai, pgai, game, entry, rule, cfg, heat_tbl)
        end
    end
    return candidates
end

---@param ai table
---@param pgai table
---@return table<integer, table>
function M.snapshot_support_counts(ai, pgai)
    local snap = {}
    local hm_size = num(ai.HeatMapSize, 0)
    if hm_size <= 0 or not M.is_indexable(ai.HeatMap) then
        return snap
    end
    local types = { ai.TYPE_TANK, ai.TYPE_ARTILLERY, ai.TYPE_AIRCRAFT }
    for i = 0, hm_size - 1 do
        local e = ai.HeatMap[i]
        if e and e.AIOwned then
            local rid = e.RegionID
            local row = {}
            for t = 1, #types do
                local cat = types[t]
                if cat ~= nil then
                    row[cat] = M.live_corps(pgai, rid, cat, 0)
                end
            end
            snap[rid] = row
        end
    end
    return snap
end

local function support_order_tally(orders, inf_type)
    local inbound, outbound = {}, {}
    for i = 1, #orders do
        local ord = orders[i]
        if ord and ord.Type ~= nil and ord.Type ~= inf_type then
            local ikey = tostring(ord.To) .. ':' .. tostring(ord.Type)
            inbound[ikey] = (inbound[ikey] or 0) + 1
            local okey = tostring(ord.From) .. ':' .. tostring(ord.Type)
            outbound[okey] = (outbound[okey] or 0) + 1
        end
    end
    return inbound, outbound
end

---@param ai table
---@param pgai table
---@param before_snap table<integer, table>
---@return table[]
function M.inspect_support_stack_moves(ai, pgai, before_snap)
    local events = {}
    if type(ai.MovementOrders) ~= 'table' or #ai.MovementOrders == 0 then
        return events
    end
    local inbound, outbound = support_order_tally(ai.MovementOrders, ai.TYPE_INFANTRY)
    local seen = {}
    for i = 1, #ai.MovementOrders do
        local ord = ai.MovementOrders[i]
        if ord and ord.Type ~= nil and ord.Type ~= ai.TYPE_INFANTRY then
            local key = tostring(ord.To) .. ':' .. tostring(ord.Type)
            if not seen[key] and (outbound[key] or 0) == 0 and (inbound[key] or 0) > 0 then
                seen[key] = true
                local row = before_snap[ord.To]
                local before_cnt = row and num(row[ord.Type], 0) or 0
                if before_cnt >= 1 then
                    local after_cnt = M.live_corps(pgai, ord.To, ord.Type, before_cnt)
                    events[#events + 1] = {
                        region = ord.To,
                        corps_type = ord.Type,
                        before = before_cnt,
                        after = after_cnt,
                        accepted = after_cnt > before_cnt,
                    }
                end
            end
        end
    end
    return events
end

return M
