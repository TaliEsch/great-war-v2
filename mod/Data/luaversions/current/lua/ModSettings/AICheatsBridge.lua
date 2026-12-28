-- Isolated AI Cheats runtime bridge (`ModSettings/AICheatsBridge.lua`).
-- Owns ALL Misc.GetDifficulty, ModSettings.Server, production KV handoff discovery
-- (`ModSettings.AICheatsKV`, or injected test double), and PGServer cheat mutations so
-- `AI/` and `V2/Mechanics/enemy_commander*.lua` remain 100% free of difficulty reads and
-- engine mutation globals.
-- Stock GameConstants.xml stays untouched: on `'preset'` nothing acts, and failure or
-- absence of KV leaves stock Hard/VeryHard behavior 100% intact.
-- Strictly `player_only`-clean (zero direct engine bridge globals).

local Spec = require('ModSettings.Specs.V2_AICheatsSpec')
local Server = require('ModSettings.Server')
local CheatsData = require('V2.Mechanics.ai_cheatsData')
local CheatsRule = require('V2.Mechanics.ai_cheats')

local M = {}

local MOD_ID = CheatsData.mod_id
local KV_KEY = CheatsData.kv_key
local MAX_NONCE = 2147483646
local nonce_seq = 0

---@type table?
local default_kv_bridge = nil
---@type (fun(ev: table))?
local default_observer = nil

local function make_campaign_nonce(root, ai)
    nonce_seq = nonce_seq + 1
    local acc = (nonce_seq * 1000003) % MAX_NONCE
    local tag = tostring(root) .. ':' .. tostring(ai) .. ':' .. tostring(nonce_seq)
    for i = 1, #tag do
        acc = (acc * 131 + string.byte(tag, i)) % MAX_NONCE
    end
    if type(ai) == 'table' and type(ai.Seeded) == 'number' then
        acc = (acc + math.floor(math.abs(ai.Seeded)) * 37) % MAX_NONCE
    end
    return acc > 0 and acc or 1
end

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

---Attach or clear a passive read-only observation callback receiving applied-value snapshots.
---@param fn (fun(ev: table))?
---@param vstate table?
function M.set_observer(fn, vstate)
    local valid = type(fn) == 'function' and fn or nil
    if type(vstate) == 'table' then
        vstate.observer = valid
    else
        default_observer = valid
    end
end

local function has_observer(vstate)
    return (type(vstate) == 'table' and type(vstate.observer) == 'function')
        or type(default_observer) == 'function'
end

local function emit_obs(vstate, ev)
    local fn = (type(vstate) == 'table' and type(vstate.observer) == 'function') and vstate.observer
        or default_observer
    if type(fn) == 'function' then
        pcall(fn, ev)
    end
end

local function discover_production_kv(vstate)
    if type(vstate) == 'table' and vstate.prod_kv_probed == true then
        return vstate.prod_kv
    end
    local ok, mod = pcall(function()
        return require('ModSettings.AICheatsKV')
    end)
    local valid = (ok and type(mod) == 'table' and type(mod.get) == 'function' and type(mod.set) == 'function')
            and mod
        or nil
    if type(vstate) == 'table' then
        vstate.prod_kv_probed = true
        vstate.prod_kv = valid
    end
    return valid
end

local function active_kv_bridge(vstate)
    local br = type(vstate) == 'table' and vstate.kv_bridge or nil
    if type(br) == 'table' then
        return br
    end
    if type(default_kv_bridge) == 'table' then
        return default_kv_bridge
    end
    return discover_production_kv(vstate)
end

local function read_difficulty(fallback)
    local fb = type(fallback) == 'number' and fallback or 2
    if type(Misc) ~= 'table' or type(Misc.GetDifficulty) ~= 'function' then
        return fb
    end
    local ok, diff = pcall(Misc.GetDifficulty, 0)
    if ok and type(diff) == 'number' then
        local n = math.floor(diff)
        if n >= 0 and n <= 4 then
            return n
        end
    end
    return fb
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

local function kv_is_tactical_return(vstate)
    local br = active_kv_bridge(vstate)
    if type(br) ~= 'table' or type(br.is_tactical_return) ~= 'function' then
        return nil
    end
    local ok, res = pcall(br.is_tactical_return)
    if ok and type(res) == 'boolean' then
        return res
    end
    return nil
