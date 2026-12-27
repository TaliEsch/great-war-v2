---@class ModSettingsChoice
---@field id string
---@field label string

---@class ModSettingsItemSpec
---@field key string
---@field label string
---@field tooltip string?
---@field type 'bool'|'int'|'float'|'enum'
---@field default boolean|number|string
---@field min number?
---@field max number?
---@field step number?
---@field choices ModSettingsChoice[]?
---@field scope 'session'|'campaign'|'restart'?

---@class ModSettingsSpec
---@field mod_id string
---@field title string
---@field subtitle string?
---@field version string?
---@field order number?
---@field settings ModSettingsItemSpec[]

---@class ModSettingsRecord
---@field mod_id string
---@field title string
---@field subtitle string?
---@field version string
---@field order number
---@field settings ModSettingsItemSpec[]
---@field by_key table<string, ModSettingsItemSpec>

---@class ModSettingsRegistry
---@field mods table<string, ModSettingsRecord>
---@field order string[]
---@field values table<string, table<string, boolean|number|string>>
---@field listeners table<string, table<string, fun(mod_id: string, key: string, new_val: any, old_val: any)[]>>

local M = {}

local MAX_WIRE_LEN = 16384
local VALID_ID_PAT = '^[a-z0-9_.-]+$'
local VALID_SCOPES = { session = true, campaign = true, restart = true }

---@param s any
---@return boolean
local function is_valid_id(s)
    return type(s) == 'string' and #s >= 1 and #s <= 64 and string.match(s, VALID_ID_PAT) ~= nil
end

---@param n any
---@return boolean
local function is_finite_number(n)
    return type(n) == 'number' and n == n and n ~= math.huge and n ~= -math.huge
end

---@param val number
---@param lo number
---@param hi number
---@param step number
---@param is_int boolean
---@return number, boolean
local function clamp_number(val, lo, hi, step, is_int)
    local out = val
    if out < lo then
        out = lo
    elseif out > hi then
        out = hi
    end
    if step > 0 then
        local steps = math.floor(((out - lo) / step) + 0.5)
        out = lo + (steps * step)
        if out > hi then
            out = hi
        elseif out < lo then
            out = lo
        end
    end
    if is_int then
        out = math.floor(out + 0.5)
    end
    return out, (out ~= val)
end

---@param choices any
---@return ModSettingsChoice[]?, string?
local function validate_choices(choices)
    if type(choices) ~= 'table' or #choices == 0 then
        return nil, 'enum choices required'
    end
    local out = {}
    local seen = {}
    for i = 1, #choices do
        local c = choices[i]
        if type(c) ~= 'table' or not is_valid_id(c.id) or type(c.label) ~= 'string' or #c.label == 0 then
            return nil, 'invalid enum choice'
        end
        if seen[c.id] then
            return nil, 'duplicate enum choice'
        end
        seen[c.id] = true
        out[i] = { id = c.id, label = c.label }
    end
    return out, nil
end

---@param item any
---@return ModSettingsItemSpec?, string?
local function validate_numeric_item(item)
    local is_int = (item.type == 'int')
    local lo = item.min
    local hi = item.max
    if not is_finite_number(lo) or not is_finite_number(hi) or lo > hi then
        return nil, 'invalid min/max'
    end
    local step = item.step
    if step == nil then
        step = is_int and 1 or 0.1
    end
    if not is_finite_number(step) or step <= 0 then
        return nil, 'invalid step'
    end
    if not is_finite_number(item.default) then
        return nil, 'invalid numeric default'
    end
    local def = clamp_number(item.default, lo, hi, step, is_int)
    return {
        key = item.key,
        label = item.label,
        tooltip = type(item.tooltip) == 'string' and item.tooltip or nil,
        type = item.type,
        default = def,
        min = lo,
        max = hi,
        step = step,
        scope = VALID_SCOPES[item.scope] and item.scope or 'session',
    },
        nil
end

