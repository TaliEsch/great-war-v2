-- Display-only campaign region next-star-back indicator (Q06).
-- Zero rule changes, zero hidden intel, zero :Destroy()/Unregister_GUI_Event_Signal() on live stock
-- scene children (P224a guard), fail-closed hidden whenever full, surrounded, stale, or uncertain.

local StarRecovery = require('V2.Mechanics.star_recovery')
local UiCommon = require('UI.V2_UiCommon')

---@class StarRecoveryUIState
---@field scene any
---@field info_ref any
---@field info_scene any
---@field stars_anchor any
---@field label any
---@field selected_region integer?
---@field last_req_round integer?
---@field closed boolean

local M = {}

local OBSTACLE_NAMES = {
    'TerritoryTitle_Text',
    'Stars_Group',
    'Stars_Tooltip_Quad',
    'CutOff_Quad',
    'Disunity_Quad',
    'Nationality_Quad',
    'InfopanelMorale_Group',
    'InfopanelSupply_Group',
    'InfopanelPotentialSupply_Group',
    'Infopanel_TerritoryTab_Button',
    'Infopanel_StructureTab_Button',
    'Infopanel_InfantryTab_Button',
    'Infopanel_HistoryTab_Button',
}

local TEMPLATE_NAMES = {
    'TerritoryHeaderMorale_Text',
    'TerritoryTitle_Text',
}

local ANCHOR_NAMES = {
    'Stars_Tooltip_Quad',
    'Stars_Group',
}

---@type StarRecoveryUIState?
local active_state = nil
---@type StarRecoverySnapshot?
local cached_snapshot = nil
local net_handler_registered = false
local region_signal_registered = false
local cached_net_api = nil

---@param obj any
---@param name string
---@return any
local function get_child(obj, name)
    if not obj then
        return nil
    end
    if type(obj.Get_Local_Component) == 'function' then
        local ok, child = pcall(obj.Get_Local_Component, obj, name)
        if ok and child ~= nil then
            return child
        end
    end
    if type(obj.Get_Component) == 'function' then
        local ok, child = pcall(obj.Get_Component, obj, name)
        if ok and child ~= nil then
            return child
        end
    end
    return nil
end

---@param obj any
---@param names string[]
---@return any
local function first_child(obj, names)
    for i = 1, #names do
        local comp = get_child(obj, names[i])
        if comp ~= nil then
            return comp
        end
    end
    return nil
end

---@param widget any
---@return boolean
local function is_widget_hidden(widget)
    if not widget then
        return true
    end
    if type(widget.Get_Hidden) ~= 'function' then
        return false
    end
    local ok, hidden = pcall(widget.Get_Hidden, widget)
    return (not ok) or (hidden == true)
end

---@return table?
local function resolve_game_api()
    if type(PGGame) == 'table' then
        return PGGame
    end
    if type(cached_net_api) == 'table' then
        return cached_net_api
    end
    return nil
end

---@return integer?
local function live_campaign_round()
    local api = resolve_game_api()
    if not (api and type(api.Get_Campaign_Game_Round) == 'function') then
        return nil
    end
    local ok, round = pcall(api.Get_Campaign_Game_Round)
    if ok and type(round) == 'number' and round >= 1 and round == math.floor(round) then
        return round
    end
    return nil
end

---@param key string
---@param fallback string
---@return string
local function localize_month(key, fallback)
    local api = resolve_game_api()
    if api and type(api.Localize) == 'function' then
        local ok, localized = pcall(api.Localize, key)
        if ok and type(localized) == 'string' and #localized > 0 and localized ~= key then
            return localized
        end
    end
    return fallback
end

---@param state StarRecoveryUIState
local function hide_label(state)
    if state and state.label and type(state.label.Set_Hidden) == 'function' then
        pcall(state.label.Set_Hidden, state.label, true)
    end
end

---@param state StarRecoveryUIState
---@param cur_round integer
local function maybe_request_sync(state, cur_round)
    if state.last_req_round == cur_round then
        return
    end
    local api = resolve_game_api()
    if api and type(api.Server_Send_Network_Message) == 'function' then
        state.last_req_round = cur_round
        pcall(api.Server_Send_Network_Message, StarRecovery.MSG_REQ, '')
    end
end

