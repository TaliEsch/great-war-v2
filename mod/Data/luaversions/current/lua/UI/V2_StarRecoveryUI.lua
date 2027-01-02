-- One campaign label for the next-star date and the distinct field on this approach.
-- Zero rule changes, zero hidden intel, zero :Destroy()/Unregister_GUI_Event_Signal() on live stock
-- scene children (P224a guard). Never infer a field from the absence of a forecast.

local StarRecovery = require('V2.Mechanics.star_recovery')
local UiCommon = require('UI.V2_UiCommon')
local Depth = require('V2.Mechanics.depth')
local Atlas = require('V2.Mechanics.depthData')

---@class StarRecoveryUIState
---@field scene any
---@field info_ref any
---@field info_scene any
---@field stars_anchor any
---@field stars_signal_bound boolean
---@field badge_signals_bound table<string, boolean>
---@field label any
---@field last_rect table?
---@field selected_region integer?
---@field field_request string?
---@field field_round integer?
---@field field_depth integer?
---@field last_req_round integer?
---@field attach_req_round integer?
---@field select_retry_round integer?
---@field trace_count integer
---@field trace_seen table<string, boolean>
---@field closed boolean

local M = {}

local MAX_TRACES = 24
local RECT_EPS = 0.0005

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

local DYNAMIC_BADGE_NAMES = {
    'CutOff_Quad',
    'Disunity_Quad',
}

---@type StarRecoveryUIState?
local active_state = nil
local field_serial = 0
---@type StarRecoverySnapshot?
local cached_snapshot = nil
local net_handler_registered = false
local region_signal_registered = false
local cached_net_api = nil

-- The setup script owns the optional diagnostic sink. Never require a UI console.
---@type (fun(line: string))?
local trace_sink = nil
local attach_failures = {}

---@param line string
local function emit_trace(line)
    if trace_sink then
        pcall(trace_sink, line)
    end
end

---@param state StarRecoveryUIState?
---@param code string
---@param detail string?
local function trace_reason(state, code, detail)
    local prefix = '[V2_StarRecoveryUI] ' .. code
    local line = detail and (prefix .. ' ' .. detail) or prefix
    if not state then
        if not attach_failures[line] then
            attach_failures[line] = true
            emit_trace(line)
        end
        return
    end
    if state.trace_count >= MAX_TRACES or state.trace_seen[line] then
        return
    end
    state.trace_count = state.trace_count + 1
    state.trace_seen[line] = true
    emit_trace(line)
end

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

---@param r any
---@return table?
local function valid_live_rect(r)
    return StarRecovery.valid_rect(r) and r or nil
end

-- A zero world rectangle means layout is pending. Do not substitute parent-local bounds here.
---@param widget any
---@return table?
local function get_live_world_rect(widget)
    if not widget then
        return nil
    end
    if type(widget.Get_World_Bounds) == 'function' then
        local ok, wb = pcall(widget.Get_World_Bounds, widget)
        return ok and valid_live_rect(wb) or nil
    end
    if type(widget.Get_Bounds) == 'function' then
        local ok, b = pcall(widget.Get_Bounds, widget)
        return ok and valid_live_rect(b) or nil
    end
    return nil
end

---@param a table?
---@param b table?
---@return boolean
local function rects_close(a, b)
    if not (a and b) then
        return false
    end
    return a.compact == b.compact
        and math.abs(a.screen_width - b.screen_width) <= RECT_EPS
        and math.abs(a.x - b.x) <= RECT_EPS
        and math.abs(a.y - b.y) <= RECT_EPS
        and math.abs(a.width - b.width) <= RECT_EPS
        and math.abs(a.height - b.height) <= RECT_EPS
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

---@param state StarRecoveryUIState?
local function hide_label(state)
    if state and state.label and type(state.label.Set_Hidden) == 'function' then
        pcall(state.label.Set_Hidden, state.label, true)
    end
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