---@param item any
---@param scope 'session'|'campaign'|'restart'
---@param tooltip string?
---@return ModSettingsItemSpec?, string?
local function validate_enum_item(item, scope, tooltip)
    local choices, err = validate_choices(item.choices)
    if not choices then
        return nil, err
    end
    local def = choices[1].id
    for i = 1, #choices do
        if choices[i].id == item.default then
            def = choices[i].id
            break
        end
    end
    return {
        key = item.key,
        label = item.label,
        tooltip = tooltip,
        type = 'enum',
        default = def,
        choices = choices,
        scope = scope,
    },
        nil
end

---@param item any
---@return ModSettingsItemSpec?, string?
local function validate_item(item)
    if type(item) ~= 'table' or not is_valid_id(item.key) then
        return nil, 'invalid setting key'
    end
    if type(item.label) ~= 'string' or #item.label == 0 then
        return nil, 'invalid setting label'
    end
    local kind = item.type
    local scope = VALID_SCOPES[item.scope] and item.scope or 'session'
    local tooltip = type(item.tooltip) == 'string' and item.tooltip or nil
    if kind == 'bool' then
        return {
            key = item.key,
            label = item.label,
            tooltip = tooltip,
            type = 'bool',
            default = item.default == true,
            scope = scope,
        },
            nil
    elseif kind == 'int' or kind == 'float' then
        return validate_numeric_item(item)
    elseif kind == 'enum' then
        return validate_enum_item(item, scope, tooltip)
    end
    return nil, 'unsupported setting type'
end

---@param default_val boolean
---@param raw any
---@return boolean, boolean
local function coerce_bool(default_val, raw)
    if type(raw) == 'boolean' then
        return raw, false
    end
    if raw == 1 or raw == 'true' or raw == '1' then
        return true, true
    end
    if raw == 0 or raw == 'false' or raw == '0' then
        return false, true
    end
    return default_val, true
end

---@param item ModSettingsItemSpec
---@param raw any
---@return number, boolean
local function coerce_number(item, raw)
    local num = tonumber(raw)
    if not num or not is_finite_number(num) then
        return tonumber(item.default) or 0, true
    end
    local lo = item.min or 0
    local hi = item.max or 0
    local step = item.step or 1
    local out, clamped = clamp_number(num, lo, hi, step, item.type == 'int')
    return out, clamped or (type(raw) ~= 'number')
end

---@param item ModSettingsItemSpec
---@param raw any
---@return string, boolean
local function coerce_enum(item, raw)
    local choices = item.choices or {}
    for i = 1, #choices do
        if choices[i].id == raw then
            return raw, false
        end
    end
    return tostring(item.default), true
end

---@param item ModSettingsItemSpec
---@param raw any
---@return boolean|number|string, boolean
local function coerce_value(item, raw)
    if item.type == 'bool' then
        return coerce_bool(item.default == true, raw)
    elseif item.type == 'int' or item.type == 'float' then
        return coerce_number(item, raw)
    elseif item.type == 'enum' then
        return coerce_enum(item, raw)
    end
    return item.default, true
end

