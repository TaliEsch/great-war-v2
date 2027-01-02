local Registry = require('ModSettings.Registry')
local ModStore = require('ModSettings.ModStore')
local UiCommon = require('UI.V2_UiCommon')

---@class ModSettingsSharedStore
---@field reg ModSettingsRegistry
---@field server_mods table<string, boolean>
---@field loaded_mods table<string, boolean>
---@field net_bound boolean
---@field specs_probed boolean
---@field net_api table?
---@field active_state ModSettingsUIState?
---@field net_window_sec integer
---@field net_window_count integer
---@field net_window_dropped boolean
---@field net_clock_warned boolean
---@field save_error boolean
---@field trace_fn (fun(tag: string))?

---@class ModSettingsUIState
---@field scene any
---@field main_group any
---@field active boolean
---@field closed boolean
---@field rebuilding boolean
---@field sync_requested boolean
---@field tab_button any
---@field tab_title any
---@field tab_off_frame any
---@field tab_on_quad any
---@field stock_tabs table[]
---@field layout table
---@field pool table
---@field page integer
---@field pager table?

---@class ModSettingsUI
local M = {}

local INACTIVE_R, INACTIVE_G, INACTIVE_B = 0.5625, 0.5273, 0.4844
local ACTIVE_R, ACTIVE_G, ACTIVE_B = 0.8242, 0.8047, 0.7617
local TAB_ON_R, TAB_ON_G, TAB_ON_B = 0.6275, 0.3490, 0.2078
-- Runaway-loop circuit breaker (well above human clicks or ResetAll bursts).
local MAX_NET_SENDS_PER_SEC = 64
local SFX_TAB_CLICK = 'SFX_GUI_Pane_Tab_Button_Clicked'
local SFX_CHECK = 'SFX_GUI_Default_Button_Checked'
local SFX_COMBO = 'SFX_GUI_Default_ComboBox_SubButton_Button_Clicked'
local SFX_SLIDER = 'SFX_GUI_Default_Slider_SubButton_Button_Clicked'

local STOCK_TAB_SPECS = {
    {
        id = 'gameplay',
        button = 'Game_Settings_Button',
        title = 'GameplayTitle_Text',
        off = 'GameplayOff_Frame',
        on = 'GameplayOnFrames_Group',
        anim = 'GameplayAnimFrames_Group',
        panel = 'General_Group',
    },
    {
        id = 'video',
        button = 'Video_Settings_Button',
        title = 'VideoTitle_Text',
        off = 'VideoOff_Frame',
        on = 'VideoOnFrames_Group',
        anim = 'VideoAnimFrames_Group',
        panel = 'Video_Group',
    },
    {
        id = 'audio',
        button = 'Audio_Settings_Button',
        title = 'AudioTitle_Text',
        off = 'AudioOff_Frame',
        on = 'AudioOnFrames_Group',
        anim = 'AudioAnimFrames_Group',
        panel = 'Audio_Group',
    },
    {
        id = 'bindings',
        button = 'Key_Bindings_Button',
        title = 'BindingsTitle_Text',
        off = 'BindingsOff_Frame',
        on = 'BindingsOnFrames_Group',
        anim = 'BindingsAnimFrames_Group',
        panel = 'Key_Bindings_Group',
    },
}

---@type ModSettingsSharedStore?
local fallback_store = nil

local apply_setting
local build_global_facade
local rebuild_if_active
local scene_alive
local rebuild_rows

-- Store client state on a shared VM global because Sandbox:restricted_require re-runs files without caching.
---@return ModSettingsSharedStore
local function get_store()
    if type(ModSettings) == 'table' and type(ModSettings._store) == 'table' then
        return ModSettings._store
    end
    if fallback_store == nil then
        fallback_store = {
            reg = Registry.new(),
            server_mods = {},
            loaded_mods = {},
            net_bound = false,
            specs_probed = false,
            net_api = nil,
            active_state = nil,
            net_window_sec = -1,
            net_window_count = 0,
            net_window_dropped = false,
            net_clock_warned = false,
            save_error = false,
            trace_fn = nil,
        }
    end
    if type(ModSettings) ~= 'table' then
        ModSettings = build_global_facade(fallback_store)
    else
        ModSettings._store = fallback_store
    end
    return fallback_store
end

---@param store ModSettingsSharedStore
---@param sfx_name string
local function play_sfx(store, sfx_name)
    UiCommon.play_sfx(sfx_name, store.net_api)
end

---@param store ModSettingsSharedStore
---@return integer?
local function now_second(store)
    local fn = store.net_api
        and type(store.net_api.Get_CPU_Seconds) == 'function'
        and store.net_api.Get_CPU_Seconds
    if fn then
        local ok, sec = pcall(fn)
        if ok and type(sec) == 'number' then
            return math.floor(sec)
        end
    end
    return nil
end

---@param store ModSettingsSharedStore
---@param tag string
local function emit_trace(store, tag)
    if type(store.trace_fn) == 'function' then
        pcall(store.trace_fn, tag)
    end
end

---@param store ModSettingsSharedStore
---@param msg string
---@return boolean
local function allow_net_send(store, msg)
    local sec = now_second(store)
    if sec == nil then
        if not store.net_clock_warned then
            store.net_clock_warned = true
            print('[ModSettings] clock unavailable; bypassing per-second rate window')
        end
        return true
    end
    if store.net_window_sec ~= sec then
        store.net_window_sec = sec
        store.net_window_count = 0
        store.net_window_dropped = false
    end
    if store.net_window_count >= MAX_NET_SENDS_PER_SEC then
        if not store.net_window_dropped then
            store.net_window_dropped = true
            print('[ModSettings] rate-limit drop msg=' .. tostring(msg))
        end
        emit_trace(store, 'net_rate_drop')
        return false
    end
    store.net_window_count = store.net_window_count + 1
    return true
end

---@param store ModSettingsSharedStore
---@param msg string
---@param payload string
---@return boolean
local function send_server_message(store, msg, payload)
    local api = (PGGame and type(PGGame.Server_Send_Network_Message) == 'function' and PGGame)
        or (store.net_api and type(store.net_api.Server_Send_Network_Message) == 'function' and store.net_api)
    if not api then
        emit_trace(store, 'net_no_api')
        return false
    end
    if not allow_net_send(store, msg) then
        return false
    end
    if msg == 'MODSETTINGS_SET' then
        emit_trace(store, 'before_net_set')
    end
    api.Server_Send_Network_Message(msg, payload)
    return true
end

local set_text_label = UiCommon.set_text_label
local set_tooltip = UiCommon.set_tooltip

---@param item ModSettingsItemSpec
---@param val boolean|number|string
---@return string
local function format_value(item, val)
    if item.type == 'int' then
        return tostring(math.floor((tonumber(val) or 0) + 0.5))
    elseif item.type == 'float' then
        return string.format('%.2f', tonumber(val) or 0)
    end
    return tostring(val)
