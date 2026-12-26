local Registry = require('ModSettings.Registry')

---@class ModSettingsSharedStore
---@field reg ModSettingsRegistry
---@field net_bound boolean
---@field specs_probed boolean
---@field net_api table?
---@field active_state ModSettingsUIState?
---@field net_window_sec integer
---@field net_window_count integer
---@field net_window_dropped boolean
---@field net_clock_warned boolean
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
            net_bound = false,
            specs_probed = false,
            net_api = nil,
            active_state = nil,
            net_window_sec = -1,
            net_window_count = 0,
            net_window_dropped = false,
            net_clock_warned = false,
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
    local fn = type(Client_Start_SFX_Event_2D) == 'function' and Client_Start_SFX_Event_2D
        or (
            store.net_api
            and type(store.net_api.Client_Start_SFX_Event_2D) == 'function'
            and store.net_api.Client_Start_SFX_Event_2D
        )
    if fn then
        pcall(fn, sfx_name)
    end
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

---@param widget any
---@param label string
local function set_text_label(widget, label)
    if not widget or type(label) ~= 'string' then
        return
    end
    if string.sub(label, 1, 5) ~= 'TEXT_' and type(widget.Set_Formatted_Text) == 'function' then
        widget:Set_Formatted_Text('TEXT_V2_MODS_RAW', label)
    elseif type(widget.Set_Text) == 'function' then
        widget:Set_Text(label)
    end
end

---@param widget any
---@param tip string?
local function set_tooltip(widget, tip)
    if not widget then
        return
    end
    if type(tip) ~= 'string' or #tip == 0 then
        if type(widget.Set_Tooltip_Preformatted_Text) == 'function' then
            widget:Set_Tooltip_Preformatted_Text('', false)
        end
        return
    end
    if string.sub(tip, 1, 5) == 'TEXT_' and type(widget.Set_Tooltip_Text_ID) == 'function' then
        widget:Set_Tooltip_Text_ID(tip)
    elseif type(widget.Set_Tooltip_Preformatted_Text) == 'function' then
        widget:Set_Tooltip_Preformatted_Text(tip, false)
    end
end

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
---@return boolean|number|string|nil, boolean
apply_setting = function(store, mod_id, key, raw_val, send_net)
    local val, changed, clamped = Registry.set(store.reg, mod_id, key, raw_val)
    if val == nil then
        return nil, false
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
    if send_net and changed then
        local payload = Registry.encode_set(mod_id, key, val)
        if payload then
            send_server_message(store, 'MODSETTINGS_SET', payload)
        end
    end
    return val, changed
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
            return Registry.register(store.reg, spec)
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

---@param state ModSettingsUIState?
---@return boolean
scene_alive = function(state)
    if not state or state.closed or not state.scene then
        return false
    end
    if type(state.scene.Is_Valid) == 'function' then
        local ok, valid = pcall(state.scene.Is_Valid, state.scene)
        if not ok or not valid then
            state.closed = true
            return false
        end
    end
    return true
end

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
        pcall(function()
            require('ModSettings.Specs.Index')
        end)
        Registry.drain_pending(store.reg, ModSettingsPending)
    end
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

---@param event_name string
---@param target any
---@param fn function
local function bind_signal(event_name, target, fn)
    if not target or type(Register_GUI_Event_Signal) ~= 'function' then
        return
    end
    Register_GUI_Event_Signal(event_name, target, fn)
end

---@param widget any
---@return table?
local function get_world_rect(widget)
    if not widget then
        return nil
    end
    if type(widget.Get_World_Bounds) == 'function' then
        local wb = widget:Get_World_Bounds()
        if wb and wb.width > 0 and wb.height > 0 then
            return wb
        end
    end
    if type(widget.Get_Bounds) == 'function' then
        return widget:Get_Bounds()
    end
    return nil
end

