-- Battle Scars campaign & tactical runtime (pure injected-port adapter, zero engine globals).
-- Wires external per-field ScarBook persistence, packed ticket-signed df.sc.b* KV buckets with
-- guaranteed spare-slot headroom in the shared 320-entry KV table, delta-safe preservation on
-- transport omission/corruption, battle shelling recording, verified same-frame shifts, ageing,
-- year transitions, battle_count-agnostic returns, and fail-open V2Engine.Scars_* hooks.
local runtime = { module = 'V2_Scars' }

local MAX_KV_BYTES = 16384
local MAX_KV_BUCKETS = 16
local MIN_SPARE_KV_SLOTS = 8
local MAX_BATTLE_IMPACTS = 4096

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
    return type(v) == 'string' and #v > 0 and #v <= 96 and v:match('^[%w_%-:.]+$') ~= nil
end

---@param env table
---@param text string
local function emit_log(env, text)
    if type(env) == 'table' and type(env.log) == 'function' then
        pcall(env.log, text)
    end
end

---@param data ScarsData?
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
---@param data ScarsData?
---@return string
function runtime.bucket_key(index, data)
    return kv_prefix(data) .. '.b' .. tostring(index)
end

---Build the tactical-to-strategic closing KV key `df.sc.end`.
---@param data ScarsData?
---@return string
function runtime.end_key(data)
    return kv_prefix(data) .. '.end'
end

---Wrap an encoded SCAR1 packet with a campaign ticket and closing mode ('replace'|'delta').
---@param ticket string
---@param packet string
---@param data ScarsData
---@param mode? string
---@return string?
---@return string?
function runtime.encode_kv(ticket, packet, data, mode)
    if not valid_ticket(ticket) then
        return nil, 'bad_ticket'
    end
    local tag = mode == 'delta' and 'delta' or 'replace'
    local max_pkt = type(data) == 'table' and type(data.max_packet_bytes) == 'number' and data.max_packet_bytes
        or 8192
    if type(packet) ~= 'string' or #packet == 0 or #packet > max_pkt or packet:find('[\r\n]', 1, false) then
        return nil, 'bad_packet'
    end
    local wire = ticket .. ':' .. tag .. '\n' .. packet
    if #wire > MAX_KV_BYTES then
        return nil, 'too_large'
    end
    return wire, nil
end

---Verify campaign ticket and decode a closing SCAR1 KV value into (ScarGrid, mode).
---@param env table
---@param raw any
---@param expected_ticket string
---@return ScarGrid?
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
    if not ticket then
        ticket, mode = header, 'replace'
    end
    if ticket ~= expected_ticket or (mode ~= 'replace' and mode ~= 'delta') then
        return nil, 'ticket_mismatch'
    end
    local grid, err = env.scars.decode_grid(packet, env.scarsData)
    if not grid then
        return nil, err
    end
    return grid, mode
end