end

---@param store ModSettingsSharedStore
---@param mod_id string
---@param key string
---@param raw_val any
---@param send_net boolean
---@return boolean|number|string|nil, boolean, boolean
apply_setting = function(store, mod_id, key, raw_val, send_net)
    local prev_val = Registry.get(store.reg, mod_id, key)
    local val, changed, clamped = Registry.set(store.reg, mod_id, key, raw_val)
    if val == nil then
        return nil, false, false
    end
    if clamped then
        print(
            '[ModSettings] clamp mod='
                .. mod_id
                .. ' key='
                .. key
                .. ' in='
                .. tostring(raw_val)
                .. ' out='
                .. tostring(val)
        )
    end
    if changed or clamped then
        print('[ModSettings] set mod=' .. mod_id .. ' key=' .. key .. ' val=' .. tostring(val))
    end
    local rebuilt = false
    if send_net and changed then
        local payload = Registry.encode_set(mod_id, key, val)
        local sent = payload ~= nil and send_server_message(store, 'MODSETTINGS_SET', payload)
        if (not sent or not store.server_mods[mod_id]) and ModStore.has_bridge() then
            local saved, err = ModStore.save_settings(store.reg)
            if not saved then
                if prev_val ~= nil then
                    Registry.set(store.reg, mod_id, key, prev_val)
                end
                store.save_error = true
                print('[ModSettings] save failed mod=' .. mod_id .. ' key=' .. key .. ' err=' .. tostring(err))
                rebuild_if_active(store)
                return prev_val, false, true
            elseif store.save_error then
                store.save_error = false
                rebuild_if_active(store)
                rebuilt = true
            end
        end
    end
    return val, changed, rebuilt
end

---@param store ModSettingsSharedStore
---@param mod_id string
---@param saved_mods table?
local function apply_persisted_for_mod(store, mod_id, saved_mods)
    if store.server_mods[mod_id] or store.loaded_mods[mod_id] then
        return
    end
    store.loaded_mods[mod_id] = true
    local kv = saved_mods and saved_mods[mod_id] or nil
    if type(kv) ~= 'table' then
        return
    end
    for k, v in pairs(kv) do
        if type(k) == 'string' then
            Registry.set(store.reg, mod_id, k, v)
        end
    end
end

---@param store ModSettingsSharedStore
---@param mod_id string
local function load_persisted_for_mod(store, mod_id)
    if not ModStore.has_bridge() or store.server_mods[mod_id] or store.loaded_mods[mod_id] then
        return
    end
    local _, saved_mods = ModStore.load_settings(nil)
    apply_persisted_for_mod(store, mod_id, saved_mods)
end

---@param store ModSettingsSharedStore
local function load_persisted_batch(store)
    if not ModStore.has_bridge() then
        return
    end
    local list = Registry.list(store.reg)
    local need_load = false
    for i = 1, #list do
        local id = list[i].mod_id
        if not store.server_mods[id] and not store.loaded_mods[id] then
            need_load = true
            break
        end
    end
    if not need_load then
        return
    end
    local _, saved_mods = ModStore.load_settings(nil)
    for i = 1, #list do
        apply_persisted_for_mod(store, list[i].mod_id, saved_mods)
    end
end

---@param store ModSettingsSharedStore
---@param mod_id string
---@return integer
local function reset_mod_and_sync(store, mod_id)
    local rec = store.reg.mods[mod_id]
    if not rec then
        return 0
    end
    local count = 0
    for i = 1, #rec.settings do
        local item = rec.settings[i]
        local old_val = Registry.get(store.reg, mod_id, item.key)
        apply_setting(store, mod_id, item.key, item.default, true)
        if old_val ~= item.default then
            count = count + 1
        end
    end
    rebuild_if_active(store)
    return count
end

---@param store ModSettingsSharedStore
---@return integer
local function reset_all_and_sync(store)
    local list = Registry.list(store.reg)
    local total = 0
    for i = 1, #list do
        total = total + reset_mod_and_sync(store, list[i].mod_id)
    end
    return total
end

---@param store ModSettingsSharedStore
---@return table
build_global_facade = function(store)
    return {
        _store = store,
        Register = function(spec)
            local ok, mod_id_or_err = Registry.register(store.reg, spec)
            if ok then
                load_persisted_for_mod(store, mod_id_or_err)
            end
            return ok, mod_id_or_err
        end,
        Get = function(mod_id, key)
            return Registry.get(store.reg, mod_id, key)
        end,
        Set = function(mod_id, key, val)
            local updated = apply_setting(store, mod_id, key, val, true)
            return updated
        end,
        OnChange = function(mod_id, key, fn)
            return Registry.on_change(store.reg, mod_id, key, fn)
        end,
        List = function()
            return Registry.list(store.reg)
        end,
        ResetMod = function(mod_id)
            return reset_mod_and_sync(store, mod_id)
        end,
        ResetAll = function()
            return reset_all_and_sync(store)
        end,
        DrainPending = function()
            return Registry.drain_pending(store.reg, ModSettingsPending)
        end,
        EncodeSpec = Registry.encode_spec,
        DecodeSpec = Registry.decode_spec,
        EncodeSet = Registry.encode_set,
        DecodeSet = Registry.decode_set,
    }
end

scene_alive = UiCommon.is_scene_alive

---@param store ModSettingsSharedStore
rebuild_if_active = function(store)
    local st = store.active_state
    if st and st.active and scene_alive(st) then
        pcall(rebuild_rows, st)
    end
end

---@param store ModSettingsSharedStore
---@param param any
local function handle_net_register(store, param)
    local spec = Registry.decode_spec(param)
    if not spec then
        return
    end
    local prev_rec = store.reg.mods[spec.mod_id]
    local prev_enc = prev_rec and Registry.encode_spec(prev_rec) or nil
    local ok, mod_id = Registry.register(store.reg, spec)
    if not ok then
        return
    end
    store.server_mods[mod_id] = true
    local next_enc = Registry.encode_spec(store.reg.mods[mod_id])
    if next_enc ~= prev_enc then
        print('[ModSettings] net register mod=' .. mod_id)
        rebuild_if_active(store)
    end
end

---@param store ModSettingsSharedStore
---@param param any
local function handle_net_sync_value(store, param)
    local mod_id, key, raw_val = Registry.decode_set(param)
    if not mod_id or not key then
        return
    end
    local _, changed = apply_setting(store, mod_id, key, raw_val, false)
    if changed then
        rebuild_if_active(store)
    end
end

---@param msg any
---@param param any
local function on_client_network_message(msg, param)
    local store = get_store()
    if msg == 'MODSETTINGS_REGISTER' then
        handle_net_register(store, param)
    elseif msg == 'MODSETTINGS_SYNC_VALUE' then
        handle_net_sync_value(store, param)
    end
end

