local Registry = require('ModSettings.Registry')

---@class ModSettingsUIState
---@field scene any
---@field active boolean
---@field closed boolean
---@field tab_button any
---@field tab_title any
---@field tab_off_frame any
---@field tab_on_group any
---@field tab_anim_group any
---@field mods_group any
---@field stock_tabs table[]
---@field row_signals any[]
---@field persistent_signals any[]

---@class ModSettingsUI
local M = {}

local INACTIVE_R, INACTIVE_G, INACTIVE_B = 0.5625, 0.5273, 0.4844
local ACTIVE_R, ACTIVE_G, ACTIVE_B = 0.8242, 0.8047, 0.7617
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
    {
        id = 'credits',
        button = 'Credits_Button',
        title = 'CreditsTitle_Text',
        off = 'CreditsOff_Frame',
        on = 'CreditsOnFrames_Group',
        anim = 'CreditsAnimFrames_Group',
        panel = nil,
    },
}

local client_reg = Registry.new()
local client_net_bound = false
local specs_probed = false
---@type table?
local net_api = nil
---@type ModSettingsUIState?
local active_state = nil

---@param sfx_name string
local function play_sfx(sfx_name)
    local fn = type(Client_Start_SFX_Event_2D) == 'function' and Client_Start_SFX_Event_2D
        or (
            net_api
            and type(net_api.Client_Start_SFX_Event_2D) == 'function'
            and net_api.Client_Start_SFX_Event_2D
        )
    if fn then
        pcall(fn, sfx_name)
    end
end

---@param msg string
---@param payload string
local function send_server_message(msg, payload)
    local api = (PGGame and type(PGGame.Server_Send_Network_Message) == 'function' and PGGame)
        or (net_api and type(net_api.Server_Send_Network_Message) == 'function' and net_api)
    if api then
        api.Server_Send_Network_Message(msg, payload)
    end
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
    if not widget or type(tip) ~= 'string' or #tip == 0 then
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

---@param mod_id string
---@param key string
---@param raw_val any
---@param send_net boolean
---@return boolean|number|string|nil
local function apply_setting(mod_id, key, raw_val, send_net)
    local val, changed, clamped = Registry.set(client_reg, mod_id, key, raw_val)
    if val == nil then
        return nil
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
    if send_net then
        local payload = Registry.encode_set(mod_id, key, val)
        if payload then
            send_server_message('MODSETTINGS_SET', payload)
        end
    end
    return val
end

---@return table
local function build_global_facade()
    return {
        Register = function(spec)
            return Registry.register(client_reg, spec)
        end,
        Get = function(mod_id, key)
            return Registry.get(client_reg, mod_id, key)
        end,
        Set = function(mod_id, key, val)
            return apply_setting(mod_id, key, val, true)
        end,
        OnChange = function(mod_id, key, fn)
            return Registry.on_change(client_reg, mod_id, key, fn)
        end,
        List = function()
            return Registry.list(client_reg)
        end,
        ResetMod = function(mod_id)
            return Registry.reset_mod(client_reg, mod_id)
        end,
        ResetAll = function()
            return Registry.reset_all(client_reg)
        end,
        DrainPending = function()
            return Registry.drain_pending(client_reg, ModSettingsPending)
        end,
        EncodeSpec = Registry.encode_spec,
        DecodeSpec = Registry.decode_spec,
        EncodeSet = Registry.encode_set,
        DecodeSet = Registry.decode_set,
    }
end

local rebuild_rows

---@param msg any
---@param param any
local function on_client_network_message(msg, param)
    if msg ~= 'MODSETTINGS_REGISTER' then
        return
    end
    local spec = Registry.decode_spec(param)
    if not spec then
        return
    end
    local ok, mod_id = Registry.register(client_reg, spec)
    if ok then
        print('[ModSettings] net register mod=' .. mod_id)
        if active_state and active_state.active and not active_state.closed then
            rebuild_rows(active_state)
        end
    end
end

---Initialize client registry facade, pending queue, and network listener.
---@param api table?
function M.init_client(api)
    if type(api) == 'table' then
        net_api = api
    end
    if type(ModSettings) ~= 'table' then
        ModSettings = build_global_facade()
    end
    Registry.drain_pending(client_reg, ModSettingsPending)
    if not specs_probed then
        specs_probed = true
        pcall(function()
            require('ModSettings.Specs.Index')
        end)
        Registry.drain_pending(client_reg, ModSettingsPending)
    end
    if not client_net_bound then
        local reg_api = (PGGame and type(PGGame.Register_Network_Message_Handler) == 'function' and PGGame)
            or (net_api and type(net_api.Register_Network_Message_Handler) == 'function' and net_api)
        if reg_api then
            reg_api.Register_Network_Message_Handler(on_client_network_message)
            client_net_bound = true
        end
    end
