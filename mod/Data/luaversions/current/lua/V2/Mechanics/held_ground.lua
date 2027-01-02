-- Pure rules for Held Ground (persistent flag carry-over).
-- Zero engine calls, zero CObjectRef handles, symmetric for both F1 (Allied) and F2 (German).
-- Works identically whether human or AI captures a non-HQ control point before HQ falls.
---@class HeldGroundFieldRecord
---@field region integer
---@field depth integer
---@field instance string
---@field previous integer
---@field serial integer
---@field holder? 'F1'|'F2'
---@field flags table<string, 'F1'|'F2'>

---@class HeldGroundBookState: V2RuleState
---@field version integer
---@field serial integer
---@field fields table<string, HeldGroundFieldRecord>

---@class HeldGroundSnapshot
---@field region integer
---@field depth integer
---@field instance string
---@field previous integer
---@field holder? 'F1'|'F2'|string
---@field hq_owners table<string, string>
---@field cp_owners table<string, string>
---@field surrender? boolean
---@field swept? boolean

---@class HeldGroundEval
---@field eligible boolean
---@field hq_fell boolean
---@field count integer
---@field carried table<string, 'F1'|'F2'>
---@field reason string

---@class HeldGroundCompany
---@field id integer|string
---@field side 'F1'|'F2'
---@field unit_type string
---@field is_tank? boolean
---@field x? number
---@field y? number
---@field regions table<string, boolean>
---@field order_seq? integer

---@class HeldGroundRelocation
---@field id integer|string
---@field cp_name string
---@field side 'F1'|'F2'
---@field unit_type string
---@field is_tank? boolean
---@field reason 'cap'|'tank'|'enemy_area'
---@field kept integer
---@field cap integer

---@class HeldGroundFlagCap
---@field side 'F1'|'F2'
---@field kept integer
---@field cap integer
---@field remaining integer
---@field text string

---@class HeldGroundLockSlot
---@field owner 'F1'|'F2'
---@field locked boolean
---@field magnets integer

---@class HeldGroundLockState
---@field duration_s integer
---@field remaining_s number
---@field elapsed_s number
---@field unlocked_all boolean
---@field slots table<string, HeldGroundLockSlot>

---@class HeldGroundUnlockEvent
---@field cp_name string
---@field owner 'F1'|'F2'
---@field reason 'timer'|'recapture'
---@field elapsed integer

---@class HeldGroundZone
---@field cp string
---@field owner 'F1'|'F2'
---@field x number
---@field y number
---@field radius integer

---@class HeldGroundAIContext
---@field active boolean
---@field locked_cps table<string, boolean>
---@field forward_cap_left integer
---@field unlock_in_s number
---@field zones HeldGroundZone[]

---@class HeldGroundEvent: V2Event
---@field snapshot? HeldGroundSnapshot
---@field depth? integer

local rule = { id = 'held_ground', version = 1, events = { hg_record = true, hg_clear = true } }

local MAX_INT = 2147483647
local MOD = 2147483647

---@param n any
---@param low integer
---@param high integer
---@return boolean
local function is_int(n, low, high)
    return type(n) == 'number' and n >= low and n <= high and n == math.floor(n)
end

---@param text string
---@return integer
function rule.checksum(text)
    assert(type(text) == 'string', 'checksum input must be string')
    local sum = 17
    for i = 1, #text do
        sum = (sum * 131 + string.byte(text, i)) % MOD
    end
    return sum
end

---@param region integer
---@param depth integer
---@return string
function rule.address(region, depth)
    return tostring(region) .. ':' .. tostring(depth)
end

---@param region integer
---@param depth integer
---@param data HeldGroundData
---@return string
function rule.kv_key(region, depth, data)
    return data.kv_prefix .. '.' .. tostring(region) .. '.' .. tostring(depth)
end

---@param data HeldGroundData
---@return boolean
local function valid_config_tables(data)
    return type(data.cp_order) == 'table'
        and type(data.control_points) == 'table'
        and type(data.code_to_cp) == 'table'
        and type(data.hq_objects) == 'table'
        and type(data.home_regions) == 'table'
        and type(data.sides) == 'table'
        and type(data.tank_needles) == 'table'
        and type(data.tank_exclude_needles) == 'table'
end

---@param data HeldGroundData
---@return boolean
local function valid_config(data)
    if type(data) ~= 'table' or data.version ~= 1 then
        return false
    end
    return is_int(data.forward_cap_per_flag, 1, 20)
        and is_int(data.max_forward_tanks, 0, 10)
        and is_int(data.spawn_lock_seconds, 1, 3600)
        and is_int(data.cp_score_value, 0, 10000)
        and is_int(data.max_fields, 1, 256)
        and type(data.kv_prefix) == 'string'
        and #data.kv_prefix > 0
        and valid_config_tables(data)
end

---@param name any
---@return string?
local function norm_instance(name)
    if type(name) ~= 'string' or #name == 0 or #name > 96 then
        return nil
    end
    if not name:match('^[%w_]+$') then
        return nil
    end
    return name:upper()
end

---@param flags any
---@param data HeldGroundData
---@return boolean, integer
local function valid_flags(flags, data)
    if type(flags) ~= 'table' then
        return false, 0
    end
    local count = 0
    for cp_name, side in pairs(flags) do
        local meta = data.control_points[cp_name]
        if not meta or not data.sides[side] or side == meta.default_side then
            return false, 0
        end
        count = count + 1
    end
    return true, count
end

---@param hq_owners table<string, string>
---@param data HeldGroundData
---@return boolean
local function hq_intact(hq_owners, data)
    if type(hq_owners) ~= 'table' then
        return false
    end
    for hq_name, default_side in pairs(data.hq_objects) do
        if hq_owners[hq_name] ~= default_side then
            return false
        end
    end
    return true
end

---@param cp_owners table<string, string>
---@param data HeldGroundData
---@return table<string, 'F1'|'F2'>, integer
local function collect_carried(cp_owners, data)
    local carried, count = {}, 0
    if type(cp_owners) ~= 'table' then
        return carried, 0
    end
    for _, cp_name in ipairs(data.cp_order) do
        local meta = data.control_points[cp_name]
        local owner = cp_owners[cp_name]
        if meta and data.sides[owner] and owner ~= meta.default_side then
            carried[cp_name] = owner
            count = count + 1
        end
    end
    return carried, count
end

-- Determine whether a battle ended before either HQ fell and which non-HQ CPs carry over.
-- Symmetric: captures by F1 (Allies) and F2 (Germans) both qualify; HQ trenches never carry over.
---@param snapshot HeldGroundSnapshot
---@param data HeldGroundData
---@return HeldGroundEval
function rule.evaluate_end(snapshot, data)
    assert(valid_config(data), 'invalid held_ground config')
    if type(snapshot) ~= 'table' or not norm_instance(snapshot.instance) then
        return { eligible = false, hq_fell = true, count = 0, carried = {}, reason = 'invalid_snapshot' }
    end
    if not is_int(snapshot.region, 1, 999) or not is_int(snapshot.depth, 1, 32) then
        return { eligible = false, hq_fell = true, count = 0, carried = {}, reason = 'invalid_field' }
    end
    if not is_int(snapshot.previous, 0, MAX_INT) then
        return { eligible = false, hq_fell = true, count = 0, carried = {}, reason = 'invalid_previous' }
    end
    if snapshot.surrender == true then
        return { eligible = false, hq_fell = true, count = 0, carried = {}, reason = 'surrender' }
    end
    if snapshot.swept == true then
        return { eligible = false, hq_fell = true, count = 0, carried = {}, reason = 'swept' }
    end
    if type(snapshot.hq_owners) ~= 'table' or type(snapshot.cp_owners) ~= 'table' then
        return { eligible = false, hq_fell = true, count = 0, carried = {}, reason = 'invalid_snapshot' }
    end
    if not hq_intact(snapshot.hq_owners, data) then
        return { eligible = false, hq_fell = true, count = 0, carried = {}, reason = 'hq_fell' }
    end
    local carried, count = collect_carried(snapshot.cp_owners, data)
    return {
        eligible = count > 0,
        hq_fell = false,
        count = count,
        carried = carried,
        reason = count > 0 and 'carried' or 'none',
    }