---Initialize client registry facade, pending queue, and network listener.
---@param api table?
function M.init_client(api)
    local store = get_store()
    if type(api) == 'table' then
        store.net_api = api
    end
    Registry.drain_pending(store.reg, ModSettingsPending)
    if not store.specs_probed then
        store.specs_probed = true
        local ok, idx_specs = pcall(function()
            return require('ModSettings.Specs.Index')
        end)
        if ok and type(idx_specs) == 'table' then
            for i = 1, #idx_specs do
                Registry.register(store.reg, idx_specs[i])
            end
        end
        Registry.drain_pending(store.reg, ModSettingsPending)
    end
    load_persisted_batch(store)
    if not store.net_bound then
        local reg_api = (PGGame and type(PGGame.Register_Network_Message_Handler) == 'function' and PGGame)
            or (
                store.net_api
                and type(store.net_api.Register_Network_Message_Handler) == 'function'
                and store.net_api
            )
        if reg_api then
            reg_api.Register_Network_Message_Handler(on_client_network_message)
            store.net_bound = true
        end
    end
end

local bind_signal = UiCommon.bind_signal
local get_world_rect = UiCommon.get_world_rect
local to_parent_local = UiCommon.to_parent_local

---@param w1 any
---@param w2 any
---@param w4 any
---@return table?
local function compute_five_slots(w1, w2, w4)
    local b1 = w1 and w1:Get_Bounds()
    local b2 = w2 and w2:Get_Bounds()
    local b4 = w4 and w4:Get_Bounds()
    if not (b1 and b2 and b4) then
        return nil
    end
    local left = b1.x
    local right = b4.x + b4.width
    local gap = math.max(0, b2.x - (b1.x + b1.width)) * 0.75
    local slot_w = ((right - left) - (4 * gap)) / 5
    if slot_w <= 0 then
        return nil
    end
    return {
        left = left,
        gap = gap,
        slot_w = slot_w,
        y = b4.y,
        height = b4.height,
    }
end

---@param tabs table[]
---@param field string
---@return table?
local function reflow_tab_field(tabs, field)
    local slots = compute_five_slots(tabs[1][field], tabs[2][field], tabs[4][field])
    if not slots then
        return nil
    end
    for i = 1, 4 do
        local w = tabs[i][field]
        if w then
            local b = w:Get_Bounds()
            if b then
                local sx = slots.left + ((i - 1) * (slots.slot_w + slots.gap))
                w:Set_Bounds(sx, b.y, slots.slot_w, b.height)
            end
        end
    end
    return {
        x = slots.left + (4 * (slots.slot_w + slots.gap)),
        y = slots.y,
        width = slots.slot_w,
        height = slots.height,
    }
end

local clone_leaf = UiCommon.clone_leaf

---@param scene any
---@param main_group any
---@return table
local function measure_row_layout(scene, main_group)
    local mw = get_world_rect(main_group)
    local q1 = to_parent_local(get_world_rect(scene:Get_Local_Component('ConstrainCursorBG_Quad')), mw)
    local q2 = to_parent_local(get_world_rect(scene:Get_Local_Component('ProfanityFilterBG_Quad')), mw)
    if not q1 then
        q1 = { x = 0.06, y = 0.14, width = 0.88, height = 0.042 }
    end
    local stride = q2 and math.abs(q2.y - q1.y) or (q1.height * 1.05)
    if stride < q1.height then
        stride = q1.height
    end
    local lbl = to_parent_local(get_world_rect(scene:Get_Local_Component('ConstrainCursorText')), mw)
        or { x = q1.x + 0.02, y = q1.y, width = q1.width * 0.48, height = q1.height }
    local chk = to_parent_local(get_world_rect(scene:Get_Local_Component('ConstrainCursorButton')), mw)
        or { x = q1.x + q1.width * 0.52, y = q1.y, width = 0.035, height = q1.height * 0.78 }
    local sld = to_parent_local(get_world_rect(scene:Get_Local_Component('ScrollSpeedSlider')), mw)
        or { x = q1.x + q1.width * 0.52, y = q1.y, width = q1.width * 0.28, height = q1.height * 0.75 }
    local sval = to_parent_local(get_world_rect(scene:Get_Local_Component('ScrollSpeedValue_Text')), mw)
        or { x = q1.x + q1.width * 0.82, y = q1.y, width = q1.width * 0.14, height = q1.height }
    local cmb = to_parent_local(get_world_rect(scene:Get_Local_Component('AdapterSelect_ComboBox')), mw)
    if not cmb or cmb.width <= 0 or cmb.height <= 0 then
        cmb = { x = sld.x, y = q1.y, width = sld.width, height = q1.height * 0.9 }
    end
    local bottom_limit = 0.84
    local ok_btn = to_parent_local(get_world_rect(scene:Get_Local_Component('Okay_Button')), mw)
    if ok_btn and ok_btn.y > q1.y + (stride * 2) then
        bottom_limit = ok_btn.y - (stride * 0.5)
    end
    local max_rows = math.max(4, math.floor((bottom_limit - q1.y) / stride))
    return {
        row_x = q1.x,
        start_y = q1.y,
        row_w = q1.width,
        row_h = q1.height,
        stride = stride,
        max_rows = max_rows,
        lbl_x = lbl.x,
        lbl_w = lbl.width,
        lbl_dy = math.max(0, lbl.y - q1.y),
        lbl_h = math.max(lbl.height, q1.height * 0.85),
        chk_x = chk.x,
        chk_w = chk.width,
        chk_dy = math.max(0, chk.y - q1.y),
        chk_h = chk.height,
        sld_x = sld.x,
        sld_w = sld.width,
        sld_dy = math.max(0, (q1.height - sld.height) * 0.5),
        sld_h = sld.height,
        sval_x = sval.x,
        sval_w = sval.width,
        sval_dy = math.max(0, (q1.height - sval.height) * 0.5),
        sval_h = math.max(sval.height, q1.height * 0.85),
        cmb_x = cmb.x,
        cmb_w = cmb.width,
        cmb_dy = math.max(0, (q1.height - cmb.height) * 0.5),
        cmb_h = math.min(cmb.height, q1.height),
    }
end

---@param state ModSettingsUIState
local function set_mods_tab_visual(state, is_active)
    if state.tab_on_quad then
        state.tab_on_quad:Set_Hidden(not is_active)
    end
    if state.tab_off_frame then
        state.tab_off_frame:Set_Hidden(is_active)
        if not is_active then
            state.tab_off_frame:Set_Tint(INACTIVE_R, INACTIVE_G, INACTIVE_B, 1.0)
        end
    end
    if state.tab_title then
        if is_active then
            state.tab_title:Set_Tint(ACTIVE_R, ACTIVE_G, ACTIVE_B, 1.0)
        else
            state.tab_title:Set_Tint(INACTIVE_R, INACTIVE_G, INACTIVE_B, 1.0)
        end
    end