---@param state StarRecoveryUIState
---@param cur_round integer
---@param source string
local function send_sync_request(state, cur_round, source)
    local api = resolve_game_api()
    if not (api and type(api.Server_Send_Network_Message) == 'function') then
        trace_reason(state, 'sync_defer', 'no_send_api')
        return
    end
    local ok_send, res = pcall(api.Server_Send_Network_Message, StarRecovery.MSG_REQ, '')
    if not ok_send or res == false then
        trace_reason(state, 'sync_defer', 'send_failed round=' .. tostring(cur_round))
        return
    end
    state.last_req_round = cur_round
    if source == 'attach' then
        state.attach_req_round = cur_round
    elseif source == 'select_retry' then
        state.select_retry_round = cur_round
    end
    trace_reason(state, 'sync_req', 'round=' .. tostring(cur_round) .. ' src=' .. source)
end

---@param state StarRecoveryUIState
---@param cur_round integer
---@param source string
local function maybe_request_sync(state, cur_round, source)
    if state.last_req_round ~= cur_round then
        send_sync_request(state, cur_round, source)
        return
    end
    if source == 'select' and state.attach_req_round == cur_round and state.select_retry_round ~= cur_round then
        send_sync_request(state, cur_round, 'select_retry')
    end
end

---@param state StarRecoveryUIState
---@param source string
---@return StarRecoverySnapshot?
local function resolve_fresh_snapshot(state, source)
    local cur_round = live_campaign_round()
    if not cur_round then
        trace_reason(state, 'sync_defer', 'no_round')
        return nil
    end
    local snap = cached_snapshot
    if snap and not snap.cleared and snap.round == cur_round then
        return snap
    end
    if snap and snap.cleared and snap.round == cur_round then
        trace_reason(state, 'hide', 'dirty_cleared round=' .. tostring(cur_round))
        return nil
    end
    -- A local relay can reply before the request returns. Don't hide that
    -- reply with the stale snapshot captured before the request.
    if source ~= 'network' then
        maybe_request_sync(state, cur_round, source)
        snap = cached_snapshot
        if snap and not snap.cleared and snap.round == cur_round then
            return snap
        end
    end
    if snap then
        trace_reason(
            state,
            'hide',
            'stale_snapshot snap_round=' .. tostring(snap.round) .. ' cur_round=' .. tostring(cur_round)
        )
    else
        trace_reason(state, 'hide', 'no_snapshot round=' .. tostring(cur_round))
    end
    return nil
end

