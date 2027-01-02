-- Shared `"Server"` MapScript relay for Mod Settings (`ModSettings/MapRelay.lua`).
-- Stock `PGGame.Server_Send_Network_Message` delivers only to `"Server"` VMs (MapScript and
-- VictoryConditions), never to `"ServerAI"` AI VMs. This module binds `ModSettings.Server` at
-- script load (before `PG_Load`, without wrapping `Main_Common`), refreshes UI values from
-- `v2.ai_cheats` KV via `AICheatsBridge`, and forwards each changed setting once to the AI VM
-- via `PGServer.Send_AI_Function_Call` (`"ServerAI"`).
-- Strictly `player_only`-clean (zero direct engine bridge globals).

local Spec = require('ModSettings.Specs.V2_AICheatsSpec')
local Server = require('ModSettings.Server')
local Bridge = require('ModSettings.AICheatsBridge')
local CheatsData = require('V2.Mechanics.ai_cheatsData')
local CheatsRule = require('V2.Mechanics.ai_cheats')

local M = {}

local MOD_ID = CheatsData.mod_id
local META_NONCE = 'relay_nonce'
local META_SEQ = 'relay_kv_seq'
local NO_ADDON_SUBTITLE = 'Changes here do not carry over between the campaign map and battles. '
    .. 'Install the Great War V2 add-on for that.'

local function is_return_pending(vstate)
    return not vstate.return_synced and Bridge.is_tactical_return_active(vstate)
end

local function should_accept_strategic_kv(dec, tactical_ret)
    local saved_nonce = tonumber(Server.get_meta(META_NONCE))
    local saved_seq = tonumber(Server.get_meta(META_SEQ)) or -1
    if saved_nonce ~= nil and saved_nonce > 0 then
        if not tactical_ret then
            return false
        end
        if dec.src ~= 'T' and dec.src ~= 'S' then
            return false
        end
        if (dec.campaign_nonce or 0) ~= saved_nonce then
            return false
        end
        return (dec.kv_seq or 0) > saved_seq
    end
    if dec.src == 'T' then
        return tactical_ret
    end
    return dec.src == 'S'
end

local function should_accept_kv(mode, dec, tactical_ret)
    if mode == 'tactical' then
        return dec.src == 'S' or dec.src == 'T'
    end
    return should_accept_strategic_kv(dec, tactical_ret)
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
    if mode == 'tactical' and vstate.tactical_synced then
        return false
    end
    local tactical_ret = mode == 'strategic' and is_return_pending(vstate)
    local dec = Bridge.read_kv_packet(vstate)
    if mode == 'tactical' then
        vstate.tactical_synced = true
    elseif tactical_ret then
        vstate.pending_tactical_return = false
        vstate.return_synced = true
    end
    if type(dec) ~= 'table' or not should_accept_kv(mode, dec, tactical_ret) then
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

---Ask the strategic AI VM to re-publish its saved campaign cheats into KV after a manual load.
---@param mode 'strategic'|'tactical'
---@param get_ai_player fun(): any
---@param ai_func_name string
---@param vstate table
---@return boolean
function M.request_ai_sync(mode, get_ai_player, ai_func_name, vstate)
    if mode ~= 'strategic' or type(vstate) ~= 'table' or is_return_pending(vstate) then
        return false
    end
    return forward_to_ai(get_ai_player, ai_func_name, '__sync__', true)
end

---@param kv_available boolean
---@return ModSettingsSpec
local function build_effective_spec(kv_available)
    if kv_available then
        return Spec
    end
    return {
        mod_id = Spec.mod_id,
        title = Spec.title,
        subtitle = NO_ADDON_SUBTITLE,
        version = Spec.version,
        order = Spec.order,
        settings = Spec.settings,
    }
end

local function ensure_spec_registered(vstate)
    local kv_avail = Bridge.is_kv_available(vstate)
    if Server.get(MOD_ID, 'gold_bonus') == nil or vstate.registered_kv_avail ~= kv_avail then
        Server.register(build_effective_spec(kv_avail))
        vstate.registered_kv_avail = kv_avail
    end
end

local function handle_sync_request(mode, get_ai_player, ai_func_name, vstate)
    local synced = M.sync_from_kv(mode, vstate)
    if
        mode == 'strategic'
        and not synced
        and not is_return_pending(vstate)
        and Bridge.is_kv_available(vstate)
        and Server.get_meta(META_NONCE) ~= nil
        and Bridge.read_kv_packet(vstate) == nil
    then
        M.request_ai_sync(mode, get_ai_player, ai_func_name, vstate)
    end
end

local function bind_relay_listeners(mode, get_ai_player, ai_func_name, vstate)
    if not vstate.before_bound then
        vstate.before_bound = true
        Server.on_before_dispatch(function(msg)
            if mode == 'strategic' and msg == 'V2_STAR_RECOVERY_REQ' then
                local ok_p, ai_player = pcall(get_ai_player)
                if
                    ok_p
                    and ai_player ~= nil
                    and type(PGServer) == 'table'
                    and type(PGServer.Send_AI_Function_Call) == 'function'
                then
                    pcall(PGServer.Send_AI_Function_Call, ai_player, 'V2_StarRecovery_Sync', '')
                end
                return
            end
            ensure_spec_registered(vstate)
            if msg == 'MODSETTINGS_REQUEST_SYNC' then
                handle_sync_request(mode, get_ai_player, ai_func_name, vstate)
            elseif msg == 'MODSETTINGS_SET' then
                local need_sync
                if mode == 'tactical' then
                    need_sync = not vstate.tactical_synced
                else
                    need_sync = Server.get_meta(META_NONCE) == nil or is_return_pending(vstate)
                end
                if need_sync then
                    M.sync_from_kv(mode, vstate)
                end
            end
        end)
    end
    Bridge.bind_each_setting(Server, vstate, function(key, new_val)
        if vstate.replaying or not Server.is_primary() then
            return
        end
        forward_to_ai(get_ai_player, ai_func_name, key, new_val)
    end)
end

---Bind `ModSettings.Server` network reception at script load (before `PG_Load`) and forward
---each changed AI Cheat setting once to the AI VM via `PGServer.Send_AI_Function_Call`.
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
    Server.init()
    bind_relay_listeners(mode, get_ai_player, ai_func_name, vstate)
    return true
end

return M
