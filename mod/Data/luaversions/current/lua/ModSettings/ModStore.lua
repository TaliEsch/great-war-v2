local Registry = require('ModSettings.Registry')

---@class ModSettingsBridge
---@field Graphics table?
---@field Remains table?
---@field Settings_Read (fun(): string?)?
---@field Settings_Write (fun(payload: string): boolean?)?
---@field DLL_State_Read (fun(): string?)?
---@field DLL_List_Write (fun(payload: string): boolean?)?
---@field Request_Restart (fun(): boolean?)?
---@field Core_Reset_Crash_Stop (fun(): boolean?)?
---@field Mod_Call (fun(mod_id: string, hook_name: string, arg?: string): (string?, string?))?

---@class ModSettingsUiPrefs
---@field do_not_show_dll_warning boolean
---@field last_ui_error string?
---@field colour_look string?

---@class DllModEntry
---@field mod_id string
---@field workshop_id string
---@field name string
---@field version string
---@field author string?
---@field description string?
---@field is_core boolean
---@field enabled boolean
---@field loaded boolean
---@field status string
---@field sha256 string

---@class DllStateMeta
---@field is_test_kit boolean
---@field core_crash_stopped boolean
---@field crashed_mod_names string[]
---@field other_mods_crash_paused boolean

---@class RestartOptions
---@field is_test_kit boolean?
---@field stock_confirm_fn (fun(): boolean)?
---@field quit_fn (fun(): boolean?)?

---@class ModSettingsStore
local M = {}

local MAX_BYTES = 65536
local MAX_JSON_DEPTH = 32
local MAX_UI_ERROR_LEN = 160
local CORE_MOD_ID = 'tgwv2_core'
local EMPTY_ARRAY_TAG = {}

M.MAX_BYTES = MAX_BYTES
M.CORE_MOD_ID = CORE_MOD_ID

local VALID_STATUS = {
    builtin = true,
    core_crashed_off = true,
    loaded = true,
    pending_on = true,
    pending_off = true,
    not_loaded = true,
    crashed_auto_disabled = true,
    other_mods_crash_paused = true,
    paused_updated_reconfirm = true,
    incompatible_build = true,
    missing_dependency = true,
    dependency_cycle = true,
    load_failed = true,
    init_failed = true,
}

local FORCED_OFF_STATUS = {
    core_crashed_off = true,
    crashed_auto_disabled = true,
    other_mods_crash_paused = true,
    paused_updated_reconfirm = true,
    incompatible_build = true,
    init_failed = true,
}

local ESCAPE_MAP = {
    ['"'] = '\\"',
    ['\\'] = '\\\\',
    ['\b'] = '\\b',
    ['\f'] = '\\f',
    ['\n'] = '\\n',
    ['\r'] = '\\r',
    ['\t'] = '\\t',
}

local UNESCAPE_MAP = {
    ['"'] = '"',
    ['\\'] = '\\',
    ['/'] = '/',
    b = '\b',
    f = '\f',
    n = '\n',
    r = '\r',
    t = '\t',
}

---@type ModSettingsBridge?
local custom_bridge = nil

---Inject or clear a mock bridge (used by offline Lua 5.1 tests).
---@param bridge ModSettingsBridge?
function M.set_bridge(bridge)
    custom_bridge = type(bridge) == 'table' and bridge or nil
end

---@return ModSettingsBridge?
local function get_bridge()
    if custom_bridge ~= nil then
        return custom_bridge
    end
    if type(TGWV2) == 'table' then
        return TGWV2
    end
    return nil
end

---Return whether a native or mock persistence bridge is active.
---@return boolean
function M.has_bridge()
    return get_bridge() ~= nil
end

local function valid_look(value)
    return value == 'warm' or value == 'neutral_daylight'
end

-- This is a local presentation preference, never an entry in the server registry.
-- A dormant bridge, an experimental timed cycle or DX11 must not offer a switch.
local function live_switch(caps)
    if
        not (
            type(caps) == 'table'
            and caps.supported == true
            and caps.crash_stopped == false
            and caps.dx12_active == true
            and caps.faulted == false
            and caps.live_look_switch == true
            and type(caps.looks) == 'table'
        )
    then
        return false
    end
    local a, b = caps.looks[1], caps.looks[2]
    return a ~= b and valid_look(a) and valid_look(b)
end

local function supported_looks(g)
    if
        type(g) ~= 'table'
        or type(g.Get_Capabilities) ~= 'function'
        or type(g.Get_Colour_Look) ~= 'function'
        or type(g.Set_Colour_Look) ~= 'function'
    then
        return false
    end
    local ok, caps = pcall(g.Get_Capabilities)
    return ok and live_switch(caps)
end

