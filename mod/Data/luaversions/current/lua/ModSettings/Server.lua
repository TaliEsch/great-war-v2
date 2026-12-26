local Registry = require('ModSettings.Registry')

---@class ModSettingsServerStore
---@field reg ModSettingsRegistry
---@field bound_pg any

---@class ModSettingsServer
local M = {}

---@type ModSettingsServerStore?
local fallback_store = nil

-- Store server state on a shared VM global because Sandbox:restricted_require re-runs files without caching.
---@return ModSettingsServerStore
local function get_store()
    if type(ModSettingsServer) == 'table' and type(ModSettingsServer._store) == 'table' then
        return ModSettingsServer._store
    end
    if fallback_store == nil then
        fallback_store = {
            reg = Registry.new(),
            bound_pg = nil,
        }
    end
    if type(ModSettingsServer) ~= 'table' then
        ModSettingsServer = { _store = fallback_store }
    else
        ModSettingsServer._store = fallback_store
    end
    return fallback_store
end

---@param msg any
---@param param any
local function on_network_message(msg, param)
    if msg == 'MODSETTINGS_REQUEST_SYNC' then
        M.sync_all()
        return
    end
    if msg ~= 'MODSETTINGS_SET' then
        return
    end
    local mod_id, key, raw_val = Registry.decode_set(param)
    if not mod_id or not key then
        return
    end
    local store = get_store()
    local val, _, clamped = Registry.set(store.reg, mod_id, key, raw_val)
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
end

---Ensure the server network handler is bound for the live PGGame instance (re-binding safely after save/load).
---@param force boolean?
function M.init(force)
    local store = get_store()
    if not (PGGame and type(PGGame.Register_Network_Message_Handler) == 'function') then
        return
    end
    -- PGGame network handlers are not persisted in saves; re-register when forced (Main_Common) or PGGame changes.
    if not force and store.bound_pg == PGGame then
        return
    end
    PGGame.Register_Network_Message_Handler(on_network_message)
    store.bound_pg = PGGame
end

---Re-bind the network handler on live session start/load (call from Main_Common).
function M.rebind()
    M.init(true)
end

---@param spec ModSettingsSpec
---@return boolean, string
function M.register(spec)
    M.init(false)
    local store = get_store()
    local ok, res = Registry.register(store.reg, spec)
    if not ok then
        return false, res
    end
    print('[ModSettings] srv register mod=' .. res)
    local payload = Registry.encode_spec(spec)
    if payload and PGGame and type(PGGame.Client_Send_Network_Message) == 'function' then
        PGGame.Client_Send_Network_Message(true, 'MODSETTINGS_REGISTER', payload)
    end
    return true, res
end

---@param mod_id string
---@param key string
---@return boolean|number|string|nil
function M.get(mod_id, key)
    return Registry.get(get_store().reg, mod_id, key)
end

---@param mod_id string
---@param key string
---@param val any
---@return boolean|number|string|nil, boolean, boolean
function M.set(mod_id, key, val)
    return Registry.set(get_store().reg, mod_id, key, val)
end

---@param mod_id string
---@param key string
---@param fn fun(mod_id: string, key: string, new_val: any, old_val: any)
---@return boolean
function M.on_change(mod_id, key, fn)
    return Registry.on_change(get_store().reg, mod_id, key, fn)
end

---Broadcast all registered specs and their current server values to the client UI.
function M.sync_all()
    if not (PGGame and type(PGGame.Client_Send_Network_Message) == 'function') then
        return
    end
    local store = get_store()
    local list = Registry.list(store.reg)
    for i = 1, #list do
        local rec = list[i]
        local payload = Registry.encode_spec(rec)
        if payload then
            PGGame.Client_Send_Network_Message(true, 'MODSETTINGS_REGISTER', payload)
        end
        for s = 1, #rec.settings do
            local key = rec.settings[s].key
            local cur = Registry.get(store.reg, rec.mod_id, key)
            local set_payload = cur ~= nil and Registry.encode_set(rec.mod_id, key, cur) or nil
            if set_payload then
                PGGame.Client_Send_Network_Message(true, 'MODSETTINGS_SYNC_VALUE', set_payload)
            end
        end
    end
end

---Reset server registry state (used by offline tests).
function M._reset_for_test()
    fallback_store = nil
    ModSettingsServer = nil
end

return M
