-- Pure Battle Scars area-memory engine (zero engine calls, zero host/file globals).
-- Stores compact 16-bit per-cell battlefield memory on a 1,600 u lattice that divides both
-- Deep Front shifts evenly (22,400 u = 14 rows; 19,200 u = 12 rows). Enforces carry.lua:452-454
-- render bounds, per-field fault isolation, Picture 1 ground and woods placement (churned core
-- patches, outer-edge shell holes only, no fallen/wrecks/crosses), and FIFO decal eviction.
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

---@class ScarDate
---@field round integer
---@field year integer
---@field month integer

---@class ScarBook
---@field date? ScarDate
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

---@class ScarDecalRing
---@field limit integer
---@field head integer
---@field count integer
---@field evicted integer
---@field items table<integer, table>

---@class V2ScarsLastRecord
---@field addr string
---@field delivery_id? string
---@field status string
---@field chunks? string[]

---@class V2ScarsState: V2RuleState
---@field last? V2ScarsLastRecord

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

local function exact_int_range(v, lo, hi)
    if not is_finite(v) or v ~= math.floor(v) or v < lo or v > hi then
        return nil
    end
    return math.floor(v)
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

---Compute the deterministic 32-bit FNV-1a hex checksum used by SCAR1 packets.
---@param text string
---@return string?
function scars.checksum(text)
    if type(text) ~= 'string' then
        return nil
    end
    return fnv1a_hex(text)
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
    local r_id = exact_int_range(region, 1, 999)
    if not r_id then
        return nil, 'bad_region'
    end
    local d_id = exact_int_range(depth, 0, 9)
    if not d_id then
        return nil, 'bad_depth'
    end
    local frame = type(frame_name) == 'string' and data.frames[frame_name] or nil
    if not frame then
        return nil, 'unknown_frame'
    end
    local cfg = type(opts) == 'table' and opts or {}
    local cols = math.ceil((frame.half_x * 2) / data.cell_size)
    local rows = math.ceil((frame.half_y * 2) / data.cell_size)
    return {
        region = r_id,
        depth = d_id,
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
    if type(impacts) ~= 'table' then
        return hits, wood_hits
    end
    for i = 1, #impacts do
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
    if type(deaths) ~= 'table' then
        return counts, f1, f2
    end
    for i = 1, #deaths do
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
local function validate_shift_args(src, target_region, target_depth, target_frame, signed_shift_u, data)
    local r_id = exact_int_range(target_region, 1, 999)
    if not r_id then
        return nil, 'bad_region'
    end
    local d_id = exact_int_range(target_depth, 0, 9)
    if not d_id then
        return nil, 'bad_depth'
    end
    if src.region ~= r_id then
        return nil, 'geo_mismatch_region'
    end
    if math.abs(d_id - src.depth) ~= 1 then
        return nil, 'geo_mismatch_depth'
    end
    if src.frame ~= target_frame then
        return nil, 'geo_mismatch_frame'
    end
    if
        not is_finite(signed_shift_u)
        or signed_shift_u ~= math.floor(signed_shift_u)
        or math.abs(signed_shift_u) ~= src.advance
        or (signed_shift_u % data.cell_size) ~= 0
    then
        return nil, 'geo_mismatch_shift'
    end
    return math.floor(signed_shift_u / data.cell_size), nil
end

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
    local row_delta, verr =
        validate_shift_args(src, target_region, target_depth, target_frame, signed_shift_u, data)
    if not row_delta then
        return nil, verr
    end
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

local function valid_grid_header(grid, data)
    if type(grid) ~= 'table' or type(grid.cells) ~= 'table' then
        return nil, 'bad_grid'
    end
    local r_id = exact_int_range(grid.region, 1, 999)
    local d_id = exact_int_range(grid.depth, 0, 9)
    if not r_id or not d_id then
        return nil, 'bad_target'
    end
    local frame = type(grid.frame) == 'string' and data.frames[grid.frame] or nil
    if not frame then
        return nil, 'unknown_frame'
    end
    local ok_meta = exact_int_range(grid.world_row_offset, -256, 256)
        and exact_int_range(grid.battles, 0, 255)
        and exact_int_range(grid.last_month, 0, 255)
        and exact_int_range(grid.era, 1914, 1918)
        and exact_int_range(grid.baked_baseline, 0, 2)
    if not ok_meta then
        return nil, 'bad_meta'
    end
    return frame, nil
end

---@param grid ScarGrid
---@param frame ScarFrameSpec
---@param data ScarsData
---@return table?
---@return string?
local function collect_encoded_cells(grid, frame, data)
    local cols = math.ceil((frame.half_x * 2) / data.cell_size)
    local rows = math.ceil((frame.half_y * 2) / data.cell_size)
    local list = {}
    for k, cell in pairs(grid.cells) do
        if type(cell) ~= 'table' then
            return nil, 'bad_cell'
        end
        ---@cast cell ScarCell
        local c, r = parse_cell_key(k)
        if not (c and r and c >= 0 and c < cols and r >= 0 and r < rows) then
            return nil, 'bad_cell'
        end
        if not is_empty_cell(cell) then
            list[#list + 1] = { c = c, r = r, w = scars.pack_cell(cell) }
        end
    end
    table.sort(list, function(a, b)
        return a.r < b.r or (a.r == b.r and a.c < b.c)
    end)
    if #list > data.max_cells_per_field then
        return nil, 'too_many_cells'
    end
    return list, nil
end

---Encode one ScarGrid into a compact checksummed ASCII packet string.
---@param grid ScarGrid
---@param data ScarsData
---@return string?
---@return string?
function scars.encode_grid(grid, data)
    local frame, herr = valid_grid_header(grid, data)
    if not frame then
        return nil, herr
    end
    local list, cerr = collect_encoded_cells(grid, frame, data)
    if not list then
        return nil, cerr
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

---Encode one ScarGrid into V2/Util.copy-safe <=120 B chunk strings for external archive or dispatch.
---@param grid ScarGrid
---@param data ScarsData
---@return string[]?
---@return string?
function scars.encode_chunks(grid, data)
    local packet, err = scars.encode_grid(grid, data)
    if not packet then
        return nil, err
    end
    return split_save_chunks(packet, data.save_chunk_bytes or 120), nil
end

---Validate a chunk array before V2/Core.dispatch (or on archive load) and decode its ScarGrid.
---@param chunks any
---@param data ScarsData
---@return ScarGrid?
---@return string?
function scars.validate_chunks(chunks, data)
    local packet, err = join_save_chunks(chunks, data.save_chunk_bytes or 120)
    if not packet then
        return nil, err
    end
    return scars.decode_grid(packet, data)
end

local function load_deliveries(saved, dropped_addrs)
    local out = {}
    if type(saved.deliveries) ~= 'table' then
        return out
    end
    local keys = sorted_field_keys(saved.deliveries)
    for i = 1, #keys do
        local addr = keys[i]
        local id = saved.deliveries[addr]
        if not dropped_addrs[addr] and valid_delivery_id(id) then
            out[addr] = id
        end
    end
    return out
end

-- Both stock starts use December 1914 = round 1, May 1916 = round 18, and Endless
-- campaigns continue past December 1918 (round 49). A torn round/date read must
-- not advance the archive or poison the next load.
local function campaign_date(date)
    if type(date) ~= 'table' then
        return nil
    end
    local year = exact_int_range(date.year, 1914, 9999)
    local month = exact_int_range(date.month, 1, 12)
    local round = exact_int_range(date.round, 1, 9999)
    if year and month and round and round == (year - 1914) * 12 + month - 11 then
        return { round = round, year = year, month = month }
    end
    return nil
end

---Advance a detached archive once, before applying fresh battle damage.
---The first observation dates an old save without guessing how long it lay quiet.
---@param book ScarBook
---@param date ScarDate?
---@param data ScarsData
---@return boolean
function scars.advance_book(book, date, data)
    local now = campaign_date(date)
    local prior = book.date
    if not now or (prior and now.round <= prior.round) then
        return false
    end
    book.date = now
    if not prior then
        return true
    end
    -- Scrub can appear only after ten quiet months and in the growing season.
    -- Split a gap at the last growing month: never skip summer on a winter load.
    local months = now.round - prior.round
    local winter = now.month > 8 and now.month - 8 or 0
    if now.month < 3 then
        winter = now.month + 4
    end
    winter = math.min(months, winter)
    for addr, grid in pairs(book.fields) do
        local aged = grid
        if months > winter then
            aged = scars.age_grid(aged, months - winter, 'Summer', data)
        end
        if winter > 0 then
            aged = scars.age_grid(aged, winter, 'Winter', data)
        end
        -- A quiet field did not just fight. Keep its transport priority.
        aged.last_month = grid.last_month
        book.fields[addr] = next(aged.cells) ~= nil and aged or nil
    end
    return true
end

---Open an external per-field scars archive (like GroundBook) with per-field fault isolation.
---Drops only corrupt/mismatched fields (and any orphaned delivery ID for a dropped field so a
---good closing record can repair it, while preserving dedup for genuine empty closes).
---@param saved? table
---@param data ScarsData
---@param on_drop? fun(addr: string, reason: string)
---@return ScarBook
function scars.open_book(saved, data, on_drop)
    local book = { version = data.version, fields = {}, deliveries = {} }
    if type(saved) ~= 'table' or saved.version ~= data.version or type(saved.fields) ~= 'table' then
        return book
    end
    local dropped_addrs = {}
    local keys = sorted_field_keys(saved.fields)
    for i = 1, #keys do
        local addr = keys[i]
        local grid, why = scars.validate_chunks(saved.fields[addr], data)
        if grid and scars.address(grid.region, grid.depth) == addr then
            book.fields[addr] = grid
        else
            dropped_addrs[addr] = true
            if type(on_drop) == 'function' then
                pcall(on_drop, addr, why or 'addr_mismatch')
            end
        end
    end
    book.date = campaign_date(saved.date)
    book.deliveries = load_deliveries(saved, dropped_addrs)
    return book
end

local function decode_closing_incoming(incoming, data)
    if type(incoming) == 'string' then
        return scars.decode_grid(incoming, data)
    end
    if type(incoming) ~= 'table' then
        return nil, 'bad_incoming'
    end
    if incoming[1] ~= nil then
        return scars.validate_chunks(incoming, data)
    end
    if type(incoming.cells) == 'table' then
        local packet, err = scars.encode_grid(incoming, data)
        if not packet then
            return nil, err
        end
        return scars.decode_grid(packet, data)
    end
    return nil, 'bad_incoming'
end

---Apply one tactical closing record (chunk array, packet, or ScarGrid) for the actual (region, depth).
---Never refuses on battle_count; zeros stale damage when a valid closing record is empty;
---ignores duplicate delivery_id; refuses mismatched (region, depth) or corrupt records safely.
---@param book ScarBook
---@param region integer
---@param depth integer
---@param incoming string|string[]|ScarGrid
---@param delivery_id? string
---@param data ScarsData
---@return boolean
---@return string
function scars.apply_closing_record(book, region, depth, incoming, delivery_id, data)
    local r_id = exact_int_range(region, 1, 999)
    local d_id = exact_int_range(depth, 0, 9)
    if type(book) ~= 'table' or type(book.fields) ~= 'table' or not r_id or not d_id then
        return false, 'bad_target'
    end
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
    local r_id = exact_int_range(region, 1, 999)
    local d_id = exact_int_range(depth, 0, 9)
    if type(book) ~= 'table' or type(book.fields) ~= 'table' or not r_id or not d_id then
        return nil
    end
    local grid = book.fields[scars.address(r_id, d_id)]
    if type(grid) ~= 'table' or grid.region ~= r_id or grid.depth ~= d_id then
        return nil
    end
    return grid
end

---Serialize an external per-field ScarBook into sorted <=120 B chunk arrays (omitting empty grids).
---No oldest/lexical truncation: each field record is stored independently like GroundBook.
---@param book ScarBook
---@param data ScarsData
---@return table
function scars.save_book(book, data)
    local out = { version = data.version, fields = {} }
    if type(book) ~= 'table' then
        return out
    end
    out.date = campaign_date(book.date)
    for _, addr in ipairs(sorted_field_keys(book.fields or {})) do
        local grid = book.fields[addr]
        if type(grid) == 'table' and type(grid.cells) == 'table' and next(grid.cells) ~= nil then
            local chunks = scars.encode_chunks(grid, data)
            if chunks then
                out.fields[addr] = chunks
            end
        end
    end
    if type(book.deliveries) == 'table' then
        local deliv = {}
        local has_any = false
        for _, addr in ipairs(sorted_field_keys(book.deliveries)) do
            local id = book.deliveries[addr]
            if valid_delivery_id(id) then
                deliv[addr] = id
                has_any = true
            end
        end
        if has_any then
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

local function clear_point(grid, x, y, forbidden)
    x, y = math.floor(x + 0.5), math.floor(y + 0.5)
    if scars.in_render_bounds(grid, x, y) and not is_forbidden(x, y, forbidden) then
        return x, y
    end
    return nil, nil
end

local function core_point(grid, item, rng, data, forbidden)
    local cx, cy = scars.cell_center(grid, item.c, item.r, data)
    for _ = 1, 6 do
        local x = cx + (rng() - 0.5) * 0.32 * data.cell_size
        local y = cy + (rng() - 0.5) * 0.32 * data.cell_size
        local px, py = clear_point(grid, x, y, forbidden)
        if px then
            return px, py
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

local function add_mark(list, item, kind, x, y, size, material, rng)
    local mark = {
        kind = kind,
        material = material,
        x = x,
        y = y,
        angle = math.floor(rng() * 360),
        size = size,
        c = item.c,
        r = item.r,
    }
    list[#list + 1] = mark
    return mark
end

local function crater_material(season, data)
    if season == 'Rain' or season == 'Winter' then
        return data.materials.mud
    end
    return data.materials.crater
end

local CARDINAL = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local HOLE_SIZE = 320

local function clear_of_patch(patch, x, y)
    if not patch then
        return true
    end
    local radius = (HOLE_SIZE + patch.size) / 2
    return (x - patch.x) ^ 2 + (y - patch.y) ^ 2 >= radius ^ 2
end

-- A cell can face other hits on three sides. Keep the hole in this cell, toward clean turf.
local function fringe_point(grid, item, rng, data, forbidden, patch)
    local cx, cy = scars.cell_center(grid, item.c, item.r, data)
    local start = math.floor(rng() * 4)
    for i = 0, 3 do
        local side = CARDINAL[1 + (start + i) % 4]
        local dx, dy = side[1], side[2]
        local nb = grid.cells[cell_key(item.c + dx, item.r + dy)]
        if not nb or nb.shell <= grid.baked_baseline then
            local along = (rng() - 0.5) * 0.68 * data.cell_size
            local out = (0.36 + rng() * 0.03) * data.cell_size
            for _ = 1, 2 do
                local x = cx + dx * out - dy * along
                local y = cy + dy * out + dx * along
                local px, py = clear_point(grid, x, y, forbidden)
                if px and clear_of_patch(patch, px, py) then
                    return px, py
                end
                -- Try the opposite shoulder before abandoning a narrow edge.
                local offset = patch and (dx * (patch.y - cy) - dy * (patch.x - cx)) or along
                along = (offset > 0 and -1 or 1) * 0.35 * data.cell_size
            end
        end
    end
    return nil, nil
end

local function plan_ground_and_woods(plan, grid, item, rng, budget, season, data, forbidden)
    local c, r, cell = item.c, item.r, item.cell
    local eff_shell = math.max(0, cell.shell - grid.baked_baseline)
    local patch
    if eff_shell >= 2 and #plan.patches < budget.max_patches then
        local x, y = core_point(grid, item, rng, data, forbidden)
        if x then
            local size = eff_shell >= 4 and 920 or 740
            patch = add_mark(plan.patches, item, 'patch', x, y, size, patch_material(cell, season, data), rng)
        end
    end
    if eff_shell >= 1 and #plan.craters < budget.max_craters then
        local x, y = fringe_point(grid, item, rng, data, forbidden, patch)
        if x then
            add_mark(plan.craters, item, 'crater', x, y, HOLE_SIZE, crater_material(season, data), rng)
        end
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

---Deterministically build budget-capped, forbidden-ground-clean ground and woods placements.
---Emits ONLY approved churned core patches, outer-edge shell holes, and look-only woods stages
---(OWNER-DECISIONS 28 Dec 15:18 UTC; unapproved fallen/wrecks/crosses are never emitted).
---@param grid ScarGrid
---@param data ScarsData
---@param opts? table
---@return ScarPlan
function scars.plan_placements(grid, data, opts)
    local cfg = type(opts) == 'table' and opts or {}
    local budget = data.budgets[cfg.profile or 'normal'] or data.budgets.normal
    local season = cfg.season or 'Summer'
    local seed = tonumber(cfg.campaign_seed) or 1916
    local plan = { patches = {}, craters = {}, woods = {} }
    -- Use local rows, not campaign offsets. A coarse impact cell cannot tell us
    -- which bank was hit. Omit its marks without moving them or consuming budget.
    local masks = data.wet_cells
    local mask = type(masks) == 'table' and masks[scars.address(grid.region, grid.depth)]
    local wet = mask and mask.frame == grid.frame and mask.rows
    local items = sorted_cells(grid)
    for i = 1, #items do
        local item = items[i]
        local row = wet and wet[item.r]
        if not row or row:sub(item.c + 1, item.c + 1) ~= 'X' then
            local rng = make_rng(seed, grid.region, item.c, grid.world_row_offset + item.r)
            plan_ground_and_woods(plan, grid, item, rng, budget, season, data, cfg.forbidden)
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

local VALID_LAST_STATUS = {
    applied = true,
    cleared = true,
    updated = true,
    shifted = true,
    aged = true,
    year = true,
}

local function slot_current_grid(last, cfg)
    if type(last) ~= 'table' or last.chunks == nil then
        return nil
    end
    local grid = scars.validate_chunks(last.chunks, cfg)
    if not grid or scars.address(grid.region, grid.depth) ~= last.addr then
        return nil
    end
    return grid
end

local function make_last_record(addr, status, grid, delivery_id, cfg)
    local rec = { addr = addr, status = status }
    if valid_delivery_id(delivery_id) then
        rec.delivery_id = delivery_id
    end
    if grid and next(grid.cells) ~= nil then
        local chunks = scars.encode_chunks(grid, cfg)
        if not chunks then
            return nil
        end
        rec.chunks = chunks
    end
    return rec
end

local function same_delivery(last, addr, delivery_id)
    return type(last) == 'table'
        and last.addr == addr
        and valid_delivery_id(delivery_id)
        and last.delivery_id == delivery_id
end

local function parse_battle_payload(p)
    if type(p) ~= 'table' or type(p.frame) ~= 'string' then
        return nil, nil
    end
    if (p.impacts ~= nil and type(p.impacts) ~= 'table') or (p.deaths ~= nil and type(p.deaths) ~= 'table') then
        return nil, nil
    end
    return exact_int_range(p.region, 1, 999), exact_int_range(p.depth, 0, 9)
end

local function step_battle(last, p, cfg)
    local r_id, d_id = parse_battle_payload(p)
    if not r_id or not d_id then
        return last
    end
    local addr = scars.address(r_id, d_id)
    if same_delivery(last, addr, p.delivery_id) then
        return last
    end
    local cur = slot_current_grid(last, cfg)
    local base = (cur and cur.region == r_id and cur.depth == d_id) and cur
        or scars.new_grid(r_id, d_id, p.frame, cfg, p.opts)
    if not base then
        return last
    end
    local updated = scars.record_battle(base, p.impacts or {}, p.deaths or {}, cfg, p.opts)
    return make_last_record(addr, 'updated', updated, p.delivery_id, cfg) or last
end

local function step_close(last, p, cfg)
    if type(p) ~= 'table' then
        return last
    end
    local r_id = exact_int_range(p.region, 1, 999)
    local d_id = exact_int_range(p.depth, 0, 9)
    if not r_id or not d_id then
        return last
    end
    local addr = scars.address(r_id, d_id)
    if same_delivery(last, addr, p.delivery_id) then
        return last
    end
    local incoming = p.chunks ~= nil and p.chunks or p.record
    local grid = decode_closing_incoming(incoming, cfg)
    if not grid or grid.region ~= r_id or grid.depth ~= d_id then
        return last
    end
    local status = next(grid.cells) == nil and 'cleared' or 'applied'
    return make_last_record(addr, status, grid, p.delivery_id, cfg) or last
end

local function step_age(last, p, cfg)
    if type(p) ~= 'table' or not is_finite(p.months) then
        return last
    end
    local cur = slot_current_grid(last, cfg)
    if not cur then
        return last
    end
    if p.region ~= nil or p.depth ~= nil then
        local r_id = exact_int_range(p.region, 1, 999)
        local d_id = exact_int_range(p.depth, 0, 9)
        if not r_id or not d_id or cur.region ~= r_id or cur.depth ~= d_id then
            return last
        end
    end
    local season = type(p.season) == 'string' and p.season or 'Summer'
    local aged = scars.age_grid(cur, math.floor(p.months), season, cfg)
    return make_last_record(last.addr, 'aged', aged, last.delivery_id, cfg) or last
end

local function step_shift(last, p, cfg)
    if type(p) ~= 'table' or type(p.target_frame) ~= 'string' then
        return last
    end
    local sr = exact_int_range(p.src_region, 1, 999)
    local sd = exact_int_range(p.src_depth, 0, 9)
    local tr = exact_int_range(p.target_region, 1, 999)
    local td = exact_int_range(p.target_depth, 0, 9)
    if not (sr and sd and tr and td and is_finite(p.signed_shift_u)) then
        return last
    end
    local cur = slot_current_grid(last, cfg)
    if not cur or cur.region ~= sr or cur.depth ~= sd then
        return last
    end
    local shifted = scars.shift_grid(cur, tr, td, p.target_frame, p.signed_shift_u, cfg, nil)
    if not shifted then
        return last
    end
    return make_last_record(scars.address(tr, td), 'shifted', shifted, nil, cfg) or last
end

local function step_year(last, p, cfg)
    if type(p) ~= 'table' or not is_finite(p.new_era) then
        return last
    end
    local r_id = exact_int_range(p.region, 1, 999)
    local d_id = exact_int_range(p.depth, 0, 9)
    local cur = slot_current_grid(last, cfg)
    if not (r_id and d_id and cur and cur.region == r_id and cur.depth == d_id) then
        return last
    end
    local baseline = is_finite(p.baked_baseline) and math.floor(p.baked_baseline) or 0
    local next_grid = scars.transition_year(cur, math.floor(p.new_era), baseline)
    return make_last_record(last.addr, 'year', next_grid, last.delivery_id, cfg) or last
end

local STEP_HANDLERS = {
    scars_battle = step_battle,
    scars_close = step_close,
    scars_age = step_age,
    scars_shift = step_shift,
    scars_year = step_year,
}

local function valid_addr_string(addr)
    if type(addr) ~= 'string' then
        return false
    end
    local rs, ds = addr:match('^(%d+):(%d+)$')
    return parse_int_range(rs, 1, 999) ~= nil and parse_int_range(ds, 0, 9) ~= nil
end

local function valid_last_record(last, cfg)
    if type(last) ~= 'table' or not valid_addr_string(last.addr) or not VALID_LAST_STATUS[last.status] then
        return false
    end
    if last.delivery_id ~= nil and not valid_delivery_id(last.delivery_id) then
        return false
    end
    if last.chunks == nil then
        return true
    end
    local grid = scars.validate_chunks(last.chunks, cfg)
    return grid ~= nil and scars.address(grid.region, grid.depth) == last.addr and next(grid.cells) ~= nil
end

---Validate persisted bounded single-field V2/Core scars slot state on load and after every step.
---Full multi-field campaign archives live in external per-field ScarBook records (like GroundBook).
---@param state V2ScarsState
---@param cfg ScarsData
---@param round integer
---@param util V2Util
---@return boolean
function scars.valid(state, cfg, round, util)
    if type(state) ~= 'table' or not util.integer(round, 0, 9999) then
        return false
    end
    if state.last == nil then
        return true
    end
    return valid_last_record(state.last, cfg)
end

---Pure V2/Core reducer step for Battle Scars events (returns bounded single-field state and no intents).
---@param state V2ScarsState
---@param event V2ScarsEvent
---@param cfg ScarsData
---@return V2ScarsState
---@return V2RegionIntent[]
function scars.step(state, event, cfg)
    local last = type(state) == 'table' and state.last or nil
    local kind = type(event) == 'table' and event.kind or nil
    local p = type(event) == 'table' and event.payload or nil
    local handler = kind and STEP_HANDLERS[kind] or nil
    local next_last = handler and handler(last, p, cfg) or last
    return { last = next_last }, {}
end

return scars