---@param wb table?
---@param parent_wb table?
---@return table?
local function to_parent_local(wb, parent_wb)
    if not wb then
        return nil
    end
    if not parent_wb or parent_wb.width <= 0 or parent_wb.height <= 0 then
        return { x = wb.x, y = wb.y, width = wb.width, height = wb.height }
    end
    return {
        x = (wb.x - parent_wb.x) / parent_wb.width,
        y = (wb.y - parent_wb.y) / parent_wb.height,
        width = wb.width / parent_wb.width,
        height = wb.height / parent_wb.height,
    }
end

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

---@param tpl any
---@param parent any
---@param name string
---@param rect table?
---@return any
local function clone_leaf(tpl, parent, name, rect)
    if not tpl or not parent then
        return nil
    end
    local obj = tpl:Clone(parent, name)
    if not obj then
        return nil
    end
    if type(obj.Clear_User_ID) == 'function' then
        obj:Clear_User_ID()
    end
    -- Clones inherit disabled state from templates (e.g. windowed-mode ConstrainCursorButton); always re-enable.
    if type(obj.Enable) == 'function' then
        obj:Enable(true)
    end
    if type(obj.Set_Tooltip_Preformatted_Text) == 'function' then
        obj:Set_Tooltip_Preformatted_Text('', false)
    end
    if type(obj.Enable_Mouse_Collision) == 'function' then
        obj:Enable_Mouse_Collision(false)
    end
    if rect then
        obj:Set_Bounds(rect.x, rect.y, rect.width, rect.height)
    end
    return obj
end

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

