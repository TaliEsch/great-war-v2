local Registry = require('ModSettings.Registry')
local ModStore = require('ModSettings.ModStore')

---@class ModSettingsServer
local M = {}

---@type table<string, table<string, fun(mod_id: string, key: string, new_val: any, old_val: any)[]>>
local local_listeners = {}
local net_bound = false
local persisted_loaded = false
---@type table<string, table<string, any>>
local persisted_mods = {}

-- Keep _G.ModSettingsServer strictly plain serializable data (no PGGame or closures) for SaveLoad.lua.
---@return ModSettingsRegistry
local function get_registry()
    if type(ModSettingsServer) ~= 'table' then
        ModSettingsServer = { mods = {}, values = {}, order = {}, handler_id = 0 }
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
    return {
        mods = ModSettingsServer.mods,
        values = ModSettingsServer.values,
        order = ModSettingsServer.order,
        listeners = local_listeners,
    }
end

---@param mod_id string
---@param key string
---@param raw_val any
local function notify_local_only(mod_id, key, raw_val)
    local by_mod = local_listeners[mod_id]
    local list = by_mod and by_mod[key]
    if not list or #list == 0 then
        return
    end
    local reg = get_registry()
    local next_val, changed, old_val = Registry.preview_set(reg, mod_id, key, raw_val)
    if not changed then
        return
    end
    for i = 1, #list do
        pcall(list[i], mod_id, key, next_val, old_val)
    end
end

---@param my_id integer
---@param msg any
---@param param any
local function handle_network_message(my_id, msg, param)
    local is_primary = type(ModSettingsServer) == 'table' and ModSettingsServer.handler_id == my_id
    if msg == 'MODSETTINGS_REQUEST_SYNC' then
        if is_primary then
            M.sync_all()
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
        notify_local_only(mod_id, key, raw_val)
        return
    end
    local reg = get_registry()
    local val, _, clamped = Registry.set(reg, mod_id, key, raw_val)
    if val == nil then
        return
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
    if net_bound or not (PGGame and type(PGGame.Register_Network_Message_Handler) == 'function') then
        return
    end
    get_registry()
    local next_id = (tonumber(ModSettingsServer.handler_id) or 0) + 1
    ModSettingsServer.handler_id = next_id
    net_bound = true
    PGGame.Register_Network_Message_Handler(function(msg, param)
        handle_network_message(next_id, msg, param)
    end)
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

---Reset server registry state (used by offline tests).
function M._reset_for_test()
    local_listeners = {}
    net_bound = false
    persisted_loaded = false
    persisted_mods = {}
    ModSettingsServer = nil
end

return M
