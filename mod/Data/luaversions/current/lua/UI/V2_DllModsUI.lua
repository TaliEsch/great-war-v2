-- Mod Manager "DLL MODS" tab & approved native risk warning modal (zero .bui edits).
-- Strict same-scene cloning, atomic hidden transaction with full rollback, and first-error receipt.

local ModStore = require('ModSettings.ModStore')
local UiCommon = require('UI.V2_UiCommon')

---@class DllRowSlot
---@field bg any
---@field selected_bg any
---@field icon_loaded any
---@field icon_pending_on any
---@field icon_pending_off any
---@field icon_not_loaded any
---@field icon any
---@field chk any
---@field select_btn any
---@field name_lbl any
---@field status_lbl any
---@field entry_idx integer?
---@field y_offset number
---@field busy boolean

---@class DllDetailsPanel
---@field bg any
---@field title any
---@field author any
---@field status any
---@field sep any
---@field desc any

---@class DllWarnModal
---@field dialog_scene any
---@field signal_regs any[]?
---@field closed boolean?
---@field backdrop any
---@field panel any
---@field title any
---@field body any
---@field dont_show_icon any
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
---@field icon_x number
---@field icon_w number
---@field icon_h number
---@field name_x number
---@field status_right number
---@field details_r table
---@field prev_btn table
---@field page_lbl table
---@field next_btn table
---@field apply_btn table

---@class DllBuildTx
---@field step string
---@field aborted boolean
---@field state DllModsUIState?
---@field widgets any[]

---@class DllModsUIState
---@field scene any
---@field tab_parent any
---@field container any
---@field templates table
---@field layout DllModsLayout
---@field stock_widgets any[]
---@field stock_hidden_by_us boolean
---@field load_gui_scene (fun(name: string): any)?
---@field unregister_signal (fun(reg: any): any)?
---@field tab_mods_btn any
---@field tab_dlls_btn any
---@field notice_bg any
---@field notice_lbl any
---@field core_reset_btn any
---@field prev_btn any
---@field page_lbl any
---@field next_btn any
---@field apply_btn any
---@field details DllDetailsPanel?
---@field rows DllRowSlot[]
---@field modal DllWarnModal?
---@field entries DllModEntry[]
---@field meta DllStateMeta
---@field ui_prefs ModSettingsUiPrefs
---@field active_tab 'mods'|'dlls'
---@field selected_idx integer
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
local COLOR_ROW_EVEN = { 0.11, 0.11, 0.11, 1.0 }
local COLOR_ROW_ODD = { 0.065, 0.065, 0.065, 1.0 }
local COLOR_ROW_SELECTED = { 0.72, 0.52, 0.22, 1.0 }
local COLOR_NOTICE_BG = { 0.18, 0.10, 0.08, 1.0 }
local COLOR_SOLID_DARK = { 0.03, 0.03, 0.03, 1.0 }
local COLOR_INVISIBLE = { 0.0, 0.0, 0.0, 0.0 }
local COLOR_WHITE = { 1.0, 1.0, 1.0, 1.0 }
local COLOR_TITLE_ORANGE = { 0.98, 0.62, 0.08, 1.0 }

local ICON_TEX_LOADED = 'ui_modliststatus_loaded'
local ICON_TEX_PENDING_ON = 'ui_modliststatus_onpendingrestart'
local ICON_TEX_PENDING_OFF = 'ui_modliststatus_offpendingrestart'
local ICON_TEX_NOT_LOADED = 'ui_modliststatus_notloaded'

