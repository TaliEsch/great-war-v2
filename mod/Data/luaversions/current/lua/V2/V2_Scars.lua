-- Battle Scars campaign & tactical runtime (pure injected-port adapter, zero engine globals).
-- Wires external per-field ScarBook persistence, packed ticket-signed df.sc.b* KV buckets with
-- guaranteed spare-slot headroom in the shared 320-entry KV table, delta-safe preservation on
-- transport omission/corruption, battle shelling recording, verified same-frame shifts, ageing,
-- year transitions, battle_count-agnostic returns, and fail-open injected Scars_* hooks.
local runtime = { module = 'V2_Scars' }

local MAX_KV_BYTES = 16384
local MAX_KV_BUCKETS = 16
local MIN_SPARE_KV_SLOTS = 8
local MAX_ID_BYTES = 64
local MAX_BATTLE_IMPACTS = 4096
local MAX_SCAN_OBJECTS_PER_TICK = 128

-- Dormant ground-explosive SpellObject allowlist (offline-tested only; no live-proof claim here).
-- Excludes *_TARGET_LOCATION_SPELL_OBJECT, radar blips, smoke, gas, PREBATTLE_*,
-- RECON_MISSION_*, ENVIRONMENTSPELLOBJECT, and airburst.
local GROUND_EXPLOSIVE_WEIGHTS = {
    ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT = 4,
    SUPPRESSION_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT = 2,
    ARTILLERY_ROLLING_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT = 3,
    ROLLING_BARRAGE_EXPLOSION_SPELL_OBJECT = 3,
    SIEGE_BARRAGE_ARTILLERY_EXPLOSION_SPELL_OBJECT = 6,
    MORTAR_GERMAN_EXPLOSION_SPELL_OBJECT = 2,
    MORTAR_BRITISH_EXPLOSION_SPELL_OBJECT = 2,
}

local AIRBURST_SPELL_TYPES = {
    AIR_BURST_ARTILLERY_EXPLOSION_SPELL_OBJECT = true,
}

local SCAN_GAME_METHODS = {
    'Create_ObjectSet',
    'Collect_Objects_By_Classification',
    'ObjectSet_Values',
    'Get_Object_ID',
    'Get_Object_Type_Name',
    'Get_Object_X',
    'Get_Object_Y',
}

---@param v any
---@return boolean
local function is_finite(v)
    return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge
end

---@param v any
---@return boolean
local function valid_ticket(v)
    return type(v) == 'string' and #v > 0 and #v <= 64 and v:match('^[%w_%-]+$') ~= nil
end

---@param v any
---@return boolean
local function valid_id(v)
    return type(v) == 'string' and #v > 0 and #v <= MAX_ID_BYTES and v:match('^[%w_%-:.]+$') ~= nil
end

---@param env table
---@param text string
local function emit_log(env, text)
    if type(env) == 'table' and type(env.log) == 'function' then
        pcall(env.log, text)
    end
end

---@param data table?
---@return string
local function kv_prefix(data)
    return type(data) == 'table' and type(data.kv_prefix) == 'string' and data.kv_prefix or 'df.sc'
end

---@param link table?
---@param key string
---@return string?
local function kv_get(link, key)
    if type(link) ~= 'table' or type(link.KV_Get) ~= 'function' then
        return nil
    end
    local ok, val, why = pcall(link.KV_Get, key)
    if not ok or why ~= nil or type(val) ~= 'string' then
        return nil
    end
    return val
end

---@param link table
---@param key string
---@param text string
---@return boolean
local function kv_put(link, key, text)
    if type(link) ~= 'table' or type(link.KV_Set) ~= 'function' then
        return false
    end
    local ok, wrote, why = pcall(link.KV_Set, key, text)
    if not ok or wrote ~= true or why ~= nil then
        return false
    end
    return kv_get(link, key) == text
end

---@param link table
---@param key string
---@return boolean
local function kv_del(link, key)
    if type(link) ~= 'table' or type(link.KV_Del) ~= 'function' then
        return false
    end
    local ok, removed, why = pcall(link.KV_Del, key)
    if not ok or type(removed) ~= 'boolean' or why ~= nil then
        return false
    end
    return kv_get(link, key) == nil
end

---@param grid table?
---@return integer
local function count_cells(grid)
    if type(grid) ~= 'table' or type(grid.cells) ~= 'table' then
        return 0
    end
    local n = 0
    for _ in pairs(grid.cells) do
        n = n + 1
    end
    return n
end

---Build a packed bucket KV key `df.sc.b<index>` (1..16).
---@param index integer
---@param data table?
---@return string
function runtime.bucket_key(index, data)
    return kv_prefix(data) .. '.b' .. tostring(index)
end

---Build the tactical-to-strategic closing KV key `df.sc.end`.
---@param data table?
---@return string
function runtime.end_key(data)
    return kv_prefix(data) .. '.end'
end

---Wrap an encoded SCAR1 packet with a campaign ticket and explicit closing mode ('replace'|'delta').
---@param ticket string
---@param packet string
---@param data table
---@param mode string
---@return string?
---@return string?
function runtime.encode_kv(ticket, packet, data, mode)
    if not valid_ticket(ticket) then
        return nil, 'bad_ticket'
    end
    if mode ~= 'replace' and mode ~= 'delta' then
        return nil, 'bad_mode'
    end
    local max_pkt = type(data) == 'table' and type(data.max_packet_bytes) == 'number' and data.max_packet_bytes
        or 8192
    if type(packet) ~= 'string' or #packet == 0 or #packet > max_pkt or packet:find('[\r\n]', 1, false) then
        return nil, 'bad_packet'
    end
    local wire = ticket .. ':' .. mode .. '\n' .. packet
    if #wire > MAX_KV_BYTES then
        return nil, 'too_large'
    end
    return wire, nil
end

---Verify campaign ticket and explicit closing mode ('replace'|'delta') and decode a SCAR1 KV value.
---@param env table
---@param raw any
---@param expected_ticket string
---@return table?
---@return string?
function runtime.decode_kv(env, raw, expected_ticket)
    if not valid_ticket(expected_ticket) then
        return nil, 'bad_ticket'
    end
    if type(raw) ~= 'string' or #raw == 0 or #raw > MAX_KV_BYTES then
        return nil, 'bad_wire'
    end
    local header, packet = raw:match('^([^\n]+)\n([^\n]+)$')
    if not header or not packet then
        return nil, 'bad_wire'
    end
    local ticket, mode = header:match('^([^:]+):([a-z]+)$')
    if not ticket or (mode ~= 'replace' and mode ~= 'delta') then
        return nil, 'bad_mode'
    end
    if ticket ~= expected_ticket then
        return nil, 'ticket_mismatch'
    end
    local grid, err = env.scars.decode_grid(packet, env.scarsData)
    if not grid then
        return nil, err
    end
    return grid, mode
end