-- Reuse pooled leaf widgets via Set_Hidden: Remove_All_Children and Unregister_GUI_Event_Signal crash Options on Esc.
---@param state ModSettingsUIState
local function hide_all_pool(state)
    hide_slot_list(state.pool.headers)
    hide_slot_list(state.pool.bools)
    hide_slot_list(state.pool.sliders)
    hide_slot_list(state.pool.enums)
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
            -- Stock checkboxes emit Button_Set_Checked/Unchecked; Button_Clicked stays deduped via next_val == cur.
            bind_signal('Button_Set_Checked', slot.ctrl, function()
                emit_trace(get_store(), 'bool_btn_signal')
                invoke_slot_change(state, slot, true)
            end)
            bind_signal('Button_Set_Unchecked', slot.ctrl, function()
                emit_trace(get_store(), 'bool_btn_signal')
                invoke_slot_change(state, slot, false)
            end)
            bind_signal('Button_Clicked', slot.ctrl, function()
                emit_trace(get_store(), 'bool_btn_signal')
                invoke_slot_change(state, slot, nil)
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
local function place_header(state, slot, row_idx, text)
    local lo = state.layout
    local y = lo.start_y + ((row_idx - 1) * lo.stride)
    if not slot.lbl then
        return
    end
    slot.lbl:Set_Bounds(lo.lbl_x, y + lo.lbl_dy, lo.row_w * 0.9, lo.lbl_h)
    slot.lbl:Set_Tint(ACTIVE_R, ACTIVE_G, ACTIVE_B, 1.0)
    set_text_label(slot.lbl, text)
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

-- Sync checkbox visuals without firing Button_Clicked (Set_Check_State has no fire_event=false flag).
---@param ctrl any
---@param checked boolean
local function set_checkbox_silent(ctrl, checked)
    if not ctrl then
        return
    end
    local want = checked == true
    if type(ctrl.Get_Check_State) == 'function' and (ctrl:Get_Check_State() == 1) == want then
        return
    end
    if type(ctrl.Set_Checked) == 'function' then
        ctrl:Set_Checked(want, false, true)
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
        local next_val
        if forced_val ~= nil then
            next_val = forced_val == true
        elseif slot.ctrl and type(slot.ctrl.Get_Check_State) == 'function' then
            next_val = slot.ctrl:Get_Check_State() == 1
        else
            next_val = not cur
        end
        if next_val == cur then
            return
        end
        local updated = apply_setting(store, mod_id, item.key, next_val, true)
        if updated ~= nil then
            set_checkbox_silent(slot.ctrl, updated == true)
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
        local updated = apply_setting(store, mod_id, item.key, raw, true)
        if slot.val and updated ~= nil then
            set_text_label(slot.val, format_value(item, updated))
        end
        play_sfx(store, SFX_SLIDER)
    end
end

---@param state ModSettingsUIState
---@param slot table
---@param row_idx integer
---@param mod_id string
---@param item ModSettingsItemSpec
local function place_enum_row(state, slot, row_idx, mod_id, item)
    local lo = state.layout
    local _, store = place_row_chrome(state, slot, row_idx, item, lo.cmb_x, lo.cmb_dy, lo.cmb_w, lo.cmb_h)
    if not slot.ctrl then
        return
    end
    slot.ctrl:Clear()
    local choices = item.choices or {}
    local cur = Registry.get(store.reg, mod_id, item.key)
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
        if id ~= nil then
            apply_setting(store, mod_id, item.key, id, true)
            play_sfx(store, SFX_COMBO)
        end
    end
end

---@param state ModSettingsUIState
---@param counts table
---@param row_idx integer
---@param mod_id string
---@param item ModSettingsItemSpec
local function render_setting_item(state, counts, row_idx, mod_id, item)
    if item.type == 'bool' then
        counts.bools = counts.bools + 1
        place_bool_row(state, get_bool_slot(state, counts.bools, row_idx), row_idx, mod_id, item)
    elseif item.type == 'int' or item.type == 'float' then
        counts.sliders = counts.sliders + 1
        place_slider_row(state, get_slider_slot(state, counts.sliders, row_idx), row_idx, mod_id, item)
    elseif item.type == 'enum' then
        counts.enums = counts.enums + 1
        place_enum_row(state, get_enum_slot(state, counts.enums, row_idx), row_idx, mod_id, item)
    end
end

---@param state ModSettingsUIState
local function rebuild_rows_inner(state)
    hide_all_pool(state)
    local store = get_store()
    local mods = Registry.list(store.reg)
    local counts = { headers = 0, bools = 0, sliders = 0, enums = 0 }
    local max_rows = state.layout.max_rows or 12
    local row_idx = 1
    if #mods == 0 then
        counts.headers = counts.headers + 1
        place_header(state, get_header_slot(state, counts.headers), row_idx, 'TEXT_V2_MODS_EMPTY')
        row_idx = row_idx + 1
    else
        for m = 1, #mods do
            if row_idx > max_rows - 2 then
                break
            end
            local rec = mods[m]
            counts.headers = counts.headers + 1
            place_header(state, get_header_slot(state, counts.headers), row_idx, rec.title)
            row_idx = row_idx + 1
            for s = 1, #rec.settings do
                if row_idx > max_rows - 2 then
                    break
                end
                render_setting_item(state, counts, row_idx, rec.mod_id, rec.settings[s])
                row_idx = row_idx + 1
            end
        end
    end
    if row_idx < max_rows - 1 then
        row_idx = row_idx + 1
    end
    if row_idx <= max_rows then
        counts.headers = counts.headers + 1
        place_header(state, get_header_slot(state, counts.headers), row_idx, 'TEXT_V2_MODS_DLL_HEADER')
    end
    if row_idx + 1 <= max_rows then
        counts.headers = counts.headers + 1
        place_header(state, get_header_slot(state, counts.headers), row_idx + 1, 'TEXT_V2_MODS_DLL_EMPTY')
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

---Open the stock confirmation dialog for restart-required changes (used by PR 3 DLL toggles).
---@param on_confirm fun()
---@return boolean
function M.prompt_restart(on_confirm)
    if type(GUI_Construct_Dialog_Params) ~= 'function' or type(GUI_Display_Dialog_Box) ~= 'function' then
        return false
    end
    local params = GUI_Construct_Dialog_Params(
        'V2ModSettingsRestart',
        'TEXT_V2_MODS_RESTART_PROMPT',
        function(_, idx)
            if idx == 1 and type(on_confirm) == 'function' then
                on_confirm()
            end
        end
    )
    if type(params) == 'table' then
        params.Button1Text = 'TEXT_V2_MODS_RESTART_YES'
        params.Button2Text = 'TEXT_V2_MODS_RESTART_NO'
        params.CancelButtonIndex = 2
        GUI_Display_Dialog_Box(params)
        return true
    end
    return false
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