end

local function is_tactical_return_active(vstate)
    if type(vstate) == 'table' and vstate.pending_tactical_return == true then
        return true
    end
    return kv_is_tactical_return(vstate) == true
end

---Decode the current `v2.ai_cheats` KV packet without mutating state (used by MapRelay).
---@param vstate table?
---@return table?
function M.read_kv_packet(vstate)
    local raw = kv_read(vstate)
    if raw == nil then
        return nil
    end
    return CheatsRule.decode_kv(raw, CheatsData)
end

---Report whether the reviewed `AICheatsKV` adapter detects a live engine bridge in this VM.
---@param vstate table?
---@return boolean
function M.is_kv_available(vstate)
    return kv_is_tactical_return(vstate) ~= nil
end

---Report whether an engine tactical-return transition is active or latched on `vstate`.
---@param vstate table?
---@return boolean
function M.is_tactical_return_active(vstate)
    return is_tactical_return_active(vstate)
end

---Latch engine tactical-return status on `vstate` without registering a network handler.
---@param vstate table?
function M.latch_tactical_return(vstate)
    if type(vstate) == 'table' and kv_is_tactical_return(vstate) == true then
        vstate.pending_tactical_return = true
    end
end

---Bind ModSettings.Server network reception early (at script load, prior to PG_Load) and latch
---engine tactical-return status so post-PG_Load UI syncs and toggles run before AI turns.
---@param vstate table
---@param on_before_msg (fun(msg: string, param: any))?
function M.arm_strategic(vstate, on_before_msg)
    if type(vstate) ~= 'table' then
        return
    end
    Server.init()
    if type(on_before_msg) == 'function' then
        Server.on_before_dispatch(on_before_msg)
    end
    if kv_is_tactical_return(vstate) == true then
        vstate.pending_tactical_return = true
    end
end

---Latch a battle-return signal only when the engine bridge does not explicitly report
---`Is_Tactical_Return() == false` (blocking auto-resolve after a manual load from adopting
---stale abandoned-battle KV, while preserving the `arm_strategic` latch on real PG_Load returns).
---@param vstate table
function M.mark_battle_return(vstate)
    if type(vstate) ~= 'table' then
        return
    end
    if kv_is_tactical_return(vstate) ~= false then
        vstate.pending_tactical_return = true
    end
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
        local ok_rb, rb = pcall(PGGame.Get_Object_Attribute_Value, ai_player, spec.attr)
        local applied = (ok_rb and type(rb) == 'number') and rb or target
        vstate[spec.last_key] = applied
        local payload = {}
        payload[spec.payload_key] = want
        rt.core.dispatch(rt, root, { kind = 'cheat_applied', round = 0, payload = payload })
        emit_obs(vstate, {
            kind = 'strat_attr',
            attr = spec.attr,
            orig = orig,
            applied = applied,
            delta = want,
        })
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

local function replay_values_to_server(values, vstate)
    vstate.replaying_save = true
    pcall(push_saved_to_server, values)
    vstate.replaying_save = false
end

local function read_optional_attr(ai_player, attr)
    if ai_player == nil or type(PGGame) ~= 'table' or type(PGGame.Get_Object_Attribute_Value) ~= 'function' then
        return nil
    end
    local ok, val = pcall(PGGame.Get_Object_Attribute_Value, ai_player, attr)
    return (ok and type(val) == 'number') and val or nil
end

local function read_optional_currency(ai_player)
    if ai_player == nil or type(PGGame) ~= 'table' or type(PGGame.Get_Player_Currency) ~= 'function' then
        return nil
    end
    local ok, val = pcall(PGGame.Get_Player_Currency, ai_player)
    return (ok and type(val) == 'number') and val or nil
end

local function is_fresh_tactical_kv(dec, st)
    if dec == nil or dec.src ~= 'T' then
        return false
    end
    local st_nonce = type(st) == 'table' and (st.campaign_nonce or 0) or 0
    if st_nonce <= 0 or dec.campaign_nonce ~= st_nonce then
        return false
    end
    return (dec.kv_seq or 0) > (st.kv_seq or 0)
end