end

---@param raw any
---@return 'F1'|'F2'?
local function norm_holder(raw)
    if raw == 'F1' or raw == 'Faction1' or raw == 'Faction1_Strategic' then
        return 'F1'
    end
    if raw == 'F2' or raw == 'Faction2' or raw == 'Faction2_Strategic' then
        return 'F2'
    end
    return nil
end

---@param rec any
---@param expected_key string
---@param max_serial integer
---@param data HeldGroundData
---@param util V2Util
---@return boolean
local function valid_record(rec, expected_key, max_serial, data, util)
    if type(rec) ~= 'table' then
        return false
    end
    local inst = norm_instance(rec.instance)
    if not inst or inst ~= rec.instance then
        return false
    end
    if
        not util.integer(rec.region, 1, 999)
        or not util.integer(rec.depth, 1, 32)
        or not util.integer(rec.previous, 0, MAX_INT)
        or not util.integer(rec.serial, 1, max_serial)
    then
        return false
    end
    if rec.holder ~= nil and rec.holder ~= 'F1' and rec.holder ~= 'F2' then
        return false
    end
    if rule.address(rec.region, rec.depth) ~= expected_key then
        return false
    end
    local ok, count = valid_flags(rec.flags, data)
    return ok and count > 0
end

---@param state HeldGroundBookState
---@param data HeldGroundData
---@param round integer
---@param util V2Util
---@return boolean
function rule.valid(state, data, round, util)
    if type(state) ~= 'table' or not valid_config(data) or not util.integer(round, 0, 10000) then
        return false
    end
    if state.version == nil and state.serial == nil and state.fields == nil then
        return next(state) == nil
    end
    if state.version ~= 1 or not util.integer(state.serial, 0, MAX_INT) or type(state.fields) ~= 'table' then
        return false
    end
    local count = 0
    for key, rec in pairs(state.fields) do
        count = count + 1
        if count > data.max_fields or type(key) ~= 'string' then
            return false
        end
        if not valid_record(rec, key, state.serial, data, util) then
            return false
        end
    end
    return true
end

local VALID_CLEAR_REASONS = {
    hq_fell = true,
    surrender = true,
    swept = true,
    none = true,
}

---@param state HeldGroundBookState?
---@return HeldGroundBookState
local function clone_book(state)
    local current = {
        version = 1,
        serial = type(state) == 'table' and state.serial or 0,
        fields = {},
    }
    if type(state) ~= 'table' or type(state.fields) ~= 'table' then
        return current
    end
    for k, rec in pairs(state.fields) do
        local flags = {}
        for cp, owner in pairs(rec.flags) do
            flags[cp] = owner
        end
        current.fields[k] = {
            region = rec.region,
            depth = rec.depth,
            instance = rec.instance,
            previous = rec.previous,
            serial = rec.serial,
            holder = norm_holder(rec.holder),
            flags = flags,
        }
    end
    return current
end

-- The strategic ledger lives outside Core. A full front (105 fields, six
-- captures each) exceeds a single 2048-node copy. Keep that guard for each
-- independent record; never copy unrecognised save data into the new book.
---@param state HeldGroundBookState
---@param util V2Util
---@return HeldGroundBookState
local function checked_book(state, util)
    local out = util.copy({ version = state.version, serial = state.serial, fields = {} })
    local count = 0
    for key, record in pairs(state.fields) do
        count = count + 1
        assert(count <= 256 and type(key) == 'string', 'invalid held-ground book')
        out.fields[util.copy(key)] = util.copy(record)
    end
    return out
end

---@param state HeldGroundBookState
---@param data HeldGroundData
---@param util V2Util
---@return HeldGroundBookState
function rule.restore_book(state, data, util)
    assert(rule.valid(state, data, 0, util), 'invalid saved held ground')
    return checked_book(clone_book(state), util)
end

---@param fields table<string, HeldGroundFieldRecord>
---@param limit integer
local function evict_oldest_if_full(fields, limit)
    local count, oldest_key, oldest_serial = 0, nil, nil
    for k, rec in pairs(fields) do
        count = count + 1
        if
            oldest_serial == nil
            or rec.serial < oldest_serial
            or (rec.serial == oldest_serial and k < oldest_key)
        then
            oldest_key, oldest_serial = k, rec.serial
        end
    end
    if count >= limit and oldest_key ~= nil then
        fields[oldest_key] = nil
    end
end

---@param fields table<string, HeldGroundFieldRecord>
---@param region any
---@param depth any
local function clear_fields_in(fields, region, depth)
    if not is_int(region, 1, 999) then
        return
    end
    if depth ~= nil then
        if is_int(depth, 1, 32) then
            fields[
                rule.address(region --[[@as integer]], depth --[[@as integer]])
            ] =
                nil
        end
        return
    end
    for k, rec in pairs(fields) do
        if rec.region == region then
            fields[k] = nil
        end
    end
end

---@param fields table<string, HeldGroundFieldRecord>
---@param region any
---@param keep_depth any
local function clear_other_depths_in(fields, region, keep_depth)
    if not is_int(region, 1, 999) or not is_int(keep_depth, 1, 32) then
        return
    end
    for k, rec in pairs(fields) do
        if rec.region == region and rec.depth ~= keep_depth then
            fields[k] = nil
        end
    end
end

---@param current HeldGroundBookState
---@param snapshot HeldGroundSnapshot
---@param data HeldGroundData
---@return HeldGroundEval
local function record_in_book(current, snapshot, data)
    local eval = rule.evaluate_end(snapshot, data)
    if not eval.eligible then
        if VALID_CLEAR_REASONS[eval.reason] then
            clear_fields_in(current.fields, snapshot.region, nil)
        end
        return eval
    end
    local inst = norm_instance(snapshot.instance)
    if not inst or current.serial >= MAX_INT then
        return eval
    end
    clear_other_depths_in(current.fields, snapshot.region, snapshot.depth)
    local key = rule.address(snapshot.region, snapshot.depth)
    if current.fields[key] == nil then
        evict_oldest_if_full(current.fields, data.max_fields)
    end
    current.serial = current.serial + 1
    current.fields[key] = {
        region = snapshot.region,
        depth = snapshot.depth,
        instance = inst,
        previous = snapshot.previous,
        serial = current.serial,
        holder = norm_holder(snapshot.holder),
        flags = eval.carried,
    }
    return eval
end

-- Apply a tactical closing snapshot to a plain strategic book state (pure, returns new state).
---@param state HeldGroundBookState?
---@param snapshot HeldGroundSnapshot
---@param data HeldGroundData
---@param util V2Util
---@return HeldGroundBookState, HeldGroundEval
function rule.apply_snapshot(state, snapshot, data, util)
    local next_state = clone_book(state)
    local eval = record_in_book(next_state, snapshot, data)
    return checked_book(next_state, util), eval
end