---@param state StarRecoveryUIState
---@return StarRecoverySnapshot?
local function resolve_fresh_snapshot(state)
    local cur_round = live_campaign_round()
    if not cur_round then
        return nil
    end
    local snap = cached_snapshot
    if snap and not snap.cleared and snap.round == cur_round then
        return snap
    end
    if not (snap and snap.cleared and snap.round == cur_round) then
        maybe_request_sync(state, cur_round)
    end
    return nil
end

---@param state StarRecoveryUIState
---@param info StarRecoveryDisplay
local function apply_display_text(state, info)
    if
        not (
            info.show
            and info.text_id
            and info.month
            and info.year
            and state.label
            and type(state.label.Set_Formatted_Text) == 'function'
        )
    then
        hide_label(state)
        return
    end
    local month_str = localize_month(info.month_key or '', StarRecovery.FALLBACK_MONTHS[info.month] or '')
    local ok_set = pcall(function()
        state.label:Set_Formatted_Text(info.text_id, month_str, tostring(info.year))
        state.label:Set_Hidden(false)
    end)
    if not ok_set then
        hide_label(state)
    end
end

---@param state StarRecoveryUIState?
local function refresh_display(state)
    if not state or not UiCommon.is_scene_alive(state) then
        return
    end
    -- Respect stock panel & star-strip visibility strictly (show zero hidden intel).
    if
        state.selected_region == nil
        or is_widget_hidden(state.info_ref)
        or is_widget_hidden(state.info_scene)
        or is_widget_hidden(state.stars_anchor)
    then
        hide_label(state)
        return
    end
    local snap = resolve_fresh_snapshot(state)
    if not snap then
        hide_label(state)
        return
    end
    local info = StarRecovery.compute_next_star(snap.regions[state.selected_region], snap.year, snap.month)
    apply_display_text(state, info)
end

---@param msg any
---@param param any
local function on_network_message(msg, param)
    if msg ~= StarRecovery.MSG_SYNC and msg ~= StarRecovery.MSG_CLEAR then
        return
    end
    local decoded = StarRecovery.decode_snapshot(param)
    if not decoded then
        cached_snapshot = nil
        if active_state then
            hide_label(active_state)
        end
        return
    end
    cached_snapshot = decoded
    if active_state then
        refresh_display(active_state)
    end
end

---@param data any
local function on_region_selected(data)
    local state = active_state
    if not state or not UiCommon.is_scene_alive(state) then
        return
    end
    local obj = type(data) == 'table' and data.Object or nil
    if obj == nil then
        state.selected_region = nil
        hide_label(state)
        return
    end
    local api = resolve_game_api()
    if not (api and type(api.Get_Object_Type_Name) == 'function') then
        state.selected_region = nil
        hide_label(state)
        return
    end
    local ok_t, type_name = pcall(api.Get_Object_Type_Name, obj)
    local rid = ok_t and StarRecovery.parse_region_type_id(type_name) or nil
    state.selected_region = rid
    refresh_display(state)
end

---@param lazy_api table?
function M.init_client(lazy_api)
    if type(lazy_api) == 'table' then
        cached_net_api = lazy_api
    end
    if net_handler_registered then
        return
    end
    local api = resolve_game_api()
    if api and type(api.Register_Network_Message_Handler) == 'function' then
        local ok = pcall(api.Register_Network_Message_Handler, on_network_message)
        if ok then
            net_handler_registered = true
        end
    end
end