local function maybe_adopt_tactical_kv(rt, root, st, vstate, ai)
    local raw = kv_read(vstate)
    if raw == nil then
        return st, false
    end
    local dec = CheatsRule.decode_kv(raw, CheatsData)
    if dec == nil or not is_fresh_tactical_kv(dec, st) then
        return st, false
    end
    rt.core.dispatch(rt, root, {
        kind = 'cheat_sync',
        round = 0,
        payload = {
            difficulty = dec.difficulty,
            kv_seq = dec.kv_seq,
            campaign_nonce = dec.campaign_nonce,
            values = dec.values,
        },
    })
    local updated = get_cheat_slot(root) or st
    vstate.server_synced = false
    if has_observer(vstate) then
        local ai_player = type(ai) == 'table' and ai.AIPlayer or nil
        emit_obs(vstate, {
            kind = 'strat_return',
            kv_applied = true,
            difficulty = updated.difficulty,
            kv_seq = updated.kv_seq,
            cur_supply_rate = read_optional_attr(ai_player, 'ResourceToSupplyConversionRate'),
            values = updated.values,
        })
    end
    return updated, true
end

local function clone_values_with(values, key, new_val)
    local out = {}
    if type(values) == 'table' then
        for ck, cv in pairs(values) do
            out[ck] = cv
        end
    end
    out[key] = new_val
    return out
end

local function adopt_pending_return(rt, cur_root, cur_ai, vstate, cur_slot, key, new_val, replay_merged)
    if cur_slot == nil or not is_tactical_return_active(vstate) then
        return cur_slot
    end
    local adopted, did_adopt = maybe_adopt_tactical_kv(rt, cur_root, cur_slot, vstate, cur_ai)
    vstate.pending_tactical_return = false
    if not (did_adopt and type(adopted) == 'table') then
        return cur_slot
    end
    if replay_merged then
        replay_values_to_server(clone_values_with(adopted.values, key, new_val), vstate)
        vstate.server_synced = true
    end
    return adopted
end

local function apply_strategic_change(rt, cur_root, cur_ai, vstate, key, new_val, on_update, replay_merged)
    local cur_slot = adopt_pending_return(
        rt,
        cur_root,
        cur_ai,
        vstate,
        get_cheat_slot(cur_root),
        key,
        new_val,
        replay_merged
    )
    local next_probe = {
        values = clone_values_with(type(cur_slot) == 'table' and cur_slot.values or nil, key, new_val),
    }
    local payload = { key = key, value = new_val }
    if CheatsRule.has_stock_override(next_probe, CheatsData) then
        payload.difficulty = read_difficulty()
    end
    rt.core.dispatch(rt, cur_root, {
        kind = 'cheat_set',
        round = 0,
        payload = payload,
    })
    local updated = get_cheat_slot(cur_root)
    if not updated then
        return {}, CheatsData
    end
    kv_write(vstate, CheatsRule.encode_kv(updated, CheatsData, 'S'))
    local resolved = resolve_from_slot(updated)
    apply_strategic_effects(rt, cur_root, cur_ai, resolved, vstate)
    if has_observer(vstate) then
        local ai_player = type(cur_ai) == 'table' and cur_ai.AIPlayer or nil
        emit_obs(vstate, {
            kind = 'strat_set',
            key = key,
            value = new_val,
            difficulty = updated.difficulty,
            kv_seq = updated.kv_seq,
            cur_supply_rate = read_optional_attr(ai_player, 'ResourceToSupplyConversionRate'),
            cur_gold_rate = read_optional_attr(ai_player, 'StrategicResourcesPerTurn'),
            values = updated.values,
        })
    end
    if type(on_update) == 'function' then
        pcall(on_update, resolved, CheatsData)
    end
    return resolved, CheatsData
end

---Bind one `on_change` callback per ordered AI Cheat key on the caller's `Server` instance.
---@param srv table
---@param vstate table
---@param on_key_change fun(key: string, new_val: any)
function M.bind_each_setting(srv, vstate, on_key_change)
    if
        type(srv) ~= 'table'
        or type(srv.on_change) ~= 'function'
        or type(vstate) ~= 'table'
        or type(on_key_change) ~= 'function'
        or vstate.listeners_bound
    then
        return
    end
    vstate.listeners_bound = true
    local keys = CheatsRule.ordered_keys()
    for i = 1, #keys do
        local k = keys[i]
        srv.on_change(MOD_ID, k, function(_, key, new_val)
            on_key_change(key, new_val)
        end)
    end