-- Keep stock ModListColumnHeaders_Group, ModListStatusTypes_Groups, ModListLegalText, Cancel_Button,
-- and the three editor thumbnail groups visible on both tabs; never un-hide hidden Workshop_Button.
local STOCK_LIST_CANDIDATES = {
    'ModList',
    'ModDetails_Group',
    'MoveUp_Button',
    'MoveDown_Button',
    'Refresh_Button',
    'ModsFolder_Button',
    'ModsFolder_Text',
    'Confirm_Button',
    'Mods_ListBox',
    'ModList_Group',
    'Mods_ScrollBar',
    'Mod_List_Group',
    'ModOrder_Group',
    'ModDescription_Group',
    'Mod_Details_Group',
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

local STATUS_ICON_TEXTURES = {
    builtin = ICON_TEX_LOADED,
    loaded = ICON_TEX_LOADED,
    pending_on = ICON_TEX_PENDING_ON,
    pending_off = ICON_TEX_PENDING_OFF,
}

local WARN_MODAL_LAYOUT = {
    dialog_group = { x = 0.21, y = 0.24, width = 0.58, height = 0.50 },
    frame = { x = 0, y = 0, width = 1, height = 1 },
    title = { x = 0.06, y = 0.07, width = 0.88, height = 0.11 },
    caption = { x = 0.07, y = 0.21, width = 0.86, height = 0.39 },
    dont_show_icon = { x = 0.31, y = 0.65, width = 0.030, height = 0.056 },
    dont_show_lbl = { x = 0.345, y = 0.630, width = 0.32, height = 0.10 },
    dont_show_chk = { x = 0.30, y = 0.635, width = 0.38, height = 0.09 },
    button_group = { x = 0.06, y = 0.78, width = 0.88, height = 0.14 },
    confirm_btn = { x = 0.08, y = 0.05, width = 0.36, height = 0.90 },
    cancel_btn = { x = 0.56, y = 0.05, width = 0.36, height = 0.90 },
}

local ROW_WIDGET_KEYS = {
    'bg',
    'selected_bg',
    'icon_loaded',
    'icon_pending_on',
    'icon_pending_off',
    'icon_not_loaded',
    'icon',
    'chk',
    'select_btn',
    'name_lbl',
    'status_lbl',
}

local DETAILS_WIDGET_KEYS = { 'bg', 'title', 'author', 'status', 'sep', 'desc' }

local FALLBACK_MODAL_KEYS = {
    'backdrop',
    'panel',
    'title',
    'body',
    'dont_show_icon',
    'dont_show_chk',
    'dont_show_lbl',
    'confirm_btn',
    'cancel_btn',
}

local FALLBACK_MODAL_INTERACTIVE_KEYS = {
    'backdrop',
    'panel',
    'dont_show_chk',
    'confirm_btn',
    'cancel_btn',
}

M.STATUS_LABELS = STATUS_LABELS
M.STATUS_ICON_TEXTURES = STATUS_ICON_TEXTURES
M.WARN_MODAL_LAYOUT = WARN_MODAL_LAYOUT
M.PAGE_SIZE = MAX_VISIBLE_ROWS

---@type DllModsUIState?
local active_state = nil
---@type string?
local first_ui_error = nil

---@param step string
---@param raw_err any
local function record_first_error(step, raw_err)
    if first_ui_error ~= nil then
        return
    end
    local ok, _, sanitized = pcall(ModStore.record_ui_error, step, raw_err)
    if ok and type(sanitized) == 'string' then
        first_ui_error = sanitized
    else
        local ok_s, fallback = pcall(ModStore.sanitize_ui_error, step, raw_err)
        first_ui_error = (ok_s and type(fallback) == 'string') and fallback or tostring(step)
    end
    print('[ModSettings] DLL UI error: ' .. first_ui_error)
end

---@param step string
---@param fn function
---@param ... any
local function guard_ui_action(step, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        record_first_error(step, err)
    end
end

---@param cfg table
---@return (fun(name: string): any)?
local function resolve_scene_loader(cfg)
    if type(cfg.load_gui_scene) == 'function' then
        return cfg.load_gui_scene
    end
    if type(cfg.lazy) == 'table' and type(cfg.lazy.Load_GUI_Scene) == 'function' then
        return cfg.lazy.Load_GUI_Scene
    end
    return nil
end

---@param cfg table
---@return (fun(reg: any): any)?
local function resolve_signal_unregistrar(cfg)
    if type(cfg.unregister_signal) == 'function' then
        return cfg.unregister_signal
    end
    if type(cfg.lazy) == 'table' and type(cfg.lazy.Unregister_GUI_Event_Signal) == 'function' then
        return cfg.lazy.Unregister_GUI_Event_Signal
    end
    return nil
end

---@param obj any
---@param name string
---@return any
local function get_child(obj, name)
    if not obj or type(obj.Get_Local_Component) ~= 'function' then
        return nil
    end
    local ok, comp = pcall(obj.Get_Local_Component, obj, name)
    return ok and comp or nil
end

---@param scene any
---@param names string[]
---@return any
local function first_component(scene, names)
    for i = 1, #names do
        local comp = get_child(scene, names[i])
        if comp then
            return comp
        end
    end
    return nil
end

---@param scene any
---@param btn any
---@return table
local function resolve_row_widgets(scene, btn)
    local row_txt = first_component(scene, {
        'ModDetailsDescription_Text',
        'ModNameHeader_Text',
        'ModDetailsAuthor_Text',
        'ModReference_Button_Text',
        'Title_Text',
        'Header_Text',
    }) or btn
    local status_txt = first_component(scene, {
        'ModTypeHeader_Text',
        'ModStatusTitle_Loaded_Text',
        'ModStatusHeader_Text',
    }) or row_txt
    local beall = get_child(scene, 'ModlistColumnHeaderSeparator_Quad')
    -- Never fall back row backgrounds to Quad_1 (ui_modmanagerbg is the full dialog background).
    local solid = beall or first_component(scene, { 'ModRow_BG', 'Black_BG', 'ShadedBG' }) or btn
    return {
        txt = row_txt,
        status_txt = status_txt,
        solid = solid,
        solid_is_beall = beall ~= nil,
    }
end

---@param scene any
---@param rw table
---@return table
local function resolve_detail_widgets(scene, rw)
    return {
        title = first_component(scene, { 'ModDetailsTitle_Text' }) or rw.txt,
        author = first_component(scene, { 'ModDetailsAuthor_Text' }) or rw.txt,
        status = first_component(scene, { 'ModDetailsType_Text' }) or rw.status_txt,
        sep = first_component(scene, { 'ModDetailsSeparator_Quad', 'ModlistColumnHeaderSeparator_Quad' }),
        desc = first_component(scene, { 'ModDetailsDescription_Text' }) or rw.txt,
    }
end

---@param scene any
---@return table
local function resolve_status_icons(scene)
    local loaded = get_child(scene, 'ModStatusIcon_Loaded_Quad')
    local pending_on = get_child(scene, 'ModStatusIcon_OnRestart_Quad')
    local pending_off = get_child(scene, 'ModStatusIcon_OffRestart_Quad')
    local not_loaded = get_child(scene, 'ModStatusIcon_NotLoaded_Quad')
    local any_icon = not_loaded or loaded or pending_on or pending_off
    local has_all_four = loaded ~= nil and pending_on ~= nil and pending_off ~= nil and not_loaded ~= nil
    return {
        loaded = loaded,
        pending_on = pending_on,
        pending_off = pending_off,
        not_loaded = not_loaded,
        any = any_icon,
        has_all_four = has_all_four,
    }
end

-- Strictly same-scene template resolution inside UI_ModManager_Scene (zero cross-scene cloning).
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
    local rw = resolve_row_widgets(scene, btn)
    local dw = resolve_detail_widgets(scene, rw)
    local icons = resolve_status_icons(scene)
    local cancel_btn = first_component(scene, { 'Cancel_Button', 'Confirm_Button', 'Button_ModReference' })
        or btn
    local hitbox_btn = first_component(scene, { 'Button_ModReference' }) or btn
    local real_chk = first_component(scene, { 'ModEnabled_CheckBox', 'Mod_CheckBox', 'CheckBox_Template' })
    local panel_bg = first_component(scene, { 'Black_BG', 'ModRow_BG', 'ShadedBG' }) or rw.solid
    local backdrop = first_component(scene, { 'ShadedBG', 'Black_BG' }) or panel_bg
    return {
        btn = btn,
        cancel_btn = cancel_btn,
        hitbox_btn = hitbox_btn,
        icons = icons,
        icon_quad = icons.any,
        solid_quad = rw.solid,
        solid_is_beall = rw.solid_is_beall,
        txt = rw.txt,
        status_txt = rw.status_txt,
        chk = icons.any and hitbox_btn or (real_chk or btn),
        chk_uses_icon_quad = icons.any ~= nil,
        chk_is_button_fallback = icons.any == nil and real_chk == nil,
        bg = rw.solid,
        panel_bg = panel_bg,
        backdrop = backdrop,
        detail_title = dw.title,
        detail_author = dw.author,
        detail_type = dw.status,
        detail_sep = dw.sep,
        detail_desc = dw.desc,
    }
end

---@param a table?
---@param b table?
---@return table?
local function union_rect(a, b)
    if not a then
        return b
    end
    if not b then
        return a
    end
    local x1 = math.min(a.x, b.x)
    local y1 = math.min(a.y, b.y)
    local x2 = math.max(a.x + a.width, b.x + b.width)
    local y2 = math.max(a.y + a.height, b.y + b.height)
    return { x = x1, y = y1, width = x2 - x1, height = y2 - y1 }
end

---@param scene any
---@param cw table?
---@param list_r table
---@return table
local function measure_details_rect(scene, cw, list_r)
    local details_grp = first_component(scene, { 'ModDetails_Group', 'Mod_Details_Group' })
    local img_quad = get_child(scene, 'ModImage_Quad')
    local text_grp = get_child(scene, 'ModTextFormatting_Group')
    local det_w = union_rect(UiCommon.get_world_rect(details_grp), UiCommon.get_world_rect(img_quad))
    det_w = union_rect(det_w, UiCommon.get_world_rect(text_grp))
    local det_r = UiCommon.to_parent_local(det_w, cw)
    if det_r and det_r.width >= 0.12 and det_r.height >= 0.25 then
        local pad = 0.008
        local x = math.max(0, det_r.x - pad)
        local y = math.max(0, det_r.y - pad)
        return {
            x = x,
            y = y,
            width = math.min(0.985 - x, det_r.width + pad * 2),
            height = math.min(0.96 - y, det_r.height + pad * 2),
        }
    end
    local right_x = math.min(0.70, list_r.x + list_r.width + 0.025)
    local right_w = math.max(0.22, 0.96 - right_x)
    return { x = right_x, y = list_r.y, width = right_w, height = list_r.height }
end

---@param mw table?
---@param confirm_w table?
---@return table, table
local function compute_top_tab_rects(mw, confirm_w)
    local tab_w = math.min(0.18, math.max(0.13, confirm_w and confirm_w.width or 0.155))
    local tab_h = math.min(0.056, math.max(0.044, confirm_w and confirm_w.height or 0.052))
    local tab_gap = 0.008
    local top_y = mw and mw.y or 0.104
    -- Cap y <= 0.042 so Mods_Group Anim_On slide-in at attach() time never pushes tabs onto MOD MANAGER.
    local tab_y = math.min(0.042, math.max(0.014, top_y - tab_h - 0.006))
    local center_x = mw and (mw.x + mw.width * 0.5) or 0.50
    local total_w = tab_w * 2 + tab_gap
    -- Keep tabs well clear of top-left main-menu HUD icons (x <= 0.22 on 1280x720).
    local left_x = math.max(0.24, center_x - total_w * 0.5)
    return { x = left_x, y = tab_y, width = tab_w, height = tab_h }, {
        x = left_x + tab_w + tab_gap,
        y = tab_y,
        width = tab_w,
        height = tab_h,
    }
end

---@param scene any
---@param cw table?
---@param list_r table
---@param row_h number
---@return number, number, number, number, number
local function measure_column_anchors(scene, cw, list_r, row_h)
    local icon_comp = first_component(scene, { 'ModStatusIcon_NotLoaded_Quad', 'ModStatusIcon_Loaded_Quad' })
    local icon_r = UiCommon.to_parent_local(UiCommon.get_world_rect(icon_comp), cw)
    local status_hdr =
        UiCommon.to_parent_local(UiCommon.get_world_rect(get_child(scene, 'ModStatusHeader_Text')), cw)
    local name_hdr =
        UiCommon.to_parent_local(UiCommon.get_world_rect(get_child(scene, 'ModNameHeader_Text')), cw)
    local icon_w = icon_r and math.max(0.018, math.min(0.036, icon_r.width)) or math.min(0.032, row_h * 0.72)
    local icon_h = icon_r and math.max(0.024, math.min(row_h * 0.85, icon_r.height)) or (row_h * 0.74)
    local icon_x = status_hdr and (status_hdr.x + math.max(0, (status_hdr.width - icon_w) * 0.5))
        or (list_r.x + 0.016)
    local name_x = name_hdr and name_hdr.x or (icon_x + icon_w + 0.025)
    local status_right = list_r.x + list_r.width - 0.015
    return icon_x, icon_w, icon_h, name_x, status_right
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
    local confirm_w = UiCommon.get_world_rect(confirm_comp)
    local confirm_r = UiCommon.to_parent_local(confirm_w, cw)
    local tab_mods, tab_dlls = compute_top_tab_rects(cw, confirm_w)

    local stride = math.min(list_r.height / MAX_VISIBLE_ROWS, 0.049)
    local row_h = stride * 0.96
    local icon_x, icon_w, icon_h, name_x, status_right = measure_column_anchors(scene, cw, list_r, row_h)

    local footer_y = confirm_r and confirm_r.y or (list_r.y + list_r.height + 0.04)
    local footer_h = confirm_r and math.max(0.045, confirm_r.height) or 0.06
    local pager_h = math.min(0.052, footer_h)
    local pager_y = list_r.y + list_r.height - pager_h
    local apply_btn = confirm_r
            and { x = confirm_r.x, y = confirm_r.y, width = confirm_r.width, height = confirm_r.height }
        or { x = list_r.x + list_r.width - 0.24, y = footer_y, width = 0.24, height = footer_h }
    local details_r = measure_details_rect(scene, cw, list_r)
    return {
        tab_mods = tab_mods,
        tab_dlls = tab_dlls,
        list_x = list_r.x,
        list_y = list_r.y,
        list_w = list_r.width,
        row_h = row_h,
        row_stride = stride,
        icon_x = icon_x,
        icon_w = icon_w,
        icon_h = icon_h,
        name_x = name_x,
        status_right = status_right,
        details_r = details_r,
        prev_btn = { x = list_r.x + 0.01, y = pager_y, width = 0.14, height = pager_h },
        page_lbl = { x = list_r.x + 0.16, y = pager_y, width = 0.12, height = pager_h },
        next_btn = { x = list_r.x + 0.29, y = pager_y, width = 0.14, height = pager_h },
        apply_btn = apply_btn,
    }
end

---@param scene any
---@return any[]
local function collect_stock_list_widgets(scene)
    local list = {}
    for i = 1, #STOCK_LIST_CANDIDATES do
        local comp = get_child(scene, STOCK_LIST_CANDIDATES[i])
        if comp then
            local already_hidden = false
            if type(comp.Get_Hidden) == 'function' then
                local ok_h, h = pcall(comp.Get_Hidden, comp)
                already_hidden = ok_h and h == true
            end
            if not already_hidden then
                list[#list + 1] = comp
            end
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

---@param status string
---@return string
local function status_icon_texture(status)
    return STATUS_ICON_TEXTURES[status] or ICON_TEX_NOT_LOADED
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

---@param widget any
---@param tex string
---@return boolean
local function try_set_quad_texture(widget, tex)
    if not widget or type(widget.Set_Texture) ~= 'function' then
        return false
    end
    local ok, res = pcall(widget.Set_Texture, widget, tex)
    return ok and res ~= false
end

---@param btn any
local function make_invisible_hitbox(btn)
    if not btn then
        return
    end
    UiCommon.tint_widget(btn, COLOR_INVISIBLE)
    if type(btn.Set_Is_Mouse_Over_Hilight_Enabled) == 'function' then
        pcall(btn.Set_Is_Mouse_Over_Hilight_Enabled, btn, false)
    end
    if type(btn.Set_Is_Automated) == 'function' then
        btn:Set_Is_Automated(false)
    end
end

---@param tbl table?
---@param keys string[]
---@param hidden boolean
local function set_keys_hidden(tbl, keys, hidden)
    if not tbl then
        return
    end
    for i = 1, #keys do
        local widget = tbl[keys[i]]
        if widget then
            widget:Set_Hidden(hidden)
        end
    end
end

---@param widget any
---@param hidden boolean
---@param interactive boolean
local function set_control_active(widget, hidden, interactive)
    if not widget then
        return
    end
    widget:Set_Hidden(hidden)
    if type(widget.Enable_Mouse_Collision) == 'function' then
        widget:Enable_Mouse_Collision((not hidden) and interactive)
    end
end

---@param slot DllRowSlot
---@param hidden boolean
local function set_row_hidden(slot, hidden)
    set_keys_hidden(slot, ROW_WIDGET_KEYS, hidden)
    set_control_active(slot.chk, hidden, true)
    set_control_active(slot.select_btn, hidden, true)
end

---@param state DllModsUIState
local function hide_all_rows(state)
    for i = 1, #state.rows do
        set_row_hidden(state.rows[i], true)
    end
end

---@param slot DllRowSlot
---@param status string
local function show_row_status_icon(slot, status)
    if slot.icon_loaded and slot.icon_pending_on and slot.icon_pending_off and slot.icon_not_loaded then
        local is_loaded = status == 'builtin' or status == 'loaded'
        local is_on = status == 'pending_on'
        local is_off = status == 'pending_off'
        slot.icon_loaded:Set_Hidden(not is_loaded)
        slot.icon_pending_on:Set_Hidden(not is_on)
        slot.icon_pending_off:Set_Hidden(not is_off)
        slot.icon_not_loaded:Set_Hidden(is_loaded or is_on or is_off)
        return
    end
    if slot.icon then
        try_set_quad_texture(slot.icon, status_icon_texture(status))
        slot.icon:Set_Hidden(false)
    end
end

---@param state DllModsUIState
---@param chk any
---@param icon any
---@param checked boolean
---@param status string?
---@param force_text_fallback boolean?
local function sync_toggle(state, chk, icon, checked, status, force_text_fallback)
    if icon then
        local tex = status and status_icon_texture(status)
            or (checked and ICON_TEX_LOADED or ICON_TEX_NOT_LOADED)
        try_set_quad_texture(icon, tex)
        return
    end
    if not state.templates.chk_uses_icon_quad or force_text_fallback then
        UiCommon.sync_checkbox(chk, checked)
    end
    if force_text_fallback or state.templates.chk_is_button_fallback then
        UiCommon.set_text_label(chk, checked and 'TEXT_V2_DLL_TOGGLE_ON' or 'TEXT_V2_DLL_TOGGLE_OFF')
    end
end

---@param state DllModsUIState
---@param ctrl any
---@param forced boolean?
---@param current boolean
---@param is_hitbox boolean?
---@return boolean
local function resolve_toggle_next(state, ctrl, forced, current, is_hitbox)
    if
        (is_hitbox or state.templates.chk_uses_icon_quad or state.templates.chk_is_button_fallback)
        and forced == nil
    then
        return not current
    end
    return UiCommon.resolve_checkbox_next(ctrl, forced, current)
end

---@param state DllModsUIState
---@param hidden boolean
local function set_notice_hidden(state, hidden)
    set_control_active(state.notice_bg, hidden, false)
    set_control_active(state.notice_lbl, hidden, false)
    set_control_active(state.core_reset_btn, hidden or state.meta.core_crash_stopped ~= true, true)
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
    set_control_active(state.prev_btn, hidden, true)
    set_control_active(state.page_lbl, hidden, false)
    set_control_active(state.next_btn, hidden, true)
end

---@param panel DllDetailsPanel?
---@param hidden boolean
local function set_details_hidden(panel, hidden)
    set_keys_hidden(panel, DETAILS_WIDGET_KEYS, hidden)
end

---@param widget any
---@param r table
local function apply_bounds(widget, r)
    if widget and type(widget.Set_Bounds) == 'function' then
        widget:Set_Bounds(r.x, r.y, r.width, r.height)
    end
end

---@param state DllModsUIState?
---@return DllBuildTx
local function new_tx(state)
    return {
        step = 'init',
        aborted = false,
        state = state,
        widgets = {},
    }
end

---@param tx DllBuildTx
---@param step_name string
---@param tpl any
---@param parent any
---@param name string
---@param rect table
---@param interactive boolean
---@return any
local function tx_spawn_hidden(tx, step_name, tpl, parent, name, rect, interactive)
    tx.step = step_name
    if not tpl or not parent then
        error('missing_template:' .. name)
    end
    local obj = tpl:Clone(parent, name)
    if not obj then
        error('clone_nil:' .. name)
    end
    -- Record handle BEFORE any fallible call (including first Set_Hidden) so rollback never leaks it.
    tx.widgets[#tx.widgets + 1] = obj
    obj:Set_Hidden(true)
    if type(obj.Enable_Mouse_Collision) == 'function' then
        obj:Enable_Mouse_Collision(false)
    end
    if type(obj.Clear_User_ID) == 'function' then
        obj:Clear_User_ID()
    end
    if type(obj.Enable) == 'function' then
        obj:Enable(true)
    end
    UiCommon.set_tooltip(obj, nil)
    apply_bounds(obj, rect)
    if interactive then
        if type(obj.Set_Is_Event_Source) == 'function' then
            obj:Set_Is_Event_Source(true)
        end
        if type(obj.Set_Is_Automated) == 'function' then
            obj:Set_Is_Automated(true)
        end
    end
    return obj
end

---@param tx DllBuildTx
---@param step_name string
---@param ev string
---@param widget any
---@param handler function
local function tx_bind(tx, step_name, ev, widget, handler)
    tx.step = step_name
    UiCommon.bind_signal(ev, widget, function(...)
        if tx.aborted or (tx.state and tx.state.closed) then
            return
        end
        handler(...)
    end)
end

---@param tx DllBuildTx
---@param step_name string
---@param ctrl any
---@param callback fun(forced: boolean?)
local function tx_bind_checkbox(tx, step_name, ctrl, callback)
    tx_bind(tx, step_name .. '_on', 'Button_Set_Checked', ctrl, function()
        callback(true)
    end)
    tx_bind(tx, step_name .. '_off', 'Button_Set_Unchecked', ctrl, function()
        callback(false)
    end)
    tx_bind(tx, step_name .. '_click', 'Button_Clicked', ctrl, function()
        callback(nil)
    end)
end

-- Never call Unregister_GUI_Event_Signal or :Destroy() on live stock UI_ModManager_Scene children
-- (P224a Esc crash guard): mark callbacks permanently inert and hide/disable every created widget.
---@param tx DllBuildTx
local function rollback_tx(tx)
    tx.aborted = true
    if tx.state then
        tx.state.closed = true
    end
    for i = #tx.widgets, 1, -1 do
        local w = tx.widgets[i]
        if w then
            if type(w.Set_Hidden) == 'function' then
                pcall(w.Set_Hidden, w, true)
            end
            if type(w.Enable_Mouse_Collision) == 'function' then
                pcall(w.Enable_Mouse_Collision, w, false)
            end
            if type(w.Set_Is_Event_Source) == 'function' then
                pcall(w.Set_Is_Event_Source, w, false)
            end
            if type(w.Set_Is_Automated) == 'function' then
                pcall(w.Set_Is_Automated, w, false)
            end
        end
    end
end

---@param tx DllBuildTx
---@param state DllModsUIState
---@return DllDetailsPanel
local function build_details_panel_tx(tx, state)
    local t = state.templates
    local parent = state.container
    local dr = state.layout.details_r
    local pad_x = dr.width * 0.06
    local inner_x = dr.x + pad_x
    local inner_w = math.max(0.10, dr.width - pad_x * 2)
    local bg = tx_spawn_hidden(tx, 'spawn_detail_bg', t.solid_quad, parent, 'V2DllDetail_BG', dr, false)
    UiCommon.tint_widget(bg, COLOR_SOLID_DARK)
    local title = tx_spawn_hidden(
        tx,
        'spawn_detail_title',
        t.detail_title,
        parent,
        'V2DllDetail_Title',
        { x = inner_x, y = dr.y + dr.height * 0.05, width = inner_w, height = dr.height * 0.13 },
        false
    )
    local author = tx_spawn_hidden(
        tx,
        'spawn_detail_author',
        t.detail_author,
        parent,
        'V2DllDetail_Author',
        { x = inner_x, y = dr.y + dr.height * 0.19, width = inner_w, height = dr.height * 0.08 },
        false
    )
    local status = tx_spawn_hidden(
        tx,
        'spawn_detail_status',
        t.detail_type,
        parent,
        'V2DllDetail_Status',
        { x = inner_x, y = dr.y + dr.height * 0.28, width = inner_w, height = dr.height * 0.08 },
        false
    )
    local sep = t.detail_sep
        and tx_spawn_hidden(tx, 'spawn_detail_sep', t.detail_sep, parent, 'V2DllDetail_Sep', {
            x = inner_x,
            y = dr.y + dr.height * 0.37,
            width = inner_w,
            height = math.max(0.008, dr.height * 0.02),
        }, false)
    local desc = tx_spawn_hidden(
        tx,
        'spawn_detail_desc',
        t.detail_desc,
        parent,
        'V2DllDetail_Desc',
        { x = inner_x, y = dr.y + dr.height * 0.42, width = inner_w, height = dr.height * 0.54 },
        false
    )
    return {
        bg = bg,
        title = title,
        author = author,
        status = status,
        sep = sep,
        desc = desc,
    }
end

---@param state DllModsUIState
---@return DllDetailsPanel
local function ensure_details_panel(state)
    if state.details then
        return state.details
    end
    local tx = new_tx(nil)
    local ok, panel_or_err = pcall(build_details_panel_tx, tx, state)
    if not ok then
        rollback_tx(tx)
        error(tx.step .. ': ' .. tostring(panel_or_err))
    end
    state.details = panel_or_err
    return panel_or_err
end

---@param panel DllDetailsPanel
---@param entry DllModEntry
local function populate_entry_meta(panel, entry)
    local ver = (type(entry.version) == 'string' and #entry.version > 0) and entry.version or '1.0'
    if type(entry.author) == 'string' and #entry.author > 0 then
        UiCommon.set_text_label(panel.author, entry.author .. ' - Version ' .. ver)
        return
    end
    local meta_id = entry.is_core == true and 'TEXT_V2_DLL_CORE_META' or 'TEXT_V2_DLL_DEFAULT_META'
    if panel.author and type(panel.author.Set_Formatted_Text) == 'function' then
        panel.author:Set_Formatted_Text(meta_id, ver)
    else
        UiCommon.set_text_label(panel.author, meta_id)
    end
end

---@param state DllModsUIState
local function update_details_panel(state)
    if state.active_tab ~= 'dlls' then
        set_details_hidden(state.details, true)
        return
    end
    local entry = state.entries[state.selected_idx] or state.entries[1]
    if not entry then
        set_details_hidden(state.details, true)
        return
    end
    local panel = ensure_details_panel(state)
    UiCommon.set_text_label(panel.title, entry.name)
    populate_entry_meta(panel, entry)
    UiCommon.set_text_label(panel.status, status_text_id(entry.status))
    if type(entry.description) == 'string' and #entry.description > 0 then
        UiCommon.set_text_label(panel.desc, entry.description)
    else
        local desc_id = entry.is_core == true and 'TEXT_V2_DLL_CORE_DESC' or 'TEXT_V2_DLL_DEFAULT_DESC'
        UiCommon.set_text_label(panel.desc, desc_id)
    end
    set_details_hidden(panel, false)
end

---@param modal DllWarnModal
local function hide_fallback_modal_safe(modal)
    for i = 1, #FALLBACK_MODAL_KEYS do
        local w = modal[FALLBACK_MODAL_KEYS[i]]
        if w then
            if type(w.Set_Hidden) == 'function' then
                pcall(w.Set_Hidden, w, true)
            end
            if type(w.Enable_Mouse_Collision) == 'function' then
                pcall(w.Enable_Mouse_Collision, w, false)
            end
        end
    end
end

---@param state DllModsUIState
---@param hidden boolean
local function set_fallback_modal_hidden(state, hidden)
    local modal = state.modal
    if not modal or modal.dialog_scene then
        return
    end
    if hidden then
        hide_fallback_modal_safe(modal)
        return
    end
    set_keys_hidden(modal, FALLBACK_MODAL_KEYS, false)
    for i = 1, #FALLBACK_MODAL_INTERACTIVE_KEYS do
        set_control_active(modal[FALLBACK_MODAL_INTERACTIVE_KEYS[i]], false, true)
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
    local modal = state.modal
    if not modal then
        return
    end
    if modal.dialog_scene then
        modal.closed = true
        if type(modal.signal_regs) == 'table' and state.unregister_signal then
            for i = 1, #modal.signal_regs do
                pcall(state.unregister_signal, modal.signal_regs[i])
            end
        end
        modal.signal_regs = nil
        if type(modal.dialog_scene.Destroy) == 'function' then
            pcall(modal.dialog_scene.Destroy, modal.dialog_scene)
        end
        state.modal = nil
        return
    end
    if modal.dont_show_chk then
        pcall(sync_toggle, state, modal.dont_show_chk, modal.dont_show_icon, false, nil)
    end
    set_fallback_modal_hidden(state, true)
end

---@param state DllModsUIState
local function on_modal_confirm(state)
    if not state.modal_open then
        return
    end
    if not UiCommon.is_scene_alive(state) then
        close_warning_modal(state)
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
    if not state.modal_open then
        return
    end
    close_warning_modal(state)
    if UiCommon.is_scene_alive(state) then
        refresh_rows(state)
    end
end

---@param state DllModsUIState
---@param modal DllWarnModal
---@param forced boolean?
local function apply_modal_dont_show_toggle(state, modal, forced)
    local is_hitbox = modal.dialog_scene ~= nil or modal.dont_show_icon ~= nil
    local next_val = resolve_toggle_next(state, modal.dont_show_chk, forced, state.modal_dont_show, is_hitbox)
    state.modal_dont_show = next_val
    sync_toggle(state, modal.dont_show_chk, modal.dont_show_icon, next_val, nil, modal.dialog_scene ~= nil)
end

---@param state DllModsUIState
---@param forced boolean?
local function on_modal_dont_show_toggle(state, forced)
    local modal = state.modal
    if not UiCommon.is_scene_alive(state) or not state.modal_open or not modal or modal.busy then
        return
    end
    modal.busy = true
    local ok, err = pcall(apply_modal_dont_show_toggle, state, modal, forced)
    modal.busy = false
    if not ok then
        record_first_error('modal_dont_show', err)
    end
end

---@param group any
local function settle_group_animation(group)
    if not group then
        return
    end
    if type(group.Get_Animation_Length) == 'function' and type(group.Set_Animation_Frame) == 'function' then
        local ok, len = pcall(group.Get_Animation_Length, group)
        if ok and type(len) == 'number' and len > 0 then
            pcall(group.Set_Animation_Frame, group, len)
        end
    end
    if type(group.Stop_Animation) == 'function' then
        pcall(group.Stop_Animation, group, false)
    end
end

---@param regs any[]
---@param reg any
local function push_reg(regs, reg)
    if reg ~= nil then
        regs[#regs + 1] = reg
    end
end

---@param dlg any
local function destroy_dialog_scene(dlg)
    if dlg and type(dlg.Destroy) == 'function' then
        pcall(dlg.Destroy, dlg)
    end
end

---@param grp any
---@param caption any
---@param black_bg any
---@param close_btn any
---@param btn1 any
---@return any, any, any, any
local function build_dialog_modal_children(grp, caption, black_bg, close_btn, btn1)
    local wl = WARN_MODAL_LAYOUT
    local title = UiCommon.spawn_widget(caption, grp, 'V2DllWarn_Title', wl.title, false)
    local dont_lbl = UiCommon.spawn_widget(caption, grp, 'V2DllWarn_DontShowLbl', wl.dont_show_lbl, false)
    local dont_chk =
        UiCommon.spawn_widget(close_btn or btn1, grp, 'V2DllWarn_DontShowChk', wl.dont_show_chk, true)
    if not title or not dont_lbl or not dont_chk then
        return nil, nil, nil, nil
    end
    UiCommon.tint_widget(title, COLOR_TITLE_ORANGE)
    UiCommon.set_text_label(title, 'TEXT_V2_DLL_WARN_TITLE')
    title:Set_Hidden(false)
    local dont_icon = black_bg
        and UiCommon.spawn_widget(black_bg, grp, 'V2DllWarn_DontShowIcon', wl.dont_show_icon, false)
    if dont_icon then
        settle_group_animation(dont_icon)
        UiCommon.tint_widget(dont_icon, COLOR_WHITE)
        if try_set_quad_texture(dont_icon, ICON_TEX_NOT_LOADED) then
            dont_icon:Set_Hidden(false)
            make_invisible_hitbox(dont_chk)
        else
            dont_icon:Set_Hidden(true)
            dont_icon = nil
        end
    end
    if not dont_icon then
        apply_bounds(dont_chk, {
            x = wl.dont_show_icon.x - 0.005,
            y = wl.dont_show_icon.y - 0.005,
            width = 0.045,
            height = 0.066,
        })
    end
    UiCommon.set_text_label(dont_lbl, 'TEXT_V2_DLL_WARN_DONT_SHOW')
    dont_lbl:Set_Hidden(false)
    dont_chk:Set_Hidden(false)
    return title, dont_icon, dont_lbl, dont_chk
end

---@param state DllModsUIState
---@param dlg any
---@return DllWarnModal?
local function configure_stock_dialog_modal(state, dlg)
    local grp = get_child(dlg, 'DialogBox_Group')
    local caption = get_child(dlg, 'Caption')
    local btn1 = get_child(dlg, 'Button_1')
    local btn3 = get_child(dlg, 'Button_3')
    if not grp or not caption or not btn1 or not btn3 then
        return nil
    end
    local wl = WARN_MODAL_LAYOUT
    local frame = get_child(dlg, 'Frame')
    local btn_grp = get_child(dlg, 'Button_Group')
    local btn2 = get_child(dlg, 'Button_2')
    local close_btn = get_child(dlg, 'CloseButton')
    local black_bg = get_child(dlg, 'Black_BG')

    settle_group_animation(grp)
    apply_bounds(grp, wl.dialog_group)
    apply_bounds(frame, wl.frame)
    if btn2 then
        btn2:Set_Hidden(true)
    end

    -- Clone all modal children strictly from DialogBox's own components (zero cross-scene cloning).
    local title, dont_icon, dont_lbl, dont_chk =
        build_dialog_modal_children(grp, caption, black_bg, close_btn, btn1)
    if not title then
        return nil
    end
    if close_btn then
        close_btn:Set_Hidden(true)
    end

    apply_bounds(caption, wl.caption)
    UiCommon.set_text_label(caption, 'TEXT_V2_DLL_WARN_BODY')
    caption:Set_Hidden(false)

    apply_bounds(btn_grp, wl.button_group)
    apply_bounds(btn1, wl.confirm_btn)
    apply_bounds(btn3, wl.cancel_btn)
    UiCommon.set_text_label(btn1, 'TEXT_V2_DLL_WARN_CONFIRM')
    UiCommon.set_text_label(btn3, 'TEXT_V2_DLL_WARN_CANCEL')
    btn1:Set_Hidden(false)
    btn3:Set_Hidden(false)

    local regs = {}
    local modal = {
        dialog_scene = dlg,
        signal_regs = regs,
        closed = false,
        backdrop = get_child(dlg, 'ShadedBG'),
        panel = grp,
        title = title,
        body = caption,
        dont_show_icon = dont_icon,
        dont_show_chk = dont_chk,
        dont_show_lbl = dont_lbl,
        confirm_btn = btn1,
        cancel_btn = btn3,
        busy = false,
    }
    push_reg(
        regs,
        UiCommon.bind_signal('Button_Clicked', dont_chk, function()
            if not modal.closed then
                guard_ui_action('modal_dont_show', on_modal_dont_show_toggle, state, nil)
            end
        end)
    )
    push_reg(
        regs,
        UiCommon.bind_signal('Button_Clicked', btn1, function()
            if not modal.closed then
                guard_ui_action('modal_confirm', on_modal_confirm, state)
            end
        end)
    )
    push_reg(
        regs,
        UiCommon.bind_signal('Button_Clicked', btn3, function()
            if not modal.closed then
                guard_ui_action('modal_cancel', on_modal_cancel, state)
            end
        end)
    )
    push_reg(
        regs,
        UiCommon.bind_signal('Game_Command', dlg, function(_, _, _, _, signal_data)
            if
                not modal.closed
                and type(signal_data) == 'table'
                and signal_data.GameCommand == 'COMMAND_DISMISS_DIALOG'
            then
                guard_ui_action('modal_dismiss', on_modal_cancel, state)
            end
        end)
    )
    return modal
end

---@param state DllModsUIState
---@return DllWarnModal?
local function open_stock_dialog_modal(state)
    if not state.load_gui_scene then
        return nil
    end
    local ok, dlg = pcall(state.load_gui_scene, 'DialogBox')
    if not ok or not dlg then
        return nil
    end
    local ok_cfg, modal_or_err = pcall(configure_stock_dialog_modal, state, dlg)
    if not ok_cfg then
        destroy_dialog_scene(dlg)
        record_first_error('dialog_modal', modal_or_err)
        return nil
    end
    if not modal_or_err then
        destroy_dialog_scene(dlg)
        return nil
    end
    return modal_or_err
end

---@param tx DllBuildTx
---@param state DllModsUIState
---@return DllWarnModal
local function build_fallback_modal_tx(tx, state)
    local t = state.templates
    local parent = state.container
    local backdrop = tx_spawn_hidden(
        tx,
        'spawn_warn_backdrop',
        t.backdrop,
        parent,
        'V2DllWarn_Backdrop',
        { x = 0, y = 0, width = 1, height = 1 },
        true
    )
    local panel = tx_spawn_hidden(
        tx,
        'spawn_warn_panel',
        t.panel_bg,
        parent,
        'V2DllWarn_Panel',
        { x = 0.16, y = 0.20, width = 0.68, height = 0.56 },
        true
    )
    local title = tx_spawn_hidden(
        tx,
        'spawn_warn_title',
        t.detail_title or t.txt,
        parent,
        'V2DllWarn_Title',
        { x = 0.20, y = 0.24, width = 0.60, height = 0.06 },
        false
    )
    UiCommon.set_text_label(title, 'TEXT_V2_DLL_WARN_TITLE')
    local body = tx_spawn_hidden(
        tx,
        'spawn_warn_body',
        t.txt,
        parent,
        'V2DllWarn_Body',
        { x = 0.20, y = 0.32, width = 0.60, height = 0.20 },
        false
    )
    UiCommon.set_text_label(body, 'TEXT_V2_DLL_WARN_BODY')
    local dont_icon = t.icon_quad
        and tx_spawn_hidden(
            tx,
            'spawn_warn_dont_icon',
            t.icon_quad,
            parent,
            'V2DllWarn_DontShowIcon',
            { x = 0.22, y = 0.545, width = 0.032, height = 0.045 },
            false
        )
    local dont_chk = tx_spawn_hidden(
        tx,
        'spawn_warn_dont_chk',
        t.chk,
        parent,
        'V2DllWarn_DontShowChk',
        { x = 0.22, y = 0.545, width = 0.04, height = 0.045 },
        true
    )
    if dont_icon then
        make_invisible_hitbox(dont_chk)
    end
    local dont_lbl = tx_spawn_hidden(
        tx,
        'spawn_warn_dont_lbl',
        t.txt,
        parent,
        'V2DllWarn_DontShowLbl',
        { x = 0.27, y = 0.545, width = 0.45, height = 0.045 },
        false
    )
    UiCommon.set_text_label(dont_lbl, 'TEXT_V2_DLL_WARN_DONT_SHOW')
    local confirm_btn = tx_spawn_hidden(
        tx,
        'spawn_warn_confirm',
        t.btn,
        parent,
        'V2DllWarn_ConfirmBtn',
        { x = 0.26, y = 0.64, width = 0.20, height = 0.06 },
        true
    )
    UiCommon.set_text_label(confirm_btn, 'TEXT_V2_DLL_WARN_CONFIRM')
    local cancel_btn = tx_spawn_hidden(
        tx,
        'spawn_warn_cancel',
        t.cancel_btn,
        parent,
        'V2DllWarn_CancelBtn',
        { x = 0.54, y = 0.64, width = 0.20, height = 0.06 },
        true
    )
    UiCommon.set_text_label(cancel_btn, 'TEXT_V2_DLL_WARN_CANCEL')

    local modal = {
        dialog_scene = nil,
        backdrop = backdrop,
        panel = panel,
        title = title,
        body = body,
        dont_show_icon = dont_icon,
        dont_show_chk = dont_chk,
        dont_show_lbl = dont_lbl,
        confirm_btn = confirm_btn,
        cancel_btn = cancel_btn,
        busy = false,
    }
    if dont_icon then
        tx_bind(tx, 'bind_warn_dont_chk', 'Button_Clicked', dont_chk, function()
            guard_ui_action('modal_dont_show', on_modal_dont_show_toggle, state, nil)
        end)
    else
        tx_bind_checkbox(tx, 'bind_warn_dont_chk', dont_chk, function(forced)
            guard_ui_action('modal_dont_show', on_modal_dont_show_toggle, state, forced)
        end)
    end
    tx_bind(tx, 'bind_warn_confirm', 'Button_Clicked', confirm_btn, function()
        guard_ui_action('modal_confirm', on_modal_confirm, state)
    end)
    tx_bind(tx, 'bind_warn_cancel', 'Button_Clicked', cancel_btn, function()
        guard_ui_action('modal_cancel', on_modal_cancel, state)
    end)
    return modal
end

---@param state DllModsUIState
---@return DllWarnModal?
local function ensure_fallback_warning_modal(state)
    if state.modal and not state.modal.dialog_scene then
        return state.modal
    end
    local tx = new_tx(nil)
    local ok, modal_or_err = pcall(build_fallback_modal_tx, tx, state)
    if not ok then
        rollback_tx(tx)
        record_first_error(tx.step, modal_or_err)
        return nil
    end
    state.modal = modal_or_err
    return modal_or_err
end

---@param state DllModsUIState
---@param modal DllWarnModal
local function reveal_warning_modal(state, modal)
    sync_toggle(state, modal.dont_show_chk, modal.dont_show_icon, false, nil, modal.dialog_scene ~= nil)
    if not modal.dialog_scene then
        set_fallback_modal_hidden(state, false)
    end
end

---@param state DllModsUIState
---@param entry_idx integer
local function open_warning_modal(state, entry_idx)
    local modal = open_stock_dialog_modal(state)
    if modal then
        state.modal = modal
    else
        modal = ensure_fallback_warning_modal(state)
        if not modal then
            return
        end
    end
    state.modal_open = true
    state.pending_enable_idx = entry_idx
    state.modal_dont_show = false
    local ok_show, show_err = pcall(reveal_warning_modal, state, modal)
    if not ok_show then
        close_warning_modal(state)
        record_first_error('open_warning_modal', show_err)
    end
end

---@param state DllModsUIState
---@param entry_idx integer
local function select_entry(state, entry_idx)
    if not UiCommon.is_scene_alive(state) or state.active_tab ~= 'dlls' or state.modal_open then
        return
    end
    if not state.entries[entry_idx] then
        return
    end
    if state.selected_idx ~= entry_idx then
        state.selected_idx = entry_idx
        UiCommon.play_sfx('SFX_GUI_Default_Button_Checked')
        refresh_rows(state)
    end
end

---@param state DllModsUIState
---@param slot DllRowSlot
---@param entry DllModEntry
---@param idx integer
---@param forced boolean?
local function apply_row_checkbox(state, slot, entry, idx, forced)
    -- Built-in Great War V2 core row cannot be switched via third-party controls and never opens the warning.
    if entry.is_core == true then
        sync_toggle(state, slot.chk, slot.icon, entry.enabled == true, entry.status)
        refresh_rows(state)
        return
    end
    local want = resolve_toggle_next(state, slot.chk, forced, entry.enabled)
    if want == entry.enabled then
        sync_toggle(state, slot.chk, slot.icon, entry.enabled, entry.status)
        refresh_rows(state)
    elseif want and entry.status == 'incompatible_build' then
        sync_toggle(state, slot.chk, slot.icon, false, entry.status)
        refresh_rows(state)
    elseif want and state.ui_prefs.do_not_show_dll_warning ~= true then
        -- Keep box visually unchecked until the player confirms the risk warning modal.
        sync_toggle(state, slot.chk, slot.icon, false, entry.status)
        refresh_rows(state)
        open_warning_modal(state, idx)
    else
        apply_entry_toggle(state, idx, want)
    end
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
    state.selected_idx = idx
    slot.busy = true
    local ok, err = pcall(apply_row_checkbox, state, slot, entry, idx, forced)
    slot.busy = false
    if not ok then
        record_first_error('row_checkbox', err)
    end
end

---@param lo DllModsLayout
---@param row_idx integer
---@param y_offset number
---@return table, table, table, table, table, table
local function compute_row_rects(lo, row_idx, y_offset)
    local y = lo.list_y + y_offset + ((row_idx - 1) * lo.row_stride)
    local bg_r = { x = lo.list_x, y = y, width = lo.list_w, height = lo.row_h }
    local icon_r = {
        x = lo.icon_x,
        y = y + (lo.row_h - lo.icon_h) * 0.5,
        width = lo.icon_w,
        height = lo.icon_h,
    }
    local chk_pad = 0.006
    local chk_r = {
        x = math.max(lo.list_x, icon_r.x - chk_pad),
        y = y,
        width = icon_r.width + chk_pad * 2,
        height = lo.row_h,
    }
    local status_w = math.max(0.22, lo.list_w * 0.40)
    local status_x = math.max(lo.name_x + 0.16, lo.status_right - status_w)
    local name_w = math.max(0.16, status_x - lo.name_x - 0.010)
    local name_r = { x = lo.name_x, y = y + lo.row_h * 0.08, width = name_w, height = lo.row_h * 0.84 }
    local status_r = { x = status_x, y = y + lo.row_h * 0.08, width = status_w, height = lo.row_h * 0.84 }
    local select_x = chk_r.x + chk_r.width
    local select_r = {
        x = select_x,
        y = y,
        width = math.max(0.05, (lo.list_x + lo.list_w) - select_x),
        height = lo.row_h,
    }
    return bg_r, icon_r, chk_r, name_r, status_r, select_r
end

---@param slot DllRowSlot
---@param lo DllModsLayout
---@param row_idx integer
---@param y_offset number
local function reposition_row_slot(slot, lo, row_idx, y_offset)
    if slot.y_offset == y_offset then
        return
    end
    local bg_r, icon_r, chk_r, name_r, status_r, select_r = compute_row_rects(lo, row_idx, y_offset)
    apply_bounds(slot.bg, bg_r)
    apply_bounds(slot.selected_bg, bg_r)
    apply_bounds(slot.icon_loaded, icon_r)
    apply_bounds(slot.icon_pending_on, icon_r)
    apply_bounds(slot.icon_pending_off, icon_r)
    apply_bounds(slot.icon_not_loaded, icon_r)
    apply_bounds(slot.icon, icon_r)
    apply_bounds(slot.chk, chk_r)
    apply_bounds(slot.select_btn, select_r)
    apply_bounds(slot.name_lbl, name_r)
    apply_bounds(slot.status_lbl, status_r)
    slot.y_offset = y_offset
end

---@param tx DllBuildTx
---@param t table
---@param parent any
---@param suffix string
---@param icon_r table
---@return any, any, any, any, any
local function spawn_row_icons_tx(tx, t, parent, suffix, icon_r)
    if t.icons.has_all_four then
        return tx_spawn_hidden(
            tx,
            'spawn_row_icon_on',
            t.icons.loaded,
            parent,
            'V2DllRowIconOn_' .. suffix,
            icon_r,
            false
        ),
            tx_spawn_hidden(
                tx,
                'spawn_row_icon_pon',
                t.icons.pending_on,
                parent,
                'V2DllRowIconPOn_' .. suffix,
                icon_r,
                false
            ),
            tx_spawn_hidden(
                tx,
                'spawn_row_icon_poff',
                t.icons.pending_off,
                parent,
                'V2DllRowIconPOff_' .. suffix,
                icon_r,
                false
            ),
            tx_spawn_hidden(
                tx,
                'spawn_row_icon_off',
                t.icons.not_loaded,
                parent,
                'V2DllRowIconOff_' .. suffix,
                icon_r,
                false
            ),
            nil
    end
    local single = t.icon_quad
        and tx_spawn_hidden(tx, 'spawn_row_icon', t.icon_quad, parent, 'V2DllRowIcon_' .. suffix, icon_r, false)
    return nil, nil, nil, nil, single
end

---@param tx DllBuildTx
---@param state DllModsUIState
---@param row_idx integer
---@param y_offset number
---@return DllRowSlot
local function build_row_slot_tx(tx, state, row_idx, y_offset)
    local t = state.templates
    local parent = state.container
    local suffix = tostring(row_idx)
    local bg_r, icon_r, chk_r, name_r, status_r, select_r = compute_row_rects(state.layout, row_idx, y_offset)
    local bg = tx_spawn_hidden(tx, 'spawn_row_bg', t.bg, parent, 'V2DllRowBG_' .. suffix, bg_r, false)
    if t.solid_is_beall then
        UiCommon.tint_widget(bg, (row_idx % 2 == 0) and COLOR_ROW_ODD or COLOR_ROW_EVEN)
    end
    local selected_bg =
        tx_spawn_hidden(tx, 'spawn_row_sel_bg', t.solid_quad, parent, 'V2DllRowSelBG_' .. suffix, bg_r, false)
    UiCommon.tint_widget(selected_bg, COLOR_ROW_SELECTED)
    local icon_loaded, icon_pon, icon_poff, icon_off, single_icon =
        spawn_row_icons_tx(tx, t, parent, suffix, icon_r)
    local name_lbl =
        tx_spawn_hidden(tx, 'spawn_row_name', t.txt, parent, 'V2DllRowName_' .. suffix, name_r, false)
    local status_lbl = tx_spawn_hidden(
        tx,
        'spawn_row_status',
        t.status_txt,
        parent,
        'V2DllRowStatus_' .. suffix,
        status_r,
        false
    )
    local chk = tx_spawn_hidden(tx, 'spawn_row_chk', t.chk, parent, 'V2DllRowChk_' .. suffix, chk_r, true)
    if t.chk_uses_icon_quad then
        make_invisible_hitbox(chk)
    end
    local select_btn = tx_spawn_hidden(
        tx,
        'spawn_row_select',
        t.hitbox_btn,
        parent,
        'V2DllRowSelect_' .. suffix,
        select_r,
        true
    )
    make_invisible_hitbox(select_btn)
    local slot = {
        bg = bg,
        selected_bg = selected_bg,
        icon_loaded = icon_loaded,
        icon_pending_on = icon_pon,
        icon_pending_off = icon_poff,
        icon_not_loaded = icon_off,
        icon = single_icon,
        chk = chk,
        select_btn = select_btn,
        name_lbl = name_lbl,
        status_lbl = status_lbl,
        entry_idx = nil,
        y_offset = y_offset,
        busy = false,
    }
    if t.chk_uses_icon_quad then
        tx_bind(tx, 'bind_row_chk', 'Button_Clicked', slot.chk, function()
            guard_ui_action('row_checkbox', handle_row_checkbox, state, slot, nil)
        end)
    else
        tx_bind_checkbox(tx, 'bind_row_chk', slot.chk, function(forced)
            guard_ui_action('row_checkbox', handle_row_checkbox, state, slot, forced)
        end)
    end
    tx_bind(tx, 'bind_row_select', 'Button_Clicked', slot.select_btn, function()
        if slot.entry_idx then
            guard_ui_action('row_select', select_entry, state, slot.entry_idx)
        end
    end)
    return slot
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
    local tx = new_tx(nil)
    local ok, slot_or_err = pcall(build_row_slot_tx, tx, state, row_idx, y_offset)
    if not ok then
        rollback_tx(tx)
        error(tx.step .. ': ' .. tostring(slot_or_err))
    end
    state.rows[row_idx] = slot_or_err
    return slot_or_err
end

---@param state DllModsUIState
refresh_rows = function(state)
    hide_all_rows(state)
    if state.active_tab ~= 'dlls' then
        set_pager_hidden(state, true)
        set_details_hidden(state.details, true)
        return
    end
    local pages = page_count(state)
    if state.page > pages then
        state.page = pages
    elseif state.page < 1 then
        state.page = 1
    end
    if state.selected_idx < 1 or state.selected_idx > #state.entries then
        state.selected_idx = 1
    end
    local per_page = visible_row_limit(state)
    local start_idx = ((state.page - 1) * per_page) + 1
    local stop_idx = math.min(#state.entries, start_idx + per_page - 1)
    for entry_idx = start_idx, stop_idx do
        local row_idx = entry_idx - start_idx + 1
        local entry = state.entries[entry_idx]
        local slot = get_row_slot(state, row_idx)
        local is_selected = (entry_idx == state.selected_idx)
        slot.entry_idx = entry_idx
        sync_toggle(state, slot.chk, slot.icon, entry.enabled == true, entry.status)
        UiCommon.set_text_label(slot.name_lbl, format_entry_title(entry))
        UiCommon.set_text_label(slot.status_lbl, status_text_id(entry.status))
        set_row_hidden(slot, false)
        show_row_status_icon(slot, entry.status)
        if slot.selected_bg then
            slot.selected_bg:Set_Hidden(not is_selected)
        end
    end
    local show_pager = pages > 1
    set_pager_hidden(state, not show_pager)
    if show_pager and state.page_lbl then
        UiCommon.set_text_label(state.page_lbl, tostring(state.page) .. ' / ' .. tostring(pages))
    end
    update_details_panel(state)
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
local function hide_stock_widgets(state)
    if state.stock_hidden_by_us then
        return
    end
    -- Record each widget before hiding so any mid-loop throw still restores all earlier stock widgets.
    local candidates = collect_stock_list_widgets(state.scene)
    state.stock_widgets = {}
    state.stock_hidden_by_us = true
    for i = 1, #candidates do
        local comp = candidates[i]
        state.stock_widgets[#state.stock_widgets + 1] = comp
        comp:Set_Hidden(true)
    end
end

---@param state DllModsUIState
local function restore_stock_widgets(state)
    if not state.stock_hidden_by_us then
        return
    end
    for i = 1, #state.stock_widgets do
        local comp = state.stock_widgets[i]
        if comp and type(comp.Set_Hidden) == 'function' then
            pcall(comp.Set_Hidden, comp, false)
        end
    end
    state.stock_widgets = {}
    state.stock_hidden_by_us = false
end

---@param state DllModsUIState
---@param tab 'mods'|'dlls'
---@param silent boolean?
local function switch_tab(state, tab, silent)
    if not UiCommon.is_scene_alive(state) or state.modal_open then
        return
    end
    state.active_tab = tab
    local show_dlls = (tab == 'dlls')
    if show_dlls then
        hide_stock_widgets(state)
    else
        restore_stock_widgets(state)
    end
    set_control_active(state.apply_btn, not show_dlls, true)
    UiCommon.tint_widget(state.tab_mods_btn, show_dlls and COLOR_TAB_OFF or COLOR_TAB_ON)
    UiCommon.tint_widget(state.tab_dlls_btn, show_dlls and COLOR_TAB_ON or COLOR_TAB_OFF)
    if show_dlls then
        update_crash_notice(state)
        refresh_rows(state)
    else
        set_notice_hidden(state, true)
        hide_all_rows(state)
        set_pager_hidden(state, true)
        set_details_hidden(state.details, true)
    end
    if not silent then
        UiCommon.play_sfx('SFX_GUI_Pane_Tab_Button_Clicked')
    end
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

---@param container any
---@param scene any
---@return any
local function resolve_tab_parent(container, scene)
    if type(container.Get_Parent) == 'function' then
        local ok, parent = pcall(container.Get_Parent, container)
        if ok and parent then
            return parent
        end
    end
    return scene
end

---@param tx DllBuildTx
---@param state DllModsUIState
local function bind_state_signals(tx, state)
    tx_bind(tx, 'bind_tab_mods', 'Button_Clicked', state.tab_mods_btn, function()
        guard_ui_action('tab_mods', switch_tab, state, 'mods')
    end)
    tx_bind(tx, 'bind_tab_dlls', 'Button_Clicked', state.tab_dlls_btn, function()
        local ok, err = pcall(switch_tab, state, 'dlls')
        if not ok then
            record_first_error('tab_dlls', err)
            pcall(switch_tab, state, 'mods', true)
        end
    end)
    tx_bind(tx, 'bind_prev', 'Button_Clicked', state.prev_btn, function()
        guard_ui_action('page_prev', step_page, state, -1)
    end)
    tx_bind(tx, 'bind_next', 'Button_Clicked', state.next_btn, function()
        guard_ui_action('page_next', step_page, state, 1)
    end)
    tx_bind(tx, 'bind_apply', 'Button_Clicked', state.apply_btn, function()
        guard_ui_action('apply_restart', apply_and_restart, state)
    end)
    tx_bind(tx, 'bind_core_reset', 'Button_Clicked', state.core_reset_btn, function()
        guard_ui_action('core_reset', on_core_reset_clicked, state)
    end)
end

---@param tx DllBuildTx
---@param scene any
---@param container any
---@param templates table
---@param opts table?
---@param load_gui_scene (fun(name: string): any)?
---@return DllModsUIState
local function build_attached_state_tx(tx, scene, container, templates, opts, load_gui_scene)
    tx.step = 'load_state'
    local entries, meta = ModStore.load_dll_entries()
    local ui_prefs = ModStore.load_ui_prefs()
    local cfg = type(opts) == 'table' and opts or {}
    local is_test_kit = cfg.is_test_kit == true or (cfg.is_test_kit == nil and meta.is_test_kit == true)
    tx.step = 'measure_layout'
    local layout = measure_layout(scene, container)
    local tab_parent = resolve_tab_parent(container, scene)

    local tab_mods = tx_spawn_hidden(
        tx,
        'spawn_tab_mods',
        templates.btn,
        tab_parent,
        'V2DllTab_Mods_Button',
        layout.tab_mods,
        true
    )
    UiCommon.set_text_label(tab_mods, 'TEXT_V2_DLL_TAB_MODS')
    local tab_dlls = tx_spawn_hidden(
        tx,
        'spawn_tab_dlls',
        templates.btn,
        tab_parent,
        'V2DllTab_Dlls_Button',
        layout.tab_dlls,
        true
    )
    UiCommon.set_text_label(tab_dlls, 'TEXT_V2_DLL_TAB_DLLS')
    local prev_btn = tx_spawn_hidden(
        tx,
        'spawn_prev',
        templates.btn,
        container,
        'V2DllPagePrev_Button',
        layout.prev_btn,
        true
    )
    UiCommon.set_text_label(prev_btn, 'TEXT_V2_DLL_PAGE_PREV')
    local page_lbl = tx_spawn_hidden(
        tx,
        'spawn_page_lbl',
        templates.txt,
        container,
        'V2DllPage_Text',
        layout.page_lbl,
        false
    )
    local next_btn = tx_spawn_hidden(
        tx,
        'spawn_next',
        templates.btn,
        container,
        'V2DllPageNext_Button',
        layout.next_btn,
        true
    )
    UiCommon.set_text_label(next_btn, 'TEXT_V2_DLL_PAGE_NEXT')
    local apply_btn = tx_spawn_hidden(
        tx,
        'spawn_apply',
        templates.btn,
        container,
        'V2DllApplyRestart_Button',
        layout.apply_btn,
        true
    )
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
    local notice_bg =
        tx_spawn_hidden(tx, 'spawn_notice_bg', templates.bg, container, 'V2DllNotice_BG', notice_rect, false)
    if templates.solid_is_beall then
        UiCommon.tint_widget(notice_bg, COLOR_NOTICE_BG)
    end
    local notice_lbl = tx_spawn_hidden(
        tx,
        'spawn_notice_lbl',
        templates.txt,
        container,
        'V2DllNotice_Text',
        notice_lbl_rect,
        false
    )
    local core_reset_btn = tx_spawn_hidden(
        tx,
        'spawn_core_reset',
        templates.btn,
        container,
        'V2DllCoreReset_Button',
        reset_rect,
        true
    )
    UiCommon.set_text_label(core_reset_btn, 'TEXT_V2_DLL_CORE_RESET')

    ---@type DllModsUIState
    local state = {
        scene = scene,
        tab_parent = tab_parent,
        container = container,
        templates = templates,
        layout = layout,
        stock_widgets = {},
        stock_hidden_by_us = false,
        load_gui_scene = load_gui_scene,
        unregister_signal = resolve_signal_unregistrar(cfg),
        tab_mods_btn = tab_mods,
        tab_dlls_btn = tab_dlls,
        notice_bg = notice_bg,
        notice_lbl = notice_lbl,
        core_reset_btn = core_reset_btn,
        prev_btn = prev_btn,
        page_lbl = page_lbl,
        next_btn = next_btn,
        apply_btn = apply_btn,
        details = nil,
        rows = {},
        modal = nil,
        entries = entries,
        meta = meta,
        ui_prefs = ui_prefs,
        active_tab = 'mods',
        selected_idx = 1,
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
    tx.state = state
    bind_state_signals(tx, state)
    tx.step = 'init_mods_tab'
    switch_tab(state, 'mods', true)
    -- Reveal the two tabs LAST, only after the entire hidden build and all bindings succeeded.
    tx.step = 'show_tab_mods'
    set_control_active(tab_mods, false, true)
    tx.step = 'show_tab_dlls'
    set_control_active(tab_dlls, false, true)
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
    if get_child(scene, 'V2DllTab_Mods_Button') or get_child(scene, 'V2DllTab_Dlls_Button') then
        return false, false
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
    local container = get_child(scene, 'Mods_Group')
    local load_gui_scene = resolve_scene_loader(cfg)
    local templates = container and resolve_templates(scene) or nil
    if not container or not templates then
        record_first_error('resolve_templates', container and 'missing_templates' or 'missing_container')
        return false
    end
    if active_state then
        close_warning_modal(active_state)
        active_state.closed = true
        active_state = nil
    end
    local tx = new_tx(nil)
    local ok, state_or_err =
        pcall(build_attached_state_tx, tx, scene, container, templates, opts, load_gui_scene)
    if not ok then
        rollback_tx(tx)
        record_first_error(tx.step, state_or_err)
        return false
    end
    active_state = state_or_err
    print('[ModSettings] hooked UI_ModManager_Scene')
    return true
end

---Return the currently attached Mod Manager DLL UI state (for inspection/tests).
---@return DllModsUIState?
function M.get_active_state()
    return active_state
end

---Return the first bounded diagnostic error recorded in this session, if any.
---@return string?
function M.get_first_error()
    return first_ui_error
end

---Reset module state (used by offline tests).
function M._reset_for_test()
    if active_state then
        if active_state.modal and active_state.modal.dialog_scene then
            close_warning_modal(active_state)
        end
        active_state.closed = true
    end
    active_state = nil
    first_ui_error = nil
end

return M
