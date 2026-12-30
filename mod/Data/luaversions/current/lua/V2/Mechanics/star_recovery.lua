-- Pure display-only region next-star-back date calculation, wire codec, and panel geometry.
-- Estimates the earliest quiet month from the heat map, not a native countdown.

---@class StarRecoveryRegion
---@field region_id integer
---@field cur_stars integer
---@field max_stars integer
---@field attacked boolean
---@field surrounded boolean

---@class StarRecoveryDisplay
---@field show boolean
---@field reason? 'surrounded'|'missing_instance'
---@field delta integer?
---@field year integer?
---@field month integer?
---@field month_key string?
---@field text_id string?

---@class StarRecoverySnapshot
---@field round integer
---@field year integer
---@field month integer
---@field cleared boolean
---@field regions table<integer, StarRecoveryRegion>

local M = {}

M.MSG_SYNC = 'V2_STAR_RECOVERY_SYNC'
M.MSG_CLEAR = 'V2_STAR_RECOVERY_CLEAR'
M.MSG_REQ = 'V2_STAR_RECOVERY_REQ'

M.TEXT_COMPACT = 'TEXT_V2_STAR_COMPACT'
M.TEXT_FIELD = 'TEXT_V2_STAR_FIELD'
M.TEXT_NEXT_QUIET = 'TEXT_V2_STAR_NEXT_QUIET'
M.TEXT_EARLIEST_QUIET = 'TEXT_V2_STAR_EARLIEST_QUIET'

M.MONTH_KEYS = {
    'TEXT_V2_STAR_MONTH_01',
    'TEXT_V2_STAR_MONTH_02',
    'TEXT_V2_STAR_MONTH_03',
    'TEXT_V2_STAR_MONTH_04',
    'TEXT_V2_STAR_MONTH_05',
    'TEXT_V2_STAR_MONTH_06',
    'TEXT_V2_STAR_MONTH_07',
    'TEXT_V2_STAR_MONTH_08',
    'TEXT_V2_STAR_MONTH_09',
    'TEXT_V2_STAR_MONTH_10',
    'TEXT_V2_STAR_MONTH_11',
    'TEXT_V2_STAR_MONTH_12',
}

M.FALLBACK_MONTHS = {
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
}

local MAX_REGIONS_IN_PAYLOAD = 256
local MAX_STARS = 10

---@param v any
---@param lo integer
---@param hi integer
---@return integer?
local function valid_int(v, lo, hi)
    local n = tonumber(v)
    if type(n) ~= 'number' then
        return nil
    end
    local i = math.floor(n)
    if n ~= i or i < lo or i > hi then
        return nil
    end
    return i
end

---@param year integer
---@param month integer
---@param delta integer
---@return integer?, integer?
function M.advance_months(year, month, delta)
    local y = valid_int(year, 1900, 9999)
    local m = valid_int(month, 1, 12)
    local d = valid_int(delta, 1, 12)
    if not (y and m and d) then
        return nil, nil
    end
    local total = (y * 12) + (m - 1) + d
    local next_year = math.floor(total / 12)
    local next_month = (total % 12) + 1
    return next_year, next_month
end

-- Build 17044257: only these Regions_1916 entries have BOTH initial damage
-- and CountStartingTurnAsAttacked. Values are their Strategic_Regions maxima.
-- P269b: the May heat map can read quiet even though June skips recovery.
local OPENING_MAX = { [19] = 4, [20] = 4, [23] = 4, [33] = 4, [40] = 4, [56] = 3 }

local function recovery_delay(entry, current, maximum, round, year, month, instance)
    if entry.attacked then
        return true
    end
    if round ~= 18 or year ~= 1916 or month ~= 5 then
        return false
    end
    if OPENING_MAX[entry.region_id] ~= maximum or current ~= maximum - 1 then
        return false
    end
    if type(instance) ~= 'string' or instance == '' then
        return nil
    end
    return instance == 'CAMPAIGN_STRATEGIC_ALLIES_01' or instance == 'CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01'
