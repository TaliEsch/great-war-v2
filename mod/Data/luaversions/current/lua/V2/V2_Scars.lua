-- Battle Scars campaign & tactical runtime (pure injected-port adapter, zero engine globals).
-- Wires external per-field ScarBook persistence, separate ticket-signed df.sc.* KV handoff,
-- battle shelling recording, verified same-frame shifts, monthly/seasonal ageing, year transitions,
-- battle_count-agnostic last-closing-record returns, and fail-open V2Engine.Scars_* hooks.
-- Ground and woods only (OWNER-DECISIONS 28 Dec 15:18 UTC): zero unapproved fallen/wrecks/crosses.
local runtime = { module = 'V2_Scars' }

local MAX_KV_BYTES = 16384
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

---Build the per-field KV key `df.sc.<region>.<depth>`.
---@param region integer
---@param depth integer
---@param data ScarsData
---@return string
function runtime.kv_key(region, depth, data)
    local prefix = type(data) == 'table' and type(data.kv_prefix) == 'string' and data.kv_prefix or 'df.sc'
    return prefix .. '.' .. tostring(region) .. '.' .. tostring(depth)
end

---Build the tactical-to-strategic closing KV key `df.sc.end`.
---@param data ScarsData
---@return string
function runtime.end_key(data)
    local prefix = type(data) == 'table' and type(data.kv_prefix) == 'string' and data.kv_prefix or 'df.sc'
    return prefix .. '.end'
end

---Wrap an encoded SCAR1 packet with a campaign ticket for separate KV transport.
---@param ticket string
---@param packet string
---@param data ScarsData
---@return string?
---@return string?
function runtime.encode_kv(ticket, packet, data)
    if not valid_ticket(ticket) then
        return nil, 'bad_ticket'
    end
    local max_pkt = type(data) == 'table' and type(data.max_packet_bytes) == 'number' and data.max_packet_bytes
        or 8192
    if type(packet) ~= 'string' or #packet == 0 or #packet > max_pkt or packet:find('[\r\n]', 1, false) then
        return nil, 'bad_packet'
    end
    local wire = ticket .. '\n' .. packet
    if #wire > MAX_KV_BYTES then
        return nil, 'too_large'
    end
    return wire, nil
end

---Verify campaign ticket and decode a SCAR1 KV value into a ScarGrid.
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
    local ticket, packet = raw:match('^([^\n]+)\n([^\n]+)$')
    if not ticket or not packet then
        return nil, 'bad_wire'
    end
    if ticket ~= expected_ticket then
        return nil, 'ticket_mismatch'
    end
    return env.scars.decode_grid(packet, env.scarsData)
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
        local grid, err = runtime.decode_kv(env, raw, prior)
        if not grid then
            emit_log(env, 'Scars ignored closing packet: ' .. tostring(err))
        elseif grid.region ~= field.region or grid.depth ~= field.depth then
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
        else
            local did = prior .. ':' .. tostring(field.region) .. ':' .. tostring(field.depth)
            local ok, status = env.scars.apply_closing_record(book, field.region, field.depth, grid, did, data)
            if ok then
                emit_log(
                    env,
                    'Scars store '
                        .. tostring(field.region)
                        .. ':'
                        .. tostring(field.depth)
                        .. ' cells='
                        .. tostring(count_cells(grid))
                        .. ' status='
                        .. tostring(status)
                        .. ' ticket='
                        .. tostring(ticket)
                )
            else
                emit_log(env, 'Scars skipped closing record: ' .. tostring(status))
            end
        end
    end
    return env.scars.save_book(book, data)
end

---@param env table
---@param link table
---@param ticket string
---@param book table
---@param region any
---@param depth any
local function publish_field(env, link, ticket, book, region, depth)
    if type(region) ~= 'number' or type(depth) ~= 'number' then
        return
    end
    local data = env.scarsData
    local name = runtime.kv_key(region, depth, data)
    local grid = env.scars.resolve_field(book, region, depth)
    if grid and next(grid.cells) ~= nil then
        local packet = env.scars.encode_grid(grid, data)
        local wire = packet and runtime.encode_kv(ticket, packet, data) or nil
        if wire then
            kv_put(link, name, wire)
            return
        end
    end
    kv_del(link, name)
end

---Publish non-empty scarred fields to separate ticket-signed df.sc.<r>.<d> KV slots.
---Deletes absent/clean slots and stale df.sc.end so stale scars never bleed across battles.
---@param env table
---@param link table
---@param ticket string
---@param saved_scars table?
function runtime.standing_publish(env, link, ticket, saved_scars)
    if type(env) ~= 'table' or not env.scars or not env.scarsData then
        return
    end
    local data = env.scarsData
    kv_del(link, runtime.end_key(data))
    local book = env.scars.open_book(saved_scars, data)
    local routes = type(env.depthData) == 'table' and env.depthData.routes or nil
    if type(routes) ~= 'table' then
        return
    end
    for region, route in pairs(routes) do
        if type(route) == 'table' and type(route.sites) == 'table' then
            for depth in pairs(route.sites) do
                publish_field(env, link, ticket, book, region, depth)
            end
        end
    end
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
---@param host table
---@param frame string
---@return ScarGrid
---@return string
local function load_tactical_grid(env, host, frame)
    local field = host.field
    local data = env.scarsData
    local kv_name = runtime.kv_key(field.region, field.depth, data)
    local raw = valid_ticket(host.ticket) and kv_get(host.link, kv_name) or nil
    if type(raw) == 'string' then
        local decoded, err = runtime.decode_kv(env, raw, host.ticket)
        if
            decoded
            and decoded.region == field.region
            and decoded.depth == field.depth
            and decoded.frame == frame
        then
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
            return decoded, 'matched'
        end
        local reason = err or 'field_mismatch'
        emit_log(
            env,
            'Scars fallback '
                .. tostring(field.region)
                .. ':'
                .. tostring(field.depth)
                .. ' '
                .. tostring(reason)
        )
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
    return fresh, 'fresh'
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
---Loads ticket-signed df.sc.<r>.<d> (falling back cleanly to fresh grid on error),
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
    local grid, load_mode = load_tactical_grid(env, host, frame)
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
        local wire = (packet and valid_ticket(host.ticket)) and runtime.encode_kv(host.ticket, packet, data)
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

return runtime