---@return string?
function M.current_look()
    local bridge = get_bridge()
    local g = bridge and bridge.Graphics
    if not g or not supported_looks(g) then
        return nil
    end
    local ok, value = pcall(g.Get_Colour_Look)
    return ok and valid_look(value) and value or nil
end

---The renderer owns the transaction. A setter acknowledgement alone isn't a readback.
---@param before string
---@param choice string
---@return boolean
function M.choose_look(before, choice)
    if not valid_look(choice) or not valid_look(before) or choice == before or M.current_look() ~= before then
        return false
    end
    local bridge = get_bridge()
    if not bridge or not bridge.Graphics then
        return false
    end
    local ok, applied = pcall(bridge.Graphics.Set_Colour_Look, choice)
    return ok and applied == true and M.current_look() == choice
end

-- The client owns both the live effect lifetimes and the persisted choice.
-- False means stock timing; nil means the switch cannot safely be offered.
---@return boolean?
function M.current_remains()
    local bridge = get_bridge()
    local r = bridge and bridge.Remains
    if type(r) ~= 'table' or type(r.Set_Keep_Bodies_And_Shell_Holes) ~= 'function' then
        return nil
    end
    local ok, caps = pcall(r.Get_Capabilities)
    if
        not ok
        or type(caps) ~= 'table'
        or caps.armed ~= true
        or caps.live_switch ~= true
        or caps.supported ~= true
    then
        return nil
    end
    local read, keep = pcall(r.Get_Keep_Bodies_And_Shell_Holes)
    if read and type(keep) == 'boolean' then
        return keep
    end
    return nil
end

---@param before boolean
---@param keep boolean
---@return boolean
function M.choose_remains(before, keep)
    if
        type(before) ~= 'boolean'
        or type(keep) ~= 'boolean'
        or keep == before
        or M.current_remains() ~= before
    then
        return false
    end
    local bridge = get_bridge()
    local r = bridge and bridge.Remains
    if type(r) ~= 'table' then
        return false
    end
    local ok, applied = pcall(r.Set_Keep_Bodies_And_Shell_Holes, keep)
    return ok and applied == true and M.current_remains() == keep
end

---Mark an empty Lua table so json_encode emits "[]" instead of "{}".
---@param tbl table?
---@return table
function M.as_array(tbl)
    if type(tbl) == 'table' and #tbl > 0 then
        return tbl
    end
    return EMPTY_ARRAY_TAG
end

---@param n any
---@return boolean
local function is_finite(n)
    return type(n) == 'number' and n == n and n ~= math.huge and n ~= -math.huge
end

---@param s string
---@return string
local function encode_string(s)
    local out = string.gsub(s, '[%z\1-\31\\"]', function(ch)
        return ESCAPE_MAP[ch] or string.format('\\u%04x', string.byte(ch))
    end)
    return '"' .. out .. '"'
end

---@param tbl table
---@return boolean, integer
local function detect_array(tbl)
    if tbl == EMPTY_ARRAY_TAG then
        return true, 0
    end
    local count = 0
    local max_i = 0
    for k in pairs(tbl) do
        if type(k) ~= 'number' or k < 1 or math.floor(k) ~= k then
            return false, 0
        end
        count = count + 1
        if k > max_i then
            max_i = k
        end
    end
    if count == 0 then
        return false, 0
    end
    return max_i == count, count
end

local encode_value

---@param tbl table
---@param n integer
---@param depth integer
---@return string?, string?
local function encode_array(tbl, n, depth)
    local parts = {}
    for i = 1, n do
        local encoded, err = encode_value(tbl[i], depth + 1)
        if not encoded then
            return nil, err
        end
        parts[i] = encoded
    end
    return '[' .. table.concat(parts, ',') .. ']', nil
end