end

---Compute an estimate without changing the heat-map row or its wire format.
---Returns `{ show = false }` whenever full, surrounded, or any input is invalid/unsure.
---@param entry StarRecoveryRegion?
---@param year integer
---@param month integer
---@param round integer?
---@param instance string?
---@return StarRecoveryDisplay
function M.compute_next_star(entry, year, month, round, instance)
    if type(entry) ~= 'table' then
        return { show = false }
    end
    local max_s = valid_int(entry.max_stars, 1, MAX_STARS)
    if not max_s then
        return { show = false }
    end
    local cur_s = valid_int(entry.cur_stars, 0, max_s)
    if not cur_s or cur_s >= max_s then
        return { show = false }
    end
    if type(entry.surrounded) ~= 'boolean' or type(entry.attacked) ~= 'boolean' then
        return { show = false }
    end
    -- Surrounded regions never regenerate stars (and decay after a 1-turn grace period).
    if entry.surrounded then
        return { show = false, reason = 'surrounded' }
    end
    local delayed = recovery_delay(entry, cur_s, max_s, round, year, month, instance)
    if delayed == nil then
        return { show = false, reason = 'missing_instance' }
    end
    local delta = delayed and 2 or 1
    local out_y, out_m = M.advance_months(year, month, delta)
    if not (out_y and out_m) then
        return { show = false }
    end
    return {
        show = true,
        delta = delta,
        year = out_y,
        month = out_m,
        month_key = M.MONTH_KEYS[out_m],
        text_id = delayed and M.TEXT_EARLIEST_QUIET or M.TEXT_NEXT_QUIET,
    }
end

-- Read one native row under one pcall. An unavailable flag is not a quiet month.
---@param heatmap any
---@param index integer
---@return StarRecoveryRegion?
local function extract_damaged_entry(heatmap, index)
    local e = heatmap[index]
    if e == nil then
        return nil
    end
    local rid = valid_int(e.RegionID, 1, 99999)
    local max_s = valid_int(e.MaxStars, 1, MAX_STARS)
    local cur_s = max_s and valid_int(e.CurStars, 0, max_s) or nil
    if not (rid and max_s and cur_s and cur_s < max_s) then
        return nil
    end
    local attacked, surrounded = e.AttackedThisTurn, e.Surrounded
    if type(attacked) ~= 'boolean' or type(surrounded) ~= 'boolean' then
        return nil
    end
    return {
        region_id = rid,
        cur_stars = cur_s,
        max_stars = max_s,
        attacked = attacked,
        surrounded = surrounded,
    }
end

