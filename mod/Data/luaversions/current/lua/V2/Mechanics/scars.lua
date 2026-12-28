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

local scars = {}

local function clamp_int(v, lo, hi)
    local n = math.floor(tonumber(v) or lo)
    if n < lo then
        return lo
    end
    if n > hi then
        return hi
    end
    return n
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
    if type(x) ~= 'number' or type(y) ~= 'number' then
        return nil, nil
    end
    local c = math.floor((x - grid.x_origin) / data.cell_size)
    local r = math.floor((y - grid.y_origin) / data.cell_size)
    if c < 0 or c >= grid.cols or r < 0 or r >= grid.rows then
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

local function accumulate_impacts(grid, impacts, data)
    local hits, wood_hits = {}, {}
    for i = 1, #(impacts or {}) do
        local ev = impacts[i]
        local c, r = scars.world_to_cell(grid, ev.x, ev.y, data)
        if c and r then
            local k = cell_key(c, r)
            local w = tonumber(ev.weight) or 1
            hits[k] = (hits[k] or 0) + w
            if ev.in_wood then
                wood_hits[k] = (wood_hits[k] or 0) + w
            end
        end
    end
    return hits, wood_hits
end

local function accumulate_deaths(grid, deaths, data)
    local counts, f1, f2 = {}, {}, {}
    for i = 1, #(deaths or {}) do
        local ev = deaths[i]
        local c, r = scars.world_to_cell(grid, ev.x, ev.y, data)
        if c and r then
            local k = cell_key(c, r)
            local n = tonumber(ev.count) or 1
            counts[k] = (counts[k] or 0) + n
            if ev.side == 'F1' then
                f1[k] = (f1[k] or 0) + n
            elseif ev.side == 'F2' then
                f2[k] = (f2[k] or 0) + n
            end
        end
    end
    return counts, f1, f2
end

local function apply_cell_battle_delta(cell, h, wh, d, c1, c2, data)
    if h > 0 then
        local add_shell = tier_from_score(h, 1, 5, 12)
        cell.shell = clamp_int(cell.shell + add_shell, 0, data.max_shell)
        cell.fresh = 3
        cell.quiet = 0
        cell.scrub = 0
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
        cell.dead = clamp_int(math.max(cell.dead, add_dead), 0, data.max_dead)
        cell.fresh = 3
        cell.quiet = 0
        if c1 > 0 and c2 > 0 then
            cell.bias = 3
        elseif c1 > 0 then
            cell.bias = 1
        elseif c2 > 0 then
            cell.bias = 2
        end
    end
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
    local touched = {}
    for k in pairs(hits) do
        touched[k] = true
    end
    for k in pairs(dcounts) do
        touched[k] = true
    end
    for k in pairs(touched) do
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
    cell.quiet = clamp_int(cell.quiet + months, 0, data.max_quiet)
    if cell.quiet >= 12 then
        cell.fresh = 0
    elseif cell.quiet >= 5 then
        cell.fresh = 1
    elseif cell.quiet >= 2 then
        cell.fresh = 2
    end
    if cell.quiet >= 12 and cell.shell > 0 then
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

