local Registry = require('ModSettings.Registry')
local ModStore = require('ModSettings.ModStore')

---@class ModSettingsServer
local M = {}

---@type table<string, table<string, fun(mod_id: string, key: string, new_val: any, old_val: any)[]>>
local local_listeners = {}
---@type (fun(msg: string, param: any))[]
local before_dispatch_hooks = {}
local net_bound = false
local bound_registry_tbl = nil
local bound_vm_tag = nil
local bound_handler_id = 0
local persisted_loaded = false
local local_notified_seq = 0
---@type table<string, table<string, any>>
local persisted_mods = {}

-- Keep _G.ModSettingsServer strictly plain serializable data (no PGGame or closures) for SaveLoad.lua.
---@return ModSettingsRegistry
local function get_registry()
    if type(ModSettingsServer) ~= 'table' then
        ModSettingsServer = { mods = {}, values = {}, order = {}, handler_id = 0, dispatch_seq = 0 }
    end
    if type(ModSettingsServer.mods) ~= 'table' then
        ModSettingsServer.mods = {}
    end
    if type(ModSettingsServer.values) ~= 'table' then
        ModSettingsServer.values = {}
    end
    if type(ModSettingsServer.order) ~= 'table' then
        ModSettingsServer.order = {}
    end
    if type(ModSettingsServer.dispatch_seq) ~= 'number' then
        ModSettingsServer.dispatch_seq = 0
    end
    if type(ModSettingsServer.meta) ~= 'table' then
        ModSettingsServer.meta = {}
    end
    return {
        mods = ModSettingsServer.mods,
        values = ModSettingsServer.values,
        order = ModSettingsServer.order,
        listeners = local_listeners,
    }
end

---@param list fun(mod_id: string, key: string, new_val: any, old_val: any)[]
---@param mod_id string
---@param key string
---@param next_val any
---@param old_val any
local function fire_listener_list(list, mod_id, key, next_val, old_val)
    for i = 1, #list do
        pcall(list[i], mod_id, key, next_val, old_val)
    end
end

---@param mod_id string
---@param key string
---@param param any
---@return table?
local function matching_last_change(mod_id, key, param)
    local lc = type(ModSettingsServer) == 'table' and ModSettingsServer.last_change or nil
    if
        type(lc) == 'table'
        and type(lc.seq) == 'number'
        and lc.seq > local_notified_seq
        and lc.mod_id == mod_id
        and lc.key == key
        and lc.raw_param == param
    then
        return lc
    end
    return nil
end

---@param mod_id string
---@param key string
---@param raw_val any
---@param param any
local function notify_local_only(mod_id, key, raw_val, param)
    local by_mod = local_listeners[mod_id]
    local list = by_mod and by_mod[key]
    if not list or #list == 0 then
        return
    end
    -- Order-independent across multiple Server instances (FIFO or LIFO/rebind): if primary already
    -- ran for this dispatch, replay its recorded (new_val, old_val); otherwise preview pre-mutation.
    local lc = matching_last_change(mod_id, key, param)
    if lc ~= nil then
        local_notified_seq = lc.seq
        fire_listener_list(list, mod_id, key, lc.new_val, lc.old_val)
        return
    end
    local reg = get_registry()
    local next_val, changed, old_val = Registry.preview_set(reg, mod_id, key, raw_val)
    if not changed then
        return
    end
    local_notified_seq = ModSettingsServer.dispatch_seq + 1
    fire_listener_list(list, mod_id, key, next_val, old_val)
end

---@param mod_id string
---@param key string
---@param raw_val any
---@param param any
local function apply_primary_set(mod_id, key, raw_val, param)
    local reg = get_registry()
    local old_val = Registry.get(reg, mod_id, key)
    local val, changed, clamped = Registry.set(reg, mod_id, key, raw_val)
    if val == nil then
        return
    end
    if changed then
        local seq = ModSettingsServer.dispatch_seq + 1
        ModSettingsServer.dispatch_seq = seq
        ModSettingsServer.last_change = {
            seq = seq,
            mod_id = mod_id,
            key = key,
            raw_param = param,
            new_val = val,
            old_val = old_val,
        }
        local_notified_seq = seq
    end
    if clamped then
        print(
            '[ModSettings] srv clamp mod='
                .. mod_id
                .. ' key='
                .. key
                .. ' in='
                .. tostring(raw_val)
                .. ' out='
                .. tostring(val)
        )
    end
    print('[ModSettings] srv set mod=' .. mod_id .. ' key=' .. key .. ' val=' .. tostring(val))
    if ModStore.has_bridge() then
        ModStore.save_settings(reg)
    end
