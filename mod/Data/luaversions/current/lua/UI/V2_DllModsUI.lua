local ModStore = require('ModSettings.ModStore')

---@class DllRowSlot
---@field bg any
---@field chk any
---@field name_lbl any
---@field status_lbl any
---@field entry_idx integer?
---@field busy boolean

---@class DllWarnModal
---@field backdrop any
---@field panel any
---@field title any
---@field body any
---@field dont_show_chk any
---@field dont_show_lbl any
---@field confirm_btn any
---@field cancel_btn any
---@field busy boolean

---@class DllModsUIState
---@field scene any
---@field container any
---@field templates table
---@field stock_widgets any[]
---@field tab_mods_btn any
---@field tab_dlls_btn any
---@field apply_btn any
---@field rows DllRowSlot[]
---@field modal DllWarnModal?
---@field entries DllModEntry[]
---@field ui_prefs ModSettingsUiPrefs
---@field active_tab 'mods'|'dlls'
---@field modal_open boolean
---@field modal_dont_show boolean
---@field pending_enable_idx integer?
---@field is_test_kit boolean
---@field stock_confirm_fn (fun(): boolean)?
---@field last_restart_mode string?
---@field closed boolean

---@class DllModsUI
local M = {}

local COLOR_TAB_ON = { 0.85, 0.82, 0.76, 1.0 }
local COLOR_TAB_OFF = { 0.55, 0.52, 0.48, 1.0 }
local COLOR_WARN_BG = { 0.08, 0.08, 0.08, 0.92 }
local COLOR_BACKDROP = { 0.0, 0.0, 0.0, 0.65 }
local MAX_VISIBLE_ROWS = 10

local STOCK_LIST_CANDIDATES = {
    'Mods_ListBox',
    'ModList_Group',
    'ModsList_Group',
    'Mod_List_Group',
    'Mod_Details_Group',
    'ModDetails_Group',
}

local STATUS_LABELS = {
    loaded = 'TEXT_V2_DLL_STATUS_LOADED',
    pending_on = 'TEXT_V2_DLL_STATUS_PENDING_ON',
    pending_off = 'TEXT_V2_DLL_STATUS_PENDING_OFF',
    not_loaded = 'TEXT_V2_DLL_STATUS_NOT_LOADED',
    crashed_auto_disabled = 'TEXT_V2_DLL_STATUS_CRASHED',
    paused_updated_reconfirm = 'TEXT_V2_DLL_STATUS_UPDATED',
    incompatible_build = 'TEXT_V2_DLL_STATUS_INCOMPATIBLE',
    missing_dependency = 'TEXT_V2_DLL_STATUS_MISSING_DEP',
    dependency_cycle = 'TEXT_V2_DLL_STATUS_DEP_CYCLE',
    load_failed = 'TEXT_V2_DLL_STATUS_LOAD_FAILED',
    init_failed = 'TEXT_V2_DLL_STATUS_INIT_FAILED',
}

M.STATUS_LABELS = STATUS_LABELS

---@type DllModsUIState?
local active_state = nil

---@param state DllModsUIState?
---@return boolean
local function is_alive(state)
    local sc = state and not state.closed and state.scene or nil
    if not sc then
        return false
    end
    local fn = sc.Is_Valid
    if type(fn) ~= 'function' then
        return true
    end
    local ok, valid = pcall(fn, sc)
    if ok and valid then
        return true
    end
    state.closed = true
    return false
end

---@param sfx string
local function sfx_2d(sfx)
    if type(Client_Start_SFX_Event_2D) == 'function' then
        pcall(Client_Start_SFX_Event_2D, sfx)
    end
end

---@param ev string
---@param widget any
---@param handler function
local function connect_gui(ev, widget, handler)
    if widget and type(Register_GUI_Event_Signal) == 'function' then
        Register_GUI_Event_Signal(ev, widget, handler)
    end
end