---@param heatmap any
---@param size any
---@param is_indexable_fn? fun(v: any): boolean
---@return StarRecoveryRegion[]
function M.collect_damaged_from_heatmap(heatmap, size, is_indexable_fn)
    local out = {}
    local n = valid_int(size, 1, 512)
    if not n or heatmap == nil then
        return out
    end
    local indexable = is_indexable_fn and is_indexable_fn(heatmap)
        or (type(heatmap) == 'table' or type(heatmap) == 'userdata')
    if not indexable then
        return out
    end
    local seen = {}
    for i = 0, n - 1 do
        local ok, row = pcall(extract_damaged_entry, heatmap, i)
        if ok and row and not seen[row.region_id] then
            seen[row.region_id] = true
            out[#out + 1] = row
        end
    end
    table.sort(out, function(a, b)
        return a.region_id < b.region_id
    end)
    return out
end

---@param round integer
---@return string?
function M.encode_clear(round)
    local r = valid_int(round, 0, 100000)
    if not r then
        return nil
    end
    return 'v1|' .. tostring(r) .. '|0|0|CLEAR'
end

---@param row any
---@return string?
local function encode_row_item(row)
    if type(row) ~= 'table' or type(row.attacked) ~= 'boolean' or type(row.surrounded) ~= 'boolean' then
        return nil
    end
    local rid = valid_int(row.region_id, 1, 99999)
    local max_s = valid_int(row.max_stars, 1, MAX_STARS)
    local cur_s = max_s and valid_int(row.cur_stars, 0, max_s) or nil
    if not (rid and max_s and cur_s and cur_s < max_s) then
        return nil
    end
    return table.concat({
        tostring(rid),
        tostring(cur_s),
        tostring(max_s),
        row.attacked and '1' or '0',
        row.surrounded and '1' or '0',
    }, ':')
end

---@param round integer
---@param year integer
---@param month integer
---@param rows StarRecoveryRegion[]?
---@return string?
function M.encode_snapshot(round, year, month, rows)
    local r = valid_int(round, 1, 100000)
    local y = valid_int(year, 1900, 9999)
    local m = valid_int(month, 1, 12)
    if not (r and y and m) then
        return nil
    end
    local parts = {}
    if type(rows) == 'table' then
        for i = 1, #rows do
            local encoded = encode_row_item(rows[i])
            if encoded and #parts < MAX_REGIONS_IN_PAYLOAD then
                parts[#parts + 1] = encoded
            end
        end
    end
    return table.concat({ 'v1', tostring(r), tostring(y), tostring(m), table.concat(parts, ',') }, '|')
end

---@param item string
---@return StarRecoveryRegion?
local function decode_row_item(item)
    local rid_s, cur_s, max_s, atk_s, sur_s = string.match(item, '^(%d+):(%d+):(%d+):([01]):([01])$')
    if not rid_s then
        return nil
    end
    local rid = valid_int(rid_s, 1, 99999)
    local max_n = valid_int(max_s, 1, MAX_STARS)
    local cur_n = max_n and valid_int(cur_s, 0, max_n) or nil
    if not (rid and max_n and cur_n and cur_n < max_n) then
        return nil
    end
    return {
        region_id = rid,
        cur_stars = cur_n,
        max_stars = max_n,
        attacked = atk_s == '1',
        surrounded = sur_s == '1',
    }
end

---@param body string
---@return table<integer, StarRecoveryRegion>?
local function decode_body_regions(body)
    local regions = {}
    if #body == 0 then
        return regions
    end
    local count = 0
    for item in string.gmatch(body, '([^,]+)') do
        local row = decode_row_item(item)
        if not row or regions[row.region_id] ~= nil or count >= MAX_REGIONS_IN_PAYLOAD then
            return nil
        end
        count = count + 1
        regions[row.region_id] = row
    end
    return regions
end

---@param payload any
---@return StarRecoverySnapshot?
function M.decode_snapshot(payload)
    if type(payload) ~= 'string' or #payload > 8192 then
        return nil
    end
    local ver, r_s, y_s, m_s, body = string.match(payload, '^([^|]+)|(%d+)|(%d+)|(%d+)|(.*)$')
    if ver ~= 'v1' then
        return nil
    end
    if body == 'CLEAR' then
        local r = valid_int(r_s, 0, 100000)
        if not r or y_s ~= '0' or m_s ~= '0' then
            return nil
        end
        return { round = r, year = 0, month = 0, cleared = true, regions = {} }
    end
    local r = valid_int(r_s, 1, 100000)
    local y = valid_int(y_s, 1900, 9999)
    local m = valid_int(m_s, 1, 12)
    if not (r and y and m) then
        return nil
    end
    local regions = decode_body_regions(body)
    if not regions then
        return nil
    end
    return { round = r, year = y, month = m, cleared = false, regions = regions }
end

---@param type_name any
---@return integer?
function M.parse_region_type_id(type_name)
    if type(type_name) ~= 'string' then
        return nil
    end
    local id_s = string.match(string.upper(type_name), '^STRATEGIC_REGION_(%d+)$')
    return valid_int(id_s, 1, 99999)
end

---@param r any
---@return boolean
function M.valid_rect(r)
    return type(r) == 'table'
        and type(r.x) == 'number'
        and type(r.y) == 'number'
        and type(r.width) == 'number'
        and type(r.height) == 'number'
        and r.width > 0
        and r.height > 0
end

---@param a table
---@param b table
---@return boolean
local function rects_overlap(a, b)
    local eps = 0.0005
    return (a.x < (b.x + b.width - eps))
        and ((a.x + a.width - eps) > b.x)
        and (a.y < (b.y + b.height - eps))
        and ((a.y + a.height - eps) > b.y)
end

---@param cand table
---@param outer table
---@param obstacles table[]?
---@return boolean
local function rect_fits_cleanly(cand, outer, obstacles)
    if not M.valid_rect(cand) then
        return false
    end
    local eps = 0.0005
    if
        cand.x < outer.x - eps
        or cand.y < outer.y - eps
        or (cand.x + cand.width) > (outer.x + outer.width + eps)
        or (cand.y + cand.height) > (outer.y + outer.height + eps)
    then
        return false
    end
    if type(obstacles) == 'table' then
        for i = 1, #obstacles do
            local obs = obstacles[i]
            if M.valid_rect(obs) and rects_overlap(cand, obs) then
                return false
            end
        end
    end
    return true
end

-- A distant morale/supply group can block the full-width header without touching the
-- stars. Use only the contiguous space beside them, never a gap beyond another badge.
local function short_slot(info, slot, gap, obstacles)
    slot.compact = true
    for _, obs in ipairs(type(obstacles) == 'table' and obstacles or {}) do
        if M.valid_rect(obs) and rects_overlap(slot, obs) then
            slot.width = obs.x - slot.x - gap
        end
    end
    if slot.width >= 0.08 and rect_fits_cleanly(slot, info, obstacles) then
        return slot
    end
    return nil
end

---Choose a clean single-line world rect inside `info_wb` near `stars_wb` that does not overlap
---any measured stock widget rect. Returns `nil` (fail closed hidden) if no clear slot fits.
---@param info_wb table?
---@param stars_wb table?
---@param obstacles table[]?
---@return table?
function M.choose_label_rect(info_wb, stars_wb, obstacles)
    if not info_wb or not stars_wb or not M.valid_rect(info_wb) or not M.valid_rect(stars_wb) then
        return nil
    end
    local pad_x = math.min(0.008, info_wb.width * 0.03)
    local gap = 0.003
    local min_w = math.min(0.10, info_wb.width * 0.42)
    -- P264b: a 20px clone cut through the date at 720p. Fit the complete
    -- text line, not just the height of the star icons. Reject collisions as before.
    local line_h = 0.036
    local right_edge = info_wb.x + info_wb.width - pad_x
    local left_edge = info_wb.x + pad_x
    local full_w = right_edge - left_edge

    local candidates = {}
    -- 1. Right of Stars_Group on the same vertical band.
    local rx = stars_wb.x + stars_wb.width + gap
    local ry = math.max(info_wb.y, stars_wb.y + (stars_wb.height - line_h) * 0.5)
    if (right_edge - rx) >= min_w then
        candidates[#candidates + 1] = {
            x = rx,
            y = ry,
            width = right_edge - rx,
            height = line_h,
        }
    end
    -- 2. Directly below Stars_Group across the panel header width.
    if full_w >= min_w then
        candidates[#candidates + 1] = {
            x = left_edge,
            y = stars_wb.y + stars_wb.height + gap,
            width = full_w,
            height = line_h,
        }
    end
    -- 3. Directly above Stars_Group across the panel header width.
    if full_w >= min_w then
        candidates[#candidates + 1] = {
            x = left_edge,
            y = stars_wb.y - line_h - gap,
            width = full_w,
            height = line_h,
        }
    end
    for i = 1, #candidates do
        if rect_fits_cleanly(candidates[i], info_wb, obstacles) then
            return candidates[i]
        end
    end
    local slot = { x = rx, y = ry, width = right_edge - rx, height = line_h }
    return short_slot(info_wb, slot, gap, obstacles)
end

return M
