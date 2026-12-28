-- Mod Manager "DLL MODS" tab & approved native risk warning modal (zero .bui edits).
-- Reuses Petroglyph GUI helpers from UI.V2_UiCommon and persists strictly via ModSettings.ModStore.

local ModStore = require('ModSettings.ModStore')
local UiCommon = require('UI.V2_UiCommon')

---@class DllRowSlot
---@field bg any
---@field chk any
---@field name_lbl any
---@field status_lbl any
---@field entry_idx integer?
---@field y_offset number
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

---@class DllModsLayout
---@field tab_mods table
---@field tab_dlls table
---@field list_x number
---@field list_y number
---@field list_w number
---@field row_h number
---@field row_stride number
---@field prev_btn table
---@field page_lbl table
---@field next_btn table
---@field apply_btn table

---@class DllModsUIState
---@field scene any
---@field container any
---@field templates table
---@field layout DllModsLayout
---@field stock_widgets any[]
---@field tab_mods_btn any
---@field tab_dlls_btn any
---@field notice_bg any
---@field notice_lbl any
---@field core_reset_btn any
---@field prev_btn any
---@field page_lbl any
---@field next_btn any
---@field apply_btn any
---@field rows DllRowSlot[]
---@field modal DllWarnModal?
---@field entries DllModEntry[]
---@field meta DllStateMeta
---@field ui_prefs ModSettingsUiPrefs
---@field active_tab 'mods'|'dlls'
---@field page integer
---@field modal_open boolean
---@field modal_dont_show boolean
---@field pending_enable_idx integer?
---@field is_test_kit boolean
---@field stock_confirm_fn (fun(): boolean)?
---@field quit_fn (fun(): boolean?)?
---@field last_restart_mode 'stock_restart'|'steam_restart'|'quit_notice'|'save_failed'?
---@field last_save_error string?
---@field closed boolean

local M = {}

local MAX_VISIBLE_ROWS = 10
local COLOR_TAB_ON = { 0.8242, 0.8047, 0.7617, 1.0 }
local COLOR_TAB_OFF = { 0.5625, 0.5273, 0.4844, 1.0 }

local STOCK_LIST_CANDIDATES = {
    'ModList',
    'ModListColumnHeaders_Group',
    'ModDetails_Group',
    'MoveUp_Button',
    'MoveDown_Button',
    'Refresh_Button',
    'ModsFolder_Button',
    'Workshop_Button',
    'ModListStatusTypes_Groups',
    'ModListLegalText',
    'Confirm_Button',
    'Mods_ListBox',
    'ModList_Group',
    'Mods_ScrollBar',
    'Mod_List_Group',
    'ModOrder_Group',
    'ModDescription_Group',
}

local STATUS_LABELS = {
    builtin = 'TEXT_V2_DLL_STATUS_BUILTIN',
    core_crashed_off = 'TEXT_V2_DLL_STATUS_CORE_CRASHED',
    loaded = 'TEXT_V2_DLL_STATUS_LOADED',
    pending_on = 'TEXT_V2_DLL_STATUS_PENDING_ON',
    pending_off = 'TEXT_V2_DLL_STATUS_PENDING_OFF',
    not_loaded = 'TEXT_V2_DLL_STATUS_NOT_LOADED',
    crashed_auto_disabled = 'TEXT_V2_DLL_STATUS_CRASHED',
    other_mods_crash_paused = 'TEXT_V2_DLL_STATUS_OTHER_PAUSED',
    paused_updated_reconfirm = 'TEXT_V2_DLL_STATUS_UPDATED',
    incompatible_build = 'TEXT_V2_DLL_STATUS_INCOMPATIBLE',
    missing_dependency = 'TEXT_V2_DLL_STATUS_MISSING_DEP',
    dependency_cycle = 'TEXT_V2_DLL_STATUS_DEP_CYCLE',
    load_failed = 'TEXT_V2_DLL_STATUS_LOAD_FAILED',
    init_failed = 'TEXT_V2_DLL_STATUS_INIT_FAILED',
}