---@param widget any
---@param text string
local function assign_label(widget, text)
    if not widget or type(text) ~= 'string' then
        return
    end
    if string.sub(text, 1, 5) == 'TEXT_' then
        if type(widget.Set_Text) == 'function' then
            widget:Set_Text(text)
        end
    elseif type(widget.Set_Formatted_Text) == 'function' then
        widget:Set_Formatted_Text('TEXT_V2_MODS_RAW', text)
    elseif type(widget.Set_Text) == 'function' then
        widget:Set_Text(text)
    end
end

---@param widget any
---@param checked boolean
local function sync_checkbox(widget, checked)
    if not widget then
        return
    end
    local want = checked == true
    if type(widget.Get_Check_State) == 'function' and (widget:Get_Check_State() == 1) == want then
        return
    end
    if type(widget.Set_Checked) == 'function' then
        widget:Set_Checked(want, false, true)
    end
end

---@param tpl any
---@param parent any
---@param name string
---@param x number
---@param y number
---@param w number
---@param h number
---@param interactive boolean
---@return any
local function spawn_widget(tpl, parent, name, x, y, w, h, interactive)
    if not tpl or not parent then
        return nil
    end
    local node = tpl:Clone(parent, name)
    if not node then
        return nil
    end
    if type(node.Clear_User_ID) == 'function' then
        node:Clear_User_ID()
    end
    if type(node.Enable) == 'function' then
        node:Enable(true)
    end
    if type(node.Set_Bounds) == 'function' then
        node:Set_Bounds(x, y, w, h)
    end
    if type(node.Enable_Mouse_Collision) == 'function' then
        node:Enable_Mouse_Collision(interactive)
    end
    if interactive then
        if type(node.Set_Is_Event_Source) == 'function' then
            node:Set_Is_Event_Source(true)
        end
        if type(node.Set_Is_Automated) == 'function' then
            node:Set_Is_Automated(true)
        end
    end
    return node
end

---@param widget any
---@param color number[]
local function tint_widget(widget, color)
    if widget and type(widget.Set_Tint) == 'function' then
        widget:Set_Tint(color[1], color[2], color[3], color[4])
    end
end

---@param scene any
---@param names string[]
---@return any
local function first_component(scene, names)
    for i = 1, #names do
        local comp = scene:Get_Local_Component(names[i])
        if comp then
            return comp
        end
    end
    return nil
end

---@param scene any
---@return table?
local function resolve_templates(scene)
    local btn = first_component(scene, { 'Confirm_Button', 'Button_ModReference', 'Cancel_Button' })
    local txt = first_component(scene, { 'ModReference_Button_Text', 'Title_Text', 'Header_Text' }) or btn
    local chk = first_component(scene, { 'ModEnabled_CheckBox', 'Mod_CheckBox', 'CheckBox_Template' }) or btn
    local bg = first_component(scene, { 'ModRow_BG', 'ModReference_Center_Quad', 'ShadedBG', 'Black_BG' })
        or btn
    local backdrop = first_component(scene, { 'ShadedBG', 'Black_BG' }) or bg
    if not btn then
        return nil
    end
    return {
        btn = btn,
        txt = txt,
        chk = chk,
        bg = bg,
        backdrop = backdrop,
    }
end

