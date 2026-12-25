local Registry = require('ModSettings.Registry')

---@class ModSettingsServer
local M = {}

local server_reg = Registry.new()
local handler_bound = false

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
    local val, _, clamped = Registry.set(server_reg, mod_id, key, raw_val)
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

---Ensure the server network message handler is bound once.
function M.init()
    if handler_bound then
        return
    end
    if PGGame and type(PGGame.Register_Network_Message_Handler) == 'function' then
        PGGame.Register_Network_Message_Handler(on_network_message)
        handler_bound = true
    end
end

---@param spec ModSettingsSpec
---@return boolean, string
function M.register(spec)
    M.init()
    local ok, res = Registry.register(server_reg, spec)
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
    return Registry.get(server_reg, mod_id, key)
end

---@param mod_id string
---@param key string
---@param fn fun(mod_id: string, key: string, new_val: any, old_val: any)
---@return boolean
function M.on_change(mod_id, key, fn)
    return Registry.on_change(server_reg, mod_id, key, fn)
end

---Broadcast all currently registered specs to the client UI.
function M.sync_all()
    if not (PGGame and type(PGGame.Client_Send_Network_Message) == 'function') then
        return
    end
    local list = Registry.list(server_reg)
    for i = 1, #list do
        local payload = Registry.encode_spec(list[i])
        if payload then
            PGGame.Client_Send_Network_Message(true, 'MODSETTINGS_REGISTER', payload)
        end
    end
end

---Reset server registry state (used by offline tests).
function M._reset_for_test()
    server_reg = Registry.new()
    handler_bound = false
end

return M
