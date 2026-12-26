-- Isolated AI Cheats runtime bridge (`ModSettings/AICheatsBridge.lua`).
-- Owns ALL Misc.GetDifficulty, ModSettings.Server, optional injected KV handoff, and
-- PGServer cheat mutations so `AI/` and `V2/Mechanics/enemy_commander*.lua` remain 100%
-- free of difficulty reads and engine mutation globals.
-- Stock GameConstants.xml stays untouched: on `'preset'` nothing acts, and failure of
-- this bridge leaves stock Hard/VeryHard behavior 100% intact.
-- Strictly `player_only`-clean (zero direct engine bridge globals).
-- Foundation scope: Strategic/UI/XML/Tactical-hook wiring; per-campaign Tactical KV
-- handoff via `set_kv_bridge` and `ModConfig.xml`/`player_front.py` XML wiring land
-- in the post-P232 DLL/packaging integration follow-up.

local Spec = require('ModSettings.Specs.V2_AICheatsSpec')
local Server = require('ModSettings.Server')
local CheatsData = require('V2.Mechanics.ai_cheatsData')
local CheatsRule = require('V2.Mechanics.ai_cheats')

local M = {}

local MOD_ID = CheatsData.mod_id
local KV_KEY = CheatsData.kv_key

---@type {get?: (fun(key: string): string?), set?: (fun(key: string, val: string): boolean?)}?
local default_kv_bridge = nil

---Inject or clear an optional cross-VM KV bridge `{ get = fn, set = fn }`.
---Pass `vstate` (or pass `kv_bridge` directly to `sync_strategic`/`init_tactical`) so the bridge
---survives build-17044257's non-caching `Sandbox:restricted_require`.
---@param bridge table?
---@param vstate table?
function M.set_kv_bridge(bridge, vstate)
    local valid = type(bridge) == 'table' and bridge or nil
    if type(vstate) == 'table' then
        vstate.kv_bridge = valid
    else
        default_kv_bridge = valid
    end
end

local function active_kv_bridge(vstate)
    local br = type(vstate) == 'table' and vstate.kv_bridge or nil
    if type(br) == 'table' then
        return br
    end
    return default_kv_bridge
end

local function read_difficulty()
    if type(Misc) ~= 'table' or type(Misc.GetDifficulty) ~= 'function' then
        return 2
    end
    local ok, diff = pcall(Misc.GetDifficulty, 0)
    if ok and type(diff) == 'number' then
        local n = math.floor(diff)
        if n >= 0 and n <= 4 then
            return n
        end
    end
    return 2
end

local function kv_write(vstate, pkt)
    local br = active_kv_bridge(vstate)
    if type(br) ~= 'table' or type(br.set) ~= 'function' or type(pkt) ~= 'string' then
        return false
    end
    local ok, res = pcall(br.set, KV_KEY, pkt)
    return ok and res == true
end

local function kv_read(vstate)
    local br = active_kv_bridge(vstate)
    if type(br) ~= 'table' or type(br.get) ~= 'function' then
        return nil
    end
    local ok, raw = pcall(br.get, KV_KEY)
    if ok and type(raw) == 'string' then
        return raw
    end
    return nil
end

local function get_cheat_slot(root)
    local slot = type(root) == 'table' and type(root.slots) == 'table' and root.slots.ai_cheats or nil
    if type(slot) == 'table' and slot.disabled ~= true and type(slot.data) == 'table' then
        return slot.data
    end
    return nil
end

local function read_server_values()
    local vals = {}
    local keys = CheatsRule.ordered_keys()
    for i = 1, #keys do
        local k = keys[i]
        local v = Server.get(MOD_ID, k)
        vals[k] = v ~= nil and v or CheatsData.defaults[k]
    end
    return vals
end

local function push_saved_to_server(saved_vals)
    if type(saved_vals) ~= 'table' then
        return
    end
    local keys = CheatsRule.ordered_keys()
    for i = 1, #keys do
        local k = keys[i]
        if saved_vals[k] ~= nil then
            Server.set_local(MOD_ID, k, saved_vals[k])
        end
    end
    Server.sync_all()
end

local function can_patch_attr()
    return type(PGGame) == 'table'
        and type(PGGame.Get_Object_Attribute_Value) == 'function'
        and type(PGServer) == 'table'
        and type(PGServer.Set_Object_Attribute) == 'function'