---@param scene any
---@return any[]
local function collect_stock_list_widgets(scene)
    local list = {}
    for i = 1, #STOCK_LIST_CANDIDATES do
        local comp = scene:Get_Local_Component(STOCK_LIST_CANDIDATES[i])
        if comp then
            list[#list + 1] = comp
        end
    end
    return list
end

---@param entry DllModEntry
---@return string
local function format_entry_title(entry)
    if type(entry.version) == 'string' and #entry.version > 0 then
        return entry.name .. ' (' .. entry.version .. ')'
    end
    return entry.name
end

---@param status string
---@return string
local function status_text_id(status)
    return STATUS_LABELS[status] or 'TEXT_V2_DLL_STATUS_NOT_LOADED'
end

---@param slot DllRowSlot
---@param hidden boolean
local function set_row_hidden(slot, hidden)
    if slot.bg then
        slot.bg:Set_Hidden(hidden)
    end
    if slot.chk then
        slot.chk:Set_Hidden(hidden)
    end
    if slot.name_lbl then
        slot.name_lbl:Set_Hidden(hidden)
    end
    if slot.status_lbl then
        slot.status_lbl:Set_Hidden(hidden)
    end
end

---@param state DllModsUIState
local function hide_all_rows(state)
    for i = 1, #state.rows do
        set_row_hidden(state.rows[i], true)
    end
end

---@param state DllModsUIState
---@param hidden boolean
local function set_modal_hidden(state, hidden)
    local modal = state.modal
    if not modal then
        return
    end
    local parts = {
        modal.backdrop,
        modal.panel,
        modal.title,
        modal.body,
        modal.dont_show_chk,
        modal.dont_show_lbl,
        modal.confirm_btn,
        modal.cancel_btn,
    }
    for i = 1, #parts do
        if parts[i] then
            parts[i]:Set_Hidden(hidden)
        end
    end
end

local refresh_rows

---@param state DllModsUIState
---@param entry_idx integer
---@param enable_flag boolean
local function apply_entry_toggle(state, entry_idx, enable_flag)
    local entry = state.entries[entry_idx]
    if not entry then
        return
    end
    if enable_flag then
        entry.enabled = true
        entry.status = entry.loaded and 'loaded' or 'pending_on'
    else
        entry.enabled = false
        entry.status = entry.loaded and 'pending_off' or 'not_loaded'
    end
    sfx_2d('SFX_GUI_Default_Button_Checked')
    refresh_rows(state)
end

---@param state DllModsUIState
local function close_warning_modal(state)
    state.modal_open = false
    state.pending_enable_idx = nil
    state.modal_dont_show = false
    if state.modal and state.modal.dont_show_chk then
        sync_checkbox(state.modal.dont_show_chk, false)
    end
    set_modal_hidden(state, true)
end

---@param state DllModsUIState
local function on_modal_confirm(state)
    if not is_alive(state) or not state.modal_open then
        return
    end
    local idx = state.pending_enable_idx
    local remember = state.modal_dont_show == true
    close_warning_modal(state)
    if remember then
        state.ui_prefs.do_not_show_dll_warning = true
        ModStore.save_ui_prefs(state.ui_prefs)
    end
    if idx then
        apply_entry_toggle(state, idx, true)
    end
end

---@param state DllModsUIState
local function on_modal_cancel(state)
    if not is_alive(state) or not state.modal_open then
        return
    end
    close_warning_modal(state)
    refresh_rows(state)
end

---@param state DllModsUIState
---@param forced boolean?
local function on_modal_dont_show_toggle(state, forced)
    local modal = state.modal
    if not is_alive(state) or not state.modal_open or not modal or modal.busy then
        return
    end
    modal.busy = true
    local next_val
    if forced ~= nil then
        next_val = forced == true
    elseif modal.dont_show_chk and type(modal.dont_show_chk.Get_Check_State) == 'function' then
        next_val = modal.dont_show_chk:Get_Check_State() == 1
    else
        next_val = not state.modal_dont_show
    end
    state.modal_dont_show = next_val
    sync_checkbox(modal.dont_show_chk, next_val)
    modal.busy = false
end

---@param ctrl any
---@param callback fun(forced: boolean?)
local function bind_checkbox_signals(ctrl, callback)
    if not ctrl then
        return
    end
    connect_gui('Button_Set_Checked', ctrl, function()
        callback(true)
    end)
    connect_gui('Button_Set_Unchecked', ctrl, function()
        callback(false)
    end)
    connect_gui('Button_Clicked', ctrl, function()
        callback(nil)
    end)
end

---@param state DllModsUIState
---@return DllWarnModal
local function ensure_warning_modal(state)
    if state.modal then
        return state.modal
    end
    local t = state.templates
    local parent = state.container
    local backdrop = spawn_widget(t.backdrop, parent, 'V2DllWarn_Backdrop', 0.0, 0.0, 1.0, 1.0, true)
    tint_widget(backdrop, COLOR_BACKDROP)
    local panel = spawn_widget(t.bg, parent, 'V2DllWarn_Panel', 0.18, 0.22, 0.64, 0.52, true)
    tint_widget(panel, COLOR_WARN_BG)
    local title = spawn_widget(t.txt, parent, 'V2DllWarn_Title', 0.22, 0.26, 0.56, 0.06, false)
    assign_label(title, 'TEXT_V2_DLL_WARN_TITLE')
    local body = spawn_widget(t.txt, parent, 'V2DllWarn_Body', 0.22, 0.34, 0.56, 0.16, false)
    assign_label(body, 'TEXT_V2_DLL_WARN_BODY')
    local dont_chk = spawn_widget(t.chk, parent, 'V2DllWarn_DontShowChk', 0.22, 0.53, 0.04, 0.045, true)
    local dont_lbl = spawn_widget(t.txt, parent, 'V2DllWarn_DontShowLbl', 0.27, 0.53, 0.45, 0.045, false)
    assign_label(dont_lbl, 'TEXT_V2_DLL_WARN_DONT_SHOW')
    local confirm_btn = spawn_widget(t.btn, parent, 'V2DllWarn_ConfirmBtn', 0.26, 0.62, 0.20, 0.06, true)
    assign_label(confirm_btn, 'TEXT_V2_DLL_WARN_CONFIRM')
    local cancel_btn = spawn_widget(t.btn, parent, 'V2DllWarn_CancelBtn', 0.54, 0.62, 0.20, 0.06, true)
    assign_label(cancel_btn, 'TEXT_V2_DLL_WARN_CANCEL')

    local modal = {
        backdrop = backdrop,
        panel = panel,
        title = title,
        body = body,
        dont_show_chk = dont_chk,
        dont_show_lbl = dont_lbl,
        confirm_btn = confirm_btn,
        cancel_btn = cancel_btn,
        busy = false,
    }
    state.modal = modal

    bind_checkbox_signals(dont_chk, function(forced)
        on_modal_dont_show_toggle(state, forced)
    end)
    connect_gui('Button_Clicked', confirm_btn, function()
        on_modal_confirm(state)
    end)
    connect_gui('Button_Clicked', cancel_btn, function()
        on_modal_cancel(state)
    end)
    set_modal_hidden(state, true)
    return modal
end

---@param state DllModsUIState
---@param entry_idx integer
local function open_warning_modal(state, entry_idx)
    local modal = ensure_warning_modal(state)
    state.modal_open = true
    state.pending_enable_idx = entry_idx
    state.modal_dont_show = false
    sync_checkbox(modal.dont_show_chk, false)
    set_modal_hidden(state, false)
end

---@param state DllModsUIState
---@param slot DllRowSlot
---@param forced boolean?
local function handle_row_checkbox(state, slot, forced)
    if not is_alive(state) or state.active_tab ~= 'dlls' or state.modal_open or slot.busy then
        return
    end
    local idx = slot.entry_idx
    if not idx then
        return
    end
    local entry = state.entries[idx]
    if not entry then
        return
    end
    slot.busy = true
    local want
    if forced ~= nil then
        want = forced == true
    elseif slot.chk and type(slot.chk.Get_Check_State) == 'function' then
        want = slot.chk:Get_Check_State() == 1
    else
        want = not entry.enabled
    end
    if want == entry.enabled then
        sync_checkbox(slot.chk, entry.enabled)
        slot.busy = false
        return
    end
    if want and entry.status == 'incompatible_build' then
        sync_checkbox(slot.chk, false)
        slot.busy = false
        return
    end
    if want then
        if state.ui_prefs.do_not_show_dll_warning == true then
            apply_entry_toggle(state, idx, true)
        else
            -- Keep box visually unchecked until the player confirms the risk warning modal.
            sync_checkbox(slot.chk, false)
            open_warning_modal(state, idx)
        end
    else
        apply_entry_toggle(state, idx, false)
    end
    slot.busy = false
end

---@param state DllModsUIState
---@param row_idx integer
---@return DllRowSlot
local function get_row_slot(state, row_idx)
    local slot = state.rows[row_idx]
    if slot then
        return slot
    end
    local t = state.templates
    local parent = state.container
    local y = 0.16 + ((row_idx - 1) * 0.062)
    local suffix = tostring(row_idx)
    slot = {
        bg = spawn_widget(t.bg, parent, 'V2DllRowBG_' .. suffix, 0.05, y, 0.90, 0.056, false),
        chk = spawn_widget(t.chk, parent, 'V2DllRowChk_' .. suffix, 0.07, y + 0.008, 0.04, 0.04, true),
        name_lbl = spawn_widget(t.txt, parent, 'V2DllRowName_' .. suffix, 0.13, y + 0.006, 0.46, 0.044, false),
        status_lbl = spawn_widget(
            t.txt,
            parent,
            'V2DllRowStatus_' .. suffix,
            0.61,
            y + 0.006,
            0.32,
            0.044,
            false
        ),
        entry_idx = nil,
        busy = false,
    }
    bind_checkbox_signals(slot.chk, function(forced)
        handle_row_checkbox(state, slot, forced)
    end)
    state.rows[row_idx] = slot
    return slot
end

---@param state DllModsUIState
refresh_rows = function(state)
    hide_all_rows(state)
    if state.active_tab ~= 'dlls' then
        return
    end
    local limit = math.min(#state.entries, MAX_VISIBLE_ROWS)
    for i = 1, limit do
        local entry = state.entries[i]
        local slot = get_row_slot(state, i)
        slot.entry_idx = i
        sync_checkbox(slot.chk, entry.enabled == true)
        assign_label(slot.name_lbl, format_entry_title(entry))
        assign_label(slot.status_lbl, status_text_id(entry.status))
        set_row_hidden(slot, false)
    end
end

---@param state DllModsUIState
---@param tab 'mods'|'dlls'
local function switch_tab(state, tab)
    if not is_alive(state) or state.modal_open then
        return
    end
    state.active_tab = tab
    local show_dlls = (tab == 'dlls')
    for i = 1, #state.stock_widgets do
        state.stock_widgets[i]:Set_Hidden(show_dlls)
    end
    if state.apply_btn then
        state.apply_btn:Set_Hidden(not show_dlls)
    end
    tint_widget(state.tab_mods_btn, show_dlls and COLOR_TAB_OFF or COLOR_TAB_ON)
    tint_widget(state.tab_dlls_btn, show_dlls and COLOR_TAB_ON or COLOR_TAB_OFF)
    if show_dlls then
        refresh_rows(state)
    else
        hide_all_rows(state)
    end
    sfx_2d('SFX_GUI_Pane_Tab_Button_Clicked')
end

---@return boolean
local function show_quit_notice_dialog()
    if type(GUI_Construct_Dialog_Params) ~= 'function' or type(GUI_Display_Dialog_Box) ~= 'function' then
        return false
    end
    local params = GUI_Construct_Dialog_Params('V2DllQuitNotice', 'TEXT_V2_DLL_QUIT_NOTICE', function() end)
    if type(params) ~= 'table' then
        return false
    end
    params.Button1Text = 0
    params.Button2Text = 'TEXT_V2_DLL_OK'
    params.Button3Text = 0
    params.CancelButtonIndex = 2
    GUI_Display_Dialog_Box(params)
    return true
end

---@param state DllModsUIState
---@return 'stock_restart'|'steam_restart'|'quit_notice'?
local function apply_and_restart(state)
    if not is_alive(state) or state.modal_open then
        return nil
    end
    ModStore.save_dll_entries(state.entries)
    ModStore.save_ui_prefs(state.ui_prefs)
    local mode = ModStore.request_restart({
        is_test_kit = state.is_test_kit,
        stock_confirm_fn = state.stock_confirm_fn,
    })
    state.last_restart_mode = mode
    if mode == 'quit_notice' then
        show_quit_notice_dialog()
    end
    return mode
end

---@param scene any
---@param container any
---@param templates table
---@param opts table?
---@return DllModsUIState
local function create_attached_state(scene, container, templates, opts)
    local entries, meta = ModStore.load_dll_entries()
    local ui_prefs = ModStore.load_ui_prefs()
    local cfg = type(opts) == 'table' and opts or {}
    local is_test_kit = cfg.is_test_kit == true or (cfg.is_test_kit == nil and meta.is_test_kit == true)

    local tab_mods =
        spawn_widget(templates.btn, container, 'V2DllTab_Mods_Button', 0.05, 0.06, 0.22, 0.055, true)
    assign_label(tab_mods, 'TEXT_V2_DLL_TAB_MODS')
    local tab_dlls =
        spawn_widget(templates.btn, container, 'V2DllTab_Dlls_Button', 0.29, 0.06, 0.22, 0.055, true)
    assign_label(tab_dlls, 'TEXT_V2_DLL_TAB_DLLS')
    local apply_btn =
        spawn_widget(templates.btn, container, 'V2DllApplyRestart_Button', 0.62, 0.84, 0.30, 0.06, true)
    assign_label(apply_btn, 'TEXT_V2_DLL_APPLY_RESTART')

    ---@type DllModsUIState
    local state = {
        scene = scene,
        container = container,
        templates = templates,
        stock_widgets = collect_stock_list_widgets(scene),
        tab_mods_btn = tab_mods,
        tab_dlls_btn = tab_dlls,
        apply_btn = apply_btn,
        rows = {},
        modal = nil,
        entries = entries,
        ui_prefs = ui_prefs,
        active_tab = 'mods',
        modal_open = false,
        modal_dont_show = false,
        pending_enable_idx = nil,
        is_test_kit = is_test_kit,
        stock_confirm_fn = type(cfg.stock_confirm_fn) == 'function' and cfg.stock_confirm_fn or nil,
        last_restart_mode = nil,
        closed = false,
    }
    connect_gui('Button_Clicked', tab_mods, function()
        switch_tab(state, 'mods')
    end)
    connect_gui('Button_Clicked', tab_dlls, function()
        switch_tab(state, 'dlls')
    end)
    connect_gui('Button_Clicked', apply_btn, function()
        apply_and_restart(state)
    end)
    return state
end

---@param scene any
---@param opts table?
---@return boolean
function M.attach(scene, opts)
    if not scene or type(scene.Get_Local_Component) ~= 'function' then
        return false
    end
    if active_state and active_state.scene == scene and is_alive(active_state) then
        return true
    end
    if scene:Get_Local_Component('V2DllTab_Dlls_Button') then
        return true
    end
    local container = scene:Get_Local_Component('Mods_Group')
    local templates = container and resolve_templates(scene) or nil
    if not container or not templates then
        return false
    end
    if active_state then
        active_state.closed = true
    end
    local state = create_attached_state(scene, container, templates, opts)
    active_state = state
    switch_tab(state, 'mods')
    print('[ModSettings] hooked UI_ModManager_Scene')
    return true
end

---Return the currently attached Mod Manager DLL UI state (for inspection/tests).
---@return DllModsUIState?
function M.get_active_state()
    return active_state
end

---Reset module state (used by offline tests).
function M._reset_for_test()
    if active_state then
        active_state.closed = true
    end
    active_state = nil
end

return M
