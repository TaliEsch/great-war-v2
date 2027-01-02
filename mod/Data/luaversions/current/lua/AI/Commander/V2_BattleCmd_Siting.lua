-- Unified Pre-Battle Digging Planner: Triangular Reserve Chevrons, Bent-Back Ends,
-- Forest & Map-Edge Watch, Connected BFS Comms, Crossing-Fire MGs/Mortars/Wire,
-- Tech-Gated Pre-Battle Upgrades, No-Template Lattice Synthesis, and Game Constraints
-- (`new-battle-commander`). Pure `stds.v2` Lua: zero globals, deterministic SeedRng.

local M = {}

local MAX_WORKS_PER_FIELD = 192
local LATTICE_DX = 480
local LATTICE_DY = 800
local SUFFIX_FACING = {
    [''] = 270.0,
    _00 = 270.0,
    _01 = 329.04,
    _02 = 30.96,
    _03 = 90.0,
    _04 = 149.04,
    _05 = 210.96,
}
local DIAG_SUF = { _01 = true, _02 = true, _04 = true, _05 = true }
local COMM_STEPS = {
    { dx = 480, dy = 800, sn = '_01', ss = '_04', fn = 329.04, fs = 149.04 },
    { dx = -480, dy = -800, sn = '_01', ss = '_04', fn = 329.04, fs = 149.04 },
    { dx = 480, dy = -800, sn = '_05', ss = '_02', fn = 210.96, fs = 30.96 },
    { dx = -480, dy = 800, sn = '_05', ss = '_02', fn = 210.96, fs = 30.96 },
    { dx = 960, dy = 0, sn = '', ss = '_03', fn = 270.0, fs = 90.0 },
    { dx = -960, dy = 0, sn = '', ss = '_03', fn = 270.0, fs = 90.0 },
}

local function dist(ax, ay, bx, by)
    return math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
end

local function clamp(v, lo, hi)
    if v < lo then
        return lo
    end
    if v > hi then
        return hi
    end
    return v
end

local function vkey(x, y)
    local qx = math.floor(x / 20 + 0.5) * 20
    local qy = math.floor(y / 20 + 0.5) * 20
    return string.format('%d,%d', qx, qy)
end

local function parse_vkey(k)
    local sx, sy = string.match(tostring(k or ''), '^([%-]?%d+),([%-]?%d+)$')
    if sx and sy then
        return tonumber(sx), tonumber(sy)
    end
    return nil, nil
end

local function edge_key(v0, v1)
    return v0 <= v1 and (v0 .. '|' .. v1) or (v1 .. '|' .. v0)
end

local function extract_suffix(obj_type)
    local u = string.upper(tostring(obj_type or ''))
    local suf = string.match(u, '(_0[0-5])$')
    if suf == '_00' or suf == nil then
        return ''
    end
    return suf
end

local function is_diag_suffix(suf)
    return DIAG_SUF[suf] == true
end

local function trench_endpoints(x, y, suf, is_comm)
    local s = is_comm and 0.5 or 1.0
    local dx, dy = 960 * s, 0
    if suf == '_01' or suf == '_04' then
        dx, dy = 480 * s, 800 * s
    elseif suf == '_02' or suf == '_05' then
        dx, dy = 480 * s, -800 * s
    end
    return x - dx, y - dy, x + dx, y + dy
end

local function resolve_trench_facing(obj_type, raw_facing, side)
    local suf = extract_suffix(obj_type)
    if suf ~= '' and SUFFIX_FACING[suf] ~= nil then
        return SUFFIX_FACING[suf]
    end
    local u = string.upper(tostring(obj_type or ''))
    if string.sub(u, -3) == '_00' then
        return 270.0
    end
    if type(raw_facing) == 'number' and math.abs(raw_facing) > 1e-3 then
        return math.fmod(raw_facing + 360.0, 360.0)
    end
    return side == 'NORTH' and 270.0 or 90.0
end

local function valid_xml_trench_type(prefix, suf)
    local s = (suf == '_00' or suf == nil) and '' or suf
    return prefix .. s
end

local function make_uf()
    local parent = {}
    local function find(x)
        local p = parent[x]
        if p == nil then
            parent[x] = x
            return x
        end
        while p ~= parent[p] do
            parent[p] = parent[parent[p]]
            p = parent[p]
        end
        return p
    end
    local function union(a, b)
        local ra, rb = find(a), find(b)
        if ra == rb then
            return false
        end
        parent[rb] = ra
        return true
    end
    return { find = find, union = union }
end

local function compute_buckets(data, role, supply)
    local b = data.SUPPLY_BUCKETS[role == 'attack' and 'attack' or 'defend']
    local total = math.max(0, tonumber(supply) or 0)
    local floor_keep = math.min(total, math.max(total * b.reserve_floor_share, b.reserve_floor_min))
    if total < b.reserve_floor_min then
        floor_keep = math.floor(total * 0.50)
    end
    local spendable = math.max(0, total - floor_keep)
    local denom = math.max(0.01, 1.0 - b.reserve_floor_share)
    return {
        total = total,
        reserve_floor = floor_keep,
        spendable = spendable,
        earthworks = math.floor(spendable * (b.earthworks_share / denom)),
        firepower = math.floor(spendable * (b.firepower_share / denom)),
        upgrades = math.floor(spendable * (b.upgrades_share / denom)),
    }
end

local function first_y_val(t)
    return type(t) == 'table' and tonumber(t.y) or nil
end

local function list_first_y(list)
    return type(list) == 'table' and first_y_val(list[1]) or nil
end

local function detect_side(ctx, candidates)
    local hq_y = first_y_val(ctx.own_hq)
    if hq_y ~= nil then
        return hq_y >= 0 and 'NORTH' or 'SOUTH'
    end
    if type(ctx.fwd_y) == 'number' and ctx.fwd_y ~= 0 then
        return ctx.fwd_y < 0 and 'NORTH' or 'SOUTH'
    end
    local y = list_first_y(ctx.own_flags)
        or list_first_y(type(candidates) == 'table' and candidates.trenches or nil)
    if y ~= nil then
        return y >= 0 and 'NORTH' or 'SOUTH'
    end
    return 'SOUTH'
end

local function normalize_bounds(ctx)
    local b = type(ctx.bounds) == 'table' and ctx.bounds or nil
    if b and tonumber(b.min_x) and tonumber(b.max_x) and tonumber(b.min_y) and tonumber(b.max_y) then
        return b.min_x, b.min_y, b.max_x, b.max_y
    end
    return -12440.0, -13860.0, 12440.0, 13860.0
end

local function in_nobuild(zones, x, y)
    for i = 1, #(zones or {}) do
        local z = zones[i]
        local r = tonumber(z.radius or z.r) or 2200.0
        if ((x - (z.x or 0)) ^ 2 + (y - (z.y or 0)) ^ 2) <= (r * r) then
            return true
        end
    end
    return false
end

local BOARD = {}
BOARD.CLEAR_R = { hq = 850, flag = 500, comm = 220 }
BOARD.NON_WORK_KIND = { hq = true, flag = true, entrance = true }
BOARD.EDGE_KIND = { trench = true, comm = true, hq = true }
BOARD.ANCHOR_KIND = { trench = true, hq = true }

function BOARD.seed_existing_work(board, w)
    if not (w and tonumber(w.x) and tonumber(w.y)) then
        return 0
    end
    local k = tostring(w.kind or 'other')
    local is_own = w.owner_is_own == true
    board.occupied_pts[#board.occupied_pts + 1] = {
        x = w.x,
        y = w.y,
        r = BOARD.CLEAR_R[k] or 680,
        kind = k,
        owner_is_own = is_own,
    }
    if is_own and BOARD.EDGE_KIND[k] then
        local suf = extract_suffix(w.obj_type)
        local ax, ay, bx, by = trench_endpoints(w.x, w.y, suf, k == 'comm')
        local va, vb = vkey(ax, ay), vkey(bx, by)
        board.occupied_edges[edge_key(va, vb)] = true
        board.uf.union(va, vb)
        if BOARD.ANCHOR_KIND[k] then
            board.anchor_vertices[va] = true
            board.anchor_vertices[vb] = true
        end
    end
    return BOARD.NON_WORK_KIND[k] and 0 or 1
end

function BOARD.seed_flags_and_hq(board, ctx)
    for i = 1, #(ctx.own_flags or {}) do
        local f = ctx.own_flags[i]
        if f and tonumber(f.x) and tonumber(f.y) then
            board.occupied_pts[#board.occupied_pts + 1] = {
                x = f.x,
                y = f.y,
                r = 500,
                kind = 'flag',
                owner_is_own = true,
            }
        end
    end
    local hq = type(ctx.own_hq) == 'table' and ctx.own_hq or nil
    if hq and tonumber(hq.x) and tonumber(hq.y) then
        local hx, hy = hq.x, hq.y
        board.occupied_pts[#board.occupied_pts + 1] = {
            x = hx,
            y = hy,
            r = 850,
            kind = 'hq',
            owner_is_own = true,
        }
        local va, vb = vkey(hx - 960, hy), vkey(hx + 960, hy)
        board.anchor_vertices[va] = true
        board.anchor_vertices[vb] = true
        board.uf.union(va, vb)
    end
end

local function init_board(ctx, side)
    local min_x, min_y, max_x, max_y = normalize_bounds(ctx)
    local existing_works = type(ctx.existing_works) == 'table' and ctx.existing_works or {}
    local board = {
        side = side,
        min_x = min_x,
        min_y = min_y,
        max_x = max_x,
        max_y = max_y,
        nobuild_zones = type(ctx.nobuild_zones) == 'table' and ctx.nobuild_zones or {},
        terrain_ok_fn = type(ctx.terrain_ok_fn) == 'function' and ctx.terrain_ok_fn or nil,
        occupied_pts = {},
        occupied_edges = {},
        anchor_vertices = {},
        uf = make_uf(),
        built_trenches = {},
        built_mgs = {},
        built_mortars = {},
        built_wires = {},
        total_works = tonumber(ctx.existing_total_works) or 0,
        max_works = tonumber(ctx.max_works_per_field) or MAX_WORKS_PER_FIELD,
        comm_seq = 0,
    }
    local counted = 0
    for i = 1, #existing_works do
        counted = counted + BOARD.seed_existing_work(board, existing_works[i])
    end
    if board.total_works < counted then
        board.total_works = counted
    end
    BOARD.seed_flags_and_hq(board, ctx)
    return board
end

local function board_has_work_slot(board)
    return board.total_works < board.max_works
end

BOARD.OWN_CLEAR_MAP = {
    comm = { trench = 175, comm = 175, hq = 175 },
    mg = { trench = 240, comm = 240 },
    mortar = { trench = 240, comm = 240 },
    trench = { mg = 240, mortar = 240, comm = 240 },
    wire = { trench = 550, mg = 550 },
}

function BOARD.required_clearance(kind, p)
    if not p.owner_is_own then
        return kind == 'wire' and 450 or 700
    end
    local row = BOARD.OWN_CLEAR_MAP[kind]
    return (row and row[p.kind]) or p.r or 680
end

function BOARD.point_in_bounds_and_terrain(board, kind, x, y)
    local margin = kind == 'trench' and 600.0 or 260.0
    if x < board.min_x + margin or x > board.max_x - margin then
        return false
    end
    if y < board.min_y + margin or y > board.max_y - margin then
        return false
    end
    if in_nobuild(board.nobuild_zones, x, y) then
        return false
    end
    if board.terrain_ok_fn ~= nil then
        local ok, res = pcall(board.terrain_ok_fn, x, y, kind)
        if not ok or res == false then
            return false
        end
    end
    return true
end

local function site_legal(board, kind, x, y, v0, v1)
    if not board_has_work_slot(board) or not BOARD.point_in_bounds_and_terrain(board, kind, x, y) then
        return false
    end
    if v0 and v1 and board.occupied_edges[edge_key(v0, v1)] then
        return false
    end
    for i = 1, #board.occupied_pts do
        local p = board.occupied_pts[i]
        if dist(x, y, p.x, p.y) < BOARD.required_clearance(kind, p) then
            return false
        end
    end
    return true
end