end

---@param tab table
local function deactivate_stock_tab(tab)
    if tab.on then
        tab.on:Set_Hidden(true)
    end
    if tab.anim then
        tab.anim:Set_Hidden(true)
    end
    if tab.off then
        tab.off:Set_Hidden(false)
        tab.off:Set_Tint(INACTIVE_R, INACTIVE_G, INACTIVE_B, 1.0)
    end
    if tab.title then
        tab.title:Set_Tint(INACTIVE_R, INACTIVE_G, INACTIVE_B, 1.0)
    end
    if tab.panel then
        tab.panel:Set_Hidden(true)
    end
end

---@param list table[]
local function hide_slot_list(list)
    for i = 1, #list do
        local s = list[i]
        s.on_change = nil
        if s.bg then
            s.bg:Set_Hidden(true)
        end
        if s.lbl then
            if type(s.lbl.Enable_Mouse_Collision) == 'function' then
                s.lbl:Enable_Mouse_Collision(false)
            end
            s.lbl:Set_Hidden(true)
        end
        if s.ctrl then
            s.ctrl:Set_Hidden(true)
        end
        if s.val then
            s.val:Set_Hidden(true)
        end
    end
end

local PAGER_NODE_KEYS = { 'prev_btn', 'prev_lbl', 'page_lbl', 'next_btn', 'next_lbl' }

---@param state ModSettingsUIState
---@param hidden boolean
local function set_pager_hidden(state, hidden)
    local pager = state.pager
    if not pager then
        return
    end
    for i = 1, #PAGER_NODE_KEYS do
        local node = pager[PAGER_NODE_KEYS[i]]
        if node then
            node:Set_Hidden(hidden)
        end
    end
end

-- Reuse pooled leaf widgets via Set_Hidden: Remove_All_Children and Unregister_GUI_Event_Signal crash Options on Esc.
---@param state ModSettingsUIState
local function hide_all_pool(state)
    hide_slot_list(state.pool.headers)
    hide_slot_list(state.pool.bools)
    hide_slot_list(state.pool.sliders)
    hide_slot_list(state.pool.enums)
    set_pager_hidden(state, true)
end

---@param state ModSettingsUIState
---@param idx integer
---@return table
local function get_header_slot(state, idx)
    local slot = state.pool.headers[idx]
    if not slot then
        local tpl = state.scene:Get_Local_Component('ConstrainCursorText')
        slot = {
            lbl = clone_leaf(tpl, state.main_group, 'V2ModHdr_' .. tostring(idx)),
        }
        state.pool.headers[idx] = slot
    end
    return slot
end

---@param state ModSettingsUIState
---@param slot table
---@return string?
local function slot_block_reason(state, slot)
    if not scene_alive(state) then
        return 'slot_early_scene'
    elseif state.rebuilding then
        return 'slot_early_rebuilding'
    elseif slot.in_change then
        return 'slot_early_in_change'
    elseif type(slot.on_change) ~= 'function' then
        return 'slot_early_no_fn'
    end
    return nil
end

---@param state ModSettingsUIState
---@param slot table
---@param arg any
local function invoke_slot_change(state, slot, arg)
    local reason = slot_block_reason(state, slot)
    if reason then
        emit_trace(get_store(), reason)
        return
    end
    slot.in_change = true
    local ok, err = pcall(slot.on_change, arg)
    slot.in_change = false
    if not ok then
        print('[ModSettings] ui callback error: ' .. tostring(err))
    end
end

---@param state ModSettingsUIState
---@param idx integer
---@param row_idx integer
---@return table
local function get_bool_slot(state, idx, row_idx)
    local slot = state.pool.bools[idx]
    if not slot then
        local scene = state.scene
        local bg_tpl =
            scene:Get_Local_Component(row_idx % 2 == 0 and 'ProfanityFilterBG_Quad' or 'ConstrainCursorBG_Quad')
        local lbl_tpl = scene:Get_Local_Component('ConstrainCursorText')
        -- Prefer enabled ProfanityFilterButton; measure_row_layout still aligns to row-1 ConstrainCursorButton.
        local btn_tpl = scene:Get_Local_Component('ProfanityFilterButton')
            or scene:Get_Local_Component('ConstrainCursorButton')
        slot = {
            bg = clone_leaf(bg_tpl, state.main_group, 'V2ModBoolBG_' .. tostring(idx)),
            lbl = clone_leaf(lbl_tpl, state.main_group, 'V2ModBoolLbl_' .. tostring(idx)),
            ctrl = clone_leaf(btn_tpl, state.main_group, 'V2ModBoolBtn_' .. tostring(idx)),
            on_change = nil,
            in_change = false,
        }
        if slot.ctrl then
            slot.ctrl:Enable_Mouse_Collision(true)
            slot.ctrl:Set_Is_Event_Source(true)
            if type(slot.ctrl.Set_Is_Automated) == 'function' then
                slot.ctrl:Set_Is_Automated(true)
            end
            bind_signal('Mouse_On', slot.ctrl, function()
                emit_trace(get_store(), 'bool_btn_mouse_on')
            end)
            UiCommon.bind_checkbox_signals(slot.ctrl, function(forced_val)
                emit_trace(get_store(), 'bool_btn_signal')
                invoke_slot_change(state, slot, forced_val)
            end)
        end
        state.pool.bools[idx] = slot
    end
    return slot
end

---@param state ModSettingsUIState
---@param idx integer
---@param row_idx integer
---@return table
local function get_slider_slot(state, idx, row_idx)
    local slot = state.pool.sliders[idx]
    if not slot then
        local scene = state.scene
        local bg_tpl =
            scene:Get_Local_Component(row_idx % 2 == 0 and 'ProfanityFilterBG_Quad' or 'ConstrainCursorBG_Quad')
        local lbl_tpl = scene:Get_Local_Component('ScrollSpeedText')
            or scene:Get_Local_Component('ConstrainCursorText')
        local sld_tpl = scene:Get_Local_Component('ScrollSpeedSlider')
        local val_tpl = scene:Get_Local_Component('ScrollSpeedValue_Text')
        slot = {
            bg = clone_leaf(bg_tpl, state.main_group, 'V2ModSldBG_' .. tostring(idx)),
            lbl = clone_leaf(lbl_tpl, state.main_group, 'V2ModSldLbl_' .. tostring(idx)),
            ctrl = clone_leaf(sld_tpl, state.main_group, 'V2ModSld_' .. tostring(idx)),
            val = clone_leaf(val_tpl, state.main_group, 'V2ModSldVal_' .. tostring(idx)),
            on_change = nil,
            in_change = false,
        }
        if slot.ctrl then
            slot.ctrl:Enable_Mouse_Collision(true)
            slot.ctrl:Set_Is_Event_Source(true)
            bind_signal('Slider_Bar_Value_Changed', slot.ctrl, function()
                invoke_slot_change(state, slot)
            end)
        end
        state.pool.sliders[idx] = slot
    end
    return slot