end

local function bind_server_listeners(rt, root, ai, vstate, on_update)
    M.bind_each_setting(Server, vstate, function(key, new_val)
        if vstate.replaying_save then
            return
        end
        apply_strategic_change(rt, vstate.root or root, vstate.ai or ai, vstate, key, new_val, on_update, true)
    end)
end

local function ensure_strategic_slot(rt, root, ai, vstate)
    local cur = get_cheat_slot(root)
    if cur == nil then
        return nil, false
    end
    if cur.initialized ~= true then
        local vals = read_server_values()
        local probe = { values = vals }
        local diff = CheatsRule.has_stock_override(probe, CheatsData) and read_difficulty() or 2
        rt.core.dispatch(rt, root, {
            kind = 'cheat_init',
            round = 0,
            payload = {
                difficulty = diff,
                kv_seq = 0,
                campaign_nonce = make_campaign_nonce(root, ai),
                values = vals,
            },
        })
        vstate.server_synced = true
        local fresh = get_cheat_slot(root)
        if fresh and has_observer(vstate) then
            local ai_player = type(ai) == 'table' and ai.AIPlayer or nil
            emit_obs(vstate, {
                kind = 'strat_init',
                difficulty = fresh.difficulty,
                base_supply_rate = read_optional_attr(ai_player, 'ResourceToSupplyConversionRate'),
                base_gold_rate = read_optional_attr(ai_player, 'StrategicResourcesPerTurn'),
                strat_supply = type(ai) == 'table' and ai.StrategicSupplyBalance or nil,
                values = fresh.values,
            })
        end
        return fresh, true
    end
    if (cur.campaign_nonce or 0) == 0 then
        rt.core.dispatch(rt, root, {
            kind = 'cheat_init',
            round = 0,
            payload = { campaign_nonce = make_campaign_nonce(root, ai) },
        })
        cur = get_cheat_slot(root) or cur
    end
    return cur, false
end

local function is_provisional_tactical_return(root, tactical_ret, from_init)
    if from_init ~= true or not tactical_ret then
        return false
    end
    local cur = get_cheat_slot(root)
    return cur ~= nil and cur.initialized ~= true
end

---Synchronize strategic campaign AI Cheat state with ModSettings.Server, V2/Store, and KV.
---Returns a flat plain table omitting all default/no-op fields (`{}` when everything is default).
---@param rt table?
---@param root table?
---@param ai table?
---@param vstate table
---@param on_update (fun(cheats: table, data: table))?
---@param kv_bridge table?
---@param from_init boolean?
---@return table, table
function M.sync_strategic(rt, root, ai, vstate, on_update, kv_bridge, from_init)
    if type(rt) ~= 'table' or type(root) ~= 'table' or type(vstate) ~= 'table' then
        return {}, CheatsData
    end
    vstate.root = root
    vstate.ai = ai
    if type(kv_bridge) == 'table' then
        vstate.kv_bridge = kv_bridge
    end
    if not vstate.registered or Server.get(MOD_ID, 'gold_bonus') == nil then
        Server.register(Spec)
        vstate.registered = true
    else
        Server.rebind()
    end
    bind_server_listeners(rt, root, ai, vstate, on_update)
    local tactical_ret = is_tactical_return_active(vstate)
    -- On a battle-to-strategic return the engine runs throwaway InitializeAI() BEFORE PG_Load
    -- restores the saved V2_BestAI_StratState root. Only defer on explicit `from_init == true`
    -- so post-PG_Load OnBattleReturn/OnAIClearedToStart still initialize blank/backfilled slots.
    if is_provisional_tactical_return(root, tactical_ret, from_init) then
        return {}, CheatsData
    end
    local st, fresh_init = ensure_strategic_slot(rt, root, ai, vstate)
    if st == nil then
        return {}, CheatsData
    end
    vstate.pending_tactical_return = false
    if not fresh_init and tactical_ret then
        st = maybe_adopt_tactical_kv(rt, root, st, vstate, ai)
    end
    if not vstate.server_synced then
        replay_values_to_server(st.values, vstate)
        vstate.server_synced = true
    end
    kv_write(vstate, CheatsRule.encode_kv(st, CheatsData, 'S'))
    local resolved = resolve_from_slot(st)
    apply_strategic_effects(rt, root, ai, resolved, vstate)
    return resolved, CheatsData