---Probe free KV slots once up to `limit` without retaining probe keys.
---Returns proved free slots before cleanup and any probe keys that failed to delete.
---@param link table
---@param limit integer
---@param data table?
---@return integer
---@return integer
local function probe_free_kv_slots(link, limit, data)
    local prefix = kv_prefix(data) .. '._r'
    local created = {}
    local stuck = 0
    for i = 1, limit do
        local pkey = prefix .. tostring(i)
        if kv_put(link, pkey, '1') then
            created[#created + 1] = pkey
        else
            if kv_get(link, pkey) ~= nil and not kv_del(link, pkey) then
                stuck = stuck + 1
            end
            break
        end
    end
    for i = #created, 1, -1 do
        if not kv_del(link, created[i]) then
            stuck = stuck + 1
        end
    end
    return #created, stuck
end

---@param link table
---@param from_idx integer
---@param to_idx integer
---@param data table?
local function delete_bucket_range(link, from_idx, to_idx, data)
    for i = from_idx, to_idx do
        local key = runtime.bucket_key(i, data)
        if kv_get(link, key) ~= nil then
            kv_del(link, key)
        end
    end
end

---Keep the contiguous existing prefix within `1..want` for zero-slot in-place replacement
---and delete all trailing or non-contiguous stale buckets before probing headroom.
---@param link table
---@param want integer
---@param data table?
---@return integer
local function prepare_existing_buckets(link, want, data)
    local prefix = 0
    for i = 1, want do
        if kv_get(link, runtime.bucket_key(i, data)) ~= nil then
            prefix = i
        else
            break
        end
    end
    delete_bucket_range(link, prefix + 1, MAX_KV_BUCKETS, data)
    return prefix
end

---Compute how many of `1..want` buckets may be written while preserving `MIN_SPARE_KV_SLOTS`.
---Probes free KV headroom once for projected net-new writes and reclaims existing tail buckets
---if KV is already in headroom deficit (e.g. external growth or undeleted keys).
---@param link table
---@param want integer
---@param keep_existing integer
---@param data table?
---@return integer
---@return integer
local function plan_bucket_budget(link, want, keep_existing, data)
    local net_new_needed = want - keep_existing
    local free_slots, stuck = probe_free_kv_slots(link, MIN_SPARE_KV_SLOTS + net_new_needed, data)
    local usable_free = free_slots - stuck
    if usable_free < MIN_SPARE_KV_SLOTS then
        local deficit = MIN_SPARE_KV_SLOTS - usable_free
        for i = keep_existing, 1, -1 do
            keep_existing = i - 1
            if kv_del(link, runtime.bucket_key(i, data)) then
                deficit = deficit - 1
                if deficit == 0 then
                    break
                end
            end
        end
        if deficit > 0 then
            return 0, 0
        end
        return keep_existing, keep_existing
    end
    local net_new_budget = usable_free - MIN_SPARE_KV_SLOTS
    return math.min(want, keep_existing + net_new_budget), keep_existing
end

---@param env table
---@param saved table?
---@return table
local function open_saved_book(env, saved)
    local raw = type(saved) == 'table' and saved.scars or nil
    return env.scars.open_book(raw, env.scarsData, function(addr, reason)
        emit_log(env, 'Scars drop ' .. tostring(addr) .. ' ' .. tostring(reason))
    end)
end

---@param a integer
---@param b integer
---@return integer
local function merge_bias(a, b)
    if a == 0 then
        return b
    end
    if b == 0 or a == b then
        return a
    end
    return 3
end

---@param cur table
---@param dcell table
---@param data table
local function merge_delta_cell(cur, dcell, data)
    cur.shell = math.min(data.max_shell, cur.shell + dcell.shell)
    cur.wood = math.min(data.max_wood, cur.wood + dcell.wood)
    cur.dead = math.min(data.max_dead, cur.dead + dcell.dead)
    cur.bias = merge_bias(cur.bias, dcell.bias)
    local touched_ground = dcell.shell > 0 or dcell.dead > 0
    local fresh_delta = touched_ground and 3 or dcell.fresh
    cur.fresh = math.min(3, math.max(cur.fresh, dcell.fresh, fresh_delta))
    if touched_ground then
        cur.quiet = 0
    end
    if dcell.shell > 0 or dcell.wood > 0 then
        cur.scrub = 0
    end
end

---Merge a delta ScarGrid (new impacts only) onto an existing saved grid.
---Never erases existing cells; adds new shelling/wood/casualty wear safely within caps.
---@param env table
---@param existing table
---@param delta table
---@return table
local function merge_delta_grid(env, existing, delta)
    local data = env.scarsData
    local out = env.scars.copy_grid(existing)
    if existing.frame ~= delta.frame or next(delta.cells) == nil then
        return out
    end
    out.battles = math.min(255, (out.battles or 0) + math.max(1, delta.battles or 0))
    if (delta.last_month or 0) > (out.last_month or 0) then
        out.last_month = math.min(255, delta.last_month)
    end
    for k, dcell in pairs(delta.cells) do
        local cur = out.cells[k]
        if cur then
            merge_delta_cell(cur, dcell, data)
        else
            out.cells[k] = {
                shell = dcell.shell,
                wood = dcell.wood,
                dead = dcell.dead,
                fresh = dcell.fresh,
                bias = dcell.bias,
                quiet = dcell.quiet,
                scrub = dcell.scrub,
            }
        end
    end
    return out
end

-- Number rows from the first slice even if we fought inland first. This
-- lets separately opened centres meet later, without rerolling local marks.
local function shared_rows(env, field, frame)
    if not (field.ordinary and field.frame == frame and env.depthData and env.depthData.fixedBanks) then
        return nil
    end
    local bounds = env.scarsData.frames[frame]
    if not (bounds and env.frontier and env.frontier.direction) then
        return nil
    end
    if not (env.carry and env.carry.ordinary and env.rt and env.rt.util) then
        return nil
    end
    if not env.carry.ordinary(field, env.rt.util) then
        return nil
    end
    return (field.depth - 1) * env.frontier.direction(field) * bounds.shift_rows
end

-- Both maps name the same soil. Take the sign from the shared flag, never
-- the current attacker. A failed seam cannot undo the battle we just saved.
local function share_strip(env, book, field, src, level, delta)
    local map = env.depth.field(env.depthData, field.region, level)
    if not map then
        return
    end
    local other = env.carry.battle(env.carryData, map, field.age, field.previous, env.rt.util)
    local forward = level > field.depth
    local _, _, dir = env.frontier.adjacent(forward and field or other, forward and other or field)
    local shift = (forward and dir or -dir) * field.shift
    local old = env.scars.resolve_field(book, field.region, level)
    local base = old
    if delta then
        base = nil
    end
    local next_grid, why =
        env.scars.shift_grid(src, field.region, level, other.frame, shift, env.scarsData, base)
    assert(next_grid, why)
    if delta and old then
        -- Dated opening or missed transport: only newly observed impacts are
        -- authoritative; do not wipe the rest or add the prior damage twice.
        if not next(next_grid.cells) then
            return
        end
        assert(
            old.frame == next_grid.frame and old.world_row_offset == next_grid.world_row_offset,
            'shared scar strip changed frame'
        )
        next_grid = merge_delta_grid(env, old, next_grid)
        next_grid.battles = old.battles
        next_grid.front_passed = true
    end
    if old or next(next_grid.cells) then
        -- This isn't a battle at the other address. Keep its own delivery ID.
        assert(env.scars.apply_closing_record(book, field.region, level, next_grid, nil, env.scarsData))
    end
end

local function share_closing(env, book, field, src, delta)
    -- Old, locally numbered records still work on their own fields.
    if src.world_row_offset ~= shared_rows(env, field, src.frame) then
        return
    end
    for _, level in ipairs({ field.depth - 1, field.depth + 1 }) do
        local ok, why = pcall(share_strip, env, book, field, src, level, delta)
        if not ok then
            emit_log(env, 'Scars seam skipped ' .. tostring(level) .. ': ' .. tostring(why):sub(1, 96))
        end
    end
end

---@param env table
---@param book table
---@param field table
---@param prior string
---@param ticket string
---@param raw string
local function apply_returned_packet(env, book, field, prior, ticket, raw)
    local data = env.scarsData
    local grid, mode_or_err = runtime.decode_kv(env, raw, prior)
    if not grid then
        emit_log(env, 'Scars ignored closing packet: ' .. tostring(mode_or_err))
        return
    end
    if grid.region ~= field.region or grid.depth ~= field.depth then
        emit_log(
            env,
            'Scars ignored mismatched closing packet '
                .. tostring(grid.region)
                .. ':'
                .. tostring(grid.depth)
                .. ' vs '
                .. tostring(field.region)
                .. ':'
                .. tostring(field.depth)
        )
        return
    end
    local existing = env.scars.resolve_field(book, field.region, field.depth)
    local to_store = grid
    if mode_or_err == 'delta' and existing ~= nil then
        if next(grid.cells) == nil then
            emit_log(
                env,
                'Scars preserved '
                    .. tostring(field.region)
                    .. ':'
                    .. tostring(field.depth)
                    .. ' cells='
                    .. tostring(count_cells(existing))
                    .. ' (empty delta)'
            )
            return
        end
        to_store = merge_delta_grid(env, existing, grid)
    end
    local did = prior .. ':' .. tostring(field.region) .. ':' .. tostring(field.depth)
    local ok, status = env.scars.apply_closing_record(book, field.region, field.depth, to_store, did, data)
    if ok then
        local delta = mode_or_err == 'delta'
        if not delta or (next(grid.cells) and grid.frame == to_store.frame) then
            grid.world_row_offset = to_store.world_row_offset
            share_closing(env, book, field, grid, delta)
        end
        emit_log(
            env,
            'Scars store '
                .. tostring(field.region)
                .. ':'
                .. tostring(field.depth)
                .. ' cells='
                .. tostring(count_cells(to_store))
                .. ' mode='
                .. tostring(mode_or_err)
                .. ' status='
                .. tostring(status)
                .. ' ticket='
                .. tostring(ticket)
        )
    else
        emit_log(env, 'Scars skipped closing record: ' .. tostring(status))
    end
end

---@param env table
---@param link table
---@param saved table?
---@param prior string?
---@param ticket string
---@param field table?
---@param phase string
---@return table?
function runtime.standing_resume(env, link, saved, prior, ticket, field, phase)
    if type(env) ~= 'table' or not env.scars or not env.scarsData then
        return nil
    end
    local data = env.scarsData
    local book = open_saved_book(env, saved)
    if env.scar_date then
        env.scars.advance_book(book, env.scar_date, data)
    end
    local end_key = runtime.end_key(data)
    local raw = kv_get(link, end_key)
    kv_del(link, end_key)
    if
        phase == 'return'
        and type(field) == 'table'
        and type(prior) == 'string'
        and valid_ticket(prior)
        and type(raw) == 'string'
    then
        apply_returned_packet(env, book, field, prior, ticket, raw)
    end
    return env.scars.save_book(book, data)
end

---@param env table
---@param book table
---@return table[]
local function collect_publish_packets(env, book)
    local data = env.scarsData
    local routes = type(env.depthData) == 'table' and env.depthData.routes or nil
    local list = {}
    if type(routes) == 'table' then
        for region, route in pairs(routes) do
            if type(region) == 'number' and type(route) == 'table' and type(route.sites) == 'table' then
                for depth in pairs(route.sites) do
                    if type(depth) == 'number' then
                        local grid = env.scars.resolve_field(book, region, depth)
                        if grid and next(grid.cells) ~= nil then
                            local pkt = env.scars.encode_grid(grid, data)
                            if pkt then
                                list[#list + 1] = {
                                    addr = env.scars.address(region, depth),
                                    month = grid.last_month or 0,
                                    battles = grid.battles or 0,
                                    packet = pkt,
                                }
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.month ~= b.month then
            return a.month > b.month
        end
        if a.battles ~= b.battles then
            return a.battles > b.battles
        end
        return a.addr < b.addr
    end)
    return list