end

---@param my_id integer
local function ensure_live_primary(my_id)
    get_registry()
    if ModSettingsServer ~= bound_registry_tbl then
        -- PG_Load replaced _G.ModSettingsServer with deserialized data; claim primary once per live VM.
        local claim_tag = tostring(bound_vm_tag) .. ':' .. tostring(ModSettingsServer)
        if ModSettingsServer.vm_claim_tag ~= claim_tag then
            local seq = tonumber(ModSettingsServer.dispatch_seq) or 0
            ModSettingsServer.vm_claim_tag = claim_tag
            ModSettingsServer.vm_claim_seq = seq
            ModSettingsServer.handler_id = my_id
            local_notified_seq = seq
        else
            local_notified_seq = tonumber(ModSettingsServer.vm_claim_seq) or 0
        end
        bound_registry_tbl = ModSettingsServer
    end
end

---@param msg any
---@param param any
local function run_before_dispatch(msg, param)
    for i = 1, #before_dispatch_hooks do
        pcall(before_dispatch_hooks[i], msg, param)
    end
end

---@param my_id integer
---@param msg any
---@param param any
local function handle_network_message(my_id, msg, param)
    ensure_live_primary(my_id)
    local is_primary = type(ModSettingsServer) == 'table' and ModSettingsServer.handler_id == my_id
    if msg == 'MODSETTINGS_REQUEST_SYNC' then
        if is_primary then
            run_before_dispatch(msg, param)
            M.sync_all()
        end
        return
    end
    if msg == 'V2_STAR_RECOVERY_REQ' then
        if is_primary then
            run_before_dispatch(msg, param)
        end
        return
    end
    if msg ~= 'MODSETTINGS_SET' then
        return
    end
    local mod_id, key, raw_val = Registry.decode_set(param)
    if not mod_id or not key then
        return
    end
    if not is_primary then
        run_before_dispatch(msg, param)
        notify_local_only(mod_id, key, raw_val, param)
        return
    end
    run_before_dispatch(msg, param)
    apply_primary_set(mod_id, key, raw_val, param)
end

---@param reg ModSettingsRegistry
---@param mod_id string
local function apply_persisted_settings(reg, mod_id)
    if not ModStore.has_bridge() then
        return
    end
    if not persisted_loaded then
        local _, saved = ModStore.load_settings(reg)
        persisted_mods = saved or {}
        persisted_loaded = true
        return
    end
    local kv = persisted_mods[mod_id]
    if type(kv) ~= 'table' then
        return
    end
    for key, val in pairs(kv) do
        if type(key) == 'string' then
            Registry.set(reg, mod_id, key, val)
        end
    end
end

---@param reg ModSettingsRegistry
---@param rec ModSettingsRecord
local function sync_record_values(reg, rec)
    if not (PGGame and type(PGGame.Client_Send_Network_Message) == 'function') then
        return
    end
    for s = 1, #rec.settings do
        local key = rec.settings[s].key
        local cur = Registry.get(reg, rec.mod_id, key)
        local set_payload = cur ~= nil and Registry.encode_set(rec.mod_id, key, cur) or nil
        if set_payload then
            PGGame.Client_Send_Network_Message(true, 'MODSETTINGS_SYNC_VALUE', set_payload)
        end
    end
end

---Ensure the server network handler is bound once for the live PGGame instance.
function M.init()
    if not (PGGame and type(PGGame.Register_Network_Message_Handler) == 'function') then
        return
    end
    if net_bound then
        ensure_live_primary(bound_handler_id)
        return
    end
    get_registry()
    bound_registry_tbl = ModSettingsServer
    bound_vm_tag = tostring(ModSettingsServer)
    local_notified_seq = tonumber(ModSettingsServer.dispatch_seq) or 0
    local next_id = (tonumber(ModSettingsServer.handler_id) or 0) + 1
    ModSettingsServer.handler_id = next_id
    bound_handler_id = next_id
    net_bound = true
    PGGame.Register_Network_Message_Handler(function(msg, param)
        handle_network_message(next_id, msg, param)
    end)
end