---@param mods table<string, ModSettingsRecord>
---@return string[]
local function sort_mod_ids(mods)
    local ids = {}
    for id in pairs(mods) do
        ids[#ids + 1] = id
    end
    table.sort(ids, function(a, b)
        local ra = mods[a]
        local rb = mods[b]
        if ra.order ~= rb.order then
            return ra.order < rb.order
        end
        return a < b
    end)
    return ids
end

---@param reg ModSettingsRegistry
---@param mod_id string
---@param key string
---@param new_val boolean|number|string
---@param old_val boolean|number|string
local function notify(reg, mod_id, key, new_val, old_val)
    local by_mod = reg.listeners[mod_id]
    if not by_mod then
        return
    end
    local fns = by_mod[key]
    if not fns then
        return
    end
    for i = 1, #fns do
        pcall(fns[i], mod_id, key, new_val, old_val)
    end
end

---@param raw_settings any
---@return ModSettingsItemSpec[]?, table<string, ModSettingsItemSpec>?, string?
local function validate_settings_list(raw_settings)
    if type(raw_settings) ~= 'table' then
        return nil, nil, 'settings list required'
    end
    local items = {}
    local by_key = {}
    for i = 1, #raw_settings do
        local item, err = validate_item(raw_settings[i])
        if not item then
            return nil, nil, err or 'invalid setting'
        end
        if by_key[item.key] then
            return nil, nil, 'duplicate setting key: ' .. item.key
        end
        items[#items + 1] = item
        by_key[item.key] = item
    end
    return items, by_key, nil
end

---@param items ModSettingsItemSpec[]
---@param prev table<string, boolean|number|string>?
---@return table<string, boolean|number|string>
local function build_values(items, prev)
    local vals = {}
    for i = 1, #items do
        local item = items[i]
        local existing = nil
        if prev then
            existing = prev[item.key]
        end
        if existing ~= nil then
            vals[item.key] = coerce_value(item, existing)
        else
            vals[item.key] = item.default
        end
    end
    return vals
end

---@param v any
---@return string?
local function optional_nonempty_string(v)
    if type(v) == 'string' and #v > 0 then
        return v
    end
    return nil
end

---@param reg ModSettingsRegistry
---@param spec any
---@return boolean, string
function M.register(reg, spec)
    if type(spec) ~= 'table' or not is_valid_id(spec.mod_id) then
        return false, 'invalid mod_id'
    end
    if type(spec.title) ~= 'string' or #spec.title == 0 then
        return false, 'invalid title'
    end
    local order = spec.order == nil and 100 or spec.order
    if not is_finite_number(order) then
        return false, 'invalid order'
    end
    local items, by_key, err = validate_settings_list(spec.settings)
    if not items or not by_key then
        return false, err or 'invalid settings'
    end
    reg.mods[spec.mod_id] = {
        mod_id = spec.mod_id,
        title = spec.title,
        subtitle = optional_nonempty_string(spec.subtitle),
        version = type(spec.version) == 'string' and spec.version or '0.0',
        order = order,
        settings = items,
        by_key = by_key,
    }
    reg.values[spec.mod_id] = build_values(items, reg.values[spec.mod_id])
    reg.order = sort_mod_ids(reg.mods)
    return true, spec.mod_id
end

---@param reg ModSettingsRegistry
---@param pending any
---@return integer
function M.drain_pending(reg, pending)
    if type(pending) ~= 'table' then
        return 0
    end
    local loaded = 0
    local count = #pending
    for i = 1, count do
        local ok = M.register(reg, pending[i])
        if ok then
            loaded = loaded + 1
        end
        pending[i] = nil
    end
    return loaded
end

---@param reg ModSettingsRegistry
---@param mod_id string
---@param key string
---@return boolean|number|string|nil
function M.get(reg, mod_id, key)
    local vals = reg.values[mod_id]
    if not vals then
        return nil
    end
    return vals[key]
end

---@param reg ModSettingsRegistry
---@param mod_id string
---@param key string
---@param raw any
---@return boolean|number|string|nil, boolean, boolean|number|string|nil
function M.preview_set(reg, mod_id, key, raw)
    local rec = reg.mods[mod_id]
    if not rec then
        return nil, false, nil
    end
    local item = rec.by_key[key]
    if not item then
        return nil, false, nil
    end
    local next_val = coerce_value(item, raw)
    local old_val = reg.values[mod_id][key]
    return next_val, next_val ~= old_val, old_val
end

---@param reg ModSettingsRegistry
---@param mod_id string
---@param key string
---@param raw any
---@return boolean|number|string|nil, boolean, boolean
function M.set(reg, mod_id, key, raw)
    local rec = reg.mods[mod_id]
    if not rec then
        return nil, false, false
    end
    local item = rec.by_key[key]
    if not item then
        return nil, false, false
    end
    local next_val, clamped = coerce_value(item, raw)
    local old_val = reg.values[mod_id][key]
    local changed = (next_val ~= old_val)
    reg.values[mod_id][key] = next_val
    if changed then
        notify(reg, mod_id, key, next_val, old_val)
    end
    return next_val, changed, clamped
end

---@param reg ModSettingsRegistry
---@param mod_id string
---@param key string
---@param fn fun(mod_id: string, key: string, new_val: any, old_val: any)
---@return boolean
function M.on_change(reg, mod_id, key, fn)
    if not is_valid_id(mod_id) or not is_valid_id(key) or type(fn) ~= 'function' then
        return false
    end
    reg.listeners[mod_id] = reg.listeners[mod_id] or {}
    reg.listeners[mod_id][key] = reg.listeners[mod_id][key] or {}
    local list = reg.listeners[mod_id][key]
    list[#list + 1] = fn
    return true
end

---@param reg ModSettingsRegistry
---@return ModSettingsRecord[]
function M.list(reg)
    local out = {}
    for i = 1, #reg.order do
        out[i] = reg.mods[reg.order[i]]
    end
    return out
end

---@param reg ModSettingsRegistry
---@param mod_id string
---@return integer
function M.reset_mod(reg, mod_id)
    local rec = reg.mods[mod_id]
    if not rec then
        return 0
    end
    local changed_count = 0
    for i = 1, #rec.settings do
        local item = rec.settings[i]
        local _, changed = M.set(reg, mod_id, item.key, item.default)
        if changed then
            changed_count = changed_count + 1
        end
    end
    return changed_count
end

---@param reg ModSettingsRegistry
---@return integer
function M.reset_all(reg)
    local total = 0
    for i = 1, #reg.order do
        total = total + M.reset_mod(reg, reg.order[i])
    end
    return total
end

---@param s string
---@return string
local function esc(s)
    return (
        string.gsub(tostring(s), '([^%w_.-])', function(c)
            return string.format('%%%02X', string.byte(c))
        end)
    )
end

---@param s string
---@return string
local function unesc(s)
    return (string.gsub(s, '%%(%x%x)', function(h)
        return string.char(tonumber(h, 16) or 32)
    end))
end

---@param s string
---@param sep string
---@return string[]
local function split(s, sep)
    local out = {}
    local pos = 1
    while true do
        local idx = string.find(s, sep, pos, true)
        if not idx then
            out[#out + 1] = string.sub(s, pos)
            break
        end
        out[#out + 1] = string.sub(s, pos, idx - 1)
        pos = idx + #sep
    end
    return out
end

---@param choices ModSettingsChoice[]?
---@return string
local function encode_choices(choices)
    if type(choices) ~= 'table' then
        return ''
    end
    local parts = {}
    for i = 1, #choices do
        parts[i] = esc(choices[i].id) .. '=' .. esc(choices[i].label)
    end
    return table.concat(parts, ',')
end

---@param raw string
---@return ModSettingsChoice[]
local function decode_choices(raw)
    local out = {}
    if raw == '' then
        return out
    end
    local parts = split(raw, ',')
    for i = 1, #parts do
        local kv = split(parts[i], '=')
        if #kv == 2 then
            out[#out + 1] = { id = unesc(kv[1]), label = unesc(kv[2]) }
        end
    end
    return out
end

---@param spec ModSettingsSpec|ModSettingsRecord
---@return string?, string?
function M.encode_spec(spec)
    local tmp = M.new()
    local ok, err = M.register(tmp, spec)
    if not ok then
        return nil, err
    end
    local rec = tmp.mods[spec.mod_id]
    local head_fields = {
        'SPEC1',
        esc(rec.mod_id),
        esc(rec.title),
        esc(rec.version),
        tostring(rec.order),
    }
    if type(rec.subtitle) == 'string' and #rec.subtitle > 0 then
        head_fields[6] = esc(rec.subtitle)
    end
    local lines = {
        table.concat(head_fields, '|'),
    }
    for i = 1, #rec.settings do
        local it = rec.settings[i]
        lines[#lines + 1] = table.concat({
            esc(it.key),
            esc(it.label),
            esc(it.tooltip or ''),
            esc(it.type),
            esc(tostring(it.default)),
            it.min ~= nil and tostring(it.min) or '',
            it.max ~= nil and tostring(it.max) or '',
            it.step ~= nil and tostring(it.step) or '',
            encode_choices(it.choices),
            esc(it.scope or 'session'),
        }, '|')
    end
    local payload = table.concat(lines, '\n')
    if #payload > MAX_WIRE_LEN then
        return nil, 'spec payload too large'
    end
    return payload, nil
end

---@param fields string[]
---@return table?
local function decode_item_fields(fields)
    if #fields ~= 10 then
        return nil
    end
    local kind = unesc(fields[4])
    local raw_def = unesc(fields[5])
    local def
    if kind == 'bool' then
        def = (raw_def == 'true')
    elseif kind == 'int' or kind == 'float' then
        def = tonumber(raw_def)
    else
        def = raw_def
    end
    local tooltip = unesc(fields[3])
    return {
        key = unesc(fields[1]),
        label = unesc(fields[2]),
        tooltip = #tooltip > 0 and tooltip or nil,
        type = kind,
        default = def,
        min = fields[6] ~= '' and tonumber(fields[6]) or nil,
        max = fields[7] ~= '' and tonumber(fields[7]) or nil,
        step = fields[8] ~= '' and tonumber(fields[8]) or nil,
        choices = kind == 'enum' and decode_choices(fields[9]) or nil,
        scope = unesc(fields[10]),
    }
end

---@param payload any
---@return table?, string?
function M.decode_spec(payload)
    if type(payload) ~= 'string' or #payload == 0 or #payload > MAX_WIRE_LEN then
        return nil, 'invalid payload'
    end
    local lines = split(payload, '\n')
    local head = split(lines[1], '|')
    if (#head ~= 5 and #head ~= 6) or head[1] ~= 'SPEC1' then
        return nil, 'invalid spec header'
    end
    local order = tonumber(head[5])
    if not is_finite_number(order) then
        return nil, 'invalid spec order'
    end
    local raw_sub = #head == 6 and unesc(head[6]) or ''
    local settings = {}
    for i = 2, #lines do
        local item = decode_item_fields(split(lines[i], '|'))
        if not item then
            return nil, 'invalid setting line'
        end
        settings[#settings + 1] = item
    end
    return {
        mod_id = unesc(head[2]),
        title = unesc(head[3]),
        subtitle = #raw_sub > 0 and raw_sub or nil,
        version = unesc(head[4]),
        order = order,
        settings = settings,
    },
        nil
end

---@param mod_id string
---@param key string
---@param val boolean|number|string
---@return string?, string?
function M.encode_set(mod_id, key, val)
    if not is_valid_id(mod_id) or not is_valid_id(key) then
        return nil, 'invalid id'
    end
    local vtype = type(val)
    if vtype ~= 'boolean' and vtype ~= 'number' and vtype ~= 'string' then
        return nil, 'unsupported value type'
    end
    local payload = table.concat({ 'SET1', esc(mod_id), esc(key), vtype, esc(tostring(val)) }, '|')
    if #payload > MAX_WIRE_LEN then
        return nil, 'set payload too large'
    end
    return payload, nil
end

---@param payload any
---@return string?, string?, boolean|number|string|nil
function M.decode_set(payload)
    if type(payload) ~= 'string' or #payload == 0 or #payload > MAX_WIRE_LEN then
        return nil, nil, nil
    end
    local parts = split(payload, '|')
    if #parts ~= 5 or parts[1] ~= 'SET1' then
        return nil, nil, nil
    end
    local mod_id = unesc(parts[2])
    local key = unesc(parts[3])
    local vtype = parts[4]
    local raw = unesc(parts[5])
    if not is_valid_id(mod_id) or not is_valid_id(key) then
        return nil, nil, nil
    end
    if vtype == 'boolean' then
        return mod_id, key, (raw == 'true')
    elseif vtype == 'number' then
        local n = tonumber(raw)
        if not is_finite_number(n) then
            return nil, nil, nil
        end
        return mod_id, key, n
    elseif vtype == 'string' then
        return mod_id, key, raw
    end
    return nil, nil, nil
end

---@return ModSettingsRegistry
function M.new()
    return {
        mods = {},
        order = {},
        values = {},
        listeners = {},
    }
end

return M