end

---@param state ModSettingsUIState
---@param idx integer
---@param row_idx integer
---@return table
local function get_enum_slot(state, idx, row_idx)
    local slot = state.pool.enums[idx]
    if not slot then
        local scene = state.scene
        local bg_tpl =
            scene:Get_Local_Component(row_idx % 2 == 0 and 'ProfanityFilterBG_Quad' or 'ConstrainCursorBG_Quad')
        local lbl_tpl = scene:Get_Local_Component('AdapterSelectText')
            or scene:Get_Local_Component('ConstrainCursorText')
        local cmb_tpl = scene:Get_Local_Component('AdapterSelect_ComboBox')
        slot = {
            bg = clone_leaf(bg_tpl, state.main_group, 'V2ModCmbBG_' .. tostring(idx)),
            lbl = clone_leaf(lbl_tpl, state.main_group, 'V2ModCmbLbl_' .. tostring(idx)),
            ctrl = clone_leaf(cmb_tpl, state.main_group, 'V2ModCmb_' .. tostring(idx)),
            on_change = nil,
            in_change = false,
        }
        if slot.ctrl then
            slot.ctrl:Enable_Mouse_Collision(true)
            slot.ctrl:Set_Is_Event_Source(true)
            bind_signal('List_Selected_Index_Changed', slot.ctrl, function()
                invoke_slot_change(state, slot)
            end)
        end
        state.pool.enums[idx] = slot
    end
    return slot
end

