-- Pure Battle Scars area-memory engine (zero engine calls, zero host/file globals).
-- Stores compact 16-bit per-cell battlefield memory on a 1,600 u lattice that divides both
-- Deep Front shifts evenly (22,400 u = 14 rows; 19,200 u = 12 rows). Enforces carry.lua:452-454
-- render bounds, per-field fault isolation, historical grave placement (rear/own trenches or
-- former no man's land only once front_passed), and FIFO eviction for permanent in-battle marks.
---@class ScarCell
---@field shell integer
---@field wood integer
---@field dead integer
---@field fresh integer
---@field bias integer
---@field quiet integer
---@field scrub integer

---@class ScarGrid
---@field region integer
---@field depth integer
---@field frame string
---@field cols integer
---@field rows integer
---@field x_origin number
---@field y_origin number
---@field clear_x number
---@field clear_y number
---@field advance integer
---@field world_row_offset integer
---@field battles integer
---@field last_month integer
---@field era integer
---@field baked_baseline integer
---@field front_passed boolean
---@field cells table<string, ScarCell>

---@class ScarBook
---@field version integer
---@field fields table<string, ScarGrid>
---@field deliveries? table<string, string>

---@class ScarPlacementItem
---@field kind string
---@field material? string
---@field x number
---@field y number
---@field angle integer
---@field size? integer
---@field stage? integer
---@field scrub? integer
---@field c integer
---@field r integer

---@class ScarPlan
---@field patches ScarPlacementItem[]
---@field craters ScarPlacementItem[]
---@field woods ScarPlacementItem[]
---@field remains ScarPlacementItem[]
---@field graves ScarPlacementItem[]
---@field debris ScarPlacementItem[]
---@field wrecks ScarPlacementItem[]

---@class ScarDecalRing
---@field limit integer
---@field head integer
---@field count integer
---@field evicted integer
---@field items table<integer, table>

---@class V2ScarsState: V2RuleState
---@field book? table

---@class V2ScarsEvent: V2Event
---@field payload? table

---@class V2ScarsRule: V2Rule
local scars = {
    id = 'scars',
    version = 1,
    events = {
        scars_battle = true,
        scars_close = true,
        scars_age = true,
        scars_shift = true,
        scars_year = true,
        scars_seed = true,
    },
}

local function is_finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < math.huge
end

local function clamp_int(v, lo, hi)
    local num = tonumber(v)
    if not num or not is_finite(num) then
        return lo
    end
    local n = math.floor(num)
    if n < lo then
        return lo
    end
    if n > hi then
        return hi
    end
    return n
end

local function parse_int_range(raw, lo, hi)
    if type(raw) ~= 'string' or not raw:match('^%-?%d+$') then
        return nil
    end
    local n = tonumber(raw)
    if not n or not is_finite(n) or n ~= math.floor(n) or n < lo or n > hi then
        return nil
    end
    return math.floor(n)
end

local function cell_key(c, r)
    return c .. ',' .. r
end

local function parse_cell_key(key)
    local cs, rs = tostring(key):match('^(%d+),(%d+)$')
    if not cs or not rs then
        return nil, nil
    end
    return tonumber(cs), tonumber(rs)
end

local function is_empty_cell(cell)
    return cell.shell == 0 and cell.wood == 0 and cell.dead == 0 and cell.scrub == 0
end

local function copy_cell(cell)
    return {
        shell = cell.shell,
        wood = cell.wood,
        dead = cell.dead,
        fresh = cell.fresh,
        bias = cell.bias,
        quiet = cell.quiet,
        scrub = cell.scrub,
    }
end

-- Pure Lua 5.1 deterministic 32-bit FNV-1a checksum (no bit library required).
local function fnv1a_hex(text)
    local hash = 2166136261
    for i = 1, #text do
        local byte = text:byte(i)
        -- Pure-Lua XOR of low 8 bits with hash.
        local low = hash % 256
        local high = hash - low
        local x, p = 0, 1
        local a, b = low, byte
        for _ = 1, 8 do
            local ra, rb = a % 2, b % 2
            if ra ~= rb then
                x = x + p
            end
            a, b, p = math.floor((a - ra) / 2), math.floor((b - rb) / 2), p * 2
        end
        hash = high + x
        -- Multiply by FNV prime 16777619 modulo 2^32 using 16-bit split to stay exact in IEEE 754 doubles.
        local h_lo = hash % 65536
        local h_hi = (hash - h_lo) / 65536
        local p_lo = 16777619 % 65536
        local p_hi = (16777619 - p_lo) / 65536
        local mid = (h_lo * p_hi + h_hi * p_lo) % 65536
        hash = (h_lo * p_lo + mid * 65536) % 4294967296
    end
    return string.format('%08x', hash)
end

-- Deterministic LCG seeded per (campaign_seed, region, col, world_row).
local function make_rng(seed, region, col, world_row)
    local s = math.abs(math.floor(seed * 131 + region * 4099 + col * 65537 + world_row * 104729)) % 2147483647
    if s == 0 then
        s = 1234567
    end
    return function()
        s = (s * 48271) % 2147483647
        return s / 2147483647
    end
end

---Format the canonical storage key for one battlefield.
---@param region integer
---@param depth integer
---@return string
function scars.address(region, depth)
    return tostring(region) .. ':' .. tostring(depth)
end

---Format the KV mailbox key for one battlefield.
---@param region integer
---@param depth integer
---@param data ScarsData
---@return string
function scars.kv_key(region, depth, data)
    return data.kv_prefix .. '.' .. tostring(region) .. '.' .. tostring(depth)
end

---Pack a cell table into a 16-bit unsigned integer (shell:3 wood:2 dead:2 fresh:2 bias:2 quiet:4 scrub:1).
---@param cell ScarCell
---@return integer
function scars.pack_cell(cell)
    local shell = clamp_int(cell.shell, 0, 7)
    local wood = clamp_int(cell.wood, 0, 3)
    local dead = clamp_int(cell.dead, 0, 3)
    local fresh = clamp_int(cell.fresh, 0, 3)
    local bias = clamp_int(cell.bias, 0, 3)
    local quiet = clamp_int(cell.quiet, 0, 15)
    local scrub = clamp_int(cell.scrub, 0, 1)
    return shell + wood * 8 + dead * 32 + fresh * 128 + bias * 512 + quiet * 2048 + scrub * 32768
end

---Unpack a 16-bit unsigned integer into a ScarCell table.
---@param word integer
---@return ScarCell
function scars.unpack_cell(word)
    local w = clamp_int(word, 0, 65535)
    local shell = w % 8
    w = math.floor((w - shell) / 8)
    local wood = w % 4
    w = math.floor((w - wood) / 4)
    local dead = w % 4
    w = math.floor((w - dead) / 4)
    local fresh = w % 4
    w = math.floor((w - fresh) / 4)
    local bias = w % 4
    w = math.floor((w - bias) / 4)
    local quiet = w % 16
    local scrub = math.floor((w - quiet) / 16) % 2
    return {
        shell = shell,
        wood = wood,
        dead = dead,
        fresh = fresh,
        bias = bias,
        quiet = quiet,
        scrub = scrub,
    }
end

---Create an empty ScarGrid bounded by the named carry.lua frame specification.
---@param region integer
---@param depth integer
---@param frame_name string
---@param data ScarsData
---@param opts? table
---@return ScarGrid?
---@return string?
function scars.new_grid(region, depth, frame_name, data, opts)
    local frame = data.frames[frame_name]
    if not frame then
        return nil, 'unknown_frame'
    end
    local cfg = type(opts) == 'table' and opts or {}
    local cols = math.ceil((frame.half_x * 2) / data.cell_size)
    local rows = math.ceil((frame.half_y * 2) / data.cell_size)
    return {
        region = clamp_int(region, 1, 999),
        depth = clamp_int(depth, 0, 9),
        frame = frame_name,
        cols = cols,
        rows = rows,
        x_origin = -frame.half_x,
        y_origin = -frame.half_y,
        clear_x = frame.clear_x,
        clear_y = frame.clear_y,
        advance = frame.shift_rows * data.cell_size,
        world_row_offset = clamp_int(cfg.world_row_offset or 0, -256, 256),
        battles = clamp_int(cfg.battles or 0, 0, 255),
        last_month = clamp_int(cfg.last_month or 0, 0, 255),
        era = clamp_int(cfg.era or 1914, 1914, 1918),
        baked_baseline = clamp_int(cfg.baked_baseline or 0, 0, 2),
        front_passed = cfg.front_passed == true,
        cells = {},
    },
        nil
end

---Check whether world coordinates lie strictly inside the carry.lua:452-454 render bounds.
---@param grid ScarGrid
---@param x number
---@param y number
---@return boolean
function scars.in_render_bounds(grid, x, y)
    if type(x) ~= 'number' or type(y) ~= 'number' then
        return false
    end
    return math.abs(x) <= grid.clear_x and math.abs(y) <= grid.clear_y
end

---Map world (x, y) to 0-based (col, row) inside the grid, or nil if outside.
---@param grid ScarGrid
---@param x number
---@param y number
---@param data ScarsData
---@return integer?
---@return integer?
function scars.world_to_cell(grid, x, y, data)
    if not is_finite(x) or not is_finite(y) then
        return nil, nil
    end
    local c = math.floor((x - grid.x_origin) / data.cell_size)
    local r = math.floor((y - grid.y_origin) / data.cell_size)
    if not (c >= 0 and c < grid.cols and r >= 0 and r < grid.rows) then
        return nil, nil
    end
    return c, r
end

---Return the world-coordinate center of cell (col, row).
---@param grid ScarGrid
---@param c integer
---@param r integer
---@param data ScarsData
---@return number
---@return number
function scars.cell_center(grid, c, r, data)
    return grid.x_origin + (c + 0.5) * data.cell_size, grid.y_origin + (r + 0.5) * data.cell_size
end

local function ensure_cell(grid, c, r)
    local key = cell_key(c, r)
    local cell = grid.cells[key]
    if not cell then
        cell = { shell = 0, wood = 0, dead = 0, fresh = 0, bias = 0, quiet = 0, scrub = 0 }
        grid.cells[key] = cell
    end
    return cell
end

local function tier_from_score(score, t1, t2, t3)
    if score >= t3 then
        return 3
    end
    if score >= t2 then
        return 2
    end
    if score >= t1 then
        return 1
    end
    return 0
end

local function positive_amount(raw)
    if raw == nil then
        return 1
    end
    local n = tonumber(raw)
    if not is_finite(n) or n <= 0 then
        return nil
    end
    return n
end

local function accumulate_impacts(grid, impacts, data)
    local hits, wood_hits = {}, {}
    for i = 1, #(impacts or {}) do
        local ev = impacts[i]
        local w = type(ev) == 'table' and positive_amount(ev.weight) or nil
        if w then
            local c, r = scars.world_to_cell(grid, ev.x, ev.y, data)
            if c and r then
                local k = cell_key(c, r)
                hits[k] = (hits[k] or 0) + w
                if ev.in_wood then
                    wood_hits[k] = (wood_hits[k] or 0) + w
                end
            end
        end
    end
    return hits, wood_hits
end

local function accumulate_deaths(grid, deaths, data)
    local counts, f1, f2 = {}, {}, {}
    for i = 1, #(deaths or {}) do
        local ev = deaths[i]
        local n = type(ev) == 'table' and positive_amount(ev.count) or nil
        if n then
            local c, r = scars.world_to_cell(grid, ev.x, ev.y, data)
            if c and r then
                local k = cell_key(c, r)
                counts[k] = (counts[k] or 0) + n
                if ev.side == 'F1' then
                    f1[k] = (f1[k] or 0) + n
                elseif ev.side == 'F2' then
                    f2[k] = (f2[k] or 0) + n
                end
            end
        end
    end
    return counts, f1, f2
end

local function merge_bias(prior, c1, c2)
    local incoming = 0
    if c1 > 0 and c2 > 0 then
        incoming = 3
    elseif c1 > 0 then
        incoming = 1
    elseif c2 > 0 then
        incoming = 2
    end
    if incoming == 0 then
        return prior
    end
    if prior == 0 or prior == incoming then
        return incoming
    end
    return 3
end

local function apply_cell_battle_delta(cell, h, wh, d, c1, c2, data)
    if h > 0 then
        local add_shell = tier_from_score(h, 1, 5, 12)
        if add_shell > 0 then
            cell.shell = clamp_int(cell.shell + add_shell, 0, data.max_shell)
            cell.fresh = 3
            cell.quiet = 0
            cell.scrub = 0
        end
    end
    if wh > 0 then
        local add_wood = tier_from_score(wh, 2, 6, 12)
        if add_wood > 0 then
            cell.wood = clamp_int(math.max(cell.wood, cell.wood + add_wood), 0, data.max_wood)
            cell.scrub = 0
        end
    end
    if d > 0 then
        local add_dead = tier_from_score(d, 1, 4, 10)
        if add_dead > 0 then
            cell.dead = clamp_int(math.max(cell.dead, add_dead), 0, data.max_dead)
            cell.fresh = 3
            cell.quiet = 0
            cell.bias = merge_bias(cell.bias, c1, c2)
        end
    end
end

local function collect_touched(hits, dcounts)
    local touched = {}
    for k in pairs(hits) do
        touched[k] = true
    end
    for k in pairs(dcounts) do
        touched[k] = true
    end
    return touched
end

---Merge one battle's shell impacts and deaths into a ScarGrid (returns a new grid copy).
---@param grid ScarGrid
---@param impacts table[]
---@param deaths table[]
---@param data ScarsData
---@param opts? table
---@return ScarGrid
function scars.record_battle(grid, impacts, deaths, data, opts)
    local cfg = type(opts) == 'table' and opts or {}
    local out = scars.copy_grid(grid)
    local hits, wood_hits = accumulate_impacts(out, impacts, data)
    local dcounts, f1, f2 = accumulate_deaths(out, deaths, data)
    for k in pairs(collect_touched(hits, dcounts)) do
        local c, r = parse_cell_key(k)
        if c and r then
            local cell = ensure_cell(out, c, r)
            apply_cell_battle_delta(
                cell,
                hits[k] or 0,
                wood_hits[k] or 0,
                dcounts[k] or 0,
                f1[k] or 0,
                f2[k] or 0,
                data
            )
            if is_empty_cell(cell) then
                out.cells[k] = nil
            end
        end
    end
    out.battles = clamp_int(out.battles + 1, 0, 255)
    if cfg.month ~= nil then
        out.last_month = clamp_int(cfg.month, 0, 255)
    end
    if cfg.front_passed == true then
        out.front_passed = true
    end
    return out
end

---Return a deep copy of a ScarGrid.
---@param grid ScarGrid
---@return ScarGrid
function scars.copy_grid(grid)
    local cells = {}
    for k, cell in pairs(grid.cells) do
        if not is_empty_cell(cell) then
            cells[k] = copy_cell(cell)
        end
    end
    return {
        region = grid.region,
        depth = grid.depth,
        frame = grid.frame,
        cols = grid.cols,
        rows = grid.rows,
        x_origin = grid.x_origin,
        y_origin = grid.y_origin,
        clear_x = grid.clear_x,
        clear_y = grid.clear_y,
        advance = grid.advance,
        world_row_offset = grid.world_row_offset,
        battles = grid.battles,
        last_month = grid.last_month,
        era = grid.era,
        baked_baseline = grid.baked_baseline,
        front_passed = grid.front_passed == true,
        cells = cells,
    }
end

local function age_cell(cell, months, season, data)
    local prev_quiet = cell.quiet
    cell.quiet = clamp_int(prev_quiet + months, 0, data.max_quiet)
    if cell.quiet >= 12 then
        cell.fresh = 0
    elseif cell.quiet >= 5 then
        cell.fresh = 1
    elseif cell.quiet >= 2 then
        cell.fresh = 2
    end
    -- Apply 12-month shell softening only once when crossing < 12 -> >= 12 so heavy shelling
    -- settles at floor 2 and monthly calls match multi-month calls additively.
    if prev_quiet < 12 and cell.quiet >= 12 and cell.shell > 0 then
        if cell.shell <= 2 then
            cell.shell = 0
        else
            cell.shell = math.max(2, cell.shell - 1)
        end
    end
    if cell.quiet >= 10 and cell.wood >= 2 and (season == 'Summer' or season == 'Spring') then
        cell.scrub = 1
    end
end

---Age all cells by elapsed quiet months and season (never revives living wood canopy).
---@param grid ScarGrid
---@param months integer
---@param season string
---@param data ScarsData
---@return ScarGrid
function scars.age_grid(grid, months, season, data)
    local out = scars.copy_grid(grid)
    local step = clamp_int(months, 0, 240)
    if step <= 0 then
        return out
    end
    for k, cell in pairs(out.cells) do
        age_cell(cell, step, season, data)
        if is_empty_cell(cell) then
            out.cells[k] = nil
        end
    end
    out.last_month = clamp_int(out.last_month + step, 0, 255)
    return out
end

local function clear_overlap_rows(out, row_delta, src_rows)
    for k in pairs(out.cells) do
        local _, r = parse_cell_key(k)
        if r then
            local sr = r + row_delta
            if sr >= 0 and sr < src_rows then
                out.cells[k] = nil
            end
        end
    end
end

local function validate_existing_shift(existing, region, depth, frame, expected_offset)
    return existing.region == region
        and existing.depth == depth
        and existing.frame == frame
        and existing.world_row_offset == expected_offset
end

---Shift scars onto an adjacent battlefield by exact signed +-22400 or +-19200 overlap.
---Refuses transfer on any geographic, region, depth, frame, shift, or offset mismatch.
---@param src ScarGrid
---@param target_region integer
---@param target_depth integer
---@param target_frame string
---@param signed_shift_u integer
---@param data ScarsData
---@param existing_target? ScarGrid
---@return ScarGrid?
---@return string?
function scars.shift_grid(src, target_region, target_depth, target_frame, signed_shift_u, data, existing_target)
    if src.region ~= target_region then
        return nil, 'geo_mismatch_region'
    end
    if math.abs(target_depth - src.depth) ~= 1 then
        return nil, 'geo_mismatch_depth'
    end
    if src.frame ~= target_frame then
        return nil, 'geo_mismatch_frame'
    end
    if math.abs(signed_shift_u) ~= src.advance or (signed_shift_u % data.cell_size) ~= 0 then
        return nil, 'geo_mismatch_shift'
    end
    local row_delta = math.floor(signed_shift_u / data.cell_size)
    local expected_offset = src.world_row_offset + row_delta
    local out, err
    if existing_target then
        if
            not validate_existing_shift(
                existing_target,
                target_region,
                target_depth,
                target_frame,
                expected_offset
            )
        then
            return nil, 'geo_mismatch_existing'
        end
        out = scars.copy_grid(existing_target)
        clear_overlap_rows(out, row_delta, src.rows)
    else
        out, err = scars.new_grid(target_region, target_depth, target_frame, data, {
            world_row_offset = expected_offset,
            era = src.era,
            last_month = src.last_month,
            front_passed = true,
        })
        if not out then
            return nil, err
        end
    end
    out.front_passed = true
    for k, cell in pairs(src.cells) do
        local c, r = parse_cell_key(k)
        if c and r then
            local nr = r - row_delta
            if nr >= 0 and nr < out.rows then
                out.cells[cell_key(c, nr)] = copy_cell(cell)
            end
        end
    end
    return out, nil
end

---Transition a ScarGrid to a new war-year version without reviving woods or doubling craters.
---@param grid ScarGrid
---@param new_era integer
---@param baked_baseline integer
---@return ScarGrid
function scars.transition_year(grid, new_era, baked_baseline)
    local out = scars.copy_grid(grid)
    out.era = clamp_int(new_era, 1914, 1918)
    out.baked_baseline = clamp_int(baked_baseline, 0, 2)
    return out
end

---Apply light historical starting damage on empty late-start Depth-1 fronts only.
---@param grid ScarGrid
---@param start_year integer
---@param data ScarsData
---@return ScarGrid
function scars.apply_historical_seed(grid, start_year, data)
    local out = scars.copy_grid(grid)
    if out.battles > 0 or next(out.cells) ~= nil or out.depth ~= 1 then
        return out
    end
    local by_year = data.historical_seeds[start_year]
    local seed_cells = by_year and by_year[out.region] or nil
    if not seed_cells then
        return out
    end
    for i = 1, #seed_cells do
        local s = seed_cells[i]
        if s.c >= 0 and s.c < out.cols and s.r >= 0 and s.r < out.rows then
            out.cells[cell_key(s.c, s.r)] = {
                shell = clamp_int(s.shell, 0, 3),
                wood = clamp_int(s.wood, 0, 2),
                dead = clamp_int(s.dead, 0, 1),
                fresh = 2,
                bias = 0,
                quiet = 2,
                scrub = 0,
            }
        end
    end
    out.era = clamp_int(start_year, 1914, 1918)
    return out
end

---Encode one ScarGrid into a compact checksummed ASCII packet string.
---@param grid ScarGrid
---@param data ScarsData
---@return string?
---@return string?
function scars.encode_grid(grid, data)
    local list = {}
    for k, cell in pairs(grid.cells) do
        local c, r = parse_cell_key(k)
        if c and r and not is_empty_cell(cell) then
            list[#list + 1] = { c = c, r = r, w = scars.pack_cell(cell) }
        end
    end
    table.sort(list, function(a, b)
        return a.r < b.r or (a.r == b.r and a.c < b.c)
    end)
    if #list > data.max_cells_per_field then
        return nil, 'too_many_cells'
    end
    local hex = {}
    for i = 1, #list do
        local item = list[i]
        hex[i] = string.format('%02x%02x%04x', item.c, item.r, item.w)
    end
    local body = table.concat({
        'SCAR1',
        tostring(grid.region),
        tostring(grid.depth),
        grid.frame,
        tostring(grid.world_row_offset),
        tostring(grid.battles),
        tostring(grid.last_month),
        tostring(grid.era),
        tostring(grid.baked_baseline),
        grid.front_passed and '1' or '0',
        tostring(#list),
        table.concat(hex),
    }, ':')
    local packet = body .. ':' .. fnv1a_hex(body)
    if #packet > data.max_packet_bytes then
        return nil, 'packet_too_large'
    end
    return packet, nil
end

local function parse_header_fields(body)
    local p = {}
    for part in (body .. ':'):gmatch('([^:]*):') do
        p[#p + 1] = part
    end
    if #p ~= 12 or p[1] ~= 'SCAR1' then
        return nil
    end
    return p
end

local function decode_hex_cells(grid, hex_str, count)
    if type(hex_str) ~= 'string' or #hex_str ~= count * 8 or not hex_str:match('^[0-9a-f]*$') then
        return false
    end
    for i = 1, count do
        local off = (i - 1) * 8 + 1
        local c = tonumber(hex_str:sub(off, off + 1), 16)
        local r = tonumber(hex_str:sub(off + 2, off + 3), 16)
        local w = tonumber(hex_str:sub(off + 4, off + 7), 16)
        if
            not (
                c
                and r
                and w
                and c >= 0
                and c < grid.cols
                and r >= 0
                and r < grid.rows
                and w >= 0
                and w <= 65535
            )
        then
            return false
        end
        local cell = scars.unpack_cell(w)
        if not is_empty_cell(cell) then
            grid.cells[cell_key(c, r)] = cell
        end
    end
    return true
end

local function parse_grid_meta(p, data)
    local region = parse_int_range(p[2], 1, 999)
    local depth = parse_int_range(p[3], 0, 9)
    local world_row_offset = parse_int_range(p[5], -256, 256)
    local battles = parse_int_range(p[6], 0, 255)
    local last_month = parse_int_range(p[7], 0, 255)
    local era = parse_int_range(p[8], 1914, 1918)
    local baked = parse_int_range(p[9], 0, 2)
    local count = parse_int_range(p[11], 0, data.max_cells_per_field)
    if not (region and depth and world_row_offset and battles and last_month and era and baked and count) then
        return nil
    end
    if p[10] ~= '0' and p[10] ~= '1' then
        return nil
    end
    return {
        region = region,
        depth = depth,
        frame = p[4],
        world_row_offset = world_row_offset,
        battles = battles,
        last_month = last_month,
        era = era,
        baked_baseline = baked,
        front_passed = p[10] == '1',
        count = count,
    }
end

---Decode and validate one SCAR1 packet string; returns nil, reason on any corruption.
---@param packet string
---@param data ScarsData
---@return ScarGrid?
---@return string?
function scars.decode_grid(packet, data)
    if type(packet) ~= 'string' or #packet > data.max_packet_bytes then
        return nil, 'bad_packet'
    end
    local body, sum = packet:match('^(.*):([0-9a-f]+)$')
    if not body or not sum or #sum ~= 8 or fnv1a_hex(body) ~= sum then
        return nil, 'bad_checksum'
    end
    local p = parse_header_fields(body)
    if not p then
        return nil, 'bad_header'
    end
    local meta = parse_grid_meta(p, data)
    if not meta then
        return nil, 'bad_counts'
    end
    local grid, err = scars.new_grid(meta.region, meta.depth, meta.frame, data, meta)
    if not grid then
        return nil, err
    end
    if not decode_hex_cells(grid, p[12], meta.count) then
        return nil, 'bad_cells'
    end
    return grid, nil
end

local function split_save_chunks(packet, max_chunk)
    local chunks = {}
    local pos = 1
    while pos <= #packet do
        chunks[#chunks + 1] = packet:sub(pos, pos + max_chunk - 1)
        pos = pos + max_chunk
    end
    return chunks
end

local function join_save_chunks(raw, max_chunk)
    if type(raw) ~= 'table' or #raw < 1 then
        return nil, 'bad_chunks'
    end
    local count = 0
    for k in pairs(raw) do
        if type(k) ~= 'number' or k < 1 or k > #raw or k ~= math.floor(k) then
            return nil, 'bad_chunks'
        end
        count = count + 1
    end
    if count ~= #raw then
        return nil, 'bad_chunks'
    end
    for i = 1, #raw do
        local chunk = raw[i]
        if type(chunk) ~= 'string' or #chunk < 1 or #chunk > max_chunk or chunk:find('%z') then
            return nil, 'bad_chunks'
        end
    end
    return table.concat(raw), nil
end

local function sorted_field_keys(fields)
    local keys = {}
    for addr in pairs(fields) do
        if type(addr) == 'string' then
            keys[#keys + 1] = addr
        end
    end
    table.sort(keys)
    return keys
end

local function valid_delivery_id(id)
    return type(id) == 'string' and #id >= 1 and #id <= 64 and not id:find('%z')
end

local function load_deliveries(saved, data)
    local out = {}
    if type(saved.deliveries) ~= 'table' then
        return out
    end
    local keys = sorted_field_keys(saved.deliveries)
    local kept = 0
    for i = 1, #keys do
        local addr = keys[i]
        local id = saved.deliveries[addr]
        if kept < data.max_fields and valid_delivery_id(id) then
            out[addr] = id
            kept = kept + 1
        end
    end
    return out
end

---Open a saved scars book with per-field fault isolation (bad field dropped, neighbors kept).
---Old saves with saved == nil (or without deliveries) open cleanly as an empty/compatible book.
---@param saved? table
---@param data ScarsData
---@param on_drop? fun(addr: string, reason: string)
---@return ScarBook
function scars.open_book(saved, data, on_drop)
    local book = { version = data.version, fields = {}, deliveries = {} }
    if type(saved) ~= 'table' or saved.version ~= data.version or type(saved.fields) ~= 'table' then
        return book
    end
    local max_chunk = data.save_chunk_bytes or 120
    local keys = sorted_field_keys(saved.fields)
    local kept = 0
    for i = 1, #keys do
        local addr = keys[i]
        if kept >= data.max_fields then
            if type(on_drop) == 'function' then
                pcall(on_drop, addr, 'cap_exceeded')
            end
        else
            local packet, chunk_err = join_save_chunks(saved.fields[addr], max_chunk)
            local grid, why
            if packet then
                grid, why = scars.decode_grid(packet, data)
            else
                why = chunk_err
            end
            if grid and scars.address(grid.region, grid.depth) == addr then
                book.fields[addr] = grid
                kept = kept + 1
            elseif type(on_drop) == 'function' then
                pcall(on_drop, addr, why or 'addr_mismatch')
            end
        end
    end
    book.deliveries = load_deliveries(saved, data)
    return book
end

local function decode_closing_incoming(incoming, data)
    if type(incoming) == 'string' then
        return scars.decode_grid(incoming, data)
    end
    if type(incoming) == 'table' and type(incoming.cells) == 'table' then
        local packet, err = scars.encode_grid(incoming, data)
        if not packet then
            return nil, err
        end
        return scars.decode_grid(packet, data)
    end
    return nil, 'bad_incoming'
end

---Apply one tactical closing record (packet or ScarGrid) for the actual (region, depth).
---Never refuses on battle_count; zeros stale damage when a valid closing record is empty;
---ignores duplicate delivery_id; refuses mismatched (region, depth) or corrupt records safely.
---@param book ScarBook
---@param region integer
---@param depth integer
---@param incoming string|ScarGrid
---@param delivery_id? string
---@param data ScarsData
---@return boolean
---@return string
function scars.apply_closing_record(book, region, depth, incoming, delivery_id, data)
    if
        type(book) ~= 'table'
        or type(book.fields) ~= 'table'
        or not is_finite(region)
        or not is_finite(depth)
    then
        return false, 'bad_target'
    end
    local r_id, d_id = math.floor(region), math.floor(depth)
    local addr = scars.address(r_id, d_id)
    book.deliveries = type(book.deliveries) == 'table' and book.deliveries or {}
    if valid_delivery_id(delivery_id) and book.deliveries[addr] == delivery_id then
        return false, 'duplicate'
    end
    local grid, why = decode_closing_incoming(incoming, data)
    if not grid then
        return false, why or 'bad_incoming'
    end
    if grid.region ~= r_id or grid.depth ~= d_id then
        return false, 'addr_mismatch'
    end
    if valid_delivery_id(delivery_id) then
        book.deliveries[addr] = delivery_id
    end
    if next(grid.cells) == nil then
        book.fields[addr] = nil
        return true, 'cleared'
    end
    book.fields[addr] = grid
    return true, 'applied'
end

---Return the last closing ScarGrid for the actual (region, depth), ignoring battle_count.
---Returns nil (clean stock ground fallback) when absent or unreadable.
---@param book? ScarBook
---@param region integer
---@param depth integer
---@return ScarGrid?
function scars.resolve_field(book, region, depth)
    if type(book) ~= 'table' or type(book.fields) ~= 'table' then
        return nil
    end
    if not is_finite(region) or not is_finite(depth) then
        return nil
    end
    local r_id, d_id = math.floor(region), math.floor(depth)
    local grid = book.fields[scars.address(r_id, d_id)]
    if type(grid) ~= 'table' or grid.region ~= r_id or grid.depth ~= d_id then
        return nil
    end
    return grid
end

---Serialize a ScarBook into a V2/Util.copy-safe plain table of <=120 B chunk arrays (omitting empty grids).
---@param book ScarBook
---@param data ScarsData
---@return table
function scars.save_book(book, data)
    local out = { version = data.version, fields = {} }
    local max_chunk = data.save_chunk_bytes or 120
    for addr, grid in pairs(book.fields or {}) do
        if next(grid.cells) ~= nil then
            local packet = scars.encode_grid(grid, data)
            if packet then
                out.fields[addr] = split_save_chunks(packet, max_chunk)
            end
        end
    end
    if type(book.deliveries) == 'table' then
        local deliv = {}
        local count = 0
        for _, addr in ipairs(sorted_field_keys(book.deliveries)) do
            local id = book.deliveries[addr]
            if count < data.max_fields and valid_delivery_id(id) then
                deliv[addr] = id
                count = count + 1
            end
        end
        if count > 0 then
            out.deliveries = deliv
        end
    end
    return out
end

local function is_forbidden(x, y, zones)
    for i = 1, #(zones or {}) do
        local z = zones[i]
        local dx, dy = x - z.x, y - z.y
        local rad = z.r or 0
        if dx * dx + dy * dy <= rad * rad then
            return true
        end
    end
    return false
end

local function pick_clear_point(grid, c, r, rng, data, forbidden)
    for _ = 1, 6 do
        local x = grid.x_origin + (c + 0.15 + rng() * 0.70) * data.cell_size
        local y = grid.y_origin + (r + 0.15 + rng() * 0.70) * data.cell_size
        if scars.in_render_bounds(grid, x, y) and not is_forbidden(x, y, forbidden) then
            return math.floor(x + 0.5), math.floor(y + 0.5)
        end
    end
    return nil, nil
end

local function sorted_cells(grid)
    local items = {}
    for k, cell in pairs(grid.cells) do
        local c, r = parse_cell_key(k)
        if c and r and not is_empty_cell(cell) then
            items[#items + 1] = { c = c, r = r, cell = cell }
        end
    end
    table.sort(items, function(a, b)
        if a.cell.shell ~= b.cell.shell then
            return a.cell.shell > b.cell.shell
        end
        return a.r < b.r or (a.r == b.r and a.c < b.c)
    end)
    return items
end

local function patch_material(cell, season, data)
    if cell.wood >= 1 then
        return data.materials.scorch
    end
    if season == 'Rain' or season == 'Winter' or season == 'Fall' then
        return data.materials.mud
    end
    if cell.fresh <= 1 then
        return data.materials.aged
    end
    return data.materials.belt
end

local function allow_grave_in_cell(grid, cell, c, r, opts)
    -- Graves appear near own trenches once quiet >= 2, and on former no man's land only once front_passed.
    if cell.dead <= 0 or cell.quiet < 2 then
        return false
    end
    if grid.front_passed then
        return true
    end
    if type(opts.is_rear_cell) == 'function' then
        return opts.is_rear_cell(c, r) == true
    end
    return false
end

local function append_clear(list, limit, kind, grid, c, r, rng, data, forbidden, mtl, size)
    if #list >= limit then
        return
    end
    local x, y = pick_clear_point(grid, c, r, rng, data, forbidden)
    if not x or not y then
        return
    end
    list[#list + 1] = {
        kind = kind,
        material = mtl,
        x = x,
        y = y,
        angle = math.floor(rng() * 360),
        size = size,
        c = c,
        r = r,
    }
end

local function crater_material(season, data)
    if season == 'Rain' or season == 'Winter' then
        return data.materials.mud
    end
    return data.materials.crater
end

local CARDINAL = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local function has_clean_neighbor(grid, c, r)
    for i = 1, 4 do
        local nc = c + CARDINAL[i][1]
        local nr = r + CARDINAL[i][2]
        if nc < 0 or nc >= grid.cols or nr < 0 or nr >= grid.rows then
            return true
        end
        local nb = grid.cells[cell_key(nc, nr)]
        if not nb or math.max(0, nb.shell - grid.baked_baseline) <= 0 then
            return true
        end
    end
    return false
end

local function plan_ground_and_woods(plan, grid, item, rng, budget, season, data, forbidden)
    local c, r, cell = item.c, item.r, item.cell
    local eff_shell = math.max(0, cell.shell - grid.baked_baseline)
    -- Approved Picture 1 look: churned late-war patches in fought core cells (eff_shell >= 2),
    -- single shell holes ONLY on actual outer edges bordering clean ground (low intensity alone is not an edge).
    if eff_shell >= 2 then
        local sz = eff_shell >= 4 and 920 or 740
        append_clear(
            plan.patches,
            budget.max_patches,
            'patch',
            grid,
            c,
            r,
            rng,
            data,
            forbidden,
            patch_material(cell, season, data),
            sz
        )
    end
    if eff_shell >= 1 and has_clean_neighbor(grid, c, r) then
        append_clear(
            plan.craters,
            budget.max_craters,
            'crater',
            grid,
            c,
            r,
            rng,
            data,
            forbidden,
            crater_material(season, data),
            320
        )
    end
    if cell.wood > 0 then
        local wx, wy = scars.cell_center(grid, c, r, data)
        if scars.in_render_bounds(grid, wx, wy) then
            plan.woods[#plan.woods + 1] = {
                kind = 'wood',
                x = wx,
                y = wy,
                angle = 0,
                stage = cell.wood,
                scrub = cell.scrub,
                c = c,
                r = r,
            }
        end
    end
end

local function plan_dead_and_debris(plan, grid, item, rng, budget, data, opts)
    local c, r, cell = item.c, item.r, item.cell
    local forbidden = opts.forbidden
    if allow_grave_in_cell(grid, cell, c, r, opts) then
        append_clear(plan.graves, budget.max_graves, 'grave', grid, c, r, rng, data, forbidden, nil, nil)
    elseif cell.dead > 0 and cell.quiet < 5 then
        local count = math.min(cell.dead, budget.max_remains - #plan.remains)
        for _ = 1, count do
            append_clear(
                plan.remains,
                budget.max_remains,
                'remains',
                grid,
                c,
                r,
                rng,
                data,
                forbidden,
                nil,
                nil
            )
        end
    end
    if cell.shell >= 2 then
        append_clear(plan.debris, budget.max_debris, 'debris', grid, c, r, rng, data, forbidden, nil, nil)
    end
    if cell.shell >= 4 then
        append_clear(plan.wrecks, budget.max_wrecks, 'wreck', grid, c, r, rng, data, forbidden, nil, nil)
    end
end

---Deterministically build budget-capped, forbidden-ground-clean placements for a ScarGrid.
---Emits approved ground patches, edge shell holes, and woods by default; fallen/wrecks/crosses
---remain gated off until opts.include_props == true (held pending separate owner picture approval).
---@param grid ScarGrid
---@param data ScarsData
---@param opts? table
---@return ScarPlan
function scars.plan_placements(grid, data, opts)
    local cfg = type(opts) == 'table' and opts or {}
    local budget = data.budgets[cfg.profile or 'normal'] or data.budgets.normal
    local season = cfg.season or 'Summer'
    local seed = tonumber(cfg.campaign_seed) or 1916
    local plan = { patches = {}, craters = {}, woods = {}, remains = {}, graves = {}, debris = {}, wrecks = {} }
    local items = sorted_cells(grid)
    for i = 1, #items do
        local item = items[i]
        local rng = make_rng(seed, grid.region, item.c, grid.world_row_offset + item.r)
        plan_ground_and_woods(plan, grid, item, rng, budget, season, data, cfg.forbidden)
        if cfg.include_props == true then
            plan_dead_and_debris(plan, grid, item, rng, budget, data, cfg)
        end
    end
    return plan
end

---Create a bounded FIFO ring buffer for permanent in-battle decals (oldest vanishes first).
---@param limit integer
---@return ScarDecalRing
function scars.new_decal_ring(limit)
    return {
        limit = clamp_int(limit, 1, 2000),
        head = 1,
        count = 0,
        evicted = 0,
        items = {},
    }
end

---Push one decal into the FIFO ring; when full, evicts and returns the oldest entry first.
---@param ring ScarDecalRing
---@param entry table
---@return table?
function scars.fifo_push_decal(ring, entry)
    local evicted = nil
    if ring.count < ring.limit then
        local slot = ((ring.head - 1 + ring.count) % ring.limit) + 1
        ring.items[slot] = entry
        ring.count = ring.count + 1
    else
        evicted = ring.items[ring.head]
        ring.items[ring.head] = entry
        ring.head = (ring.head % ring.limit) + 1
        ring.evicted = ring.evicted + 1
    end
    return evicted
end

local function get_or_create_grid(book, p, cfg, opts)
    local region, depth = math.floor(p.region), math.floor(p.depth)
    local addr = scars.address(region, depth)
    local grid = book.fields[addr] or scars.new_grid(region, depth, p.frame, cfg, opts)
    return addr, grid
end

local function step_battle(book, p, cfg)
    if type(p) ~= 'table' or not is_finite(p.region) or not is_finite(p.depth) or type(p.frame) ~= 'string' then
        return
    end
    local addr, grid = get_or_create_grid(book, p, cfg, p.opts)
    book.deliveries = type(book.deliveries) == 'table' and book.deliveries or {}
    if valid_delivery_id(p.delivery_id) and book.deliveries[addr] == p.delivery_id then
        return
    end
    if grid then
        book.fields[addr] = scars.record_battle(grid, p.impacts or {}, p.deaths or {}, cfg, p.opts)
        if valid_delivery_id(p.delivery_id) then
            book.deliveries[addr] = p.delivery_id
        end
    end
end

local function step_close(book, p, cfg)
    if type(p) ~= 'table' or not is_finite(p.region) or not is_finite(p.depth) then
        return
    end
    scars.apply_closing_record(book, p.region, p.depth, p.record, p.delivery_id, cfg)
end

local function step_age(book, p, cfg)
    if type(p) ~= 'table' or not is_finite(p.months) then
        return
    end
    local months = math.floor(p.months)
    local season = type(p.season) == 'string' and p.season or 'Summer'
    if is_finite(p.region) and is_finite(p.depth) then
        local addr = scars.address(math.floor(p.region), math.floor(p.depth))
        if book.fields[addr] then
            book.fields[addr] = scars.age_grid(book.fields[addr], months, season, cfg)
        end
        return
    end
    for addr, grid in pairs(book.fields) do
        book.fields[addr] = scars.age_grid(grid, months, season, cfg)
    end
end

local function step_shift(book, p, cfg)
    if
        type(p) ~= 'table'
        or not (is_finite(p.src_region) and is_finite(p.src_depth) and is_finite(p.target_region))
        or not (is_finite(p.target_depth) and is_finite(p.signed_shift_u) and type(p.target_frame) == 'string')
    then
        return
    end
    local src = book.fields[scars.address(math.floor(p.src_region), math.floor(p.src_depth))]
    if not src then
        return
    end
    local dst_addr = scars.address(math.floor(p.target_region), math.floor(p.target_depth))
    local shifted = scars.shift_grid(
        src,
        math.floor(p.target_region),
        math.floor(p.target_depth),
        p.target_frame,
        math.floor(p.signed_shift_u),
        cfg,
        book.fields[dst_addr]
    )
    if shifted then
        book.fields[dst_addr] = shifted
    end
end

local function step_year(book, p)
    if type(p) ~= 'table' or not (is_finite(p.region) and is_finite(p.depth) and is_finite(p.new_era)) then
        return
    end
    local addr = scars.address(math.floor(p.region), math.floor(p.depth))
    if book.fields[addr] then
        local baseline = is_finite(p.baked_baseline) and math.floor(p.baked_baseline) or 0
        book.fields[addr] = scars.transition_year(book.fields[addr], math.floor(p.new_era), baseline)
    end
end

local function step_seed(book, p, cfg)
    if
        type(p) ~= 'table'
        or not (is_finite(p.region) and is_finite(p.depth) and is_finite(p.start_year))
        or type(p.frame) ~= 'string'
    then
        return
    end
    local addr, grid = get_or_create_grid(book, p, cfg, nil)
    if grid then
        book.fields[addr] = scars.apply_historical_seed(grid, math.floor(p.start_year), cfg)
    end
end

local function valid_deliveries_table(deliveries, max_fields)
    if deliveries == nil then
        return true
    end
    if type(deliveries) ~= 'table' then
        return false
    end
    local count = 0
    for addr, id in pairs(deliveries) do
        count = count + 1
        if type(addr) ~= 'string' or count > max_fields or not valid_delivery_id(id) then
            return false
        end
    end
    return true
end

local function valid_fields_table(fields, cfg)
    if type(fields) ~= 'table' then
        return false
    end
    local max_chunk = cfg.save_chunk_bytes or 120
    local count = 0
    for addr, raw in pairs(fields) do
        count = count + 1
        if type(addr) ~= 'string' or count > cfg.max_fields then
            return false
        end
        local packet = join_save_chunks(raw, max_chunk)
        local grid = packet and scars.decode_grid(packet, cfg) or nil
        if not grid or scars.address(grid.region, grid.depth) ~= addr then
            return false
        end
    end
    return true
end

local STEP_HANDLERS = {
    scars_battle = step_battle,
    scars_close = step_close,
    scars_age = step_age,
    scars_shift = step_shift,
    scars_year = step_year,
    scars_seed = step_seed,
}

---Validate persisted V2/Core scars rule state on load and after every step.
---@param state V2ScarsState
---@param cfg ScarsData
---@param round integer
---@param util V2Util
---@return boolean
function scars.valid(state, cfg, round, util)
    if type(state) ~= 'table' or not util.integer(round, 0, 9999) then
        return false
    end
    local saved = state.book
    if saved == nil then
        return true
    end
    if type(saved) ~= 'table' or not util.integer(saved.version, cfg.version, cfg.version) then
        return false
    end
    return valid_fields_table(saved.fields, cfg) and valid_deliveries_table(saved.deliveries, cfg.max_fields)
end

---Pure V2/Core reducer step for Battle Scars events (returns next plain save-safe state and no intents).
---@param state V2ScarsState
---@param event V2ScarsEvent
---@param cfg ScarsData
---@return V2ScarsState
---@return V2RegionIntent[]
function scars.step(state, event, cfg)
    local book = scars.open_book(type(state) == 'table' and state.book or nil, cfg)
    local kind = type(event) == 'table' and event.kind or nil
    local p = type(event) == 'table' and event.payload or nil
    local handler = kind and STEP_HANDLERS[kind] or nil
    if handler then
        handler(book, p, cfg)
    end
    local saved = scars.save_book(book, cfg)
    local has_data = next(saved.fields) ~= nil or (saved.deliveries ~= nil and next(saved.deliveries) ~= nil)
    return { book = has_data and saved or nil }, {}
end

return scars