---Register a hook invoked before handling `MODSETTINGS_REQUEST_SYNC` or `MODSETTINGS_SET`.
---@param fn fun(msg: string, param: any)
function M.on_before_dispatch(fn)
    if type(fn) ~= 'function' then
        return
    end
    for i = 1, #before_dispatch_hooks do
        if before_dispatch_hooks[i] == fn then
            return
        end
    end
    before_dispatch_hooks[#before_dispatch_hooks + 1] = fn
end

---Idempotently ensure the server network handler is bound on live session start or save load.
function M.rebind()
    M.init()
end

---@param spec ModSettingsSpec
---@return boolean, string
function M.register(spec)
    M.init()
    local reg = get_registry()
    local ok, res = Registry.register(reg, spec)
    if not ok then
        return false, res
    end
    ModSettingsServer.order = reg.order
    apply_persisted_settings(reg, res)
    print('[ModSettings] srv register mod=' .. res)
    local payload = Registry.encode_spec(spec)
    if payload and PGGame and type(PGGame.Client_Send_Network_Message) == 'function' then
        PGGame.Client_Send_Network_Message(true, 'MODSETTINGS_REGISTER', payload)
        local rec = reg.mods[res]
        if rec and ModStore.has_bridge() then
            sync_record_values(reg, rec)
        end
    end
    return true, res
end

---@param mod_id string
---@param key string
---@return boolean|number|string|nil
function M.get(mod_id, key)
    return Registry.get(get_registry(), mod_id, key)
end

---@param mod_id string
---@param key string
---@param val any
---@return boolean|number|string|nil, boolean, boolean
function M.set(mod_id, key, val)
    local reg = get_registry()
    local next_val, changed, clamped = Registry.set(reg, mod_id, key, val)
    if next_val ~= nil and ModStore.has_bridge() then
        ModStore.save_settings(reg)
    end
    return next_val, changed, clamped
end

---Set a server value in memory without writing the shared ModStore JSON (used on campaign save reload).
---@param mod_id string
---@param key string
---@param val any
---@return boolean|number|string|nil, boolean, boolean
function M.set_local(mod_id, key, val)
    return Registry.set(get_registry(), mod_id, key, val)
end

---@param mod_id string
---@param key string
---@param fn fun(mod_id: string, key: string, new_val: any, old_val: any)
---@return boolean
function M.on_change(mod_id, key, fn)
    return Registry.on_change(get_registry(), mod_id, key, fn)
end

---Broadcast all registered specs and their current server values to the client UI.
function M.sync_all()
    if not (PGGame and type(PGGame.Client_Send_Network_Message) == 'function') then
        return
    end
    local reg = get_registry()
    local list = Registry.list(reg)
    for i = 1, #list do
        local rec = list[i]
        local payload = Registry.encode_spec(rec)
        if payload then
            PGGame.Client_Send_Network_Message(true, 'MODSETTINGS_REGISTER', payload)
        end
        sync_record_values(reg, rec)
    end
end

---@return table<string, boolean|number|string>
local function get_meta_table()
    get_registry()
    return ModSettingsServer.meta
end

---Read a plain primitive metadata value persisted inside `ModSettingsServer.meta`.
---@param key string
---@return boolean|number|string|nil
function M.get_meta(key)
    if type(key) ~= 'string' then
        return nil
    end
    local meta = get_meta_table()
    return meta[key]
end

---Store a plain primitive metadata value inside `ModSettingsServer.meta` (PG_Save-safe).
---@param key string
---@param val boolean|number|string|nil
---@return boolean
function M.set_meta(key, val)
    if type(key) ~= 'string' then
        return false
    end
    local vt = type(val)
    if val ~= nil and vt ~= 'boolean' and vt ~= 'number' and vt ~= 'string' then
        return false
    end
    local meta = get_meta_table()
    meta[key] = val
    return true
end

---Report whether this Server module instance is the active primary handler in this VM.
---@return boolean
function M.is_primary()
    return net_bound and type(ModSettingsServer) == 'table' and ModSettingsServer.handler_id == bound_handler_id
end

---Reset server registry state (used by offline tests).
function M._reset_for_test()
    local_listeners = {}
    before_dispatch_hooks = {}
    net_bound = false
    bound_registry_tbl = nil
    bound_vm_tag = nil
    bound_handler_id = 0
    persisted_loaded = false
    local_notified_seq = 0
    persisted_mods = {}
    ModSettingsServer = nil
end

return M