---Probe whether at least `need` free KV slots exist without keeping any probe key.
---@param link table
---@param need integer
---@param data ScarsData?
---@return boolean
local function has_spare_kv_slots(link, need, data)
    local prefix = kv_prefix(data) .. '._r'
    local created = {}
    local ok_all = true
    for i = 1, need do
        local pkey = prefix .. tostring(i)
        if kv_put(link, pkey, '1') then
            created[#created + 1] = pkey
        else
            ok_all = false
            break
        end
    end
    for i = #created, 1, -1 do
        kv_del(link, created[i])
    end
    return ok_all
end

---Verify headroom and write one packed bucket without ever intruding on reserved spare slots.
---@param link table
---@param key string
---@param wire string
---@param spare integer
---@param data ScarsData?
---@return boolean
local function put_bucket_with_headroom(link, key, wire, spare, data)
    local existed = kv_get(link, key) ~= nil
    local need = existed and spare or (spare + 1)
    if not has_spare_kv_slots(link, need, data) then
        return false
    end
    return kv_put(link, key, wire)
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

---Merge a delta ScarGrid (from an omitted/corrupt-transport tactical run) onto an existing saved grid.
---Never erases existing cells; adds new shelling/wood/casualty wear safely within caps.
---@param env table
---@param existing ScarGrid
---@param delta ScarGrid
---@return ScarGrid
local function merge_delta_grid(env, existing, delta)
    local data = env.scarsData
    local out = env.scars.copy_grid(existing)
    if existing.frame ~= delta.frame or next(delta.cells) == nil then
        return out
    end
    out.battles = (out.battles or 0) + math.max(1, delta.battles or 0)
    if (delta.last_month or 0) > (out.last_month or 0) then
        out.last_month = delta.last_month
    end
    for k, dcell in pairs(delta.cells) do
        local cur = out.cells[k]
        if cur then
            cur.shell = math.min(data.max_shell, cur.shell + dcell.shell)
            cur.wood = math.min(data.max_wood, math.max(cur.wood, dcell.wood))
            cur.dead = math.min(data.max_dead, cur.dead + dcell.dead)
            cur.bias = merge_bias(cur.bias, dcell.bias)
            cur.fresh = 1
            cur.quiet = 0
            cur.scrub = 0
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
                    .. ' (delta empty after transport miss)'
            )
            return
        end
        to_store = merge_delta_grid(env, existing, grid)
    end
    local did = prior .. ':' .. tostring(field.region) .. ':' .. tostring(field.depth)
    local ok, status = env.scars.apply_closing_record(book, field.region, field.depth, to_store, did, data)
    if ok then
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
    local end_key = runtime.end_key(data)
    local raw = kv_get(link, end_key)
    kv_del(link, end_key)
    if phase == 'return' and type(field) == 'table' and valid_ticket(prior) and type(raw) == 'string' then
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
---@return string[], boolean
local function pack_buckets(ticket, items, max_buckets)
    local buckets = {}
    local cur = ''
    local omitted = false
    local header_len = #ticket + 9 -- ':partial\n'
    for i = 1, #items do
        local pkt = items[i].packet
        local candidate = cur == '' and pkt or (cur .. '\n' .. pkt)
        if header_len + #candidate <= MAX_KV_BYTES then
            cur = candidate
        else
            if cur ~= '' then
                buckets[#buckets + 1] = cur
                if #buckets >= max_buckets then
                    return buckets, true
                end
            end
            if header_len + #pkt <= MAX_KV_BYTES then
                cur = pkt
            else
                cur = ''
                omitted = true
            end
        end
    end
    if cur ~= '' then
        if #buckets < max_buckets then
            buckets[#buckets + 1] = cur
        else
            omitted = true
        end
    end
    return buckets, omitted
end

---Publish scarred fields into <= 16 packed ticket-signed `df.sc.b*` KV buckets while
---guaranteeing >= 8 spare KV slots remain free for `df.in`, works, HG, and closing packets.
---Stamps bucket headers `:full` only when every scarred field is published, else `:partial`.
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
    local items = collect_publish_packets(env, book)
    local bodies, omitted = pack_buckets(ticket, items, MAX_KV_BUCKETS)
    local written = 0
    local paused = false
    for i = 1, #bodies do
        local tag = omitted and ':partial\n' or ':full\n'
        local wire = ticket .. tag .. bodies[i]
        if put_bucket_with_headroom(link, runtime.bucket_key(i, data), wire, MIN_SPARE_KV_SLOTS, data) then
            written = i
        else
            paused = true
            emit_log(
                env,
                'Scars publish paused at bucket '
                    .. tostring(i)
                    .. '/'
                    .. tostring(#bodies)
                    .. ' preserving '
                    .. tostring(MIN_SPARE_KV_SLOTS)
                    .. ' spare KV slots'
            )
            break
        end
    end
    if paused and written > 0 and not omitted then
        -- Downgrade already-written bucket headers to :partial so tactical knows not all fields fit.
        for i = 1, written do
            kv_put(link, runtime.bucket_key(i, data), ticket .. ':partial\n' .. bodies[i])
        end
    end
    for i = written + 1, MAX_KV_BUCKETS do
        kv_del(link, runtime.bucket_key(i, data))
    end
    return written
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
    local ok, res = pcall(link[fn_name], ...)
    return ok and res ~= false
end

---@param env table
---@param link table?
---@param battle_id string
---@param session_id string
---@param grid ScarGrid
---@param plan table
---@param budget ScarBudgetProfile
---@return table
local function apply_plan_hooks(env, link, battle_id, session_id, grid, plan, budget)
    local ring = env.scars.new_decal_ring(budget.max_active_decals)
    local stats = {
        hook_active = false,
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
    stats.hook_active = true
    for i = 1, #plan.patches do
        local p = plan.patches[i]
        if call_optional_hook(link, 'Scars_Apply_Patch', battle_id, p.x, p.y, p.size, p.intensity, p.kind) then
            env.scars.fifo_push_decal(ring, { kind = 'patch', i = i })
            stats.patches_sent = stats.patches_sent + 1
        end
    end
    for i = 1, #plan.craters do
        local c = plan.craters[i]
        if call_optional_hook(link, 'Scars_Apply_Crater', battle_id, c.x, c.y, c.size, c.intensity) then
            env.scars.fifo_push_decal(ring, { kind = 'crater', i = i })
            stats.craters_sent = stats.craters_sent + 1
        end
    end
    for i = 1, #plan.woods do
        local w = plan.woods[i]
        if call_optional_hook(link, 'Scars_Apply_Wood', battle_id, w.x, w.y, w.stage) then
            stats.woods_sent = stats.woods_sent + 1
        end
    end
    stats.evicted = ring.evicted
    return stats
end

---@param env table
---@param raw string
---@param expected_ticket string
---@param tag string
---@return ScarGrid?, string?, string?
local function find_packet_in_bucket(env, raw, expected_ticket, tag)
    if #raw > MAX_KV_BYTES then
        return nil, 'bad_wire', nil
    end
    local nl = raw:find('\n', 1, true)
    if not nl then
        return nil, 'bad_wire', nil
    end
    local header = raw:sub(1, nl - 1)
    local ticket, scope = header:match('^([^:]+):([a-z]+)$')
    if not ticket then
        ticket, scope = header, 'partial'
    end
    if ticket ~= expected_ticket or (scope ~= 'full' and scope ~= 'partial') then
        return nil, 'ticket_mismatch', nil
    end
    for line in raw:sub(nl + 1):gmatch('[^\n]+') do
        if line:sub(1, #tag) == tag then
            local g, err = env.scars.decode_grid(line, env.scarsData)
            return g, err, scope
        end
    end
    return nil, nil, scope
end

---@param env table
---@param host table
---@param frame string
---@return ScarGrid?, string?, boolean
local function lookup_published_grid(env, host, frame)
    if not valid_ticket(host.ticket) then
        return nil, nil, false
    end
    local field = host.field
    local tag = 'SCAR1:' .. tostring(field.region) .. ':' .. tostring(field.depth) .. ':'
    local last_err = nil
    local saw_any, all_full = false, true
    for i = 1, MAX_KV_BUCKETS do
        local raw = kv_get(host.link, runtime.bucket_key(i, env.scarsData))
        if type(raw) ~= 'string' then
            break
        end
        saw_any = true
        local decoded, err, scope = find_packet_in_bucket(env, raw, host.ticket, tag)
        if scope ~= 'full' then
            all_full = false
        end
        if decoded then
            if decoded.region == field.region and decoded.depth == field.depth and decoded.frame == frame then
                return decoded, nil, true
            end
            return nil, 'field_mismatch', false
        end
        if err then
            last_err = err
            all_full = false
        end
    end
    return nil, last_err, (saw_any and all_full and last_err == nil)
end

---@param env table
---@param host table
---@param frame string
---@return ScarGrid
---@return string
---@return boolean
local function load_tactical_grid(env, host, frame)
    local field = host.field
    local data = env.scarsData
    local decoded, err, trust_base = lookup_published_grid(env, host, frame)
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
        return decoded, 'matched', true
    end
    if err then
        emit_log(env, 'Scars fallback ' .. tostring(field.region) .. ':' .. tostring(field.depth) .. ' ' .. err)
    else
        emit_log(env, 'Scars fresh ' .. tostring(field.region) .. ':' .. tostring(field.depth))
    end
    local fresh = assert(
        env.scars.new_grid(field.region, field.depth, frame, data, {
            era = field.era or 1916,
            last_month = field.month or 0,
        }),
        'invalid scars field'
    )
    return fresh, 'fresh', trust_base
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
    local battle_id = valid_id(host.battle_id) and host.battle_id
        or ((t or 'B0') .. ':' .. tostring(host.field.region) .. ':' .. tostring(host.field.depth))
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
---dispatches Picture 1 ground+woods placements via fail-open V2Engine.Scars_* hooks,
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
    local grid, load_mode, trust_base = load_tactical_grid(env, host, frame)
    local close_mode = trust_base and 'replace' or 'delta'
    local profile = host.profile == 'weak' and 'weak' or 'normal'
    local budget = data.budgets[profile]
    local plan = env.scars.plan_placements(grid, data, {
        campaign_seed = type(host.campaign_seed) == 'number' and host.campaign_seed or 0,
        profile = profile,
    })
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
        call_optional_hook(
            host.link,
            'Scars_End',
            battle_id,
            field.region,
            field.depth,
            count_cells(state.grid)
        )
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
            patches_sent = hook_stats.patches_sent,
            craters_sent = hook_stats.craters_sent,
            woods_sent = hook_stats.woods_sent,
            evicted = hook_stats.evicted,
        }
    end

    return driver, nil
end

runtime.MAX_KV_BUCKETS = MAX_KV_BUCKETS
runtime.MIN_SPARE_KV_SLOTS = MIN_SPARE_KV_SLOTS

return runtime