end

local GOLD_ATTR = {
    attr = 'StrategicResourcesPerTurn',
    orig_key = 'orig_gold',
    last_key = 'last_gold_target',
    slot_key = 'applied_gold_delta',
    payload_key = 'gold_delta',
    round_int = true,
}

local SUPPLY_ATTR = {
    attr = 'ResourceToSupplyConversionRate',
    orig_key = 'orig_supply_rate',
    last_key = 'last_supply_target',
    slot_key = 'applied_supply_delta',
    payload_key = 'supply_delta',
    round_int = false,
}

local function saved_applied_delta(root, slot_key)
    local slot = get_cheat_slot(root)
    local v = type(slot) == 'table' and slot[slot_key] or nil
    return (type(v) == 'number' and v > 0) and v or 1.0
end

local function read_orig_attr(ai_player, vstate, spec, prev_delta)
    local ok_r, cur = pcall(PGGame.Get_Object_Attribute_Value, ai_player, spec.attr)
    if not ok_r or type(cur) ~= 'number' or cur <= 0 then
        return nil
    end
    local last = vstate[spec.last_key]
    if vstate[spec.orig_key] ~= nil and type(last) == 'number' and math.abs(cur - last) < 1e-4 then
        return vstate[spec.orig_key]
    end
    local orig = cur / (prev_delta > 0 and prev_delta or 1.0)
    vstate[spec.orig_key] = orig
    return orig
end

local function apply_attr_delta(rt, root, ai_player, delta, vstate, spec)
    if ai_player == nil or not can_patch_attr() then
        return
    end
    local want = type(delta) == 'number' and delta or 1.0
    local prev = saved_applied_delta(root, spec.slot_key)
    if math.abs(want - prev) < 1e-6 then
        return
    end
    local orig = read_orig_attr(ai_player, vstate, spec, prev)
    if orig == nil then
        return
    end
    local target = orig * want
    if spec.round_int then
        target = math.floor(target + 0.5)
    end
    if pcall(PGServer.Set_Object_Attribute, ai_player, spec.attr, target) then
        vstate[spec.last_key] = target
        local payload = {}
        payload[spec.payload_key] = want
        rt.core.dispatch(rt, root, { kind = 'cheat_applied', round = 0, payload = payload })
    end
end

local function apply_strategic_effects(rt, root, ai, cheats, vstate)
    local ai_player = type(ai) == 'table' and ai.AIPlayer or nil
    if ai_player == nil then
        return
    end
    apply_attr_delta(rt, root, ai_player, cheats.gold_delta, vstate, GOLD_ATTR)
    apply_attr_delta(rt, root, ai_player, cheats.strat_supply_delta, vstate, SUPPLY_ATTR)
end

local function resolve_from_slot(slot_data)
    if not CheatsRule.has_stock_override(slot_data, CheatsData) then
        return CheatsRule.resolve(slot_data, 2, CheatsData)
    end
    local diff = type(slot_data) == 'table' and slot_data.difficulty or nil
    return CheatsRule.resolve(slot_data, diff ~= nil and diff or read_difficulty(), CheatsData)
end

local function bind_server_listeners(rt, root, ai, vstate, on_update)
    if vstate.listeners_bound then
        return
    end
    vstate.listeners_bound = true
    local keys = CheatsRule.ordered_keys()
    for i = 1, #keys do
        local k = keys[i]
        Server.on_change(MOD_ID, k, function(_, key, new_val)
            if vstate.replaying_save then
                return
            end
            local cur_slot = get_cheat_slot(vstate.root or root)
            local next_probe = { values = {} }
            if type(cur_slot) == 'table' and type(cur_slot.values) == 'table' then
                for ck, cv in pairs(cur_slot.values) do
                    next_probe.values[ck] = cv
                end
            end
            next_probe.values[key] = new_val
            local payload = { key = key, value = new_val }
            if CheatsRule.has_stock_override(next_probe, CheatsData) then
                payload.difficulty = read_difficulty()
            end
            rt.core.dispatch(rt, vstate.root or root, {
                kind = 'cheat_set',
                round = 0,
                payload = payload,
            })
            local updated = get_cheat_slot(vstate.root or root)
            if updated then
                kv_write(vstate, CheatsRule.encode_kv(updated, CheatsData))
                local resolved = resolve_from_slot(updated)
                apply_strategic_effects(rt, vstate.root or root, vstate.ai or ai, resolved, vstate)
                if type(on_update) == 'function' then
                    pcall(on_update, resolved, CheatsData)
                end
            end
        end)
    end