end

---@param ticket string
---@param items table[]
---@param max_buckets integer
---@return string[]
local function pack_buckets(ticket, items, max_buckets)
    local buckets = {}
    local cur = ''
    local header_len = #ticket + 1
    for i = 1, #items do
        local pkt = items[i].packet
        local candidate = cur == '' and pkt or (cur .. '\n' .. pkt)
        if header_len + #candidate <= MAX_KV_BYTES then
            cur = candidate
        else
            if cur ~= '' then
                buckets[#buckets + 1] = cur
                if #buckets >= max_buckets then
                    return buckets
                end
            end
            if header_len + #pkt <= MAX_KV_BYTES then
                cur = pkt
            else
                cur = ''
            end
        end
    end
    if cur ~= '' and #buckets < max_buckets then
        buckets[#buckets + 1] = cur
    end
    return buckets
end

local function publish_book(env, link, ticket, book)
    local data = env.scarsData
    local items = collect_publish_packets(env, book)
    -- The campaign may age this ground between deployment and settlement.
    -- Dated openings are for display, never replacements for the aged book.
    local header = book.date and ticket .. ':clock' or ticket
    local bodies = pack_buckets(header, items, MAX_KV_BUCKETS)
    if #bodies == 0 then
        delete_bucket_range(link, 1, MAX_KV_BUCKETS, data)
        return 0
    end
    local keep_existing = prepare_existing_buckets(link, #bodies, data)
    local target_count, active_existing = plan_bucket_budget(link, #bodies, keep_existing, data)
    local written = 0
    for i = 1, target_count do
        local key = runtime.bucket_key(i, data)
        local wire = header .. '\n' .. bodies[i]
        if kv_put(link, key, wire) then
            written = i
        else
            delete_bucket_range(link, i, math.max(i, active_existing), data)
            break
        end
    end
    if written < #bodies then
        emit_log(
            env,
            'Scars publish paused at bucket '
                .. tostring(written + 1)
                .. '/'
                .. tostring(#bodies)
                .. ' preserving '
                .. tostring(MIN_SPARE_KV_SLOTS)
                .. ' spare KV slots'
        )
    end
    return written
end

---Publish scarred fields into <= 16 packed ticket-signed `df.sc.b*` KV buckets while
---guaranteeing >= 8 spare KV slots remain free for `df.in`, works, HG, and closing packets.
---Probes free KV headroom once for projected net-new writes (existing bucket replacement
---consumes zero free slots) and cleans up partial failures without intruding on headroom.
---@param env table
---@param link table
---@param ticket string
---@param saved_scars table?
---@return integer
function runtime.standing_publish(env, link, ticket, saved_scars)
    if type(env) ~= 'table' or not env.scars or not env.scarsData or not valid_ticket(ticket) then
        return 0
    end
    local data = env.scarsData
    kv_del(link, runtime.end_key(data))
    local book = env.scars.open_book(saved_scars, data)
    return publish_book(env, link, ticket, book)
end

local function mailbox_matches(link, name, expected)
    local ok, value, why = pcall(link.KV_Get, name)
    return ok and why == nil and value == expected
end

local function quiet_mailbox(data, link, state)
    if
        type(state) ~= 'table'
        or type(state.scars) ~= 'table'
        or state.scars.version ~= data.version
        or type(state.scars.fields) ~= 'table'
        or not valid_ticket(state.ticket)
        or type(link) ~= 'table'
        or not mailbox_matches(link, 'df.in', state.ticket)
    then
        return false
    end
    local keys = {
        'df.begin',
        'df.begin.2',
        'df.end',
        'df.end.2',
        'df.field',
        'df.skipped',
        'df.hg.end',
        runtime.end_key(data),
    }
    for _, name in ipairs(keys) do
        if not mailbox_matches(link, name, nil) then
            return false
        end
    end
    return true
end

---Optional strategic handler. Require explicit negative return checks, including
---the interval before a deferred AI return. Never clear any closing key here.
---@param env table
---@param link table
---@param state table
---@param pending boolean?
---@param returning boolean?
---@return boolean
---@return integer?
function runtime.standing_quiet(env, link, state, pending, returning)
    if type(env) ~= 'table' or not env.scars or not env.scarsData or not env.scar_date then
        return false
    end
    local data = env.scarsData
    if pending ~= false or returning ~= false or not quiet_mailbox(data, link, state) then
        return false
    end
    local book = open_saved_book(env, state)
    if not env.scars.advance_book(book, env.scar_date, data) then
        return false
    end
    -- Commit before best-effort transport, as on settlement. The next resume
    -- will use this record even if there was no room to send it to tactical.
    state.scars = env.scars.save_book(book, data)
    return true, publish_book(env, link, state.ticket, book)
end

---Apply a verified same-frame adjacent-depth shift on the persisted external ScarBook.
---Refuses any geographic, region, depth, frame, shift, or offset mismatch without mutation.
---@param env table
---@param saved_scars table?
---@param src_region integer
---@param src_depth integer
---@param target_region integer
---@param target_depth integer
---@param target_frame string
---@param signed_shift_u integer
---@return table?
---@return boolean
---@return string?
function runtime.standing_shift(
    env,
    saved_scars,
    src_region,
    src_depth,
    target_region,
    target_depth,
    target_frame,
    signed_shift_u
)
    if type(env) ~= 'table' or not env.scars or not env.scarsData then
        return saved_scars, false, 'missing_scars'
    end
    local data = env.scarsData
    local book = env.scars.open_book(saved_scars, data)
    local src = env.scars.resolve_field(book, src_region, src_depth)
    if not src then
        return saved_scars, false, 'no_source'
    end
    local existing = env.scars.resolve_field(book, target_region, target_depth)
    local shifted, err =
        env.scars.shift_grid(src, target_region, target_depth, target_frame, signed_shift_u, data, existing)
    if not shifted then
        return saved_scars, false, err
    end
    local ok, why = env.scars.apply_closing_record(book, target_region, target_depth, shifted, nil, data)
    if not ok then
        return saved_scars, false, why
    end
    return env.scars.save_book(book, data), true, nil
end

---Advance monthly/seasonal ageing across all persisted fields in an external ScarBook.
---@param env table
---@param saved_scars table?
---@param months integer
---@param season string
---@return table?
function runtime.standing_age(env, saved_scars, months, season)
    if type(env) ~= 'table' or not env.scars or not env.scarsData then
        return saved_scars
    end
    local data = env.scarsData
    local book = env.scars.open_book(saved_scars, data)
    for addr, grid in pairs(book.fields) do
        book.fields[addr] = env.scars.age_grid(grid, months, season, data)
    end
    return env.scars.save_book(book, data)
end

---Transition one field in an external ScarBook to a new war-year baseline.
---@param env table
---@param saved_scars table?
---@param region integer
---@param depth integer
---@param new_era integer
---@param baked_baseline integer
---@return table?
---@return boolean
function runtime.standing_transition_year(env, saved_scars, region, depth, new_era, baked_baseline)
    if type(env) ~= 'table' or not env.scars or not env.scarsData then
        return saved_scars, false
    end
    local data = env.scarsData
    local book = env.scars.open_book(saved_scars, data)
    local cur = env.scars.resolve_field(book, region, depth)
    if not cur then
        return saved_scars, false
    end
    local updated = env.scars.transition_year(cur, new_era, baked_baseline)
    local ok = env.scars.apply_closing_record(book, region, depth, updated, nil, data)
    if not ok then
        return saved_scars, false
    end
    return env.scars.save_book(book, data), true
end

---@param link table?
---@param fn_name string
---@param ... any
---@return boolean
local function call_optional_hook(link, fn_name, ...)
    if type(link) ~= 'table' or type(link[fn_name]) ~= 'function' then
        return false
    end
    local ok, res, why = pcall(link[fn_name], ...)
    return ok and res == true and why == nil
end

---@param env table
---@param stats table
---@param reason string
---@return table
local function void_plan_batch(env, stats, reason)
    stats.hook_active = false
    stats.batch_committed = false
    stats.batch_status = 'voided'
    emit_log(env, 'Scars opening batch voided: ' .. reason)
    return stats
end

---@param env table
---@param link table?
---@param battle_id string
---@param plan table
---@param ring table
---@param stats table
---@return boolean
---@return string?
local function dispatch_plan_items(env, link, battle_id, plan, ring, stats)
    for i = 1, #plan.patches do
        local p = plan.patches[i]
        local ok =
            call_optional_hook(link, 'Scars_Apply_Patch', battle_id, p.x, p.y, p.size, p.angle, p.material)
        if not ok then
            return false, 'patch_' .. tostring(i)
        end
        env.scars.fifo_push_decal(ring, { kind = 'patch', i = i })
        stats.patches_sent = stats.patches_sent + 1
    end
    for i = 1, #plan.craters do
        local c = plan.craters[i]
        local ok =
            call_optional_hook(link, 'Scars_Apply_Crater', battle_id, c.x, c.y, c.size, c.angle, c.material)
        if not ok then
            return false, 'crater_' .. tostring(i)
        end
        env.scars.fifo_push_decal(ring, { kind = 'crater', i = i })
        stats.craters_sent = stats.craters_sent + 1
    end
    for i = 1, #plan.woods do
        local w = plan.woods[i]
        if not call_optional_hook(link, 'Scars_Apply_Wood', battle_id, w.x, w.y, w.stage, w.scrub) then
            return false, 'wood_' .. tostring(i)
        end
        stats.woods_sent = stats.woods_sent + 1
    end
    if
        stats.patches_sent ~= #plan.patches
        or stats.craters_sent ~= #plan.craters
        or stats.woods_sent ~= #plan.woods
    then
        return false, 'incomplete_counts'
    end
    return true, nil
end

---@param env table
---@param link table?
---@param battle_id string
---@param session_id string
---@param grid table
---@param plan table
---@param budget table
---@return table
local function apply_plan_hooks(env, link, battle_id, session_id, grid, plan, budget)
    local stats = {
        hook_active = false,
        batch_committed = false,
        batch_status = 'declined',
        patches_sent = 0,
        craters_sent = 0,
        woods_sent = 0,
        evicted = 0,
    }
    local meta = {
        frame = grid.frame,
        era = grid.era,
        battles = grid.battles,
        patches = #plan.patches,
        craters = #plan.craters,
        woods = #plan.woods,
    }
    if not call_optional_hook(link, 'Scars_Begin', battle_id, session_id, grid.region, grid.depth, meta) then
        emit_log(env, 'Scars hooks absent or declined; running fail-open record-only')
        return stats
    end
    if meta.patches == 0 and meta.craters == 0 and meta.woods == 0 then
        stats.hook_active = true
        stats.batch_committed = true
        stats.batch_status = 'empty_cleared'
        return stats
    end
    local ring = env.scars.new_decal_ring(budget.max_active_decals)
    local ok_items, fail_why = dispatch_plan_items(env, link, battle_id, plan, ring, stats)
    stats.evicted = ring.evicted
    if not ok_items then
        return void_plan_batch(env, stats, fail_why or 'apply_failed')
    end
    stats.hook_active = true
    stats.batch_committed = true
    stats.batch_status = 'committed'
    return stats
end

---@param env table
---@param raw string
---@param expected_ticket string
---@param tag string
---@return table?, string?, boolean?
local function find_packet_in_bucket(env, raw, expected_ticket, tag)
    if #raw > MAX_KV_BYTES then
        return nil, 'bad_wire'
    end
    local nl = raw:find('\n', 1, true)
    if not nl then
        return nil, 'bad_wire'
    end
    local header = raw:sub(1, nl - 1)
    local dated = header == expected_ticket .. ':clock'
    if not dated and header ~= expected_ticket then
        return nil, 'ticket_mismatch'
    end
    for line in raw:sub(nl + 1):gmatch('[^\n]+') do
        if line:sub(1, #tag) == tag then
            local grid, err = env.scars.decode_grid(line, env.scarsData)
            return grid, err, dated
        end
    end
    return nil, nil
end

---@param env table
---@param host table
---@param frame string
---@return table?, string?, boolean?
local function lookup_published_grid(env, host, frame)
    if not valid_ticket(host.ticket) then
        return nil, nil
    end
    local field = host.field
    local tag = 'SCAR1:' .. tostring(field.region) .. ':' .. tostring(field.depth) .. ':'
    local last_err = nil
    for i = 1, MAX_KV_BUCKETS do
        local raw = kv_get(host.link, runtime.bucket_key(i, env.scarsData))
        if type(raw) ~= 'string' then
            break
        end
        local decoded, err, dated = find_packet_in_bucket(env, raw, host.ticket, tag)
        if decoded then
            if decoded.region == field.region and decoded.depth == field.depth and decoded.frame == frame then
                return decoded, nil, dated
            end
            return nil, 'field_mismatch'
        end
        if err then
            last_err = err
        end
    end
    return nil, last_err
end

---@param env table
---@param host table
---@param frame string
---@return table?
---@return string?
---@return boolean?
local function load_tactical_grid(env, host, frame)
    local field = host.field
    local data = env.scarsData
    local decoded, err, dated = lookup_published_grid(env, host, frame)
    if decoded then
        emit_log(
            env,
            'Scars match '
                .. tostring(field.region)
                .. ':'
                .. tostring(field.depth)
                .. ' cells='
                .. tostring(count_cells(decoded))
                .. ' battles='
                .. tostring(decoded.battles)
        )
        return decoded, 'matched', dated
    end
    if err then
        emit_log(env, 'Scars fallback ' .. tostring(field.region) .. ':' .. tostring(field.depth) .. ' ' .. err)
    else
        emit_log(env, 'Scars fresh ' .. tostring(field.region) .. ':' .. tostring(field.depth))
    end
    local fresh, new_err = env.scars.new_grid(field.region, field.depth, frame, data, {
        world_row_offset = shared_rows(env, field, frame),
        era = field.era or 1916,
        last_month = field.month or 0,
    })
    if not fresh then
        return nil, new_err or 'invalid_field'
    end
    return fresh, 'fresh'
end

---@param host table
---@param field table
---@param profile string
---@return table
local function build_plan_opts(host, field, profile)
    local season = type(host.season) == 'string' and host.season
        or (type(field.season) == 'string' and field.season or nil)
    local forbidden = type(host.forbidden) == 'table' and host.forbidden
        or (type(field.forbidden) == 'table' and field.forbidden or nil)
    return {
        campaign_seed = type(host.campaign_seed) == 'number' and host.campaign_seed or 0,
        profile = profile,
        season = season,
        forbidden = forbidden,
    }
end

---@param host table
---@return string
local function resolve_frame(host)
    if type(host.frame) == 'string' then
        return host.frame
    end
    if type(host.field.frame) == 'string' then
        return host.field.frame
    end
    return 'standard'
end

---@param host table
---@return string, string
local function resolve_ids(host)
    local t = valid_ticket(host.ticket) and host.ticket or nil
    local suffix = ':' .. tostring(host.field.region) .. ':' .. tostring(host.field.depth)
    local stem = t or 'B0'
    if #stem + #suffix > MAX_ID_BYTES then
        stem = stem:sub(1, math.max(1, MAX_ID_BYTES - #suffix))
    end
    local battle_id = valid_id(host.battle_id) and host.battle_id or (stem .. suffix)
    local session_id = valid_id(host.session_id) and host.session_id or (t or 'S0')
    return battle_id, session_id
end

---@param env table
---@param host table
---@return string?, string?, string?
local function validate_open_args(env, host)
    if type(env) ~= 'table' or not env.scars or not env.scarsData then
        return nil, nil, 'missing_scars'
    end
    if type(host) ~= 'table' or type(host.field) ~= 'table' then
        return nil, nil, 'missing_host'
    end
    local frame = resolve_frame(host)
    if not env.scarsData.frames[frame] then
        return nil, nil, 'bad_frame'
    end
    local battle_id, session_id = resolve_ids(host)
    return frame, battle_id, session_id
end

---Open a tactical Battle Scars driver for one battle.
---Loads ticket-signed packed `df.sc.b*` buckets (falling back cleanly to delta-only fresh grid
---on transport omission or corruption so existing saved scars are never erased on close),
---dispatches Picture 1 ground+woods placements via fail-open injected Scars_* hooks,
---records live shelling impacts, and writes ticket-signed df.sc.end once on close.
---@param env table
---@param host table
---@return table?
---@return string?
function runtime.open(env, host)
    local frame, battle_id, session_id = validate_open_args(env, host)
    if not frame or not battle_id or not session_id then
        return nil, session_id
    end
    local data = env.scarsData
    local field = host.field
    local grid, load_mode, dated = load_tactical_grid(env, host, frame)
    if not grid then
        return nil, load_mode
    end
    local close_mode = load_mode == 'matched' and not dated and 'replace' or 'delta'
    local profile = host.profile == 'weak' and 'weak' or 'normal'
    local budget = data.budgets[profile]
    local plan = env.scars.plan_placements(grid, data, build_plan_opts(host, field, profile))
    local hook_stats = apply_plan_hooks(env, host.link, battle_id, session_id, grid, plan, budget)

    local state = {
        phase = 'PRE_BATTLE',
        closed = false,
        impacts = {},
        dropped_impacts = 0,
        grid = grid,
        closing_written = false,
    }
    local driver = {}

    function driver.on_begin()
        if state.closed then
            return false
        end
        state.phase = 'BATTLE'
        emit_log(
            env,
            'Scars begin '
                .. tostring(field.region)
                .. ':'
                .. tostring(field.depth)
                .. ' battle_id='
                .. battle_id
        )
        return true
    end

    ---@param x number
    ---@param y number
    ---@param weight number
    ---@param in_wood? boolean
    ---@return boolean
    function driver.on_impact(x, y, weight, in_wood)
        if state.closed or state.phase ~= 'BATTLE' then
            return false
        end
        if not (is_finite(x) and is_finite(y) and is_finite(weight) and weight > 0) then
            return false
        end
        if #state.impacts >= MAX_BATTLE_IMPACTS then
            state.dropped_impacts = state.dropped_impacts + 1
            return false
        end
        local wood_flag = in_wood == true
        if in_wood == nil and type(host.wood_at) == 'function' then
            local ok_w, res_w = pcall(host.wood_at, x, y)
            wood_flag = ok_w and res_w == true
        end
        state.impacts[#state.impacts + 1] = { x = x, y = y, weight = weight, in_wood = wood_flag }
        return true
    end

    function driver.on_close()
        if state.closed then
            return state.closing_written
        end
        state.closed = true
        if dated then
            -- Keep the lattice but send only this battle, including hits on
            -- saturated cells that would be invisible in a snapshot diff.
            state.grid = env.scars.new_grid(grid.region, grid.depth, grid.frame, data, grid)
            state.grid.battles = 0
        end
        if #state.impacts > 0 then
            state.grid = env.scars.record_battle(
                state.grid,
                state.impacts,
                {},
                data,
                { month = field.month or state.grid.last_month }
            )
        end
        local packet = env.scars.encode_grid(state.grid, data)
        local wire = (packet and valid_ticket(host.ticket))
                and runtime.encode_kv(host.ticket, packet, data, close_mode)
            or nil
        if wire then
            state.closing_written = kv_put(host.link, runtime.end_key(data), wire)
        end
        if hook_stats.hook_active and hook_stats.batch_committed then
            call_optional_hook(
                host.link,
                'Scars_End',
                battle_id,
                field.region,
                field.depth,
                count_cells(state.grid)
            )
        end
        emit_log(
            env,
            'Scars close '
                .. tostring(field.region)
                .. ':'
                .. tostring(field.depth)
                .. ' cells='
                .. tostring(count_cells(state.grid))
                .. ' impacts='
                .. tostring(#state.impacts)
                .. ' mode='
                .. close_mode
                .. ' written='
                .. tostring(state.closing_written)
        )
        return state.closing_written
    end

    function driver.snapshot()
        return env.scars.copy_grid(state.grid)
    end

    function driver.plan()
        return plan
    end

    function driver.stats()
        return {
            battle_id = battle_id,
            session_id = session_id,
            load_mode = load_mode,
            close_mode = close_mode,
            phase = state.phase,
            closed = state.closed,
            impacts = #state.impacts,
            dropped_impacts = state.dropped_impacts,
            closing_written = state.closing_written,
            hook_active = hook_stats.hook_active,
            batch_committed = hook_stats.batch_committed,
            batch_status = hook_stats.batch_status,
            patches_sent = hook_stats.patches_sent,
            craters_sent = hook_stats.craters_sent,
            woods_sent = hook_stats.woods_sent,
            evicted = hook_stats.evicted,
        }
    end

    return driver, nil
end

---Classify a SpellObject type name into 'ground', 'airburst', or 'ignore' plus shell weight.
---Airburst is classified separately so it never produces ground crater holes.
---@param raw_name any
---@return string
---@return integer
function runtime.classify_spell_type(raw_name)
    if type(raw_name) ~= 'string' or #raw_name == 0 then
        return 'ignore', 0
    end
    local upper = raw_name:upper()
    local weight = GROUND_EXPLOSIVE_WEIGHTS[upper]
    if weight then
        return 'ground', weight
    end
    if AIRBURST_SPELL_TYPES[upper] then
        return 'airburst', 0
    end
    return 'ignore', 0
end

---Create a bounded two-generation tracker for SpellObject impact scanning.
---`live` holds the latest complete snapshot and `previous` holds entries absent from
---exactly one complete snapshot (total tracked entries strictly <= 2 * 128).
---@return table
function runtime.new_impact_tracker()
    return {
        live = {},
        previous = {},
        scans = 0,
        recorded = 0,
        airburst_ignored = 0,
        truncated_ticks = 0,
        failed_reads = 0,
    }
end

---@param game any
---@return boolean
local function has_scan_api(game)
    if type(game) ~= 'table' then
        return false
    end
    for i = 1, #SCAN_GAME_METHODS do
        if type(game[SCAN_GAME_METHODS[i]]) ~= 'function' then
            return false
        end
    end
    return true
end

---@param iter function
---@param iter_state any
---@param ctrl any
---@return string, table?
local function drain_spell_iterator(iter, iter_state, ctrl)
    local objs = {}
    while true do
        local ok_step, val = pcall(iter, iter_state, ctrl)
        if not ok_step then
            return 'fail', nil
        end
        if val == nil then
            return 'ok', objs
        end
        ctrl = val
        if #objs >= MAX_SCAN_OBJECTS_PER_TICK then
            return 'truncated', nil
        end
        objs[#objs + 1] = val
    end
end

---@param game table?
---@return string, table?
local function collect_spell_objects(game)
    if not has_scan_api(game) then
        return 'fail', nil
    end
    ---@cast game table
    local ok_s, obj_set = pcall(game.Create_ObjectSet)
    if not ok_s or not obj_set then
        return 'fail', nil
    end
    local ok_c, c_res = pcall(game.Collect_Objects_By_Classification, obj_set, 'SpellObject')
    if not ok_c or (c_res ~= nil and c_res ~= true) then
        return 'fail', nil
    end
    local ok_v, iter, iter_state, ctrl = pcall(game.ObjectSet_Values, obj_set)
    if not ok_v or type(iter) ~= 'function' then
        return 'fail', nil
    end
    return drain_spell_iterator(iter, iter_state, ctrl)
end

---@param oid any
---@param tname any
---@return boolean
local function valid_spell_identity(oid, tname)
    return is_finite(oid) and math.floor(oid) == oid and type(tname) == 'string' and #tname > 0
end

---@param game table
---@param obj any
---@return string, table?
local function read_spell_entry(game, obj)
    if type(game.Is_Object_Valid) == 'function' then
        local ok_v, valid = pcall(game.Is_Object_Valid, obj)
        if not ok_v then
            return 'fail', nil
        end
        if valid ~= true then
            return 'skip', nil
        end
    end
    local ok_id, oid = pcall(game.Get_Object_ID, obj)
    local ok_t, tname = pcall(game.Get_Object_Type_Name, obj)
    if not (ok_id and ok_t and valid_spell_identity(oid, tname)) then
        return 'fail', nil
    end
    ---@cast oid integer
    ---@cast tname string
    local upper = tname:upper()
    local cls, weight = runtime.classify_spell_type(upper)
    if cls == 'ignore' then
        return 'skip', nil
    end
    local ok_x, x = pcall(game.Get_Object_X, obj)
    local ok_y, y = pcall(game.Get_Object_Y, obj)
    if not (ok_x and ok_y and is_finite(x) and is_finite(y)) then
        return 'fail', nil
    end
    return 'ok', { oid = oid, upper = upper, cls = cls, weight = weight, x = x, y = y }
end

---@param game table
---@param objs table
---@return table?
local function read_complete_spell_snapshot(game, objs)
    local readings = {}
    for i = 1, #objs do
        local status, item = read_spell_entry(game, objs[i])
        if status == 'fail' then
            return nil
        end
        if status == 'ok' and item then
            readings[#readings + 1] = item
        end
    end
    return readings
end

---@param prev table?
---@param kind string
---@param rx integer
---@param ry integer
---@return boolean
local function same_live_entry(prev, kind, rx, ry)
    return type(prev) == 'table' and prev.kind == kind and prev.x == rx and prev.y == ry
end

---@param gens table
---@param next_live table
---@param oid integer
---@return table?
local function prior_spell_entry(gens, next_live, oid)
    local entry = next_live[oid]
    if entry ~= nil then
        return entry
    end
    entry = gens.cur[oid]
    if entry ~= nil then
        return entry
    end
    return gens.prev[oid]
end

---@param gens table
---@param next_live table
---@param tracker table
---@param driver table
---@param item table
---@return integer
local function apply_spell_reading(gens, next_live, tracker, driver, item)
    local rx = math.floor(item.x + 0.5)
    local ry = math.floor(item.y + 0.5)
    local prior = prior_spell_entry(gens, next_live, item.oid)
    next_live[item.oid] = { kind = item.upper, x = rx, y = ry }
    if same_live_entry(prior, item.upper, rx, ry) then
        return 0
    end
    if item.cls == 'airburst' then
        tracker.airburst_ignored = tracker.airburst_ignored + 1
        return 0
    end
    if driver.on_impact(item.x, item.y, item.weight, nil) then
        tracker.recorded = tracker.recorded + 1
        return 1
    end
    return 0
end

---@param cur_live table
---@param next_live table
---@return table
local function build_absent_generation(cur_live, next_live)
    local absent = {}
    for oid, entry in pairs(cur_live) do
        if next_live[oid] == nil then
            absent[oid] = entry
        end
    end
    return absent
end

---@param tracker any
---@param driver any
---@return boolean
local function can_scan_driver(tracker, driver)
    if type(driver) ~= 'table' or type(tracker) ~= 'table' then
        return false
    end
    local st = driver.stats()
    return not st.closed and st.phase == 'BATTLE' and st.impacts < MAX_BATTLE_IMPACTS
end

---Poll live SpellObjects during BATTLE phase with bounded two-generation deduplication.
---Retains the latest complete snapshot (`live`) plus entries absent from exactly one
---complete snapshot (`previous`, total <= 2 * MAX_SCAN_OBJECTS_PER_TICK) so a single
---transient empty/partial scan dip never double-counts lingering IDs, while an ID at a
---changed position/kind counts immediately and two complete absences allow same-ID reuse.
---Over-cap (>128) or unreadable ticks never age generations or record partial counts.
---@param game table?
---@param tracker table
---@param driver table?
---@return integer
function runtime.scan_impacts(game, tracker, driver)
    if not can_scan_driver(tracker, driver) then
        return 0
    end
    ---@cast driver table
    local status, objs = collect_spell_objects(game)
    if status == 'fail' then
        tracker.failed_reads = tracker.failed_reads + 1
        return 0
    end
    tracker.scans = tracker.scans + 1
    if status == 'truncated' or not objs then
        tracker.truncated_ticks = tracker.truncated_ticks + 1
        return 0
    end
    ---@cast game table
    local readings = read_complete_spell_snapshot(game, objs)
    if not readings then
        tracker.failed_reads = tracker.failed_reads + 1
        return 0
    end
    local cur_live = type(tracker.live) == 'table' and tracker.live or {}
    local prev_absent = type(tracker.previous) == 'table' and tracker.previous or {}
    local gens = { cur = cur_live, prev = prev_absent }
    local next_live = {}
    local added = 0
    for i = 1, #readings do
        added = added + apply_spell_reading(gens, next_live, tracker, driver, readings[i])
    end
    tracker.live = next_live
    tracker.previous = build_absent_generation(cur_live, next_live)
    return added
end

---@param val any
---@return any
local function eval_opt(val)
    if type(val) == 'function' then
        local ok, res = pcall(val)
        return ok and res or nil
    end
    return val
end

---@param tbl table?
---@return integer
local function count_entries(tbl)
    if type(tbl) ~= 'table' then
        return 0
    end
    local n = 0
    for _ in pairs(tbl) do
        n = n + 1
    end
    return n
end

---@param register_fn any
---@param callback any
---@return boolean, any, any
local function call_cache_register(register_fn, callback)
    if type(register_fn) ~= 'function' then
        return false, nil, 'ERR_NO_REGISTER'
    end
    local ok, res, err = pcall(register_fn, callback)
    if not ok then
        return false, nil, res
    end
    if res == true and err == nil then
        return true, res, err
    end
    return false, res, err
end

---@param spec table
---@param link table?
---@param env table
---@param ticket string?
---@return table?
local function build_attach_host(spec, link, env, ticket)
    if type(spec.locate) ~= 'function' then
        return nil
    end
    local ok_l, locate_fn = pcall(spec.locate, env)
    if not ok_l or type(locate_fn) ~= 'function' then
        return nil
    end
    local ok_f, field = pcall(locate_fn)
    if not ok_f or type(field) ~= 'table' then
        return nil
    end
    return {
        link = link,
        ticket = ticket,
        field = field,
        frame = eval_opt(spec.frame),
        session_id = eval_opt(spec.session_id),
        campaign_seed = eval_opt(spec.campaign_seed),
        profile = eval_opt(spec.profile),
        season = eval_opt(spec.season),
        forbidden = eval_opt(spec.forbidden),
        wood_at = type(spec.wood_at) == 'function' and spec.wood_at or nil,
    }
end

---@param spec table
---@return table?, table?
local function resolve_attach_context(spec)
    if type(spec.bridge) ~= 'function' or type(spec.env) ~= 'function' then
        return nil, nil
    end
    local ok_b, link = pcall(spec.bridge)
    if not ok_b or type(link) ~= 'table' then
        return nil, nil
    end
    local ok_e, env = pcall(spec.env, link)
    if not ok_e or type(env) ~= 'table' then
        return nil, nil
    end
    return link, env
end

---@param fn function
---@param ... any
---@return boolean
---@return table
---@return integer
local function pcall_capture(fn, ...)
    local function pack(ok, ...)
        return ok, { ... }, select('#', ...)
    end
    return pack(pcall(fn, ...))
end

---@param item any
---@return number?
---@return number?
---@return any
---@return boolean?
local function extract_reported_impact(item)
    if type(item) ~= 'table' or not (is_finite(item.x) and is_finite(item.y)) then
        return nil, nil, nil, nil
    end
    if item.in_wood ~= nil and type(item.in_wood) ~= 'boolean' then
        return nil, nil, nil, nil
    end
    local w = 1
    if item.weight ~= nil then
        w = item.weight
    end
    return item.x, item.y, w, item.in_wood
end

---@param drain_fn function
---@param driver table
---@return integer
local function drain_reported_impacts(drain_fn, driver)
    local ok_d, list = pcall(drain_fn)
    if not ok_d or type(list) ~= 'table' then
        return 0
    end
    local count = math.min(#list, MAX_SCAN_OBJECTS_PER_TICK)
    local added = 0
    for i = 1, count do
        local x, y, w, in_wood = extract_reported_impact(list[i])
        if x ~= nil then
            local ok_i, rec = pcall(driver.on_impact, x, y, w, in_wood)
            if ok_i and rec == true then
                added = added + 1
            end
        end
    end
    return added
end

---Thin tactical lifecycle controller mirroring V2_HeldGround.attach so return adapters stay minimal.
---Handles early ticket peeking, Pre-Battle open, Battle-only bounded SpellObject scanning, and
---single-slot On_Before_Cache_Tactical chaining or fallback registration at BATTLE start.
---@param spec table
---@return table
function runtime.attach(spec)
    local driver = nil
    local ticket = nil
    local in_battle = false
    local closed = false
    local cache_armed = false
    local battle_timer = nil
    local tracker = runtime.new_impact_tracker()

    local function is_reload()
        return type(spec.is_load) == 'function' and eval_opt(spec.is_load) == true
    end

    local function is_disabled()
        if spec.enabled == nil then
            return false
        end
        return eval_opt(spec.enabled) ~= true
    end

    local function stop_battle_timer()
        if battle_timer ~= nil and type(spec.timers) == 'table' and type(spec.timers.stop) == 'function' then
            pcall(spec.timers.stop, battle_timer)
        end
        battle_timer = nil
    end

    local function peek_ticket(link)
        if ticket then
            return ticket
        end
        local explicit = eval_opt(spec.ticket)
        if valid_ticket(explicit) then
            ticket = explicit
            return ticket
        end
        local target = link
        if type(target) ~= 'table' and type(spec.bridge) == 'function' then
            local ok_b, bridged = pcall(spec.bridge)
            if ok_b and type(bridged) == 'table' then
                target = bridged
            end
        end
        local val = kv_get(target, 'df.in')
        if valid_ticket(val) then
            ticket = val
        end
        return ticket
    end

    local function close_driver()
        if closed then
            return
        end
        closed = true
        in_battle = false
        stop_battle_timer()
        tracker.live = {}
        tracker.previous = {}
        if driver then
            pcall(driver.on_close)
        end
    end

    local function arm_cache()
        if cache_armed or type(spec.register_cache) ~= 'function' then
            return false
        end
        local ok_r = call_cache_register(spec.register_cache, close_driver)
        if ok_r then
            cache_armed = true
        end
        return ok_r
    end

    local function ensure_open()
        if driver or closed or is_reload() or is_disabled() then
            return driver
        end
        local link, env = resolve_attach_context(spec)
        if not link or not env then
            return nil
        end
        local host = build_attach_host(spec, link, env, peek_ticket(link))
        if not host then
            return nil
        end
        local open_fn = type(spec.open) == 'function' and spec.open or runtime.open
        local ok_o, opened = pcall(open_fn, env, host)
        if ok_o and type(opened) == 'table' then
            driver = opened
        end
        return driver
    end

    local ctrl = {}

    local function start_battle_timer()
        if battle_timer ~= nil or type(spec.timers) ~= 'table' then
            return
        end
        if type(spec.timers.start_battle_tick) ~= 'function' then
            return
        end
        local ok_t, handle = pcall(spec.timers.start_battle_tick, function()
            pcall(ctrl.on_tick)
        end)
        if ok_t and handle ~= nil then
            battle_timer = handle
        end
    end

    function ctrl.peek()
        if closed or is_reload() or is_disabled() then
            return ticket
        end
        return peek_ticket(nil)
    end

    function ctrl.on_phase(phase_name, armed)
        if closed or is_reload() or is_disabled() then
            return
        end
        if phase_name == 'GAME_PHASE_TACTICAL_PRE_BATTLE' then
            in_battle = false
            stop_battle_timer()
            ensure_open()
        elseif phase_name == 'GAME_PHASE_TACTICAL_BATTLE' then
            local opened = ensure_open()
            if opened then
                local ok_b, begun = pcall(opened.on_begin)
                in_battle = ok_b and begun == true
                if in_battle then
                    start_battle_timer()
                end
                if in_battle and not armed and not cache_armed then
                    arm_cache()
                end
            else
                in_battle = false
                stop_battle_timer()
            end
        else
            in_battle = false
            stop_battle_timer()
        end
    end

    function ctrl.on_tick()
        if not in_battle or closed or not driver then
            return 0
        end
        if type(spec.drain_impacts) == 'function' then
            return drain_reported_impacts(spec.drain_impacts, driver)
        end
        if type(spec.bridge) ~= 'function' then
            return 0
        end
        local ok_b, _, game = pcall(spec.bridge)
        if not ok_b then
            return 0
        end
        local ok_s, added = pcall(runtime.scan_impacts, game, tracker, driver)
        return ok_s and added or 0
    end

    function ctrl.wrap_cache(register_fn)
        return function(cb)
            if type(cb) ~= 'function' then
                local ok_c, res_c, err_c = call_cache_register(register_fn, cb)
                if cb == nil and ok_c then
                    cache_armed = false
                end
                return res_c, err_c
            end
            local ok_r, res_r, err_r = call_cache_register(register_fn, function(...)
                local ok_cb, out, n = pcall_capture(cb, ...)
                close_driver()
                if not ok_cb then
                    error(out[1], 0)
                end
                return unpack(out, 1, n)
            end)
            if ok_r then
                cache_armed = true
            end
            return res_r, err_r
        end
    end

    function ctrl.on_close()
        close_driver()
    end

    function ctrl.close()
        close_driver()
        driver = nil
    end

    function ctrl.stats()
        return {
            opened = driver ~= nil,
            in_battle = in_battle,
            closed = closed,
            cache_armed = cache_armed,
            timer_active = battle_timer ~= nil,
            ticket = ticket,
            driver = driver and driver.stats() or nil,
            scanner = {
                scans = tracker.scans,
                recorded = tracker.recorded,
                airburst_ignored = tracker.airburst_ignored,
                truncated_ticks = tracker.truncated_ticks,
                failed_reads = tracker.failed_reads,
                live_count = count_entries(tracker.live),
                previous_count = count_entries(tracker.previous),
            },
        }
    end

    return ctrl
end

runtime.MAX_KV_BUCKETS = MAX_KV_BUCKETS
runtime.MIN_SPARE_KV_SLOTS = MIN_SPARE_KV_SLOTS
runtime.MAX_SCAN_OBJECTS_PER_TICK = MAX_SCAN_OBJECTS_PER_TICK

return runtime