end

---Apply one live strategic setting update delivered from MapRelay via `PGServer.Send_AI_Function_Call`.
---@param rt table?
---@param root table?
---@param ai table?
---@param vstate table
---@param key string
---@param new_val any
---@param on_update (fun(cheats: table, data: table))?
---@return table, table
function M.apply_strategic_setting(rt, root, ai, vstate, key, new_val, on_update)
    if type(rt) ~= 'table' or type(root) ~= 'table' or type(vstate) ~= 'table' then
        return {}, CheatsData
    end
    if type(key) ~= 'string' or new_val == nil then
        return {}, CheatsData
    end
    vstate.root = root
    vstate.ai = ai
    if not vstate.registered or Server.get(MOD_ID, 'gold_bonus') == nil then
        Server.register(Spec)
        vstate.registered = true
    else
        Server.rebind()
    end
    ensure_strategic_slot(rt, root, ai, vstate)
    vstate.replaying_save = true
    pcall(Server.set_local, MOD_ID, key, new_val)
    vstate.replaying_save = false
    return apply_strategic_change(rt, root, ai, vstate, key, new_val, on_update, false)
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
        emit_obs(vstate, { kind = 'gen_act', name = want, id = gen_id })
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

local function can_modify_currency()
    return type(PGGame) == 'table'
        and type(PGGame.Get_Player_Currency) == 'function'
        and type(PGServer) == 'table'
        and type(PGServer.Modify_Player_Currency) == 'function'
end

local function compute_battle_supply_delta(cur, delta)
    local amt = math.floor((cur * (delta - 1.0)) + 0.5)
    if amt < -cur then
        return -math.floor(cur)
    end
    return amt
end

local function apply_battle_supply_once(ai_player, delta, vstate)
    if
        type(delta) ~= 'number'
        or math.abs(delta - 1.0) < 1e-6
        or vstate.applied_battle_supply
        or vstate.battle_supply_window_closed
    then
        return
    end
    if not can_modify_currency() then
        return
    end
    local ok_r, cur = pcall(PGGame.Get_Player_Currency, ai_player)
    if not ok_r or type(cur) ~= 'number' or cur <= 0 then
        return
    end
    local amt = compute_battle_supply_delta(cur, delta)
    if amt == 0 then
        return
    end
    local ok_mod = pcall(PGServer.Modify_Player_Currency, ai_player, amt)
    if not ok_mod then
        return
    end
    vstate.applied_battle_supply = true
    local ok_after, after = pcall(PGGame.Get_Player_Currency, ai_player)
    emit_obs(vstate, {
        kind = 'battle_supply',
        from_kv = vstate.from_kv == true,
        before = cur,
        add = amt,
        applied_after = (ok_after and type(after) == 'number') and after or nil,
        delta = delta,
    })
end

local function load_tactical_state(vstate)
    if not vstate.tactical_registered then
        Server.register(Spec)
        vstate.tactical_registered = true
    else
        Server.rebind()
    end
    local raw = kv_read(vstate)
    if raw ~= nil then
        local decoded = CheatsRule.decode_kv(raw, CheatsData)
        if decoded ~= nil then
            local seq = decoded.kv_seq or 0
            local cur_seq = vstate.kv_seq or 0
            if not vstate.tactical_kv_synced or seq > cur_seq then
                replay_values_to_server(decoded.values, vstate)
                vstate.tactical_kv_synced = true
                vstate.kv_seq = seq
                vstate.difficulty = decoded.difficulty
                vstate.campaign_nonce = decoded.campaign_nonce or 0
                vstate.from_kv = true
                return decoded, true
            end
            return {
                schema = CheatsData.schema,
                initialized = true,
                difficulty = vstate.difficulty or decoded.difficulty,
                kv_seq = cur_seq,
                campaign_nonce = vstate.campaign_nonce or decoded.campaign_nonce or 0,
                src = 'T',
                values = read_server_values(),
            },
                vstate.from_kv == true
        end
    end
    vstate.from_kv = false
    local vals = read_server_values()
    return {
        schema = CheatsData.schema,
        initialized = true,
        difficulty = vstate.difficulty or 2,
        kv_seq = vstate.kv_seq or 0,
        campaign_nonce = vstate.campaign_nonce or 0,
        src = 'S',
        values = vals,
    },
        false