end

local function ensure_strategic_slot(rt, root, vstate)
    local cur = get_cheat_slot(root)
    if cur == nil then
        return nil
    end
    if cur.initialized ~= true then
        local vals = read_server_values()
        local probe = { values = vals }
        local diff = CheatsRule.has_stock_override(probe, CheatsData) and read_difficulty() or 2
        rt.core.dispatch(rt, root, {
            kind = 'cheat_init',
            round = 0,
            payload = { difficulty = diff, values = vals },
        })
        vstate.server_synced = true
        return get_cheat_slot(root)
    end
    if not vstate.server_synced then
        vstate.replaying_save = true
        pcall(push_saved_to_server, cur.values)
        vstate.replaying_save = false
        vstate.server_synced = true
    end
    return cur
end

---Synchronize strategic campaign AI Cheat state with ModSettings.Server, V2/Store, and optional KV.
---Returns a flat plain table omitting all default/no-op fields (`{}` when everything is default).
---@param rt table?
---@param root table?
---@param ai table?
---@param vstate table
---@param on_update (fun(cheats: table, data: table))?
---@param kv_bridge table?
---@return table, table
function M.sync_strategic(rt, root, ai, vstate, on_update, kv_bridge)
    if type(rt) ~= 'table' or type(root) ~= 'table' or type(vstate) ~= 'table' then
        return {}, CheatsData
    end
    vstate.root = root
    vstate.ai = ai
    if type(kv_bridge) == 'table' then
        vstate.kv_bridge = kv_bridge
    end
    if not vstate.registered then
        Server.register(Spec)
        vstate.registered = true
    else
        Server.rebind()
    end
    bind_server_listeners(rt, root, ai, vstate, on_update)
    local st = ensure_strategic_slot(rt, root, vstate)
    if st == nil then
        return {}, CheatsData
    end
    kv_write(vstate, CheatsRule.encode_kv(st, CheatsData))
    local resolved = resolve_from_slot(st)
    apply_strategic_effects(rt, root, ai, resolved, vstate)
    return resolved, CheatsData
end

local APP_OBJECT_SETTERS = {
    'Set_Source_Object',
    'Set_Target_Object',
    'Set_Original_Source_Object',
    'Set_Original_Target_Object',
    'Set_Original_Player',
}

local function build_player_app_struct(ai_player)
    if type(PGServer) ~= 'table' or type(PGServer.Create_EffectApplicationStruct) ~= 'function' then
        return nil
    end
    local ok, app = pcall(PGServer.Create_EffectApplicationStruct)
    if not ok or (type(app) ~= 'table' and type(app) ~= 'userdata') then
        return nil
    end
    for i = 1, #APP_OBJECT_SETTERS do
        local setter = APP_OBJECT_SETTERS[i]
        local ok_get, fn = pcall(function()
            return app[setter]
        end)
        if ok_get and type(fn) == 'function' then
            pcall(fn, app, ai_player)
        end
    end
    return app
end

local function deactivate_prev_generator(vstate, name_key, id_key)
    local prev_id = vstate[id_key]
    if type(prev_id) == 'number' and type(PGServer) == 'table' then
        if type(PGServer.Deactivate_Effect_Generator) == 'function' then
            pcall(PGServer.Deactivate_Effect_Generator, prev_id)
        end
    end
    vstate[id_key] = nil
    vstate[name_key] = nil
end