M.STATUS_LABELS = STATUS_LABELS
M.PAGE_SIZE = MAX_VISIBLE_ROWS

---@type DllModsUIState?
local active_state = nil

---@param scene any
---@param names string[]
---@return any
local function first_component(scene, names)
    local mod_list = scene:Get_Local_Component('ModList')
    local entry_example = mod_list
        and type(mod_list.Get_Local_Component) == 'function'
        and mod_list:Get_Local_Component('ModListEntry_Example')
    for i = 1, #names do
        local name = names[i]
        local comp = scene:Get_Local_Component(name)
        if not comp and mod_list and type(mod_list.Get_Local_Component) == 'function' then
            comp = mod_list:Get_Local_Component(name)
        end
        if not comp and entry_example and type(entry_example.Get_Local_Component) == 'function' then
            comp = entry_example:Get_Local_Component(name)
        end
        if comp then
            return comp
        end
    end
    return nil
end

---@param scene any
---@return table?
local function resolve_templates(scene)
    local btn = first_component(
        scene,
        { 'Confirm_Button', 'ModsFolder_Button', 'Button_ModReference', 'Cancel_Button' }
    )
    if not btn then
        return nil
    end
    local cancel_btn = first_component(scene, { 'Cancel_Button', 'Confirm_Button', 'Button_ModReference' })
        or btn
    local row_txt = first_component(scene, {
        'ModListEntry_Text',
        'ModDetailsTitle_Text',
        'ModNameHeader_Text',
        'ModReference_Button_Text',
        'Title_Text',
        'Header_Text',
    }) or btn
    local status_txt = first_component(scene, {
        'ModListType_Text',
        'ModStatusTitle_Loaded_Text',
        'ModStatusHeader_Text',
    }) or row_txt
    local real_chk = first_component(scene, {
        'ModListEntryNotLoaded_Button',
        'ModListEntryLoaded_Button',
        'ModEnabled_CheckBox',
        'Mod_CheckBox',
        'CheckBox_Template',
    })
    local row_bg_even = first_component(scene, { 'ModListBG_0', 'ModRow_BG', 'Quad_1', 'Black_BG', 'ShadedBG' })
        or btn
    local row_bg_odd = first_component(scene, { 'ModListBG_1' }) or row_bg_even
    local panel_bg = first_component(scene, { 'Black_BG', 'Quad_1', 'ModRow_BG', 'ShadedBG' }) or row_bg_even
    local backdrop = first_component(scene, { 'ShadedBG', 'Black_BG' }) or panel_bg
    return {
        btn = btn,
        cancel_btn = cancel_btn,
        txt = row_txt,
        status_txt = status_txt,
        chk = real_chk or btn,
        chk_is_button_fallback = real_chk == nil,
        bg = row_bg_even,
        row_bg_odd = row_bg_odd,
        panel_bg = panel_bg,
        backdrop = backdrop,
    }
end