end

local function apply_tactical_effects(ai_player, resolved, vstate, allow_battle_supply)
    if ai_player == nil or type(resolved) ~= 'table' then
        return
    end
    sync_effect_generator(ai_player, resolved.health_gen, vstate, 'applied_health_gen', 'applied_health_gen_id')
    sync_effect_generator(ai_player, resolved.damage_gen, vstate, 'applied_damage_gen', 'applied_damage_gen_id')
    if allow_battle_supply then
        apply_battle_supply_once(ai_player, resolved.battle_supply_delta, vstate)
    end
end

local function commit_tactical_values(vstate, vals, on_update)
    local probe = { values = vals }
    local base_diff = vstate.difficulty or 2
    local diff = base_diff
    if CheatsRule.has_stock_override(probe, CheatsData) then
        diff = read_difficulty(base_diff)
        vstate.difficulty = diff
    end
    vstate.kv_seq = (vstate.kv_seq or 0) + 1
    local st = {
        schema = CheatsData.schema,
        initialized = true,
        difficulty = diff,
        kv_seq = vstate.kv_seq,
        campaign_nonce = vstate.campaign_nonce or 0,
        src = 'T',
        values = vals,
    }
    kv_write(vstate, CheatsRule.encode_kv(st, CheatsData, 'T'))
    local resolved = CheatsRule.resolve(st, diff, CheatsData)
    apply_tactical_effects(vstate.ai_player, resolved, vstate, false)
    if type(on_update) == 'function' then
        pcall(on_update, resolved, CheatsData)
    end
    if has_observer(vstate) then
        emit_obs(vstate, {
            kind = 'tactical_sync',
            from_kv = vstate.from_kv == true,
            difficulty = diff,
            kv_seq = vstate.kv_seq,
            cur_supply = read_optional_currency(vstate.ai_player),
            values = vals,
            resolved = resolved,
        })
    end
    return resolved, CheatsData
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
            if vstate.replaying_save then
                return
            end
            commit_tactical_values(vstate, read_server_values(), on_update)
        end)
    end
end

---Apply one live tactical setting update delivered from MapRelay via `PGServer.Send_AI_Function_Call`.
---@param ai_player any
---@param vstate table
---@param key string
---@param new_val any
---@param on_update (fun(cheats: table, data: table))?
---@return table, table
function M.apply_tactical_setting(ai_player, vstate, key, new_val, on_update)
    if type(vstate) ~= 'table' or type(key) ~= 'string' or new_val == nil then
        return {}, CheatsData
    end
    if ai_player ~= nil then
        vstate.ai_player = ai_player
    end
    if not vstate.tactical_registered then
        load_tactical_state(vstate)
    end
    vstate.replaying_save = true
    pcall(Server.set_local, MOD_ID, key, new_val)
    vstate.replaying_save = false
    return commit_tactical_values(vstate, read_server_values(), on_update)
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
    bind_tactical_listeners(vstate, on_update)
    local has_override = CheatsRule.has_stock_override(st, CheatsData)
    local diff = 2
    if has_override then
        diff = (from_kv and type(st.difficulty) == 'number') and st.difficulty or read_difficulty(st.difficulty)
        vstate.difficulty = diff
    end
    local resolved = CheatsRule.resolve(st, diff, CheatsData)
    apply_tactical_effects(ai_player, resolved, vstate, true)
    -- Close the one-shot battle Supply window once init_tactical finishes with a real ai_player,
    -- keeping applied_battle_supply true ONLY when PGServer.Modify_Player_Currency actually succeeded.
    if ai_player ~= nil then
        vstate.battle_supply_window_closed = true
    end
    if has_observer(vstate) then
        emit_obs(vstate, {
            kind = 'tactical_sync',
            from_kv = from_kv,
            difficulty = diff,
            kv_seq = st.kv_seq or 0,
            cur_supply = read_optional_currency(ai_player),
            values = st.values,
            resolved = resolved,
        })
    end
    return resolved, CheatsData
end

return M