function BOARD.record_trench_or_comm(board, kind, x, y, obj_type, facing, extras)
    local suf = extract_suffix(obj_type)
    local ax, ay, bx, by = trench_endpoints(x, y, suf, kind == 'comm')
    local va, vb = vkey(ax, ay), vkey(bx, by)
    board.occupied_edges[edge_key(va, vb)] = true
    board.uf.union(va, vb)
    if kind ~= 'trench' then
        return
    end
    board.anchor_vertices[va] = true
    board.anchor_vertices[vb] = true
    board.built_trenches[#board.built_trenches + 1] = {
        x = x,
        y = y,
        ax = ax,
        ay = ay,
        bx = bx,
        by = by,
        obj_type = obj_type,
        suf = suf,
        facing = facing,
        is_diag = is_diag_suffix(suf),
        is_front = extras and extras.is_front == true or false,
        wing = extras and extras.wing or 'center',
    }
end

local function board_record_work(board, kind, x, y, obj_type, facing, extras)
    board.total_works = board.total_works + 1
    local clear_r = (kind == 'trench' and 720) or (kind == 'comm' and 220) or (kind == 'wire' and 450) or 340
    board.occupied_pts[#board.occupied_pts + 1] = {
        x = x,
        y = y,
        r = clear_r,
        kind = kind,
        owner_is_own = true,
    }
    if kind == 'trench' or kind == 'comm' then
        BOARD.record_trench_or_comm(board, kind, x, y, obj_type, facing, extras)
    elseif kind == 'mg' then
        board.built_mgs[#board.built_mgs + 1] = { x = x, y = y, facing = facing, obj_type = obj_type }
    elseif kind == 'mortar' then
        board.built_mortars[#board.built_mortars + 1] = { x = x, y = y, obj_type = obj_type }
    elseif kind == 'wire' then
        board.built_wires[#board.built_wires + 1] = { x = x, y = y }
    end
end

local function detect_lattice_origin(trenches)
    for i = 1, #(trenches or {}) do
        local tr = trenches[i]
        if tr and tonumber(tr.x) and tonumber(tr.y) then
            local ox = math.fmod(math.floor(tr.x + 0.5), LATTICE_DX)
            local oy = math.fmod(math.floor(tr.y + 0.5), LATTICE_DY)
            if ox < 0 then
                ox = ox + LATTICE_DX
            end
            if oy < 0 then
                oy = oy + LATTICE_DY
            end
            return ox, oy
        end
    end
    return 20, 420
end

local function snap_lattice(val, origin, step)
    return origin + math.floor((val - origin) / step + 0.5) * step
end

local LATTICE = {}

function LATTICE.scan_template_span(trs, side)
    local best_y, min_x, max_x = nil, 1e9, -1e9
    local is_n = side == 'NORTH'
    for i = 1, #(trs or {}) do
        local t = trs[i]
        if (is_n and t.y > 1000) or ((not is_n) and t.y < -1000) then
            if best_y == nil or (is_n and t.y < best_y) or ((not is_n) and t.y > best_y) then
                best_y = t.y
            end
            min_x = math.min(min_x, t.x)
            max_x = math.max(max_x, t.x)
        end
    end
    return best_y, min_x, max_x
end

function LATTICE.scan_flag_span(flags, side, dir_fwd, best_y, min_x, max_x)
    local is_n = side == 'NORTH'
    for i = 1, #(flags or {}) do
        local f = flags[i]
        min_x = math.min(min_x, f.x)
        max_x = math.max(max_x, f.x)
        local fy = f.y + dir_fwd * 1400
        if best_y == nil then
            best_y = fy
        elseif is_n and fy < best_y and fy > 1600 then
            best_y = math.max(1600, fy)
        elseif (not is_n) and fy > best_y and fy < -1600 then
            best_y = math.min(-1600, fy)
        end
    end
    return best_y, min_x, max_x
end

local function infer_front_y_and_span(board, ctx, cands, side, ox, oy)
    local dir_fwd = side == 'NORTH' and -1 or 1
    local best_y, min_x, max_x = LATTICE.scan_template_span(cands.trenches, side)
    best_y, min_x, max_x = LATTICE.scan_flag_span(ctx.own_flags, side, dir_fwd, best_y, min_x, max_x)
    if best_y == nil then
        local hy = (ctx.own_hq and ctx.own_hq.y) or (side == 'NORTH' and 8400 or -8400)
        best_y = hy + dir_fwd * 4800
    end
    best_y = snap_lattice(best_y, oy, LATTICE_DY)
    best_y = side == 'NORTH' and clamp(best_y, 1600, board.max_y - 2400)
        or clamp(best_y, board.min_y + 2400, -1600)
    if min_x > max_x then
        min_x, max_x = -6000, 6000
    end
    local edge_lo = math.max(board.min_x + 1500, math.min(min_x - 1920, -7600))
    local edge_hi = math.min(board.max_x - 1500, math.max(max_x + 1920, 7600))
    return best_y, snap_lattice(edge_lo, ox, LATTICE_DX), snap_lattice(edge_hi, ox, LATTICE_DX)
end

local function make_fallback_list(side, pref_suf)
    local l_suf = side == 'NORTH' and '_01' or '_02'
    local r_suf = side == 'NORTH' and '_05' or '_04'
    local h_suf = side == 'NORTH' and '' or '_03'
    local order = { l_suf, r_suf, h_suf }
    local out = {}
    for i = 1, #order do
        local s = order[i]
        if s ~= pref_suf then
            out[#out + 1] = {
                obj_type = valid_xml_trench_type('FIRING_TRENCH_BASIC', s),
                facing = SUFFIX_FACING[s],
            }
        end
    end
    return out
end

local WEAPON_MAP = {
    Faction1 = {
        mg_con = 'TRENCH_SPUR_MG_CONCRETE_ALLIES',
        mg_std = 'TRENCH_SPUR_MG_VICKERS',
        mort_con = 'TRENCH_SPUR_MORTAR_CONCRETE_ALLIES',
        mort_std = 'TRENCH_SPUR_MORTAR_STOKES',
    },
    Faction2 = {
        mg_con = 'TRENCH_SPUR_MG_CONCRETE_GERMAN',
        mg_std = 'TRENCH_SPUR_MG_GERMAN',
        mort_con = 'TRENCH_SPUR_MORTAR_CONCRETE_GERMAN',
        mort_std = 'TRENCH_SPUR_MORTAR_GERMAN',
    },
}

local function faction_weapon_types(ctx, profile)
    local wm = WEAPON_MAP[tostring(ctx.faction or '')] or WEAPON_MAP.Faction2
    local has_cmg = profile.concrete_mg == true
    local has_cmort = profile.concrete_mortar == true
    local has_razor = profile.razorwire == true
    return {
        mg = has_cmg and wm.mg_con or wm.mg_std,
        mg_price = has_cmg and 50 or 30,
        mortar = has_cmort and wm.mort_con or wm.mort_std,
        mortar_price = has_cmort and 50 or 30,
        wire = has_razor and 'GRID_PLACE_RAZORWIRE' or 'GRID_PLACE_BARBWIRE',
        wire_price = has_razor and 15 or 7,
    }
end

LATTICE.SIDE_CFG = {
    NORTH = { dir_fwd = -1, l_suf = '_01', r_suf = '_05', h_suf = '', west_suf = '_05', east_suf = '_01' },
    SOUTH = { dir_fwd = 1, l_suf = '_02', r_suf = '_04', h_suf = '_03', west_suf = '_04', east_suf = '_02' },
}

function LATTICE.make_state(board, ctx, base_cands, side)
    local ox, oy = detect_lattice_origin(base_cands.trenches)
    local front_y, x_lo, x_hi = infer_front_y_and_span(board, ctx, base_cands, side, ox, oy)
    local sc = LATTICE.SIDE_CFG[side] or LATTICE.SIDE_CFG.SOUTH
    return {
        cands = {
            trenches = {},
            comms = base_cands.comms or {},
            mgs = {},
            mortars = {},
            wires = {},
            guns = base_cands.guns or {},
        },
        seen_tr = {},
        seen_mg = {},
        seen_m = {},
        seen_w = {},
        seq = 10000,
        side = side,
        ox = ox,
        oy = oy,
        front_y = front_y,
        x_lo = x_lo,
        x_hi = x_hi,
        dir_fwd = sc.dir_fwd,
        dir_back = -sc.dir_fwd,
        l_suf = sc.l_suf,
        r_suf = sc.r_suf,
        h_suf = sc.h_suf,
        west_edge_suf = sc.west_suf,
        east_edge_suf = sc.east_suf,
        span_mid = (x_lo + x_hi) * 0.5,
        wing_band = math.max(1600, (x_hi - x_lo) * 0.28),
        own_flags = ctx.own_flags or {},
    }
end

function LATTICE.classify_wing(st, x)
    if x < st.span_mid - st.wing_band then
        return 'west'
    end
    if x > st.span_mid + st.wing_band then
        return 'east'
    end
    return 'center'
end

function LATTICE.near_flag(st, x, y)
    for i = 1, #st.own_flags do
        if dist(x, y, st.own_flags[i].x, st.own_flags[i].y) <= 2600.0 then
            return true
        end
    end
    return false
end

function LATTICE.add_trench(st, id, ot, x, y, fac, raw, flags_meta)
    local suf = extract_suffix(ot)
    local clean_ot = valid_xml_trench_type('FIRING_TRENCH_BASIC', suf)
    local rfac = resolve_trench_facing(clean_ot, fac, st.side)
    local key = vkey(x, y) .. ':' .. suf
    if st.seen_tr[key] then
        return
    end
    st.seen_tr[key] = true
    local ax, ay, bx, by = trench_endpoints(x, y, suf, false)
    st.cands.trenches[#st.cands.trenches + 1] = {
        id = id,
        obj_type = clean_ot,
        suf = suf,
        x = x,
        y = y,
        facing = rfac,
        v0 = vkey(ax, ay),
        v1 = vkey(bx, by),
        raw = raw,
        is_diagonal = is_diag_suffix(suf),
        is_rear_junction = flags_meta.is_rear_junction == true,
        is_front_flag = flags_meta.is_front_flag == true,
        is_end_flank = flags_meta.is_end_flank == true,
        belt = flags_meta.belt or 'front',
        wing = flags_meta.wing or 'center',
        fallback_types = make_fallback_list(st.side, suf),
    }
end

function LATTICE.add_next_trench(st, suf, x, y, flags_meta)
    st.seq = st.seq + 1
    LATTICE.add_trench(
        st,
        st.seq,
        valid_xml_trench_type('FIRING_TRENCH_BASIC', suf),
        x,
        y,
        SUFFIX_FACING[suf],
        nil,
        flags_meta
    )
end

function LATTICE.add_template_trenches(st, base_trenches)
    for i = 1, #(base_trenches or {}) do
        local t = base_trenches[i]
        local d_behind = (t.y - st.front_y) * st.dir_back
        local belt = d_behind <= 500 and 'front' or (d_behind <= 2200 and 'support' or 'reserve')
        LATTICE.add_trench(st, t.id, t.obj_type, t.x, t.y, t.facing, t.raw, {
            is_rear_junction = t.is_rear_junction or belt ~= 'front',
            is_front_flag = t.is_front_flag or LATTICE.near_flag(st, t.x, t.y),
            belt = belt,
            wing = LATTICE.classify_wing(st, t.x),
        })
    end
end

function LATTICE.add_column_trenches(st, cx)
    local wtag = LATTICE.classify_wing(st, cx)
    local is_west_end = cx <= st.x_lo + 3360
    local is_east_end = cx >= st.x_hi - 3360
    local nf = LATTICE.near_flag(st, cx, st.front_y)
    LATTICE.add_next_trench(st, st.h_suf, cx, st.front_y, { is_front_flag = nf, belt = 'front', wing = wtag })
    if is_west_end then
        LATTICE.add_next_trench(
            st,
            st.west_edge_suf,
            cx,
            st.front_y,
            { is_front_flag = nf, is_end_flank = true, belt = 'front', wing = 'west' }
        )
    end
    if is_east_end then
        LATTICE.add_next_trench(
            st,
            st.east_edge_suf,
            cx,
            st.front_y,
            { is_front_flag = nf, is_end_flank = true, belt = 'front', wing = 'east' }
        )
    end
    for step_r = 2, 3 do
        local ry = st.front_y + st.dir_back * step_r * LATTICE_DY
        local sx = cx + ((step_r == 3) and LATTICE_DX or 0)
        if sx <= st.x_hi then
            local meta = {
                is_rear_junction = true,
                is_front_flag = LATTICE.near_flag(st, sx, ry),
                is_end_flank = is_west_end or is_east_end,
                belt = step_r == 3 and 'reserve' or 'support',
                wing = LATTICE.classify_wing(st, sx),
            }
            LATTICE.add_next_trench(st, st.l_suf, sx, ry, meta)
            LATTICE.add_next_trench(st, st.r_suf, sx, ry, meta)
        end
    end
end

function LATTICE.add_flag_guard_trenches(st)
    -- Include fallback lateral/rear offsets so deep-wood flags (e.g. Bastogne) always have a legal guard trench.
    local guard_offsets = {
        { 0, st.dir_fwd * LATTICE_DY },
        { -LATTICE_DX, st.dir_fwd * LATTICE_DY },
        { LATTICE_DX, st.dir_fwd * LATTICE_DY },
        { 0, st.dir_back * LATTICE_DY },
    }
    for i = 1, #st.own_flags do
        local f = st.own_flags[i]
        local fx = snap_lattice(f.x, st.ox, LATTICE_DX)
        local fy = snap_lattice(f.y, st.oy, LATTICE_DY)
        local wg = LATTICE.classify_wing(st, fx)
        for oi = 1, #guard_offsets do
            local gx = fx + guard_offsets[oi][1]
            local gy = fy + guard_offsets[oi][2]
            LATTICE.add_next_trench(st, st.h_suf, gx, gy, { is_front_flag = true, belt = 'front', wing = wg })
        end
        local by = fy + st.dir_back * LATTICE_DY
        local smeta = { is_rear_junction = true, is_front_flag = true, belt = 'support', wing = wg }
        LATTICE.add_next_trench(st, st.l_suf, fx - LATTICE_DX, by, smeta)
        LATTICE.add_next_trench(st, st.r_suf, fx + LATTICE_DX, by, smeta)
    end
end

function LATTICE.add_firepower_candidates(st, base_cands, wtypes)
    for i = 1, #(base_cands.mgs or {}) do
        local m = base_cands.mgs[i]
        local k = vkey(m.x, m.y) .. ':' .. tostring(math.floor((m.facing or 0) + 0.5))
        if not st.seen_mg[k] then
            st.seen_mg[k] = true
            local suf = extract_suffix(m.obj_type)
            st.cands.mgs[#st.cands.mgs + 1] = {
                id = m.id,
                obj_type = wtypes.mg .. suf,
                x = m.x,
                y = m.y,
                facing = m.facing,
                weapon_kind = m.weapon_kind or 'spur_mg',
                price = wtypes.mg_price,
                raw = m.raw,
            }
        end
    end
    local mg_specs = st.side == 'NORTH'
            and {
                { suf = '_04', fac = 59.04 },
                { suf = '_05', fac = 120.96 },
                { suf = '', fac = 90.0 },
            }
        or {
            { suf = '_01', fac = 239.04 },
            { suf = '_02', fac = 300.96 },
            { suf = '_03', fac = 270.0 },
        }
    local mx = st.x_lo
    while mx <= st.x_hi do
        LATTICE.add_firepower_column(st, mx, wtypes, mg_specs)
        mx = mx + 1440
    end
    LATTICE.append_unique_items(st.cands.mortars, st.seen_m, base_cands.mortars)
    LATTICE.append_unique_items(st.cands.wires, st.seen_w, base_cands.wires)
end

function LATTICE.add_firepower_column(st, mx, wtypes, mg_specs)
    for step_r = 0, 1 do
        local sy = st.front_y + st.dir_back * (step_r * LATTICE_DY + 320)
        for s = 1, #mg_specs do
            local sp = mg_specs[s]
            local k = vkey(mx, sy) .. ':' .. tostring(math.floor(sp.fac + 0.5))
            if not st.seen_mg[k] then
                st.seen_mg[k] = true
                st.seq = st.seq + 1
                st.cands.mgs[#st.cands.mgs + 1] = {
                    id = st.seq,
                    obj_type = wtypes.mg .. sp.suf,
                    x = mx,
                    y = sy,
                    facing = sp.fac,
                    weapon_kind = 'spur_mg',
                    is_rear_oblique = step_r >= 1 and sp.suf ~= '' and sp.suf ~= '_03',
                    price = wtypes.mg_price,
                }
            end
        end
    end
    local my = st.front_y + st.dir_back * 1600
    local mk = vkey(mx, my)
    if not st.seen_m[mk] then
        st.seen_m[mk] = true
        st.seq = st.seq + 1
        st.cands.mortars[#st.cands.mortars + 1] = {
            id = st.seq,
            obj_type = wtypes.mortar,
            x = mx,
            y = my,
            facing = st.side == 'NORTH' and 180.0 or 0.0,
            price = wtypes.mortar_price,
        }
    end
    local wy = st.front_y + st.dir_fwd * 1000
    local wk = vkey(mx, wy)
    if not st.seen_w[wk] then
        st.seen_w[wk] = true
        st.seq = st.seq + 1
        local wsuf = st.side == 'NORTH' and '_00' or '_03'
        st.cands.wires[#st.cands.wires + 1] = {
            id = st.seq,
            obj_type = wtypes.wire .. wsuf,
            x = mx,
            y = wy,
            facing = st.side == 'NORTH' and 270.0 or 90.0,
            price = wtypes.wire_price,
        }
    end
end

function LATTICE.append_unique_items(dest, seen, items)
    for i = 1, #(items or {}) do
        local item = items[i]
        local k = vkey(item.x, item.y)
        if not seen[k] then
            seen[k] = true
            dest[#dest + 1] = item
        end
    end
end

local function enrich_lattice_candidates(board, ctx, profile, base_cands, side)
    local st = LATTICE.make_state(board, ctx, base_cands, side)
    LATTICE.add_template_trenches(st, base_cands.trenches)
    local cx = st.x_lo
    while cx <= st.x_hi do
        LATTICE.add_column_trenches(st, cx)
        cx = cx + 960
    end
    LATTICE.add_flag_guard_trenches(st)
    LATTICE.add_firepower_candidates(st, base_cands, faction_weapon_types(ctx, profile))
    return st.cands, st.front_y, st.x_lo, st.x_hi
end

local function faces_forward_half(core, facing_deg, fwd_y)
    if fwd_y == nil or fwd_y == 0 then
        return true
    end
    return (core.sin_deg(tonumber(facing_deg) or 0.0) * fwd_y) > -0.15
end

local function near_own_flag(cand, own_flags)
    if cand.is_front_flag == true then
        return true
    end
    for i = 1, #(own_flags or {}) do
        if dist(cand.x, cand.y, own_flags[i].x, own_flags[i].y) <= 2800.0 then
            return true
        end
    end
    return false
end

local function build_edge_and_flank_points(board, front_y, x_lo, x_hi, side, ctx)
    local dir_fwd = side == 'NORTH' and -1 or 1
    local west_edge_x = board.min_x + 850.0
    local east_edge_x = board.max_x - 850.0
    local pts = {
        { x = west_edge_x, y = front_y + dir_fwd * 1200.0, kind = 'edge_west' },
        { x = west_edge_x + 400.0, y = front_y, kind = 'edge_west' },
        { x = east_edge_x, y = front_y + dir_fwd * 1200.0, kind = 'edge_east' },
        { x = east_edge_x - 400.0, y = front_y, kind = 'edge_east' },
        { x = x_lo - 600.0, y = front_y + dir_fwd * 400.0, kind = 'end_west' },
        { x = x_hi + 600.0, y = front_y + dir_fwd * 400.0, kind = 'end_east' },
    }
    for i = 1, #(ctx.forest_exits or {}) do
        pts[#pts + 1] = { x = ctx.forest_exits[i].x, y = ctx.forest_exits[i].y, kind = 'forest' }
    end
    return pts
end

local function score_legacy_trench(core, data, cand, ctx, existing_sectors, tier)
    local sec = core.build_sector(data, cand.id, 'trench', cand.x, cand.y, cand.facing, tier)
    if not sec then
        return 0.0, nil
    end
    local score = 0.0
    local fronts = ctx.front_targets or {}
    for i = 1, #fronts do
        local ft = fronts[i]
        if core.sector_covers_point(sec, ft.x, ft.y) then
            score = score + 10.0
            local with_cand = {}
            for j = 1, #existing_sectors do
                with_cand[j] = existing_sectors[j]
            end
            with_cand[#with_cand + 1] = sec
            if not core.distinct_angles_cover(existing_sectors, ft.x, ft.y, 20.0) then
                if core.distinct_angles_cover(with_cand, ft.x, ft.y, 20.0) then
                    score = score + 14.0
                end
            end
        end
    end
    for i = 1, #(ctx.forest_exits or {}) do
        if core.sector_covers_point(sec, ctx.forest_exits[i].x, ctx.forest_exits[i].y) then
            score = score + 12.0
        end
    end
    if near_own_flag(cand, ctx.own_flags) and faces_forward_half(core, cand.facing, ctx.fwd_y) then
        score = score + 8.0
    end
    if cand.is_diagonal then
        score = score + 3.0
    end
    if cand.is_rear_junction then
        score = score + 4.0
    end
    return score, sec
end

local function is_complementary_suf(side, sa, sb)
    if side == 'NORTH' then
        return (sa == '_01' and sb == '_05') or (sa == '_05' and sb == '_01')
    end
    return (sa == '_02' and sb == '_04') or (sa == '_04' and sb == '_02')
end

local function min_dist_trenches(x, y, list)
    local best = 1e9
    for i = 1, #list do
        local d = dist(x, y, list[i].x, list[i].y)
        if d < best then
            best = d
        end
    end
    return best
end

local function has_trench_near(list, x, y, r)
    for i = 1, #list do
        if dist(x, y, list[i].x, list[i].y) <= r then
            return true
        end
    end
    return false
end

function LATTICE.any_sector_covers(core, sectors, x, y)
    for j = 1, #sectors do
        if core.sector_covers_point(sectors[j], x, y) then
            return true
        end
    end
    return false
end

function LATTICE.built_wing_ends(built_trenches)
    local has_w, has_e = false, false
    for i = 1, #built_trenches do
        local bt = built_trenches[i]
        if bt.is_diag and bt.wing == 'west' then
            has_w = true
        elseif bt.is_diag and bt.wing == 'east' then
            has_e = true
        end
    end
    return has_w, has_e
end

function LATTICE.score_front_flags_and_ends(cand, board, own_flags)
    local score = 0.0
    for i = 1, #(own_flags or {}) do
        local fl = own_flags[i]
        local d = dist(cand.x, cand.y, fl.x, fl.y)
        if d <= 2600.0 and not has_trench_near(board.built_trenches, fl.x, fl.y, 2600.0) then
            score = score + 40.0 + (1.0 - d / 2800.0) * 10.0
        end
    end
    if cand.is_end_flank and cand.is_diagonal then
        local has_w, has_e = LATTICE.built_wing_ends(board.built_trenches)
        local need_wing = (cand.wing == 'west' and not has_w) or (cand.wing == 'east' and not has_e)
        if need_wing then
            local span_half = math.max(1.0, (board.max_x - board.min_x) * 0.5)
            score = score + 38.0 + clamp(math.abs(cand.x) / span_half, 0.0, 1.0) * 14.0
        end
    end
    return score
end

local function score_front_lattice_cand(core, data, cand, board, ctx, edge_pts, sectors, tier)
    local sec = core.build_sector(data, cand.id, 'trench', cand.x, cand.y, cand.facing, tier)
    if not sec then
        return -1e9, nil
    end
    local score = LATTICE.score_front_flags_and_ends(cand, board, ctx.own_flags)
    for i = 1, #edge_pts do
        local ep = edge_pts[i]
        if core.sector_covers_point(sec, ep.x, ep.y) then
            local already = LATTICE.any_sector_covers(core, sectors, ep.x, ep.y)
            score = score + (already and 3.0 or 14.0)
        end
    end
    local md = min_dist_trenches(cand.x, cand.y, board.built_trenches)
    if md < 1500 then
        score = score - 25.0
    elseif md >= 1800 and md <= 3600 then
        score = score + 8.0
    elseif md > 3600 then
        score = score + 5.0
    end
    return score + (cand.raw ~= nil and 4.0 or 0.0), sec
end

local function collect_built_front_targets(board, side, ctx, edge_pts)
    local dir_fwd = side == 'NORTH' and -1 or 1
    local targets = {}
    for i = 1, #board.built_trenches do
        local t = board.built_trenches[i]
        if t.is_front then
            -- Center (covered from behind when front trench falls!) + both ends + inward roll-up lane
            targets[#targets + 1] = { x = t.x, y = t.y, kind = 'front_center', w = 18.0 }
            targets[#targets + 1] = { x = t.ax, y = t.ay + dir_fwd * 200, kind = 'front_end', w = 14.0 }
            targets[#targets + 1] = { x = t.bx, y = t.by + dir_fwd * 200, kind = 'front_end', w = 14.0 }
            local inward_dx = t.wing == 'west' and 900.0 or (t.wing == 'east' and -900.0 or 0.0)
            if inward_dx ~= 0.0 then
                targets[#targets + 1] = { x = t.x + inward_dx, y = t.y, kind = 'rollup', w = 16.0 }
            end
        end
    end
    for i = 1, #(ctx.own_flags or {}) do
        local fl = ctx.own_flags[i]
        targets[#targets + 1] = { x = fl.x, y = fl.y, kind = 'flag', w = 16.0 }
        targets[#targets + 1] = { x = fl.x, y = fl.y + dir_fwd * 750, kind = 'flag_approach', w = 10.0 }
    end
    for i = 1, #edge_pts do
        targets[#targets + 1] = { x = edge_pts[i].x, y = edge_pts[i].y, kind = edge_pts[i].kind, w = 15.0 }
    end
    return targets
end

function LATTICE.score_reserve_targets(core, cand, sec, targets, sectors, with_cand, side)
    local score, covered_behind = 0.0, false
    for i = 1, #targets do
        local tg = targets[i]
        if core.sector_covers_point(sec, tg.x, tg.y) then
            local behind = (side == 'NORTH' and cand.y > tg.y + 300)
                or (side == 'SOUTH' and cand.y < tg.y - 300)
            if tg.kind == 'front_center' and behind then
                covered_behind = true
            end
            if not LATTICE.any_sector_covers(core, sectors, tg.x, tg.y) then
                score = score + tg.w * (behind and 1.35 or 1.0)
            elseif
                not core.distinct_angles_cover(sectors, tg.x, tg.y, 25.0)
                and core.distinct_angles_cover(with_cand, tg.x, tg.y, 25.0)
            then
                score = score + tg.w * 1.15
            else
                score = score + tg.w * 0.12
            end
        end
    end
    return score + (covered_behind and 10.0 or 0.0)
end

function LATTICE.wing_diag_pair_score(cand, bt, side)
    local d = dist(cand.x, cand.y, bt.x, bt.y)
    if cand.is_diagonal and is_complementary_suf(side, cand.suf, bt.suf) then
        return (d >= 700 and d <= 2800) and 22.0 or 0.0
    end
    return d < 1800 and -14.0 or 0.0
end

function LATTICE.diag_balance_bonus(cand, l_suf, same_l, same_r)
    if not cand.is_diagonal then
        return 0.0
    end
    local my_cnt = cand.suf == l_suf and same_l or same_r
    local oth_cnt = cand.suf == l_suf and same_r or same_l
    if my_cnt > 0 then
        return 0.0
    end
    return oth_cnt > 0 and 24.0 or 12.0
end

function LATTICE.score_triangle_complement(cand, built_trenches, side)
    local score, same_l, same_r = 0.0, 0, 0
    local l_suf = side == 'NORTH' and '_01' or '_02'
    for i = 1, #built_trenches do
        local bt = built_trenches[i]
        if not bt.is_front and bt.is_diag then
            if bt.wing == cand.wing then
                if bt.suf == l_suf then
                    same_l = same_l + 1
                else
                    same_r = same_r + 1
                end
            end
            score = score + LATTICE.wing_diag_pair_score(cand, bt, side)
        end
    end
    return score + LATTICE.diag_balance_bonus(cand, l_suf, same_l, same_r)
end

local function score_reserve_triangle_cand(core, data, cand, board, targets, sectors, tier, side)
    local sec = core.build_sector(data, cand.id, 'trench', cand.x, cand.y, cand.facing, tier)
    if not sec then
        return -1e9, nil
    end
    local with_cand = {}
    for j = 1, #sectors do
        with_cand[j] = sectors[j]
    end
    with_cand[#with_cand + 1] = sec
    local score = (cand.is_diagonal and 18.0 or -12.0)
        + LATTICE.score_reserve_targets(core, cand, sec, targets, sectors, with_cand, side)
        + LATTICE.score_triangle_complement(cand, board.built_trenches, side)
    if min_dist_trenches(cand.x, cand.y, board.built_trenches) < 1100 then
        score = score - 22.0
    end
    return score, sec
end

local function make_planned_trench(cand, price, is_front, reason)
    return {
        kind = 'trench',
        id = cand.id,
        obj_type = cand.obj_type or 'FIRING_TRENCH_BASIC',
        x = cand.x,
        y = cand.y,
        facing = cand.facing,
        is_rear_junction = (not is_front) or (cand.is_rear_junction == true),
        is_front_flag = cand.is_front_flag == true,
        is_diagonal = cand.is_diagonal == true,
        is_end_flank = cand.is_end_flank == true,
        fallback_types = cand.fallback_types,
        cost = price,
        reason = reason,
    }
end

local function make_anchor_chevron_cand(id, x, y, suf, side, wing)
    local ot = valid_xml_trench_type('FIRING_TRENCH_BASIC', suf)
    local fac = SUFFIX_FACING[suf] or (side == 'NORTH' and 270.0 or 90.0)
    local ax, ay, bx, by = trench_endpoints(x, y, suf, false)
    local fb_sufs = suf == '_01' and { '_02', '' }
        or (suf == '_05' and { '_04', '' } or (suf == '_02' and { '_01', '_03' } or { '_05', '_03' }))
    local fb = {}
    for i = 1, #fb_sufs do
        fb[i] = {
            obj_type = valid_xml_trench_type('FIRING_TRENCH_BASIC', fb_sufs[i]),
            facing = SUFFIX_FACING[fb_sufs[i]],
        }
    end
    return {
        id = id,
        obj_type = ot,
        suf = suf,
        x = x,
        y = y,
        facing = fac,
        v0 = vkey(ax, ay),
        v1 = vkey(bx, by),
        is_diagonal = true,
        is_rear_junction = true,
        is_front_flag = false,
        is_end_flank = true,
        belt = 'reserve',
        wing = wing,
        fallback_types = fb,
    }
end

local function los_clear_to(board, ax, ay, bx, by)
    if board.terrain_ok_fn == nil then
        return true
    end
    local ts = { 0.16, 0.33, 0.50, 0.67, 0.84 }
    for i = 1, #ts do
        local t = ts[i]
        local px = ax + (bx - ax) * t
        local py = ay + (by - ay) * t
        local ok, res = pcall(board.terrain_ok_fn, px, py, 'los')
        if not ok or res == false then
            return false
        end
    end
    return true
end

function LATTICE.try_place_chevron_leg(p, sp, require_los)
    local dy_steps = { 3 * LATTICE_DY, 2 * LATTICE_DY }
    for di = 1, #dy_steps do
        local ry = p.anchor.y + p.dir_back * dy_steps[di]
        for xi = 1, #sp.dx_list do
            local rx = p.anchor.x + p.inward * sp.dx_list[xi]
            p.seq_box.id = p.seq_box.id + 1
            local cand = make_anchor_chevron_cand(p.seq_box.id, rx, ry, sp.suf, p.side, p.wing)
            local los_ok = require_los == 0
                or (
                    los_clear_to(p.board, cand.x, cand.y, p.rollup_mid_x, p.anchor.y)
                    and los_clear_to(p.board, cand.x, cand.y, p.anchor.x, p.anchor.y)
                )
            if los_ok and site_legal(p.board, 'trench', cand.x, cand.y, cand.v0, cand.v1) then
                local sec = p.core.build_sector(p.data, cand.id, 'trench', cand.x, cand.y, cand.facing, p.tier)
                if sec then
                    p.sectors[#p.sectors + 1] = sec
                    board_record_work(p.board, 'trench', cand.x, cand.y, cand.obj_type, cand.facing, {
                        is_front = false,
                        wing = p.wing,
                    })
                    p.chosen[#p.chosen + 1] =
                        make_planned_trench(cand, p.price, false, 'triangular_wing_chevron')
                    return true
                end
            end
        end
    end
    return false
end

LATTICE.CHEVRON_LEG_SUF = {
    NORTH = { west = { '_01', '_05' }, east = { '_05', '_01' } },
    SOUTH = { west = { '_02', '_04' }, east = { '_04', '_02' } },
}

local function place_wing_chevron_legs(
    data,
    core,
    board,
    anchor,
    side,
    wing,
    chosen,
    sectors,
    tier,
    price,
    budget,
    spent,
    seq_box
)
    if not anchor then
        return spent
    end
    local inward = wing == 'west' and 1 or -1
    local pair = (LATTICE.CHEVRON_LEG_SUF[side] or LATTICE.CHEVRON_LEG_SUF.SOUTH)[wing]
    local leg_specs = {
        { suf = pair[1], dx_list = { 480, 0, 960, 1440 } },
        { suf = pair[2], dx_list = { 1920, 1440, 2400, 960, 2880 } },
    }
    local p = {
        data = data,
        core = core,
        board = board,
        anchor = anchor,
        side = side,
        wing = wing,
        chosen = chosen,
        sectors = sectors,
        tier = tier,
        price = price,
        seq_box = seq_box,
        dir_back = side == 'NORTH' and 1 or -1,
        inward = inward,
        rollup_mid_x = anchor.x + inward * 900.0,
    }
    for li = 1, #leg_specs do
        if spent + price > budget or not board_has_work_slot(board) then
            break
        end
        if
            LATTICE.try_place_chevron_leg(p, leg_specs[li], 1)
            or LATTICE.try_place_chevron_leg(p, leg_specs[li], 0)
        then
            spent = spent + price
        end
    end
    return spent
end

function LATTICE.commit_picked_trench(st, pick, is_front, reason)
    st.used[pick.cand.id] = true
    st.spent = st.spent + st.price
    st.sectors[#st.sectors + 1] = pick.sector
    board_record_work(st.board, 'trench', pick.cand.x, pick.cand.y, pick.cand.obj_type, pick.cand.facing, {
        is_front = is_front,
        wing = pick.cand.wing,
    })
    st.chosen[#st.chosen + 1] = make_planned_trench(pick.cand, st.price, is_front, reason)
end

function LATTICE.pick_and_commit_best(st, scored, is_front, reason_fn)
    if #scored == 0 then
        return false
    end
    local pick = st.core.pick_near_best(st.rng, scored, st.data.TIE_EQUIVALENCE_BAND * 0.5)
    if not pick then
        return false
    end
    LATTICE.commit_picked_trench(st, pick, is_front, reason_fn(pick.cand))
    return true
end

function LATTICE.pick_front_stage(st, front_cap)
    local function front_reason(cand)
        return cand.is_end_flank and 'bent_back_flank_end' or 'front_flag_belt'
    end
    while #st.chosen < front_cap and st.spent + st.price <= st.budget and board_has_work_slot(st.board) do
        local scored = {}
        for i = 1, #st.trench_cands do
            local c = st.trench_cands[i]
            if
                not st.used[c.id]
                and c.belt == 'front'
                and site_legal(st.board, 'trench', c.x, c.y, c.v0, c.v1)
            then
                local sc, sec = score_front_lattice_cand(
                    st.core,
                    st.data,
                    c,
                    st.board,
                    st.ctx,
                    st.edge_pts,
                    st.sectors,
                    st.tier
                )
                if sc > 0 then
                    scored[#scored + 1] = { cand = c, score = sc, sector = sec }
                end
            end
        end
        if not LATTICE.pick_and_commit_best(st, scored, true, front_reason) then
            break
        end
    end
end

function LATTICE.find_built_front_anchors(built_trenches)
    local west_anchor, east_anchor = nil, nil
    for i = 1, #built_trenches do
        local bt = built_trenches[i]
        if bt.is_front then
            if west_anchor == nil or bt.x < west_anchor.x then
                west_anchor = bt
            end
            if east_anchor == nil or bt.x > east_anchor.x then
                east_anchor = bt
            end
        end
    end
    return west_anchor, east_anchor
end

function LATTICE.pick_template_rear_junction(st, total_cap)
    for i = 1, #st.trench_cands do
        if #st.chosen >= total_cap or st.spent + st.price > st.budget or not board_has_work_slot(st.board) then
            return
        end
        local c = st.trench_cands[i]
        if
            not st.used[c.id]
            and c.raw ~= nil
            and c.is_rear_junction
            and c.belt ~= 'front'
            and site_legal(st.board, 'trench', c.x, c.y, c.v0, c.v1)
        then
            local sec = st.core.build_sector(st.data, c.id, 'trench', c.x, c.y, c.facing, st.tier)
            if sec then
                st.used[c.id] = true
                st.spent = st.spent + st.price
                st.sectors[#st.sectors + 1] = sec
                board_record_work(
                    st.board,
                    'trench',
                    c.x,
                    c.y,
                    c.obj_type,
                    c.facing,
                    { is_front = false, wing = c.wing }
                )
                st.chosen[#st.chosen + 1] = make_planned_trench(c, st.price, false, 'template_rear_junction')
                return
            end
        end
    end
end

function LATTICE.pick_reserve_stage(st, total_cap, min_x_in, max_x_in)
    local function reserve_reason()
        return 'triangular_reserve_cover'
    end
    while #st.chosen < total_cap and st.spent + st.price <= st.budget and board_has_work_slot(st.board) do
        local targets = collect_built_front_targets(st.board, st.side, st.ctx, st.edge_pts)
        local scored = {}
        for i = 1, #st.trench_cands do
            local c = st.trench_cands[i]
            if
                not st.used[c.id]
                and c.belt ~= 'front'
                and c.x >= min_x_in
                and c.x <= max_x_in
                and site_legal(st.board, 'trench', c.x, c.y, c.v0, c.v1)
            then
                local sc, sec = score_reserve_triangle_cand(
                    st.core,
                    st.data,
                    c,
                    st.board,
                    targets,
                    st.sectors,
                    st.tier,
                    st.side
                )
                if sc > 0 then
                    scored[#scored + 1] = { cand = c, score = sc, sector = sec }
                end
            end
        end
        if not LATTICE.pick_and_commit_best(st, scored, false, reserve_reason) then
            break
        end
    end
end

local function pick_lattice_trenches(
    data,
    core,
    rng,
    board,
    trench_cands,
    ctx,
    budget,
    sectors,
    tier,
    side,
    role,
    edge_pts
)
    local st = {
        data = data,
        core = core,
        rng = rng,
        board = board,
        trench_cands = trench_cands,
        ctx = ctx,
        budget = budget,
        sectors = sectors,
        tier = tier,
        side = side,
        edge_pts = edge_pts,
        chosen = {},
        spent = 0,
        used = {},
        price = data.TRENCH_TIERS[1].price,
    }
    local total_cap = role == 'attack' and 11 or 14
    LATTICE.pick_front_stage(st, role == 'attack' and 5 or 6)
    local west_anchor, east_anchor = LATTICE.find_built_front_anchors(board.built_trenches)
    local seq_box = { id = 35000 }
    if west_anchor then
        st.spent = place_wing_chevron_legs(
            data,
            core,
            board,
            west_anchor,
            side,
            'west',
            st.chosen,
            sectors,
            tier,
            st.price,
            budget,
            st.spent,
            seq_box
        )
    end
    if
        east_anchor
        and (not west_anchor or dist(east_anchor.x, east_anchor.y, west_anchor.x, west_anchor.y) >= 2400)
    then
        st.spent = place_wing_chevron_legs(
            data,
            core,
            board,
            east_anchor,
            side,
            'east',
            st.chosen,
            sectors,
            tier,
            st.price,
            budget,
            st.spent,
            seq_box
        )
    end
    LATTICE.pick_template_rear_junction(st, total_cap)
    local min_x_in = west_anchor and west_anchor.x or (board.min_x + 600)
    local max_x_in = east_anchor and east_anchor.x or (board.max_x - 600)
    LATTICE.pick_reserve_stage(st, total_cap, min_x_in, max_x_in)
    return st.chosen, st.spent
end

local function pick_legacy_trenches(data, core, rng, board, trench_cands, ctx, budget, sectors, tier)
    local chosen = {}
    local spent = 0
    local used = {}
    local price = data.TRENCH_TIERS[1].price
    while spent + price <= budget and board_has_work_slot(board) do
        local scored = {}
        for i = 1, #trench_cands do
            local c = trench_cands[i]
            if not used[c.id] and site_legal(board, 'trench', c.x, c.y, nil, nil) then
                local sc, sec = score_legacy_trench(core, data, c, ctx, sectors, tier)
                if sc > 0 then
                    scored[#scored + 1] = { cand = c, score = sc, sector = sec }
                end
            end
        end
        if #scored == 0 then
            break
        end
        local pick = core.pick_near_best(rng, scored, data.TIE_EQUIVALENCE_BAND)
        if not pick then
            break
        end
        used[pick.cand.id] = true
        spent = spent + price
        sectors[#sectors + 1] = pick.sector
        board_record_work(
            board,
            'trench',
            pick.cand.x,
            pick.cand.y,
            pick.cand.obj_type or 'FIRING_TRENCH_BASIC',
            pick.cand.facing,
            {
                is_front = pick.cand.is_front_flag == true,
            }
        )
        chosen[#chosen + 1] =
            make_planned_trench(pick.cand, price, pick.cand.is_front_flag == true, 'triangular_covering_fire')
    end
    return chosen, spent
end

local COMM = {}

function COMM.reconstruct_path(board, prev, found_k, side)
    local rev, walk = {}, found_k
    while prev[walk] ~= nil do
        rev[#rev + 1] = prev[walk]
        walk = prev[walk].from
    end
    local path = {}
    for i = #rev, 1, -1 do
        local s = rev[i]
        board.comm_seq = board.comm_seq + 1
        local suf = side == 'NORTH' and s.st.sn or s.st.ss
        local fac = side == 'NORTH' and s.st.fn or s.st.fs
        path[#path + 1] = {
            kind = 'comm',
            id = 50000 + board.comm_seq,
            obj_type = 'COMMUNICATION_TRENCH_TRIANGLE_TEST' .. suf,
            x = (s.ax + s.bx) * 0.5,
            y = (s.ay + s.by) * 0.5,
            facing = fac,
            v0 = vkey(s.ax, s.ay),
            v1 = vkey(s.bx, s.by),
            cost = 2,
            reason = 'bfs_connect_components_no_dead_end',
        }
    end
    return path
end

local function bfs_comm_path(board, src, is_goal_fn, max_hops, side)
    local queue = { { k = src.k, x = src.x, y = src.y, d = 0 } }
    local head, visited, prev, found_k = 1, { [src.k] = true }, {}, nil
    while head <= #queue and not found_k do
        local cur = queue[head]
        head = head + 1
        if cur.d >= max_hops then
            break
        end
        for si = 1, #COMM_STEPS do
            local st = COMM_STEPS[si]
            local nx, ny = cur.x + st.dx, cur.y + st.dy
            local nk = vkey(nx, ny)
            local cx, cy = (cur.x + nx) * 0.5, (cur.y + ny) * 0.5
            local in_half = (side == 'NORTH' and cy >= 1000) or (side == 'SOUTH' and cy <= -1000)
            if not visited[nk] and in_half and site_legal(board, 'comm', cx, cy, cur.k, nk) then
                visited[nk] = true
                prev[nk] = { from = cur.k, ax = cur.x, ay = cur.y, bx = nx, by = ny, st = st }
                if is_goal_fn(nk) then
                    found_k = nk
                    break
                end
                queue[#queue + 1] = { k = nk, x = nx, y = ny, d = cur.d + 1 }
            end
        end
    end
    return found_k and COMM.reconstruct_path(board, prev, found_k, side) or nil
end

local function lattice_parity_ok(ax, ay, bx, by)
    local dx = math.floor(math.abs(bx - ax) + 0.5)
    local dy = math.floor(math.abs(by - ay) + 0.5)
    if (dx % LATTICE_DX) ~= 0 or (dy % LATTICE_DY) ~= 0 then
        return false
    end
    local sx = math.floor(dx / LATTICE_DX)
    local sy = math.floor(dy / LATTICE_DY)
    return ((sx + sy) % 2) == 0
end

function COMM.collect_anchor_pairs(board, failed_pairs)
    local anchors = {}
    for vk in pairs(board.anchor_vertices) do
        local ax, ay = parse_vkey(vk)
        if ax and ay then
            anchors[#anchors + 1] = { k = vk, x = ax, y = ay, root = board.uf.find(vk) }
        end
    end
    table.sort(anchors, function(a, b)
        return a.k < b.k
    end)
    local pairs_list = {}
    for i = 1, #anchors do
        for j = i + 1, #anchors do
            local a, b = anchors[i], anchors[j]
            local pk = edge_key(a.k, b.k)
            if a.root ~= b.root and not failed_pairs[pk] and lattice_parity_ok(a.x, a.y, b.x, b.y) then
                local d = dist(a.x, a.y, b.x, b.y)
                if d >= 600 and d <= 4500 then
                    local sc = d - (math.abs(a.y - b.y) >= 600 and 450 or 0)
                    pairs_list[#pairs_list + 1] = { a = a, b = b, sc = sc, pk = pk }
                end
            end
        end
    end
    table.sort(pairs_list, function(p, q)
        if math.abs(p.sc - q.sc) > 1e-3 then
            return p.sc < q.sc
        end
        return p.pk < q.pk
    end)
    return pairs_list
end

function COMM.try_connect_one_pair(board, pairs_list, failed_pairs, rem_segs, side, price, chosen)
    local tries = math.min(12, #pairs_list)
    local max_hops = math.min(4, rem_segs)
    for ti = 1, tries do
        local pr = pairs_list[ti]
        local dst_root = pr.b.root
        local path = bfs_comm_path(board, pr.a, function(nk)
            return board.anchor_vertices[nk] == true and board.uf.find(nk) == dst_root
        end, max_hops, side)
        if path and #path > 0 and #path <= rem_segs then
            for i = 1, #path do
                local seg = path[i]
                board_record_work(board, 'comm', seg.x, seg.y, seg.obj_type, seg.facing)
                chosen[#chosen + 1] = seg
            end
            return #path * price
        end
        failed_pairs[pr.pk] = true
    end
    return 0
end

local function pick_bfs_comms(board, budget, side, role)
    local max_segs = role == 'attack' and 6 or 10
    local chosen, spent, price, failed_pairs = {}, 0, 2, {}
    for _ = 1, 6 do
        local rem_segs = math.min(
            max_segs - #chosen,
            math.floor((budget - spent) / price),
            board.max_works - board.total_works
        )
        if rem_segs <= 0 then
            break
        end
        local pairs_list = COMM.collect_anchor_pairs(board, failed_pairs)
        if #pairs_list == 0 then
            break
        end
        local added_cost =
            COMM.try_connect_one_pair(board, pairs_list, failed_pairs, rem_segs, side, price, chosen)
        if added_cost <= 0 then
            break
        end
        spent = spent + added_cost
    end
    return chosen, spent
end

function COMM.is_legacy_comm_eligible(c, valid_trench_ids, spent, price, budget, board)
    if c.a_id == nil or c.b_id == nil or spent + price > budget or not board_has_work_slot(board) then
        return false
    end
    return valid_trench_ids == nil or (valid_trench_ids[c.a_id] == true and valid_trench_ids[c.b_id] == true)
end

local function pick_connected_comms(comm_cands, existing_links, budget, valid_trench_ids, board)
    local uf = make_uf()
    for i = 1, #existing_links do
        uf.union(existing_links[i][1], existing_links[i][2])
    end
    local chosen, spent = {}, 0
    for i = 1, #comm_cands do
        local c = comm_cands[i]
        local price = tonumber(c.price) or 2
        if
            COMM.is_legacy_comm_eligible(c, valid_trench_ids, spent, price, budget, board)
            and uf.union(c.a_id, c.b_id)
        then
            spent = spent + price
            local ot = c.obj_type or 'COMMUNICATION_TRENCH_TRIANGLE_TEST'
            if string.upper(ot) == 'COMMUNICATION_TRENCH_00' then
                ot = 'COMMUNICATION_TRENCH_TRIANGLE_TEST'
            end
            board_record_work(board, 'comm', c.x or 0, c.y or 0, ot, c.facing or 0)
            chosen[#chosen + 1] = {
                kind = 'comm',
                id = c.id,
                obj_type = ot,
                x = c.x,
                y = c.y,
                facing = c.facing or 0,
                a_id = c.a_id,
                b_id = c.b_id,
                cost = price,
                reason = 'connect_trench_components_no_dead_end',
            }
        end
    end
    return chosen, spent
end

function COMM.score_covered_points(core, sec, pts, weight)
    local sum = 0.0
    for i = 1, #(pts or {}) do
        if core.sector_covers_point(sec, pts[i].x, pts[i].y) then
            sum = sum + weight
        end
    end
    return sum
end

local function score_mg_site(core, data, cand, ctx, mg_sectors, extra_pts)
    local sec = core.build_sector(data, cand.id, cand.weapon_kind or 'spur_mg', cand.x, cand.y, cand.facing, 1)
    if not sec then
        return 0.0, nil
    end
    local with_cand = {}
    for j = 1, #mg_sectors do
        with_cand[j] = mg_sectors[j]
    end
    with_cand[#with_cand + 1] = sec
    local score = (cand.is_rear_oblique and 6.0 or 0.0)
        + COMM.score_covered_points(core, sec, ctx.forest_exits, 18.0)
        + COMM.score_covered_points(core, sec, extra_pts, 14.0)
    for i = 1, #(ctx.wire_gaps or {}) do
        local g = ctx.wire_gaps[i]
        if core.sector_covers_point(sec, g.x, g.y) then
            score = score + 15.0
            if
                not core.distinct_angles_cover(mg_sectors, g.x, g.y, 20.0)
                and core.distinct_angles_cover(with_cand, g.x, g.y, 20.0)
            then
                score = score + 20.0
            end
        end
    end
    return score, sec
end

local function separated_from(cand, placed, min_spacing)
    for i = 1, #placed do
        if dist(cand.x, cand.y, placed[i].x, placed[i].y) < min_spacing then
            return false
        end
    end
    return true
end

function COMM.can_place_mg(c, used_mg, spent, price, mg_budget, placed_mgs, min_sep, use_lattice, board)
    return not used_mg[c.id]
        and spent + price <= mg_budget
        and separated_from(c, placed_mgs, min_sep)
        and (not use_lattice or site_legal(board, 'mg', c.x, c.y, nil, nil))
end

local function pick_mgs(
    data,
    core,
    rng,
    board,
    mg_cands,
    ctx,
    mg_budget,
    all_sectors,
    max_mgs,
    extra_pts,
    use_lattice
)
    local chosen, mg_sectors, placed_mgs, used_mg, spent = {}, {}, {}, {}, 0
    local min_sep = use_lattice and 1600 or 600
    while #chosen < max_mgs and board_has_work_slot(board) do
        local scored = {}
        for i = 1, #mg_cands do
            local c = mg_cands[i]
            local price = tonumber(c.price) or 30
            if
                COMM.can_place_mg(c, used_mg, spent, price, mg_budget, placed_mgs, min_sep, use_lattice, board)
            then
                local sc, sec = score_mg_site(core, data, c, ctx, mg_sectors, extra_pts)
                if sc > 0 then
                    scored[#scored + 1] = { cand = c, score = sc, sector = sec, price = price }
                end
            end
        end
        local pick = #scored > 0 and core.pick_near_best(rng, scored, data.TIE_EQUIVALENCE_BAND) or nil
        if not pick then
            break
        end
        used_mg[pick.cand.id] = true
        spent = spent + pick.price
        mg_sectors[#mg_sectors + 1] = pick.sector
        all_sectors[#all_sectors + 1] = pick.sector
        placed_mgs[#placed_mgs + 1] = pick.cand
        local ot = pick.cand.obj_type or 'TRENCH_SPUR_MG_VICKERS_01'
        board_record_work(board, 'mg', pick.cand.x, pick.cand.y, ot, pick.cand.facing)
        chosen[#chosen + 1] = {
            kind = 'mg',
            id = pick.cand.id,
            obj_type = ot,
            x = pick.cand.x,
            y = pick.cand.y,
            facing = pick.cand.facing,
            cost = pick.price,
            reason = 'crossfire_gap_edge_or_forest',
        }
    end
    return chosen, mg_sectors, spent
end

local function pick_mortars(board, mortars, budget, chosen, max_mortars, use_lattice)
    local spent = 0
    local placed = {}
    for i = 1, #mortars do
        if #placed >= max_mortars or not board_has_work_slot(board) then
            break
        end
        local m = mortars[i]
        local price = tonumber(m.price) or 30
        if
            spent + price <= budget
            and separated_from(m, placed, use_lattice and 2200 or 600)
            and (not use_lattice or site_legal(board, 'mortar', m.x, m.y, nil, nil))
        then
            spent = spent + price
            placed[#placed + 1] = m
            board_record_work(
                board,
                'mortar',
                m.x,
                m.y,
                m.obj_type or 'TRENCH_SPUR_MORTAR_STOKES',
                m.facing or 0
            )
            chosen[#chosen + 1] = {
                kind = 'mortar',
                id = m.id,
                obj_type = m.obj_type or 'TRENCH_SPUR_MORTAR_STOKES',
                x = m.x,
                y = m.y,
                facing = m.facing or 0,
                cost = price,
                reason = 'indirect_suppression_behind_cover',
            }
        end
    end
    return spent
end

local function wire_is_covered(core, mg_sectors, all_sectors, wx, wy)
    for j = 1, #mg_sectors do
        if core.sector_covers_point(mg_sectors[j], wx, wy) then
            return true
        end
    end
    return #mg_sectors == 0 and core.distinct_angles_cover(all_sectors, wx, wy, 15.0)
end

function COMM.can_place_wire(core, board, w, placed, spent, price, budget, mg_sectors, all_sectors, use_lattice)
    return spent + price <= budget
        and separated_from(w, placed, use_lattice and 850 or 300)
        and (not use_lattice or site_legal(board, 'wire', w.x, w.y, nil, nil))
        and wire_is_covered(core, mg_sectors, all_sectors, w.x, w.y)
end

local function pick_wires(
    core,
    profile,
    board,
    wires,
    mg_sectors,
    all_sectors,
    budget,
    chosen,
    max_wires,
    use_lattice
)
    local spent, placed = 0, {}
    local def_price = profile.razorwire and 15 or 7
    local prefix = profile.razorwire and 'GRID_PLACE_RAZORWIRE' or 'GRID_PLACE_BARBWIRE'
    for i = 1, #wires do
        if #placed >= max_wires or not board_has_work_slot(board) then
            break
        end
        local w = wires[i]
        local price = tonumber(w.price) or def_price
        if
            COMM.can_place_wire(
                core,
                board,
                w,
                placed,
                spent,
                price,
                budget,
                mg_sectors,
                all_sectors,
                use_lattice
            )
        then
            spent = spent + price
            placed[#placed + 1] = w
            local suffix = string.match(tostring(w.obj_type or ''), '(_%d%d)$') or '_00'
            local ot = prefix .. suffix
            board_record_work(board, 'wire', w.x, w.y, ot, w.facing or 0)
            chosen[#chosen + 1] = {
                kind = 'wire',
                id = w.id,
                obj_type = ot,
                x = w.x,
                y = w.y,
                facing = w.facing or 0,
                cost = price,
                reason = 'wire_strictly_inside_live_arc',
            }
        end
    end
    return spent
end

function COMM.firepower_caps(role, use_lattice)
    if not use_lattice then
        return 6, 4, 12
    end
    if role == 'attack' then
        return 2, 1, 3
    end
    return 4, 2, 6
end

local function pick_firepower(
    data,
    core,
    profile,
    rng,
    board,
    cands,
    ctx,
    budget,
    all_sectors,
    role,
    edge_pts,
    use_lattice
)
    local max_mgs, max_mortars, max_wires = COMM.firepower_caps(role, use_lattice)
    local mg_budget = profile.mortar and math.floor(budget * 0.65) or budget
    local chosen, mg_sectors, spent = pick_mgs(
        data,
        core,
        rng,
        board,
        cands.mgs or {},
        ctx,
        mg_budget,
        all_sectors,
        max_mgs,
        edge_pts,
        use_lattice
    )
    if profile.mortar then
        spent = spent
            + pick_mortars(board, cands.mortars or {}, budget - spent, chosen, max_mortars, use_lattice)
    end
    if profile.wire then
        spent = spent
            + pick_wires(
                core,
                profile,
                board,
                cands.wires or {},
                mg_sectors,
                all_sectors,
                budget - spent,
                chosen,
                max_wires,
                use_lattice
            )
    end
    return chosen, spent
end

local function pick_prebattle_upgrades(data, profile, placed_trenches, upgrade_budget)
    local target_tier = profile.trench_tier or 1
    if target_tier <= 1 or upgrade_budget <= 0 then
        return {}, 0
    end
    local delta_cost = data.TRENCH_TIERS[target_tier].price - data.TRENCH_TIERS[1].price
    local ordered = {}
    for i = 1, #placed_trenches do
        local tr = placed_trenches[i]
        -- Upgrade central rear triangular junctions before front-flag/end keystones, then rest.
        local prio = (tr.is_rear_junction and 3) or ((tr.is_front_flag or tr.is_end_flank) and 2) or 1
        ordered[#ordered + 1] = { tr = tr, prio = prio }
    end
    table.sort(ordered, function(a, b)
        if a.prio ~= b.prio then
            return a.prio > b.prio
        end
        return (a.tr.id or 0) < (b.tr.id or 0)
    end)
    local upgrades = {}
    local spent = 0
    for i = 1, #ordered do
        if spent + delta_cost <= upgrade_budget then
            spent = spent + delta_cost
            local tr = ordered[i].tr
            upgrades[#upgrades + 1] = {
                kind = 'upgrade_trench',
                id = tr.id,
                to_tier = target_tier,
                obj_type = data.TRENCH_TIERS[target_tier].prefix,
                cost = delta_cost,
                reason = ordered[i].prio == 3 and 'rear_junction_keystone' or 'front_flag_keystone',
            }
        end
    end
    return upgrades, spent
end

-- Check combined-arms affordability (Exam A10): refuse elite-only buy that leaves 0 support.
function M.select_combined_force(budget, options)
    local valid = {}
    for i = 1, #options do
        local opt = options[i]
        if (opt.total_cost or 0) <= budget and opt.has_infantry and opt.has_support then
            valid[#valid + 1] = opt
        end
    end
    if #valid == 0 then
        return nil, 'no_viable_combined_arms_package'
    end
    table.sort(valid, function(a, b)
        return (a.score or 0) > (b.score or 0)
    end)
    return valid[1], 'viable_combined_arms_within_budget'
end

local function collect_built_trench_ids(trenches, ctx)
    local built_ids = {}
    for i = 1, #trenches do
        built_ids[trenches[i].id] = true
    end
    for i = 1, #(ctx.existing_sectors or {}) do
        if ctx.existing_sectors[i].id ~= nil then
            built_ids[ctx.existing_sectors[i].id] = true
        end
    end
    for i = 1, #(ctx.existing_links or {}) do
        built_ids[ctx.existing_links[i][1]] = true
        built_ids[ctx.existing_links[i][2]] = true
    end
    return built_ids
end

function COMM.plan_trenches_and_comms(
    data,
    core,
    rng,
    board,
    work_cands,
    ctx,
    buckets,
    all_sectors,
    tier,
    side,
    role,
    edge_pts,
    use_lattice
)
    local trenches, t_spent
    if use_lattice then
        trenches, t_spent = pick_lattice_trenches(
            data,
            core,
            rng,
            board,
            work_cands.trenches or {},
            ctx,
            buckets.earthworks,
            all_sectors,
            tier,
            side,
            role,
            edge_pts
        )
    else
        trenches, t_spent = pick_legacy_trenches(
            data,
            core,
            rng,
            board,
            work_cands.trenches or {},
            ctx,
            buckets.earthworks,
            all_sectors,
            tier
        )
    end
    local comm_budget = math.max(0, buckets.earthworks - t_spent)
    local comms, c_spent
    if use_lattice then
        comms, c_spent = pick_bfs_comms(board, comm_budget, side, role)
    else
        comms, c_spent = pick_connected_comms(
            work_cands.comms or {},
            ctx.existing_links or {},
            comm_budget,
            collect_built_trench_ids(trenches, ctx),
            board
        )
    end
    return trenches, t_spent, comms, c_spent, comm_budget
end

function COMM.should_use_lattice(ctx, candidates, role)
    if role == 'attack' then
        return false
    end
    if ctx.enable_lattice == true then
        return true
    end
    return ctx.enable_lattice ~= false and #(candidates.trenches or {}) == 0 and ctx.own_hq ~= nil
end

function COMM.compute_upgrade_budget(use_lattice, buckets, tier, supply, fp_budget, f_spent)
    if not use_lattice then
        return buckets.upgrades + math.max(0, fp_budget - f_spent)
    end
    local upg_cap = (tier >= 3 and (tonumber(supply) or 0) >= 900) and 90 or 50
    return math.min(buckets.upgrades, upg_cap)
end

function M.plan_prebattle(data, core, profile, role, supply, candidates, ctx)
    ctx = type(ctx) == 'table' and ctx or {}
    candidates = type(candidates) == 'table' and candidates or {}
    local rng = core.new_rng(ctx.seed or 1917)
    local buckets = compute_buckets(data, role, supply)
    if type(core.feature_enabled) == 'function' and not core.feature_enabled(data, 'prebattle_siting') then
        return {
            trenches = {},
            comms = {},
            firepower = {},
            upgrades = {},
            total_spent = 0,
            remaining_supply = buckets.total,
            reserve_floor = buckets.reserve_floor,
            works_planned = 0,
        }
    end
    local side = detect_side(ctx, candidates)
    local board = init_board(ctx, side)
    local all_sectors = {}
    for i = 1, #(ctx.existing_sectors or {}) do
        all_sectors[i] = ctx.existing_sectors[i]
    end
    local use_lattice = COMM.should_use_lattice(ctx, candidates, role)
    local work_cands, edge_pts = candidates, {}
    if use_lattice then
        local front_y, x_lo, x_hi
        work_cands, front_y, x_lo, x_hi = enrich_lattice_candidates(board, ctx, profile, candidates, side)
        edge_pts = build_edge_and_flank_points(board, front_y, x_lo, x_hi, side, ctx)
    end
    local tier = profile.trench_tier or 1
    local trenches, t_spent, comms, c_spent, comm_budget = COMM.plan_trenches_and_comms(
        data,
        core,
        rng,
        board,
        work_cands,
        ctx,
        buckets,
        all_sectors,
        tier,
        side,
        role,
        edge_pts,
        use_lattice
    )
    local fp_budget = buckets.firepower + math.max(0, comm_budget - c_spent)
    local firepower, f_spent = pick_firepower(
        data,
        core,
        profile,
        rng,
        board,
        work_cands,
        ctx,
        fp_budget,
        all_sectors,
        role,
        edge_pts,
        use_lattice
    )
    local upg_budget = COMM.compute_upgrade_budget(use_lattice, buckets, tier, supply, fp_budget, f_spent)
    local upgrades, u_spent = pick_prebattle_upgrades(data, profile, trenches, upg_budget)
    local total_spent = t_spent + c_spent + f_spent + u_spent
    return {
        trenches = trenches,
        comms = comms,
        firepower = firepower,
        upgrades = upgrades,
        total_spent = total_spent,
        remaining_supply = buckets.total - total_spent,
        reserve_floor = buckets.reserve_floor,
        works_planned = #trenches + #comms + #firepower,
    }
end

local function pick_opening_axis_xy(enemy_flags, own_hq)
    local best, best_score = nil, -1e18
    for i = 1, #(enemy_flags or {}) do
        local fl = enemy_flags[i]
        local d_hq = own_hq and dist(fl.x, fl.y, own_hq.x, own_hq.y) or 0.0
        local edge = math.abs(fl.x or 0) >= 2000.0 and 1200.0 or 0.0
        local sc = edge - d_hq * 0.25
        if sc > best_score then
            best_score, best = sc, fl
        end
    end
    if best then
        return best.x, best.y
    end
    local hy = own_hq and own_hq.y or -8000.0
    return 0.0, hy < 0 and 4500.0 or -4500.0
end

local function allocate_trench_slots(ordered, used, rem_budget, role_tag, max_take, out, per_tr_cap)
    local taken = 0
    for i = 1, #ordered do
        if rem_budget <= 0 or taken >= max_take then
            break
        end
        local tr = ordered[i]
        local avail = math.max(0, (tr.free_slots or 0) - (used[tr.id] or 0))
        if per_tr_cap ~= nil then
            avail = math.min(avail, math.max(0, per_tr_cap - (used[tr.id] or 0)))
        end
        if avail > 0 then
            local want = math.min(avail, rem_budget, max_take - taken)
            if want > 0 then
                used[tr.id] = (used[tr.id] or 0) + want
                rem_budget = rem_budget - want
                taken = taken + want
                out[#out + 1] = {
                    trench_id = tr.id,
                    x = tr.x,
                    y = tr.y,
                    slots = want,
                    role_tag = role_tag,
                }
            end
        end
    end
    return rem_budget
end

local function is_angled_trench_row(tr)
    if tr.is_angled == true or tr.is_diagonal == true then
        return true
    end
    local suf = extract_suffix(tr.obj_type or tr.ot)
    if is_diag_suffix(suf) then
        return true
    end
    if type(tr.facing) == 'number' then
        local f = math.fmod(tr.facing + 360.0, 360.0)
        local d90 = math.abs(((f - 90.0 + 540.0) % 360.0) - 180.0)
        local d270 = math.abs(((f - 270.0 + 540.0) % 360.0) - 180.0)
        return math.min(d90, d270) >= 20.0
    end
    return false
end

local function classify_live_front_rear(own_trenches, own_hq)
    local is_north = own_hq ~= nil and (own_hq.y or 0) >= 0
    local front_y = nil
    for i = 1, #(own_trenches or {}) do
        local tr = own_trenches[i]
        if not tr.is_comm and (tr.free_slots or 0) > 0 then
            local closer = front_y == nil
                or (is_north and tr.y < front_y)
                or ((not is_north) and tr.y > front_y)
            if closer then
                front_y = tr.y
            end
        end
    end
    return front_y, is_north
end

local function collect_sorted_firing_trenches(own_trenches, ref_x, ref_y, want_front)
    local list = {}
    for i = 1, #(own_trenches or {}) do
        local tr = own_trenches[i]
        if
            not tr.is_comm
            and (tr.free_slots or 0) > 0
            and (want_front == nil or (tr.is_front == true) == want_front)
        then
            list[#list + 1] = tr
        end
    end
    table.sort(list, function(a, b)
        local da = dist(a.x, a.y, ref_x, ref_y)
        local db = dist(b.x, b.y, ref_x, ref_y)
        if math.abs(da - db) < 1e-3 then
            return (a.id or 0) < (b.id or 0)
        end
        return da < db
    end)
    return list
end

local function is_front_band_trench(tr, front_y)
    return not tr.is_comm and (tr.free_slots or 0) > 0 and math.abs((tr.y or 0) - front_y) <= 2200.0
end

local function find_wing_front_anchors(own_trenches, front_y)
    local west, east = nil, nil
    if front_y == nil then
        return nil, nil
    end
    for i = 1, #(own_trenches or {}) do
        local tr = own_trenches[i]
        if is_front_band_trench(tr, front_y) then
            if west == nil or tr.x < west.x then
                west = tr
            end
            if east == nil or tr.x > east.x then
                east = tr
            end
        end
    end
    if west and east and west.id == east.id then
        east = nil
    end
    return west, east
end

local function pick_distinct_dir_pair(list)
    local picked, seen_dir = {}, {}
    for i = 1, #list do
        local dir_key = math.floor((((list[i].facing or 0) + 360.0) % 360.0) / 30.0)
        if not seen_dir[dir_key] then
            seen_dir[dir_key] = true
            picked[#picked + 1] = list[i]
            if #picked >= 2 then
                break
            end
        end
    end
    return picked
end

local function collect_wing_angled_reserves(own_trenches, anchor, front_y, is_north)
    local ref_y = anchor and anchor.y or front_y
    if ref_y == nil then
        return {}
    end
    local list = {}
    for i = 1, #(own_trenches or {}) do
        local tr = own_trenches[i]
        local behind = is_north and (tr.y > ref_y + 200.0) or (tr.y < ref_y - 200.0)
        if not tr.is_comm and (tr.free_slots or 0) > 0 and behind and is_angled_trench_row(tr) then
            list[#list + 1] = tr
        end
    end
    if anchor then
        table.sort(list, function(a, b)
            return dist(a.x, a.y, anchor.x, anchor.y) < dist(b.x, b.y, anchor.x, anchor.y)
        end)
    end
    return pick_distinct_dir_pair(list)
end

local function allocate_balanced_wings_and_flags(own_trenches, opts, used, rem, out)
    local front_y, is_north = classify_live_front_rear(own_trenches, opts.own_hq)
    local west_a, east_a = find_wing_front_anchors(own_trenches, front_y)
    -- 1. Guarantee BOTH outer front flank anchors are manned (watches map edges & forest exits on both wings!)
    local anchors = {}
    if west_a then
        anchors[#anchors + 1] = west_a
    end
    if east_a then
        anchors[#anchors + 1] = east_a
    end
    rem = allocate_trench_slots(anchors, used, rem, 'flank_guard', #anchors, out, 1)

    -- 2. Guarantee EVERY own flag has a manned trench within 2800 u (skipping flags already covered by step 1)
    local flags = opts.own_flags or {}
    for f = 1, #flags do
        if rem <= 0 then
            break
        end
        local fl = flags[f]
        local already_guarded = false
        for i = 1, #out do
            if dist(out[i].x, out[i].y, fl.x, fl.y) <= 2800.0 then
                already_guarded = true
                break
            end
        end
        if not already_guarded then
            local near_f = collect_sorted_firing_trenches(own_trenches, fl.x, fl.y, nil)
            rem = allocate_trench_slots(near_f, used, rem, 'flag_guard', 1, out, 1)
        end
    end

    -- 3. Man 2 distinct complementary angled reserve legs behind WEST wing AND behind EAST wing!
    local west_legs = collect_wing_angled_reserves(own_trenches, west_a, front_y, is_north)
    local east_legs = collect_wing_angled_reserves(own_trenches, east_a, front_y, is_north)
    rem = allocate_trench_slots(west_legs, used, rem, 'triangle_reserve', #west_legs, out, 1)
    rem = allocate_trench_slots(east_legs, used, rem, 'triangle_reserve', #east_legs, out, 1)
    return rem
end

local function plan_attack_deployment_slots(own_trenches, opts, max_cos)
    local ax, ay = pick_opening_axis_xy(opts.enemy_flags, opts.own_hq)
    local out, used, rem = {}, {}, max_cos
    local front = collect_sorted_firing_trenches(own_trenches, ax, ay, true)
    local wave1_cap = math.min(8, math.max(4, max_cos - math.min(2, #(opts.own_flags or {}))))
    rem = allocate_trench_slots(front, used, rem, 'wave1', wave1_cap, out)
    local flags = opts.own_flags or {}
    for f = 1, #flags do
        if rem <= 0 then
            break
        end
        local near_f = collect_sorted_firing_trenches(own_trenches, flags[f].x, flags[f].y, nil)
        rem = allocate_trench_slots(near_f, used, rem, 'flag_guard', 1, out)
    end
    local rear = collect_sorted_firing_trenches(own_trenches, ax, ay, false)
    rem = allocate_trench_slots(rear, used, rem, 'support', rem, out)
    local any_left = collect_sorted_firing_trenches(own_trenches, ax, ay, nil)
    allocate_trench_slots(any_left, used, rem, 'support', rem, out)
    return out
end

local function plan_defence_deployment_slots(own_trenches, opts, max_cos)
    local out, used, rem = {}, {}, max_cos
    -- 1. Guarantee EVERY own flag is guarded FIRST at 0:00 (2 per flag when enough companies remain)
    local flags = opts.own_flags or {}
    local per_flag = max_cos >= (#flags * 2 + 6) and 2 or 1
    for f = 1, #flags do
        if rem <= 0 then
            break
        end
        local near_f = collect_sorted_firing_trenches(own_trenches, flags[f].x, flags[f].y, nil)
        local in_rad = {}
        for i = 1, #near_f do
            if dist(near_f[i].x, near_f[i].y, flags[f].x, flags[f].y) <= 2800.0 then
                in_rad[#in_rad + 1] = near_f[i]
            end
        end
        rem = allocate_trench_slots(#in_rad > 0 and in_rad or near_f, used, rem, 'flag_guard', per_flag, out)
    end
    -- 2. Man BOTH outer front flank anchors + BOTH wings' 2-leg complementary reserve chevrons
    rem = allocate_balanced_wings_and_flags(own_trenches, opts, used, rem, out)
    -- 3. Spread remaining companies across front & support trenches, then double-stack key sites
    local cx, cy = 0.0, opts.own_hq and opts.own_hq.y or 0.0
    local front = collect_sorted_firing_trenches(own_trenches, cx, cy, true)
    rem = allocate_trench_slots(front, used, rem, 'front_line', rem, out, 1)
    local rear = collect_sorted_firing_trenches(own_trenches, cx, cy, false)
    rem = allocate_trench_slots(rear, used, rem, 'support', rem, out, 1)
    rem = allocate_trench_slots(front, used, rem, 'front_line', rem, out)
    allocate_trench_slots(rear, used, rem, 'support', rem, out)
    return out
end

-- Role-ordered direct pre-battle trench slot assignment (flag guards / triangles / flanks / line).
function M.plan_deployment_slots(role, own_trenches, opts)
    opts = type(opts) == 'table' and opts or {}
    local max_cos = math.max(0, math.floor(tonumber(opts.max_companies) or 0))
    if max_cos <= 0 or #(own_trenches or {}) == 0 then
        return {}
    end
    if role == 'attack' then
        return plan_attack_deployment_slots(own_trenches, opts, max_cos)
    end
    return plan_defence_deployment_slots(own_trenches, opts, max_cos)
end

local function is_better_entrance(d, eid, best_d, best)
    if d < best_d then
        return true
    end
    return best ~= nil and math.abs(d - best_d) < 1e-3 and (eid or 0) < (best.id or 0)
end

-- Dynamic owner-side REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT selection (actual map count).
function M.pick_reinforce_entrance(entrances, target_xy, fallback_xy)
    local ref = target_xy or fallback_xy or { x = 0, y = 0 }
    local rx, ry = ref.x or 0, ref.y or 0
    local best, best_d = nil, 1e18
    for i = 1, #(entrances or {}) do
        local e = entrances[i]
        if e and e.x ~= nil and e.y ~= nil then
            local d = dist(e.x, e.y, rx, ry)
            if is_better_entrance(d, e.id, best_d, best) then
                best_d, best = d, e
            end
        end
    end
    if best then
        return { id = best.id, x = best.x, y = best.y, from_magnet = true }
    end
    local fb = fallback_xy or ref
    return { id = nil, x = fb.x or 0, y = fb.y or 0, from_magnet = false }
end

local function terrain_bit_set(mask, bit)
    local u = mask < 0 and (mask + 4294967296) or mask
    return (math.floor(u / (2 ^ bit)) % 2) == 1
end

local function drain_set(game, set)
    local out = {}
    if set == nil or type(game) ~= 'table' then
        return out
    end
    local it = game.ObjectSet_Values and game.ObjectSet_Values(set) or nil
    if type(it) == 'function' then
        for obj in it do
            out[#out + 1] = obj
        end
    elseif type(it) == 'table' then
        return it
    end
    return out
end

local function read_playable_bounds(game)
    if type(game) ~= 'table' or type(game.Get_Map_Playable_Boundary_Coordinates) ~= 'function' then
        return nil
    end
    local ok, b = pcall(game.Get_Map_Playable_Boundary_Coordinates)
    if ok and type(b) == 'table' and tonumber(b.MinX) and tonumber(b.MaxX) then
        return { min_x = b.MinX, min_y = b.MinY, max_x = b.MaxX, max_y = b.MaxY }
    end
    return nil
end

local WORLD = {}

function WORLD.classify_terrain_bits(game, blocked_regions)
    local block_bits, wood_bits, dense_bits = {}, {}, {}
    for b = 0, 31 do
        local ok, name = pcall(game.Get_Terrain_Region_Name, b)
        if ok and type(name) == 'string' and name ~= '' then
            local blocked = name == 'NoBuild'
                or name == 'Water'
                or name == 'DenseWoods'
                or (type(blocked_regions) == 'table' and blocked_regions[name] == true)
            if blocked then
                block_bits[#block_bits + 1] = b
            end
            if name == 'DenseWoods' then
                dense_bits[#dense_bits + 1] = b
            end
            if name == 'Brush' or name == 'DenseWoods' then
                wood_bits[#wood_bits + 1] = b
            end
        end
    end
    return block_bits, wood_bits, dense_bits
end

function WORLD.mask_has_any_bit(mask, bits)
    for i = 1, #bits do
        if terrain_bit_set(mask, bits[i]) then
            return true
        end
    end
    return false
end

function WORLD.scan_forest_exits(game, bounds, fwd, wood_bits)
    local exits = {}
    if #wood_bits == 0 or bounds == nil then
        return exits
    end
    local y_lo = fwd < 0 and -2000 or -8000
    local y_hi = fwd < 0 and 8000 or 2000
    local x_lo = math.max(bounds.min_x + 800, -11000)
    local x_hi = math.min(bounds.max_x - 800, 11000)
    local y = y_lo
    while y <= y_hi and #exits < 24 do
        local x = x_lo
        while x <= x_hi and #exits < 24 do
            local ok, mask = pcall(game.Get_Terrain_Region_Bits_At_Location, x, y)
            if ok and type(mask) == 'number' and WORLD.mask_has_any_bit(mask, wood_bits) then
                local ey = y - fwd * 500
                if separated_from({ x = x, y = ey }, exits, 1600) then
                    exits[#exits + 1] = { x = x, y = ey }
                end
            end
            x = x + 1200
        end
        y = y + 1200
    end
    return exits
end

local function build_terrain_probes(game, bounds, fwd, blocked_regions)
    if
        type(game) ~= 'table'
        or type(game.Get_Terrain_Region_Bits_At_Location) ~= 'function'
        or type(game.Get_Terrain_Region_Name) ~= 'function'
    then
        return nil, {}
    end
    local block_bits, wood_bits, dense_bits = WORLD.classify_terrain_bits(game, blocked_regions)
    local terrain_ok_fn = (#block_bits > 0 or #dense_bits > 0)
            and function(x, y, kind)
                local ok, mask = pcall(game.Get_Terrain_Region_Bits_At_Location, x, y)
                if not ok or type(mask) ~= 'number' then
                    return true
                end
                return not WORLD.mask_has_any_bit(mask, kind == 'los' and dense_bits or block_bits)
            end
        or nil
    return terrain_ok_fn, WORLD.scan_forest_exits(game, bounds, fwd, wood_bits)
end

function WORLD.meta_work_kind(meta)
    if meta.is_hq then
        return 'hq'
    end
    if meta.is_cp then
        return 'flag'
    end
    if meta.is_entrance then
        return 'entrance'
    end
    if meta.is_comm then
        return 'comm'
    end
    return meta.is_trench and 'trench' or 'other'
end

function WORLD.is_static_work_meta(meta)
    return not meta.is_non_combat and (meta.cls == 'Building' or meta.is_trench or meta.is_hq or meta.is_cp)
end

function WORLD.record_one_existing_work(game, ref, own_pid, helpers, works, zones)
    if not (helpers.is_alive and helpers.is_alive(ref)) then
        return 0
    end
    local meta = helpers.read_meta(ref, game.Get_Object_ID(ref))
    if not WORLD.is_static_work_meta(meta) then
        return 0
    end
    local wx, wy = game.Get_Object_X(ref), game.Get_Object_Y(ref)
    if wx == nil or wy == nil then
        return 0
    end
    local ow = game.Get_Object_Owner_Player(ref)
    local ow_id = ow ~= nil and game.Get_Object_ID(ow) or nil
    local kind = WORLD.meta_work_kind(meta)
    works[#works + 1] = {
        x = wx,
        y = wy,
        kind = kind,
        obj_type = meta.ot,
        facing = meta.facing,
        owner_is_own = own_pid ~= nil and ow_id == own_pid,
    }
    if meta.is_cp and helpers.has_state and helpers.has_state(ref, 'V2_HeldGroundNoBuild') then
        zones[#zones + 1] = { x = wx, y = wy, radius = 2200 }
    end
    return BOARD.NON_WORK_KIND[kind] and 0 or 1
end

function WORLD.collect_existing_works(game, own_pid, helpers, works, zones)
    if
        type(game) ~= 'table'
        or type(game.Create_ObjectSet) ~= 'function'
        or type(game.Collect_Objects_In_Range_Of_Point) ~= 'function'
    then
        return 0
    end
    local set = game.Create_ObjectSet()
    if not pcall(game.Collect_Objects_In_Range_Of_Point, set, 0, 0, 30000) then
        return 0
    end
    local objs, total = drain_set(game, set), 0
    for i = 1, #objs do
        total = total + WORLD.record_one_existing_work(game, objs[i], own_pid, helpers, works, zones)
    end
    return total
end

function WORLD.append_held_ground_zones(held_ground, zones)
    if type(held_ground) ~= 'table' then
        return nil
    end
    if type(held_ground.zones) == 'table' then
        for i = 1, #held_ground.zones do
            zones[#zones + 1] = held_ground.zones[i]
        end
    end
    return held_ground.blocked_regions
end

-- Collect read-only field bounds, existing works (all players), Held Ground no-build circles,
-- and terrain/forest probes without adding locals to `V2_BattleCmd_Entry.lua`.
function M.collect_world_facts(game, player, held_ground, fwd, helpers)
    helpers = type(helpers) == 'table' and helpers or {}
    local bounds = read_playable_bounds(game)
    local works, zones = {}, {}
    local own_pid = (player ~= nil and type(game.Get_Object_ID) == 'function') and game.Get_Object_ID(player)
        or nil
    local total_works = WORLD.collect_existing_works(game, own_pid, helpers, works, zones)
    local blocked_regions = WORLD.append_held_ground_zones(held_ground, zones)
    local terrain_ok_fn, forest_exits = build_terrain_probes(game, bounds, fwd or 1, blocked_regions)
    local ok_f, fac = false, nil
    if player ~= nil and type(game.Get_Player_Faction) == 'function' then
        ok_f, fac = pcall(game.Get_Player_Faction, player)
    end
    return {
        bounds = bounds,
        faction = ok_f and fac or 'Faction2',
        existing_works = works,
        existing_total_works = total_works,
        nobuild_zones = zones,
        terrain_ok_fn = terrain_ok_fn,
        forest_exits = forest_exits,
    }
end

return M