---@param state HeldGroundBookState?
---@param region integer
---@param depth integer?
---@param util V2Util
---@return HeldGroundBookState
function rule.clear_field(state, region, depth, util)
    local next_state = clone_book(state)
    clear_fields_in(next_state.fields, region, depth)
    return checked_book(next_state, util)
end

-- Permanently drop carried flags on other depths of a region once the front moves to active_depth
-- (stars changed), so returning to an older depth later cannot revive stale flags.
---@param state HeldGroundBookState?
---@param region integer
---@param active_depth integer
---@param util V2Util
---@return HeldGroundBookState
function rule.clear_region_other_depths(state, region, active_depth, util)
    local next_state = clone_book(state)
    clear_other_depths_in(next_state.fields, region, active_depth)
    return checked_book(next_state, util)
end

-- Reconcile persisted held-ground records against live strategic region state (depth & holder).
-- Permanently drops any entry whose region changed depth (auto-resolve win/loss or quiet star
-- change), changed holder, or failed to read (fail towards dropping one flag, never disabling
-- Held Ground). An auto-resolve tie or quiet month leaving depth and holder unchanged keeps it.
---@param state HeldGroundBookState?
---@param probe fun(region:integer):{region:integer,depth?:integer,holder?:string}?
---@param util V2Util
---@return HeldGroundBookState, {region:integer,depth:integer,reason:string}[]
function rule.reconcile_regions(state, probe, util)
    local next_state = clone_book(state)
    local keys = {}
    for k in pairs(next_state.fields) do
        keys[#keys + 1] = k
    end
    table.sort(keys)
    local dropped = {}
    for _, k in ipairs(keys) do
        local rec = next_state.fields[k]
        local ok, cur = pcall(probe, rec.region)
        local cur_holder = ok and type(cur) == 'table' and norm_holder(cur.holder) or nil
        local why = nil
        if
            not ok
            or type(cur) ~= 'table'
            or cur.region ~= rec.region
            or not is_int(cur.depth, 1, 32)
            or not cur_holder
        then
            why = 'probe_error'
        elseif cur.depth ~= rec.depth then
            why = 'depth_changed'
        elseif rec.holder ~= nil and cur_holder ~= rec.holder then
            why = 'holder_changed'
        end
        if why then
            next_state.fields[k] = nil
            dropped[#dropped + 1] = { region = rec.region, depth = rec.depth, reason = why }
        end
    end
    return checked_book(next_state, util), dropped
end

-- V2 Core reducer entry point (usable directly via V2/Core.dispatch).
---@param state HeldGroundBookState
---@param event HeldGroundEvent
---@param data HeldGroundData
---@return HeldGroundBookState, V2RegionIntent[]
function rule.step(state, event, data)
    local current = clone_book(state)
    if event.kind == 'hg_record' and type(event.snapshot) == 'table' then
        record_in_book(current, event.snapshot, data)
    elseif event.kind == 'hg_clear' then
        clear_fields_in(current.fields, tonumber(event.region), event.depth)
    end
    return current, {}
end

---@param flags table<string, 'F1'|'F2'>
---@param data HeldGroundData
---@return string
local function encode_flags(flags, data)
    local parts = {}
    for _, cp_name in ipairs(data.cp_order) do
        local owner = flags[cp_name]
        if owner then
            local meta = data.control_points[cp_name]
            assert(meta and data.sides[owner] and owner ~= meta.default_side, 'invalid flag owner')
            parts[#parts + 1] = meta.code .. '=' .. owner
        end
    end
    if #parts == 0 then
        return '-'
    end
    return table.concat(parts, ',')
end

---@param raw string
---@param data HeldGroundData
---@return table<string, 'F1'|'F2'>?, integer
local function decode_flags(raw, data)
    local flags, count = {}, 0
    if raw == '-' then
        return flags, 0
    end
    for item in (raw .. ','):gmatch('([^,]*),') do
        local code, side = item:match('^(%u%d)=(F[12])$')
        local cp_name = code and data.code_to_cp[code] or nil
        if not cp_name or not side or flags[cp_name] ~= nil then
            return nil, 0
        end
        local meta = data.control_points[cp_name]
        if side == meta.default_side then
            return nil, 0
        end
        flags[cp_name] = side
        count = count + 1
    end
    if count == 0 then
        return nil, 0
    end
    return flags, count
end

---@class HeldGroundPacketPayload
---@field region integer
---@field depth integer
---@field instance string
---@field previous integer
---@field holder? 'F1'|'F2'|string
---@field hq_fell boolean
---@field flags table<string, 'F1'|'F2'>
---@field reloaded? boolean

-- Encode a ticket-bound KV packet for tactical->strategic (df.hg.end) or strategic->tactical (df.hg.b*).
-- Format: HG1:<ticket>:<region>:<depth>:<instance>:<previous>:<hq_fell 0|1>:<flags|- >[:<F1|F2>][:R]:<checksum>
---@param ticket string
---@param payload HeldGroundPacketPayload
---@param data HeldGroundData
---@return string
function rule.encode_packet(ticket, payload, data)
    assert(valid_config(data), 'invalid held_ground config')
    assert(
        type(ticket) == 'string' and #ticket > 0 and #ticket <= 32 and not ticket:find('[:%c]'),
        'invalid ticket'
    )
    local inst = assert(norm_instance(payload.instance), 'invalid instance')
    assert(is_int(payload.region, 1, 999) and is_int(payload.depth, 1, 32), 'invalid field')
    assert(is_int(payload.previous, 0, MAX_INT), 'invalid previous')
    local flag_str = payload.hq_fell == true and '-' or encode_flags(payload.flags or {}, data)
    local holder = norm_holder(payload.holder)
    local parts = {
        'HG1',
        ticket,
        tostring(payload.region),
        tostring(payload.depth),
        inst,
        tostring(payload.previous),
        payload.hq_fell == true and '1' or '0',
        flag_str,
    }
    if holder then
        parts[#parts + 1] = holder
    end
    if payload.reloaded == true then
        parts[#parts + 1] = 'R'
    end
    local body = table.concat(parts, ':')
    return body .. ':' .. tostring(rule.checksum(body))
end

---@param inst string
---@param region any
---@param depth any
---@param previous any
---@return boolean
local function valid_packet_field(inst, region, depth, previous)
    local norm = norm_instance(inst)
    return norm ~= nil
        and norm == inst
        and is_int(region, 1, 999)
        and is_int(depth, 1, 32)
        and is_int(previous, 0, MAX_INT)
end

-- Decode and authenticate a ticket-bound KV packet. Fails closed (nil, reason) on any mismatch.
---@param text any
---@param expected_ticket string
---@param data HeldGroundData
---@return table?, string?
function rule.decode_packet(text, expected_ticket, data)
    if not valid_config(data) or type(text) ~= 'string' or #text > 256 then
        return nil, 'invalid_packet'
    end
    local body, sum_str = text:match('^(.*):(%d+)$')
    if not body or tostring(rule.checksum(body)) ~= sum_str then
        return nil, 'bad_checksum'
    end
    local reloaded = false
    if body:sub(-2) == ':R' then
        reloaded = true
        body = body:sub(1, -3)
    end
    local ver, ticket, r_s, d_s, inst, prev_s, hq_s, flag_s, holder_s =
        body:match('^(HG1):([^:]+):(%d+):(%d+):([%w_]+):(%d+):([01]):([^:]+):(F[12])$')
    if not ver then
        ver, ticket, r_s, d_s, inst, prev_s, hq_s, flag_s =
            body:match('^(HG1):([^:]+):(%d+):(%d+):([%w_]+):(%d+):([01]):([^:]+)$')
    end
    if not ver or ticket ~= expected_ticket then
        return nil, 'ticket_mismatch'
    end
    local region, depth, previous = tonumber(r_s), tonumber(d_s), tonumber(prev_s)
    if not valid_packet_field(inst, region, depth, previous) then
        return nil, 'bad_field'
    end
    local hq_fell = (hq_s == '1')
    local flags, count = decode_flags(flag_s, data)
    if not flags or (hq_fell and count > 0) then
        return nil, 'bad_flags'
    end
    return {
        ticket = ticket,
        region = region,
        depth = depth,
        instance = inst,
        previous = previous,
        holder = holder_s,
        hq_fell = hq_fell,
        flags = flags,
        count = count,
        reloaded = reloaded,
    },
        nil
end

---@class HeldGroundMatchResult
---@field matched boolean
---@field carried table<string, 'F1'|'F2'>
---@field count integer
---@field reason string
---@field previous? integer
---@field saved_previous? integer

---@class HeldGroundBattleField
---@field region integer
---@field depth integer
---@field instance string
---@field previous integer
---@field holder? string
---@field defender? string

---@param record HeldGroundFieldRecord
---@param field HeldGroundBattleField
---@return boolean
local function holder_mismatched(record, field)
    local rec_holder = norm_holder(record.holder)
    local fld_holder = norm_holder(field.holder or field.defender)
    return rec_holder ~= nil and fld_holder ~= nil and rec_holder ~= fld_holder
end

---@param record HeldGroundFieldRecord
---@param field HeldGroundBattleField
---@return string?
local function check_battle_identity(record, field)
    local f_inst = norm_instance(field.instance)
    local r_inst = norm_instance(record.instance)
    if not f_inst or not r_inst then
        return 'bad_instance'
    end
    if record.region ~= field.region or record.depth ~= field.depth or r_inst ~= f_inst then
        return 'field_mismatch'
    end
    if not is_int(record.previous, 0, MAX_INT) or not is_int(field.previous, 0, MAX_INT) then
        return 'bad_previous'
    end
    if holder_mismatched(record, field) then
        return 'holder_mismatch'
    end
    return nil
end

-- Check whether a saved/published field record applies to the entering battle.
-- Requires exact (region, depth, instance) match and valid integer battle counts.
-- Per OWNER-DECISIONS (24 Dec 13:35), never refuse a validated closing record because native
-- border battle_count differs (e.g. differing attack origin or swapped attacker/defender roles);
-- return both counts so callers log them while keeping field/ticket/HQ/custody checks intact.
---@param record HeldGroundFieldRecord?
---@param field HeldGroundBattleField
---@param data HeldGroundData
---@return HeldGroundMatchResult
function rule.match_for_battle(record, field, data)
    assert(valid_config(data), 'invalid held_ground config')
    if type(record) ~= 'table' or type(field) ~= 'table' then
        return { matched = false, carried = {}, count = 0, reason = 'missing' }
    end
    local err = check_battle_identity(record, field)
    if err then
        return { matched = false, carried = {}, count = 0, reason = err }
    end
    local ok, count = valid_flags(record.flags, data)
    if not ok or count == 0 then
        return { matched = false, carried = {}, count = 0, reason = 'empty_flags' }
    end
    local out = {}
    for cp_name, side in pairs(record.flags) do
        out[cp_name] = side
    end
    return {
        matched = true,
        carried = out,
        count = count,
        reason = 'matched',
        previous = field.previous,
        saved_previous = record.previous,
    }
end

-- Signed-32-bit-safe bit test for Get_Terrain_Region_Bits_At_Location (avoids BUG-028).
---@param mask any
---@param bit_index any
---@return boolean
function rule.has_region_bit(mask, bit_index)
    if type(mask) ~= 'number' or not is_int(bit_index, 0, 31) then
        return false
    end
    local u = mask < 0 and (mask + 4294967296) or mask
    return (math.floor(u / (2 ^ bit_index)) % 2) == 1
end

---@param bit_index any
---@return integer?
function rule.region_bit_mask(bit_index)
    if not is_int(bit_index, 0, 31) then
        return nil
    end
    return 2 ^ bit_index
end

---@param mask any
---@param name_of fun(index:integer):string?
---@return table<string, boolean>
function rule.decode_regions(mask, name_of)
    local out = {}
    if type(mask) ~= 'number' or type(name_of) ~= 'function' then
        return out
    end
    for i = 0, 31 do
        if rule.has_region_bit(mask, i) then
            local name = name_of(i)
            if type(name) == 'string' and #name > 0 then
                out[name] = true
            end
        end
    end
    return out
end

---@param region_names table<string, boolean>?
---@param data HeldGroundData
---@param side string?
---@return boolean
local function in_home_region(region_names, data, side)
    if type(region_names) ~= 'table' then
        return false
    end
    for home_name, home_side in pairs(data.home_regions) do
        if region_names[home_name] == true and (side == nil or home_side == side) then
            return true
        end
    end
    return false
end

---@param type_name any
---@param data HeldGroundData
---@return boolean
function rule.is_tank_type(type_name, data)
    if type(type_name) ~= 'string' or #type_name == 0 then
        return false
    end
    local upper = type_name:upper()
    for _, exclude in ipairs(data.tank_exclude_needles) do
        if upper:find(exclude, 1, true) then
            return false
        end
    end
    for _, needle in ipairs(data.tank_needles) do
        if upper:find(needle, 1, true) then
            return true
        end
    end
    return false
end

---@param x number
---@param y number
---@param r2 number
---@param cp_positions table<string, {x:number,y:number}>
---@param carried table<string, 'F1'|'F2'>
---@param data HeldGroundData
---@return string?, ('F1'|'F2')?
local function matching_cp_radius(x, y, r2, cp_positions, carried, data)
    for _, cp_name in ipairs(data.cp_order) do
        local owner = carried[cp_name]
        local pos = owner and cp_positions[cp_name] or nil
        if owner and type(pos) == 'table' and type(pos.x) == 'number' and type(pos.y) == 'number' then
            local dx, dy = x - pos.x, y - pos.y
            if dx * dx + dy * dy <= r2 then
                return cp_name, owner
            end
        end
    end
    return nil, nil
end

---@param region_names table<string, boolean>?
---@param carried table<string, 'F1'|'F2'>
---@param data HeldGroundData
---@return string?, ('F1'|'F2')?
local function matching_cp_region(region_names, carried, data)
    if type(region_names) ~= 'table' then
        return nil, nil
    end
    for _, cp_name in ipairs(data.cp_order) do
        local owner = carried[cp_name]
        local meta = owner and data.control_points[cp_name] or nil
        if owner and meta and region_names[meta.region] == true then
            return cp_name, owner
        end
    end
    return nil, nil
end

local function match_held_area(x, y, region_names, cp_positions, carried, data)
    if type(carried) ~= 'table' then
        return nil, nil
    end
    local cp_name, owner = matching_cp_region(region_names, carried, data)
    if cp_name then
        return cp_name, owner
    end
    local r = type(data.area_radius) == 'number' and data.area_radius or 0
    if type(x) ~= 'number' or type(y) ~= 'number' or r <= 0 or type(cp_positions) ~= 'table' then
        return nil, nil
    end
    return matching_cp_radius(x, y, r * r, cp_positions, carried, data)
end

---@param x number?
---@param y number?
---@param region_names table<string, boolean>?
---@param cp_positions table<string, {x:number,y:number}>?
---@param carried table<string, 'F1'|'F2'>
---@param data HeldGroundData
---@param exempt_side string?
---@return string?, ('F1'|'F2')?
function rule.in_held_area(x, y, region_names, cp_positions, carried, data, exempt_side)
    if in_home_region(region_names, data, exempt_side) then
        return nil, nil
    end
    return match_held_area(x, y, region_names, cp_positions, carried, data)
end

-- Work-veto predicate: exact union of carried painted sectors (Home never added as a sector)
-- and 2,200 u circles (matching the native Step 4 server work veto while keeping HQ/Home unit
-- deployment separate in rule.in_held_area).
---@param x number?
---@param y number?
---@param region_names table<string, boolean>?
---@param cp_positions table<string, {x:number,y:number}>?
---@param carried table<string, 'F1'|'F2'>
---@param data HeldGroundData
---@return string?, ('F1'|'F2')?
function rule.in_work_veto_area(x, y, region_names, cp_positions, carried, data)
    return match_held_area(x, y, region_names, cp_positions, carried, data)
end

-- Read-only permission query for paid turns and work edits: false inside any active work-veto area.
---@param x number?
---@param y number?
---@param region_names table<string, boolean>?
---@param cp_positions table<string, {x:number,y:number}>?
---@param carried table<string, 'F1'|'F2'>
---@param data HeldGroundData
---@return boolean, string?
function rule.can_edit_work(x, y, region_names, cp_positions, carried, data)
    local cp_name = rule.in_work_veto_area(x, y, region_names, cp_positions, carried, data)
    if cp_name then
        return false, cp_name
    end
    return true, nil
end

-- Allowlist check: only known buildable tactical field works may ever be removed as illegal
-- new Pre-Battle works. Unknown Buildings, HQs, CPs, markers, forts, and props always return false.
---@param type_name any
---@param data HeldGroundData
---@return boolean
function rule.is_removable_work_type(type_name, data)
    if type(type_name) ~= 'string' or #type_name == 0 then
        return false
    end
    local upper = type_name:upper()
    if data.hq_objects[upper] then
        return false
    end
    if
        upper:find('COMMAND_TRENCH', 1, true)
        or upper:find('COMMAND_TRNCH', 1, true)
        or upper:find('_HQ_', 1, true)
    then
        return false
    end
    for _, prefix in ipairs(data.exempt_work_prefixes or {}) do
        if upper:sub(1, #prefix) == prefix then
            return false
        end
    end
    for _, prefix in ipairs(data.removable_work_prefixes or {}) do
        if upper:sub(1, #prefix) == prefix then
            return true
        end
    end
    return false
end

---@param type_name any
---@param data HeldGroundData
---@return boolean
function rule.is_protected_work_type(type_name, data)
    return not rule.is_removable_work_type(type_name, data)
end

---@param a HeldGroundCompany
---@param b HeldGroundCompany
---@return boolean
local function by_order(a, b)
    local sa, sb = a.order_seq or 0, b.order_seq or 0
    if sa ~= sb then
        return sa < sb
    end
    return tostring(a.id) < tostring(b.id)
end

---@param comp HeldGroundCompany
---@param data HeldGroundData
---@return boolean
local function comp_is_tank(comp, data)
    return comp.is_tank == true or (comp.is_tank == nil and rule.is_tank_type(comp.unit_type, data))
end

---@param cp_name string
---@param b table
---@param cap integer
---@param max_tanks integer
---@param data HeldGroundData
---@param relocate HeldGroundRelocation[]
---@return HeldGroundFlagCap
local function plan_flag_bucket(cp_name, b, cap, max_tanks, data, relocate)
    table.sort(b.enemies, by_order)
    table.sort(b.tanks, by_order)
    table.sort(b.inf, by_order)
    local kept = math.min(#b.inf, cap)
    for _, c in ipairs(b.enemies) do
        local tank = comp_is_tank(c, data)
        relocate[#relocate + 1] = {
            id = c.id,
            cp_name = cp_name,
            side = c.side,
            unit_type = c.unit_type or (tank and 'TANK' or 'INFANTRY'),
            is_tank = tank,
            reason = 'enemy_area',
            kept = 0,
            cap = 0,
        }
    end
    for i = max_tanks + 1, #b.tanks do
        local c = b.tanks[i]
        relocate[#relocate + 1] = {
            id = c.id,
            cp_name = cp_name,
            side = b.side,
            unit_type = c.unit_type or 'TANK',
            is_tank = true,
            reason = 'tank',
            kept = kept,
            cap = cap,
        }
    end
    for i = cap + 1, #b.inf do
        local c = b.inf[i]
        relocate[#relocate + 1] = {
            id = c.id,
            cp_name = cp_name,
            side = b.side,
            unit_type = c.unit_type or 'INFANTRY',
            is_tank = false,
            reason = 'cap',
            kept = kept,
            cap = cap,
        }
    end
    return {
        side = b.side,
        kept = kept,
        cap = cap,
        remaining = math.max(0, cap - kept),
        text = tostring(kept) .. '/' .. tostring(cap),
    }
end

-- Limit 1 + Rule (1): Enforce at most forward_cap_per_flag (4) owner infantry per carried flag,
-- 0 owner tanks, and 0 non-owner units inside R=2200u union Capturable_Region_*_0N.
-- Symmetric for BOTH F1 and F2 (human and AI alike). Strictly exempts *_Home regions.
---@param companies HeldGroundCompany[]
---@param carried table<string, 'F1'|'F2'>
---@param data HeldGroundData
---@param cp_positions table<string, {x:number,y:number}>?
---@return {relocate:HeldGroundRelocation[], by_flag:table<string, HeldGroundFlagCap>}
function rule.plan_forward_relocations(companies, carried, data, cp_positions)
    assert(valid_config(data), 'invalid held_ground config')
    local cap = data.forward_cap_per_flag
    local max_tanks = data.max_forward_tanks
    local buckets = {}
    for _, cp_name in ipairs(data.cp_order) do
        if carried[cp_name] then
            buckets[cp_name] = { inf = {}, tanks = {}, enemies = {}, side = carried[cp_name] }
        end
    end
    for _, comp in ipairs(companies or {}) do
        local cp_name, owner =
            rule.in_held_area(comp.x, comp.y, comp.regions, cp_positions, carried, data, comp.side)
        local b = cp_name and buckets[cp_name] or nil
        if b then
            if comp.side ~= owner then
                b.enemies[#b.enemies + 1] = comp
            elseif comp_is_tank(comp, data) then
                b.tanks[#b.tanks + 1] = comp
            else
                b.inf[#b.inf + 1] = comp
            end
        end
    end
    local relocate, by_flag = {}, {}
    for _, cp_name in ipairs(data.cp_order) do
        local b = buckets[cp_name]
        if b then
            by_flag[cp_name] = plan_flag_bucket(cp_name, b, cap, max_tanks, data, relocate)
        end
    end
    return { relocate = relocate, by_flag = by_flag }
end

-- Limit 2: Initialize plain-data forward spawn lockout state (180 s default, zero CObjectRefs).
---@param carried table<string, 'F1'|'F2'>
---@param data HeldGroundData
---@return HeldGroundLockState
function rule.init_lockout(carried, data)
    assert(valid_config(data), 'invalid held_ground config')
    local slots, count = {}, 0
    for _, cp_name in ipairs(data.cp_order) do
        local owner = carried[cp_name]
        if owner and data.sides[owner] then
            slots[cp_name] = { owner = owner, locked = true, magnets = 0 }
            count = count + 1
        end
    end
    local dur = data.spawn_lock_seconds
    return {
        duration_s = dur,
        remaining_s = count > 0 and dur or 0,
        elapsed_s = 0,
        unlocked_all = count == 0,
        slots = slots,
    }
end

-- Check whether a reinforcement magnet lies inside a currently locked carried CP region.
-- Strictly exempts *_Home regions. Central 0-magnet CPs (e.g. 02 on 3-flag maps) never error.
---@param region_names table<string, boolean>?
---@param lock_state HeldGroundLockState
---@param data HeldGroundData
---@return boolean, string?
function rule.is_magnet_locked(region_names, lock_state, data)
    if type(region_names) ~= 'table' or type(lock_state) ~= 'table' or in_home_region(region_names, data) then
        return false, nil
    end
    for _, cp_name in ipairs(data.cp_order) do
        local slot = lock_state.slots[cp_name]
        if slot and slot.locked then
            local meta = data.control_points[cp_name]
            if meta and region_names[meta.region] == true then
                return true, cp_name
            end
        end
    end
    return false, nil
end

---@param lock_state HeldGroundLockState
---@param data HeldGroundData
---@return boolean
local function any_locked(lock_state, data)
    for _, cp_name in ipairs(data.cp_order) do
        local slot = lock_state.slots[cp_name]
        if slot and slot.locked then
            return true
        end
    end
    return false
end

-- Advance battle lockout timer by dt seconds and/or unlock a recaptured carried CP immediately.
---@param lock_state HeldGroundLockState
---@param dt number?
---@param recaptured_cp_name string?
---@param data HeldGroundData
---@return HeldGroundUnlockEvent[], boolean
function rule.step_lockout(lock_state, dt, recaptured_cp_name, data)
    local events = {}
    local was_all = lock_state.unlocked_all == true
    if type(dt) == 'number' and dt > 0 and dt < math.huge and not was_all then
        lock_state.elapsed_s = lock_state.elapsed_s + dt
        lock_state.remaining_s = math.max(0, lock_state.duration_s - lock_state.elapsed_s)
    end
    local elapsed_int = math.floor(lock_state.elapsed_s + 0.0001)
    if recaptured_cp_name then
        local slot = lock_state.slots[recaptured_cp_name]
        if slot and slot.locked then
            slot.locked = false
            events[#events + 1] = {
                cp_name = recaptured_cp_name,
                owner = slot.owner,
                reason = 'recapture',
                elapsed = elapsed_int,
            }
        end
    end
    if not was_all and lock_state.remaining_s <= 0 then
        for _, cp_name in ipairs(data.cp_order) do
            local slot = lock_state.slots[cp_name]
            if slot and slot.locked then
                slot.locked = false
                events[#events + 1] = {
                    cp_name = cp_name,
                    owner = slot.owner,
                    reason = 'timer',
                    elapsed = elapsed_int,
                }
            end
        end
    end
    if not any_locked(lock_state, data) then
        lock_state.unlocked_all = true
        lock_state.remaining_s = 0
    end
    return events, (not was_all and lock_state.unlocked_all == true)
end

-- Reconcile MapData SideA/SideB CPoints counts and obj.lost after Pre-Battle CP restore.
---@param slots {name:string,default_team:integer,live_team:integer}[]
---@param side_a_team integer
---@param side_b_team integer
---@return {side_a_owned:integer,side_b_owned:integer,lost_by_name:table<string,boolean>}
function rule.reconcile_cp_counts(slots, side_a_team, side_b_team)
    local a_owned, b_owned = 0, 0
    local lost_by_name = {}
    for _, s in ipairs(slots or {}) do
        if s.live_team == side_a_team then
            a_owned = a_owned + 1
        elseif s.live_team == side_b_team then
            b_owned = b_owned + 1
        end
        lost_by_name[s.name] = (s.live_team ~= s.default_team)
    end
    return {
        side_a_owned = a_owned,
        side_b_owned = b_owned,
        lost_by_name = lost_by_name,
    }
end

---@param lock_state HeldGroundLockState?
---@param cp_name string
---@return boolean
local function is_slot_locked(lock_state, cp_name)
    local slot = lock_state and lock_state.slots[cp_name] or nil
    return slot ~= nil and slot.locked == true
end

---@param by_flag table<string, HeldGroundFlagCap>?
---@param cp_name string
---@param data HeldGroundData
---@return integer
local function flag_cap_left(by_flag, cp_name, data)
    local info = by_flag and by_flag[cp_name] or nil
    return info and info.remaining or data.forward_cap_per_flag
end

local function cp_non_home_region(cp_name, data)
    local meta = data.control_points[cp_name]
    local reg = meta and meta.region or nil
    if type(reg) ~= 'string' or #reg == 0 then
        return nil, false
    end
    return reg, not data.home_regions[reg]
end

local function make_ai_zone(cp_name, owner, reg, cp_positions, data)
    local pos = type(cp_positions) == 'table' and cp_positions[cp_name] or nil
    if type(pos) ~= 'table' or type(pos.x) ~= 'number' or type(pos.y) ~= 'number' then
        return nil
    end
    return {
        cp = cp_name,
        owner = owner,
        region = reg,
        x = pos.x,
        y = pos.y,
        radius = data.area_radius,
    }
end

-- Plain-data AI context getter (zero CObjectRefs, nil when inactive).
---@param carried table<string, 'F1'|'F2'>?
---@param lock_state HeldGroundLockState?
---@param by_flag table<string, HeldGroundFlagCap>?
---@param ai_side 'F1'|'F2'
---@param data HeldGroundData
---@param cp_positions table<string, {x:number,y:number}>?
---@return HeldGroundAIContext?
function rule.ai_context(carried, lock_state, by_flag, ai_side, data, cp_positions)
    if type(carried) ~= 'table' or next(carried) == nil then
        return nil
    end
    local locked_cps, zones, blocked_regions, cap_left = {}, {}, {}, 0
    for _, cp_name in ipairs(data.cp_order) do
        local owner = carried[cp_name]
        if owner then
            if is_slot_locked(lock_state, cp_name) then
                locked_cps[cp_name] = true
            end
            if owner == ai_side then
                cap_left = cap_left + flag_cap_left(by_flag, cp_name, data)
            end
            local reg, is_blocked = cp_non_home_region(cp_name, data)
            if is_blocked and reg then
                blocked_regions[reg] = true
            end
            local zone = make_ai_zone(cp_name, owner, reg, cp_positions, data)
            if zone then
                zones[#zones + 1] = zone
            end
        end
    end
    return {
        active = true,
        locked_cps = locked_cps,
        forward_cap_left = cap_left,
        unlock_in_s = lock_state and lock_state.remaining_s or 0,
        zones = zones,
        blocked_regions = blocked_regions,
    }
end

---@param seconds number?
---@return string
function rule.format_mmss(seconds)
    local s = math.max(0, math.floor((seconds or 0) + 0.5))
    return string.format('%02d:%02d', math.floor(s / 60), s % 60)
end

-- Canonical held-ground diagnostic log formatters.
---@param region integer
---@param depth integer
---@param cp_name string
---@param owner string
---@param hq_fell boolean
---@return string
function rule.log_record(region, depth, cp_name, owner, hq_fell)
    return string.format(
        'HG record %d:%d cp=%s owner=%s hq_fell=%s',
        region,
        depth,
        cp_name,
        owner,
        hq_fell and 'true' or 'false'
    )
end

---@param region integer
---@param depth integer
---@param count integer
---@param ticket string
---@return string
function rule.log_store(region, depth, count, ticket)
    return string.format('HG store %d:%d count=%d ticket=%s', region, depth, count, ticket)
end

---@param region integer
---@param depth integer
---@param reason string
---@return string
function rule.log_drop(region, depth, reason)
    return string.format('HG drop %d:%d reason=%s', region, depth, reason)
end

---@param region integer
---@param depth integer
---@param reason string
---@return string
function rule.log_skip(region, depth, reason)
    return string.format('HG skip %d:%d reason=%s', region, depth, reason)
end

---@param region integer
---@param depth integer
---@param previous integer
---@param saved_previous integer
---@param count integer
---@return string
function rule.log_match(region, depth, previous, saved_previous, count)
    return string.format(
        'HG match %d:%d prev=%d saved_prev=%d count=%d',
        region,
        depth,
        previous,
        saved_previous,
        count
    )
end

---@param region integer
---@param depth integer
---@param cp_name string
---@param owner string
---@param score_zeroed boolean
---@return string
function rule.log_restore(region, depth, cp_name, owner, score_zeroed)
    return string.format(
        'HG restore %d:%d cp=%s owner=%s score_zeroed=%s',
        region,
        depth,
        cp_name,
        owner,
        score_zeroed and 'true' or 'false'
    )
end

local RELOCATE_ORDERS = {
    requested = true,
    no_target = true,
    rejected = true,
    errored = true,
}

---@param unit_id integer|string
---@param unit_type string
---@param reason 'cap'|'tank'|'enemy_area'
---@param kept integer
---@param cap integer
---@param status? 'requested'|'no_target'|'rejected'|'errored'
---@return string
function rule.log_cap_relocate(unit_id, unit_type, reason, kept, cap, status)
    local line = string.format(
        'HG cap relocate unit=%s type=%s reason=%s count=%d/%d',
        tostring(unit_id),
        unit_type,
        reason,
        kept,
        cap
    )
    if status ~= nil then
        assert(RELOCATE_ORDERS[status], 'invalid relocate order status')
        return line .. ' order=' .. status
    end
    return line
end

---@param work_id integer|string
---@param work_type string
---@param cp_name string
---@return string
function rule.log_nobuild_remove(work_id, work_type, cp_name)
    return string.format('HG nobuild remove id=%s type=%s cp=%s', tostring(work_id), work_type, cp_name)
end

-- Plain-English Pre-Battle HUD line (<= 38 chars) explaining carried-flag build and unit limits.
---@param carried table<string, 'F1'|'F2'>?
---@param data HeldGroundData
---@param full boolean?
---@return string?
function rule.notice_text(carried, data, full)
    if type(carried) ~= 'table' or next(carried) == nil then
        return nil
    end
    for _, cp_name in ipairs(data.cp_order) do
        if carried[cp_name] then
            if full then
                return 'Held: 4/4 infantry, no works or tanks'
            end
            return 'Held: no works, 4 infantry, no tanks'
        end
    end
    return nil
end

---@param text string
---@return string
function rule.log_notice(text)
    return 'HG notice shown text=' .. text
end

---@param cp_name string
---@param magnets integer
---@param dur integer
---@return string
function rule.log_spawn_lock(cp_name, magnets, dur)
    return string.format('HG spawn lock cp=%s magnets=%d dur=%d', cp_name, magnets, dur)
end

---@param cp_name string
---@param reason 'timer'|'recapture'
---@param elapsed integer
---@return string
function rule.log_spawn_unlock(cp_name, reason, elapsed)
    return string.format('HG spawn unlock cp=%s reason=%s elapsed=%d', cp_name, reason, elapsed)
end

---@param rem number?
---@return string
local function format_rem(rem)
    if type(rem) ~= 'number' then
        return 'na'
    end
    return tostring(math.floor(rem + 0.5))
end

---@param region integer
---@param depth integer
---@param cp_name string
---@param owner string
---@param elapsed number?
---@param rem number?
---@param frozen boolean
---@return string
function rule.log_capture(region, depth, cp_name, owner, elapsed, rem, frozen)
    return string.format(
        'HG capture %d:%d cp=%s owner=%s t=%d rem=%s frozen=%s',
        region,
        depth,
        cp_name,
        owner,
        math.floor((elapsed or 0) + 0.5),
        format_rem(rem),
        frozen and 'true' or 'false'
    )
end

---@param region integer
---@param depth integer
---@param reason string
---@param count integer
---@param elapsed number?
---@param rem number?
---@return string
function rule.log_freeze(region, depth, reason, count, elapsed, rem)
    return string.format(
        'HG freeze %d:%d reason=%s count=%d t=%d rem=%s',
        region,
        depth,
        reason,
        count,
        math.floor((elapsed or 0) + 0.5),
        format_rem(rem)
    )
end

---@param region integer
---@param depth integer
---@param reason string
---@param phase string
---@return string
function rule.log_freeze_skip(region, depth, reason, phase)
    return string.format('HG freeze skip %d:%d reason=%s phase=%s', region, depth, reason, phase)
end

---@param region integer
---@param depth integer
---@param frozen boolean
---@param fallback boolean
---@param count integer
---@return string
function rule.log_close(region, depth, frozen, fallback, count)
    return string.format(
        'HG close %d:%d frozen=%s fallback=%s count=%d',
        region,
        depth,
        frozen and 'true' or 'false',
        fallback and 'true' or 'false',
        count
    )
end

---@param count integer
---@return string
function rule.log_nobuild_state(count)
    return 'HG nobuild state count=' .. tostring(count)
end

---@param region integer
---@param depth integer
---@param count integer
---@param states integer
---@return string
function rule.log_reload_restore(region, depth, count, states)
    return string.format('HG reload restore %d:%d count=%d states=%d', region, depth, count, states)
end

---@param reason string
---@return string
function rule.log_reload_skip(reason)
    return 'HG reload skip reason=' .. tostring(reason)
end

local function is_finite_num(v)
    return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge
end

local function is_bounded_str(v, max_len)
    return type(v) == 'string' and #v > 0 and #v <= max_len
end

local SETUP_STATE_KEYS = {
    version = 'number',
    active = 'boolean',
    phase = 'string',
    region = 'number',
    depth = 'number',
    instance = 'string',
    side_a = 'string',
    side_b = 'string',
    cps = 'table',
    ticket = 'string',
    previous = 'number',
    holder = 'string',
    elapsed = 'number',
}

local SETUP_CP_KEYS = {
    cp = 'string',
    owner = 'string',
    x = 'number',
    y = 'number',
}

local function valid_schema_value(v, expected, max_len)
    if type(v) ~= expected then
        return false
    end
    if expected == 'string' then
        return is_bounded_str(v, max_len)
    end
    if expected == 'number' then
        return is_finite_num(v)
    end
    return true
end

local function valid_schema_table(tbl, schema, max_len)
    if type(tbl) ~= 'table' then
        return false
    end
    for k, v in pairs(tbl) do
        local expected = type(k) == 'string' and schema[k] or nil
        if not expected or not valid_schema_value(v, expected, max_len) then
            return false
        end
    end
    return true
end

local function pack_setup_cp(cp_name, owner, cp_positions, data, max_len)
    local meta = data.control_points[cp_name]
    if not meta or data.home_regions[meta.region] then
        return nil
    end
    local pos = type(cp_positions) == 'table' and cp_positions[cp_name] or nil
    if type(pos) ~= 'table' or not is_finite_num(pos.x) or not is_finite_num(pos.y) then
        return nil
    end
    if not is_bounded_str(cp_name, max_len) or not data.sides[owner] then
        return nil
    end
    return { cp = cp_name, owner = owner, x = pos.x, y = pos.y }
end

local function valid_setup_pack_instance(field, carried, sides, max_len)
    if type(field) ~= 'table' or type(carried) ~= 'table' or type(sides) ~= 'table' then
        return nil
    end
    local inst = type(field.instance) == 'string' and field.instance:upper() or nil
    if
        not is_int(field.region, 1, 999999)
        or not is_int(field.depth, 1, 999)
        or not is_bounded_str(inst, max_len)
        or not is_bounded_str(sides.side_a, max_len)
        or not is_bounded_str(sides.side_b, max_len)
    then
        return nil
    end
    return inst
end

local function attach_setup_meta(out, field, ticket, phase, opts)
    if phase == 'BATTLE' then
        local elapsed = type(opts) == 'table' and opts.elapsed or 0
        out.elapsed = (is_finite_num(elapsed) and elapsed >= 0) and math.min(86400, elapsed) or 0
    end
    if type(ticket) == 'string' and #ticket > 0 and #ticket <= 32 and not ticket:find('[:%c]') then
        out.ticket = ticket
    end
    if is_int(field.previous, 0, MAX_INT) then
        out.previous = field.previous
    end
    local holder = norm_holder(field.holder or field.defender)
    if holder then
        out.holder = holder
    end
end

-- Build a Save/Load-safe plain-data setup or battle snapshot (all keys/strings <= 128 B, zero handles).
---@param field table
---@param carried table<string, 'F1'|'F2'>
---@param cp_positions table<string, {x:number,y:number}>
---@param sides {side_a:string, side_b:string}
---@param data HeldGroundData
---@param ticket string?
---@param opts {phase?: 'PRE_BATTLE'|'BATTLE', elapsed?: number}?
---@return table?
function rule.pack_setup_state(field, carried, cp_positions, sides, data, ticket, opts)
    local max_len = data.setup_state_max_str or 128
    local inst = valid_setup_pack_instance(field, carried, sides, max_len)
    local phase = type(opts) == 'table' and opts.phase or 'PRE_BATTLE'
    if not inst or (phase ~= 'PRE_BATTLE' and phase ~= 'BATTLE') then
        return nil
    end
    local cps = {}
    for _, cp_name in ipairs(data.cp_order) do
        local owner = carried[cp_name]
        if owner then
            local row = pack_setup_cp(cp_name, owner, cp_positions, data, max_len)
            if not row then
                return nil
            end
            cps[#cps + 1] = row
        end
    end
    if phase == 'PRE_BATTLE' and #cps == 0 then
        return nil
    end
    local out = {
        version = 1,
        active = #cps > 0,
        phase = phase,
        region = field.region,
        depth = field.depth,
        instance = inst,
        side_a = sides.side_a,
        side_b = sides.side_b,
        cps = cps,
    }
    attach_setup_meta(out, field, ticket, phase, opts)
    return out
end

local function validate_setup_meta(saved)
    if
        saved.ticket ~= nil
        and (type(saved.ticket) ~= 'string' or #saved.ticket > 32 or saved.ticket:find('[:%c]') ~= nil)
    then
        return 'bad_state'
    end
    if saved.previous ~= nil and not is_int(saved.previous, 0, MAX_INT) then
        return 'bad_state'
    end
    if saved.holder ~= nil and saved.holder ~= 'F1' and saved.holder ~= 'F2' then
        return 'bad_state'
    end
    if
        saved.elapsed ~= nil
        and (not is_finite_num(saved.elapsed) or saved.elapsed < 0 or saved.elapsed > 86400)
    then
        return 'bad_state'
    end
    return nil
end

local function validate_live_setup_match(saved, live_ctx, max_len)
    if not is_int(saved.region, 1, 999999) or not is_int(saved.depth, 1, 999) then
        return 'bad_state'
    end
    if not is_bounded_str(saved.side_a, max_len) or not is_bounded_str(saved.side_b, max_len) then
        return 'bad_state'
    end
    local meta_err = validate_setup_meta(saved)
    if meta_err then
        return meta_err
    end
    if saved.region ~= live_ctx.region or saved.depth ~= live_ctx.depth then
        return 'field_mismatch'
    end
    if not is_bounded_str(saved.instance, max_len) or saved.instance ~= live_ctx.instance then
        return 'instance_mismatch'
    end
    if saved.side_a ~= live_ctx.side_a or saved.side_b ~= live_ctx.side_b then
        return 'sides_mismatch'
    end
    return nil
end

local function validate_setup_header(saved, live_ctx, max_len)
    if not valid_schema_table(saved, SETUP_STATE_KEYS, max_len) then
        return 'bad_state'
    end
    if saved.version ~= 1 then
        return 'inactive_state'
    end
    if saved.phase == 'PRE_BATTLE' then
        if saved.active ~= true then
            return 'inactive_state'
        end
    elseif saved.phase ~= 'BATTLE' then
        return 'inactive_state'
    end
    if type(live_ctx) ~= 'table' or live_ctx.campaign ~= true or live_ctx.active_battle ~= true then
        return 'inactive_battle'
    end
    if saved.phase == 'PRE_BATTLE' and live_ctx.phase ~= 'PRE_BATTLE' then
        return 'not_pre_battle'
    end
    if saved.phase == 'BATTLE' and live_ctx.phase ~= 'BATTLE' then
        return 'not_battle'
    end
    return validate_live_setup_match(saved, live_ctx, max_len)
end

local function validate_setup_cp(row, live_owners, data, seen, max_len, check_owner)
    if not valid_schema_table(row, SETUP_CP_KEYS, max_len) or not is_bounded_str(row.cp, max_len) then
        return nil, 'bad_cp_row'
    end
    local meta = data.control_points[row.cp]
    if not meta or data.home_regions[meta.region] or seen[row.cp] then
        return nil, 'invalid_cp'
    end
    if not data.sides[row.owner] or not is_finite_num(row.x) or not is_finite_num(row.y) then
        return nil, 'bad_cp_fields'
    end
    if check_owner and (type(live_owners) ~= 'table' or live_owners[row.cp] ~= row.owner) then
        return nil, 'owner_mismatch'
    end
    seen[row.cp] = true
    return { cp = row.cp, owner = row.owner, x = row.x, y = row.y }, nil
end

-- Strictly validate a saved setup or battle snapshot against live tactical state on PG_Load.
---@param saved any
---@param live_ctx table
---@param data HeldGroundData
---@return table[]?, string?
function rule.validate_setup_state(saved, live_ctx, data)
    local max_len = data.setup_state_max_str or 128
    local header_err = validate_setup_header(saved, live_ctx, max_len)
    if header_err then
        return nil, header_err
    end
    local raw_cps = saved.cps
    local is_pre = saved.phase == 'PRE_BATTLE'
    if type(raw_cps) ~= 'table' or (is_pre and #raw_cps == 0) or #raw_cps > #data.cp_order then
        return nil, 'bad_cps'
    end
    local seen, out = {}, {}
    for k in pairs(raw_cps) do
        if type(k) ~= 'number' or k < 1 or k > #raw_cps or math.floor(k) ~= k then
            return nil, 'bad_cps_keys'
        end
    end
    for i = 1, #raw_cps do
        local entry, err = validate_setup_cp(raw_cps[i], live_ctx.cp_owners, data, seen, max_len, is_pre)
        if not entry then
            return nil, err
        end
        out[#out + 1] = entry
    end
    return out, nil
end

return rule