---@param state ModSettingsUIState
---@param slot table
---@param row_idx integer
---@param text string
---@param tooltip string?
local function place_header(state, slot, row_idx, text, tooltip)
    local lo = state.layout
    local y = lo.start_y + ((row_idx - 1) * lo.stride)
    if not slot.lbl then
        return
    end
    slot.lbl:Set_Bounds(lo.lbl_x, y + lo.lbl_dy, lo.row_w * 0.9, lo.lbl_h)
    slot.lbl:Set_Tint(ACTIVE_R, ACTIVE_G, ACTIVE_B, 1.0)
    set_text_label(slot.lbl, text)
    set_tooltip(slot.lbl, tooltip)
    if type(slot.lbl.Enable_Mouse_Collision) == 'function' then
        slot.lbl:Enable_Mouse_Collision(type(tooltip) == 'string' and #tooltip > 0)
    end
    slot.lbl:Set_Hidden(false)
end

---@param state ModSettingsUIState
---@param slot table
---@param row_idx integer
---@param item ModSettingsItemSpec
---@param ctrl_x number
---@param ctrl_dy number
---@param ctrl_w number
---@param ctrl_h number
---@return number, ModSettingsSharedStore
local function place_row_chrome(state, slot, row_idx, item, ctrl_x, ctrl_dy, ctrl_w, ctrl_h)
    local lo = state.layout
    local y = lo.start_y + ((row_idx - 1) * lo.stride)
    if slot.bg then
        slot.bg:Set_Bounds(lo.row_x, y, lo.row_w, lo.row_h)
        slot.bg:Set_Hidden(false)
    end
    if slot.lbl then
        slot.lbl:Set_Bounds(lo.lbl_x, y + lo.lbl_dy, lo.lbl_w, lo.lbl_h)
        set_text_label(slot.lbl, item.label)
        set_tooltip(slot.lbl, item.tooltip)
        slot.lbl:Set_Hidden(false)
    end
    if slot.ctrl then
        slot.ctrl:Set_Bounds(ctrl_x, y + ctrl_dy, ctrl_w, ctrl_h)
        set_tooltip(slot.ctrl, item.tooltip)
        slot.ctrl:Set_Hidden(false)
    end
    return y, get_store()
end

local set_checkbox_silent = UiCommon.sync_checkbox

local function place_remains_row(state, slot, row_idx, keep)
    local lo = state.layout
    local x = lo.row_x + lo.row_w * 0.98 - lo.chk_w
    local item = {
        key = 'keep_bodies_and_shell_holes',
        type = 'bool',
        default = true,
        label = 'Keep bodies, shell holes and wrecks until battle ends',
        tooltip = 'Turn off to restore the original timing. '
            .. 'May lower FPS in long battles. Campaign damage is unchanged.',
    }
    local y, store = place_row_chrome(state, slot, row_idx, item, x, lo.chk_dy, lo.chk_w, lo.chk_h)
    if slot.lbl then
        slot.lbl:Set_Bounds(lo.lbl_x, y + lo.lbl_dy, x - lo.lbl_x - lo.row_w * 0.02, lo.lbl_h)
    end
    if not slot.ctrl then
        return
    end
    set_checkbox_silent(slot.ctrl, keep)
    slot.on_change = function(forced_val)
        local choice = UiCommon.resolve_checkbox_next(slot.ctrl, forced_val, keep)
        if choice == keep then
            return
        end
        if ModStore.choose_remains(keep, choice) then
            play_sfx(store, SFX_CHECK)
        end
        -- Re-read even on refusal, including a stale control or lost client.
        rebuild_rows(state)
    end
end

---@param state ModSettingsUIState
---@param slot table
---@param row_idx integer
---@param mod_id string
---@param item ModSettingsItemSpec
local function place_bool_row(state, slot, row_idx, mod_id, item)
    local lo = state.layout
    local _, store = place_row_chrome(state, slot, row_idx, item, lo.chk_x, lo.chk_dy, lo.chk_w, lo.chk_h)
    if not slot.ctrl then
        return
    end
    set_checkbox_silent(slot.ctrl, Registry.get(store.reg, mod_id, item.key) == true)
    slot.on_change = function(forced_val)
        emit_trace(store, 'bool_on_change')
        local cur = Registry.get(store.reg, mod_id, item.key) == true
        local next_val = UiCommon.resolve_checkbox_next(slot.ctrl, forced_val, cur)
        if next_val == cur then
            return
        end
        local updated, applied, rebuilt = apply_setting(store, mod_id, item.key, next_val, true)
        if not rebuilt and updated ~= nil then
            set_checkbox_silent(slot.ctrl, updated == true)
        end
        if applied then
            play_sfx(store, SFX_CHECK)
        end
    end
end

---@param state ModSettingsUIState
---@param slot table
---@param row_idx integer
---@param mod_id string
---@param item ModSettingsItemSpec
local function place_slider_row(state, slot, row_idx, mod_id, item)
    local lo = state.layout
    local y, store = place_row_chrome(state, slot, row_idx, item, lo.sld_x, lo.sld_dy, lo.sld_w, lo.sld_h)
    local cur = tonumber(Registry.get(store.reg, mod_id, item.key)) or tonumber(item.default) or 0
    if slot.val then
        slot.val:Set_Bounds(lo.sval_x, y + lo.sval_dy, lo.sval_w, lo.sval_h)
        set_text_label(slot.val, format_value(item, cur))
        slot.val:Set_Hidden(false)
    end
    if not slot.ctrl then
        return
    end
    slot.ctrl:Set_Value(item.min or 0, item.max or 100, item.step or 1, cur, false)
    slot.on_change = function()
        local raw = slot.ctrl:Get_Value(item.min or 0, item.max or 100)
        local updated, applied, rebuilt = apply_setting(store, mod_id, item.key, raw, true)
        if not rebuilt and updated ~= nil then
            if slot.val then
                set_text_label(slot.val, format_value(item, updated))
            end
            if not applied then
                slot.ctrl:Set_Value(
                    item.min or 0,
                    item.max or 100,
                    item.step or 1,
                    tonumber(updated) or cur,
                    false
                )
            end
        end
        if applied then
            play_sfx(store, SFX_SLIDER)
        end
    end
end

---@type ModSettingsItemSpec
local COLOUR_LOOK = {
    key = 'colour_look',
    type = 'enum',
    default = 'neutral_daylight',
    label = 'Colour look',
    tooltip = 'Neutral daylight cools the warm tint. Warm keeps the golden light. '
        .. 'Both sharpen terrain and shadows.',
    choices = {
        { id = 'neutral_daylight', label = 'Neutral daylight' },
        { id = 'warm', label = 'Warm' },
    },
}

---@param state ModSettingsUIState
---@param slot table
---@param row_idx integer
---@param mod_id string
---@param item ModSettingsItemSpec
---@param look string?
local function place_enum_row(state, slot, row_idx, mod_id, item, look)
    local lo = state.layout
    local _, store = place_row_chrome(state, slot, row_idx, item, lo.cmb_x, lo.cmb_dy, lo.cmb_w, lo.cmb_h)
    if not slot.ctrl then
        return
    end
    slot.ctrl:Clear()
    local choices = item.choices or {}
    local cur = look or Registry.get(store.reg, mod_id, item.key)
    local idx_to_id = {}
    local selected_idx = nil
    for i = 1, #choices do
        local c = choices[i]
        local added = slot.ctrl:Add_Item(c.label)
        local key_idx = added ~= nil and added or (i - 1)
        idx_to_id[key_idx] = c.id
        if c.id == cur then
            selected_idx = key_idx
        end
    end
    if selected_idx ~= nil then
        slot.ctrl:Set_Selected_Index(selected_idx, false)
    end
    slot.ctrl:Refresh()
    set_tooltip(slot.ctrl, item.tooltip)
    slot.ctrl:Set_Hidden(false)
    slot.on_change = function()
        local sel = slot.ctrl:Get_Selected_Index()
        local id = idx_to_id[sel]
        if item == COLOUR_LOOK then
            -- Ignore any delayed event from Set_Selected_Index during a rebuild.
            if id == look then
                return
            end
            if look and id and ModStore.choose_look(look, id) then
                play_sfx(store, SFX_COMBO)
            end
            -- Show the actual renderer state, including rejected choices or a lost client.
            rebuild_rows(state)
        elseif id ~= nil then
            local _, applied = apply_setting(store, mod_id, item.key, id, true)
            if applied then
                play_sfx(store, SFX_COMBO)
            end
        end
    end
end

---@param state ModSettingsUIState
---@param counts table
---@param row_idx integer
---@param mod_id string
---@param item ModSettingsItemSpec
---@param look string?
local function render_setting_item(state, counts, row_idx, mod_id, item, look)
    if item.type == 'bool' then
        counts.bools = counts.bools + 1
        place_bool_row(state, get_bool_slot(state, counts.bools, row_idx), row_idx, mod_id, item)
    elseif item.type == 'int' or item.type == 'float' then
        counts.sliders = counts.sliders + 1
        place_slider_row(state, get_slider_slot(state, counts.sliders, row_idx), row_idx, mod_id, item)
    elseif item.type == 'enum' then
        counts.enums = counts.enums + 1
        place_enum_row(state, get_enum_slot(state, counts.enums, row_idx), row_idx, mod_id, item, look)
    end
end

local CREDITS_ROW_IDS = {
    'TEXT_V2_CREDITS_HEADER',
    'TEXT_V2_CREDITS_PHOTOS',
    'TEXT_V2_CREDITS_MUSIC',
}

local ADDON_MISSING_TOOLTIP = 'Deep Front, Colour look, battlefield remains, and saved settings '
    .. 'require the matching native add-on.'

---@return boolean
local function is_core_crash_stopped()
    if not ModStore.has_bridge() then
        return false
    end
    local _, meta = ModStore.load_dll_entries()
    return type(meta) == 'table' and meta.core_crash_stopped == true
end

---@param mods table[]
---@return table[]
local function build_row_entries(mods)
    local entries = {}
    if not ModStore.has_bridge() then
        entries[#entries + 1] = {
            kind = 'header',
            text = 'TEXT_V2_ADDON_MISSING_NOTICE',
            tooltip = ADDON_MISSING_TOOLTIP,
        }
    elseif is_core_crash_stopped() then
        entries[#entries + 1] = { kind = 'header', text = 'TEXT_V2_DLL_NOTICE_CORE_CRASH' }
    end
    local look = ModStore.current_look()
    -- Keep the Graphics heading and its local control together on the first page.
    if look then
        entries[#entries + 1] = { kind = 'header', text = 'Graphics' }
        entries[#entries + 1] = { kind = 'setting', mod_id = '', item = COLOUR_LOOK, look = look }
    end
    local keep = ModStore.current_remains()
    if keep ~= nil then
        entries[#entries + 1] = { kind = 'header', text = 'Battlefield' }
        entries[#entries + 1] = { kind = 'remains', keep = keep }
    end
    local has_controls = (look ~= nil) or (keep ~= nil)
    if #mods == 0 and not has_controls then
        entries[#entries + 1] = { kind = 'header', text = 'TEXT_V2_MODS_EMPTY' }
    else
        for m = 1, #mods do
            local rec = mods[m]
            entries[#entries + 1] = { kind = 'header', text = rec.title }
            if type(rec.subtitle) == 'string' and #rec.subtitle > 0 then
                entries[#entries + 1] = { kind = 'header', text = rec.subtitle }
            end
            for s = 1, #rec.settings do
                entries[#entries + 1] = { kind = 'setting', mod_id = rec.mod_id, item = rec.settings[s] }
            end
        end
    end
    for i = 1, #CREDITS_ROW_IDS do
        entries[#entries + 1] = { kind = 'header', text = CREDITS_ROW_IDS[i] }
    end
    return entries
end

---@param state ModSettingsUIState
---@return table
local function ensure_pager(state)
    if state.pager then
        return state.pager
    end
    -- Clone a real stock push button (Okay/Cancel) with its native caption rather than the narrow
    -- ConstrainCursorButton checkbox toggle; attach separate text overlays only on fallback templates
    -- so stock scenes never risk double-drawn button captions.
    local native_btn = state.scene:Get_Local_Component('Okay_Button')
        or state.scene:Get_Local_Component('Cancel_Button')
    local btn_tpl = native_btn
        or state.scene:Get_Local_Component('Game_Settings_Button')
        or state.scene:Get_Local_Component('ConstrainCursorButton')
    local use_overlay = native_btn == nil
    local lbl_tpl = state.scene:Get_Local_Component('ConstrainCursorText')
    local pager = {
        prev_btn = clone_leaf(btn_tpl, state.main_group, 'V2ModPrev_Button'),
        prev_lbl = use_overlay and clone_leaf(lbl_tpl, state.main_group, 'V2ModPrev_Text') or nil,
        page_lbl = clone_leaf(lbl_tpl, state.main_group, 'V2ModPage_Text'),
        next_btn = clone_leaf(btn_tpl, state.main_group, 'V2ModNext_Button'),
        next_lbl = use_overlay and clone_leaf(lbl_tpl, state.main_group, 'V2ModNext_Text') or nil,
    }
    if pager.prev_lbl then
        pager.prev_lbl:Enable_Mouse_Collision(false)
    end
    if pager.next_lbl then
        pager.next_lbl:Enable_Mouse_Collision(false)
    end
    if pager.prev_btn then
        pager.prev_btn:Enable_Mouse_Collision(true)
        pager.prev_btn:Set_Is_Event_Source(true)
        bind_signal('Button_Clicked', pager.prev_btn, function()
            if scene_alive(state) and state.active and not state.rebuilding and state.page > 1 then
                state.page = state.page - 1
                rebuild_rows(state)
                play_sfx(get_store(), SFX_TAB_CLICK)
            end
        end)
    end
    if pager.next_btn then
        pager.next_btn:Enable_Mouse_Collision(true)
        pager.next_btn:Set_Is_Event_Source(true)
        bind_signal('Button_Clicked', pager.next_btn, function()
            if scene_alive(state) and state.active and not state.rebuilding then
                state.page = state.page + 1
                rebuild_rows(state)
                play_sfx(get_store(), SFX_TAB_CLICK)
            end
        end)
    end
    state.pager = pager
    return pager
end

---@param btn any
---@param lbl any
---@param x number
---@param y number
---@param w number
---@param h number
---@param lbl_dy number
---@param lbl_h number
---@param text string
---@param enabled boolean
local function place_pager_button(btn, lbl, x, y, w, h, lbl_dy, lbl_h, text, enabled)
    if btn then
        btn:Set_Bounds(x, y, w, h)
        if not lbl then
            set_text_label(btn, text)
        end
        btn:Enable(enabled)
        btn:Set_Hidden(false)
    end
    if lbl then
        lbl:Set_Bounds(x, y + lbl_dy, w, lbl_h)
        set_text_label(lbl, text)
        lbl:Set_Tint(
            enabled and ACTIVE_R or INACTIVE_R,
            enabled and ACTIVE_G or INACTIVE_G,
            enabled and ACTIVE_B or INACTIVE_B,
            1.0
        )
        lbl:Set_Hidden(false)
    end
end

---@param state ModSettingsUIState
---@param row_idx integer
---@param page integer
---@param total_pages integer
local function place_pager(state, row_idx, page, total_pages)
    local pager = ensure_pager(state)
    local lo = state.layout
    local y = lo.start_y + (row_idx - 1) * lo.stride
    local btn_w = math.min(0.14, lo.row_w * 0.18)
    local lbl_w = math.min(0.24, lo.row_w * 0.30)
    place_pager_button(
        pager.prev_btn,
        pager.prev_lbl,
        lo.row_x,
        y,
        btn_w,
        lo.row_h,
        lo.lbl_dy,
        lo.lbl_h,
        '< Prev',
        page > 1
    )
    if pager.page_lbl then
        pager.page_lbl:Set_Bounds(lo.row_x + btn_w + 0.01, y + lo.lbl_dy, lbl_w, lo.lbl_h)
        set_text_label(pager.page_lbl, 'Page ' .. tostring(page) .. ' / ' .. tostring(total_pages))
        pager.page_lbl:Set_Hidden(false)
    end
    place_pager_button(
        pager.next_btn,
        pager.next_lbl,
        lo.row_x + btn_w + lbl_w + 0.02,
        y,
        btn_w,
        lo.row_h,
        lo.lbl_dy,
        lo.lbl_h,
        'Next >',
        page < total_pages
    )
end

---@param state ModSettingsUIState
local function rebuild_rows_inner(state)
    hide_all_pool(state)
    local store = get_store()
    local mods = Registry.list(store.reg)
    local entries = build_row_entries(mods)
    local counts = { headers = 0, bools = 0, sliders = 0, enums = 0 }
    local max_rows = state.layout.max_rows or 12
    local row_idx = 1
    local avail_rows = max_rows
    if store.save_error and max_rows > 1 then
        -- Pin save failure above paginated slices so failures on Page 2+ stay visible on-screen.
        counts.headers = counts.headers + 1
        place_header(state, get_header_slot(state, counts.headers), row_idx, 'TEXT_V2_DLL_SAVE_FAILED', nil)
        row_idx = row_idx + 1
        avail_rows = max_rows - 1
    end
    local paged = #entries > avail_rows
    local per_page = paged and math.max(1, avail_rows - 1) or avail_rows
    local total_pages = math.max(1, math.floor((#entries - 1) / per_page) + 1)
    local page = math.max(1, math.min(state.page or 1, total_pages))
    state.page = page
    local start_i = ((page - 1) * per_page) + 1
    local end_i = math.min(#entries, start_i + per_page - 1)
    for i = start_i, end_i do
        local entry = entries[i]
        if entry.kind == 'header' then
            counts.headers = counts.headers + 1
            place_header(state, get_header_slot(state, counts.headers), row_idx, entry.text, entry.tooltip)
        elseif entry.kind == 'remains' then
            counts.bools = counts.bools + 1
            place_remains_row(state, get_bool_slot(state, counts.bools, row_idx), row_idx, entry.keep)
        else
            render_setting_item(state, counts, row_idx, entry.mod_id, entry.item, entry.look)
        end
        row_idx = row_idx + 1
    end
    if paged then
        place_pager(state, max_rows, page, total_pages)
    end
end

---@param state ModSettingsUIState
rebuild_rows = function(state)
    if state.rebuilding then
        return
    end
    state.rebuilding = true
    local ok, err = pcall(rebuild_rows_inner, state)
    state.rebuilding = false
    if not ok then
        print('[ModSettings] rebuild error: ' .. tostring(err))
    end
end

---@param state ModSettingsUIState
local function activate_mods_tab(state)
    if not scene_alive(state) then
        return
    end
    local store = get_store()
    Registry.drain_pending(store.reg, ModSettingsPending)
    if not state.sync_requested and send_server_message(store, 'MODSETTINGS_REQUEST_SYNC', '') then
        state.sync_requested = true
    end
    for i = 1, #state.stock_tabs do
        deactivate_stock_tab(state.stock_tabs[i])
    end
    state.active = true
    state.page = 1
    store.save_error = false
    set_mods_tab_visual(state, true)
    rebuild_rows(state)
    play_sfx(store, SFX_TAB_CLICK)
    local mods = Registry.list(store.reg)
    local ids = {}
    for i = 1, #mods do
        ids[i] = mods[i].mod_id
    end
    print('[ModSettings] open count=' .. tostring(#ids) .. ' order=' .. table.concat(ids, ','))
end

---@param state ModSettingsUIState
---@param stock_tab table
local function on_stock_tab_clicked(state, stock_tab)
    if not scene_alive(state) or not state.active then
        return
    end
    state.active = false
    set_mods_tab_visual(state, false)
    hide_all_pool(state)
    if stock_tab.on then
        stock_tab.on:Set_Hidden(false)
    end
    if stock_tab.off then
        stock_tab.off:Set_Hidden(true)
    end
    if stock_tab.title then
        stock_tab.title:Set_Tint(ACTIVE_R, ACTIVE_G, ACTIVE_B, 1.0)
    end
    if stock_tab.panel then
        stock_tab.panel:Set_Hidden(false)
    end
end

---@param scene any
---@return table[]
local function collect_stock_tabs(scene)
    local tabs = {}
    for i = 1, #STOCK_TAB_SPECS do
        local sp = STOCK_TAB_SPECS[i]
        tabs[i] = {
            id = sp.id,
            button = scene:Get_Local_Component(sp.button),
            title = scene:Get_Local_Component(sp.title),
            off = scene:Get_Local_Component(sp.off),
            on = scene:Get_Local_Component(sp.on),
            anim = scene:Get_Local_Component(sp.anim),
            panel = scene:Get_Local_Component(sp.panel),
        }
    end
    return tabs
end

---@param state ModSettingsUIState
local function wire_scene_events(state)
    bind_signal('Button_Clicked', state.tab_button, function()
        activate_mods_tab(state)
    end)
    bind_signal('Mouse_On', state.tab_button, function()
        if scene_alive(state) and not state.active and state.tab_title then
            state.tab_title:Set_Tint(ACTIVE_R, ACTIVE_G, ACTIVE_B, 1.0)
        end
    end)
    bind_signal('Mouse_Off', state.tab_button, function()
        if scene_alive(state) and not state.active and state.tab_title then
            state.tab_title:Set_Tint(INACTIVE_R, INACTIVE_G, INACTIVE_B, 1.0)
        end
    end)
    for i = 1, #state.stock_tabs do
        local tab = state.stock_tabs[i]
        bind_signal('Button_Clicked', tab.button, function()
            on_stock_tab_clicked(state, tab)
        end)
    end
end

---@param scene any
---@param tabs table[]
---@return table?
local function build_mods_tab_widgets(scene, tabs)
    local last = tabs[4]
    local btn_rect = reflow_tab_field(tabs, 'button')
    local title_rect = reflow_tab_field(tabs, 'title')
    local off_rect = reflow_tab_field(tabs, 'off')
    reflow_tab_field(tabs, 'on')
    reflow_tab_field(tabs, 'anim')
    if not btn_rect then
        return nil
    end

    local tab_btn = clone_leaf(last.button, last.button:Get_Parent(), 'Mods_Settings_Button', btn_rect)
    if not tab_btn then
        return nil
    end
    local tab_title = last.title
        and clone_leaf(last.title, last.title:Get_Parent(), 'ModsTitle_Text', title_rect)
    local tab_off = last.off and clone_leaf(last.off, last.off:Get_Parent(), 'ModsOff_Frame', off_rect)
    local on_tpl = scene:Get_Local_Component('ConstrainCursorBG_Quad')
    local tab_on = last.off and on_tpl and clone_leaf(on_tpl, last.off:Get_Parent(), 'ModsOn_Quad', off_rect)

    tab_btn:Set_Hidden(false)
    tab_btn:Enable_Mouse_Collision(true)
    tab_btn:Set_Is_Event_Source(true)
    set_tooltip(tab_btn, 'TEXT_V2_MODS_TOOLTIP')
    if tab_title then
        tab_title:Set_Hidden(false)
        set_text_label(tab_title, 'TEXT_V2_MODS_TAB')
    end
    if tab_on then
        tab_on:Set_Tint(TAB_ON_R, TAB_ON_G, TAB_ON_B, 1.0)
        tab_on:Set_Hidden(true)
    end
    return {
        button = tab_btn,
        title = tab_title,
        off = tab_off,
        on = tab_on,
    }
end

---Attach the 5th MODS tab directly inside the stock Options scene.
---@param scene any
---@return boolean
function M.attach(scene)
    M.init_client()
    if not scene or type(scene.Get_Local_Component) ~= 'function' then
        return false
    end
    local store = get_store()
    if store.active_state and store.active_state.scene == scene and scene_alive(store.active_state) then
        store.active_state.sync_requested = false
        return true
    end
    if scene:Get_Local_Component('Mods_Settings_Button') then
        return true
    end
    local tabs = collect_stock_tabs(scene)
    local last = tabs[4]
    local main_group = scene:Get_Local_Component('Main_Group')
    if not (last and last.button and main_group) then
        return false
    end
    local tab_widgets = build_mods_tab_widgets(scene, tabs)
    if not tab_widgets then
        return false
    end

    if store.active_state then
        store.active_state.closed = true
    end
    local state = {
        scene = scene,
        main_group = main_group,
        active = false,
        closed = false,
        rebuilding = false,
        sync_requested = false,
        tab_button = tab_widgets.button,
        tab_title = tab_widgets.title,
        tab_off_frame = tab_widgets.off,
        tab_on_quad = tab_widgets.on,
        stock_tabs = tabs,
        layout = measure_row_layout(scene, main_group),
        pool = { headers = {}, bools = {}, sliders = {}, enums = {} },
        page = 1,
        pager = nil,
    }
    set_mods_tab_visual(state, false)
    wire_scene_events(state)
    store.active_state = state
    print('[ModSettings] hooked UI_GameOptionsConsolidated')
    return true
end

---Attach an optional trace callback for TEST kits and offline tests.
---@param fn (fun(tag: string))?
function M.attach_trace(fn)
    local store = get_store()
    store.trace_fn = type(fn) == 'function' and fn or nil
end

---Reset client UI state (used by offline tests).
function M._reset_for_test()
    local store = fallback_store
    if store and store.active_state then
        store.active_state.closed = true
    end
    fallback_store = nil
    ModSettings = nil
end

return M