---@param info_scene any
---@return table[]
local function collect_obstacle_rects(info_scene)
    local obstacles = {}
    for i = 1, #OBSTACLE_NAMES do
        local comp = get_child(info_scene, OBSTACLE_NAMES[i])
        if comp then
            local wb = get_live_world_rect(comp)
            if wb then
                obstacles[#obstacles + 1] = wb
            end
        end
    end
    return obstacles
end

---@param info_scene any
---@param info_wb table
---@param stars_wb table
---@return table?
local function pick_live_local_rect(info_scene, info_wb, stars_wb)
    local chosen = StarRecovery.choose_label_rect(info_wb, stars_wb, collect_obstacle_rects(info_scene))
    if not chosen then
        return nil
    end
    local rect = UiCommon.to_parent_local(chosen, info_wb)
    if rect then
        rect.compact = chosen.compact
        rect.screen_width = chosen.width
    end
    return rect
end

---@param state StarRecoveryUIState
---@return boolean
local function find_or_clone_label(state)
    if state.label then
        return true
    end
    local existing = get_child(state.info_scene, 'V2StarRecovery_Text')
    if existing ~= nil then
        inert_hide_widget(existing)
        state.label = existing
        return true
    end
    local tpl = first_child(state.info_scene, TEMPLATE_NAMES)
    if not tpl then
        trace_reason(state, 'layout_fail', 'no_template')
        return false
    end
    local ok_spawn, label = pcall(function()
        local node = UiCommon.clone_leaf(tpl, state.info_scene, 'V2StarRecovery_Text', nil)
        if not node then
            error('clone_failed')
        end
        inert_hide_widget(node)
        return node
    end)
    if not ok_spawn or not label then
        trace_reason(state, 'layout_fail', 'clone_failed')
        return false
    end
    state.label = label
    trace_reason(state, 'label', 'cloned')
    return true
end

---@param state StarRecoveryUIState
---@return boolean
local function ensure_label_ready(state)
    local info_wb = get_live_world_rect(state.info_scene)
    local stars_wb = get_live_world_rect(state.stars_anchor)
    if not (info_wb and stars_wb) then
        trace_reason(state, 'layout_defer', 'zero_bounds')
        return false
    end
    local local_r = pick_live_local_rect(state.info_scene, info_wb, stars_wb)
    if not local_r then
        trace_reason(state, 'layout_fail', 'no_fit')
        return false
    end
    if not find_or_clone_label(state) then
        return false
    end
    if rects_close(state.last_rect, local_r) then
        return true
    end
    -- If a badge displaces the label, a failed move must not reveal text in the old slot.
    state.last_rect = nil
    local ok, result = pcall(function()
        return state.label:Set_Bounds(local_r.x, local_r.y, local_r.width, local_r.height)
    end)
    if not ok or result == false then
        trace_reason(state, 'layout_defer', 'bounds_rejected')
        return false
    end
    state.last_rect = local_r
    trace_reason(state, 'layout_ok', 'placed')
    return true
end

-- All compact captions use one of these two orders. Require the complete
-- tentative date, not just two tokens left from a previous selection.
local function matches_date(text, month, year)
    return text == month .. ' ' .. year .. '?' or text == year .. '年' .. month .. '？'
end

local function utf8_len(text)
    local count = 0
    for i = 1, #text do
        local b = text:byte(i)
        if b < 128 or b >= 192 then
            count = count + 1
        end
    end
    return count
end

-- Bound the reference pixel cap to match the actual short localized date:
-- in P266a a 9-unit Western date ('Jun 1916?') spans ~50px at 1280 (allow 58);
-- an 11-12-unit CJK date ('1916年12月？') needs ~78px so width/ref never
-- underestimates combined width. Reject unexpectedly long month strings.
local function reference_cap(text, month, year)
    if type(text) ~= 'string' or type(month) ~= 'string' or #month == 0 or month:find('[%c%s]') then
        return nil
    end
    if text == month .. ' ' .. year .. '?' and utf8_len(month) <= 3 then
        return 58
    end
    if
        text == year .. '年' .. month .. '？' and (month:match('^[1-9]月$') or month:match('^1[0-2]月$'))
    then
        return 78
    end
    return nil
end

-- Match the campaign reply to this reading before combining their text.
-- Do not compare the native text advance directly to a world rectangle:
-- the GUI contract does not specify the units. Compare both advances on
-- this same clone using the format-specific pixel cap, without inventing a date.
local function reference_width(label, month, year)
    if
        type(label.Set_Word_Wrap) ~= 'function'
        or type(label.Get_Text) ~= 'function'
        or type(label.Get_Text_Width) ~= 'function'
    then
        return nil
    end
    if type(month) ~= 'string' or #month == 0 or label:Set_Word_Wrap(false) == false then
        return nil
    end
    if label:Set_Formatted_Text(StarRecovery.TEXT_COMPACT, month, year) == false then
        return nil
    end
    local cap = reference_cap(label:Get_Text(), month, year)
    if not cap then
        return nil
    end
    local width = label:Get_Text_Width()
    if type(width) == 'number' and width > 0 and width < math.huge then
        return width, cap
    end
    return nil
end

local function forecast_site(state, row)
    local depth = state.field_depth
    if not depth or state.field_round ~= live_campaign_round() then
        return nil, 'unconfirmed'
    end
    if depth ~= row.max_stars - row.cur_stars + 1 then
        return nil, 'strength'
    end
    local name = Depth.preview(Atlas, row.region_id, depth, row.max_stars)
    if name then
        return name, 'candidate'
    end
    return nil, 'atlas'
end

-- Get_Text can cross a narrow boundary. Translate only the expected atlas
-- bytes, never the reply. A mixed prefix, lost accent or stale date still fails.
local function western(text)
    return (
        text:gsub('[\194\195][\128-\191]', function(pair)
            local high, low = string.byte(pair, 1, 2)
            return string.char((high - 194) * 64 + low)
        end)
    )
end

local function matches_field(text, name, month, year)
    if type(text) ~= 'string' then
        return false
    end
    local prefix = name .. ' · '
    if text:sub(1, #prefix) ~= prefix then
        prefix = western(prefix)
    end
    return text:sub(1, #prefix) == prefix and matches_date(text:sub(#prefix + 1), month, year)
end

local function format_field(state, name, month, year)
    local label = state.label
    if name:find('[^ -~]') then
        -- The text table owns the accents. Only the date crosses the narrow
        -- argument boundary; never reveal an unresolved ID or the old site.
        local key = string.format('TEXT_V2_STAR_FIELD_%d_%d', state.selected_region, state.field_depth)
        if label:Set_Formatted_Text(key, month, year) == false then
            return 'formatter'
        end
    elseif label:Set_Formatted_Text(StarRecovery.TEXT_FIELD, month, year, name) == false then
        return 'formatter'
    end
    if type(label.Get_Text) == 'function' and not matches_field(label:Get_Text(), name, month, year) then
        return 'readback'
    end
    return 'combined'
end

local function combined_text(state, month, year, name)
    local label, room = state.label, state.last_rect.screen_width * 1280
    local ref, ref_px
    -- Require an actual measurement and readback for translated place names.
    if name:find('[^ -~]') or (#name + 15) * 8 > room then
        ref, ref_px = reference_width(label, month, year)
        if not ref then
            return 'unmeasured'
        end
    end
    local result = format_field(state, name, month, year)
    if result ~= 'combined' then
        return result
    end
    if ref and ref_px then
        local width = label:Get_Text_Width()
        if not (type(width) == 'number' and width > ref and width / ref * ref_px + 2 <= room) then
            return 'width'
        end
    end
    return 'combined'
end

local function date_only(label, key, month, year)
    if label:Set_Formatted_Text(key, month, year) == false then
        return false
    end
    if type(label.Get_Text) ~= 'function' then
        return true
    end
    -- A silent second rejection could otherwise reveal the previous destination.
    local text = label:Get_Text()
    if key == StarRecovery.TEXT_COMPACT then
        return matches_date(text, month, year)
    end
    if type(text) ~= 'string' or text:find(' · ', 1, true) or text:find(' \183 ', 1, true) then
        return false
    end
    return text:find(month, 1, true) ~= nil and text:find(year, 1, true) ~= nil
end

local function show_forecast(state, info, row)
    local month = localize_month(info.month_key or '', StarRecovery.FALLBACK_MONTHS[info.month] or '')
    local year = tostring(info.year)
    local name, reason = forecast_site(state, row)
    if name then
        if state.label:Set_Hidden(true) == false then
            return false, 'hide'
        end
        local ok, result = pcall(combined_text, state, month, year, name)
        reason = ok and result or 'formatter'
    end
    if reason ~= 'combined' then
        local key = state.last_rect.compact and StarRecovery.TEXT_COMPACT or info.text_id
        if not date_only(state.label, key, month, year) then
            return false, 'date'
        end
    end
    return state.label:Set_Hidden(false) ~= false, reason
end

---@param state StarRecoveryUIState
---@param info StarRecoveryDisplay
---@param snap StarRecoverySnapshot
---@param row StarRecoveryRegion
local function apply_display_text(state, info, snap, row)
    local month = info.month
    if not (state.label and info.text_id and month and info.year) then
        hide_label(state)
        return
    end
    if type(state.label.Set_Formatted_Text) ~= 'function' then
        hide_label(state)
        trace_reason(state, 'hide', 'missing_set_formatted_text')
        return
    end
    local ok, shown, reason = pcall(show_forecast, state, info, row)
    if not ok or not shown then
        hide_label(state)
        trace_reason(state, 'hide', 'set_formatted_text_error')
        return
    end
    -- Keep the selected source and result together in the existing bounded trace.
    -- No unselected rows, unsuccessful displays or guesses from the campaign calendar.
    trace_reason(
        state,
        'show',
        string.format(
            'round=%d region=%d date=%d/%d from=%d/%d stars=%d/%d attacked=%s surrounded=%s field=%s',
            snap.round,
            row.region_id,
            month,
            info.year,
            snap.month,
            snap.year,
            row.cur_stars,
            row.max_stars,
            tostring(row.attacked),
            tostring(row.surrounded),
            reason
        )
    )
end

-- The panel can open before the first heat map. Only the campaign reader
-- knows the current approach. One response belongs to one selection, even
-- when the player returns to the same region in the same month.
local function clear_field(state)
    state.field_request, state.field_round, state.field_depth = nil, nil, nil
end

local function request_field(state, region)
    if not (Atlas.fixedBanks and Atlas.newBorders and Atlas.routes[region]) then
        return
    end
    local api, round = resolve_game_api(), live_campaign_round()
    if not (round and api and type(api.Server_Send_Network_Message) == 'function') then
        return
    end
    field_serial = field_serial + 1
    state.field_round = round
    state.field_request = string.format('%d:%d:%d', round, region, field_serial)
    local ok, result = pcall(api.Server_Send_Network_Message, 'V2_FIELD_REQUEST', state.field_request)
    if not ok or result == false then
        clear_field(state)
    end
end

local function show_field(state)
    local region, depth = state.selected_region, state.field_depth
    if not (region and depth and state.field_round == live_campaign_round()) then
        return false
    end
    local route = Atlas.routes[region]
    local name = route and Depth.preview(Atlas, region, depth, route.maximum)
    if not name or not ensure_label_ready(state) then
        return false
    end
    -- Count visible characters, not continuation bytes in accented place names.
    local _, length = name:gsub('[^\128-\191]', '')
    if length > (state.last_rect.compact and 12 or 20) then
        return false
    end
    local ok, shown = pcall(function()
        if length ~= #name then
            local key = string.format('TEXT_V2_SITE_%d_%d', region, depth)
            if state.label:Set_Text(key) == false then
                return false
            end
        elseif state.label:Set_Formatted_Text('TEXT_V2_MODS_RAW', name) == false then
            return false
        end
        if type(state.label.Get_Text) == 'function' then
            local text = state.label:Get_Text()
            if text ~= name and text ~= western(name) then
                return false
            end
        end
        return state.label:Set_Hidden(false) ~= false
    end)
    if ok and shown then
        trace_reason(state, 'field', 'region=' .. region .. ' site=' .. name)
        return true
    end
    return false
end

---@type fun(state: StarRecoveryUIState?, source?: string)
local refresh_display

---@param state StarRecoveryUIState
local function bind_stars_anchor_signal(state)
    if state.stars_signal_bound or not state.stars_anchor then
        return
    end
    state.stars_signal_bound = true
    UiCommon.bind_signal('Component_Unhidden', state.stars_anchor, function()
        if active_state == state and UiCommon.is_scene_alive(state) then
            refresh_display(state, 'unhidden')
        end
    end)
end

---@param state StarRecoveryUIState
local function bind_dynamic_badge_signals(state)
    for i = 1, #DYNAMIC_BADGE_NAMES do
        local name = DYNAMIC_BADGE_NAMES[i]
        if not state.badge_signals_bound[name] then
            local badge = get_child(state.info_scene, name)
            if badge then
                state.badge_signals_bound[name] = true
                UiCommon.bind_signal('Component_Unhidden', badge, function()
                    if active_state == state and UiCommon.is_scene_alive(state) then
                        refresh_display(state, 'badge_unhidden')
                    end
                end)
            end
        end
    end
end

---@param state StarRecoveryUIState
---@return boolean
local function resolve_visible_anchor(state)
    if not state.stars_anchor then
        state.stars_anchor = first_child(state.info_scene, ANCHOR_NAMES)
        bind_stars_anchor_signal(state)
    end
    if not state.stars_anchor then
        trace_reason(state, 'layout_defer', 'no_anchor')
        return false
    end
    if is_widget_hidden(state.stars_anchor) then
        trace_reason(state, 'hide', 'stars_hidden')
        return false
    end
    return true
end

---@param api {Get_Instance_Name?: (fun(): string?)}?
---@return string?
local function instance_name(api)
    if api and type(api.Get_Instance_Name) == 'function' then
        local ok, name = pcall(api.Get_Instance_Name)
        if ok and type(name) == 'string' and name ~= '' then
            return name
        end
    end
    return nil
end

---@param state StarRecoveryUIState
---@param snap StarRecoverySnapshot
---@param row StarRecoveryRegion
local function show_recovery(state, snap, row)
    local instance
    if snap.round == 18 and snap.year == 1916 and snap.month == 5 then
        instance = instance_name(PGGame)
        if not instance and PGGame ~= cached_net_api then
            instance = instance_name(cached_net_api)
        end
    end
    local info = StarRecovery.compute_next_star(row, snap.year, snap.month, snap.round, instance)
    -- Cut off or uncertain at the opening: keep the place only if both readings agree.
    if not info.show then
        if forecast_site(state, row) and show_field(state) then
            return
        end
        hide_label(state)
        trace_reason(
            state,
            'hide',
            string.format(
                'no_forecast round=%d region=%d reason=%s',
                snap.round,
                row.region_id,
                info.reason or 'invalid'
            )
        )
        return
    end
    if not ensure_label_ready(state) then
        hide_label(state)
        return
    end
    apply_display_text(state, info, snap, row)
end

---@param state StarRecoveryUIState?
---@param source string?
refresh_display = function(state, source)
    if not state or not UiCommon.is_scene_alive(state) then
        return
    end
    if state.selected_region == nil then
        hide_label(state)
        return
    end
    local snap = resolve_fresh_snapshot(state, source or 'refresh')
    -- Respect stock panel & star-strip visibility strictly (show zero hidden intel).
    if is_widget_hidden(state.info_ref) or is_widget_hidden(state.info_scene) then
        hide_label(state)
        trace_reason(state, 'hide', 'panel_hidden')
        return
    end
    if not resolve_visible_anchor(state) then
        hide_label(state)
        return
    end
    bind_dynamic_badge_signals(state)
    if not snap or not snap.regions[state.selected_region] then
        if not show_field(state) then
            hide_label(state)
        end
        return
    end
    show_recovery(state, snap, snap.regions[state.selected_region])
end

---@param regions table<integer, StarRecoveryRegion>
---@return integer
local function count_regions(regions)
    local n = 0
    for _ in pairs(regions) do
        n = n + 1
    end
    return n
end

---@param msg any
---@param param any
local function on_network_message(msg, param)
    if msg == 'V2_FIELD_REPLY' then
        local state = active_state
        if state and state.field_request and type(param) == 'string' and #param <= 26 then
            local request, depth = param:match('^([%d:]+):([1-5])$')
            if request == state.field_request and state.field_round == live_campaign_round() then
                state.field_request = nil
                state.field_depth = string.byte(depth) - string.byte('0')
                refresh_display(state, 'network')
            end
        end
        return
    end
    if msg ~= StarRecovery.MSG_SYNC and msg ~= StarRecovery.MSG_CLEAR then
        return
    end
    local decoded = StarRecovery.decode_snapshot(param)
    if not decoded or decoded.cleared ~= (msg == StarRecovery.MSG_CLEAR) then
        cached_snapshot = nil
        if active_state then
            clear_field(active_state)
            hide_label(active_state)
            trace_reason(active_state, 'snapshot_drop', 'decode_fail')
        end
        return
    end
    cached_snapshot = decoded
    if active_state then
        if decoded.cleared then
            clear_field(active_state)
            trace_reason(active_state, 'snapshot_rx', 'round=' .. tostring(decoded.round) .. ' clear=true')
        else
            trace_reason(
                active_state,
                'snapshot_rx',
                'round=' .. tostring(decoded.round) .. ' rows=' .. tostring(count_regions(decoded.regions))
            )
        end
        refresh_display(active_state, 'network')
    end
end

---@param data any
local function on_region_selected(data)
    local state = active_state
    if not state or not UiCommon.is_scene_alive(state) then
        return
    end
    clear_field(state)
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
    refresh_display(state, 'select')
    if rid then
        request_field(state, rid)
    end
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

---@return boolean
local function ensure_region_signal_bound()
    if region_signal_registered then
        return true
    end
    local api = resolve_game_api()
    if not api or type(api.Register_Global_Signal) ~= 'function' then
        return false
    end
    -- GameSignals returns a registration reference (also when queued) or nil on refusal.
    -- Don't latch an early failed bind and lose every selection after the next attach.
    local ok, ref = pcall(api.Register_Global_Signal, 'StrategicRegionSelected', on_region_selected)
    region_signal_registered = ok and not not ref
    return region_signal_registered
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
            refresh_display(state, 'unhidden')
        end
    end
    UiCommon.bind_signal('Component_Unhidden', state.info_ref, on_unhidden)
    if state.info_scene ~= state.info_ref then
        UiCommon.bind_signal('Component_Unhidden', state.info_scene, on_unhidden)
    end
    bind_stars_anchor_signal(state)
    bind_dynamic_badge_signals(state)
end

---@param scene any
---@param opts? { lazy?: table, trace?: fun(line: string) }
---@return boolean
function M.attach(scene, opts)
    trace_sink = type(opts) == 'table' and type(opts.trace) == 'function' and opts.trace or nil
    if not scene then
        trace_reason(nil, 'attach_fail', 'no_scene')
        return false
    end
    M.init_client(type(opts) == 'table' and opts.lazy or nil)
    local info_ref = get_child(scene, 'RegionInfopanel_Scene')
    if not info_ref then
        trace_reason(nil, 'attach_fail', 'no_info_ref')
        return false
    end
    local info_scene = unwrap_info_scene(info_ref)
    if not info_scene then
        trace_reason(nil, 'attach_fail', 'no_info_scene')
        return false
    end
    -- Repeat attach to the same live scene is idempotent (no duplicate clone).
    if active_state and active_state.scene == scene and UiCommon.is_scene_alive(active_state) then
        refresh_display(active_state, 'attach')
        return true
    end
    if not ensure_region_signal_bound() then
        trace_reason(nil, 'attach_fail', 'no_region_signal')
        return false
    end
    -- Invalidate any prior session/campaign snapshot before binding the new Strategic_UI scene.
    cached_snapshot = nil
    active_state = {
        scene = scene,
        info_ref = info_ref,
        info_scene = info_scene,
        stars_anchor = first_child(info_scene, ANCHOR_NAMES),
        stars_signal_bound = false,
        badge_signals_bound = {},
        label = nil,
        last_rect = nil,
        selected_region = nil,
        last_req_round = nil,
        attach_req_round = nil,
        select_retry_round = nil,
        trace_count = 0,
        trace_seen = {},
        closed = false,
    }
    bind_unhidden_signals(active_state)
    local cur_round = live_campaign_round()
    trace_reason(
        active_state,
        'attach_ok',
        'hidden=' .. tostring(is_widget_hidden(info_ref)) .. ' round=' .. tostring(cur_round or 0)
    )
    if cur_round then
        maybe_request_sync(active_state, cur_round, 'attach')
    else
        trace_reason(active_state, 'sync_defer', 'no_round')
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
    trace_sink = nil
    attach_failures = {}
    active_state = nil
    cached_snapshot = nil
    net_handler_registered = false
    region_signal_registered = false
    cached_net_api = nil
end

return M