---Shift scars onto an adjacent battlefield by exact signed +-22400 or +-19200 overlap.
---Refuses transfer on any geographic, region, frame, or shift mismatch (lead 28 Dec 02:27).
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
    if src.frame ~= target_frame then
        return nil, 'geo_mismatch_frame'
    end
    if math.abs(signed_shift_u) ~= src.advance or (signed_shift_u % data.cell_size) ~= 0 then
        return nil, 'geo_mismatch_shift'
    end
    local row_delta = math.floor(signed_shift_u / data.cell_size)
    local out, err
    if existing_target then
        if existing_target.region ~= target_region or existing_target.frame ~= target_frame then
            return nil, 'geo_mismatch_existing'
        end
        out = scars.copy_grid(existing_target)
    else
        out, err = scars.new_grid(target_region, target_depth, target_frame, data, {
            world_row_offset = src.world_row_offset + row_delta,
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
    if #hex_str ~= count * 8 then
        return false
    end
    for i = 1, count do
        local off = (i - 1) * 8 + 1
        local c = tonumber(hex_str:sub(off, off + 1), 16)
        local r = tonumber(hex_str:sub(off + 2, off + 3), 16)
        local w = tonumber(hex_str:sub(off + 4, off + 7), 16)
        if not c or not r or not w or c >= grid.cols or r >= grid.rows then
            return false
        end
        local cell = scars.unpack_cell(w)
        if not is_empty_cell(cell) then
            grid.cells[cell_key(c, r)] = cell
        end
    end
    return true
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
    local region, depth = tonumber(p[2]), tonumber(p[3])
    local count = tonumber(p[11])
    if not region or not depth or not count or count < 0 or count > data.max_cells_per_field then
        return nil, 'bad_counts'
    end
    local grid, err = scars.new_grid(math.floor(region), math.floor(depth), p[4], data, {
        world_row_offset = tonumber(p[5]),
        battles = tonumber(p[6]),
        last_month = tonumber(p[7]),
        era = tonumber(p[8]),
        baked_baseline = tonumber(p[9]),
        front_passed = p[10] == '1',
    })
    if not grid then
        return nil, err
    end
    if not decode_hex_cells(grid, p[12], count) then
        return nil, 'bad_cells'
    end
    return grid, nil
end

---Open a saved scars book with per-field fault isolation (bad field dropped, neighbors kept).
---Old saves with saved == nil open cleanly as an empty book.
---@param saved? table
---@param data ScarsData
---@param on_drop? fun(addr: string, reason: string)
---@return ScarBook
function scars.open_book(saved, data, on_drop)
    local book = { version = data.version, fields = {} }
    if type(saved) ~= 'table' or saved.version ~= data.version or type(saved.fields) ~= 'table' then
        return book
    end
    local kept = 0
    for addr, raw in pairs(saved.fields) do
        if kept < data.max_fields then
            local ok, grid, why = pcall(scars.decode_grid, raw, data)
            if ok and grid and scars.address(grid.region, grid.depth) == addr then
                book.fields[addr] = grid
                kept = kept + 1
            elseif type(on_drop) == 'function' then
                pcall(on_drop, tostring(addr), ok and (why or 'addr_mismatch') or 'decode_err')
            end
        end
    end
    return book
end

---Serialize a ScarBook into a plain save-safe table (omitting empty grids).
---@param book ScarBook
---@param data ScarsData
---@return table
function scars.save_book(book, data)
    local out = { version = data.version, fields = {} }
    for addr, grid in pairs(book.fields or {}) do
        if next(grid.cells) ~= nil then
            local packet = scars.encode_grid(grid, data)
            if packet then
                out.fields[addr] = packet
            end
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
    -- Owner ruling (27 Dec 12:55): graves near own trenches, and on former NML only once front_passed.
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

local function plan_ground_and_woods(plan, grid, item, rng, budget, season, data, forbidden)
    local c, r, cell = item.c, item.r, item.cell
    local eff_shell = math.max(0, cell.shell - grid.baked_baseline)
    if eff_shell > 0 then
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
    if eff_shell >= 2 then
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
            340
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
    if cell.dead > 0 and cell.quiet < 5 then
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
    elseif allow_grave_in_cell(grid, cell, c, r, opts) then
        append_clear(plan.graves, budget.max_graves, 'grave', grid, c, r, rng, data, forbidden, nil, nil)
    end
    if cell.shell >= 2 then
        append_clear(plan.debris, budget.max_debris, 'debris', grid, c, r, rng, data, forbidden, nil, nil)
    end
    if cell.shell >= 4 then
        append_clear(plan.wrecks, budget.max_wrecks, 'wreck', grid, c, r, rng, data, forbidden, nil, nil)
    end
end

---Deterministically build budget-capped, forbidden-ground-clean placements for a ScarGrid.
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
        plan_dead_and_debris(plan, grid, item, rng, budget, data, cfg)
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

return scars