end

---@param list any[]
local function clear_signals(list)
    if type(Unregister_GUI_Event_Signal) ~= 'function' then
        for i = 1, #list do
            list[i] = nil
        end
        return
    end
    for i = 1, #list do
        pcall(Unregister_GUI_Event_Signal, list[i])
        list[i] = nil
    end
end

---@param list any[]
---@param event_name string
---@param target any
---@param fn function
local function bind_signal(list, event_name, target, fn)
    if not target or type(Register_GUI_Event_Signal) ~= 'function' then
        return
    end
    local sig = Register_GUI_Event_Signal(event_name, target, fn)
    if sig ~= nil then
        list[#list + 1] = sig
    end
end

---@param state ModSettingsUIState
local function set_mods_tab_visual(state, is_active)
    if state.tab_on_group then
        state.tab_on_group:Set_Hidden(not is_active)
    end
    if state.tab_off_frame then
        state.tab_off_frame:Set_Hidden(is_active)
        if not is_active then
            state.tab_off_frame:Set_Tint(INACTIVE_R, INACTIVE_G, INACTIVE_B, 1.0)
        end
    end
    if state.tab_anim_group then
        state.tab_anim_group:Set_Hidden(true)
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

---@param tpl any
---@param parent any
---@param name string
---@return any
local function clone_with_bounds(tpl, parent, name)
    if not tpl or not parent then
        return nil
    end
    local obj = tpl:Clone(parent, name)
    if not obj then
        return nil
    end
    local b = tpl:Get_Bounds()
    if b then
        obj:Set_Bounds(b.x, b.y, b.width, b.height)
    end
    return obj
end

---@param scene any
---@return table
local function measure_row_layout(scene)
    local row_a = scene:Get_Local_Component('ConstrainCursorGroup')
    local row_b = scene:Get_Local_Component('ProfanityFilterGroup')
    local ba = row_a and row_a:Get_Bounds() or { x = 0.02, y = 0.05, width = 0.92, height = 0.055 }
    local bb = row_b and row_b:Get_Bounds() or nil
    local stride = bb and math.abs(bb.y - ba.y) or (ba.height * 1.15)
    if stride <= 0 then
        stride = ba.height * 1.15
    end
    return {
        x = ba.x,
        start_y = ba.y,
        width = ba.width,
        height = ba.height,
        stride = stride,
        even_group = row_a,
        odd_group = row_b or row_a,
    }
end

---@param state ModSettingsUIState
---@param layout table
---@param row_idx integer
---@param text string
local function add_section_header(state, layout, row_idx, text)
    local scene = state.scene
    local tpl_text = scene:Get_Local_Component('BasicVideo_Text')
        or scene:Get_Local_Component('ConstrainCursorText')
    if not tpl_text or not state.mods_group then
        return
    end
    local y = layout.start_y + ((row_idx - 1) * layout.stride)
    local hdr = tpl_text:Clone(state.mods_group, 'V2ModHdr_' .. tostring(row_idx))
    if not hdr then
        return
    end
    hdr:Set_Bounds(layout.x, y, layout.width, layout.height)
    hdr:Set_Hidden(false)
    hdr:Set_Tint(ACTIVE_R, ACTIVE_G, ACTIVE_B, 1.0)
    set_text_label(hdr, text)
end

---@param state ModSettingsUIState
---@param layout table
---@param row_idx integer
---@return any
local function create_row_shell(state, layout, row_idx)
    local is_odd = (row_idx % 2 == 0)
    local tpl_group = is_odd and layout.odd_group or layout.even_group
    if not tpl_group or not state.mods_group then
        return nil
    end
    local row = tpl_group:Clone(state.mods_group, 'V2ModRow_' .. tostring(row_idx))
    if not row then
        return nil
    end
    row:Remove_All_Children()
    local y = layout.start_y + ((row_idx - 1) * layout.stride)
    row:Set_Bounds(layout.x, y, layout.width, layout.height)
    row:Set_Hidden(false)
    local bg_name = is_odd and 'ProfanityFilterBG_Quad' or 'ConstrainCursorBG_Quad'
    local bg = clone_with_bounds(state.scene:Get_Local_Component(bg_name), row, 'V2ModBG_' .. tostring(row_idx))
    if bg then
        bg:Set_Hidden(false)
    end
    return row
end

---@param state ModSettingsUIState
---@param row any
---@param row_idx integer
---@param mod_id string
---@param item ModSettingsItemSpec
local function populate_bool_row(state, row, row_idx, mod_id, item)
    local scene = state.scene
    local lbl = clone_with_bounds(
        scene:Get_Local_Component('ConstrainCursorText'),
        row,
        'V2ModLbl_' .. tostring(row_idx)
    )
    local btn = clone_with_bounds(
        scene:Get_Local_Component('ConstrainCursorButton'),
        row,
        'V2ModBool_' .. tostring(row_idx)
    )
    if lbl then
        lbl:Set_Hidden(false)
        set_text_label(lbl, item.label)
        set_tooltip(lbl, item.tooltip)
    end
    if not btn then
        return
    end
    btn:Set_Hidden(false)
    btn:Enable_Mouse_Collision(true)
    btn:Set_Is_Event_Source(true)
    if type(btn.Set_Is_Automated) == 'function' then
        btn:Set_Is_Automated(false)
    end
    btn:Set_Check_State(Registry.get(client_reg, mod_id, item.key) == true and 1 or 0)
    set_tooltip(btn, item.tooltip)
    bind_signal(state.row_signals, 'Button_Clicked', btn, function()
        local cur = Registry.get(client_reg, mod_id, item.key) == true
        local updated = apply_setting(mod_id, item.key, not cur, true)
        btn:Set_Check_State(updated == true and 1 or 0)
        play_sfx(SFX_CHECK)
    end)
end

---@param state ModSettingsUIState
---@param row any
---@param row_idx integer
---@param mod_id string
---@param item ModSettingsItemSpec
local function populate_slider_row(state, row, row_idx, mod_id, item)
    local scene = state.scene
    local lbl =
        clone_with_bounds(scene:Get_Local_Component('ScrollSpeedText'), row, 'V2ModLbl_' .. tostring(row_idx))
    local sld =
        clone_with_bounds(scene:Get_Local_Component('ScrollSpeedSlider'), row, 'V2ModSld_' .. tostring(row_idx))
    local val_txt = clone_with_bounds(
        scene:Get_Local_Component('ScrollSpeedValue_Text'),
        row,
        'V2ModVal_' .. tostring(row_idx)
    )
    if lbl then
        lbl:Set_Hidden(false)
        set_text_label(lbl, item.label)
        set_tooltip(lbl, item.tooltip)
    end
    local cur = tonumber(Registry.get(client_reg, mod_id, item.key)) or tonumber(item.default) or 0
    if val_txt then
        val_txt:Set_Hidden(false)
        set_text_label(val_txt, format_value(item, cur))
    end
    if not sld then
        return
    end
    sld:Set_Hidden(false)
    sld:Enable_Mouse_Collision(true)
    sld:Set_Is_Event_Source(true)
    sld:Set_Value(item.min or 0, item.max or 100, item.step or 1, cur, false)
    set_tooltip(sld, item.tooltip)
    bind_signal(state.row_signals, 'Slider_Bar_Value_Changed', sld, function()
        local raw = sld:Get_Value(item.min or 0, item.max or 100)
        local updated = apply_setting(mod_id, item.key, raw, true)
        if val_txt and updated ~= nil then
            set_text_label(val_txt, format_value(item, updated))
        end
        play_sfx(SFX_SLIDER)
    end)
end

---@param state ModSettingsUIState
---@param row any
---@param row_idx integer
---@param mod_id string
---@param item ModSettingsItemSpec
local function populate_enum_row(state, row, row_idx, mod_id, item)
    local scene = state.scene
    local lbl =
        clone_with_bounds(scene:Get_Local_Component('AdapterSelectText'), row, 'V2ModLbl_' .. tostring(row_idx))
    local combo = clone_with_bounds(
        scene:Get_Local_Component('AdapterSelect_ComboBox'),
        row,
        'V2ModCmb_' .. tostring(row_idx)
    )
    if lbl then
        lbl:Set_Hidden(false)
        set_text_label(lbl, item.label)
        set_tooltip(lbl, item.tooltip)
    end
    if not combo then
        return
    end
    combo:Set_Hidden(false)
    combo:Enable_Mouse_Collision(true)
    combo:Set_Is_Event_Source(true)
    combo:Clear()
    local choices = item.choices or {}
    local cur = Registry.get(client_reg, mod_id, item.key)
    local idx_to_id = {}
    local selected_idx = nil
    for i = 1, #choices do
        local c = choices[i]
        local added = combo:Add_Item(c.label)
        local key_idx = added ~= nil and added or (i - 1)
        idx_to_id[key_idx] = c.id
        if c.id == cur then
            selected_idx = key_idx
        end
    end
    if selected_idx ~= nil then
        combo:Set_Selected_Index(selected_idx, false)
    end
    combo:Refresh()
    set_tooltip(combo, item.tooltip)
    local function on_selected()
        local sel = combo:Get_Selected_Index()
        local id = idx_to_id[sel]
        if id ~= nil then
            apply_setting(mod_id, item.key, id, true)
            play_sfx(SFX_COMBO)
        end
    end
    bind_signal(state.row_signals, 'Combo_Box_Selection_Changed', combo, on_selected)
    bind_signal(state.row_signals, 'List_Box_Selection_Changed', combo, on_selected)
end

---@param state ModSettingsUIState
rebuild_rows = function(state)
    clear_signals(state.row_signals)
    if not state.mods_group then
        return
    end
    state.mods_group:Remove_All_Children()
    local layout = measure_row_layout(state.scene)
    local mods = Registry.list(client_reg)
    local row_idx = 1
    if #mods == 0 then
        add_section_header(state, layout, row_idx, 'TEXT_V2_MODS_EMPTY')
        row_idx = row_idx + 1
    else
        for m = 1, #mods do
            local rec = mods[m]
            add_section_header(state, layout, row_idx, rec.title)
            row_idx = row_idx + 1
            for s = 1, #rec.settings do
                local item = rec.settings[s]
                local row = create_row_shell(state, layout, row_idx)
                if row then
                    if item.type == 'bool' then
                        populate_bool_row(state, row, row_idx, rec.mod_id, item)
                    elseif item.type == 'int' or item.type == 'float' then
                        populate_slider_row(state, row, row_idx, rec.mod_id, item)
                    elseif item.type == 'enum' then
                        populate_enum_row(state, row, row_idx, rec.mod_id, item)
                    end
                end
                row_idx = row_idx + 1
            end
        end
    end
    add_section_header(state, layout, row_idx, 'TEXT_V2_MODS_DLL_HEADER')
    add_section_header(state, layout, row_idx + 1, 'TEXT_V2_MODS_DLL_EMPTY')
end

---@param state ModSettingsUIState
local function activate_mods_tab(state)
    Registry.drain_pending(client_reg, ModSettingsPending)
    send_server_message('MODSETTINGS_REQUEST_SYNC', '')
    for i = 1, #state.stock_tabs do
        deactivate_stock_tab(state.stock_tabs[i])
    end
    state.active = true
    set_mods_tab_visual(state, true)
    rebuild_rows(state)
    if state.mods_group then
        state.mods_group:Set_Hidden(false)
    end
    play_sfx(SFX_TAB_CLICK)
    local mods = Registry.list(client_reg)
    local ids = {}
    for i = 1, #mods do
        ids[i] = mods[i].mod_id
    end
    print('[ModSettings] open count=' .. tostring(#ids) .. ' order=' .. table.concat(ids, ','))
end

---@param state ModSettingsUIState
---@param stock_tab table
local function on_stock_tab_clicked(state, stock_tab)
    if not state.active then
        return
    end
    state.active = false
    set_mods_tab_visual(state, false)
    if state.mods_group then
        state.mods_group:Set_Hidden(true)
    end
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

---@param state ModSettingsUIState
---@param reason string
local function cleanup_scene(state, reason)
    if state.closed then
        return
    end
    state.closed = true
    state.active = false
    clear_signals(state.row_signals)
    clear_signals(state.persistent_signals)
    if active_state == state then
        active_state = nil
    end
    print('[ModSettings] close reason=' .. reason)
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
            panel = sp.panel and scene:Get_Local_Component(sp.panel) or nil,
        }
    end
    return tabs
end

---@param widget any
---@param dx number
---@param dy number
local function translate_if(widget, dx, dy)
    if widget and type(widget.Translate) == 'function' then
        widget:Translate(dx, dy)
    end
end

---@param scene any
---@param tabs table[]
---@return number, number
local function compute_tab_offset(scene, tabs)
    local b_prev = tabs[4] and tabs[4].button and tabs[4].button:Get_Bounds()
    local b_last = tabs[5] and tabs[5].button and tabs[5].button:Get_Bounds()
    if not (b_prev and b_last) then
        return 0, 0
    end
    local dx = b_last.x - b_prev.x
    local dy = b_last.y - b_prev.y
    local bg = scene:Get_Local_Component('BG_1')
    local bg_b = bg and bg:Get_Bounds() or nil
    if bg_b and math.abs(dx) >= math.abs(dy) then
        local right = b_last.x + dx + b_last.width
        local limit = bg_b.x + bg_b.width
        if right > limit then
            dx = limit - (b_last.x + b_last.width)
        end
    end
    return dx, dy
end

---@param tpl any
---@param name string
---@return any
local function clone_sibling(tpl, name)
    if not tpl then
        return nil
    end
    local parent = tpl:Get_Parent()
    if not parent then
        return nil
    end
    return tpl:Clone(parent, name)
end

---@param state ModSettingsUIState
local function wire_scene_events(state)
    local scene = state.scene
    bind_signal(state.persistent_signals, 'Button_Clicked', state.tab_button, function()
        activate_mods_tab(state)
    end)
    bind_signal(state.persistent_signals, 'Mouse_On', state.tab_button, function()
        if not state.active and state.tab_title then
            state.tab_title:Set_Tint(ACTIVE_R, ACTIVE_G, ACTIVE_B, 1.0)
        end
    end)
    bind_signal(state.persistent_signals, 'Mouse_Off', state.tab_button, function()
        if not state.active and state.tab_title then
            state.tab_title:Set_Tint(INACTIVE_R, INACTIVE_G, INACTIVE_B, 1.0)
        end
    end)
    for i = 1, #state.stock_tabs do
        local tab = state.stock_tabs[i]
        bind_signal(state.persistent_signals, 'Button_Clicked', tab.button, function()
            on_stock_tab_clicked(state, tab)
        end)
    end
    bind_signal(state.persistent_signals, 'Button_Clicked', scene:Get_Local_Component('Okay_Button'), function()
        cleanup_scene(state, 'ok')
    end)
    bind_signal(
        state.persistent_signals,
        'Button_Clicked',
        scene:Get_Local_Component('Cancel_Button'),
        function()
            cleanup_scene(state, 'cancel')
        end
    )
    bind_signal(state.persistent_signals, 'Game_Command', scene, function(_, _, _, _, data)
        if type(data) == 'table' and data.GameCommand == 'COMMAND_DISMISS_DIALOG' then
            cleanup_scene(state, 'dismiss')
        end
    end)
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

---Attach the 6th MODS tab directly inside the stock Options scene.
---@param scene any
---@return boolean
function M.attach(scene)
    M.init_client()
    if not scene or type(scene.Get_Local_Component) ~= 'function' then
        return false
    end
    local tabs = collect_stock_tabs(scene)
    local credits = tabs[5]
    local main_group = scene:Get_Local_Component('Main_Group')
    local general_group = scene:Get_Local_Component('General_Group')
    if not (credits and credits.button and main_group and general_group) then
        return false
    end

    local tab_btn = clone_sibling(credits.button, 'Mods_Settings_Button')
    local tab_title = clone_sibling(credits.title, 'ModsTitle_Text')
    local tab_off = clone_sibling(credits.off, 'ModsOff_Frame')
    local tab_on = clone_sibling(credits.on, 'ModsOnFrames_Group')
    local tab_anim = clone_sibling(credits.anim, 'ModsAnimFrames_Group')
    if not tab_btn then
        return false
    end

    local dx, dy = compute_tab_offset(scene, tabs)
    translate_if(tab_btn, dx, dy)
    translate_if(tab_title, dx, dy)
    translate_if(tab_off, dx, dy)
    translate_if(tab_on, dx, dy)
    translate_if(tab_anim, dx, dy)

    tab_btn:Set_Hidden(false)
    tab_btn:Enable_Mouse_Collision(true)
    tab_btn:Set_Is_Event_Source(true)
    set_tooltip(tab_btn, 'TEXT_V2_MODS_TOOLTIP')
    if tab_title then
        tab_title:Set_Hidden(false)
        set_text_label(tab_title, 'TEXT_V2_MODS_TAB')
    end

    local mods_group = general_group:Clone(main_group, 'V2_Mods_Group')
    if not mods_group then
        return false
    end
    mods_group:Remove_All_Children()
    mods_group:Set_Hidden(true)

    local state = {
        scene = scene,
        active = false,
        closed = false,
        tab_button = tab_btn,
        tab_title = tab_title,
        tab_off_frame = tab_off,
        tab_on_group = tab_on,
        tab_anim_group = tab_anim,
        mods_group = mods_group,
        stock_tabs = tabs,
        row_signals = {},
        persistent_signals = {},
    }
    set_mods_tab_visual(state, false)
    wire_scene_events(state)
    active_state = state
    print('[ModSettings] hooked UI_GameOptionsConsolidated')
    return true
end

---Reset client UI state (used by offline tests).
function M._reset_for_test()
    if active_state then
        clear_signals(active_state.row_signals)
        clear_signals(active_state.persistent_signals)
    end
    active_state = nil
    client_reg = Registry.new()
    client_net_bound = false
    specs_probed = false
    net_api = nil
end

return M