---@param scene any
---@param container any
---@return DllModsLayout
local function measure_layout(scene, container)
    local cw = UiCommon.get_world_rect(container)
    local list_comp = first_component(scene, { 'ModList', 'Mods_ListBox', 'ModList_Group', 'Mod_List_Group' })
    local list_r = UiCommon.to_parent_local(UiCommon.get_world_rect(list_comp), cw)
        or { x = 0.05, y = 0.16, width = 0.90, height = 0.62 }
    local confirm_comp = first_component(scene, { 'Confirm_Button', 'Cancel_Button' })
    local confirm_r = UiCommon.to_parent_local(UiCommon.get_world_rect(confirm_comp), cw)
    local tab_h = math.max(0.045, math.min(0.06, list_r.y * 0.45))
    local tab_y = math.max(0.02, list_r.y - tab_h - 0.02)
    local tab_w = math.min(0.24, list_r.width * 0.28)
    local stride = list_r.height / MAX_VISIBLE_ROWS
    local row_h = stride * 0.90
    local footer_y = confirm_r and confirm_r.y or (list_r.y + list_r.height + 0.04)
    local footer_h = confirm_r and math.max(0.045, confirm_r.height) or 0.06
    local apply_w = confirm_r and math.max(0.24, confirm_r.width) or 0.30
    local apply_x = confirm_r and confirm_r.x or (list_r.x + list_r.width - apply_w)
    return {
        tab_mods = { x = list_r.x, y = tab_y, width = tab_w, height = tab_h },
        tab_dlls = { x = list_r.x + tab_w + 0.02, y = tab_y, width = tab_w, height = tab_h },
        list_x = list_r.x,
        list_y = list_r.y,
        list_w = list_r.width,
        row_h = row_h,
        row_stride = stride,
        prev_btn = { x = list_r.x, y = footer_y, width = 0.12, height = footer_h },
        page_lbl = { x = list_r.x + 0.13, y = footer_y, width = 0.12, height = footer_h },
        next_btn = { x = list_r.x + 0.26, y = footer_y, width = 0.12, height = footer_h },
        apply_btn = { x = apply_x, y = footer_y, width = apply_w, height = footer_h },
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

---@param meta DllStateMeta
---@return string?, string?
local function resolve_crash_notice(meta)
    if meta.core_crash_stopped == true then
        return 'TEXT_V2_DLL_NOTICE_CORE_CRASH', nil
    end
    if type(meta.crashed_mod_names) == 'table' and #meta.crashed_mod_names > 0 then
        return 'TEXT_V2_DLL_NOTICE_MOD_CRASH', table.concat(meta.crashed_mod_names, ', ')
    end
    if meta.other_mods_crash_paused == true then
        return 'TEXT_V2_DLL_NOTICE_UNKNOWN_CRASH', nil
    end
    return nil, nil
end

---@param state DllModsUIState
---@return integer
local function visible_row_limit(state)
    return resolve_crash_notice(state.meta) and (MAX_VISIBLE_ROWS - 1) or MAX_VISIBLE_ROWS
end

---@param state DllModsUIState
---@return integer
local function page_count(state)
    local n = #state.entries
    local per_page = visible_row_limit(state)
    if n <= 0 then
        return 1
    end
    return math.floor((n - 1) / per_page) + 1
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
---@param chk any
---@param checked boolean
local function sync_toggle(state, chk, checked)
    UiCommon.sync_checkbox(chk, checked)
    if state.templates.chk_is_button_fallback then
        UiCommon.set_text_label(chk, checked and 'TEXT_V2_DLL_TOGGLE_ON' or 'TEXT_V2_DLL_TOGGLE_OFF')
    end
end

---@param state DllModsUIState
---@param ctrl any
---@param forced boolean?
---@param current boolean
---@return boolean
local function resolve_toggle_next(state, ctrl, forced, current)
    if state.templates.chk_is_button_fallback and forced == nil then
        return not current
    end
    return UiCommon.resolve_checkbox_next(ctrl, forced, current)
end

---@param state DllModsUIState
---@param hidden boolean
local function set_notice_hidden(state, hidden)
    if state.notice_bg then
        state.notice_bg:Set_Hidden(hidden)
    end
    if state.notice_lbl then
        state.notice_lbl:Set_Hidden(hidden)
    end
    if state.core_reset_btn then
        state.core_reset_btn:Set_Hidden(hidden or state.meta.core_crash_stopped ~= true)
    end
end

---@param state DllModsUIState
local function update_crash_notice(state)
    local text_id, arg = resolve_crash_notice(state.meta)
    if state.active_tab ~= 'dlls' or not text_id then
        set_notice_hidden(state, true)
        return
    end
    if arg and state.notice_lbl and type(state.notice_lbl.Set_Formatted_Text) == 'function' then
        state.notice_lbl:Set_Formatted_Text(text_id, arg)
    else
        UiCommon.set_text_label(state.notice_lbl, text_id)
    end
    set_notice_hidden(state, false)
end

---@param state DllModsUIState
---@param hidden boolean
local function set_pager_hidden(state, hidden)
    if state.prev_btn then
        state.prev_btn:Set_Hidden(hidden)
    end
    if state.page_lbl then
        state.page_lbl:Set_Hidden(hidden)
    end
    if state.next_btn then
        state.next_btn:Set_Hidden(hidden)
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

---@param dialog_name string
---@param text_id string
---@return boolean
local function show_notice_dialog(dialog_name, text_id)
    if type(GUI_Construct_Dialog_Params) ~= 'function' or type(GUI_Display_Dialog_Box) ~= 'function' then
        return false
    end
    local params = GUI_Construct_Dialog_Params(dialog_name, text_id, function() end)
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
    UiCommon.play_sfx('SFX_GUI_Default_Button_Checked')
    refresh_rows(state)
end

---@param state DllModsUIState
local function close_warning_modal(state)
    state.modal_open = false
    state.pending_enable_idx = nil
    state.modal_dont_show = false
    if state.modal and state.modal.dont_show_chk then
        sync_toggle(state, state.modal.dont_show_chk, false)
    end
    set_modal_hidden(state, true)
end

---@param state DllModsUIState
local function on_modal_confirm(state)
    if not UiCommon.is_scene_alive(state) or not state.modal_open then
        return
    end
    local idx = state.pending_enable_idx
    local remember = state.modal_dont_show == true
    close_warning_modal(state)
    if remember then
        local ok_save, err = ModStore.save_ui_prefs({ do_not_show_dll_warning = true })
        if ok_save then
            state.ui_prefs.do_not_show_dll_warning = true
            state.last_save_error = nil
        else
            state.ui_prefs.do_not_show_dll_warning = false
            state.last_save_error = err or 'write_failed'
            show_notice_dialog('V2DllSaveError', 'TEXT_V2_DLL_SAVE_FAILED')
        end
    end
    if idx then
        apply_entry_toggle(state, idx, true)
    end
end

---@param state DllModsUIState
local function on_modal_cancel(state)
    if not UiCommon.is_scene_alive(state) or not state.modal_open then
        return
    end
    close_warning_modal(state)
    refresh_rows(state)
end

---@param state DllModsUIState
---@param forced boolean?
local function on_modal_dont_show_toggle(state, forced)
    local modal = state.modal
    if not UiCommon.is_scene_alive(state) or not state.modal_open or not modal or modal.busy then
        return
    end
    modal.busy = true
    local next_val = resolve_toggle_next(state, modal.dont_show_chk, forced, state.modal_dont_show)
    state.modal_dont_show = next_val
    sync_toggle(state, modal.dont_show_chk, next_val)
    modal.busy = false
end

---@param state DllModsUIState
---@return DllWarnModal
local function ensure_warning_modal(state)
    if state.modal then
        return state.modal
    end
    local t = state.templates
    local parent = state.container
    local backdrop = UiCommon.spawn_widget(
        t.backdrop,
        parent,
        'V2DllWarn_Backdrop',
        { x = 0, y = 0, width = 1, height = 1 },
        true
    )
    local panel = UiCommon.spawn_widget(
        t.panel_bg,
        parent,
        'V2DllWarn_Panel',
        { x = 0.18, y = 0.22, width = 0.64, height = 0.52 },
        true
    )
    local title = UiCommon.spawn_widget(
        t.txt,
        parent,
        'V2DllWarn_Title',
        { x = 0.22, y = 0.26, width = 0.56, height = 0.06 },
        false
    )
    UiCommon.set_text_label(title, 'TEXT_V2_DLL_WARN_TITLE')
    local body = UiCommon.spawn_widget(
        t.txt,
        parent,
        'V2DllWarn_Body',
        { x = 0.22, y = 0.34, width = 0.56, height = 0.16 },
        false
    )
    UiCommon.set_text_label(body, 'TEXT_V2_DLL_WARN_BODY')
    local dont_chk = UiCommon.spawn_widget(
        t.chk,
        parent,
        'V2DllWarn_DontShowChk',
        { x = 0.22, y = 0.53, width = 0.04, height = 0.045 },
        true
    )
    local dont_lbl = UiCommon.spawn_widget(
        t.txt,
        parent,
        'V2DllWarn_DontShowLbl',
        { x = 0.27, y = 0.53, width = 0.45, height = 0.045 },
        false
    )
    UiCommon.set_text_label(dont_lbl, 'TEXT_V2_DLL_WARN_DONT_SHOW')
    local confirm_btn = UiCommon.spawn_widget(
        t.btn,
        parent,
        'V2DllWarn_ConfirmBtn',
        { x = 0.26, y = 0.62, width = 0.20, height = 0.06 },
        true
    )
    UiCommon.set_text_label(confirm_btn, 'TEXT_V2_DLL_WARN_CONFIRM')
    local cancel_btn = UiCommon.spawn_widget(
        t.cancel_btn,
        parent,
        'V2DllWarn_CancelBtn',
        { x = 0.54, y = 0.62, width = 0.20, height = 0.06 },
        true
    )
    UiCommon.set_text_label(cancel_btn, 'TEXT_V2_DLL_WARN_CANCEL')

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

    UiCommon.bind_checkbox_signals(dont_chk, function(forced)
        on_modal_dont_show_toggle(state, forced)
    end)
    UiCommon.bind_signal('Button_Clicked', confirm_btn, function()
        on_modal_confirm(state)
    end)
    UiCommon.bind_signal('Button_Clicked', cancel_btn, function()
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
    sync_toggle(state, modal.dont_show_chk, false)
    set_modal_hidden(state, false)
end

---@param state DllModsUIState
---@param slot DllRowSlot
---@param forced boolean?
local function handle_row_checkbox(state, slot, forced)
    if not UiCommon.is_scene_alive(state) or state.active_tab ~= 'dlls' or state.modal_open or slot.busy then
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
    -- Built-in Great War V2 core row cannot be switched via third-party controls and never opens the warning.
    if entry.is_core == true then
        sync_toggle(state, slot.chk, entry.enabled == true)
        slot.busy = false
        return
    end
    local want = resolve_toggle_next(state, slot.chk, forced, entry.enabled)
    if want == entry.enabled then
        sync_toggle(state, slot.chk, entry.enabled)
    elseif want and entry.status == 'incompatible_build' then
        sync_toggle(state, slot.chk, false)
    elseif want and state.ui_prefs.do_not_show_dll_warning ~= true then
        -- Keep box visually unchecked until the player confirms the risk warning modal.
        sync_toggle(state, slot.chk, false)
        open_warning_modal(state, idx)
    else
        apply_entry_toggle(state, idx, want)
    end
    slot.busy = false
end

---@param widget any
---@param r table
local function apply_bounds(widget, r)
    if widget and type(widget.Set_Bounds) == 'function' then
        widget:Set_Bounds(r.x, r.y, r.width, r.height)
    end
end

---@param lo DllModsLayout
---@param row_idx integer
---@param y_offset number
---@return table, table, table, table
local function compute_row_rects(lo, row_idx, y_offset)
    local y = lo.list_y + y_offset + ((row_idx - 1) * lo.row_stride)
    local chk_h = lo.row_h * 0.72
    local chk_w = math.min(0.04, chk_h)
    local name_x = lo.list_x + chk_w + 0.03
    local status_w = lo.list_w * 0.34
    local name_w = math.max(0.20, (lo.list_x + lo.list_w - status_w - 0.02) - name_x)
    return { x = lo.list_x, y = y, width = lo.list_w, height = lo.row_h }, {
        x = lo.list_x + 0.015,
        y = y + (lo.row_h - chk_h) * 0.5,
        width = chk_w,
        height = chk_h,
    }, { x = name_x, y = y + lo.row_h * 0.1, width = name_w, height = lo.row_h * 0.8 }, {
        x = lo.list_x + lo.list_w - status_w,
        y = y + lo.row_h * 0.1,
        width = status_w,
        height = lo.row_h * 0.8,
    }
end

---@param slot DllRowSlot
---@param lo DllModsLayout
---@param row_idx integer
---@param y_offset number
local function reposition_row_slot(slot, lo, row_idx, y_offset)
    if slot.y_offset == y_offset then
        return
    end
    local bg_r, chk_r, name_r, status_r = compute_row_rects(lo, row_idx, y_offset)
    apply_bounds(slot.bg, bg_r)
    apply_bounds(slot.chk, chk_r)
    apply_bounds(slot.name_lbl, name_r)
    apply_bounds(slot.status_lbl, status_r)
    slot.y_offset = y_offset
end

---@param state DllModsUIState
---@param row_idx integer
---@return DllRowSlot
local function get_row_slot(state, row_idx)
    local lo = state.layout
    local y_offset = resolve_crash_notice(state.meta) and lo.row_stride or 0
    local slot = state.rows[row_idx]
    if slot then
        reposition_row_slot(slot, lo, row_idx, y_offset)
        return slot
    end
    local t = state.templates
    local parent = state.container
    local suffix = tostring(row_idx)
    local bg_r, chk_r, name_r, status_r = compute_row_rects(lo, row_idx, y_offset)
    local row_bg_tpl = (row_idx % 2 == 0) and t.row_bg_odd or t.bg
    slot = {
        bg = UiCommon.spawn_widget(row_bg_tpl, parent, 'V2DllRowBG_' .. suffix, bg_r, false),
        chk = UiCommon.spawn_widget(t.chk, parent, 'V2DllRowChk_' .. suffix, chk_r, true),
        name_lbl = UiCommon.spawn_widget(t.txt, parent, 'V2DllRowName_' .. suffix, name_r, false),
        status_lbl = UiCommon.spawn_widget(t.status_txt, parent, 'V2DllRowStatus_' .. suffix, status_r, false),
        entry_idx = nil,
        y_offset = y_offset,
        busy = false,
    }
    UiCommon.bind_checkbox_signals(slot.chk, function(forced)
        handle_row_checkbox(state, slot, forced)
    end)
    state.rows[row_idx] = slot
    return slot
end

---@param state DllModsUIState
refresh_rows = function(state)
    hide_all_rows(state)
    if state.active_tab ~= 'dlls' then
        set_pager_hidden(state, true)
        return
    end
    local pages = page_count(state)
    if state.page > pages then
        state.page = pages
    elseif state.page < 1 then
        state.page = 1
    end
    local per_page = visible_row_limit(state)
    local start_idx = ((state.page - 1) * per_page) + 1
    local stop_idx = math.min(#state.entries, start_idx + per_page - 1)
    for entry_idx = start_idx, stop_idx do
        local row_idx = entry_idx - start_idx + 1
        local entry = state.entries[entry_idx]
        local slot = get_row_slot(state, row_idx)
        slot.entry_idx = entry_idx
        sync_toggle(state, slot.chk, entry.enabled == true)
        UiCommon.set_text_label(slot.name_lbl, format_entry_title(entry))
        UiCommon.set_text_label(slot.status_lbl, status_text_id(entry.status))
        set_row_hidden(slot, false)
    end
    local show_pager = pages > 1
    set_pager_hidden(state, not show_pager)
    if show_pager and state.page_lbl then
        UiCommon.set_text_label(state.page_lbl, tostring(state.page) .. ' / ' .. tostring(pages))
    end
end

---@param state DllModsUIState
---@param delta integer
local function step_page(state, delta)
    if not UiCommon.is_scene_alive(state) or state.active_tab ~= 'dlls' or state.modal_open then
        return
    end
    local pages = page_count(state)
    local next_page = math.max(1, math.min(pages, state.page + delta))
    if next_page ~= state.page then
        state.page = next_page
        UiCommon.play_sfx('SFX_GUI_Pane_Tab_Button_Clicked')
        refresh_rows(state)
    end
end

---@param state DllModsUIState
---@param tab 'mods'|'dlls'
local function switch_tab(state, tab)
    if not UiCommon.is_scene_alive(state) or state.modal_open then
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
    UiCommon.tint_widget(state.tab_mods_btn, show_dlls and COLOR_TAB_OFF or COLOR_TAB_ON)
    UiCommon.tint_widget(state.tab_dlls_btn, show_dlls and COLOR_TAB_ON or COLOR_TAB_OFF)
    if show_dlls then
        update_crash_notice(state)
        refresh_rows(state)
    else
        set_notice_hidden(state, true)
        hide_all_rows(state)
        set_pager_hidden(state, true)
    end
    UiCommon.play_sfx('SFX_GUI_Pane_Tab_Button_Clicked')
end

---@param state DllModsUIState
---@return 'stock_restart'|'steam_restart'|'quit_notice'|'save_failed'?
local function apply_and_restart(state)
    if not UiCommon.is_scene_alive(state) or state.modal_open then
        return nil
    end
    local ok_dll, err_dll = ModStore.save_dll_entries(state.entries)
    if not ok_dll then
        state.last_save_error = err_dll or 'write_failed'
        state.last_restart_mode = 'save_failed'
        show_notice_dialog('V2DllSaveError', 'TEXT_V2_DLL_SAVE_FAILED')
        return 'save_failed'
    end
    local ok_ui, err_ui = ModStore.save_ui_prefs(state.ui_prefs)
    if not ok_ui then
        state.last_save_error = err_ui or 'write_failed'
        state.last_restart_mode = 'save_failed'
        show_notice_dialog('V2DllSaveError', 'TEXT_V2_DLL_SAVE_FAILED')
        return 'save_failed'
    end
    state.last_save_error = nil
    local mode = ModStore.request_restart({
        is_test_kit = state.is_test_kit,
        stock_confirm_fn = state.stock_confirm_fn,
        quit_fn = state.quit_fn,
    })
    state.last_restart_mode = mode
    if mode == 'quit_notice' then
        show_notice_dialog('V2DllQuitNotice', 'TEXT_V2_DLL_QUIT_NOTICE')
    end
    return mode
end

---@param state DllModsUIState
local function on_core_reset_clicked(state)
    if not UiCommon.is_scene_alive(state) or state.modal_open or state.meta.core_crash_stopped ~= true then
        return
    end
    local ok, err = ModStore.reset_core_crash_stop()
    if not ok then
        state.last_save_error = err or 'reset_failed'
        show_notice_dialog('V2DllSaveError', 'TEXT_V2_DLL_SAVE_FAILED')
        return
    end
    state.last_save_error = nil
    state.meta.core_crash_stopped = false
    local core = state.entries[1]
    if core and core.is_core == true then
        core.enabled = true
        core.status = 'pending_on'
    end
    UiCommon.play_sfx('SFX_GUI_Default_Button_Checked')
    update_crash_notice(state)
    refresh_rows(state)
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
    local layout = measure_layout(scene, container)

    local tab_mods =
        UiCommon.spawn_widget(templates.btn, container, 'V2DllTab_Mods_Button', layout.tab_mods, true)
    UiCommon.set_text_label(tab_mods, 'TEXT_V2_DLL_TAB_MODS')
    local tab_dlls =
        UiCommon.spawn_widget(templates.btn, container, 'V2DllTab_Dlls_Button', layout.tab_dlls, true)
    UiCommon.set_text_label(tab_dlls, 'TEXT_V2_DLL_TAB_DLLS')
    local prev_btn =
        UiCommon.spawn_widget(templates.btn, container, 'V2DllPagePrev_Button', layout.prev_btn, true)
    UiCommon.set_text_label(prev_btn, 'TEXT_V2_DLL_PAGE_PREV')
    local page_lbl = UiCommon.spawn_widget(templates.txt, container, 'V2DllPage_Text', layout.page_lbl, false)
    local next_btn =
        UiCommon.spawn_widget(templates.btn, container, 'V2DllPageNext_Button', layout.next_btn, true)
    UiCommon.set_text_label(next_btn, 'TEXT_V2_DLL_PAGE_NEXT')
    local apply_btn =
        UiCommon.spawn_widget(templates.btn, container, 'V2DllApplyRestart_Button', layout.apply_btn, true)
    UiCommon.set_text_label(apply_btn, 'TEXT_V2_DLL_APPLY_RESTART')
    local reset_w = math.min(0.28, layout.list_w * 0.32)
    local notice_rect = { x = layout.list_x, y = layout.list_y, width = layout.list_w, height = layout.row_h }
    local notice_lbl_rect = {
        x = layout.list_x + 0.01,
        y = layout.list_y,
        width = math.max(0.20, layout.list_w - reset_w - 0.02),
        height = layout.row_h,
    }
    local reset_rect = {
        x = layout.list_x + layout.list_w - reset_w,
        y = layout.list_y,
        width = reset_w,
        height = layout.row_h,
    }
    local notice_bg = UiCommon.spawn_widget(templates.bg, container, 'V2DllNotice_BG', notice_rect, false)
    local notice_lbl =
        UiCommon.spawn_widget(templates.txt, container, 'V2DllNotice_Text', notice_lbl_rect, false)
    local core_reset_btn =
        UiCommon.spawn_widget(templates.btn, container, 'V2DllCoreReset_Button', reset_rect, true)
    UiCommon.set_text_label(core_reset_btn, 'TEXT_V2_DLL_CORE_RESET')
    notice_bg:Set_Hidden(true)
    notice_lbl:Set_Hidden(true)
    core_reset_btn:Set_Hidden(true)

    ---@type DllModsUIState
    local state = {
        scene = scene,
        container = container,
        templates = templates,
        layout = layout,
        stock_widgets = collect_stock_list_widgets(scene),
        tab_mods_btn = tab_mods,
        tab_dlls_btn = tab_dlls,
        notice_bg = notice_bg,
        notice_lbl = notice_lbl,
        core_reset_btn = core_reset_btn,
        prev_btn = prev_btn,
        page_lbl = page_lbl,
        next_btn = next_btn,
        apply_btn = apply_btn,
        rows = {},
        modal = nil,
        entries = entries,
        meta = meta,
        ui_prefs = ui_prefs,
        active_tab = 'mods',
        page = 1,
        modal_open = false,
        modal_dont_show = false,
        pending_enable_idx = nil,
        is_test_kit = is_test_kit,
        stock_confirm_fn = type(cfg.stock_confirm_fn) == 'function' and cfg.stock_confirm_fn or nil,
        quit_fn = type(cfg.quit_fn) == 'function' and cfg.quit_fn or nil,
        last_restart_mode = nil,
        last_save_error = nil,
        closed = false,
    }
    UiCommon.bind_signal('Button_Clicked', tab_mods, function()
        switch_tab(state, 'mods')
    end)
    UiCommon.bind_signal('Button_Clicked', tab_dlls, function()
        switch_tab(state, 'dlls')
    end)
    UiCommon.bind_signal('Button_Clicked', prev_btn, function()
        step_page(state, -1)
    end)
    UiCommon.bind_signal('Button_Clicked', next_btn, function()
        step_page(state, 1)
    end)
    UiCommon.bind_signal('Button_Clicked', apply_btn, function()
        apply_and_restart(state)
    end)
    UiCommon.bind_signal('Button_Clicked', core_reset_btn, function()
        on_core_reset_clicked(state)
    end)
    return state
end

---@param scene any
---@param cfg table
---@return boolean, boolean
local function check_attach_preconditions(scene, cfg)
    if cfg.require_bridge == true and not ModStore.has_bridge() then
        return false, false
    end
    if not scene or type(scene.Get_Local_Component) ~= 'function' then
        return false, false
    end
    if active_state and active_state.scene == scene and UiCommon.is_scene_alive(active_state) then
        return false, true
    end
    if scene:Get_Local_Component('V2DllTab_Dlls_Button') then
        return false, true
    end
    return true, false
end

---@param scene any
---@param opts table?
---@return boolean
function M.attach(scene, opts)
    local cfg = type(opts) == 'table' and opts or {}
    local should_attach, already_attached = check_attach_preconditions(scene, cfg)
    if not should_attach then
        return already_attached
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
