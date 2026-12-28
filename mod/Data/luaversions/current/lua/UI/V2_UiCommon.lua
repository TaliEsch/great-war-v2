-- Shared Petroglyph GUI widget, signal, tooltip, and bounds helpers for V2 Mod Settings UIs.
-- Zero gameplay logic; reused by V2_ModSettingsUI.lua and V2_DllModsUI.lua.

local M = {}

---@param state table?
---@return boolean
function M.is_scene_alive(state)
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

---@param sfx_name string
---@param net_api table?
function M.play_sfx(sfx_name, net_api)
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

---@param event_name string
---@param widget any
---@param handler function
---@return any
function M.bind_signal(event_name, widget, handler)
    if widget and type(Register_GUI_Event_Signal) == 'function' then
        return Register_GUI_Event_Signal(event_name, widget, handler)
    end
    return nil
end

---Bind stock Petroglyph checkbox signals (Button_Set_Checked/Unchecked + idempotent Button_Clicked).
---@param ctrl any
---@param callback fun(forced: boolean?)
function M.bind_checkbox_signals(ctrl, callback)
    if not ctrl then
        return
    end
    M.bind_signal('Button_Set_Checked', ctrl, function()
        callback(true)
    end)
    M.bind_signal('Button_Set_Unchecked', ctrl, function()
        callback(false)
    end)
    M.bind_signal('Button_Clicked', ctrl, function()
        callback(nil)
    end)
end

---@param widget any
---@param label string
function M.set_text_label(widget, label)
    if not widget or type(label) ~= 'string' then
        return
    end
    if string.sub(label, 1, 5) == 'TEXT_' then
        if type(widget.Set_Text) == 'function' then
            widget:Set_Text(label)
        end
    elseif type(widget.Set_Formatted_Text) == 'function' then
        widget:Set_Formatted_Text('TEXT_V2_MODS_RAW', label)
    elseif type(widget.Set_Text) == 'function' then
        widget:Set_Text(label)
    end
end

---@param widget any
---@param tip string?
function M.set_tooltip(widget, tip)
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

-- Sync checkbox visuals without firing Button_Clicked (Set_Check_State has no fire_event=false flag).
---@param ctrl any
---@param checked boolean
function M.sync_checkbox(ctrl, checked)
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

---@param ctrl any
---@param forced boolean?
---@param current boolean
---@return boolean
function M.resolve_checkbox_next(ctrl, forced, current)
    if forced ~= nil then
        return forced == true
    end
    if ctrl and type(ctrl.Get_Check_State) == 'function' then
        return ctrl:Get_Check_State() == 1
    end
    return not current
end

---@param widget any
---@return table?
function M.get_world_rect(widget)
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
function M.to_parent_local(wb, parent_wb)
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

---@param widget any
---@param color number[]
function M.tint_widget(widget, color)
    if widget and type(widget.Set_Tint) == 'function' then
        widget:Set_Tint(color[1], color[2], color[3], color[4])
    end
end

---@param tpl any
---@param parent any
---@param name string
---@param rect table?
---@return any
function M.clone_leaf(tpl, parent, name, rect)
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
    M.set_tooltip(obj, nil)
    if type(obj.Enable_Mouse_Collision) == 'function' then
        obj:Enable_Mouse_Collision(false)
    end
    if rect and type(obj.Set_Bounds) == 'function' then
        obj:Set_Bounds(rect.x, rect.y, rect.width, rect.height)
    end
    return obj
end

---@param tpl any
---@param parent any
---@param name string
---@param rect table
---@param interactive boolean
---@return any
function M.spawn_widget(tpl, parent, name, rect, interactive)
    local node = M.clone_leaf(tpl, parent, name, rect)
    if not node then
        return nil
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

return M