local function sync_effect_generator(ai_player, gen_name, vstate, name_key, id_key)
    local want = (type(gen_name) == 'string' and #gen_name > 0) and gen_name or nil
    if vstate[name_key] == want then
        return
    end
    if vstate[name_key] ~= nil or vstate[id_key] ~= nil then
        deactivate_prev_generator(vstate, name_key, id_key)
    end
    if want == nil or type(PGServer) ~= 'table' or type(PGServer.Activate_Effect_Generator) ~= 'function' then
        return
    end
    local app = build_player_app_struct(ai_player)
    if app == nil then
        return
    end
    local ok, gen_id = pcall(PGServer.Activate_Effect_Generator, want, app)
    if ok and type(gen_id) == 'number' and gen_id > 0 then
        vstate[name_key] = want
        vstate[id_key] = gen_id
    end
end

---Deactivate any live tactical cheat EffectGenerators recorded in `vstate` (e.g. on AI rollback).
---@param vstate table?
function M.deactivate_tactical_effects(vstate)
    if type(vstate) ~= 'table' then
        return
    end
    deactivate_prev_generator(vstate, 'applied_health_gen', 'applied_health_gen_id')
    deactivate_prev_generator(vstate, 'applied_damage_gen', 'applied_damage_gen_id')
end

local function apply_battle_supply_once(ai_player, delta, vstate)
    if type(delta) ~= 'number' or math.abs(delta - 1.0) < 1e-6 or vstate.applied_battle_supply then
        return
    end
    if
        type(PGGame) ~= 'table'
        or type(PGGame.Get_Player_Currency) ~= 'function'
        or type(PGServer) ~= 'table'
        or type(PGServer.Modify_Player_Currency) ~= 'function'
    then
        return
    end
    local ok_r, cur = pcall(PGGame.Get_Player_Currency, ai_player)
    if not ok_r or type(cur) ~= 'number' or cur <= 0 then
        return
    end
    local amt = math.floor((cur * (delta - 1.0)) + 0.5)
    if amt < -cur then
        amt = -math.floor(cur)
    end
    vstate.applied_battle_supply = true
    if amt ~= 0 then
        pcall(PGServer.Modify_Player_Currency, ai_player, amt)
    end
end

local function load_tactical_state(vstate)
    local raw = kv_read(vstate)
    if raw ~= nil then
        local decoded = CheatsRule.decode_kv(raw, CheatsData)
        if decoded ~= nil then
            return decoded, true
        end
    end
    if not vstate.tactical_registered then
        Server.register(Spec)
        vstate.tactical_registered = true
    end
    local vals = read_server_values()
    return { schema = CheatsData.schema, initialized = true, difficulty = 2, values = vals }, false
end

local function apply_tactical_effects(ai_player, resolved, vstate)
    if ai_player == nil or type(resolved) ~= 'table' then
        return
    end
    sync_effect_generator(ai_player, resolved.health_gen, vstate, 'applied_health_gen', 'applied_health_gen_id')
    sync_effect_generator(ai_player, resolved.damage_gen, vstate, 'applied_damage_gen', 'applied_damage_gen_id')
    apply_battle_supply_once(ai_player, resolved.battle_supply_delta, vstate)
end

local function bind_tactical_listeners(vstate, on_update)
    if vstate.tactical_listeners_bound then
        return
    end
    vstate.tactical_listeners_bound = true
    local keys = CheatsRule.ordered_keys()
    for i = 1, #keys do
        local k = keys[i]
        Server.on_change(MOD_ID, k, function()
            local vals = read_server_values()
            local st = { schema = CheatsData.schema, initialized = true, difficulty = 2, values = vals }
            local diff = CheatsRule.has_stock_override(st, CheatsData) and read_difficulty() or 2
            local resolved = CheatsRule.resolve(st, diff, CheatsData)
            apply_tactical_effects(vstate.ai_player, resolved, vstate)
            if type(on_update) == 'function' then
                pcall(on_update, resolved, CheatsData)
            end
        end)
    end
end

---Resolve and apply delta-on-stock tactical battle AI cheats once per battle.
---Returns a flat plain table omitting all default/no-op fields (`{}` when everything is default).
---@param ai_player any
---@param vstate table
---@param on_update (fun(cheats: table, data: table))?
---@param kv_bridge table?
---@return table, table
function M.init_tactical(ai_player, vstate, on_update, kv_bridge)
    if type(vstate) ~= 'table' then
        return {}, CheatsData
    end
    vstate.ai_player = ai_player
    if type(kv_bridge) == 'table' then
        vstate.kv_bridge = kv_bridge
    end
    local st, from_kv = load_tactical_state(vstate)
    if not from_kv then
        bind_tactical_listeners(vstate, on_update)
    end
    local has_override = CheatsRule.has_stock_override(st, CheatsData)
    local diff = 2
    if has_override then
        diff = (from_kv and type(st.difficulty) == 'number') and st.difficulty or read_difficulty()
    end
    local resolved = CheatsRule.resolve(st, diff, CheatsData)
    apply_tactical_effects(ai_player, resolved, vstate)
    return resolved, CheatsData
end

return M
