-- Shared `"Server"` MapScript relay for Mod Settings (`ModSettings/MapRelay.lua`).
-- Stock `PGGame.Server_Send_Network_Message` delivers only to `"Server"` VMs (MapScript and
-- VictoryConditions), never to `"ServerAI"` AI VMs. This module binds `ModSettings.Server` inside
-- a `"Server"` MapScript, refreshes UI values from `v2.ai_cheats` KV via `AICheatsBridge`, and
-- forwards each changed setting once to the AI VM via `PGServer.Send_AI_Function_Call` (`"ServerAI"`).
-- Strictly `player_only`-clean (zero direct `V2Engine` globals).

local Spec = require('ModSettings.Specs.V2_AICheatsSpec')
local Server = require('ModSettings.Server')
local Bridge = require('ModSettings.AICheatsBridge')
local CheatsData = require('V2.Mechanics.ai_cheatsData')
local CheatsRule = require('V2.Mechanics.ai_cheats')

local M = {}

local MOD_ID = CheatsData.mod_id
local META_NONCE = 'relay_nonce'
local META_SEQ = 'relay_kv_seq'

local function should_accept_strategic_kv(dec, vstate)
    local tactical_ret = Bridge.is_tactical_return_active(vstate)
    if dec.src == 'T' and not tactical_ret then
        return false
    end
    local saved_nonce = tonumber(Server.get_meta(META_NONCE))
    local saved_seq = tonumber(Server.get_meta(META_SEQ)) or -1
    if saved_nonce ~= nil and saved_nonce > 0 then
        if (dec.campaign_nonce or 0) ~= saved_nonce then
            return false
        end
        return (dec.kv_seq or 0) > saved_seq
    end
    return dec.src == 'S' or (dec.src == 'T' and tactical_ret)
end

local function should_accept_tactical_kv(dec)
    if dec.src ~= 'S' and dec.src ~= 'T' then
        return false
    end
    local saved_nonce = tonumber(Server.get_meta(META_NONCE))
    local saved_seq = tonumber(Server.get_meta(META_SEQ)) or -1
    if saved_nonce == nil then
        return true
    end
    return (dec.kv_seq or 0) > saved_seq
end

local function replay_kv_values(vals, vstate)
    if type(vals) ~= 'table' then
        return
    end
    vstate.replaying = true
    local keys = CheatsRule.ordered_keys()
    for i = 1, #keys do
        local k = keys[i]
        if vals[k] ~= nil then
            Server.set_local(MOD_ID, k, vals[k])
        end
    end
    vstate.replaying = false
end

---Refresh `ModSettings.Server` values from `v2.ai_cheats` KV when authorized for `mode`.
---@param mode 'strategic'|'tactical'
---@param vstate table
---@return boolean
function M.sync_from_kv(mode, vstate)
    if type(vstate) ~= 'table' then
        return false
    end
    local dec = Bridge.read_kv_packet(vstate)
    if type(dec) ~= 'table' then
        return false
    end
    local ok
    if mode == 'tactical' then
        ok = should_accept_tactical_kv(dec)
    else
        ok = should_accept_strategic_kv(dec, vstate)
    end
    if not ok then
        return false
    end
    replay_kv_values(dec.values, vstate)
    if type(dec.campaign_nonce) == 'number' and dec.campaign_nonce > 0 then
        Server.set_meta(META_NONCE, dec.campaign_nonce)
    end
    Server.set_meta(META_SEQ, dec.kv_seq or 0)
    return true
end

local function forward_to_ai(get_ai_player, ai_func_name, key, new_val)
    if type(key) ~= 'string' or new_val == nil then
        return false
    end
    local ok_p, ai_player = pcall(get_ai_player)
    if not ok_p or ai_player == nil then
        return false
    end
    if type(PGServer) == 'table' and type(PGServer.Send_AI_Function_Call) == 'function' then
        local ok_send = pcall(PGServer.Send_AI_Function_Call, ai_player, ai_func_name, key, new_val)
        return ok_send == true
    end
    return false
end

local function bind_relay_listeners(mode, get_ai_player, ai_func_name, vstate)
    if not vstate.before_bound then
        vstate.before_bound = true
        Server.on_before_dispatch(function(msg)
            if msg == 'MODSETTINGS_REQUEST_SYNC' then
                M.sync_from_kv(mode, vstate)
            elseif msg == 'MODSETTINGS_SET' then
                local need_sync = Server.get_meta(META_NONCE) == nil
                    or (mode == 'strategic' and Bridge.is_tactical_return_active(vstate))
                if need_sync then
                    M.sync_from_kv(mode, vstate)
                end
            end
        end)
    end
    if vstate.listeners_bound then
        return
    end
    vstate.listeners_bound = true
    local keys = CheatsRule.ordered_keys()
    for i = 1, #keys do
        local k = keys[i]
        Server.on_change(MOD_ID, k, function(_, key, new_val)
            if vstate.replaying or not Server.is_primary() then
                return
            end
            forward_to_ai(get_ai_player, ai_func_name, key, new_val)
        end)
    end
end

---Bind `ModSettings.Server` in this `"Server"` MapScript VM and forward AI Cheat updates once per click.
---@param mode 'strategic'|'tactical'
---@param get_ai_player fun(): any
---@param ai_func_name string
---@param vstate table
---@return boolean
function M.attach(mode, get_ai_player, ai_func_name, vstate)
    if (mode ~= 'strategic' and mode ~= 'tactical') or type(vstate) ~= 'table' then
        return false
    end
    if type(get_ai_player) ~= 'function' or type(ai_func_name) ~= 'string' or #ai_func_name == 0 then
        return false
    end
    if mode == 'strategic' then
        Bridge.latch_tactical_return(vstate)
    end
    if not vstate.registered or Server.get(MOD_ID, 'gold_bonus') == nil then
        Server.register(Spec)
        vstate.registered = true
    else
        Server.rebind()
    end
    bind_relay_listeners(mode, get_ai_player, ai_func_name, vstate)
    M.sync_from_kv(mode, vstate)
    return true
end

---Wrap an existing `Main_Common` callback so prior stock/V2 logic runs unchanged before relay attachment.
---@param prev_fn (fun(...: any): any)?
---@param mode 'strategic'|'tactical'
---@param get_ai_player fun(): any
---@param ai_func_name string
---@param vstate table
---@return fun(...: any): any
function M.wrap_main_common(prev_fn, mode, get_ai_player, ai_func_name, vstate)
    return function(...)
        local res
        if type(prev_fn) == 'function' then
            res = prev_fn(...)
        end
        M.attach(mode, get_ai_player, ai_func_name, vstate)
        return res
    end
end

return M