---@param tbl table
---@param depth integer
---@return string?, string?
local function encode_object(tbl, depth)
    local keys = {}
    for k in pairs(tbl) do
        if type(k) ~= 'string' then
            return nil, 'non-string object key'
        end
        keys[#keys + 1] = k
    end
    table.sort(keys)
    local parts = {}
    for i = 1, #keys do
        local k = keys[i]
        local encoded, err = encode_value(tbl[k], depth + 1)
        if not encoded then
            return nil, err
        end
        parts[i] = encode_string(k) .. ':' .. encoded
    end
    return '{' .. table.concat(parts, ',') .. '}', nil
end

---@param val any
---@param depth integer
---@return string?, string?
encode_value = function(val, depth)
    if depth > MAX_JSON_DEPTH then
        return nil, 'json depth limit exceeded'
    end
    local kind = type(val)
    if val == nil then
        return 'null', nil
    elseif kind == 'boolean' then
        return val and 'true' or 'false', nil
    elseif kind == 'number' then
        if not is_finite(val) then
            return nil, 'non-finite number'
        end
        return string.format('%.17g', val), nil
    elseif kind == 'string' then
        return encode_string(val), nil
    elseif kind == 'table' then
        local is_arr, n = detect_array(val)
        if is_arr then
            return encode_array(val, n, depth)
        end
        return encode_object(val, depth)
    end
    return nil, 'unsupported json type: ' .. kind
end

---Encode a plain Lua value as a compact deterministic JSON string.
---@param val any
---@return string?, string?
function M.json_encode(val)
    return encode_value(val, 1)
end

---@param s string
---@param pos integer
---@return integer
local function skip_ws(s, pos)
    local _, end_pos = string.find(s, '^[ \t\r\n]*', pos)
    return (end_pos or (pos - 1)) + 1
end

---@param cp integer
---@return string
local function codepoint_to_utf8(cp)
    if cp < 0x80 then
        return string.char(cp)
    elseif cp < 0x800 then
        local b1 = 0xC0 + math.floor(cp / 64)
        local b2 = 0x80 + (cp % 64)
        return string.char(b1, b2)
    end
    local b1 = 0xE0 + math.floor(cp / 4096)
    local b2 = 0x80 + (math.floor(cp / 64) % 64)
    local b3 = 0x80 + (cp % 64)
    return string.char(b1, b2, b3)
end

---@param s string
---@param pos integer
---@return string?, integer, string?
local function parse_escape(s, pos)
    local esc = string.sub(s, pos, pos)
    if esc == '' then
        return nil, pos, 'unterminated string escape'
    end
    local mapped = UNESCAPE_MAP[esc]
    if mapped then
        return mapped, pos + 1, nil
    end
    if esc == 'u' then
        local hex = string.sub(s, pos + 1, pos + 4)
        if not string.match(hex, '^%x%x%x%x$') then
            return nil, pos, 'invalid unicode escape'
        end
        local cp = tonumber(hex, 16) or 32
        return codepoint_to_utf8(cp), pos + 5, nil
    end
    return nil, pos, 'invalid escape sequence'
end

---@param s string
---@param pos integer
---@return string?, integer, string?
local function parse_string(s, pos)
    local parts = {}
    local idx = pos + 1
    local len = #s
    while idx <= len do
        local next_special = string.find(s, '[\\"]', idx)
        if not next_special then
            return nil, idx, 'unterminated string'
        end
        if next_special > idx then
            parts[#parts + 1] = string.sub(s, idx, next_special - 1)
        end
        local ch = string.sub(s, next_special, next_special)
        if ch == '"' then
            return table.concat(parts), next_special + 1, nil
        end
        local decoded, after_esc, err = parse_escape(s, next_special + 1)
        if err then
            return nil, after_esc, err
        end
        parts[#parts + 1] = decoded
        idx = after_esc
    end
    return nil, idx, 'unterminated string'
end

---@param s string
---@param pos integer
---@return number?, integer, string?
local function parse_number(s, pos)
    local start_pos, end_pos = string.find(s, '^-?%d+%.?%d*[eE]?[+-]?%d*', pos)
    if not start_pos or not end_pos then
        return nil, pos, 'invalid number'
    end
    local raw = string.sub(s, start_pos, end_pos)
    if
        not string.match(raw, '^-?%d+%.%d+[eE][+-]?%d+$')
        and not string.match(raw, '^-?%d+%.%d+$')
        and not string.match(raw, '^-?%d+[eE][+-]?%d+$')
        and not string.match(raw, '^-?%d+$')
    then
        return nil, pos, 'malformed number'
    end
    local num = tonumber(raw)
    if not num or not is_finite(num) then
        return nil, pos, 'non-finite number'
    end
    return num, end_pos + 1, nil
end

local parse_value

---@param s string
---@param pos integer
---@param depth integer
---@return table?, integer, string?
local function parse_array(s, pos, depth)
    local out = {}
    local idx = skip_ws(s, pos + 1)
    if string.sub(s, idx, idx) == ']' then
        return out, idx + 1, nil
    end
    local count = 0
    while true do
        local val, next_pos, err = parse_value(s, idx, depth + 1)
        if err then
            return nil, next_pos, err
        end
        count = count + 1
        out[count] = val
        idx = skip_ws(s, next_pos)
        local ch = string.sub(s, idx, idx)
        if ch == ']' then
            return out, idx + 1, nil
        elseif ch ~= ',' then
            return nil, idx, 'expected comma or closing bracket'
        end
        idx = skip_ws(s, idx + 1)
    end
end

---@param s string
---@param pos integer
---@param depth integer
---@return table?, integer, string?
local function parse_object(s, pos, depth)
    local out = {}
    local idx = skip_ws(s, pos + 1)
    if string.sub(s, idx, idx) == '}' then
        return out, idx + 1, nil
    end
    while true do
        if string.sub(s, idx, idx) ~= '"' then
            return nil, idx, 'expected string key'
        end
        local key, after_key, kerr = parse_string(s, idx)
        if kerr or not key then
            return nil, after_key, kerr or 'invalid object key'
        end
        idx = skip_ws(s, after_key)
        if string.sub(s, idx, idx) ~= ':' then
            return nil, idx, 'expected colon'
        end
        idx = skip_ws(s, idx + 1)
        local val, after_val, verr = parse_value(s, idx, depth + 1)
        if verr then
            return nil, after_val, verr
        end
        out[key] = val
        idx = skip_ws(s, after_val)
        local ch = string.sub(s, idx, idx)
        if ch == '}' then
            return out, idx + 1, nil
        elseif ch ~= ',' then
            return nil, idx, 'expected comma or closing brace'
        end
        idx = skip_ws(s, idx + 1)
    end
end

---@param s string
---@param pos integer
---@param word string
---@param result any
---@return any, integer, string?
local function parse_literal(s, pos, word, result)
    if string.sub(s, pos, pos + #word - 1) == word then
        return result, pos + #word, nil
    end
    return nil, pos, 'unexpected token'
end

---@param s string
---@param pos integer
---@param depth integer
---@return any, integer, string?
parse_value = function(s, pos, depth)
    if depth > MAX_JSON_DEPTH then
        return nil, pos, 'json depth limit exceeded'
    end
    local idx = skip_ws(s, pos)
    local ch = string.sub(s, idx, idx)
    if ch == '{' then
        return parse_object(s, idx, depth)
    elseif ch == '[' then
        return parse_array(s, idx, depth)
    elseif ch == '"' then
        return parse_string(s, idx)
    elseif ch == 't' then
        return parse_literal(s, idx, 'true', true)
    elseif ch == 'f' then
        return parse_literal(s, idx, 'false', false)
    elseif ch == 'n' then
        return parse_literal(s, idx, 'null', nil)
    elseif ch == '-' or (ch >= '0' and ch <= '9') then
        return parse_number(s, idx)
    end
    return nil, idx, 'unexpected json character'
end

---Decode a bounded JSON string (<= 64 KiB) into plain Lua values.
---@param raw any
---@return any, string?
function M.json_decode(raw)
    if type(raw) ~= 'string' or #raw == 0 then
        return nil, 'empty json'
    end
    if #raw > MAX_BYTES then
        return nil, 'payload_too_large'
    end
    local val, next_pos, err = parse_value(raw, 1, 1)
    if err then
        return nil, err
    end
    local tail = skip_ws(raw, next_pos)
    if tail <= #raw then
        return nil, 'trailing garbage'
    end
    return val, nil
end

---@param bridge ModSettingsBridge?
---@return ModSettingsUiPrefs, table<string, table<string, any>>, boolean
local function read_settings_blob(bridge)
    local prefs = { do_not_show_dll_warning = false }
    local mods = {}
    if not bridge or type(bridge.Settings_Read) ~= 'function' then
        return prefs, mods, true
    end
    local ok, raw = pcall(bridge.Settings_Read)
    if not ok then
        return prefs, mods, false
    end
    if type(raw) ~= 'string' or #raw == 0 then
        return prefs, mods, true
    end
    local doc = M.json_decode(raw)
    if type(doc) ~= 'table' then
        return prefs, mods, false
    end
    if type(doc.ui) == 'table' then
        if valid_look(doc.ui.colour_look) then
            prefs.colour_look = doc.ui.colour_look
        end
        prefs.do_not_show_dll_warning = doc.ui.do_not_show_dll_warning == true
        if type(doc.ui.last_ui_error) == 'string' and #doc.ui.last_ui_error > 0 then
            prefs.last_ui_error = string.sub(doc.ui.last_ui_error, 1, MAX_UI_ERROR_LEN)
        end
    end
    if type(doc.mods) == 'table' then
        for mod_id, kv in pairs(doc.mods) do
            if type(mod_id) == 'string' and type(kv) == 'table' then
                mods[mod_id] = kv
            end
        end
    end
    return prefs, mods, true
end

---@param reg ModSettingsRegistry
---@param saved_mods table<string, table<string, any>>
local function apply_mods_map(reg, saved_mods)
    for mod_id, kv in pairs(saved_mods) do
        if reg.mods[mod_id] then
            for key, val in pairs(kv) do
                if type(key) == 'string' then
                    Registry.set(reg, mod_id, key, val)
                end
            end
        end
    end
end

---Load persisted mod_settings.json via bridge and apply matching mod values to reg.
---@param reg ModSettingsRegistry?
---@return ModSettingsUiPrefs, table<string, table<string, any>>
function M.load_settings(reg)
    local prefs, mods = read_settings_blob(get_bridge())
    if type(reg) == 'table' and type(reg.mods) == 'table' then
        apply_mods_map(reg, mods)
    end
    return prefs, mods
end

---Load only the persisted UI preference flags without requiring a settings registry.
---@return ModSettingsUiPrefs
function M.load_ui_prefs()
    local prefs = read_settings_blob(get_bridge())
    return prefs
end

---@param base table<string, table<string, any>>
---@param reg ModSettingsRegistry?
---@return table<string, table<string, any>>
local function merge_mod_values(base, reg)
    local merged = {}
    for mod_id, kv in pairs(base) do
        local copy = {}
        for k, v in pairs(kv) do
            copy[k] = v
        end
        merged[mod_id] = copy
    end
    if type(reg) == 'table' and type(reg.values) == 'table' then
        for mod_id, kv in pairs(reg.values) do
            if type(mod_id) == 'string' and type(kv) == 'table' then
                local copy = {}
                for k, v in pairs(kv) do
                    copy[k] = v
                end
                merged[mod_id] = copy
            end
        end
    end
    return merged
end

---Serialize registry values and UI preferences to mod_settings.json (enforcing 64 KiB cap).
---@param reg ModSettingsRegistry?
---@param ui_prefs ModSettingsUiPrefs?
---@return boolean, string?
function M.save_settings(reg, ui_prefs)
    local bridge = get_bridge()
    if not bridge or type(bridge.Settings_Write) ~= 'function' then
        return false, 'no_bridge'
    end
    local existing_prefs, existing_mods, ok_read = read_settings_blob(bridge)
    if not ok_read then
        return false, 'read_failed'
    end
    local do_not_show = existing_prefs.do_not_show_dll_warning == true
    if type(ui_prefs) == 'table' then
        do_not_show = ui_prefs.do_not_show_dll_warning == true
    end
    local ui_doc = {
        colour_look = existing_prefs.colour_look,
        do_not_show_dll_warning = do_not_show,
    }
    if type(existing_prefs.last_ui_error) == 'string' and #existing_prefs.last_ui_error > 0 then
        ui_doc.last_ui_error = existing_prefs.last_ui_error
    end
    local doc = {
        schema = 1,
        ui = ui_doc,
        mods = merge_mod_values(existing_mods, reg),
    }
    local payload, err = M.json_encode(doc)
    if not payload then
        return false, err or 'encode_failed'
    end
    if #payload > MAX_BYTES then
        return false, 'payload_too_large'
    end
    local ok, written = pcall(bridge.Settings_Write, payload)
    if not ok or written ~= true then
        return false, 'write_failed'
    end
    return true, nil
end

---Strip filesystem paths and control characters, bounding diagnostic text for mod_settings.json.
---@param step string?
---@param raw_err any
---@return string
function M.sanitize_ui_error(step, raw_err)
    local msg = tostring(raw_err or 'unknown_error')
    msg = string.gsub(msg, '[%z\1-\31]+', ' ')
    local lua_tail = string.match(msg, '^.-([%w_%-%.]+%.lua:%d+:.*)$')
    if lua_tail then
        msg = lua_tail
    end
    msg = string.gsub(msg, '[A-Za-z]:[/\\][^:\r\n]*[/\\][^%s,:;"\']*', '<path>')
    msg = string.gsub(msg, '[A-Za-z]:[/\\][^%s,:;"\']*', '<path>')
    msg = string.gsub(msg, '[^%s,:;"\']*[/\\][^%s,:;"\']*', '<path>')
    msg = string.gsub(msg, '%s+', ' ')
    msg = string.gsub(msg, '^%s+', '')
    msg = string.gsub(msg, '%s+$', '')
    if #msg == 0 then
        msg = 'unknown_error'
    end
    local prefix = type(step) == 'string' and #step > 0 and string.gsub(step, '[^%w_%-%.]', '') or ''
    local combined = #prefix > 0 and (prefix .. ': ' .. msg) or msg
    if #combined > MAX_UI_ERROR_LEN then
        combined = string.sub(combined, 1, MAX_UI_ERROR_LEN)
    end
    return combined
end

---Record the first bounded, path-free UI diagnostic in mod_settings.json without touching enable choices.
---@param step string?
---@param raw_err any
---@return boolean, string
function M.record_ui_error(step, raw_err)
    local sanitized = M.sanitize_ui_error(step, raw_err)
    local bridge = get_bridge()
    if not bridge or type(bridge.Settings_Write) ~= 'function' then
        return false, sanitized
    end
    local existing_prefs, existing_mods, ok_read = read_settings_blob(bridge)
    if not ok_read then
        return false, sanitized
    end
    local doc = {
        schema = 1,
        ui = {
            do_not_show_dll_warning = existing_prefs.do_not_show_dll_warning == true,
            last_ui_error = sanitized,
            colour_look = existing_prefs.colour_look,
        },
        mods = existing_mods,
    }
    local payload = M.json_encode(doc)
    if not payload or #payload > MAX_BYTES then
        return false, sanitized
    end
    local ok_write, written = pcall(bridge.Settings_Write, payload)
    return ok_write and written == true, sanitized
end

---Persist UI preferences while preserving all previously saved mod settings.
---@param ui_prefs ModSettingsUiPrefs
---@return boolean, string?
function M.save_ui_prefs(ui_prefs)
    return M.save_settings(nil, ui_prefs)
end

---@return DllModEntry
local function make_default_core()
    return {
        mod_id = CORE_MOD_ID,
        workshop_id = '0',
        name = 'The Great War V2 Engine',
        version = 'V2',
        is_core = true,
        enabled = true,
        loaded = true,
        status = 'builtin',
        sha256 = '',
    }
end

---@param mod_id string
---@param workshop_id any
---@return string
local function entry_identity_key(mod_id, workshop_id)
    return mod_id .. '\0' .. tostring(workshop_id or '0')
end

---@param raw any
---@return table<string, table>, table<string, table>
local function index_persisted(raw)
    local by_pair = {}
    local by_id = {}
    local list = nil
    if type(raw) == 'table' then
        if type(raw.mods) == 'table' then
            list = raw.mods
        else
            list = raw
        end
    end
    if type(list) ~= 'table' then
        return by_pair, by_id
    end
    for i = 1, #list do
        local item = list[i]
        if type(item) == 'table' and type(item.mod_id) == 'string' and #item.mod_id > 0 then
            local pair_key = entry_identity_key(item.mod_id, item.workshop_id)
            if by_pair[pair_key] == nil then
                by_pair[pair_key] = item
            end
            if by_id[item.mod_id] == nil then
                by_id[item.mod_id] = item
            end
        end
    end
    return by_pair, by_id
end

---@param enabled boolean
---@param loaded boolean
---@param explicit_status any
---@return string
local function resolve_status(enabled, loaded, explicit_status)
    if type(explicit_status) == 'string' and VALID_STATUS[explicit_status] then
        if
            explicit_status ~= 'loaded'
            and explicit_status ~= 'pending_on'
            and explicit_status ~= 'pending_off'
            and explicit_status ~= 'not_loaded'
        then
            return explicit_status
        end
    end
    if loaded and enabled then
        return 'loaded'
    elseif loaded and not enabled then
        return 'pending_off'
    elseif not loaded and enabled then
        return 'pending_on'
    end
    return 'not_loaded'
end

---@param disc table?
---@param core_loaded boolean?
---@param core_crash_stopped boolean?
---@return DllModEntry
local function build_core_entry(disc, core_loaded, core_crash_stopped)
    local entry = make_default_core()
    if type(disc) == 'table' then
        if type(disc.name) == 'string' and #disc.name > 0 then
            entry.name = disc.name
        end
        if type(disc.version) == 'string' and #disc.version > 0 then
            entry.version = disc.version
        end
        if type(disc.author) == 'string' and #disc.author > 0 then
            entry.author = disc.author
        end
        if type(disc.description) == 'string' and #disc.description > 0 then
            entry.description = disc.description
        end
        if type(disc.sha256) == 'string' then
            entry.sha256 = disc.sha256
        end
    end
    -- Great War V2's own features stay always on unless our own crash safety stop fired.
    if core_crash_stopped == true then
        entry.enabled = false
        entry.loaded = false
        entry.status = 'core_crashed_off'
    elseif core_loaded == false then
        -- Crash stop was cleared in this session, but core client modules reload only on next launch.
        entry.enabled = true
        entry.loaded = false
        entry.status = 'pending_on'
    else
        entry.enabled = true
        entry.loaded = true
        entry.status = 'builtin'
    end
    return entry
end

---@param val any
---@param fallback string
---@return string
local function non_empty_str(val, fallback)
    if type(val) == 'string' and #val > 0 then
        return val
    end
    return fallback
end

---@param disc table
---@param pers table?
---@return string?
local function pick_explicit_status(disc, pers)
    if type(disc.status) == 'string' and #disc.status > 0 and disc.status ~= 'not_loaded' then
        return disc.status
    end
    if type(pers) == 'table' and type(pers.status) == 'string' and #pers.status > 0 then
        return pers.status
    end
    if type(disc.status) == 'string' and #disc.status > 0 then
        return disc.status
    end
    return nil
end

---@param val any
---@return string?
local function optional_str(val)
    if type(val) == 'string' and #val > 0 then
        return val
    end
    return nil
end

---@param disc table
---@param pers table?
---@return DllModEntry
local function build_workshop_entry(disc, pers)
    local mod_id = tostring(disc.mod_id)
    local disc_sha = non_empty_str(disc.sha256, '')
    local pers_sha = type(pers) == 'table' and non_empty_str(pers.sha256, '') or ''
    local sha_mismatch = #pers_sha > 0 and #disc_sha > 0 and pers_sha ~= disc_sha
    -- Every non-core Workshop DLL starts disabled unless explicitly enabled in persisted state.
    local enabled = type(pers) == 'table' and pers.enabled == true
    local explicit = pick_explicit_status(disc, pers)
    if enabled and sha_mismatch then
        explicit = 'paused_updated_reconfirm'
        enabled = false
    end
    if FORCED_OFF_STATUS[explicit] then
        enabled = false
    end
    local loaded = disc.loaded == true or (enabled and type(pers) == 'table' and pers.status == 'loaded')
    return {
        mod_id = mod_id,
        workshop_id = tostring(disc.workshop_id or '0'),
        name = non_empty_str(disc.name, mod_id),
        version = non_empty_str(disc.version, '0.0'),
        author = optional_str(disc.author),
        description = optional_str(disc.description),
        is_core = false,
        enabled = enabled,
        loaded = loaded,
        status = resolve_status(enabled, loaded, explicit),
        sha256 = disc_sha,
    }
end

---@param doc table
---@return table[], table<string, table>, table<string, table>, boolean
local function unpack_dll_state_doc(doc)
    local discovered = {}
    if type(doc.discovered) == 'table' then
        discovered = doc.discovered
    elseif type(doc.mods) == 'table' then
        discovered = doc.mods
    end
    local by_pair, by_id = index_persisted(doc.persisted)
    local is_test_kit = doc.is_test_kit == true
    return discovered, by_pair, by_id, is_test_kit
end

---@param mod_id string
---@param pair_key string
---@param persisted_pair table<string, table>
---@param persisted_id table<string, table>
---@return table?
local function find_persisted_entry(mod_id, pair_key, persisted_pair, persisted_id)
    local pers = persisted_pair[pair_key]
    if pers ~= nil then
        return pers
    end
    local fallback = persisted_id[mod_id]
    if type(fallback) == 'table' and (fallback.workshop_id == nil or fallback.workshop_id == '') then
        return fallback
    end
    return nil
end

---@param a DllModEntry
---@param b DllModEntry
---@return boolean
local function compare_dll_entries(a, b)
    local la = string.lower(a.name)
    local lb = string.lower(b.name)
    if la ~= lb then
        return la < lb
    end
    if a.mod_id ~= b.mod_id then
        return a.mod_id < b.mod_id
    end
    return a.workshop_id < b.workshop_id
end

---@param d table
---@return boolean
local function is_core_manifest(d)
    local wid = d.workshop_id
    local zero_wid = wid == nil or wid == '' or tostring(wid) == '0'
    return d.mod_id == CORE_MOD_ID and zero_wid
end

---@param discovered table[]
---@param persisted_pair table<string, table>
---@param persisted_id table<string, table>
---@return table?, DllModEntry[]
local function collect_discovered_entries(discovered, persisted_pair, persisted_id)
    local core_disc = nil
    local others = {}
    local seen = {}
    for i = 1, #discovered do
        local d = discovered[i]
        if type(d) == 'table' and type(d.mod_id) == 'string' and #d.mod_id > 0 then
            local pair_key = entry_identity_key(d.mod_id, d.workshop_id)
            if not seen[pair_key] then
                seen[pair_key] = true
                if is_core_manifest(d) then
                    core_disc = d
                else
                    local pers = find_persisted_entry(d.mod_id, pair_key, persisted_pair, persisted_id)
                    others[#others + 1] = build_workshop_entry(d, pers)
                end
            end
        end
    end
    table.sort(others, compare_dll_entries)
    return core_disc, others
end

---Read merged Workshop DLL discovery and persisted enabled_dlls.json state via bridge.
---@return DllModEntry[], DllStateMeta
function M.load_dll_entries()
    local bridge = get_bridge()
    local meta = {
        is_test_kit = false,
        core_crash_stopped = false,
        crashed_mod_names = {},
        other_mods_crash_paused = false,
    }
    if not bridge or type(bridge.DLL_State_Read) ~= 'function' then
        return { make_default_core() }, meta
    end
    local ok, raw = pcall(bridge.DLL_State_Read)
    if not ok or type(raw) ~= 'string' or #raw == 0 then
        return { make_default_core() }, meta
    end
    local doc = M.json_decode(raw)
    if type(doc) ~= 'table' then
        return { make_default_core() }, meta
    end
    local discovered, persisted_pair, persisted_id, is_test_kit = unpack_dll_state_doc(doc)
    meta.is_test_kit = is_test_kit
    local core_disc, others = collect_discovered_entries(discovered, persisted_pair, persisted_id)
    local core_loaded = doc.core_loaded ~= false
    local core_crash_stopped = doc.core_crash_stopped == true
    meta.core_crash_stopped = core_crash_stopped
    local entries = { build_core_entry(core_disc, core_loaded, core_crash_stopped) }
    for i = 1, #others do
        local item = others[i]
        entries[#entries + 1] = item
        if item.status == 'crashed_auto_disabled' then
            meta.crashed_mod_names[#meta.crashed_mod_names + 1] = item.name
        elseif item.status == 'other_mods_crash_paused' then
            meta.other_mods_crash_paused = true
        end
    end
    return entries, meta
end

---@param entries DllModEntry[]
---@return table[]
local function serialize_dll_entries(entries)
    local mods = {}
    if type(entries) ~= 'table' then
        return mods
    end
    for i = 1, #entries do
        local e = entries[i]
        if type(e) == 'table' and type(e.mod_id) == 'string' and #e.mod_id > 0 then
            local wid = tostring(e.workshop_id or '0')
            local is_core = e.mod_id == CORE_MOD_ID and (wid == '' or wid == '0')
            if is_core then
                mods[#mods + 1] = {
                    mod_id = CORE_MOD_ID,
                    workshop_id = '0',
                    enabled = true,
                    sha256 = non_empty_str(e.sha256, ''),
                    status = 'loaded',
                }
            else
                local st = (type(e.status) == 'string' and VALID_STATUS[e.status]) and e.status or 'not_loaded'
                mods[#mods + 1] = {
                    mod_id = e.mod_id,
                    workshop_id = wid,
                    enabled = e.enabled == true,
                    sha256 = non_empty_str(e.sha256, ''),
                    status = st,
                }
            end
        end
    end
    return mods
end

---Persist enabled_dlls.json via bridge (enforcing 64 KiB cap).
---@param entries DllModEntry[]
---@return boolean, string?
function M.save_dll_entries(entries)
    local bridge = get_bridge()
    if not bridge or type(bridge.DLL_List_Write) ~= 'function' then
        return false, 'no_bridge'
    end
    local payload, err = M.json_encode({ mods = M.as_array(serialize_dll_entries(entries)) })
    if not payload then
        return false, err or 'encode_failed'
    end
    if #payload > MAX_BYTES then
        return false, 'payload_too_large'
    end
    local ok, written = pcall(bridge.DLL_List_Write, payload)
    if not ok or written ~= true then
        return false, 'write_failed'
    end
    return true, nil
end

---Trigger the safest available restart flow after saving DLL changes.
---@param opts RestartOptions?
---@return 'stock_restart'|'steam_restart'|'quit_notice'
function M.request_restart(opts)
    local cfg = type(opts) == 'table' and opts or {}
    if type(cfg.stock_confirm_fn) == 'function' then
        local ok, restarted = pcall(cfg.stock_confirm_fn)
        if ok and restarted == true then
            return 'stock_restart'
        end
    end
    if cfg.is_test_kit == true then
        return 'quit_notice'
    end
    local bridge = get_bridge()
    if bridge and type(bridge.Request_Restart) == 'function' then
        local ok, restarted = pcall(bridge.Request_Restart)
        if ok and restarted == true then
            if type(cfg.quit_fn) == 'function' then
                pcall(cfg.quit_fn)
            end
            return 'steam_restart'
        end
    end
    return 'quit_notice'
end

---Clear Great War V2's own crash safety stop so built-in features retry on next launch.
---@return boolean, string?
function M.reset_core_crash_stop()
    local bridge = get_bridge()
    if not bridge or type(bridge.Core_Reset_Crash_Stop) ~= 'function' then
        return false, 'no_bridge'
    end
    local ok, cleared = pcall(bridge.Core_Reset_Crash_Stop)
    if not ok or cleared ~= true then
        return false, 'reset_failed'
    end
    return true, nil
end

---Invoke a bounded string hook registered by a loaded server DLL mod, if present.
---@param mod_id string
---@param hook_name string
---@param arg string?
---@return string?, string?
function M.call_mod_hook(mod_id, hook_name, arg)
    local bridge = get_bridge()
    if not bridge or type(bridge.Mod_Call) ~= 'function' then
        return nil, 'no_bridge'
    end
    local ok, res, err = pcall(bridge.Mod_Call, mod_id, hook_name, arg)
    if not ok then
        return nil, 'call_failed'
    end
    return res, err
end

return M