---@param info_scene any
---@return table[]
local function collect_obstacle_rects(info_scene)
    local obstacles = {}
    for i = 1, #OBSTACLE_NAMES do
        local comp = get_child(info_scene, OBSTACLE_NAMES[i])
        if comp then
            local wb = UiCommon.get_world_rect(comp)
            if wb then
                obstacles[#obstacles + 1] = wb
            end
        end
    end
    return obstacles
end

---@param node any
local function inert_hide_widget(node)
    if not node then
        return
    end
    if type(node.Set_Hidden) == 'function' then
        pcall(node.Set_Hidden, node, true)
    end
    if type(node.Enable_Mouse_Collision) == 'function' then
        pcall(node.Enable_Mouse_Collision, node, false)
    end
    if type(node.Set_Is_Event_Source) == 'function' then
        pcall(node.Set_Is_Event_Source, node, false)
    end
    if type(node.Set_Is_Automated) == 'function' then
        pcall(node.Set_Is_Automated, node, false)
    end
end

---@param info_scene any
---@return any?, any?
local function spawn_hidden_label(info_scene)
    local tpl = first_child(info_scene, TEMPLATE_NAMES)
    local stars_anchor = first_child(info_scene, ANCHOR_NAMES)
    if not (tpl and stars_anchor) then
        return nil, nil
    end
    local info_wb = UiCommon.get_world_rect(info_scene)
    local stars_wb = UiCommon.get_world_rect(stars_anchor)
    local chosen_wb = StarRecovery.choose_label_rect(info_wb, stars_wb, collect_obstacle_rects(info_scene))
    local local_r = chosen_wb and UiCommon.to_parent_local(chosen_wb, info_wb) or nil
    if not local_r then
        return nil, nil
    end
    local ok_spawn, label = pcall(function()
        local node = UiCommon.clone_leaf(tpl, info_scene, 'V2StarRecovery_Text', local_r)
        if not node then
            error('clone_failed')
        end
        inert_hide_widget(node)
        return node
    end)
    if not ok_spawn or not label then
        return nil, nil
    end
    return label, stars_anchor
end

---@return boolean
local function ensure_region_signal_bound()
    if region_signal_registered then
        return true
    end
    local api = resolve_game_api()
    local ok_sig = api
        and type(api.Register_Global_Signal) == 'function'
        and pcall(api.Register_Global_Signal, 'StrategicRegionSelected', on_region_selected)
    if ok_sig then
        region_signal_registered = true
        return true
    end
    return false
end

---@param info_ref any
---@return any
local function unwrap_info_scene(info_ref)
    if not info_ref then
        return nil
    end
    if type(info_ref.Get_Scene_Link) == 'function' then
        local ok, linked = pcall(info_ref.Get_Scene_Link, info_ref)
        if ok and linked ~= nil then
            return linked
        end
        return nil
    end
    return info_ref
end

---@param state StarRecoveryUIState
local function bind_unhidden_signals(state)
    local function on_unhidden()
        if active_state == state and UiCommon.is_scene_alive(state) then
            refresh_display(state)
        end
    end
    UiCommon.bind_signal('Component_Unhidden', state.info_ref, on_unhidden)
    if state.info_scene ~= state.info_ref then
        UiCommon.bind_signal('Component_Unhidden', state.info_scene, on_unhidden)
    end
    UiCommon.bind_signal('Component_Unhidden', state.stars_anchor, on_unhidden)
end

---@param scene any
---@param opts? { lazy?: table }
---@return boolean
function M.attach(scene, opts)
    if not scene then
        return false
    end
    M.init_client(type(opts) == 'table' and opts.lazy or nil)
    local info_ref = get_child(scene, 'RegionInfopanel_Scene')
    local info_scene = unwrap_info_scene(info_ref)
    if not info_scene then
        return false
    end
    -- Refuse duplicate clone on repeat attach to the same live scene.
    if get_child(info_scene, 'V2StarRecovery_Text') ~= nil then
        if active_state and active_state.scene == scene and UiCommon.is_scene_alive(active_state) then
            refresh_display(active_state)
            return true
        end
        return false
    end
    local label, stars_anchor = spawn_hidden_label(info_scene)
    if not label then
        return false
    end
    if not ensure_region_signal_bound() then
        inert_hide_widget(label)
        return false
    end
    -- Invalidate any prior session/campaign snapshot before binding the new Strategic_UI scene.
    cached_snapshot = nil
    active_state = {
        scene = scene,
        info_ref = info_ref,
        info_scene = info_scene,
        stars_anchor = stars_anchor,
        label = label,
        selected_region = nil,
        last_req_round = nil,
        closed = false,
    }
    bind_unhidden_signals(active_state)
    local cur_round = live_campaign_round()
    if cur_round then
        maybe_request_sync(active_state, cur_round)
    end
    return true
end

---@return StarRecoveryUIState?
function M.get_active_state()
    return active_state
end

---@return StarRecoverySnapshot?
function M.get_cached_snapshot()
    return cached_snapshot
end

function M._reset_for_test()
    active_state = nil
    cached_snapshot = nil
    net_handler_registered = false
    region_signal_registered = false
    cached_net_api = nil
end

return M
